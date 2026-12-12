import Foundation
import AVFoundation
import CoreHaptics
import AudioToolbox
import MediaPlayer
import UIKit

/// Uygulama içi alarm motoru: döngüdeki yüksek ses + Core Haptics ile sürekli güçlü titreşim.
/// `setLevel(_:)` ile ikisi birlikte kısılır.
@MainActor
final class RingingEngine {
    private var player: AVAudioPlayer?
    private var hapticEngine: CHHapticEngine?
    private var hapticPlayer: CHHapticAdvancedPatternPlayer?
    private var buzzTimer: Timer?
    private var level: Double = 1
    private var isRunning = false
    private var interruptionObserver: NSObjectProtocol?

    // MARK: Başlat / durdur

    func start(soundID: String, forceMaxVolume: Bool) {
        stop()
        isRunning = true
        UIApplication.shared.isIdleTimerDisabled = true

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)

        if forceMaxVolume {
            SystemVolume.set(1.0)
        }

        if let url = AlarmSound.with(id: soundID).url {
            player = try? AVAudioPlayer(contentsOf: url)
            player?.numberOfLoops = -1
            player?.volume = 1
            player?.prepareToPlay()
            player?.play()
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Arama vb. sonrası çalmaya devam et.
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                try? AVAudioSession.sharedInstance().setActive(true)
                self.player?.play()
                self.restartHaptics()
            }
        }

        startHaptics()
        setLevel(1)
    }

    func stop() {
        isRunning = false
        UIApplication.shared.isIdleTimerDisabled = false
        player?.stop()
        player = nil
        try? hapticPlayer?.stop(atTime: CHHapticTimeImmediate)
        hapticPlayer = nil
        hapticEngine?.stop()
        hapticEngine = nil
        buzzTimer?.invalidate()
        buzzTimer = nil
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        interruptionObserver = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Şiddet

    /// 0...1 arası. Ses seviyesi, titreşim gücü ve titreşim sıklığı birlikte değişir.
    func setLevel(_ newLevel: Double) {
        level = min(1, max(0, newLevel))
        // Ses: algılanan yükseklik logaritmik olduğu için karesel eğri kullanılır.
        player?.setVolume(Float(level * level), fadeDuration: 0.5)

        try? hapticPlayer?.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: Float(level), relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: Float(0.4 + 0.6 * level), relativeTime: 0)
        ], atTime: CHHapticTimeImmediate)

        restartBuzzTimer()
    }

    /// Doğru/yanlış cevapta kısa ek titreşim.
    func pulseFeedback(success: Bool) {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(success ? .success : .error)
    }

    // MARK: Core Haptics

    private func startHaptics() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            engine.resetHandler = { [weak self] in
                Task { @MainActor in self?.restartHaptics() }
            }
            engine.stoppedHandler = { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.isRunning else { return }
                    self.restartHaptics()
                }
            }
            try engine.start()
            hapticEngine = engine

            let player = try engine.makeAdvancedPlayer(with: Self.alarmPattern())
            player.loopEnabled = true
            try player.start(atTime: CHHapticTimeImmediate)
            hapticPlayer = player
        } catch {
            hapticEngine = nil
            hapticPlayer = nil
        }
    }

    private func restartHaptics() {
        guard isRunning else { return }
        try? hapticPlayer?.stop(atTime: CHHapticTimeImmediate)
        hapticEngine?.stop()
        hapticPlayer = nil
        hapticEngine = nil
        startHaptics()
        setLevel(level)
    }

    /// 1 saniyelik desen: 0.75 sn tam güç sürekli titreşim + üstüne sert vuruşlar, sonra kısa boşluk.
    private static func alarmPattern() throws -> CHHapticPattern {
        let full = CHHapticEventParameter(parameterID: .hapticIntensity, value: 1.0)
        let sharp = CHHapticEventParameter(parameterID: .hapticSharpness, value: 1.0)
        var events = [
            CHHapticEvent(eventType: .hapticContinuous, parameters: [full, sharp], relativeTime: 0, duration: 0.75)
        ]
        for t in stride(from: 0.0, to: 0.75, by: 0.125) {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [full, sharp], relativeTime: t))
        }
        // Döngünün süresini 1 sn'ye sabitlemek için sessiz bir olay.
        events.append(CHHapticEvent(eventType: .hapticTransient,
                                    parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.0)],
                                    relativeTime: 0.99))
        return try CHHapticPattern(events: events, parameters: [])
    }

    // MARK: Klasik titreşim (Core Haptics'e ek, ya da desteklenmiyorsa tek başına)

    private func restartBuzzTimer() {
        buzzTimer?.invalidate()
        guard isRunning else { return }
        // Tam güçte 0.6 sn'de bir, şiddet düştükçe 4 sn'ye kadar seyrekleşir.
        let interval = 0.6 + (1 - level) * 3.4
        buzzTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
    }
}

/// Alarm başlarken sistem ses seviyesini yükseltir (MPVolumeView'ün gizli kaydırıcısı ile).
enum SystemVolume {
    @MainActor
    static func set(_ value: Float) {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) else { return }

        let volumeView = MPVolumeView(frame: CGRect(x: -3000, y: -3000, width: 10, height: 10))
        window.addSubview(volumeView)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if let slider = volumeView.subviews.compactMap({ $0 as? UISlider }).first {
                slider.value = value
                slider.sendActions(for: .valueChanged)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                volumeView.removeFromSuperview()
            }
        }
    }
}
