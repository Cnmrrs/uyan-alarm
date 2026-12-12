import Foundation
import SwiftUI
import AlarmKit
import ActivityKit
import AppIntents
import CryptoKit

/// AlarmKit metadata'sı (ek bilgi taşımıyor).
struct WakeAlarmMetadata: AlarmMetadata {}

/// AlarmKit sarmalayıcısı.
///
/// * Rutin + özel günler, önümüzdeki 14 günün her çalma zamanı için ayrı bir sabit tarihli
///   AlarmKit alarmı olarak kurulur (her güne farklı saat ve tarihe özel ayar böylece mümkün).
///   Uygulama her açıldığında ve her alarmdan sonra pencere ileri kaydırılır.
/// * Kilit ekranında "Görevi Başlat" uygulamayı açar; "Ertele" alarmı daha sert olarak erteler.
/// * Görev başlayınca 2 dk'da bir çalacak yedek alarmlar kurulur; görev bitince iptal edilir.
@MainActor
final class AlarmScheduler {
    static let shared = AlarmScheduler()

    private let manager = AlarmManager.shared
    private let occurrenceMapKey = "occurrenceMap"   // AlarmKit ID → alarm ID
    private let extraMapKey = "extraAlarmMap"        // yedek + erteleme alarmları → alarm ID
    private let backupIDsKey = "backupAlarmIDs"
    private var observeTask: Task<Void, Never>?
    private var isSyncing = false
    private var needsResync = false

    static let windowDays = 14

    var isAuthorized: Bool { manager.authorizationState == .authorized }
    var isDenied: Bool { manager.authorizationState == .denied }

    // MARK: Yetki

    func requestAuthorization() async -> Bool {
        switch manager.authorizationState {
        case .authorized:
            return true
        case .denied:
            return false
        case .notDetermined:
            do {
                return try await manager.requestAuthorization() == .authorized
            } catch {
                return false
            }
        @unknown default:
            return false
        }
    }

    // MARK: Takvim senkronu

    /// Kurulu AlarmKit alarmlarını alarm listesine göre günceller (sadece fark uygulanır).
    func sync(_ items: [AlarmItem]) async throws {
        if isSyncing { needsResync = true; return }
        isSyncing = true
        defer { isSyncing = false }

        guard await requestAuthorization() else { throw SchedulerError.notAuthorized }

        repeat {
            needsResync = false
            try await performSync(items)
        } while needsResync
    }

    private func performSync(_ items: [AlarmItem]) async throws {
        var desired: [UUID: (AlarmItem, Date)] = [:]
        for item in items where item.isEnabled {
            for date in item.occurrences(days: Self.windowDays) {
                desired[Self.occurrenceID(owner: item.id, date: date, soundID: item.soundID)] = (item, date)
            }
        }

        let current = (try? manager.alarms) ?? []
        let existing = Set(current.map(\.id))
        let alerting = Set(current.filter { $0.state == .alerting }.map(\.id))

        var map = loadMap(occurrenceMapKey)
        for (key, _) in map {
            guard let id = UUID(uuidString: key) else { map[key] = nil; continue }
            if desired[id] == nil {
                if !alerting.contains(id) { try? manager.cancel(id: id) }
                map[key] = nil
            }
        }
        // 1.0 sürümünden kalan (alarm ID'siyle kurulmuş) tekrarlayan alarmlar.
        for item in items where existing.contains(item.id) {
            try? manager.cancel(id: item.id)
        }

        var firstError: Error?
        for (id, value) in desired where !existing.contains(id) {
            let (item, date) = value
            let config = makeConfiguration(title: item.label.isEmpty ? "Uyan!" : item.label,
                                           item: item,
                                           allowSnooze: item.snoozeEnabled,
                                           schedule: .fixed(date))
            do {
                _ = try await manager.schedule(id: id, configuration: config)
                map[id.uuidString] = item.id.uuidString
            } catch {
                if firstError == nil { firstError = error }
            }
        }
        saveMap(map, occurrenceMapKey)
        if let firstError { throw firstError }
    }

    /// Kurulu en uzak alarm tarihi (pencerenin sonu) — bilgi amaçlı.
    func scheduledCount() -> Int { loadMap(occurrenceMapKey).count }

    // MARK: Erteleme

    /// Alarmı `minutes` dakika sonraya erteler. Başlık ertelemenin daha sert olacağını söyler.
    func scheduleSnooze(for item: AlarmItem, count: Int, minutes: Int) async -> Date? {
        let id = UUID()
        let date = Date().addingTimeInterval(Double(max(1, minutes)) * 60)
        let config = makeConfiguration(title: "Ertelendi ×\(count) — şimdi daha sert! 🔥",
                                       item: item,
                                       allowSnooze: item.snoozeEnabled && count < item.maxSnoozes,
                                       schedule: .fixed(date))
        guard (try? await manager.schedule(id: id, configuration: config)) != nil else { return nil }
        var map = loadMap(extraMapKey)
        map[id.uuidString] = item.id.uuidString
        saveMap(map, extraMapKey)
        return date
    }

    // MARK: Yedek alarmlar

