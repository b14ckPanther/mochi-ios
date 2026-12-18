import SceneKit
import SwiftUI
import UIKit

/// Lighting constants, tuned against screenshots of the web version.
enum MochiLook {
    private static func v(_ k: String, _ d: Double) -> Double {
        UserDefaults.standard.object(forKey: k) == nil ? d : UserDefaults.standard.double(forKey: k)
    }
    /// SceneKit lights are in lumens; three's are near 1. This maps one to the other.
    static let lux = CGFloat(v("lux", 600))
    static let sproutLight = Float(v("sprout", 3))
    static let ambient = CGFloat(v("ambient", 0.16))
    static let env = CGFloat(v("env", 0.45))
    static let bloomThreshold = CGFloat(v("bloomT", 1.1))
    static let bloomIntensity = CGFloat(v("bloomI", 1.2))
    static let bloomRadius = CGFloat(v("bloomR", 20))
    static let whitePoint = CGFloat(v("white", 1.4))
    static let exposure = CGFloat(v("exposure", 0))
    static let starGlow = Float(v("star", 2))
}

/// One Mochi on screen: scene, parts, brain, particles and floor. The brain runs on SceneKit's render
/// thread; everything from the UI goes through `send`, so the two never touch the same state at once.
final class MochiRuntime: NSObject, SCNSceneRendererDelegate, @unchecked Sendable {
    let scene = SCNScene()
    let parts: MochiParts
    let brain: MochiBrain
    let extras: MochiExtras
    let floor = MochiFloor()
    let cameraNode = SCNNode()
    let lookAt = SIMD3<Float>(0.02, 0.86, 0)

    private let lock = NSLock()
    private var inbox: [(MochiBrain) -> Void] = []
    private var lastTime: TimeInterval = 0
    /// Called on the main thread.
    var onEvent: (@MainActor (MochiEvent) -> Void)?
    private(set) var level = 1

