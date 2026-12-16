import SwiftUI

/// Three short pages on first launch.
struct OnboardingView: View {
    let done: () -> Void
    @State private var page = 0
    @State private var runtime = MochiRuntime()
    @State private var mood: MochiMood = .happy

    private let pages: [(title: String, body: String)] = [
        ("Hi, I'm Mochi.", "I help you get ready for coding assessments, one pattern at a time."),
        ("Five cards a day.", "Predict the output, spot the bug, pick the complexity. Two minutes, any time."),
        ("Keep the streak.", "Answer three cards a day and the flame keeps burning. Pet me whenever you like."),
    ]

    var body: some View {
        ZStack {
            StageBackground()
            VStack(spacing: 0) {
                MochiView(runtime: runtime, mood: mood, level: 1, zoom: 1.05)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)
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
                .frame(height: 260)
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
        .onChange(of: page) { _, p in mood = [.happy, .talking, .laugh][p] }
    }
}
