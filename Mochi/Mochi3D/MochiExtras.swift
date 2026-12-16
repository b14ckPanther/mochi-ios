import SceneKit
import simd
import UIKit

/// Hearts, confetti, sparks and puffs, plus the flair the sprout earns at higher levels.
/// Pooled like the web version, so nothing is allocated per frame.
final class MochiExtras {
    let group = SCNNode()
    private struct Bit {
        var alive = false
        var p = SIMD3<Float>()
        var v = SIMD3<Float>()
        var rot: Float = 0, spin: Float = 0, tilt: Float = 0, age: Float = 0, life: Float = 1, size: Float = 1, phase: Float = 0
    }
    private static let pool = 28
    private var nodes: [ParticleKind: [SCNNode]] = [:]
    private var bits: [ParticleKind: [Bit]] = [:]
    private let rules: [ParticleKind: (gravity: Float, drag: Float)] = [
        .heart: (0.12, 1.4), .confetti: (-4.4, 0.9), .spark: (-2.6, 0.6), .puff: (0.25, 3.2),
    ]
    private let ember: SCNNode
    private var crown: [SCNNode] = []
    private var time: Float = 0

    init(parts: MochiParts) {
        group.name = "Particles"
        let palette = [Palette.bone, UIColor(red: 0xF2 / 255, green: 0xA9 / 255, blue: 0x8A / 255, alpha: 1), Palette.orange]
        func standard(_ c: UIColor, roughness: CGFloat, emissive: UIColor?, ei: CGFloat) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            m.diffuse.contents = c
            m.roughness.contents = roughness
            m.metalness.contents = 0.0
            if let e = emissive {
                m.emission.contents = e
                m.emission.intensity = ei
            }
            return m
        }
        let hot = SCNMaterial()
        hot.lightingModel = .constant
        hot.diffuse.contents = UIColor.black
        hot.emission.contents = Palette.hot
        hot.emission.intensity = 2.3
        let heartGlow = UIColor(red: 0x6B / 255, green: 0x2C / 255, blue: 0x14 / 255, alpha: 1)
        let confettiGlow = UIColor(red: 0x5A / 255, green: 0x24 / 255, blue: 0x10 / 255, alpha: 1)
        let puff = standard(Palette.bone, roughness: 1, emissive: nil, ei: 0)
        puff.transparency = 0.85
        for kind in ParticleKind.allCases {
            var list: [SCNNode] = []
            for i in 0 ..< Self.pool {
                let g: SCNGeometry
                switch kind {
                case .heart:
                    g = parts.heart.copy() as! SCNGeometry
                    g.materials = [standard(palette[i % 3], roughness: 0.45, emissive: heartGlow, ei: 0.5)]
                case .confetti:
                    g = SCNBox(width: 1, height: 1, length: 0.22, chamferRadius: 0)
                    g.materials = [standard(palette[i % 3], roughness: 0.6, emissive: confettiGlow, ei: 0.35)]
                case .spark:
                    g = SCNSphere(radius: 1)
                    (g as! SCNSphere).segmentCount = 10
                    g.materials = [hot]
                case .puff:
                    g = SCNSphere(radius: 1)
                    (g as! SCNSphere).segmentCount = 12
                    g.materials = [puff]
                }
                let n = SCNNode(geometry: g)
                n.isHidden = true
                n.castsShadow = false
                group.addChildNode(n)
                list.append(n)
            }
            nodes[kind] = list
            bits[kind] = Array(repeating: Bit(), count: Self.pool)
        }

