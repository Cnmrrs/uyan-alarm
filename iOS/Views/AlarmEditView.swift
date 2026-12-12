import SwiftUI
import AVFoundation

struct AlarmEditView: View {
    @EnvironmentObject private var store: AlarmStore
    @Environment(\.dismiss) private var dismiss

    @State private var alarm: AlarmItem
    @State private var preview: AVAudioPlayer?
    @State private var previewingID: String?
    @State private var bulkTime: Date
    @State private var showingOverrideEditor = false
    let isNew: Bool

    init(alarm: AlarmItem, isNew: Bool) {
        _alarm = State(initialValue: alarm)
        let first = alarm.routine.values.first ?? .default
        _bulkTime = State(initialValue: Self.date(from: first))
        self.isNew = isNew
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tür", selection: $alarm.kind) {
                        ForEach(ScheduleKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    TextField("Etiket", text: $alarm.label)
                }

                if alarm.kind == .once {
                    Section("Tarih ve saat") {
                        DatePicker("Ne zaman", selection: $alarm.onceDate, in: Date()...,
                                   displayedComponents: [.date, .hourAndMinute])
                            .datePickerStyle(.graphical)
                    }
                } else {
                    routineSection
                    overridesSection
                }

                challengeSection
                walkSection
                snoozeSection
                soundSection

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
            .sheet(isPresented: $showingOverrideEditor) {
                OverrideEditor(routine: alarm.routine) { key, override in
                    alarm.overrides[key] = override
                }
            }
            .onDisappear { preview?.stop() }
        }
    }

    // MARK: Rutin

    private var routineSection: some View {
        Section {
            ForEach(AlarmItem.weekdayOrder, id: \.self) { day in
                HStack {
                    Toggle(isOn: Binding(
                        get: { alarm.routine[day] != nil },
                        set: { on in alarm.routine[day] = on ? Self.dayTime(from: bulkTime) : nil }
                    )) {
                        Text(Self.longWeekdayNames[day] ?? "")
                    }
                    .toggleStyle(.button)
                    .tint(.red)
                    Spacer()
                    if alarm.routine[day] != nil {
                        DatePicker("", selection: Binding(
                            get: { Self.date(from: alarm.routine[day] ?? .default) },
                            set: { alarm.routine[day] = Self.dayTime(from: $0) }
                        ), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    } else {
                        Text("Kapalı").foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                DatePicker("Hepsine uygula", selection: $bulkTime, displayedComponents: .hourAndMinute)
                Button("Uygula") {
                    let time = Self.dayTime(from: bulkTime)
                    for day in alarm.routine.keys { alarm.routine[day] = time }
                }
                .buttonStyle(.bordered)
            }
        } header: {
            Text("Haftalık rutin")
        } footer: {
            Text("Her gün için ayrı saat seçebilirsin. Gün adına dokunarak o günü açıp kapat.")
        }
    }

    // MARK: Özel günler

    private var overridesSection: some View {
        Section {
            let keys = alarm.overrides.keys.filter { $0 >= AlarmItem.dayKey(Date()) }.sorted()
            ForEach(keys, id: \.self) { key in
                if let override = alarm.overrides[key], let date = AlarmItem.date(fromDayKey: key) {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(date.formatted(.dateTime.day().month(.wide).weekday(.wide)))
                            Text(override.isOff ? "Alarm yok" : "Saat \(override.time.text)")
                                .font(.caption)
                                .foregroundStyle(override.isOff ? .orange : .secondary)
                        }
                        Spacer()
                        Image(systemName: override.isOff ? "bell.slash.fill" : "calendar.badge.clock")
                            .foregroundStyle(override.isOff ? .orange : .red)
                    }
                }
            }
            .onDelete { offsets in
                for index in offsets { alarm.overrides[keys[index]] = nil }
            }
            Button {
                showingOverrideEditor = true
            } label: {
                Label("Özel gün ekle", systemImage: "plus.circle.fill")
            }
        } header: {
            Text("O güne özel")
        } footer: {
            Text("Belirli bir tarihte farklı saatte çalsın ya da hiç çalmasın (tatil, erken toplantı…). Rutinde kapalı bir güne de alarm ekleyebilirsin. Silmek için sola kaydır.")
        }
    }

    // MARK: Görev

    private var challengeSection: some View {
        Section {
            ForEach(ChallengeKind.allCases) { kind in
                let selected = alarm.challengeKinds.contains(kind)
                Button {
                    if selected {
                        if alarm.challengeKinds.count > 1 { alarm.challengeKinds.remove(kind) }
                    } else {
                        alarm.challengeKinds.insert(kind)
                    }
                } label: {
                    HStack {
                        Image(systemName: kind.symbol).frame(width: 28).foregroundStyle(.red)
                        VStack(alignment: .leading) {
                            Text(kind.title).foregroundStyle(.primary)
                            Text(kind.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? .red : .secondary)
                            .font(.title3)
                    }
                }
            }
            Picker("Zorluk", selection: $alarm.difficulty) {
                ForEach(Difficulty.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Stepper("Soru sayısı: \(alarm.questionCount)", value: $alarm.questionCount, in: 1...15)
            Toggle("Yanlış cevapta ceza (ilerleme geri gider)", isOn: $alarm.penalizeWrong)
        } header: {
            Text("Uyanma görevi")
        } footer: {
            Text("Seçtiğin türler karışık sorulur. Apple Watch'ta yalnızca matematik ve hafıza soruları gelir.")
        }
    }

    private var walkSection: some View {
        Section {
            Toggle("Kalkış görevi", isOn: $alarm.requireWalk)
            if alarm.requireWalk {
                Stepper("Adım sayısı: \(alarm.walkSteps)", value: $alarm.walkSteps, in: 10...300, step: 10)
            }
        } footer: {
            Text("Açıksa sorulardan sonra telefonu elinde tutarak belirtilen kadar adım atman gerekir; o zamana kadar alarm kısık sesle çalmaya devam eder.")
        }
    }

    private var snoozeSection: some View {
        Section {
            Toggle("Ertelemeye izin ver", isOn: $alarm.snoozeEnabled)
            if alarm.snoozeEnabled {
                Stepper("Erteleme süresi: \(alarm.snoozeMinutes) dk", value: $alarm.snoozeMinutes, in: 1...30)
                Stepper("En fazla \(alarm.maxSnoozes) kez", value: $alarm.maxSnoozes, in: 1...10)
            }
        } header: {
            Text("Erteleme")
        } footer: {
            Text("Her ertelemede: +2 soru, zorluk bir kademe artar, ses ve titreşim daha az kısılır ve boşta kalma süresi kısalır. Hak bitince alarm 1 dk sonra tekrar çalar.")
        }
    }

    // MARK: Ses

    private var soundSection: some View {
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
            Toggle("Sistem sesini maksimuma çek", isOn: $alarm.forceMaxVolume)
        } header: {
            Text("Alarm sesi")
        } footer: {
            Text("Önizleme kısık çalar; gerçek alarm maksimum seste çalar.")
        }
    }

    // MARK: Yardımcılar

    static let longWeekdayNames = [1: "Pazar", 2: "Pazartesi", 3: "Salı", 4: "Çarşamba", 5: "Perşembe", 6: "Cuma", 7: "Cumartesi"]

    static func date(from time: DayTime) -> Date {
        Calendar.current.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: Date()) ?? Date()
    }

    static func dayTime(from date: Date) -> DayTime {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return DayTime(hour: parts.hour ?? 7, minute: parts.minute ?? 0)
    }

    private func save() {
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

/// Belirli bir tarihe özel ayar ekleme ekranı.
private struct OverrideEditor: View {
    let routine: [Int: DayTime]
    let onSave: (String, DayOverride) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var day = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var isOff = false
    @State private var time = AlarmEditView.date(from: .default)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Tarih", selection: $day, in: Calendar.current.startOfDay(for: Date())...,
                               displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    if let routineTime = routine[Calendar.current.component(.weekday, from: day)] {
                        Text("Rutinde bu gün: \(routineTime.text)").foregroundStyle(.secondary)
                    } else {
                        Text("Rutinde bu gün alarm yok").foregroundStyle(.secondary)
                    }
                }
                Section {
                    Toggle("Bu gün alarm çalmasın", isOn: $isOff)
                    if !isOff {
                        DatePicker("Saat", selection: $time, displayedComponents: .hourAndMinute)
                    }
                }
            }
            .navigationTitle("Özel gün")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ekle") {
                        onSave(AlarmItem.dayKey(day), DayOverride(isOff: isOff, time: AlarmEditView.dayTime(from: time)))
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}
