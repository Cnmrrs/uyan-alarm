import Foundation

/// Her alarmın kaç kez ertelendiğini tutar (görev bitince sıfırlanır).
enum SnoozeStore {
    private static let key = "snoozeCounts"

    static func count(for id: UUID) -> Int {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: Int])?[id.uuidString] ?? 0
    }

    static func set(_ value: Int, for id: UUID) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:]
        all[id.uuidString] = value > 0 ? value : nil
        UserDefaults.standard.set(all, forKey: key)
    }
}
