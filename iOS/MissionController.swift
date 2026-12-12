import Foundation
import SwiftUI

/// Uyanma görevinin durumu: sorular, ilerleme ve şiddet.
@MainActor
final class MissionController: ObservableObject {
    static let shared = MissionController()

    struct State {
        var alarm: AlarmItem
        var solved: Int = 0
        var current: Challenge
        var wrongCount: Int = 0
        var isTest: Bool = false
        var total: Int { max(1, alarm.questionCount) }
    }

    enum Feedback: Equatable { case none, correct, wrong }

    @Published private(set) var state: State?
    @Published private(set) var feedback: Feedback = .none
    @Published private(set) var level: Double = 1
    @Published private(set) var isIdleBoosted = false

    let engine = RingingEngine()
    private var lastInteraction = Date()
    private var idleTimer: Timer?
    private var lastBackupRefresh = Date.distantPast

    // MARK: Başlat / bitir

    func begin(ownerID: UUID?, isTest: Bool = false) {
        guard state == nil else {
            // Zaten çalıyorsa sadece sistem alarmını sustur.
            AlarmScheduler.shared.silenceSystemAlarms()
            return
        }
        let store = AlarmStore.shared
        let alarm = store.alarm(id: ownerID)
            ?? store.alarms.filter(\.isEnabled).min { ($0.nextFireDate() ?? .distantFuture) < ($1.nextFireDate() ?? .distantFuture) }
            ?? AlarmItem()

        state = State(alarm: alarm,
                      current: ChallengeGenerator.make(alarm.difficulty),
                      isTest: isTest)
        feedback = .none
        lastInteraction = Date()

        engine.start(soundID: alarm.soundID, forceMaxVolume: alarm.forceMaxVolume)
        applyLevel()
        AlarmScheduler.shared.silenceSystemAlarms()
        if !isTest { refreshBackups(force: true) }
        startIdleTimer()
    }

    /// Bir cevap gönder. Doğruysa ses ve titreşim azalır; tüm sorular bitince alarm kapanır.
    func submit(_ answer: Int) {
        guard var current = state else { return }
        registerInteraction()

        if answer == current.current.answer {
            current.solved += 1
            feedback = .correct
            engine.pulseFeedback(success: true)
            if current.solved >= current.total {
                state = current
                complete()
                return
            }
        } else {
            current.wrongCount += 1
            if current.alarm.penalizeWrong { current.solved = max(0, current.solved - 1) }
            feedback = .wrong
            engine.pulseFeedback(success: false)
        }
        current.current = ChallengeGenerator.make(current.alarm.difficulty, avoiding: current.current)
        state = current
        applyLevel()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.feedback = .none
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

    func complete(notifyWatch: Bool = true) {
        guard let finished = state else { return }
        engine.stop()
        idleTimer?.invalidate()
        idleTimer = nil
        AlarmScheduler.shared.cancelBackups()
        AlarmScheduler.shared.silenceSystemAlarms()
        if !finished.isTest {
            AlarmStore.shared.markFired(finished.alarm.id)
        }
        if notifyWatch { PhoneConnectivity.shared.sendMissionCompleted() }
        withAnimation { state = nil }
        feedback = .none
        isIdleBoosted = false
    }

    /// Görev Apple Watch'ta çözüldüyse iPhone da susar.
    func completeFromWatch() {
        complete(notifyWatch: false)
        AlarmScheduler.shared.cancelBackups()
        AlarmScheduler.shared.silenceSystemAlarms()
    }

    // MARK: Şiddet

    private func applyLevel() {
        guard let s = state else { return }
        level = isIdleBoosted ? 1.0 : WakeIntensity.level(solved: s.solved, total: s.total)
        engine.setLevel(level)
    }

    private func startIdleTimer() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIdle() }
        }
    }

    private func checkIdle() {
        guard state != nil, !isIdleBoosted else { return }
        if Date().timeIntervalSince(lastInteraction) > WakeIntensity.idleResetSeconds {
            isIdleBoosted = true
            applyLevel()
        }
    }

    private func refreshBackups(force: Bool) {
        guard let alarm = state?.alarm else { return }
        // Her tuşta değil, en fazla 30 sn'de bir yeniden kur.
        guard force || Date().timeIntervalSince(lastBackupRefresh) > 30 else { return }
        lastBackupRefresh = Date()
        Task { await AlarmScheduler.shared.scheduleBackups(for: alarm) }
    }
}
