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
        if let index = alarms.firstIndex(where: { $0.id == item.id }) {
            alarms[index] = item
        } else {
            alarms.append(item)
        }
        sortAndSave()
        Task { await apply(item) }
    }

    func setEnabled(_ enabled: Bool, for id: UUID) {
        guard var item = alarm(id: id) else { return }
        item.isEnabled = enabled
        upsert(item)
    }

    func delete(at offsets: IndexSet) {
        let removed = offsets.map { alarms[$0] }
        alarms.remove(atOffsets: offsets)
        sortAndSave()
        removed.forEach { AlarmScheduler.shared.cancel(id: $0.id) }
    }

    func delete(_ item: AlarmItem) {
        guard let index = alarms.firstIndex(where: { $0.id == item.id }) else { return }
        delete(at: IndexSet(integer: index))
    }

    /// Tek seferlik alarm görev bitince kapatılır (AlarmKit onu zaten siler).
    func markFired(_ id: UUID) {
        guard let index = alarms.firstIndex(where: { $0.id == id }), alarms[index].weekdays.isEmpty else { return }
        alarms[index].isEnabled = false
        sortAndSave()
    }

    /// Tüm etkin alarmları AlarmKit'e yeniden kurar (yetki verildikten sonra vb.).
    func rescheduleAll() async {
        for item in alarms { await apply(item) }
    }

    private func apply(_ item: AlarmItem) async {
        do {
            try await AlarmScheduler.shared.schedule(item)
            lastError = nil
        } catch {
            lastError = "Alarm kurulamadı: \(error.localizedDescription)"
        }
    }

    private func sortAndSave() {
        alarms.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        if let data = try? JSONEncoder().encode(alarms) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
        PhoneConnectivity.shared.push(alarms)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([AlarmItem].self, from: data) else { return }
        alarms = decoded
    }
}
