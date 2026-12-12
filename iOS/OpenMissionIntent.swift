import AppIntents
import Foundation

/// Kilit ekranındaki "Görevi Başlat": uygulamayı açar ve uyanma görevini başlatır.
struct OpenMissionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Uyanma görevini başlat"
    static var description = IntentDescription("Alarmı kapatmak için soruları açar.")
    static var openAppWhenRun: Bool = true
    static var isDiscoverable: Bool = false

    @Parameter(title: "Alarm")
    var ownerID: String

    init() { self.ownerID = "" }
    init(ownerID: String) { self.ownerID = ownerID }

    @MainActor
    func perform() async throws -> some IntentResult {
        MissionController.shared.begin(ownerID: UUID(uuidString: ownerID))
        return .result()
    }
}

/// Kilit ekranındaki "Ertele (daha sert)": uygulamayı açmadan alarmı erteler.
/// Her ertelemede bir sonraki çalış daha fazla soru, daha zor sorular ve daha az kısılan ses demektir.
struct SnoozeAlarmIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Alarmı ertele"
    static var description = IntentDescription("Alarmı erteler; bir sonraki çalışta görev daha zor olur.")
    static var openAppWhenRun: Bool = false
    static var isDiscoverable: Bool = false

    @Parameter(title: "Alarm")
    var ownerID: String

    init() { self.ownerID = "" }
    init(ownerID: String) { self.ownerID = ownerID }

    @MainActor
    func perform() async throws -> some IntentResult {
        await MissionController.shared.snooze(ownerID: UUID(uuidString: ownerID))
        return .result()
    }
}
