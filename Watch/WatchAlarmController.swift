import Foundation
import SwiftUI
import WatchKit

/// Apple Watch alarmı: WKExtendedRuntimeSession'ın "akıllı alarm" türüyle belirlenen saatte
/// uygulamayı uyandırır ve `notifyUser` ile tekrarlayan güçlü titreşim (+ sistem sesi) çalar.
/// Her doğru cevapta titreşim türü yumuşar ve aralığı uzar.
@MainActor
final class WatchAlarmController: NSObject, ObservableObject {
    static let shared = WatchAlarmController()

    struct Mission {
        var alarm: AlarmItem
        var solved = 0
        var total: Int
        var difficulty: Difficulty
        var snoozeCount: Int
        var current: Challenge

        /// Saatte sadece rakamla cevaplanan türler.
        var kinds: Set<ChallengeKind> {
            let numeric = alarm.challengeKinds.filter(\.isNumeric)
            return numeric.isEmpty ? [.math] : numeric
        }
    }

    enum Feedback { case none, correct, wrong }

    @Published private(set) var mission: Mission?
    @Published private(set) var scheduledDate: Date?
    @Published private(set) var level: Double = 1
    @Published private(set) var feedback: Feedback = .none
    @Published var statusMessage: String?

    private var session: WKExtendedRuntimeSession?
    private var lastInteraction = Date()
    private var idleTimer: Timer?
    private var fallbackTimer: Timer?

    // notifyUser'ın tekrar bloğu tarafından okunur.
    nonisolated(unsafe) private var hapticType: WKHapticType = .notification
    nonisolated(unsafe) private var hapticInterval: TimeInterval = 0.8
    nonisolated(unsafe) private var hapticsStopped = false

    private let scheduledAlarmKey = "watch.scheduledAlarmID"
    private let scheduledDateKey = "watch.scheduledDate"

    private override init() {
        super.init()
        scheduledDate = UserDefaults.standard.object(forKey: scheduledDateKey) as? Date
        if let date = scheduledDate, date < Date() { scheduledDate = nil }
    }

    // MARK: Zamanlama

    /// En yakın alarm için akıllı alarm oturumu kurar (watchOS en fazla ~36 saat ilerisine izin verir).
    func reschedule(with alarms: [AlarmItem]) {
        guard mission == nil else { return }
        // Bekleyen bir erteleme varsa onu ezme.
        if UserDefaults.standard.integer(forKey: "watch.pendingSnooze") > 0,
           let date = scheduledDate, date > Date() { return }
        let next = alarms.filter(\.isEnabled)
            .compactMap { item in item.nextFireDate().map { (item, $0) } }
            .min { $0.1 < $1.1 }

        guard let (item, date) = next else {
            cancelScheduled()
            statusMessage = nil
            return
        }
        guard date.timeIntervalSinceNow < 36 * 3600 else {
            cancelScheduled()
            statusMessage = "Sonraki alarm 36 saatten uzak. O gün saat uygulamasını bir kez aç."
            return
        }
        if let session, session.state == .scheduled, scheduledDate == date,
           UserDefaults.standard.string(forKey: scheduledAlarmKey) == item.id.uuidString {
            return // zaten kurulu
        }
        // Uygulama yeniden başlatıldıysa oturum referansı kaybolur ama sistemde kurulu kalır.
        if session == nil, scheduledDate == date,
           UserDefaults.standard.string(forKey: scheduledAlarmKey) == item.id.uuidString {
            return
        }
        schedule(item: item, at: date)
    }

    /// Saatte görevi denemek için 10 sn sonrasına bir oturum kurar.
    func scheduleTest(alarm: AlarmItem?) {
        let item = alarm ?? AlarmItem()
        schedule(item: item, at: Date().addingTimeInterval(10))
        statusMessage = "10 sn içinde çalacak. Bileğini indir."
    }

    private func schedule(item: AlarmItem, at date: Date) {
        session?.invalidate()
        let newSession = WKExtendedRuntimeSession()
        newSession.delegate = self
        newSession.start(at: date)
        session = newSession
        scheduledDate = date
        statusMessage = nil
        UserDefaults.standard.set(item.id.uuidString, forKey: scheduledAlarmKey)
        UserDefaults.standard.set(date, forKey: scheduledDateKey)
        pendingAlarm = item
    }

    private var pendingAlarm: AlarmItem?
    private var pendingSnoozeCount = 0

    /// iPhone'da ertelendi: saat susar ve erteleme saatinde daha sert çalmak üzere kurulur.
    func snoozed(until date: Date, count: Int, ownerID: UUID?) {
        let alarm = WatchStore.shared.alarm(id: ownerID) ?? mission?.alarm
        hapticsStopped = true
        idleTimer?.invalidate()
        fallbackTimer?.invalidate()
        session?.invalidate()
        session = nil
        mission = nil
        feedback = .none
        guard date > Date(), let alarm else { return }
        schedule(item: alarm, at: date)
        pendingSnoozeCount = count
        UserDefaults.standard.set(count, forKey: "watch.pendingSnooze")
    }

    private func cancelScheduled() {
        if session?.state == .scheduled { session?.invalidate() }
        session = nil
        scheduledDate = nil
        UserDefaults.standard.removeObject(forKey: scheduledDateKey)
    }

    func adopt(_ extendedSession: WKExtendedRuntimeSession) {
        session = extendedSession
        extendedSession.delegate = self
    }

