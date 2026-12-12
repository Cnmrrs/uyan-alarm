import Foundation
import SwiftUI

/// Uyanma görevinin durumu: sorular, kalkış (adım), erteleme ve şiddet.
@MainActor
final class MissionController: ObservableObject {
    static let shared = MissionController()

    enum Phase: Equatable { case questions, walk }

    struct State {
        var alarm: AlarmItem
        var phase: Phase = .questions
        var solved: Int = 0
        var total: Int
        var difficulty: Difficulty
        var current: Challenge
        var wrongCount: Int = 0
        var snoozeCount: Int = 0
        var isTest: Bool = false

        var canSnooze: Bool {
            !isTest && alarm.snoozeEnabled && snoozeCount < alarm.maxSnoozes && phase == .questions
        }
        var snoozesLeft: Int { max(0, alarm.maxSnoozes - snoozeCount) }
    }

    enum Feedback: Equatable { case none, correct, wrong }

    @Published private(set) var state: State?
    @Published private(set) var feedback: Feedback = .none
    @Published private(set) var level: Double = 1
    @Published private(set) var isIdleBoosted = false
    let steps = StepCounter()

    let engine = RingingEngine()
    private var lastInteraction = Date()
    private var idleTimer: Timer?
    private var walkTimer: Timer?
    private var lastBackupRefresh = Date.distantPast

    // MARK: Başlat

    func begin(ownerID: UUID?, isTest: Bool = false) {
        let owners = AlarmScheduler.shared.silenceSystemAlarms()
        guard state == nil else { return }

        let store = AlarmStore.shared
        let alarm = store.alarm(id: ownerID)
            ?? store.alarm(id: owners.first)
            ?? store.alarms.filter(\.isEnabled).min { ($0.nextFireDate() ?? .distantFuture) < ($1.nextFireDate() ?? .distantFuture) }
            ?? AlarmItem()

        let snoozes = isTest ? 0 : SnoozeStore.count(for: alarm.id)
        let difficulty = alarm.difficulty.raised(by: snoozes)
        state = State(alarm: alarm,
                      total: max(1, alarm.questionCount) + WakeIntensity.extraQuestions(forSnoozes: snoozes),
                      difficulty: difficulty,
                      current: ChallengeGenerator.make(kinds: alarm.challengeKinds, difficulty: difficulty),
                      snoozeCount: snoozes,
                      isTest: isTest)
        feedback = .none
        isIdleBoosted = false
        lastInteraction = Date()

        engine.start(soundID: alarm.soundID, forceMaxVolume: alarm.forceMaxVolume)
        applyLevel()
        if !isTest { refreshBackups(force: true) }
        startIdleTimer()
    }

    // MARK: Cevap

