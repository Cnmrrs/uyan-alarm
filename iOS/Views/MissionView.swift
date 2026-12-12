import SwiftUI

/// Alarm çalarken açılan tam ekran görev. Kapatma butonu yok: tek çıkış yolu görevi bitirmek (ya da ertelemek).
struct MissionView: View {
    @EnvironmentObject private var mission: MissionController
    @ObservedObject private var steps = MissionController.shared.steps
    @State private var input = ""
    @State private var pulse = false
    @State private var shake: CGFloat = 0
    @State private var revealed = true
    @FocusState private var textFocused: Bool

    var body: some View {
        ZStack {
            background
            if let state = mission.state {
                VStack(spacing: 14) {
                    header(state)
                    if state.phase == .walk {
                        Spacer()
                        walkCard(state)
                        Spacer()
                    } else {
                        Spacer(minLength: 0)
                        challengeCard(state)
                        Spacer(minLength: 0)
                        if state.current.usesNumberPad {
                            Keypad(
                                onDigit: { digit in
                                    mission.registerInteraction()
                                    if input.count < 12 { input.append(digit) }
                                },
                                onDelete: {
                                    mission.registerInteraction()
                                    if !input.isEmpty { input.removeLast() }
                                },
                                onSubmit: submit
                            )
                            .disabled(state.current.kind == .memory && revealed)
                            .opacity(state.current.kind == .memory && revealed ? 0.4 : 1)
                        }
                        bottomButtons(state)
                    }
                }
                .padding()
                .task(id: state.current.id) { await prepare(for: state.current) }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private var background: some View {
        let level = mission.level
        return LinearGradient(
            colors: [Color.red.opacity(0.35 + 0.55 * level * (pulse ? 1 : 0.6)), .black],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.5), value: level)
    }

    private func header(_ state: MissionController.State) -> some View {
        VStack(spacing: 6) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: 48, weight: .thin, design: .rounded))
                    .monospacedDigit()
            }
            HStack(spacing: 6) {
                Text(state.isTest ? "Deneme modu" : state.alarm.label)
                if state.snoozeCount > 0 {
                    Text("· \(state.snoozeCount). erteleme 🔥").foregroundStyle(.orange)
                }
            }
            .font(.headline)
            .foregroundStyle(.secondary)

            HStack(spacing: 4) {
                ForEach(0..<state.total, id: \.self) { index in
                    Capsule()
                        .fill(index < state.solved ? Color.green : Color.white.opacity(0.25))
                        .frame(height: 8)
                }
                if state.alarm.requireWalk {
                    Image(systemName: "figure.walk")
                        .font(.caption)
                        .foregroundStyle(state.phase == .walk ? .green : .secondary)
                }
            }
            .animation(.spring, value: state.solved)

            HStack {
                Label("\(state.solved)/\(state.total) · \(state.difficulty.title)", systemImage: "checkmark.circle")
                Spacer()
                Label("%\(Int((mission.level * 100).rounded()))",
                      systemImage: mission.level > 0.6 ? "speaker.wave.3.fill" : "speaker.wave.1.fill")
                    .foregroundStyle(mission.isIdleBoosted ? .red : .primary)
            }
            .font(.subheadline.monospacedDigit())