    init(quality: MochiQuality = .full) {
        parts = MochiParts(quality: quality)
        brain = MochiBrain(parts: parts)
        extras = MochiExtras(parts: parts)
        super.init()
        brain.emit = { [extras] kind, origin, count, dir in extras.emit(kind, origin, count, dir) }
        brain.onEvent = { [weak self] e in
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.onEvent?(e) }
            }
        }
        buildScene(quality: quality)
    }

    func send(_ f: @escaping (MochiBrain) -> Void) {
        lock.lock()
        inbox.append(f)
        lock.unlock()
    }

    func setMood(_ m: MochiMood) { send { $0.setMood(m) } }
    func setLevel(_ l: Int) { level = l; send { $0.setLevel(l) } }
    func setReducedMotion(_ r: Bool) { send { $0.setReducedMotion(r) } }
    private var dark: Bool?
    /// Light mode gets a softer star and bloom, and a floor that bounces more warm light.
    func setDark(_ d: Bool) {
        guard d != dark else { return }
        dark = d
        send { $0.starGain = d ? 1 : 0.5 }
        floor.setLight(!d)
        cameraNode.camera?.bloomIntensity = MochiLook.bloomIntensity * (d ? 1 : 0.45)
        cameraNode.camera?.bloomThreshold = MochiLook.bloomThreshold * (d ? 1 : 1.25)
    }

    private func buildScene(quality: MochiQuality) {
        let root = scene.rootNode
        root.addChildNode(parts.root)
        root.addChildNode(extras.group)
        root.addChildNode(floor.node)

        func dir(_ pos: SIMD3<Float>, _ intensity: CGFloat, _ color: UIColor, shadow: Bool = false) {
            let l = SCNLight()
            l.type = .directional
            l.intensity = intensity * MochiLook.lux
            l.color = color
            if shadow {
                l.castsShadow = true
                l.shadowMapSize = CGSize(width: quality == .full ? 1024 : 512, height: quality == .full ? 1024 : 512)
                l.shadowRadius = 7
                l.shadowSampleCount = quality == .full ? 16 : 8
                l.shadowMode = .deferred
                l.shadowColor = UIColor(white: 0, alpha: 0.55)
                l.orthographicScale = 2.4
                l.zNear = 1
                l.zFar = 10
                l.shadowBias = 0.6
            }
            let n = SCNNode()
            n.light = l
            n.simdPosition = pos
            n.simdLook(at: [0, 0, 0])
            root.addChildNode(n)
        }
        // key, then two rims that draw the silhouette out of the dark page
        dir([-2.4, 3.8, 3.2], 2.15, UIColor(red: 1, green: 0xF0 / 255, blue: 0xE0 / 255, alpha: 1), shadow: true)
        dir([2.8, 2.4, -3.2], 2.2, UIColor(red: 1, green: 0xD2 / 255, blue: 0xB0 / 255, alpha: 1))
        dir([-3, 1.4, -2.6], 1.5, UIColor(red: 1, green: 0xD9 / 255, blue: 0xC2 / 255, alpha: 1))
        // the hemisphere light, as sky above and warm ground below
        let sky = SCNLight()
        sky.type = .ambient
        sky.intensity = MochiLook.ambient * MochiLook.lux
        sky.color = UIColor(red: 0x6E / 255, green: 0x5A / 255, blue: 0x4E / 255, alpha: 1)
        let skyNode = SCNNode()
        skyNode.light = sky
        root.addChildNode(skyNode)

        scene.lightingEnvironment.contents = Self.envMap
        scene.lightingEnvironment.intensity = MochiLook.env

        let cam = SCNCamera()
        cam.fieldOfView = 27
        cam.projectionDirection = .vertical
        cam.zNear = 0.1
        cam.zFar = 40
        cam.wantsHDR = true
        cam.wantsExposureAdaptation = false
        cam.exposureOffset = MochiLook.exposure
        cam.bloomThreshold = MochiLook.bloomThreshold
        cam.bloomIntensity = MochiLook.bloomIntensity * (quality == .full ? 1 : 0.75)
        cam.bloomBlurRadius = MochiLook.bloomRadius
        cam.whitePoint = MochiLook.whitePoint
        cam.minimumExposure = -1
        cam.maximumExposure = 1
        cameraNode.camera = cam
        root.addChildNode(cameraNode)
        frame(aspect: 1, zoom: 1)
    }

    /// Frames the whole toy, its jump and its hearts for any panel shape. Same rule as the web CameraRig.
    func frame(aspect: CGFloat, zoom: Float) {
        let dist = 5.5 * max(1, Float(0.9 / max(aspect, 0.1))) / zoom
        cameraNode.simdPosition = [0.02, lookAt.y + dist * 0.17, dist]
        cameraNode.simdLook(at: lookAt)
    }

    var cameraDistance: Float { simd_distance(cameraNode.simdPosition, lookAt) }

    /// An equirectangular stand-in for the web's Lightformers: soft warm panels on a near-black room.
    nonisolated(unsafe) private static let envMap = environment()

    private static func environment() -> UIImage {
        let w = 256, h = 128
        let r = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: {
            let f = UIGraphicsImageRendererFormat()
            f.scale = 1
            return f
        }())
        return r.image { ctx in
            let c = ctx.cgContext
            UIColor(red: 0x0A / 255, green: 0x08 / 255, blue: 0x07 / 255, alpha: 1).setFill()
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            // direction to equirect: longitude from atan2(x, z), latitude from y
            func spot(_ d: SIMD3<Float>, _ size: CGSize, _ color: UIColor) {
                let n = simd_normalize(d)
                let lon = atan2(n.x, n.z)
                let lat = asin(n.y)
                let u = CGFloat(0.5 + lon / (2 * .pi)) * CGFloat(w)
                let v = CGFloat(0.5 - lat / .pi) * CGFloat(h)
                let rect = CGRect(x: u - size.width / 2, y: v - size.height / 2, width: size.width, height: size.height)
                let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.35, 1])!
                c.saveGState()
                c.translateBy(x: rect.midX, y: rect.midY)
                c.scaleBy(x: rect.width / 2, y: rect.height / 2)
                c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
                c.restoreGState()
            }
            spot([-3, 4, 3], CGSize(width: 70, height: 44), UIColor(red: 1, green: 0.95, blue: 0.9, alpha: 1))
            spot([4, 1.5, 2], CGSize(width: 26, height: 46), UIColor(red: 1, green: 0.85, blue: 0.75, alpha: 0.55))
            spot([1.5, 3.5, -4], CGSize(width: 40, height: 40), UIColor(red: 1, green: 0.91, blue: 0.84, alpha: 0.8))
            UIColor(red: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255, alpha: 0.25).setFill()
            c.fill(CGRect(x: 0, y: CGFloat(h) * 0.82, width: CGFloat(w), height: CGFloat(h) * 0.18))
        }
    }

    // ---- render loop (SceneKit's render thread)

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        lock.lock()
        let jobs = inbox
        inbox.removeAll(keepingCapacity: true)
        lock.unlock()
        for j in jobs { j(brain) }
        let dt = lastTime == 0 ? 1.0 / 60 : min(time - lastTime, 0.1)
        lastTime = time
        brain.update(Float(dt))
        extras.update(min(Float(dt), 0.05), level: brain.currentLevel, glow: brain.glowOut)
        floor.update(parts: parts, glow: brain.glowOut)
    }
}

/// The SceneKit view: turns touches, drags and pointer hover into the brain's press, stroke and release.
final class MochiSCNView: SCNView {
    let runtime: MochiRuntime
    private var last: CGPoint?
    private var tracking: UITouch?
    var onTouch: (() -> Void)?

