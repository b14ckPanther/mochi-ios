import Metal
import SceneKit
import SwiftUI

/// Builds every Mochi the app needs once, off the main thread, and compiles its shaders before he
/// is shown. Screens take their Mochi from here, so SwiftUI rebuilding a view never rebuilds a scene,
/// and the first frame on screen never stalls on a shader compile.
@MainActor @Observable
final class MochiStock {
    static let shared = MochiStock()

    /// Models built and shaders compiled.
    private(set) var ready = false
    /// The splash has gone, so entrances can start where people can see them.
    private(set) var revealed = false

    @ObservationIgnored private(set) var home: MochiRuntime?
    @ObservationIgnored private(set) var intro: MochiRuntime?
    @ObservationIgnored private(set) var session: MochiRuntime?
    @ObservationIgnored private var started = false

    func warmUp(withIntro: Bool) {
        guard !started else { return }
        started = true
        Task.detached(priority: .userInitiated) {
            let home = MochiRuntime()
            let session = MochiRuntime(quality: .small)
            let intro = withIntro ? MochiRuntime() : nil
            Self.compile(home)
            Self.compile(session)
            await MainActor.run {
                self.home = home
                self.session = session
                self.intro = intro
                self.ready = true
            }
        }
    }

    func reveal() { revealed = true }
    /// Shows the app anyway; screens then build their own Mochi.
    func forceReady() { ready = true }

    /// Draws one small frame offscreen with the same settings as the screen (HDR, bloom, MSAA,
    /// shadows), so Metal has every pipeline cached before the real view asks for it.
    nonisolated private static func compile(_ r: MochiRuntime) {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = r.scene
        renderer.pointOfView = r.cameraNode
        renderer.prepare(r.scene, shouldAbortBlock: nil)
        _ = renderer.snapshot(atTime: 0, with: CGSize(width: 96, height: 96), antialiasingMode: .multisampling4X)
    }
}

/// Starts as an exact copy of the system launch screen, so the handoff is invisible. While Mochi
/// loads, the glow breathes. When he is ready the glow flares and an iris opens from the centre onto
/// him, already mid-hop. With Reduce Motion it is a plain crossfade.
struct SplashView: View {
    var opening: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        ZStack {
            Color("LaunchBackground")
            Image("LaunchGlow")
                .scaleEffect(opening ? 1.9 : breathe ? 1.07 : 1)
                .brightness(opening ? 0.18 : 0)
                .opacity(breathe && !opening ? 0.85 : 1)
        }
        .ignoresSafeArea()
        .mask {
            if reduceMotion {
                Rectangle()
            } else {
                // a rectangle with a soft round hole that grows from the centre
                Rectangle()
                    .overlay {
                        Circle()
                            .frame(width: 120, height: 120)
                            .scaleEffect(opening ? 24 : 0.001)
                            .blur(radius: 28)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()
                    .ignoresSafeArea()
            }
        }
        .opacity(reduceMotion && opening ? 0 : 1)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { breathe = true }
        }
        .allowsHitTesting(!opening)
        .accessibilityHidden(true)
    }
}