    // MARK: Çalma

    private func beginRinging() {
        let id = UserDefaults.standard.string(forKey: scheduledAlarmKey).flatMap(UUID.init(uuidString:))
        let alarm = pendingAlarm ?? WatchStore.shared.alarm(id: id) ?? WatchStore.shared.nextAlarm?.0 ?? AlarmItem()
        pendingAlarm = nil
        let snoozes = max(pendingSnoozeCount, UserDefaults.standard.integer(forKey: "watch.pendingSnooze"))
        pendingSnoozeCount = 0
        UserDefaults.standard.removeObject(forKey: "watch.pendingSnooze")
        let difficulty = alarm.difficulty.raised(by: snoozes)
        var newMission = Mission(alarm: alarm,
                                 total: max(1, alarm.questionCount) + WakeIntensity.extraQuestions(forSnoozes: snoozes),
                                 difficulty: difficulty,
                                 snoozeCount: snoozes,
                                 current: ChallengeGenerator.make(.math, difficulty))
        newMission.current = ChallengeGenerator.make(kinds: newMission.kinds, difficulty: difficulty)
        mission = newMission
        lastInteraction = Date()
        hapticsStopped = false
        applyLevel()

        session?.notifyUser(hapticType: .notification) { [weak self] nextType in
            guard let self, !self.hapticsStopped else { return 0 }
            nextType.pointee = self.hapticType
            return self.hapticInterval
        }

        // Uygulama öndeyken ek titreşim (notifyUser yalnızca arka planda alarm arayüzü gösterir).
        fallbackTimer?.invalidate()
        scheduleFallbackHaptic()

        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIdle() }
        }
    }

    private func scheduleFallbackHaptic() {
        guard mission != nil else { return }
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: hapticInterval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.mission != nil, !self.hapticsStopped else { return }
                if WKApplication.shared().applicationState == .active {
                    WKInterfaceDevice.current().play(self.hapticType)
                }
                self.scheduleFallbackHaptic()
            }
        }
    }

    func registerInteraction() {
        lastInteraction = Date()
        applyLevel()
    }

    func submit(_ answer: String) {
        guard var current = mission else { return }
        lastInteraction = Date()
        if current.current.check(answer) {
            current.solved += 1
            feedback = .correct
            WKInterfaceDevice.current().play(.success)
            if current.solved >= current.total {
                mission = current
                finish(notifyPhone: true)
                return
            }
        } else {
            if current.alarm.penalizeWrong { current.solved = max(0, current.solved - 1) }
            feedback = .wrong
            WKInterfaceDevice.current().play(.failure)
        }
        current.current = ChallengeGenerator.make(kinds: current.kinds, difficulty: current.difficulty,
                                                  avoiding: current.current)
        mission = current
        applyLevel()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.feedback = .none }
    }

    func finish(notifyPhone: Bool) {
        hapticsStopped = true
        idleTimer?.invalidate()
        fallbackTimer?.invalidate()
        if mission != nil || session?.state == .running {
            session?.invalidate()
            session = nil
        }
        mission = nil
        feedback = .none
        scheduledDate = nil
        if notifyPhone { WatchConnectivityManager.shared.sendMissionCompleted() }
        // Bir sonraki alarmı kur.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            self.reschedule(with: WatchStore.shared.alarms)
        }
    }

    // MARK: Şiddet

    private func checkIdle() {
        guard mission != nil else { return }
        applyLevel()
    }

    private func applyLevel() {
        guard let m = mission else { return }
        let idle = Date().timeIntervalSince(lastInteraction) > WakeIntensity.idleResetSeconds(forSnoozes: m.snoozeCount)
        level = idle ? 1 : WakeIntensity.level(solved: m.solved, total: m.total,
                                               floor: WakeIntensity.floor(forSnoozes: m.snoozeCount))
        switch level {
        case 0.8...:     (hapticType, hapticInterval) = (.notification, 0.8)
        case 0.6..<0.8:  (hapticType, hapticInterval) = (.failure, 1.3)
        case 0.4..<0.6:  (hapticType, hapticInterval) = (.retry, 2.0)
        case 0.25..<0.4: (hapticType, hapticInterval) = (.directionUp, 3.0)
        default:         (hapticType, hapticInterval) = (.click, 4.5)
        }
    }
}

extension WatchAlarmController: WKExtendedRuntimeSessionDelegate {
    nonisolated func extendedRuntimeSessionDidStart(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        Task { @MainActor in
            self.session = extendedRuntimeSession
            self.beginRinging()
        }
    }

    nonisolated func extendedRuntimeSessionWillExpire(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        // Akıllı alarm oturumu en fazla 30 dk sürer; iPhone'daki yedek alarmlar devam eder.
    }

    nonisolated func extendedRuntimeSession(_ extendedRuntimeSession: WKExtendedRuntimeSession,
                                            didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
                                            error: Error?) {
        Task { @MainActor in
            guard self.session === extendedRuntimeSession else { return }
            self.session = nil
            if self.mission == nil {
                self.scheduledDate = nil
                if let error { self.statusMessage = "Saat alarmı kurulamadı: \(error.localizedDescription)" }
            } else {
                // Kullanıcı sistem alarm ekranından durdurdu ya da süre doldu: görev ekranı açık kalır.
                self.hapticsStopped = true
            }
        }
    }
}