    init(runtime: MochiRuntime, transparent: Bool) {
        self.runtime = runtime
        super.init(frame: .zero, options: [SCNView.Option.preferredRenderingAPI.rawValue: SCNRenderingAPI.metal.rawValue])
        scene = runtime.scene
        pointOfView = runtime.cameraNode
        delegate = runtime
        backgroundColor = .clear
        isOpaque = false
        scene?.background.contents = UIColor.clear
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 120
        rendersContinuously = true
        isPlaying = true
        isMultipleTouchEnabled = false
        isAccessibilityElement = false
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:))))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        runtime.frame(aspect: bounds.width / max(bounds.height, 1), zoom: zoom)
    }

    var zoom: Float = 1 {
        didSet { setNeedsLayout() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // stop drawing when off screen, so a hidden tab costs nothing
        isPlaying = window != nil
    }

    /// Ray through a screen point meets the plane of the face (z = bodyC).
    private func facePoint(_ p: CGPoint) -> SIMD3<Float>? {
        let a = unprojectPoint(SCNVector3(Float(p.x), Float(p.y), 0))
        let b = unprojectPoint(SCNVector3(Float(p.x), Float(p.y), 1))
        let o = SIMD3<Float>(a), d = SIMD3<Float>(b) - SIMD3<Float>(a)
        guard abs(d.z) > 1e-6 else { return nil }
        let t = (Spec.bodyC - o.z) / d.z
        return o + d * t
    }

    private func zone(at p: CGPoint) -> TouchZone? {
        let hits = hitTest(p, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue, .ignoreHiddenNodes: true])
        guard let h = hits.first(where: { $0.node.name != "Floor" && $0.node.parent?.name != "Particles" }) else { return nil }
        let name = h.node.name ?? ""
        if name.hasPrefix("Star") || name.hasPrefix("Stem") { return .sprout }
        let local = runtime.parts.body.presentation.simdConvertPosition(SIMD3<Float>(h.worldCoordinates), from: nil)
        return local.y + Spec.bodyY0 > Spec.headY ? .head : .body
    }

    private func pointer(_ p: CGPoint, inside: Bool) {
        if let f = facePoint(p) {
            runtime.send { $0.pointerAt(f.x, f.y, inside: inside) }
        }
    }

    private func move(to p: CGPoint) {
        let z = zone(at: p)
        runtime.send { $0.hover(z) }
        pointer(p, inside: true)
        if let l = last {
            let dx = Float(p.x - l.x), dy = Float(p.y - l.y)
            let k = 2 * tan(27 * .pi / 360) * runtime.cameraDistance / Float(max(bounds.height, 1))
            let px = (dx * dx + dy * dy).squareRoot()
            runtime.send { $0.stroke(dx * k, -dy * k, px) }
        }
        last = p
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard tracking == nil, let t = touches.first else { return }
        tracking = t
        let p = t.location(in: self)
        onTouch?()
        last = p
        pointer(p, inside: true)
        if let z = zone(at: p) {
            runtime.send { $0.hover(z); $0.press(z) }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = tracking, touches.contains(t) else { return }
        move(to: t.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = tracking, touches.contains(t) else { return }
        tracking = nil
        last = nil
        runtime.send { $0.release(); $0.hover(nil) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    @objc private func hovered(_ g: UIHoverGestureRecognizer) {
        guard tracking == nil else { return }
        switch g.state {
        case .began, .changed:
            onTouch?()
            move(to: g.location(in: self))
        default:
            last = nil
            runtime.send { $0.hover(nil); $0.pointerAt(0, 0.6, inside: false) }
        }
    }
}

/// SwiftUI wrapper.
struct MochiView: UIViewRepresentable {
    let runtime: MochiRuntime
    var mood: MochiMood
    var level: Int
    var zoom: Float = 1
    var onTouch: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    func makeUIView(context: Context) -> MochiSCNView {
        let v = MochiSCNView(runtime: runtime, transparent: true)
        v.zoom = zoom
        v.onTouch = onTouch
        runtime.send { $0.prime(mood) }
        runtime.setLevel(level)
        runtime.setReducedMotion(reduceMotion)
        runtime.setDark(scheme == .dark)
        context.coordinator.mood = mood
        return v
    }

    func updateUIView(_ v: MochiSCNView, context: Context) {
        v.zoom = zoom
        v.onTouch = onTouch
        if context.coordinator.mood != mood {
            context.coordinator.mood = mood
            runtime.setMood(mood)
        }
        if runtime.level != level { runtime.setLevel(level) }
        runtime.setReducedMotion(reduceMotion)
        runtime.setDark(scheme == .dark)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var mood: MochiMood = .idle }
}
