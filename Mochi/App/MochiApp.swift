import SwiftData
import SwiftUI

@main
struct MochiApp: App {
    @State private var account: Account
    @State private var coach: Coach

    init() {
        let a = Account()
        _account = State(initialValue: a)
        _coach = State(initialValue: Coach(account: a))
        Screenshot.prepare()
        AssetRenderer.runIfAsked()
        MochiStock.shared.warmUp(withIntro: !UserDefaults.standard.bool(forKey: "onboarded"))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(account)
                .environment(coach)
                .modelContainer(account.container)
                .tint(Color.mochiDeep)
        }
    }
}

enum Tab: Hashable { case today, practice, progress }

struct RootView: View {
    @Environment(Coach.self) private var coach
    @Environment(\.scenePhase) private var phase
    @AppStorage("onboarded") private var onboarded = false
    @State private var tab: Tab = Screenshot.tab ?? .today

    @State private var splash = true
    @State private var opening = false
    private var stock: MochiStock { .shared }

    var body: some View {
        ZStack {
            if stock.ready {
                if onboarded {
                    tabs.transition(.opacity)
                } else {
                    OnboardingView { withAnimation(.easeInOut(duration: 0.45)) { onboarded = true } }
                        .transition(.opacity)
                }
            }
            if splash {
                SplashView(opening: opening).zIndex(1)
            }
        }
        .task { await lift() }
        .onChange(of: phase) { _, p in if p == .active { coach.refresh() } }
    }

    /// Holds the launch look until Mochi can draw his first frame, then lifts it.
    private func lift() async {
        let start = Date.now
        // never hold longer than 2 s, even on a slow device
        while !stock.ready, Date.now.timeIntervalSince(start) < 2 { try? await Task.sleep(for: .milliseconds(16)) }
        if !stock.ready { stock.forceReady() }
        // let the screen under the splash lay out and draw once
        try? await Task.sleep(for: .milliseconds(120))
        // Mochi starts his hop as the iris opens, so he is mid-air when he comes into view
        stock.reveal()
        withAnimation(.timingCurve(0.7, 0, 0.2, 1, duration: 0.85)) { opening = true }
        try? await Task.sleep(for: .milliseconds(850))
        splash = false
        Sound.prepare()
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            SwiftUI.Tab("Today", image: "MochiTab", value: Tab.today) { HomeView() }
            SwiftUI.Tab("Practice", systemImage: "square.stack.3d.up", value: Tab.practice) { PracticeView() }
            SwiftUI.Tab("Progress", systemImage: "flame", value: Tab.progress) { ProgressScreen() }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}

/// Launch arguments for App Store screenshots and UI checks, e.g. `-shot practice`.
enum Screenshot {
    static var tab: Tab? {
        switch UserDefaults.standard.string(forKey: "shot") {
        case "practice": .practice
        case "progress": .progress
        case nil: nil
        default: .today
        }
    }
    @MainActor static func prepare() {
        guard UserDefaults.standard.string(forKey: "shot") != nil else { return }
        UserDefaults.standard.set(true, forKey: "onboarded")
        UserDefaults.standard.set(true, forKey: "touchedMochi")
    }
}
