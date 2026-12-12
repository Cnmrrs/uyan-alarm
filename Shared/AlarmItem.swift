import Foundation

/// Uyanma görevinin zorluk seviyesi.
enum Difficulty: String, Codable, CaseIterable, Identifiable {
    case easy, medium, hard, brutal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .easy: return "Kolay"
        case .medium: return "Orta"
        case .hard: return "Zor"
        case .brutal: return "Acımasız"
        }
    }
}

/// iPhone ve Apple Watch arasında paylaşılan alarm modeli.
struct AlarmItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var hour: Int = 7
    var minute: Int = 0
    /// Calendar hafta günleri: 1 = Pazar, 2 = Pazartesi ... 7 = Cumartesi. Boşsa tek seferlik.
    var weekdays: Set<Int> = []
    var label: String = "Uyan!"
    var soundID: String = AlarmSound.siren.id
    var difficulty: Difficulty = .medium
    var questionCount: Int = 5
    /// Yanlış cevapta ilerleme bir adım geri gider (ses/titreşim tekrar artar).
    var penalizeWrong: Bool = true
    /// Görev başlarken sistem ses seviyesini maksimuma çeker (iPhone).
    var forceMaxVolume: Bool = true
    var isEnabled: Bool = true

    var timeText: String { String(format: "%02d:%02d", hour, minute) }

    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1] // Pzt ... Paz
    static let shortWeekdayNames = [1: "Paz", 2: "Pzt", 3: "Sal", 4: "Çar", 5: "Per", 6: "Cum", 7: "Cmt"]

    var repeatText: String {
        if weekdays.isEmpty { return "Bir kez" }
        if weekdays.count == 7 { return "Her gün" }
        if weekdays == [2, 3, 4, 5, 6] { return "Hafta içi" }
        if weekdays == [1, 7] { return "Hafta sonu" }
        return Self.weekdayOrder.filter(weekdays.contains).compactMap { Self.shortWeekdayNames[$0] }.joined(separator: " ")
    }

    /// Alarmın bir sonraki çalma zamanı.
    func nextFireDate(after date: Date = Date(), calendar: Calendar = .current) -> Date? {
        if weekdays.isEmpty {
            return calendar.nextDate(after: date,
                                     matching: DateComponents(hour: hour, minute: minute, second: 0),
                                     matchingPolicy: .nextTime)
        }
        return weekdays.compactMap { day in
            calendar.nextDate(after: date,
                              matching: DateComponents(hour: hour, minute: minute, second: 0, weekday: day),
                              matchingPolicy: .nextTime)
        }.min()
    }
}
