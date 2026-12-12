import Foundation
import SwiftUI

/// Alarmları saklar, AlarmKit'e kurar ve saate senkronize eder.
@MainActor
final class AlarmStore: ObservableObject {
    static let shared = AlarmStore()

    @Published private(set) var alarms: [AlarmItem] = []
    @Published var lastError: String?

    private let storageKey = "alarms.v1"

    private init() {
        load()
    }

    func alarm(id: UUID?) -> AlarmItem? {
        guard let id else { return nil }
        return alarms.first { $0.id == id }
    }

    func upsert(_ item: AlarmItem) {
        var item = item
        item.pruneOverrides()
        if let index = alarms.firstIndex(where: { $0.id == item.id }) {
            alarms[index] = item
        } else {
            alarms.append(item)
        }
        saveAndSync()
    }

    func setEnabled(_ enabled: Bool, for id: UUID) {
        guard var item = alarm(id: id) else { return }
        item.isEnabled = enabled
        if enabled, item.kind == .once, item.onceDate <= Date() {
            // Geçmiş tek seferlik alarm tekrar açılınca aynı saatte bir sonraki güne taşınır.
            let parts = Calendar.current.dateComponents([.hour, .minute], from: item.onceDate)
            item.onceDate = Calendar.current.nextDate(after: Date(), matching: parts, matchingPolicy: .nextTime) ?? item.onceDate
        }
        upsert(item)
    }

    func delete(at offsets: IndexSet) {
        alarms.remove(atOffsets: offsets)
        saveAndSync()
    }

    func delete(_ item: AlarmItem) {
        alarms.removeAll { $0.id == item.id }
        saveAndSync()
    }

    /// Tek seferlik alarm görev bitince kapatılır.
    func markFired(_ id: UUID) {
        if let index = alarms.firstIndex(where: { $0.id == id }), alarms[index].kind == .once {
            alarms[index].isEnabled = false
        }
        saveAndSync()
    }

    /// AlarmKit'teki 14 günlük pencereyi günceller (uygulama her açıldığında çağrılır).
    func resync() {
        Task {
            do {
                try await AlarmScheduler.shared.sync(alarms)
                lastError = nil
            } catch {
                lastError = "Alarm kurulamadı: \(error.localizedDescription)"
            }
        }
    }

    private func saveAndSync() {
        alarms.sort { ($0.nextFireDate() ?? .distantFuture) < ($1.nextFireDate() ?? .distantFuture) }
        if let data = try? JSONEncoder().encode(alarms) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        PhoneConnectivity.shared.push(alarms)
        resync()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([AlarmItem].self, from: data) else { return }
        alarms = decoded
    }
}
