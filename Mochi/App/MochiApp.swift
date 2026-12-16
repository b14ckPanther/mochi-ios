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

    var body: some View {
        TabView(selection: $tab) {
            SwiftUI.Tab("Today", systemImage: "sparkles", value: Tab.today) { HomeView() }
            SwiftUI.Tab("Practice", systemImage: "square.stack.3d.up", value: Tab.practice) { PracticeView() }
            SwiftUI.Tab("Progress", systemImage: "flame", value: Tab.progress) { ProgressScreen() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
            OnboardingView { onboarded = true }
        }
        .onChange(of: phase) { _, p in if p == .active { coach.refresh() } }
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
