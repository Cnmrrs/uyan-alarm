import SwiftUI

/// Alarm çalarken açılan tam ekran görev. Kapatma butonu yok: tek çıkış yolu soruları çözmek.
struct MissionView: View {
    @EnvironmentObject private var mission: MissionController
    @State private var input = ""
    @State private var pulse = false
    @State private var shake: CGFloat = 0

    var body: some View {
        ZStack {
            background
            if let state = mission.state {
                VStack(spacing: 18) {
                    header(state)
                    Spacer(minLength: 0)
                    challengeCard(state)
                    Spacer(minLength: 0)
                    Keypad(
                        onDigit: { digit in
                            mission.registerInteraction()
                            if input.count < 7 { input.append(digit) }
                        },
                        onDelete: {
                            mission.registerInteraction()
                            if !input.isEmpty { input.removeLast() }
                        },
                        onSubmit: submit
                    )
                }
                .padding()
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
        VStack(spacing: 8) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.system(size: 54, weight: .thin, design: .rounded))
                    .monospacedDigit()
            }
            Text(state.isTest ? "Deneme modu" : state.alarm.label)
                .font(.headline)
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ForEach(0..<state.total, id: \.self) { index in
                    Capsule()
                        .fill(index < state.solved ? Color.green : Color.white.opacity(0.25))
                        .frame(height: 8)
                }
            }
            .animation(.spring, value: state.solved)

            HStack {
                Label("\(state.solved)/\(state.total)", systemImage: "checkmark.circle")
                Spacer()
                Label("%\(Int((mission.level * 100).rounded()))", systemImage: mission.level > 0.6 ? "speaker.wave.3.fill" : "speaker.wave.1.fill")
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
        VStack(spacing: 14) {
            Text(state.current.prompt)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.4)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .id(state.current.id)
                .transition(.push(from: .trailing))

            Text(input.isEmpty ? "?" : input)
                .font(.system(size: 48, weight: .semibold, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 70)
                .background(feedbackColor.opacity(0.35), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(feedbackColor, lineWidth: 2))
                .modifier(ShakeEffect(amount: shake))
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .animation(.spring(duration: 0.35), value: state.current.id)
    }

    private var feedbackColor: Color {
        switch mission.feedback {
        case .none: return .white.opacity(0.4)
        case .correct: return .green
        case .wrong: return .red
        }
    }

    private func submit() {
        guard let value = Int(input), let state = mission.state else {
            mission.registerInteraction()
            return
        }
        let wasWrong = value != state.current.answer
        mission.submit(value)
        input = ""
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
