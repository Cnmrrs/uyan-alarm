import Foundation
import WatchConnectivity

/// Alarm listesini Apple Watch'a gönderir; görev bitişini iki yönlü bildirir.
final class PhoneConnectivity: NSObject, WCSessionDelegate {
    static let shared = PhoneConnectivity()

    private var pendingAlarms: [AlarmItem]?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func push(_ alarms: [AlarmItem]) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else {
            pendingAlarms = alarms
            return
        }
        guard session.isPaired, session.isWatchAppInstalled,
              let data = try? JSONEncoder().encode(alarms) else { return }
        try? session.updateApplicationContext([SyncKey.alarms: data, SyncKey.sentAt: Date().timeIntervalSince1970])
    }

    func sendMissionCompleted() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let message: [String: Any] = [SyncKey.missionCompleted: true, SyncKey.sentAt: Date().timeIntervalSince1970]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { _ in
                WCSession.default.transferUserInfo(message)
            }
        } else {
            WCSession.default.transferUserInfo(message)
        }
    }

    /// Ertelendiğinde saat de susar ve yeni saatte daha sert çalmak üzere kurulur.
    func sendSnoozed(until date: Date, count: Int, ownerID: UUID) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let message: [String: Any] = [SyncKey.snoozedUntil: date.timeIntervalSince1970,
                                      SyncKey.snoozeCount: count,
                                      SyncKey.ownerID: ownerID.uuidString,
                                      SyncKey.sentAt: Date().timeIntervalSince1970]
        if WCSession.default.isReachable {
            WCSession.default.sendMessage(message, replyHandler: nil) { _ in
                WCSession.default.transferUserInfo(message)
            }
        } else {
            WCSession.default.transferUserInfo(message)
        }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        guard activationState == .activated else { return }
        Task { @MainActor in
            self.push(self.pendingAlarms ?? AlarmStore.shared.alarms)
            self.pendingAlarms = nil
        }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.push(AlarmStore.shared.alarms) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handle(message)
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handle(userInfo)
    }

    private func handle(_ payload: [String: Any]) {
        guard payload[SyncKey.missionCompleted] as? Bool == true else { return }
        // Eski (gecikmiş) mesajlar yeni bir alarmı susturmasın.
        if let sentAt = payload[SyncKey.sentAt] as? TimeInterval,
           Date().timeIntervalSince1970 - sentAt > 15 * 60 { return }
        Task { @MainActor in MissionController.shared.completeFromWatch() }
    }
}
