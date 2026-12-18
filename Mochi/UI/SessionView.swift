import SwiftUI

/// Plays a set of cards one at a time, with Mochi reacting to each answer.
struct SessionView: View {
    let title: String
    let cards: [PracticeCard]
    var start = 0
    @Environment(Coach.self) private var coach
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var runtime = MochiStock.shared.session ?? MochiRuntime(quality: .small)
    @State private var index = 0
    @State private var picked: Int?
    @State private var results: [Bool] = []
    @State private var mood: MochiMood = .idle
    @State private var moodTask: Task<Void, Never>?
    @State private var line = ""
    @State private var finished = false

    private var card: PracticeCard { cards[min(index, cards.count - 1)] }
    private var answered: Bool { picked != nil }

    var body: some View {
        ZStack {
            StageBackground()
            VStack(spacing: 0) {
                header
                if finished { summary } else { question }
            }
            .frame(maxWidth: 680)
        }
        .onAppear {
            say(opening)
            if start > 0 { index = min(start, cards.count - 1); results = Array(repeating: true, count: index) }
            if let a = UserDefaults.standard.string(forKey: "shotAnswer"), let i = Int(a) {
                Task { try? await Task.sleep(for: .seconds(1)); choose(i == 9 ? card.answer : i) }
            }
        }
    }

    // MARK: parts

    private var header: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Close")
                progressBar
                Text(finished ? "Done" : "\(index + 1) of \(cards.count)")
                    .font(.subheadline.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 52, alignment: .trailing)
            }
            .padding(.horizontal)
            .padding(.top, 8)
            ZStack(alignment: .bottom) {
                MochiView(runtime: runtime, mood: mood, level: coach.stats.level, zoom: 1.0)
                    .frame(height: finished ? 280 : 170)
                    .accessibilityHidden(true)
                if !line.isEmpty {
                    Text(line)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                        .id(line)
                        .offset(y: 8)
                }
            }
            .animation(.spring(duration: 0.45), value: finished)
        }
    }

    private var progressBar: some View {
        HStack(spacing: 5) {
            ForEach(cards.indices, id: \.self) { i in
                Capsule()
                    .fill(color(for: i))
                    .frame(height: 6)
            }
        }
        .animation(.spring(duration: 0.35), value: results)
        .accessibilityElement()
        .accessibilityLabel("Card \(min(index + 1, cards.count)) of \(cards.count)")
    }

    private func color(for i: Int) -> Color {
        if i < results.count { return results[i] ? Color.mochi : Color.bad.opacity(0.75) }
        return i == index && !finished ? Color.primary.opacity(0.35) : Color.primary.opacity(0.12)
    }

    private var question: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Label(card.kind.label.uppercased(), systemImage: card.kind.symbol)
                        .font(.caption.weight(.semibold))
                        .tracking(0.8)
                        .foregroundStyle(Color.mochiText)
                    Text(md(card.prompt))
                        .font(.title3.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if card.kind == .bug {
                        BugCode(card: card, picked: $picked, onPick: choose)
                    } else {
                        if let code = card.code { CodeBlock(code: code, wrap: true) }
                        VStack(spacing: 10) {
                            ForEach(Array(card.options.enumerated()), id: \.offset) { i, o in
                                OptionButton(text: o, number: i + 1, state: state(of: i), monospaced: card.kind == .predict || card.kind == .complexity) { choose(i) }
                            }
                        }
                    }
                    if answered { explanation.id("why").transition(.move(edge: .bottom).combined(with: .opacity)) }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 24)
                .id(index)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: answered) { _, a in
                guard a else { return }
                Task { try? await Task.sleep(for: .milliseconds(150)); withAnimation(.spring(duration: 0.5)) { proxy.scrollTo("why", anchor: .bottom) } }
            }
            }
            if answered {
                Button(index + 1 < cards.count ? "Next" : "Finish", action: next)
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.4), value: answered)
        .animation(.spring(duration: 0.45), value: index)
    }

    private var explanation: some View {
        let right = picked == card.answer
        return VStack(alignment: .leading, spacing: 10) {
            Label(right ? "Right" : "Not quite", systemImage: right ? "checkmark.circle.fill" : "arrow.uturn.backward.circle.fill")
                .font(.headline)
                .foregroundStyle(right ? Color.good : Color.bad)
            if let fix = card.fix, card.kind == .bug {
                Text("Fix")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                CodeBlock(code: fix, wrap: true)
            }
            Text(md(card.why)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 18, style: .continuous))
    }

    private var summary: some View {
        let right = results.filter { $0 }.count
        return VStack(spacing: 14) {
            Spacer(minLength: 8)
            Text("\(right) of \(cards.count) right")
                .font(.largeTitle.weight(.bold))
                .contentTransition(.numericText())
            Text(summaryLine(right))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if coach.stats.streak > 0 {
                Label("\(coach.stats.streak) day streak", systemImage: "flame.fill")
                    .font(.headline)
                    .foregroundStyle(Color.mochiText)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
            }
            Spacer()
            Button("Done") { dismiss() }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
        }
    }

    // MARK: logic

    private func state(of i: Int) -> OptionButton.State {
        guard let p = picked else { return .open }
        if i == card.answer { return .right }
        if i == p { return .wrong }
        return .dim
    }

    private func choose(_ i: Int) {
        guard picked == nil else { return }
        let right = i == card.answer
        withAnimation(.spring(duration: 0.35)) {
            picked = i
            results.append(right)
        }
        coach.record(card, correct: right)
        Haptics.answer(right); Sound.answer(right)
        let streak = results.reversed().prefix { $0 }.count
        if right {
            react(streak >= 3 ? .laugh : .happy, for: 2.4)
            say(streak >= 3 ? "On a roll." : ["Nice.", "Yes.", "That's it.", "Good eye."].randomElement()!)
        } else {
            react(.encourage, for: 2.2)
            say(["Close. Here's why.", "Tricky one.", "Good try. Read this."].randomElement()!)
        }
        AccessibilityNotification.Announcement(right ? "Right." : "Not quite. \(card.why)").post()
    }

    private func next() {
        Haptics.tap()
        if index + 1 < cards.count {
            withAnimation(.spring(duration: 0.45)) {
                index += 1
                picked = nil
            }
            say("")
        } else {
            withAnimation(.spring(duration: 0.5)) { finished = true }
            let right = results.filter { $0 }.count
            react(right * 2 >= cards.count ? .celebrate : .encourage, for: 3)
            say(right == cards.count ? "Perfect set!" : right * 2 >= cards.count ? "Nicely done." : "That's practice. It sticks.")
        }
    }

    private func react(_ m: MochiMood, for seconds: Double) {
        moodTask?.cancel()
        mood = m
        moodTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { mood = .idle }
        }
    }

    private func say(_ s: String) {
        withAnimation(.spring(duration: 0.35)) { line = s }
    }

    private var opening: String { "\(cards.count) cards. Take your time." }

    private func summaryLine(_ right: Int) -> String {
        if right == cards.count { return "Every one. Tomorrow brings a new pattern." }
        if right * 2 >= cards.count { return "Good work. The ones you missed will come back." }
        return "Misses are how it sticks. Try this pattern again tomorrow."
    }
}

