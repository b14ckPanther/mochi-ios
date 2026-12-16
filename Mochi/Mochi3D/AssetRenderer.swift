import SceneKit
import UIKit

/// Renders the real 3D Mochi into the app icon, the hint avatar and the widget art.
/// Development only: launch with `-renderAssets 1`, then copy the PNGs from the app's Documents folder.
@MainActor
enum AssetRenderer {
    static func runIfAsked() {
        guard UserDefaults.standard.bool(forKey: "renderAssets") else { return }
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        render(dir.appendingPathComponent("AppIcon.png"), size: 1024, mood: .idle, zoom: 1.3, lookY: 0.64, background: .icon)
        render(dir.appendingPathComponent("AppIconDark.png"), size: 1024, mood: .idle, zoom: 1.3, lookY: 0.64, background: .iconDark)
        render(dir.appendingPathComponent("MochiFace.png"), size: 240, mood: .happy, zoom: 1.75, lookY: 0.62, background: .clear)
        render(dir.appendingPathComponent("MochiWidget.png"), size: 600, mood: .idle, zoom: 1.0, lookY: 0.62, background: .clear)
        render(dir.appendingPathComponent("MochiSleep.png"), size: 600, mood: .sleep, zoom: 1.0, lookY: 0.62, background: .clear)
        silhouette(dir.appendingPathComponent("MochiTab.png"), size: 81)
        print("ASSETS RENDERED TO \(dir.path)")
    }

    enum Background { case icon, iconDark, clear }

    /// A one-colour tab-bar glyph of Mochi from a real render: the body solid, the eyes cut out.
    static func silhouette(_ url: URL, size: Int) {
        let rt = MochiRuntime(quality: .full)
        rt.brain.prime(.idle)
        rt.brain.setReducedMotion(true)
        for _ in 0 ..< 240 { rt.brain.update(1 / 60) }
        rt.floor.node.isHidden = true
        rt.cameraNode.simdPosition = [0, 0.66, 4.6]
        rt.cameraNode.simdLook(at: [0, 0.66, 0])
        let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        r.scene = rt.scene
        r.pointOfView = rt.cameraNode
        rt.scene.background.contents = UIColor.clear
        let big = size * 4
        guard let cg = r.snapshot(atTime: 0, with: CGSize(width: big, height: big), antialiasingMode: .multisampling4X).cgImage else { return }
        var px = [UInt8](repeating: 0, count: big * big * 4)
        let ctx = CGContext(data: &px, width: big, height: big, bitsPerComponent: 8, bytesPerRow: big * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: big, height: big))
        for i in stride(from: 0, to: px.count, by: 4) {
            let a = Float(px[i + 3]) / 255
            let lum = a > 0 ? (0.3 * Float(px[i]) + 0.59 * Float(px[i + 1]) + 0.11 * Float(px[i + 2])) / 255 / a : 0
            // ink eyes become holes; everything else is solid
            let keep = a * min(1, max(0, (lum - 0.07) / 0.05))
            px[i] = 0; px[i + 1] = 0; px[i + 2] = 0
            px[i + 3] = UInt8(keep * 255)
        }
        let mask = ctx.makeImage()!
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: fmt).image { c in
            c.cgContext.interpolationQuality = .high
            UIImage(cgImage: mask).draw(in: CGRect(x: 0, y: 0, width: size, height: size))
        }
        try? img.pngData()?.write(to: url)
    }

    static func render(_ url: URL, size: CGFloat, mood: MochiMood, zoom: Float, lookY: Float, background: Background) {
        let rt = MochiRuntime(quality: .full)
        rt.brain.prime(mood)
        rt.brain.setReducedMotion(true)
        rt.setDark(background != .icon)
        // settle the springs and blend into the pose
        for _ in 0 ..< 240 { rt.brain.update(1 / 60) }
        rt.extras.update(1 / 60, level: 1, glow: rt.brain.glowOut)
        rt.floor.update(parts: rt.parts, glow: rt.brain.glowOut)
        rt.floor.node.isHidden = true
        let dist = 5.5 / zoom
        rt.cameraNode.simdPosition = [0.0, lookY + dist * 0.12, dist]
        rt.cameraNode.simdLook(at: [0, lookY, 0])

        let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        r.scene = rt.scene
        r.pointOfView = rt.cameraNode
        rt.scene.background.contents = UIColor.clear
        // project by hand: an offscreen renderer has no viewport for projectPoint
        let t = Float(tan(27.0 * .pi / 360))
        func project(_ w: SIMD3<Float>) -> SCNVector3 {
            let p = rt.cameraNode.simdConvertPosition(w, from: nil)
            let x = (p.x / -p.z) / t, y = (p.y / -p.z) / t
            return SCNVector3(Float(size) * (x + 1) / 2, Float(size) * (1 - y) / 2, 0)
        }
        let star = project(rt.parts.star.simdWorldPosition)
        let feet = project([0, 0, 0.05])
        let shot = r.snapshot(atTime: 0, with: CGSize(width: size, height: size), antialiasingMode: .multisampling4X)

        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = background != .clear
        let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: fmt).image { ctx in
            let c = ctx.cgContext
            if background != .clear {
                let dark = background == .iconDark
                let top = dark ? UIColor(red: 0.20, green: 0.11, blue: 0.08, alpha: 1) : UIColor(red: 0.99, green: 0.90, blue: 0.82, alpha: 1)
                let bottom = dark ? UIColor(red: 0.06, green: 0.05, blue: 0.045, alpha: 1) : UIColor(red: 0.96, green: 0.80, blue: 0.68, alpha: 1)
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray, locations: [0, 1])!
                c.drawRadialGradient(g, startCenter: CGPoint(x: size / 2, y: size * 0.42), startRadius: 0,
                                     endCenter: CGPoint(x: size / 2, y: size * 0.42), endRadius: size * 0.78, options: [.drawsAfterEndLocation])
            }
            func glow(_ at: CGPoint, _ radius: CGFloat, _ color: UIColor, _ sx: CGFloat = 1, _ sy: CGFloat = 1) {
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
                c.saveGState()
                c.translateBy(x: at.x, y: at.y)
                c.scaleBy(x: sx, y: sy)
                c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
                c.restoreGState()
            }
            // soft contact shadow, then Mochi, then the star's halo (snapshots have no bloom)
            glow(CGPoint(x: CGFloat(feet.x), y: CGFloat(feet.y)), size * 0.36, UIColor(white: 0, alpha: background == .clear ? 0.22 : 0.4), 1, 0.2)
            shot.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
            c.setBlendMode(.screen)
            let starPt = CGPoint(x: CGFloat(star.x), y: CGFloat(star.y))
            glow(starPt, size * 0.13, UIColor(red: 1, green: 0.62, blue: 0.3, alpha: 0.75))
            glow(starPt, size * 0.05, UIColor(red: 1, green: 0.85, blue: 0.6, alpha: 0.6))
        }
        // icons must have no alpha channel (App Store); flatten opaque renders to JPEG-free RGB
        if background != .clear, let flat = img.jpegData(compressionQuality: 1).flatMap(UIImage.init(data:)) {
            try? flat.pngData()?.write(to: url)
        } else {
            try? img.pngData()?.write(to: url)
        }
    }
}
