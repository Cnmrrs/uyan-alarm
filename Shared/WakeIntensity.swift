import Foundation

/// Doğru cevap sayısına göre ses + titreşim şiddeti (1.0 = maksimum).
enum WakeIntensity {
    /// Hiç cevap yokken 1.0; son soruya doğru `floor` değerine kadar doğrusal düşer.
    static func level(solved: Int, total: Int, floor: Double = 0.15) -> Double {
        guard total > 0 else { return 0 }
        let progress = Double(min(max(solved, 0), total)) / Double(total)
        return max(floor, 1.0 - (1.0 - floor) * progress)
    }

    /// Ertelemeden sonra şiddet bu kadar düşük inemez (her ertelemede +0.25).
    static func floor(forSnoozes count: Int) -> Double {
        min(0.9, 0.15 + 0.25 * Double(max(0, count)))
    }

    /// Bu kadar saniye dokunulmazsa şiddet maksimuma çıkar. Ertelemeden sonra daha kısa.
    static func idleResetSeconds(forSnoozes count: Int) -> TimeInterval {
        max(8, 20 - 4 * Double(max(0, count)))
    }

    /// Her erteleme +2 soru.
    static func extraQuestions(forSnoozes count: Int) -> Int { 2 * max(0, count) }
}

/// WatchConnectivity mesaj anahtarları.
enum SyncKey {
    static let alarms = "alarms"
    static let missionCompleted = "missionCompleted"
    static let snoozedUntil = "snoozedUntil"
    static let snoozeCount = "snoozeCount"
    static let ownerID = "ownerID"
    static let sentAt = "sentAt"
}
