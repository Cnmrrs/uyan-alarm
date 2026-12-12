import Foundation
import CoreMotion

/// "Kalkış" görevi: belirli sayıda adım atılana kadar alarm kapanmaz.
@MainActor
final class StepCounter: ObservableObject {
    @Published private(set) var steps = 0
    @Published private(set) var isAvailable = CMPedometer.isStepCountingAvailable()
    @Published private(set) var errorText: String?

    private let pedometer = CMPedometer()

    func start() {
        steps = 0
        errorText = nil
        guard CMPedometer.isStepCountingAvailable() else {
            isAvailable = false
            return
        }
        pedometer.startUpdates(from: Date()) { [weak self] data, error in
            Task { @MainActor in
                guard let self else { return }
                if let data { self.steps = data.numberOfSteps.intValue }
                if error != nil {
                    self.errorText = "Adım sayılamıyor. Ayarlar > Gizlilik > Hareket ve Fitness iznini kontrol et."
                }
            }
        }
    }

    func stop() {
        pedometer.stopUpdates()
    }
}