    /// Bir cevap gönder. Doğruysa ses ve titreşim azalır.
    func submit(_ answer: String) {
        guard var current = state, current.phase == .questions else { return }
        registerInteraction()

        if current.current.check(answer) {
            current.solved += 1
            feedback = .correct
            engine.pulseFeedback(success: true)
            if current.solved >= current.total {
                state = current
                questionsFinished()
                return
            }
        } else {
            current.wrongCount += 1
            if current.alarm.penalizeWrong { current.solved = max(0, current.solved - 1) }
            feedback = .wrong
            engine.pulseFeedback(success: false)
        }
        // Yazı sorusunda yanlışta aynı cümle kalır (düzeltip tekrar gönderebilsin).
        let keepSame = feedback == .wrong && current.current.kind == .typing
        if !keepSame {
            current.current = ChallengeGenerator.make(kinds: current.alarm.challengeKinds,
                                                      difficulty: current.difficulty,
                                                      avoiding: current.current)
        }
        state = current
        applyLevel()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.feedback = .none }
    }

    /// Bu soruyu atla (ceza: ilerleme bir adım geri).
    func skipQuestion() {
        guard var current = state, current.phase == .questions else { return }
        registerInteraction()
        current.solved = max(0, current.solved - 1)
        current.current = ChallengeGenerator.make(kinds: current.alarm.challengeKinds,
                                                  difficulty: current.difficulty,
                                                  avoiding: current.current)
        state = current
        applyLevel()
    }

    private func questionsFinished() {
        guard var current = state else { return }
        guard current.alarm.requireWalk, current.alarm.walkSteps > 0, steps.isAvailable else {
            complete()
            return
        }
        // Kalkış: ses en düşük seviyede çalmaya devam eder, adımlar tamamlanınca kapanır.
        current.phase = .walk
        state = current
        steps.start()
        applyLevel()
        walkTimer?.invalidate()
        walkTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkWalk() }
        }
    }

    private func checkWalk() {
        guard let s = state, s.phase == .walk else { return }
        if steps.steps > 0 { lastInteraction = Date() }
        if steps.steps >= s.alarm.walkSteps {
            complete()
        } else if !steps.isAvailable {
            complete()
        }
    }

    /// Kullanıcı bir tuşa bastığında çağrılır (boşta kalma sayacını sıfırlar).
    func registerInteraction() {
        lastInteraction = Date()
        if isIdleBoosted {
            isIdleBoosted = false
            applyLevel()
        }
        if state?.isTest == false { refreshBackups(force: false) }
    }

    // MARK: Bitir / ertele

    func complete(notifyWatch: Bool = true) {
        guard let finished = state else { return }
        stopEverything()
        AlarmScheduler.shared.cancelBackups()
        AlarmScheduler.shared.silenceSystemAlarms()
        if !finished.isTest {
            SnoozeStore.set(0, for: finished.alarm.id)
            AlarmStore.shared.markFired(finished.alarm.id)
        }
        if notifyWatch { PhoneConnectivity.shared.sendMissionCompleted() }
        withAnimation { state = nil }
    }

    /// Erteleme: hem görev ekranından hem kilit ekranındaki butondan çağrılır.
    func snooze(ownerID: UUID?) async {
        let owners = AlarmScheduler.shared.silenceSystemAlarms()
        let store = AlarmStore.shared
        guard let alarm = state?.alarm ?? store.alarm(id: ownerID) ?? store.alarm(id: owners.first) else { return }
        if state?.isTest == true { complete(notifyWatch: false); return }

        let count = SnoozeStore.count(for: alarm.id)
        let allowed = alarm.snoozeEnabled && count < alarm.maxSnoozes
        let newCount = allowed ? count + 1 : count
        SnoozeStore.set(newCount, for: alarm.id)

        stopEverything()
        withAnimation { state = nil }
        AlarmScheduler.shared.cancelBackups()

        // Hak bittiyse 1 dk sonra tekrar çalar.
        let minutes = allowed ? alarm.snoozeMinutes : 1
        if let date = await AlarmScheduler.shared.scheduleSnooze(for: alarm, count: newCount, minutes: minutes) {
            PhoneConnectivity.shared.sendSnoozed(until: date, count: newCount, ownerID: alarm.id)
        }
    }

    /// Görev Apple Watch'ta çözüldüyse iPhone da susar (kalkış görevi yoksa).
    func completeFromWatch() {
        if let s = state {
            if s.alarm.requireWalk { return } // adım görevi telefonda yapılmalı
            complete(notifyWatch: false)
        } else {
            AlarmScheduler.shared.cancelBackups()
            AlarmScheduler.shared.silenceSystemAlarms()
        }
    }

    private func stopEverything() {
        engine.stop()
        steps.stop()
        idleTimer?.invalidate()
        idleTimer = nil
        walkTimer?.invalidate()
        walkTimer = nil
        feedback = .none
        isIdleBoosted = false
    }

    // MARK: Şiddet

    private func applyLevel() {
        guard let s = state else { return }
        let floor = WakeIntensity.floor(forSnoozes: s.snoozeCount)
        if isIdleBoosted {
            level = 1
        } else if s.phase == .walk {
            level = floor
        } else {
            level = WakeIntensity.level(solved: s.solved, total: s.total, floor: floor)
        }
        engine.setLevel(level)
    }

    private func startIdleTimer() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIdle() }
        }
    }

    private func checkIdle() {
        guard let s = state, !isIdleBoosted else { return }
        if Date().timeIntervalSince(lastInteraction) > WakeIntensity.idleResetSeconds(forSnoozes: s.snoozeCount) {
            isIdleBoosted = true
            applyLevel()
        }
    }

    private func refreshBackups(force: Bool) {
        guard let alarm = state?.alarm else { return }
        guard force || Date().timeIntervalSince(lastBackupRefresh) > 30 else { return }
        lastBackupRefresh = Date()
        Task { await AlarmScheduler.shared.scheduleBackups(for: alarm) }
    }
}
