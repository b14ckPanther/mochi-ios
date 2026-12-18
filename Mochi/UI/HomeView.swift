import SwiftUI

/// Mochi on its stage, today's set, and the streak.
struct HomeView: View {
    @Environment(Coach.self) private var coach
    @Environment(Account.self) private var account
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.verticalSizeClass) private var vSize
    @Environment(\.scenePhase) private var phase
    @State private var runtime = MochiStock.shared.home ?? MochiRuntime()
    @State private var mood: MochiMood = .idle
    @State private var asleep = false
    @State private var lastTouch = Date.now
    @State private var session: SessionSet?
    @State private var bubble = ""
    @State private var moodTask: Task<Void, Never>?
    @AppStorage("touchedMochi") private var touchedMochi = false

    private let sleepAfter: TimeInterval = 120
    @MainActor static var hopped = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height * 1.15
            ZStack {
                StageBackground()
                if wide {
                    HStack(spacing: 0) {
                        stage.frame(maxWidth: .infinity)
                        VStack(spacing: 18) {
                            Spacer()
                            greeting
                            todayCard
                            Spacer()
                        }
                        .frame(maxWidth: 440)
                        .padding(.horizontal, 32)
                    }
                    .overlay(alignment: .topTrailing) { streakChip.padding(.trailing, 20).padding(.top, 12) }
                } else {
                    VStack(spacing: 0) {
                        HStack(alignment: .top, spacing: 10) { greeting; streakChip }
                            .padding(.horizontal, 16).padding(.top, 8)
                        stage.frame(maxHeight: .infinity)
                        todayCard.padding(.horizontal, 16).padding(.bottom, 8)
                    }
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .fullScreenCover(item: $session) { s in
            SessionView(title: s.title, cards: s.cards, start: s.start)
                .onDisappear { afterSession() }
        }
        .onAppear {
            // later launches: a quick hop into place, never blocking anything
            if MochiStock.shared.revealed { hopOnce() }
            runtime.onEvent = { Haptics.mochi($0); Sound.mochi($0) }
            bubble = greetingLine
            lastTouch = .now
            if let k = UserDefaults.standard.string(forKey: "shotSession") {
                // screenshots: open today's set at card k, with an answer picked when asked
                session = SessionSet(title: coach.todayLesson.title, cards: coach.todayCards, start: Int(k) ?? 0)
            }
        }
        .task(id: phase) { await watchSleep() }
        .onChange(of: MochiStock.shared.revealed) { _, r in if r { hopOnce() } }
    }

    private func hopOnce() {
        if !HomeView.hopped, !reduceMotion { runtime.send { $0.hopIn() } }
        HomeView.hopped = true
    }

    // MARK: stage

    private var stage: some View {
        ZStack(alignment: .top) {
            MochiView(runtime: runtime, mood: mood, level: coach.stats.level, zoom: hSize == .regular ? 1.35 : 1.12, onTouch: touched)
                .accessibilityElement()
                .accessibilityLabel("Mochi")
                .accessibilityValue(asleep ? "Asleep" : "Awake")
                .accessibilityHint("Stroke the head to pet. Tap the body to poke.")
                .accessibilityAddTraits(.allowsDirectInteraction)
                .accessibilityAction(named: "Pet") { runtime.send { $0.petNow() }; touched() }
                .accessibilityAction(named: "Poke") { runtime.send { $0.pokeNow() }; touched() }
                .accessibilityAction(named: "Flick the sprout") { runtime.send { $0.flickNow() }; touched() }
            if asleep { Zzz().padding(.top, 60).allowsHitTesting(false) }
            if !touchedMochi {
                Text("Pet the head. Poke the tummy.")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .glassEffect(.regular, in: .capsule)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 10)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
    }

    private var greeting: some View {
        Text(bubble)
            .font(.headline)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 14)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .contentTransition(.opacity)
            .animation(.smooth, value: bubble)
            .accessibilityLabel("Mochi says: \(bubble)")
    }

    private var streakChip: some View {
        let s = coach.stats
        return Label("\(s.streak)", systemImage: s.practisedToday ? "flame.fill" : "flame")
            .font(.headline.monospacedDigit())
            .foregroundStyle(s.streak > 0 ? Color.mochiText : .secondary)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .glassEffect(.regular, in: .capsule)
            .contentTransition(.numericText(value: Double(s.streak)))
            .accessibilityLabel(s.streak == 1 ? "1 day streak" : "\(s.streak) day streak")
    }

    private var todayCard: some View {
        let s = coach.stats
        let lesson = coach.todayLesson
        let done = s.practisedToday
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(done ? "Done for today" : "Today")
                    .font(.caption.weight(.semibold)).tracking(0.8).textCase(.uppercase)
                    .foregroundStyle(Color.mochiText)
                Spacer()
                Text(done ? "\(s.doneToday) answered" : "5 cards · 2 min")
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(lesson.title).font(.title2.weight(.bold))
                Text(lesson.pattern).font(.subheadline).foregroundStyle(.secondary)
            }
            Button {
                Haptics.tap()
                session = SessionSet(title: lesson.title, cards: coach.todayCards)
            } label: {
                Text(done ? "Practise again" : "Start")
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut("s", modifiers: .command)
        }
        .padding(20)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }

    // MARK: behaviour

    private var greetingLine: String {
        let s = coach.stats
        let name = account.name.map { ", \($0)" } ?? ""
        let hour = Calendar.current.component(.hour, from: .now)
        let hi = hour < 5 ? "Up late\(name)?" : hour < 12 ? "Morning\(name)." : hour < 18 ? "Hi\(name)." : "Evening\(name)."
        if s.practisedToday { return "\(hi) Today's done. Nice." }
        if s.streak > 0 { return "\(hi) Day \(s.streak + 1) is waiting." }
        if s.answered == 0 { return "\(hi) I'm Mochi. Five quick cards a day?" }
        return "\(hi) Ready for five quick ones?"
    }

    private func touched() {
        lastTouch = .now
        if !touchedMochi { withAnimation { touchedMochi = true } }
        if asleep { wake() }
    }

    private func wake() {
        asleep = false
        moodTask?.cancel()
        mood = .nervous
        moodTask = Task {
            try? await Task.sleep(for: .milliseconds(700))
            mood = .happy
            bubble = "Oh! I'm up. I'm up."
            try? await Task.sleep(for: .milliseconds(2200))
            if !Task.isCancelled { mood = .idle; bubble = greetingLine }
        }
    }

    /// Mochi dozes off after two quiet minutes on this screen.
    private func watchSleep() async {
        guard phase == .active else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2))
            if !asleep, session == nil, Date.now.timeIntervalSince(lastTouch) > sleepAfter {
                asleep = true
                moodTask?.cancel()
                mood = .sleep
                bubble = "Zzz. Tap me when you're ready."
            }
        }
    }

    private func afterSession() {
        lastTouch = .now
        bubble = greetingLine
        if coach.stats.practisedToday {
            moodTask?.cancel()
            mood = .celebrate
            moodTask = Task {
                try? await Task.sleep(for: .seconds(2.6))
                if !Task.isCancelled { mood = .idle }
            }
        }
    }
}

struct SessionSet: Identifiable {
    let id = UUID()
    var title: String
    var cards: [PracticeCard]
    var start = 0
}

/// The z's that drift up while Mochi sleeps.
struct Zzz: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0 ..< 3, id: \.self) { i in
                    let p = (t / 3.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                    Text(i == 2 ? "Z" : "z")
                        .font(.system(size: 18 + CGFloat(i) * 6, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.mochiText)
                        .opacity(sin(p * .pi))
                        .offset(x: 50 + p * 30, y: -p * 70)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
