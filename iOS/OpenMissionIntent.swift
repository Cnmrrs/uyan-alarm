import AppIntents
import Foundation

/// Kilit ekranındaki alarmın butonlarına basılınca çalışır: uygulamayı açar ve uyanma görevini başlatır.
struct OpenMissionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Uyanma görevini başlat"
    static var description = IntentDescription("Alarmı kapatmak için matematik sorularını açar.")
    static var openAppWhenRun: Bool = true
    static var isDiscoverable: Bool = false

    @Parameter(title: "Alarm")
    var ownerID: String

    init() {
        self.ownerID = ""
    }

    init(ownerID: String) {
        self.ownerID = ownerID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        MissionController.shared.begin(ownerID: UUID(uuidString: ownerID))
        return .result()
    }
}