/// One answer choice.
struct OptionButton: View {
    enum State { case open, right, wrong, dim }
    let text: String
    let number: Int
    let state: State
    var monospaced = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(md(text))
                    .font(monospaced ? .system(.body, design: .monospaced) : .body)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                switch state {
                case .right: Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.good)
                case .wrong: Image(systemName: "xmark.circle.fill").foregroundStyle(Color.bad)
                default: EmptyView()
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .frame(minHeight: 54)
            .background(fill, in: .rect(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(stroke, lineWidth: state == .open ? 1 : 2))
            .opacity(state == .dim ? 0.5 : 1)
            .contentShape(.rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .disabled(state != .open)
        .hoverEffect(.lift)
        .keyboardShortcut(KeyEquivalent(Character("\(min(number, 9))")), modifiers: [])
        .accessibilityLabel(Text(md(text)))
        .accessibilityValue(state == .right ? "Correct answer" : state == .wrong ? "Your answer, wrong" : "")
        .accessibilityHint(state == .open ? "Choose this answer" : "")
    }

    private var fill: Color {
        switch state {
        case .right: Color.good.opacity(0.14)
        case .wrong: Color.bad.opacity(0.12)
        default: Color(uiColor: .secondarySystemGroupedBackground).opacity(0.9)
        }
    }
    private var stroke: Color {
        switch state {
        case .right: Color.good
        case .wrong: Color.bad
        default: Color.primary.opacity(0.08)
        }
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// The code of a "spot the bug" card, where each line is a choice.
struct BugCode: View {
    let card: PracticeCard
    @Binding var picked: Int?
    let onPick: (Int) -> Void

    @ScaledMetric(relativeTo: .callout) private var preferred: CGFloat = 15

    var body: some View {
        let lines = card.codeLines.filter { !$0.hasPrefix("from ") && !$0.hasPrefix("import ") }
        let skipped = card.codeLines.count - lines.count
        let longest = CGFloat(lines.map { $0.count + 4 }.max() ?? 40)
        GeometryReader { geo in
            // shrink the font until the longest line fits, so code never scrolls sideways
            let size = max(12, min(preferred, (geo.size.width - 36) / (longest * 0.61)))
            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(lines.enumerated()), id: \.offset) { j, l in
                    let i = j + skipped
                    if l.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(" ").padding(.vertical, 2).accessibilityHidden(true)
                    } else {
                        Button { onPick(i) } label: {
                            HStack(spacing: 8) {
                                Text("\(j + 1)").foregroundStyle(.tertiary).frame(minWidth: size * 1.2, alignment: .trailing)
                                Text(Python.highlight(l)).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 7)
                            .background(bg(i), in: .rect(cornerRadius: 8, style: .continuous))
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .disabled(picked != nil)
                        .hoverEffect(.highlight)
                        .accessibilityLabel("Line \(j + 1): \(l.trimmingCharacters(in: .whitespaces))")
                        .accessibilityValue(picked == nil ? "" : i == card.answer ? "The buggy line" : i == picked ? "Your pick" : "")
                    }
                }
            }
            .font(.system(size: size, design: .monospaced))
            .padding(8)
            .background(Color.codeBackground, in: .rect(cornerRadius: 14, style: .continuous))
            .background(GeometryReader { g in Color.clear.preference(key: HeightKey.self, value: g.size.height) })
        }
        .frame(height: height)
        .onPreferenceChange(HeightKey.self) { height = $0 }
    }

    @State private var height: CGFloat = 300

    private func bg(_ i: Int) -> Color {
        guard let p = picked else { return .clear }
        if i == card.answer { return Color.good.opacity(0.2) }
        if i == p { return Color.bad.opacity(0.18) }
        return .clear
    }
}

private struct HeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
