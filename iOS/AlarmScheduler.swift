import Foundation
import SwiftUI
import AlarmKit
import ActivityKit
import AppIntents

/// AlarmKit metadata'sı (şu an ek bilgi taşımıyor).
struct WakeAlarmMetadata: AlarmMetadata {}

/// AlarmKit sarmalayıcısı.
///
/// Mantık:
///  * Her alarm, sessiz modu / odak modunu delen gerçek bir sistem alarmı olarak kurulur.
///  * "Durdur" ve ikinci buton `OpenMissionIntent` çalıştırır → uygulama açılır, görev başlar
///    ve uygulama içi motor maksimum ses + titreşimle çalmaya devam eder.
///  * Görev başlar başlamaz 2 dakikada bir çalacak "yedek" alarmlar kurulur. Kullanıcı görevi
///    bitirmeden uygulamayı kapatırsa alarm yeniden çalar. Görev bitince yedekler iptal edilir.
@MainActor
final class AlarmScheduler {
    static let shared = AlarmScheduler()

    private let manager = AlarmManager.shared
    private let backupIDsKey = "backupAlarmIDs"
    private let backupOwnerKey = "backupAlarmOwner"
    private var observeTask: Task<Void, Never>?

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

    // MARK: Normal alarmlar

    func schedule(_ item: AlarmItem) async throws {
        cancel(id: item.id)
        guard item.isEnabled else { return }
        guard await requestAuthorization() else {
            throw SchedulerError.notAuthorized
        }

        let time = Alarm.Schedule.Relative.Time(hour: item.hour, minute: item.minute)
        let recurrence: Alarm.Schedule.Relative.Recurrence = item.weekdays.isEmpty
            ? .never
            : .weekly(item.weekdays.sorted().compactMap(Self.localeWeekday))
        let schedule = Alarm.Schedule.relative(.init(time: time, repeats: recurrence))

        let config = makeConfiguration(title: item.label.isEmpty ? "Uyan!" : item.label,
                                       soundID: item.soundID,
                                       ownerID: item.id,
                                       schedule: schedule)
        _ = try await manager.schedule(id: item.id, configuration: config)
    }

    func cancel(id: UUID) {
        try? manager.cancel(id: id)
    }

    // MARK: Yedek alarmlar (görev bitmeden kaçmayı engeller)

    /// Görev sürerken her etkileşimde çağrılır: yedekleri "şimdiden itibaren" ileri kaydırır.
    func scheduleBackups(for owner: AlarmItem, count: Int = 10, firstDelay: TimeInterval = 90, interval: TimeInterval = 120) async {
        cancelBackups()
        guard isAuthorized else { return }
        var ids: [String] = []
        for index in 0..<count {
            let id = UUID()
            let date = Date().addingTimeInterval(firstDelay + Double(index) * interval)
            let config = makeConfiguration(title: "Görevi bitirmedin! 🧠",
                                           soundID: owner.soundID,
                                           ownerID: owner.id,
                                           schedule: .fixed(date))
            if (try? await manager.schedule(id: id, configuration: config)) != nil {
                ids.append(id.uuidString)
            }
        }
        UserDefaults.standard.set(ids, forKey: backupIDsKey)
        UserDefaults.standard.set(owner.id.uuidString, forKey: backupOwnerKey)
    }

    func cancelBackups() {
        let ids = UserDefaults.standard.stringArray(forKey: backupIDsKey) ?? []
        for id in ids.compactMap(UUID.init(uuidString:)) {
            try? manager.cancel(id: id)
        }
        UserDefaults.standard.removeObject(forKey: backupIDsKey)
    }

    /// Bir AlarmKit kimliğinin hangi kullanıcı alarmına ait olduğunu bulur (yedekler dahil).
    func ownerID(forAlarmKitID id: UUID) -> UUID? {
        if AlarmStore.shared.alarm(id: id) != nil { return id }
        let backups = UserDefaults.standard.stringArray(forKey: backupIDsKey) ?? []
        if backups.contains(id.uuidString) {
            return UserDefaults.standard.string(forKey: backupOwnerKey).flatMap(UUID.init(uuidString:))
        }
        return nil
    }

    /// Şu an sistem tarafından çalan tüm alarmları susturur (uygulama içi motor devralır).
    func silenceSystemAlarms() {
        for alarm in (try? manager.alarms) ?? [] where alarm.state == .alerting {
            try? manager.stop(id: alarm.id)
        }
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
        let alerting = alarms.filter { $0.state == .alerting }
        guard let first = alerting.first else { return }
        // Uygulama öndeyse görevi başlat ve sistem alarmını sustur: ses/titreşimi uygulama yönetir.
        MissionController.shared.begin(ownerID: ownerID(forAlarmKitID: first.id))
        for alarm in alerting {
            try? manager.stop(id: alarm.id)
        }
    }

    // MARK: Yardımcılar

    private func makeConfiguration(title: String, soundID: String, ownerID: UUID, schedule: Alarm.Schedule)
        -> AlarmManager.AlarmConfiguration<WakeAlarmMetadata> {
        let stopButton = AlarmButton(text: "Görevi Başlat", textColor: .white, systemImageName: "brain.head.profile")
        let openButton = AlarmButton(text: "Soruları Çöz", textColor: .white, systemImageName: "function")
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title),
                                            stopButton: stopButton,
                                            secondaryButton: openButton,
                                            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes<WakeAlarmMetadata>(presentation: AlarmPresentation(alert: alert),
                                                            metadata: WakeAlarmMetadata(),
                                                            tintColor: .red)
        return AlarmManager.AlarmConfiguration(countdownDuration: nil,
                                               schedule: schedule,
                                               attributes: attributes,
                                               stopIntent: OpenMissionIntent(ownerID: ownerID.uuidString),
                                               secondaryIntent: OpenMissionIntent(ownerID: ownerID.uuidString),
                                               sound: .named(AlarmSound.with(id: soundID).fileName))
    }

    private static func localeWeekday(_ calendarWeekday: Int) -> Locale.Weekday? {
        switch calendarWeekday {
        case 1: return .sunday
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        case 7: return .saturday
        default: return nil
        }
    }

    enum SchedulerError: LocalizedError {
        case notAuthorized
        var errorDescription: String? {
            "Alarm izni yok. Ayarlar > Uyan! > Alarmlar'dan izin ver."
        }
    }
}
