import SwiftUI

struct AlarmListView: View {
    @EnvironmentObject private var store: AlarmStore
    @EnvironmentObject private var mission: MissionController
    @State private var editing: AlarmItem?
    @State private var authorized = AlarmScheduler.shared.isAuthorized
    @State private var denied = AlarmScheduler.shared.isDenied

    var body: some View {
        NavigationStack {
            List {
                if !authorized {
                    Section {
                        permissionBanner
                    }
                }

                if let error = store.lastError {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    if store.alarms.isEmpty {
                        ContentUnavailableView("Henüz alarm yok",
                                               systemImage: "alarm",
                                               description: Text("Sağ üstteki + ile ilk alarmını kur."))
                    }
                    ForEach(store.alarms) { alarm in
                        AlarmRow(alarm: alarm) { enabled in
                            store.setEnabled(enabled, for: alarm.id)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editing = alarm }
                    }
                    .onDelete(perform: store.delete)
                } footer: {
                    Text("Alarm çaldığında kapatmak için soruları çözmen gerekir. Her doğru cevapta ses ve titreşim azalır; boş durursan tekrar maksimuma çıkar. Ertelersen bir sonraki çalış daha sert olur. Uygulamayı en az haftada bir aç: alarmlar 14 gün ileriye kadar kurulur.")
                }

                Section {
                    Button {
                        mission.begin(ownerID: store.alarms.first?.id, isTest: true)
                    } label: {
                        Label("Görevi şimdi dene", systemImage: "play.circle.fill")
                    }
                }
            }
            .navigationTitle("Uyan!")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        editing = AlarmItem()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $editing) { alarm in
                AlarmEditView(alarm: alarm, isNew: store.alarm(id: alarm.id) == nil)
            }
            .task {
                authorized = await AlarmScheduler.shared.requestAuthorization()
                denied = AlarmScheduler.shared.isDenied
                if authorized { store.resync() }
            }
        }
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Alarm izni gerekli", systemImage: "bell.badge.slash.fill")
                .font(.headline)
                .foregroundStyle(.red)
            Text(denied
                 ? "Alarmların sessiz modda bile çalması için Ayarlar > Uyan! bölümünden Alarmlar iznini aç."
                 : "Alarmların sessiz modda ve odak modunda bile çalması için izin ver.")
                .font(.subheadline)
            Button(denied ? "Ayarları Aç" : "İzin Ver") {
                if denied {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } else {
                    Task {
                        authorized = await AlarmScheduler.shared.requestAuthorization()
                        denied = AlarmScheduler.shared.isDenied
                        if authorized { store.resync() }
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
        .padding(.vertical, 4)
    }
}

private struct AlarmRow: View {
    let alarm: AlarmItem
    let onToggle: (Bool) -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(alarm.timeText)
                        .font(.system(size: 46, weight: .light, design: .rounded))
                        .monospacedDigit()
                    if let next = alarm.nextFireDate() {
                        Text(next.formatted(.relative(presentation: .named)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("\(alarm.label) · \(alarm.scheduleSummary)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Label(AlarmSound.with(id: alarm.soundID).name, systemImage: "speaker.wave.3.fill")
                    Label("\(alarm.questionCount) soru · \(alarm.difficulty.title)", systemImage: "function")
                    if alarm.requireWalk {
                        Label("\(alarm.walkSteps) adım", systemImage: "figure.walk")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer()
            Toggle("", isOn: Binding(get: { alarm.isEnabled }, set: onToggle))
                .labelsHidden()
                .tint(.red)
        }
        .opacity(alarm.isEnabled ? 1 : 0.5)
    }
}
