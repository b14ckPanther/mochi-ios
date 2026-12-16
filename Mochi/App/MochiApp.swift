import SwiftUI

@main
struct MochiApp: App {
    @State private var runtime = MochiRuntime()
    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0x10 / 255, green: 0x0D / 255, blue: 0x0C / 255).ignoresSafeArea()
                MochiView(runtime: runtime, mood: .idle, level: 1)
            }
        }
    }
}
