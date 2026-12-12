import Foundation
import SwiftUI
import WatchConnectivity

/// iPhone'dan gelen alarmları saklar.
@MainActor
final class WatchStore: ObservableObject {
    static let shared = WatchStore()

    @Published private(set) var alarms: [AlarmItem] = []
    @Published private(set) var lastSync: Date?
    private let key = "watch.alarms.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([AlarmItem].self, from: data) {
            alarms = decoded
        }
        lastSync = UserDefaults.standard.object(forKey: key + ".sync") as? Date
    }

    func alarm(id: UUID?) -> AlarmItem? {
        guard let id else { return nil }
        return alarms.first { $0.id == id }
    }

    var nextAlarm: (AlarmItem, Date)? {
        alarms.filter(\.isEnabled)
            .compactMap { item in item.nextFireDate().map { (item, $0) } }
            .min { $0.1 < $1.1 }
    }

    func update(from data: Data) {
        guard let decoded = try? JSONDecoder().decode([AlarmItem].self, from: data) else { return }
        alarms = decoded
        lastSync = Date()
        UserDefaults.standard.set(data, forKey: key)
        UserDefaults.standard.set(lastSync, forKey: key + ".sync")
        WatchAlarmController.shared.reschedule(with: alarms)
    }
}

final class WatchConnectivityManager: NSObject, WCSessionDelegate {
    static let shared = WatchConnectivityManager()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func sendMissionCompleted() {
        guard WCSession.default.activationState == .activated else { return }
        let message: [String: Any] = [SyncKey.missionCompleted: true, SyncKey.sentAt: Date().timeIntervalSince1970]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { _ in
                WCSession.default.transferUserInfo(message)
            }
        } else {
            WCSession.default.transferUserInfo(message)
        }
    }

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        if let data = context[SyncKey.alarms] as? Data {
            Task { @MainActor in WatchStore.shared.update(from: data) }
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        if let data = applicationContext[SyncKey.alarms] as? Data {
            Task { @MainActor in WatchStore.shared.update(from: data) }
        }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message)
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handle(userInfo)
    }

    private func handle(_ payload: [String: Any]) {
        if let until = payload[SyncKey.snoozedUntil] as? TimeInterval {
            let count = payload[SyncKey.snoozeCount] as? Int ?? 1
            let owner = (payload[SyncKey.ownerID] as? String).flatMap(UUID.init(uuidString:))
            Task { @MainActor in
                WatchAlarmController.shared.snoozed(until: Date(timeIntervalSince1970: until), count: count, ownerID: owner)
            }
            return
        }
        guard payload[SyncKey.missionCompleted] as? Bool == true else { return }
        if let sentAt = payload[SyncKey.sentAt] as? TimeInterval,
           Date().timeIntervalSince1970 - sentAt > 15 * 60 { return }
        Task { @MainActor in WatchAlarmController.shared.finish(notifyPhone: false) }
    }
}
