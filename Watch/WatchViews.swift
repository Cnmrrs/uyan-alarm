import SwiftUI
import WatchKit

struct WatchHomeView: View {
    @EnvironmentObject private var store: WatchStore
    @EnvironmentObject private var alarm: WatchAlarmController

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if let date = alarm.scheduledDate {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Saat alarmı kurulu", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                                .font(.footnote)
                            Text(date, format: .dateTime.weekday(.abbreviated).hour().minute())
                                .font(.title3.monospacedDigit())
                        }
                    } else {
                        Label("Kurulu saat alarmı yok", systemImage: "alarm")
                            .foregroundStyle(.secondary)
                            .font(.footnote)
                    }
                    if let message = alarm.statusMessage {
                        Text(message).font(.caption2).foregroundStyle(.orange)
                    }
                }

                Section("Alarmlar") {
                    if store.alarms.isEmpty {
                        Text("Alarmları iPhone'daki Uyan! uygulamasından kur.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.alarms) { item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.timeText).font(.title3.monospacedDigit())
                                Text("\(item.scheduleSummary) · \(item.questionCount) soru")
                                    .font(.caption2).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: item.isEnabled ? "bell.fill" : "bell.slash")
                                .foregroundStyle(item.isEnabled ? .red : .secondary)
                        }
                    }
                }

                Section {
                    Button {
                        alarm.scheduleTest(alarm: store.nextAlarm?.0 ?? store.alarms.first)
                    } label: {
                        Label("10 sn sonra dene", systemImage: "play.fill")
                    }
                }
            }
            .navigationTitle("Uyan!")
        }
        .onAppear { alarm.reschedule(with: store.alarms) }
    }
}

struct WatchMissionView: View {
    @EnvironmentObject private var alarm: WatchAlarmController
    @State private var input = ""
    @State private var revealed = true

    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", "✓"]]

    var body: some View {
        if let mission = alarm.mission {
            let hidden = mission.current.kind == .memory && !revealed
            VStack(spacing: 3) {
                HStack {
                    Text("\(mission.solved)/\(mission.total)")
                    if mission.snoozeCount > 0 { Text("🔥\(mission.snoozeCount)") }
                    Spacer()
                    Text("%\(Int((alarm.level * 100).rounded()))")
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)

                Text(hidden ? "Sayı neydi?" : mission.current.prompt)
                    .font(.system(.headline, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)

                Text(input.isEmpty ? "?" : input)
                    .font(.system(.title3, design: .monospaced).bold())
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, minHeight: 26)
                    .background(feedbackColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))

                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 3) {
                        ForEach(row, id: \.self) { key in
                            Button {
                                tap(key)
                            } label: {
                                Text(key)
                                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                                    .frame(maxWidth: .infinity, minHeight: 25)
                                    .background(key == "✓" ? Color.green : Color.white.opacity(0.18),
                                                in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .disabled(mission.current.kind == .memory && revealed)
            }
            .padding(.horizontal, 2)
            .background(Color.red.opacity(0.15 + 0.45 * alarm.level).ignoresSafeArea())
            .task(id: mission.current.id) {
                input = ""
                revealed = true
                if let seconds = mission.current.revealSeconds {
                    try? await Task.sleep(for: .seconds(seconds))
                    revealed = false
                }
            }
        }
    }

    private var feedbackColor: Color {
        switch alarm.feedback {
        case .none: return .white.opacity(0.3)
        case .correct: return .green
        case .wrong: return .red
        }
    }

    private func tap(_ key: String) {
        alarm.registerInteraction()
        switch key {
        case "⌫":
            if !input.isEmpty { input.removeLast() }
        case "✓":
            if !input.isEmpty { alarm.submit(input) }
            input = ""
        default:
            if input.count < 12 { input.append(key) }
        }
    }
}