            if mission.isIdleBoosted {
                Text("Uyuma! Ses tekrar maksimumda.")
                    .font(.footnote.bold())
                    .foregroundStyle(.red)
            }
        }
    }

    private func challengeCard(_ state: MissionController.State) -> some View {
        let challenge = state.current
        return VStack(spacing: 12) {
            Label(challenge.kind.title, systemImage: challenge.kind.symbol)
                .font(.caption.bold())
                .foregroundStyle(.secondary)

            Text(challenge.kind == .memory && !revealed ? "Hatırladığın sayıyı yaz" : challenge.instruction)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Group {
                if challenge.kind == .memory && !revealed {
                    Image(systemName: "eye.slash").font(.system(size: 40))
                } else {
                    Text(challenge.prompt)
                        .font(promptFont(for: challenge))
                        .minimumScaleFactor(0.4)
                        .multilineTextAlignment(.center)
                        .textSelection(.disabled)
                }
            }
            .id(challenge.id)
            .transition(.push(from: .trailing))

            if challenge.usesNumberPad {
                Text(input.isEmpty ? "?" : input)
                    .font(.system(size: 42, weight: .semibold, design: .monospaced))
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(feedbackColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(feedbackColor, lineWidth: 2))
                    .modifier(ShakeEffect(amount: shake))
            } else {
                TextField("Buraya yaz…", text: $input, axis: .vertical)
                    .font(.title3)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.default)
                    .submitLabel(.done)
                    .focused($textFocused)
                    .padding(12)
                    .background(feedbackColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(feedbackColor, lineWidth: 2))
                    .modifier(ShakeEffect(amount: shake))
                    .onChange(of: input) { _, newValue in
                        mission.registerInteraction()
                        if newValue.contains("\n") {
                            input = newValue.replacingOccurrences(of: "\n", with: "")
                            submit()
                        }
                    }
                Button(action: submit) {
                    Label("Gönder", systemImage: "checkmark")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .animation(.spring(duration: 0.35), value: challenge.id)
    }

    private func walkCard(_ state: MissionController.State) -> some View {
        let target = max(1, state.alarm.walkSteps)
        let progress = min(1, Double(steps.steps) / Double(target))
        return VStack(spacing: 18) {
            Image(systemName: "figure.walk")
                .font(.system(size: 64))
                .symbolEffect(.bounce, options: .repeating)
            Text("Sorular bitti! Şimdi kalk ve yürü.")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            ZStack {
                Circle().stroke(Color.white.opacity(0.15), lineWidth: 14)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring, value: progress)
                VStack {
                    Text("\(steps.steps)")
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("/ \(target) adım").foregroundStyle(.secondary)
                }
            }
            .frame(width: 200, height: 200)
            Text("Telefonu elinde ya da cebinde tut.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let error = steps.errorText {
                Text(error).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center)
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }

    private func bottomButtons(_ state: MissionController.State) -> some View {
        HStack {
            Button {
                input = ""
                mission.skipQuestion()
            } label: {
                Label("Soruyu değiştir (−1)", systemImage: "arrow.triangle.2.circlepath")
                    .font(.footnote)
            }
            .buttonStyle(.bordered)

            Spacer()

            if state.canSnooze {
                Button {
                    Task { await mission.snooze(ownerID: state.alarm.id) }
                } label: {
                    Label("Ertele \(state.alarm.snoozeMinutes) dk (\(state.snoozesLeft))", systemImage: "flame.fill")
                        .font(.footnote.bold())
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
        }
    }

    private func promptFont(for challenge: Challenge) -> Font {
        switch challenge.kind {
        case .typing: return .system(size: 22, weight: .semibold, design: .serif)
        case .memory: return .system(size: 46, weight: .bold, design: .monospaced)
        case .unscramble: return .system(size: 34, weight: .bold, design: .rounded)
        case .math: return .system(size: 40, weight: .bold, design: .rounded)
        }
    }

    private var feedbackColor: Color {
        switch mission.feedback {
        case .none: return .white.opacity(0.4)
        case .correct: return .green
        case .wrong: return .red
        }
    }

    /// Her yeni soruda: girişi temizle, hafıza sorusunu süre dolunca gizle, klavyeyi aç.
    private func prepare(for challenge: Challenge) async {
        input = ""
        revealed = true
        textFocused = !challenge.usesNumberPad
        if let seconds = challenge.revealSeconds {
            try? await Task.sleep(for: .seconds(seconds))
            withAnimation { revealed = false }
        }
    }

    private func submit() {
        guard let state = mission.state else { return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            mission.registerInteraction()
            return
        }
        let wasWrong = !state.current.check(text)
        mission.submit(text)
        if !(wasWrong && state.current.kind == .typing) { input = "" }
        if wasWrong {
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
        }
    }
}

struct Keypad: View {
    let onDigit: (String) -> Void
    let onDelete: () -> Void
    let onSubmit: () -> Void

    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["⌫", "0", "✓"]]

    var body: some View {
        VStack(spacing: 10) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            switch key {
                            case "⌫": onDelete()
                            case "✓": onSubmit()
                            default: onDigit(key)
                            }
                        } label: {
                            Group {
                                if key == "⌫" {
                                    Image(systemName: "delete.left")
                                } else if key == "✓" {
                                    Image(systemName: "checkmark")
                                } else {
                                    Text(key)
                                }
                            }
                            .font(.system(size: 30, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(key == "✓" ? Color.green : Color.white.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 16))
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct ShakeEffect: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 12 * sin(amount * .pi * 6), y: 0))
    }
}
