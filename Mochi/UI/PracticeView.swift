import SwiftUI

enum PracticeItem: Hashable {
    case lesson(String)
    case drill(String)
}

/// Patterns and warm-ups. A sidebar and detail on iPad, a stack on iPhone.
struct PracticeView: View {
    @Environment(Coach.self) private var coach
    @State private var selection: PracticeItem?
    @State private var visibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            List(selection: $selection) {
                Section {
                    ForEach(Library.shared.lessons) { l in
                        NavigationLink(value: PracticeItem.lesson(l.id)) { LessonRow(lesson: l, mastery: coach.stats.mastery[l.id] ?? 0) }
                    }
                } header: {
                    Text("Patterns")
                } footer: {
                    Text("Ten patterns that coding assessments lean on, in the order that makes them click.")
                }
                Section("Python warm-ups") {
                    ForEach(Library.shared.drills) { d in
                        NavigationLink(value: PracticeItem.drill(d.id)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.title).font(.body.weight(.medium))
                                Text(d.skill).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("Practice")
            .listStyle(.insetGrouped)
        } detail: {
            switch selection {
            case .lesson(let id)?:
                if let l = Library.shared.lesson(id) { LessonView(lesson: l).id(id) }
            case .drill(let id)?:
                if let d = Library.shared.drills.first(where: { $0.id == id }) { DrillView(drill: d).id(id) }
            case nil:
                ContentUnavailableView("Pick a pattern", systemImage: "square.stack.3d.up", description: Text("Each one has the problem, hints from Mochi and five practice cards."))
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
}

struct LessonRow: View {
    let lesson: Lesson
    let mastery: Double
    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 4)
                Circle().trim(from: 0, to: mastery).stroke(Color.mochi, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(lesson.n)").font(.subheadline.weight(.semibold).monospacedDigit())
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.title).font(.body.weight(.medium))
                Text(lesson.pattern).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(Int(mastery * 100)) percent learned")
    }
}

/// One pattern: the problem, hints, the idea, the pattern card, and the way out to the web.
struct LessonView: View {
    let lesson: Lesson
    @Environment(Coach.self) private var coach
    @State private var session: SessionSet?
    @State private var web: URL?
    @State private var hintsShown = 0

    private var hintsKey: String { "hints.\(lesson.id)" }
    private var card: PatternCard? { Library.shared.card(for: lesson.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                Button {
                    Haptics.tap()
                    session = SessionSet(title: lesson.title, cards: Practice.cards(for: lesson, seed: Int(Date.now.timeIntervalSince1970)))
                } label: {
                    Label("Practise this pattern", systemImage: "square.stack.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut("p", modifiers: .command)

                section("The problem") { Blocks(blocks: lesson.statement) }
                section("Hints from Mochi") { hints }
                section("Why it matters") { Text(md(lesson.why)).fixedSize(horizontal: false, vertical: true) }
                section("The idea") { Blocks(blocks: lesson.idea) }
                if let card { section("Pattern card") { PatternCardView(card: card) } }
                section("Complexity") {
                    VStack(alignment: .leading, spacing: 10) {
                        LabeledContent("Best", value: lesson.complexity.best)
                        LabeledContent("Brute force", value: lesson.complexity.brute)
                        Text(lesson.complexity.say).foregroundStyle(.secondary)
                    }
                }
                handoff
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(lesson.title)
        .navigationBarTitleDisplayMode(.inline)
        .background(Color(uiColor: .systemBackground))
        .fullScreenCover(item: $session) { s in SessionView(title: s.title, cards: s.cards) }
        .sheet(item: $web) { SafariView(url: $0).ignoresSafeArea() }
        .onAppear { hintsShown = UserDefaults.standard.integer(forKey: hintsKey) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lesson \(lesson.n) · \(lesson.difficulty)")
                .font(.caption.weight(.semibold)).tracking(0.8).textCase(.uppercase)
                .foregroundStyle(Color.mochiText)
            Text(lesson.title).font(.largeTitle.weight(.bold))
            Text(lesson.pattern).font(.title3).foregroundStyle(.secondary)
            let m = coach.stats.mastery[lesson.id] ?? 0
            HStack(spacing: 10) {
                ProgressView(value: m).tint(Color.mochi)
                Text("\(Int(m * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Learned \(Int(m * 100)) percent")
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var hints: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(lesson.hints.prefix(hintsShown).enumerated()), id: \.offset) { i, h in
                HStack(alignment: .top, spacing: 10) {
                    MochiAvatar(size: 34)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Hint \(i + 1)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(md(h)).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background.secondary, in: .rect(cornerRadius: 16, style: .continuous))
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if hintsShown < lesson.hints.count {
                Button {
                    Haptics.tap()
                    withAnimation(.spring(duration: 0.4)) { hintsShown += 1 }
                    UserDefaults.standard.set(hintsShown, forKey: hintsKey)
                } label: {
                    Label(hintsShown == 0 ? "Give me a hint" : "Another hint (\(hintsShown + 1) of \(lesson.hints.count))", systemImage: "lightbulb")
                }
                .buttonStyle(.bordered)
                .tint(Color.mochiDeep)
                .keyboardShortcut("h", modifiers: .command)
            } else {
                Text("That's every hint. Try writing it now.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var handoff: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Solve it in full").font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text("Writing and running code needs a keyboard and a real editor. Open the full lesson on the web, where your code runs against the hidden tests.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { web = Web.learn } label: { Label("Open mochi.darb.co.il", systemImage: "safari") }
                    .buttonStyle(.borderedProminent).tint(Color.mochiDeep)
                Button { web = Web.leetcode(lesson.like.slug) } label: { Text("LeetCode \(lesson.like.number)") }
                    .buttonStyle(.bordered).tint(Color.mochiDeep)
                    .accessibilityLabel("Similar problem: LeetCode \(lesson.like.number), \(lesson.like.title)")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.mochi.opacity(0.08), in: .rect(cornerRadius: 20, style: .continuous))
    }
}

struct PatternCardView: View {
    let card: PatternCard
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(card.name).font(.headline)
            Text(card.hook).italic().foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                Text("Reach for it when you read").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(card.triggers, id: \.self) { t in
                    Label(t, systemImage: "quote.opening").font(.subheadline)
                }
            }
            CodeBlock(code: card.skeleton)
            Label { Text(card.trap) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(Color.mochiText) }
                .font(.subheadline)
            Text(card.mnemonic).font(.subheadline.weight(.semibold)).foregroundStyle(Color.mochiText)
        }
        .padding(16)
        .background(.background.secondary, in: .rect(cornerRadius: 18, style: .continuous))
    }
}

struct DrillView: View {
    let drill: Drill
    @State private var peek = false
    @State private var web: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Warm-up \(drill.n) · \(drill.skill)")
                        .font(.caption.weight(.semibold)).tracking(0.8).textCase(.uppercase).foregroundStyle(Color.mochiText)
                    Text(drill.title).font(.largeTitle.weight(.bold))
                }
                Blocks(blocks: drill.statement)
                Text("Try it in your head or on paper first. Then peek.").foregroundStyle(.secondary)
                if peek {
                    CodeBlock(code: drill.peek).transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    Button { withAnimation(.spring(duration: 0.4)) { peek = true }; Haptics.tap() } label: {
                        Label("Peek at one way to do it", systemImage: "eye")
                    }
                    .buttonStyle(.bordered).tint(Color.mochiDeep)
                }
                Button { web = Web.learn } label: { Label("Write it on mochi.darb.co.il", systemImage: "safari") }
                    .buttonStyle(.borderedProminent).tint(Color.mochiDeep)
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(drill.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $web) { SafariView(url: $0).ignoresSafeArea() }
    }
}

/// Mochi's face for hint bubbles, from a real render (see AssetRenderer).
struct MochiAvatar: View {
    var size: CGFloat
    var body: some View {
        Image("MochiFace")
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .background(Color.stageGlow)
            .clipShape(Circle())
            .accessibilityHidden(true)
    }
}
