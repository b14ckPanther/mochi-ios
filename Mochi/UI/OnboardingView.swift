import SwiftUI

/// First launch: Mochi drops in, blooms, waves and says hello, then shrinks into place above two
/// short pages. Tap anywhere to skip. With Reduce Motion it is a plain crossfade.
struct OnboardingView: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var vSize
    @State private var runtime = MochiStock.shared.intro ?? MochiStock.shared.home ?? MochiRuntime()
    @State private var mood: MochiMood = .idle
    @State private var phase: Phase = .intro
    @State private var line = ""
    @State private var shown = 0
    @State private var page = 0
    @State private var mochiVisible = false
    @State private var script: Task<Void, Never>?

    enum Phase { case intro, pages }

    static let hello = "Hi, I'm Mochi."
    static let pitch = "I'll help you get ready for coding tests."

    private let pages: [(title: String, body: String)] = [
        ("Five cards a day.", "Predict the output, spot the bug, pick the complexity. About two minutes."),
        ("Keep the streak.", "Answer three cards a day to keep your flame going. Pet me whenever you like."),
    ]

    var body: some View {
        ZStack {
            StageBackground()
            layout
        }
        .contentShape(.rect)
        .onTapGesture { if phase == .intro { skip() } }
        .onAppear { if MochiStock.shared.revealed { play() } }
        .onChange(of: MochiStock.shared.revealed) { _, r in if r { play() } }
        .onDisappear { script?.cancel() }
        .onChange(of: page) { _, p in mood = p == 0 ? .happy : .laugh }
        .accessibilityAction(named: "Skip intro") { skip() }
    }

    @ViewBuilder private var layout: some View {
        let intro = phase == .intro
        if vSize == .compact {
            HStack(spacing: 0) {
                mochi.frame(maxWidth: .infinity)
                if !intro { pagesPanel.frame(maxWidth: 420).transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity)) }
            }
        } else {
            VStack(spacing: 0) {
                mochi.frame(maxHeight: .infinity)
                if !intro { pagesPanel.transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)) }
            }
        }
    }

    private var mochi: some View {
        ZStack(alignment: .top) {
            MochiView(runtime: runtime, mood: mood, level: 1, zoom: phase == .intro ? 0.95 : 1.05)
                .opacity(mochiVisible ? 1 : 0)
                .accessibilityHidden(true)
            if !line.isEmpty {
                Text(String(line.prefix(shown)))
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22).padding(.vertical, 16)
                    .frame(maxWidth: 360)
                    .glassEffect(.regular, in: .rect(cornerRadius: 26))
                    .padding(.top, phase == .intro ? 70 : 16)
                    .padding(.horizontal, 24)
                    .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .bottom)))
                    .accessibilityLabel(line)
            }
            if phase == .intro {
                Text("Tap to skip")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 24)
                    .opacity(mochiVisible ? 0.8 : 0)
                    .accessibilityHidden(true)
            }
        }
    }

    private var pagesPanel: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in
                    VStack(spacing: 12) {
                        Text(pages[i].title).font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
                        Text(pages[i].body).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 32)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .frame(height: 250)
            Button(page < pages.count - 1 ? "Next" : "Start") {
                Haptics.tap()
                if page < pages.count - 1 { withAnimation { page += 1 } } else { done() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .frame(maxWidth: 520)
        }
    }

    // MARK: the script

    private func play() {
        runtime.onEvent = { Haptics.mochi($0); Sound.mochi($0) }
        if reduceMotion {
            script = Task {
                withAnimation(.easeInOut(duration: 0.5)) { mochiVisible = true }
                say(Self.hello, typed: false)
                mood = .happy
                try? await Task.sleep(for: .seconds(1.4))
                say(Self.pitch, typed: false)
                try? await Task.sleep(for: .seconds(2))
                finish()
            }
            return
        }
        runtime.send { $0.dropIn() }
        script = Task {
            // first frame: Mochi is above the screen, so showing the view now cannot flash
            try? await Task.sleep(for: .milliseconds(60))
            mochiVisible = true
            try? await Task.sleep(for: .milliseconds(1250))
            guard !Task.isCancelled else { return }
            runtime.send { $0.wave() }
            mood = .talking
            say(Self.hello, typed: true)
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            say(Self.pitch, typed: true)
            try? await Task.sleep(for: .milliseconds(2300))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func say(_ s: String, typed: Bool) {
        withAnimation(.spring(duration: 0.35)) { line = s }
        shown = typed ? 0 : s.count
        guard typed else { return }
        Task {
            for i in 1 ... s.count {
                guard line == s else { return }
                shown = i
                try? await Task.sleep(for: .milliseconds(28))
            }
        }
    }

    private func skip() {
        script?.cancel()
        mochiVisible = true
        shown = line.count
        finish()
    }

    private func finish() {
        guard phase == .intro else { return }
        mood = .happy
        withAnimation(reduceMotion ? .easeInOut(duration: 0.4) : .spring(duration: 0.7, bounce: 0.18)) {
            phase = .pages
            line = Self.pitch
            shown = line.count
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation(.easeOut(duration: 0.4)) { line = "" }
        }
    }
}
