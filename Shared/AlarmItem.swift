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

    /// Ertelemede zorluk bir kademe artar.
    func raised(by steps: Int) -> Difficulty {
        let all = Difficulty.allCases
        let index = min(all.count - 1, (all.firstIndex(of: self) ?? 0) + max(0, steps))
        return all[index]
    }
}

/// Günün saati.
struct DayTime: Codable, Hashable {
    var hour: Int
    var minute: Int

    var text: String { String(format: "%02d:%02d", hour, minute) }

    static let `default` = DayTime(hour: 7, minute: 0)
}

/// Belirli bir tarihe özel ayar: o gün farklı saat ya da hiç alarm yok.
struct DayOverride: Codable, Hashable {
    var isOff: Bool = false
    var time: DayTime = .default
}

enum ScheduleKind: String, Codable, CaseIterable, Identifiable {
    case routine, once
    var id: String { rawValue }
    var title: String { self == .routine ? "Rutin" : "Tek seferlik" }
}

/// iPhone ve Apple Watch arasında paylaşılan alarm modeli.
struct AlarmItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var label: String = "Uyan!"
    var isEnabled: Bool = true

    // MARK: Zamanlama
    var kind: ScheduleKind = .routine
    /// Rutin: Calendar hafta günü (1 = Pazar ... 7 = Cumartesi) → o günün saati. Olmayan gün = alarm yok.
    var routine: [Int: DayTime] = [2: .default, 3: .default, 4: .default, 5: .default, 6: .default]
    /// Rutin üstüne tarihe özel ayarlar ("yyyy-MM-dd" → ayar). Rutin olmayan bir güne alarm da eklenebilir.
    var overrides: [String: DayOverride] = [:]
    /// Tek seferlik alarmın tarihi ve saati.
    var onceDate: Date = AlarmItem.tomorrowSeven()

    // MARK: Ses
    var soundID: String = AlarmSound.siren.id
    /// Görev başlarken sistem ses seviyesini maksimuma çeker (iPhone).
    var forceMaxVolume: Bool = true

    // MARK: Görev
    var challengeKinds: Set<ChallengeKind> = [.math]
    var difficulty: Difficulty = .medium
    var questionCount: Int = 5
    /// Yanlış cevapta ilerleme bir adım geri gider.
    var penalizeWrong: Bool = true
    /// Sorulardan sonra belirli sayıda adım atmak gerekir.
    var requireWalk: Bool = false
    var walkSteps: Int = 30

    // MARK: Erteleme
    var snoozeEnabled: Bool = true
    var snoozeMinutes: Int = 5
    var maxSnoozes: Int = 3

    init() {}

    // MARK: Takvim hesapları

    /// Önümüzdeki `days` gün içindeki tüm çalma zamanları (sıralı).
    func occurrences(from start: Date = Date(), days: Int = 14, calendar: Calendar = .current) -> [Date] {
        guard isEnabled else { return [] }
        switch kind {
        case .once:
            return onceDate > start ? [onceDate] : []
        case .routine:
            let startDay = calendar.startOfDay(for: start)
            var result: [Date] = []
            for offset in 0..<days {
                guard let day = calendar.date(byAdding: .day, value: offset, to: startDay),
                      let time = time(on: day, calendar: calendar),
                      let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day),
                      date > start else { continue }
                result.append(date)
            }
            return result
        }
    }

    /// Belirli bir gündeki alarm saati (özel ayar > rutin). nil = o gün alarm yok.
    func time(on day: Date, calendar: Calendar = .current) -> DayTime? {
        if let override = overrides[Self.dayKey(day, calendar: calendar)] {
            return override.isOff ? nil : override.time
        }
        return routine[calendar.component(.weekday, from: day)]
    }

    func nextFireDate(after date: Date = Date()) -> Date? {
        occurrences(from: date, days: 15).first
    }

    /// Bir sonraki çalma saati, ör. "07:30" (yoksa "--:--").
    var timeText: String {
        guard let next = nextFireDate() else { return "--:--" }
        let parts = Calendar.current.dateComponents([.hour, .minute], from: next)
        return DayTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0).text
    }

    static let weekdayOrder = [2, 3, 4, 5, 6, 7, 1] // Pzt ... Paz
    static let shortWeekdayNames = [1: "Paz", 2: "Pzt", 3: "Sal", 4: "Çar", 5: "Per", 6: "Cum", 7: "Cmt"]

    /// Liste için kısa açıklama.
    var scheduleSummary: String {
        switch kind {
        case .once:
            return onceDate.formatted(.dateTime.day().month(.abbreviated).weekday(.abbreviated).hour().minute())
        case .routine:
            let days = Self.weekdayOrder.filter { routine[$0] != nil }
            if days.isEmpty { return overrides.isEmpty ? "Gün seçilmedi" : "Sadece özel günler" }
            let times = Set(days.compactMap { routine[$0] })
            var dayText: String
            if days.count == 7 { dayText = "Her gün" }
            else if days == [2, 3, 4, 5, 6] { dayText = "Hafta içi" }
            else if days == [7, 1] { dayText = "Hafta sonu" }
            else { dayText = days.compactMap { Self.shortWeekdayNames[$0] }.joined(separator: " ") }
            if times.count > 1 { dayText += " · farklı saatler" }
            let upcomingOverrides = overrides.keys.filter { $0 >= Self.dayKey(Date()) }.count
            if upcomingOverrides > 0 { dayText += " · \(upcomingOverrides) özel gün" }
            return dayText
        }
    }

    /// Geçmiş tarihli özel ayarları temizler.
    mutating func pruneOverrides() {
        let today = Self.dayKey(Date())
        overrides = overrides.filter { $0.key >= today }
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(fromDayKey key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func tomorrowSeven() -> Date {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        return calendar.date(bySettingHour: 7, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    // MARK: Codable (eski sürüm verisini de okur)

    enum CodingKeys: String, CodingKey {
        case id, label, isEnabled, kind, routine, overrides, onceDate, soundID, forceMaxVolume
        case challengeKinds, difficulty, questionCount, penalizeWrong, requireWalk, walkSteps
        case snoozeEnabled, snoozeMinutes, maxSnoozes
    }

    private enum LegacyKeys: String, CodingKey { case hour, minute, weekdays }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AlarmItem()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? d.label
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled
        kind = try c.decodeIfPresent(ScheduleKind.self, forKey: .kind) ?? d.kind
        overrides = try c.decodeIfPresent([String: DayOverride].self, forKey: .overrides) ?? [:]
        onceDate = try c.decodeIfPresent(Date.self, forKey: .onceDate) ?? d.onceDate
        soundID = try c.decodeIfPresent(String.self, forKey: .soundID) ?? d.soundID
        forceMaxVolume = try c.decodeIfPresent(Bool.self, forKey: .forceMaxVolume) ?? d.forceMaxVolume
        challengeKinds = try c.decodeIfPresent(Set<ChallengeKind>.self, forKey: .challengeKinds) ?? d.challengeKinds
        if challengeKinds.isEmpty { challengeKinds = [.math] }
        difficulty = try c.decodeIfPresent(Difficulty.self, forKey: .difficulty) ?? d.difficulty
        questionCount = try c.decodeIfPresent(Int.self, forKey: .questionCount) ?? d.questionCount
        penalizeWrong = try c.decodeIfPresent(Bool.self, forKey: .penalizeWrong) ?? d.penalizeWrong
        requireWalk = try c.decodeIfPresent(Bool.self, forKey: .requireWalk) ?? d.requireWalk
        walkSteps = try c.decodeIfPresent(Int.self, forKey: .walkSteps) ?? d.walkSteps
        snoozeEnabled = try c.decodeIfPresent(Bool.self, forKey: .snoozeEnabled) ?? d.snoozeEnabled
        snoozeMinutes = try c.decodeIfPresent(Int.self, forKey: .snoozeMinutes) ?? d.snoozeMinutes
        maxSnoozes = try c.decodeIfPresent(Int.self, forKey: .maxSnoozes) ?? d.maxSnoozes

        if let routine = try c.decodeIfPresent([Int: DayTime].self, forKey: .routine) {
            self.routine = routine
        } else {
            // 1.0 sürümü: tek saat + hafta günleri
            let legacy = try decoder.container(keyedBy: LegacyKeys.self)
            let time = DayTime(hour: try legacy.decodeIfPresent(Int.self, forKey: .hour) ?? 7,
                               minute: try legacy.decodeIfPresent(Int.self, forKey: .minute) ?? 0)
            let weekdays = try legacy.decodeIfPresent(Set<Int>.self, forKey: .weekdays) ?? []
            if weekdays.isEmpty {
                kind = .once
                onceDate = Calendar.current.nextDate(after: Date(),
                                                     matching: DateComponents(hour: time.hour, minute: time.minute),
                                                     matchingPolicy: .nextTime) ?? d.onceDate
                self.routine = d.routine
            } else {
                self.routine = Dictionary(uniqueKeysWithValues: weekdays.map { ($0, time) })
            }
        }
    }
}
