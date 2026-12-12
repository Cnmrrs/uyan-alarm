import Foundation

/// Doğru cevap sayısına göre ses + titreşim şiddeti (1.0 = maksimum).
enum WakeIntensity {
    /// Hiç cevap yokken 1.0; son sorudan önce ~0.15'e kadar doğrusal düşer. Tamamlanınca alarm tamamen susar.
    static func level(solved: Int, total: Int) -> Double {
        guard total > 0 else { return 0 }
        let progress = Double(min(max(solved, 0), total)) / Double(total)
        return max(0.15, 1.0 - 0.85 * progress)
    }

    /// Bu kadar saniye hiçbir şeye dokunulmazsa şiddet tekrar maksimuma çıkar (geri uyumayı engeller).
    static let idleResetSeconds: TimeInterval = 20
}

/// WatchConnectivity mesaj anahtarları.
enum SyncKey {
    static let alarms = "alarms"
    static let missionCompleted = "missionCompleted"
    static let sentAt = "sentAt"
}