        // level flair, riding on the sprout
        ember = SCNNode(geometry: SCNSphere(radius: 0.016))
        ember.geometry?.materials = [hot]
        ember.isHidden = true
        parts.flair.addChildNode(ember)
        for _ in 0 ..< 7 {
            let s = SCNNode(geometry: SCNSphere(radius: 0.0105))
            s.geometry?.materials = [hot]
            s.isHidden = true
            parts.flair.addChildNode(s)
            crown.append(s)
        }
    }

    private func r(_ a: Float, _ b: Float) -> Float { Float.random(in: a ..< b) }

    func emit(_ kind: ParticleKind, _ origin: SIMD3<Float>, _ count: Int, _ dir: Float) {
        guard var list = bits[kind] else { return }
        for n in 0 ..< count {
            guard let i = list.firstIndex(where: { !$0.alive }) else { break }
            var b = Bit()
            b.alive = true
            b.phase = r(0, 6.28)
            b.p = origin
            b.rot = r(-0.4, 0.4)
            switch kind {
            case .heart:
                b.p.x += r(-0.12, 0.12)
                b.v = [r(-0.14, 0.14), r(0.42, 0.62), r(0.02, 0.12)]
                b.life = r(1.1, 1.5)
                b.size = r(0.75, 1.05)
            case .confetti:
                b.p.x += r(-0.25, 0.25)
                b.v = [r(-1.1, 1.1), r(1.5, 2.7), r(-0.3, 0.6)]
                b.life = r(1.2, 1.7)
                b.size = r(0.032, 0.05)
                b.spin = r(-9, 9)
                b.rot = r(0, 6.28)
            case .spark:
                let side: Float = dir != 0 ? dir : (n % 2 == 1 ? 1 : -1)
                b.v = [side * r(0.3, 0.75), r(0.7, 1.25), r(0.25, 0.7)]
                b.life = r(0.6, 0.95)
                b.size = r(0.016, 0.026) * (count == 1 ? 1.5 : 1)
            case .puff:
                let side: Float = n % 2 == 1 ? 1 : -1
                b.p.x += side * 0.5
                b.v = [side * r(0.9, 1.2), r(0.1, 0.3), r(0.1, 0.3)]
                b.life = r(0.55, 0.75)
                b.size = r(0.05, 0.065)
            }
            list[i] = b
        }
        bits[kind] = list
    }

    func update(_ dt: Float, level: Int, glow: Float) {
        time += dt
        for kind in ParticleKind.allCases {
            guard var list = bits[kind], let ns = nodes[kind] else { continue }
            let rule = rules[kind]!
            for i in list.indices where list[i].alive {
                var b = list[i]
                b.age += dt
                let u = b.age / b.life
                if u >= 1 {
                    b.alive = false
                    ns[i].isHidden = true
                    list[i] = b
                    continue
                }
                b.v.y += rule.gravity * dt
                b.v *= exp(-rule.drag * dt)
                b.p += b.v * dt
                if b.p.y < 0.02 && kind != .heart {
                    b.p.y = 0.02
                    b.v.y *= -0.35
                    b.spin *= 0.5
                }
                b.rot += b.spin * dt
                b.tilt += b.spin * 0.7 * dt
                // pop in with a little overshoot, shrink away at the end
                let k = min(1, b.age / 0.2)
                let pop = 1 + 2.2 * pow(k - 1, 3) + 1.2 * pow(k - 1, 2)
                let fade = u > 0.62 ? 1 - pow((u - 0.62) / 0.38, 2) : 1
                var s = b.size * pop * fade
                var pos = b.p
                if kind == .heart { pos.x += 0.035 * sin(b.phase + b.age * 4) }
                if kind == .puff { s = b.size * (0.6 + 1.6 * u) * (1 - u) * 1.6 }
                let n = ns[i]
                n.isHidden = false
                n.simdPosition = pos
                n.simdOrientation = kind == .heart
                    ? eulerXYZ(b.tilt, 0.5 * sin(b.phase + b.age * 3), 0.25 * sin(b.phase + b.age * 4))
                    : eulerXYZ(b.tilt, b.tilt * 0.6, b.rot)
                n.simdScale = SIMD3(repeating: max(0.0001, s))
                list[i] = b
            }
            bits[kind] = list
        }

        // level 6+: an ember circling the star
        ember.isHidden = level < 6
        if level >= 6 {
            let a = time * (1.1 + 0.25 * min(glow, 2))
            ember.simdPosition = [cos(a) * 0.21, sin(a) * 0.07 + 0.01, sin(a) * 0.19]
            ember.simdScale = SIMD3(repeating: (0.75 + 0.25 * sin(time * 5.3)) * min(1.2, 0.4 + glow * 0.6))
        }
        // level 10: a slow halo of seven sparks
        for (i, s) in crown.enumerated() {
            s.isHidden = level < 10
            if level < 10 { continue }
            let a = time * 0.6 + Float(i) / 7 * .pi * 2
            s.simdPosition = [cos(a) * 0.2, 0.035 * sin(a + 0.6) + 0.015, sin(a) * 0.2]
            s.simdScale = SIMD3(repeating: (0.7 + 0.3 * sin(time * 3.1 + Float(i) * 1.7)) * min(1.15, 0.35 + glow * 0.65))
        }
    }
}

/// The patch of desk Mochi stands on, in one transparent quad: a faint pool of light, the orange it
/// bounces back, and soft analytic shadows under the body and each foot that loosen as Mochi leaves
/// the ground. Port of SparkFloor in sparkExtras.ts.
final class MochiFloor {
    let node: SCNNode
    private let material: SCNMaterial