    func scheduleBackups(for owner: AlarmItem, count: Int = 10, firstDelay: TimeInterval = 90, interval: TimeInterval = 120) async {
        cancelBackups()
        guard isAuthorized else { return }
        var ids: [String] = []
        var map = loadMap(extraMapKey)
        for index in 0..<count {
            let id = UUID()
            let date = Date().addingTimeInterval(firstDelay + Double(index) * interval)
            let config = makeConfiguration(title: "Görevi bitirmedin! 🧠", item: owner,
                                           allowSnooze: false, schedule: .fixed(date))
            if (try? await manager.schedule(id: id, configuration: config)) != nil {
                ids.append(id.uuidString)
                map[id.uuidString] = owner.id.uuidString
            }
        }
        saveMap(map, extraMapKey)
        UserDefaults.standard.set(ids, forKey: backupIDsKey)
    }

    func cancelBackups() {
        let ids = UserDefaults.standard.stringArray(forKey: backupIDsKey) ?? []
        var map = loadMap(extraMapKey)
        for key in ids {
            if let id = UUID(uuidString: key) { try? manager.cancel(id: id) }
            map[key] = nil
        }
        saveMap(map, extraMapKey)
        UserDefaults.standard.removeObject(forKey: backupIDsKey)
    }

    /// Bir AlarmKit kimliğinin hangi kullanıcı alarmına ait olduğunu bulur.
    func ownerID(forAlarmKitID id: UUID) -> UUID? {
        let key = id.uuidString
        if let owner = loadMap(occurrenceMapKey)[key] ?? loadMap(extraMapKey)[key] {
            return UUID(uuidString: owner)
        }
        return AlarmStore.shared.alarm(id: id)?.id
    }

    /// Şu an çalan sistem alarmlarının sahiplerini döndürür ve onları susturur.
    @discardableResult
    func silenceSystemAlarms() -> [UUID] {
        var owners: [UUID] = []
        var extra = loadMap(extraMapKey)
        for alarm in (try? manager.alarms) ?? [] where alarm.state == .alerting {
            if let owner = ownerID(forAlarmKitID: alarm.id) { owners.append(owner) }
            try? manager.stop(id: alarm.id)
            extra[alarm.id.uuidString] = nil
        }
        saveMap(extra, extraMapKey)
        return owners
    }

    // MARK: Gözlem

    func startObservingAlarms() {
        guard observeTask == nil else { return }
        observeTask = Task { [weak self] in
            for await alarms in AlarmManager.shared.alarmUpdates {
                self?.handle(alarms)
            }
        }
    }

    func checkForAlertingAlarms() {
        handle((try? manager.alarms) ?? [])
    }

    private func handle(_ alarms: [Alarm]) {
        guard UIApplication.shared.applicationState == .active else { return }
        guard let first = alarms.first(where: { $0.state == .alerting }) else { return }
        // Uygulama öndeyse görevi başlat; ses/titreşimi uygulama yönetir.
        MissionController.shared.begin(ownerID: ownerID(forAlarmKitID: first.id))
    }

    // MARK: Yardımcılar

    private func makeConfiguration(title: String, item: AlarmItem, allowSnooze: Bool, schedule: Alarm.Schedule)
        -> AlarmManager.AlarmConfiguration<WakeAlarmMetadata> {
        let owner = item.id.uuidString
        let stopButton = AlarmButton(text: "Görevi Başlat", textColor: .white, systemImageName: "brain.head.profile")
        let alert: AlarmPresentation.Alert
        if allowSnooze {
            let snoozeButton = AlarmButton(text: "Ertele (daha sert)", textColor: .orange, systemImageName: "flame")
            alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title),
                                            stopButton: stopButton,
                                            secondaryButton: snoozeButton,
                                            secondaryButtonBehavior: .custom)
        } else {
            alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title),
                                            stopButton: stopButton,
                                            secondaryButton: nil,
                                            secondaryButtonBehavior: nil)
        }
        let attributes = AlarmAttributes<WakeAlarmMetadata>(presentation: AlarmPresentation(alert: alert),
                                                            metadata: WakeAlarmMetadata(),
                                                            tintColor: .red)
        let snoozeIntent: (any LiveActivityIntent)? = allowSnooze ? SnoozeAlarmIntent(ownerID: owner) : nil
        return AlarmManager.AlarmConfiguration(countdownDuration: nil,
                                               schedule: schedule,
                                               attributes: attributes,
                                               stopIntent: OpenMissionIntent(ownerID: owner),
                                               secondaryIntent: snoozeIntent,
                                               sound: .named(AlarmSound.with(id: item.soundID).fileName))
    }

    /// Aynı alarm + tarih (+ ses) için hep aynı AlarmKit kimliği: senkron sadece farkı uygular.
    static func occurrenceID(owner: UUID, date: Date, soundID: String) -> UUID {
        let seed = "\(owner.uuidString)|\(Int(date.timeIntervalSince1970))|\(soundID)"
        var b = Array(SHA256.hash(data: Data(seed.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    private func loadMap(_ key: String) -> [String: String] {
        UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    private func saveMap(_ map: [String: String], _ key: String) {
        UserDefaults.standard.set(map, forKey: key)
    }

    enum SchedulerError: LocalizedError {
        case notAuthorized
        var errorDescription: String? {
            "Alarm izni yok. Ayarlar > Uyan! > Alarmlar'dan izin ver."
        }
    }
}
