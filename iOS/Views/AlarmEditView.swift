import SwiftUI
import AVFoundation

struct AlarmEditView: View {
    @EnvironmentObject private var store: AlarmStore
    @Environment(\.dismiss) private var dismiss

    @State private var alarm: AlarmItem
    @State private var time: Date
    @State private var preview: AVAudioPlayer?
    @State private var previewingID: String?
    let isNew: Bool

    init(alarm: AlarmItem, isNew: Bool) {
        _alarm = State(initialValue: alarm)
        _time = State(initialValue: Calendar.current.date(from: DateComponents(hour: alarm.hour, minute: alarm.minute)) ?? Date())
        self.isNew = isNew
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Saat", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                }

                Section("Tekrar") {
                    HStack(spacing: 6) {
                        ForEach(AlarmItem.weekdayOrder, id: \.self) { day in
                            let selected = alarm.weekdays.contains(day)
                            Button {
                                if selected { alarm.weekdays.remove(day) } else { alarm.weekdays.insert(day) }
                            } label: {
                                Text(AlarmItem.shortWeekdayNames[day] ?? "")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .background(selected ? Color.red : Color.gray.opacity(0.2), in: Circle())
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text(alarm.repeatText).foregroundStyle(.secondary)
                }

                Section("Etiket") {
                    TextField("Uyan!", text: $alarm.label)
                }

                Section {
                    ForEach(AlarmSound.all) { sound in
                        HStack {
                            Image(systemName: sound.symbol)
                                .frame(width: 28)
                                .foregroundStyle(.red)
                            Text(sound.name)
                            Spacer()
                            Button {
                                togglePreview(sound)
                            } label: {
                                Image(systemName: previewingID == sound.id ? "stop.circle.fill" : "play.circle")
                                    .font(.title2)
                            }
                            .buttonStyle(.borderless)
                            if alarm.soundID == sound.id {
                                Image(systemName: "checkmark").foregroundStyle(.red).bold()
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { alarm.soundID = sound.id }
                    }
                } header: {
                    Text("Alarm sesi")
                } footer: {
                    Text("Önizleme sesi kısık çalar; gerçek alarm maksimum seste çalar.")
                }

                Section {
                    Picker("Zorluk", selection: $alarm.difficulty) {
                        ForEach(Difficulty.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(example)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                    Stepper("Soru sayısı: \(alarm.questionCount)", value: $alarm.questionCount, in: 1...15)
                    Toggle("Yanlış cevapta ceza (ilerleme geri gider)", isOn: $alarm.penalizeWrong)
                } header: {
                    Text("Uyanma görevi")
                }

                Section {
                    Toggle("Sistem sesini maksimuma çek", isOn: $alarm.forceMaxVolume)
                } footer: {
                    Text("Görev ekranı açıldığında telefonun ses seviyesi otomatik olarak sonuna kadar açılır.")
                }

                if !isNew {
                    Section {
                        Button("Alarmı Sil", role: .destructive) {
                            store.delete(alarm)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isNew ? "Yeni Alarm" : "Alarmı Düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Vazgeç") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") { save() }.bold()
                }
            }
            .onDisappear { preview?.stop() }
        }
    }

    private var example: String {
        let sample = ChallengeGenerator.make(alarm.difficulty)
        return "Örnek: \(sample.prompt) = ?"
    }

    private func save() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        alarm.hour = parts.hour ?? 7
        alarm.minute = parts.minute ?? 0
        alarm.isEnabled = true
        store.upsert(alarm)
        dismiss()
    }

    private func togglePreview(_ sound: AlarmSound) {
        if previewingID == sound.id {
            preview?.stop()
            previewingID = nil
            return
        }
        guard let url = sound.url else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        preview = try? AVAudioPlayer(contentsOf: url)
        preview?.volume = 0.25
        preview?.play()
        previewingID = sound.id
        alarm.soundID = sound.id
        let id = sound.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if previewingID == id {
                preview?.stop()
                previewingID = nil
            }
        }
    }
}