    init() {
        let plane = SCNPlane(width: 4.4, height: 4.4)
        material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = UIColor.black
        material.writesToDepthBuffer = false
        material.readsFromDepthBuffer = true
        material.blendMode = .alpha
        material.isDoubleSided = false
        material.shaderModifiers = [.fragment: Self.shader]
        plane.materials = [material]
        node = SCNNode(geometry: plane)
        node.name = "Floor"
        node.eulerAngles.x = -.pi / 2
        node.position.y = 0.001
        node.renderingOrder = -1
        node.castsShadow = false
        setLight(false)
    }

    func setLight(_ light: Bool) {
        material.setValue(NSNumber(value: light ? 1.0 : 0.0), forKey: "uLight")
    }

    func update(parts: MochiParts, glow: Float) {
        let root = parts.root
        let ax = root.simdOrientation.act(SIMD3<Float>(1, 0, 0))
        let yaw = atan2(-ax.z, ax.x)
        material.setValue(NSValue(scnVector4: SCNVector4(root.simdPosition.x, root.simdPosition.z, root.simdPosition.y, parts.body.simdScale.x)), forKey: "uBody")
        material.setValue(NSNumber(value: yaw.isFinite ? yaw : 0), forKey: "uYaw")
        let l = parts.footL.simdWorldPosition
        let r = parts.footR.simdWorldPosition
        material.setValue(NSValue(scnVector3: SCNVector3(l.x, l.z + 0.12, max(0, l.y - 0.15))), forKey: "uFootL")
        material.setValue(NSValue(scnVector3: SCNVector3(r.x, r.z + 0.12, max(0, r.y - 0.15))), forKey: "uFootR")
        material.setValue(NSNumber(value: glow), forKey: "uGlow")
    }

    private static let shader = """
    #pragma arguments
    float4 uBody;
    float uYaw;
    float3 uFootL;
    float3 uFootR;
    float uGlow;
    float uLight;
    #pragma declaration
    float mochiEll(float2 p, float2 c, float2 r, float yaw) {
        float2 d = p - c;
        float cs = cos(yaw), sn = sin(yaw);
        d = float2(cs * d.x - sn * d.y, sn * d.x + cs * d.y);
        return length(d / r);
    }
    float mochiHash(float2 p) { return fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453); }
    #pragma body
    float3 world = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
    float2 vP = world.xz;
    float h = uBody.z;
    float pool = pow(1.0 - smoothstep(0.0, 1.42, length((vP - float2(-0.05, 0.12)) / float2(1.0, 0.9))), 1.7);
    float3 lit = float3(0.040, 0.031, 0.026) * pool;
    float a = pool * 0.7 * (1.0 - uLight);
    float2 bc = uBody.xy + float2(0.07, -0.06) * (1.0 + h * 2.0);
    float warm = pow(1.0 - smoothstep(0.0, 1.0 + h * 0.5, length((vP - bc) / float2(1.0, 0.82))), 2.4) / (1.0 + h * 2.5);
    lit += float3(0.62, 0.15, 0.06) * warm * (0.05 + 0.012 * uGlow) * (1.0 + uLight * 2.0);
    float sb = (1.0 - smoothstep(0.3, 1.22 + h * 0.6, mochiEll(vP, bc, float2(0.68, 0.54) * uBody.w * (1.0 + h * 0.35), uYaw))) * 0.66 / (1.0 + h * 2.4);
    float sl = (1.0 - smoothstep(0.25, 1.2, mochiEll(vP, uFootL.xy, float2(0.21, 0.29), uYaw))) * 0.8 / (1.0 + uFootL.z * 16.0 + h * 4.0);
    float sr = (1.0 - smoothstep(0.25, 1.2, mochiEll(vP, uFootR.xy, float2(0.21, 0.29), uYaw))) * 0.8 / (1.0 + uFootR.z * 16.0 + h * 4.0);
    float s = (1.0 - (1.0 - sb) * (1.0 - sl) * (1.0 - sr)) * (1.0 - 0.45 * uLight);
    float n = mochiHash(floor(vP * 900.0)) - 0.5;
    float3 rgb = max(lit * (1.0 - s) + n * 0.0009 * pool, 0.0);
    float alpha = clamp(1.0 - (1.0 - a) * (1.0 - s * 0.88) + n * 0.006 * step(0.004, a + s), 0.0, 1.0);
    _output.color = float4(rgb, alpha);
    """
}
