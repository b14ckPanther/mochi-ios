import Foundation
import SceneKit
import simd

/// Mochi's moods, the same set as the web app's TeacherMood.
enum MochiMood: String, CaseIterable, Sendable {
    case idle, thinking, talking, pointing, celebrate, encourage, happy, laugh, nervous, sad, sleep
}

enum ParticleKind: CaseIterable { case heart, confetti, spark, puff }
enum TouchZone { case head, body, sprout }

/// Things the brain tells the app about, so it can answer with haptics.
enum MochiEvent: Sendable { case poke, flick, pet, giggle, dizzy, celebrate, wobble, heart, land, bloom, wave }

// ------------------------------------------------------------------ poses

private enum Ch: Int, CaseIterable {
    case chev, arc, round, swirl, eyeRot, eyeTilt, eyeH, eyeW, eyeY, gazeX, gazeY
    case mouth, open, laugh, sweat, glow, spin, star, extL, extR
    case squash, crouch, rootRoll, roll, pitch, yaw, armL, armR
    case bend, lean, breath, breathAmp
}

/// One value per channel, indexed by Ch.
private struct Pose {
    var v = [Float](repeating: 0, count: Ch.allCases.count)
    subscript(_ c: Ch) -> Float {
        get { v[c.rawValue] }
        set { v[c.rawValue] = newValue }
    }
    func with(_ changes: [Ch: Float]) -> Pose {
        var p = self
        for (k, x) in changes { p[k] = x }
        return p
    }
}

private let SPRUNG: Set<Ch> = [.squash, .crouch, .rootRoll, .roll, .pitch, .yaw, .armL, .armR]
private let PASS: Set<Ch> = [.bend, .lean, .breath, .breathAmp, .open]

private let BASE: Pose = Pose().with([
    .eyeH: 1, .eyeW: 1, .open: 1, .glow: 1, .spin: 0.45, .star: 1,
    .yaw: -0.05, .armL: -0.42, .armR: -0.42, .bend: 0.1, .breath: 0.27, .breathAmp: 1,
])

private let POSES: [MochiMood: Pose] = [
    .idle: BASE,
    .thinking: BASE.with([.gazeX: 0.72, .gazeY: 0.85, .eyeH: 0.94, .roll: -0.11, .yaw: 0.1, .armR: 0.62, .armL: -0.5, .bend: 0.42, .lean: -0.1, .glow: 0.85, .spin: 0.22, .breath: 0.22]),
    .talking: BASE.with([.mouth: 1, .armL: -0.3, .armR: -0.25, .glow: 1.1, .spin: 0.7, .yaw: -0.02]),
    .pointing: BASE.with([.yaw: -0.52, .gazeX: -0.85, .gazeY: 0.05, .armL: 0.32, .extL: 0.5, .armR: -0.5, .roll: 0.07, .bend: 0.36, .glow: 1.15, .spin: 0.8]),
    .celebrate: BASE.with([.glow: 1.3, .spin: 1.2]),
    .encourage: BASE.with([.eyeH: 0.8, .eyeTilt: 0.05, .gazeY: 0.14, .pitch: 0.11, .crouch: 0.25, .armL: -0.22, .armR: -0.22, .yaw: 0, .bend: 0.05, .lean: 0.12, .glow: 1.18, .spin: 0.22, .breath: 0.2]),
    .happy: BASE.with([.arc: 1, .eyeRot: 1, .eyeY: 0.012, .armL: -0.05, .armR: -0.05, .glow: 1.35, .spin: 2.4, .breath: 0.34, .yaw: 0]),
    .laugh: BASE.with([.chev: 1, .mouth: 1, .laugh: 1, .eyeY: 0.02, .pitch: -0.06, .armL: 0.15, .armR: 0.15, .glow: 1.45, .spin: 3.2, .yaw: 0]),
    .nervous: BASE.with([.eyeH: 0.6, .eyeW: 0.92, .crouch: 0.3, .armL: -0.62, .armR: -0.62, .sweat: 1, .glow: 0.8, .spin: 0.9, .breath: 0.5, .breathAmp: 0.6, .yaw: 0, .bend: -0.05]),
    .sad: BASE.with([.eyeTilt: 0.27, .eyeY: -0.05, .eyeH: 0.86, .gazeY: -0.4, .crouch: 0.9, .squash: 0.055, .pitch: 0.07, .armL: -0.82, .armR: -0.82, .bend: 1.2, .lean: 0.3, .glow: 0.16, .spin: 0.04, .star: 0.86, .breath: 0.15, .breathAmp: 1.7, .yaw: 0]),
    .sleep: BASE.with([.eyeH: 0.09, .eyeW: 1.18, .eyeY: -0.035, .gazeY: -0.5, .crouch: 0.75, .squash: 0.07, .pitch: 0.16, .roll: 0.09, .armL: -0.9, .armR: -0.9, .bend: 1.35, .lean: 0.35, .glow: 0.22, .spin: 0.03, .star: 0.8, .breath: 0.16, .breathAmp: 2.6, .yaw: 0]),
]

private enum ActId { case celebrate, nod, startle, sheepish, dizzy, annoyed, giggle, whoa, look, yawn, tap, sneeze, land, wave, hop }
private let ACT_LEN: [ActId: Float] = [
    .celebrate: 1.5, .nod: 1.7, .startle: 0.5, .sheepish: 1.3, .dizzy: 1.8, .annoyed: 1.4, .giggle: 1.0, .whoa: 0.6, .look: 2.7, .yawn: 2.9, .tap: 2.3, .sneeze: 1.9,
    .land: 1.3, .wave: 1.7, .hop: 0.7,
]
private let QUIRKS: [ActId] = [.look, .yawn, .tap, .sneeze]
private let BARS: [Ch: Float] = [.chev: 0, .arc: 0, .round: 0, .swirl: 0, .eyeRot: 0, .eyeTilt: 0, .eyeH: 1, .eyeW: 1]

// ------------------------------------------------------------------ maths

private let TAU = Float.pi * 2
@inline(__always) private func clamp(_ x: Float, _ a: Float, _ b: Float) -> Float { min(max(x, a), b) }
@inline(__always) private func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) private func sat(_ x: Float) -> Float { clamp(x, 0, 1) }
@inline(__always) private func smooth(_ x: Float) -> Float { let c = sat(x); return c * c * (3 - 2 * c) }
/// 0 before a, 1 between, 0 after b, with soft edges of width e.
private func win(_ t: Float, _ a: Float, _ b: Float, _ e: Float = 0.1) -> Float { smooth((t - a) / e) * (1 - smooth((t - (b - e)) / e)) }
private func bell(_ t: Float, _ c: Float, _ w: Float) -> Float { let q = (t - c) / w; return exp(-(q * q)) }
private func hop(_ t: Float, _ a: Float, _ d: Float) -> Float { let u = (t - a) / d; return u > 0 && u < 1 ? 4 * u * (1 - u) : 0 }
private func rand(_ a: Float, _ b: Float) -> Float { Float.random(in: a ..< b) }
private func hash1(_ n: Float) -> Float { let s = sin(n * 127.1) * 43758.5453; return s - floor(s) }
private func noise1(_ x: Float) -> Float { let i = floor(x); let f = x - i; return mix(hash1(i), hash1(i + 1), f * f * (3 - 2 * f)) }
private func sq(_ x: Float) -> Float { x * x }

private func smoothDamp(_ cur: Float, _ target: Float, _ vel: inout Float, _ time: Float, _ dt: Float) -> Float {
    let omega = 2 / max(1e-4, time)
    let x = omega * dt
    let e = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
    let change = cur - target
    let temp = (vel + omega * change) * dt
    vel = (vel - omega * temp) * e
    return target + (change + temp) * e
}

private struct Spring {
    var x: Float = 0
    var v: Float = 0
    let k: Float
    let zeta: Float
    init(_ k: Float, _ zeta: Float, _ x: Float = 0) { self.k = k; self.zeta = zeta; self.x = x }
    mutating func step(_ target: Float, _ dt: Float) -> Float {
        let c = 2 * zeta * k.squareRoot()
        let h = dt / 2
        for _ in 0 ..< 2 {
            v += (-k * (x - target) - c * v) * h
            x += v * h
        }
        return x
    }
}

private func mixTo(_ p: inout Pose, _ to: [Ch: Float], _ w: Float) {
    if w <= 0 { return }
    for (k, x) in to { p[k] = mix(p[k], x, w) }
}

/// three.js Euler XYZ as a SceneKit quaternion.
func eulerXYZ(_ x: Float, _ y: Float, _ z: Float) -> simd_quatf {
    simd_quatf(angle: x, axis: [1, 0, 0]) * simd_quatf(angle: y, axis: [0, 1, 0]) * simd_quatf(angle: z, axis: [0, 0, 1])
}

private struct Fx {
    var x: Float = 0, y: Float = 0, squash: Float = 0, roll: Float = 0, rootRoll: Float = 0, pitch: Float = 0, yaw: Float = 0
    var armL: Float = 0, armR: Float = 0, footL: Float = 0, footR: Float = 0, air: Float = 0, glow: Float = 1, lid: Float = 1
    var mouthW: Float = 0, kick: Float = 0
}

// ------------------------------------------------------------------ brain

/// Moods, one-shot acts, idle quirks and reactions to touch. Every frame it blends one pose per mood,
/// layers procedural motion and acts on top, then eases the result through springs, so nothing snaps.
/// Runs on SceneKit's render thread; input arrives through MochiRuntime's lock.
final class MochiBrain {
    var emit: (ParticleKind, SIMD3<Float>, Int, Float) -> Void = { _, _, _, _ in }
    var onEvent: (MochiEvent) -> Void = { _ in }
    /// Light given off by the sprout.
    private(set) var glowOut: Float = 1
    /// Lower on a light background, where bloom would wash the star out.
    var starGain: Float = 1

    private let parts: MochiParts
    private let light: SCNLight
    private var mood: MochiMood = .idle
    private var moodT: Float = 0
    private var level = 1
    private var motion: Float = 1
    private var now: Float = 0

    private var w: [MochiMood: Float] = Dictionary(uniqueKeysWithValues: MochiMood.allCases.map { ($0, $0 == .idle ? 1 : 0) })
    private var wv: [MochiMood: Float] = Dictionary(uniqueKeysWithValues: MochiMood.allCases.map { ($0, 0) })
    private var p = BASE
    private var out = BASE
    private var vel = [Float](repeating: 0, count: Ch.allCases.count)
    private var springs = Ch.allCases.map { Spring(230, 0.5, BASE[$0]) }

    private struct Act { var id: ActId; var t: Float; var dir: Float; var fired: Bool }
    private var act: Act?
    private var lastQuirk: ActId?
    private var quirkAt = rand(7, 12)
    private var lastTouch: Float = -10

    private var breathPhase: Float = 0
    private var blinkAt = rand(1.5, 3.5)
    private var blinkT: Float = -1
    private var shiftAt = rand(4, 7)
    private var shiftT: Float = -1
    private var shiftDir: Float = 1
    private var dartAt: Float = 0
    private var dartX: Float = 0
    private var dartY: Float = 0
    private var spinAngle: Float = 0
    private var eyeSpin: Float = 0

    private var pointer = (inside: false, x: Float(0), y: Float(0.6), lastMove: Float(-10))
    private var hoverW: Float = 0, hoverV: Float = 0
    private var over: TouchZone?
    private var pet = (energy: Float(0), dirAcc: Float(0), lastSign: Float(0), lastReversal: Float(-10), time: Float(0), idle: Float(10), fired: false, laughed: false, x: Float(0), heartAt: Float(0))
    private var petW: Float = 0, petV: Float = 0
    private var drag = (active: false, zone: TouchZone?.none, dx: Float(0), dy: Float(0), moved: Float(0), downAt: Float(0), x: Float(0))
    private var pokes: [Float] = []
    private var jRoll = Spring(120, 0.16)
    private var jPitch = Spring(120, 0.18)
    private var jStretch = Spring(150, 0.2)
    private var jTarget = (roll: Float(0), pitch: Float(0), stretch: Float(0))

    // the sprout is two loose joints
    private var sAz = Spring(95, 0.2)
    private var sAx = Spring(95, 0.22)
    private var sBz = Spring(60, 0.18)
    private var sBx = Spring(60, 0.2)
    private var headX: Float = 0
    private var headY: Float = 0
    private var headLift: Float = 0
    private var headVx: Float = 0
    private var headVy: Float = 0
    /// Falling in from above for the intro: start time, height, fall time.
    private var drop: (at: Float, height: Float, fall: Float)?
    private var dropY: Float = 0
    private var stemA = SIMD3<Float>(0, 0, 0)
    private var stemB = SIMD3<Float>(0, 0, 0)

    init(parts: MochiParts) {
        self.parts = parts
        light = SCNLight()
        light.type = .omni
        light.color = UIColor(red: 1, green: 0xA7 / 255, blue: 0x74 / 255, alpha: 1)
        light.attenuationStartDistance = 0
        light.attenuationEndDistance = 2.4
        light.attenuationFalloffExponent = 2
        light.intensity = 0
        let ln = SCNNode()
        ln.light = light
        ln.position = SCNVector3(0, 0.05, 0.16)
        parts.flair.addChildNode(ln)
    }

    // ---- mood

    func setMood(_ m: MochiMood) {
        if m == mood { return }
        mood = m
        moodT = 0
        jStretch.v += 0.9 * motion // a small pop on every change of heart
        if m == .celebrate { start(.celebrate) }
        else if m == .encourage { start(.nod) }
        else if let a = act, a.id == .celebrate || a.id == .nod || QUIRKS.contains(a.id) { act = nil }
        if m == .idle { quirkAt = now + rand(9, 15) }
    }

    func prime(_ m: MochiMood) {
        for k in MochiMood.allCases { w[k] = k == m ? 1 : 0 }
        mood = m
        if m == .celebrate { start(.celebrate) }
        if m == .encourage { start(.nod) }
    }

    func setLevel(_ l: Int) { level = min(max(l, 1), 10) }
    func setReducedMotion(_ reduced: Bool) { motion = reduced ? 0.22 : 1 }
    var currentLevel: Int { level }

    // ---- touch

    /// Pointer on the plane of the face, in world units.
    func pointerAt(_ x: Float, _ y: Float, inside: Bool) {
        if inside && (abs(x - pointer.x) > 0.004 || abs(y - pointer.y) > 0.004) { pointer.lastMove = now }
        pointer.x = x
        pointer.y = y
        pointer.inside = inside
    }

    func hover(_ zone: TouchZone?) { over = zone }

    /// A movement of (dx, dy) world units and `px` points, over the hovered zone or wherever a drag started.
    func stroke(_ dx: Float, _ dy: Float, _ px: Float) {
        let handX = pointer.x
        let zone = drag.active ? drag.zone : over
        if drag.active {
            drag.dx += dx
            drag.dy += dy
            drag.moved += px
        }
        if zone == .head {
            pet.energy = min(1.6, pet.energy + abs(dx) * 2.3 + abs(dy) * 0.9)
            pet.x = handX
            let s: Float = dx > 0 ? 1 : dx < 0 ? -1 : 0
            if s != 0 {
                if s != pet.lastSign {
                    if abs(pet.dirAcc) > 0.035 { pet.lastReversal = now }
                    pet.dirAcc = 0
                    pet.lastSign = s
                }
                pet.dirAcc += dx
            }
            lastTouch = now
        }
    }

    func press(_ zone: TouchZone) {
        let handX = pointer.x
        drag = (true, zone, 0, 0, 0, now, handX)
        lastTouch = now
        if zone == .sprout { flick(handX) }
    }

    func release() {
        if !drag.active { return }
        drag.active = false
        lastTouch = now
        if drag.zone == .body {
            if drag.moved < 7 && now - drag.downAt < 0.35 { poke(drag.x) }
            else if abs(jRoll.x) > 0.3 && !busyWithMood() { start(.whoa) }
        }
        jTarget = (0, 0, 0)
    }

    /// Intro: Mochi falls in from `height` and lands with a squash, a puff and a burst from the sprout.
    func dropIn(height: Float = 2.6, fall: Float = 0.55) {
        drop = (now, height, fall)
        dropY = height
        act = nil
    }

    /// Intro: a wave with the right arm.
    func wave() { start(.wave, 1) }

    /// Later launches: a small hop into place.
    func hopIn() { start(.hop, 1) }

    /// Hands-free versions for VoiceOver actions and the keyboard.
    func pokeNow() { poke(0.2) }
    func flickNow() { flick(0.3) }
    func petNow() {
        pet.energy = 1.4
        pet.lastReversal = now
        pet.x = 0
        lastTouch = now
    }

    private func flick(_ handX: Float) {
        let dir: Float = handX >= headX ? 1 : -1
        sAz.v += 9 * dir
        sBz.v += 14 * dir
        emit(.spark, parts.star.simdWorldPosition, 2, -dir)
        onEvent(.flick)
    }

    private func busyWithMood() -> Bool { act.map { $0.id == .celebrate || $0.id == .nod } ?? false }

    private func poke(_ handX: Float) {
        let dir: Float = handX >= headX ? 1 : -1
        pokes = pokes.filter { now - $0 < 2.6 }
        pokes.append(now)
        jStretch.v += 2.2
        jRoll.v += 1.6 * dir
        onEvent(.poke)
        if busyWithMood() || act?.id == .dizzy || act?.id == .annoyed { return }
        if pokes.count >= 3 {
            pokes = []
            start(.dizzy, dir)
            onEvent(.dizzy)
        } else {
            start(.startle, dir)
            emit(.spark, parts.star.simdWorldPosition, 3, 0)
        }
    }

    private func start(_ id: ActId, _ dir: Float = 1) {
        act = Act(id: id, t: 0, dir: dir, fired: false)
        if id == .celebrate { onEvent(.celebrate) }
    }

    // ---- the frame

    func update(_ rawDt: Float) {
        let dt = min(rawDt, 0.05)
        if dt <= 0 { return }
        now += dt
        moodT += dt
        let t = now
        let m = motion

        // mood weights. Celebrate hands back to the resting pose once the jump has landed.
        let target: MochiMood = mood == .celebrate && moodT > 1.5 ? .idle : mood
        for k in MochiMood.allCases {
            var v = wv[k]!
            w[k] = smoothDamp(w[k]!, k == target ? 1 : 0, &v, 0.16, dt)
            wv[k] = v
        }
        let wIdle = w[.idle]!, wHappy = w[.happy]!, wLaugh = w[.laugh]!, wTalk = w[.talking]!, wThink = w[.thinking]!
        let wPoint = w[.pointing]!, wNerv = w[.nervous]!, wSad = w[.sad]!
        for c in Ch.allCases {
            var s: Float = 0
            for (k, wk) in w where wk > 0.0001 { s += wk * POSES[k]![c] }
            p[c] = s
        }

        var fx = Fx()

        // breathing
        breathPhase += dt * TAU * p[.breath]
        let br = sin(breathPhase)
        fx.squash += 0.017 * p[.breathAmp] * br * mix(0.5, 1, m)
        fx.armL += 0.035 * br
        fx.armR += 0.035 * br

        // idle: weight shifts and a wandering eye
        if t > shiftAt {
            shiftT = 0
            shiftDir = -shiftDir
            shiftAt = t + rand(5, 9)
        }
        if shiftT >= 0 {
            shiftT += dt
            let e = win(shiftT, 0, 2.6, 0.7) * wIdle * m
            p[.rootRoll] += shiftDir * 0.04 * e
            fx.x -= shiftDir * 0.018 * e
            if shiftDir > 0 { fx.footR += 0.012 * e } else { fx.footL += 0.012 * e }
            if shiftT > 2.6 { shiftT = -1 }
        }
        p[.gazeX] += 0.17 * sin(t * 0.41 + 0.7) * wIdle
        p[.gazeY] += 0.07 * sin(t * 0.29) * wIdle

        // happy: sway with a little hop at each end
        do {
            let ph = t * TAU * 0.85
            let k = wHappy * m
            p[.rootRoll] += 0.075 * sin(ph) * k
            fx.y += 0.05 * sq(sin(ph)) * k
            fx.squash += 0.035 * cos(2 * ph) * k
            fx.armL += 0.24 * sin(ph + 0.5) * k
            fx.armR -= 0.24 * sin(ph + 0.5) * k
            p[.bend] += 0.22 * sin(ph - 0.7) * k
        }

        // laugh: fast shoulder bounce, wiggling arms, flickering sprout
        let laughBeat = sin(t * TAU * 5.6)
        do {
            let k = wLaugh * m
            let env = 0.65 + 0.35 * sin(t * TAU * 0.7)
            fx.squash += 0.05 * laughBeat * env * k
            fx.y += 0.024 * max(0, -laughBeat) * env * k
            fx.armL += 0.3 * sin(t * TAU * 5.6 + 0.8) * k
            fx.armR += 0.3 * sin(t * TAU * 5.6 + 2.2) * k
            fx.glow *= 1 + 0.3 * wLaugh * sin(t * TAU * 9.1) * sin(t * TAU * 1.3)
            fx.mouthW += 0.1 * laughBeat * wLaugh
            p[.open] -= wLaugh * 0.18 * (0.5 - 0.5 * laughBeat)
        }

        // talking: syllables with short pauses
        do {
            let k = wTalk
            let gate = smooth((sin(t * 1.45) + 0.78) / 0.5)
            let syl = abs(sin(t * TAU * 2.7 + 0.8 * sin(t * 1.9)))
            let open = gate * (0.16 + 0.84 * syl * (0.6 + 0.4 * sin(t * TAU * 0.63 + 1)))
            p[.open] -= k * (1 - open)
            fx.squash += 0.014 * (syl - 0.5) * gate * k * m
            fx.y += 0.008 * syl * gate * k * m
            p[.armR] += 0.4 * smooth(sin(t * 0.9) * 1.5) * gate * k
            p[.armL] += 0.3 * smooth(sin(t * 0.9 + 2.4) * 1.5) * gate * k
            fx.armR += 0.07 * sin(t * 5.1) * gate * k * m
            p[.yaw] += 0.07 * sin(t * 0.8) * k
            p[.roll] += 0.03 * sin(t * 1.1) * k
            fx.glow *= 1 + 0.25 * open * k
        }

        // thinking: slow sway, a tapping nub, a dim pulsing sprout
        do {
            let k = wThink
            p[.roll] += 0.02 * sin(t * 0.7) * k
            p[.gazeX] += 0.12 * sin(t * 0.53) * k
            p[.gazeY] += 0.06 * sin(t * 0.37 + 1) * k
            fx.armR += 0.08 * sq(max(0, sin(t * TAU * 1.1))) * k * m
            fx.glow *= 1 - k * (0.16 + 0.2 * sin(t * TAU * 0.33))
            p[.bend] += 0.12 * sin(t * 0.9) * k
        }

        // pointing: small jabs, and a glance back now and then
        do {
            let k = wPoint
            let jab = pow(max(0, sin(t * TAU * 0.7)), 3)
            p[.extL] += 0.22 * jab * k * m
            fx.x -= 0.015 * jab * k * m
            let peek = win((t * 0.3).truncatingRemainder(dividingBy: 1), 0.72, 0.95, 0.07)
            p[.gazeX] += 0.8 * peek * k
        }

        // nervous: darting eyes, shivers, tapping feet, an unsteady sprout
        do {
            let k = wNerv
            if t > dartAt {
                dartX = rand(-1, 1)
                dartY = rand(-0.5, 0.45)
                dartAt = t + rand(0.22, 0.7)
            }
            p[.gazeX] += dartX * 0.85 * k
            p[.gazeY] += dartY * 0.6 * k
            fx.x += 0.006 * sin(t * TAU * 16) * (0.5 + 0.5 * sin(t * 2.3)) * k * m
            fx.roll += 0.012 * sin(t * TAU * 12.3) * k * m
            let burst = smooth((sin(t * 1.7) + 0.3) / 0.4)
            fx.footL += 0.04 * max(0, sin(t * TAU * 4.6)) * burst * k * m
            fx.footR += 0.04 * max(0, sin(t * TAU * 4.6 + .pi)) * burst * k * m
            fx.armL += 0.05 * sin(t * TAU * 9) * k * m
            fx.armR += 0.05 * sin(t * TAU * 9 + 1) * k * m
            fx.glow *= 1 + k * (-0.3 + 0.6 * noise1(t * 9))
            p[.spin] += k * 2 * (noise1(t * 3 + 5) - 0.5)
            fx.kick += k * 0.6 * (noise1(t * 14) - 0.5) * m
        }

        // sad: the sprout sways as it hangs
        p[.bend] += 0.08 * sin(t * 0.6) * wSad

        // after the celebration jump: pleased eyes, and a warmer sprout while the mood lasts
        if mood == .celebrate {
            mixTo(&p, BARS.merging([.arc: 1, .eyeRot: 1]) { $1 }, win(moodT, 1.3, 2.6, 0.25))
            p[.glow] += 0.3 * smooth((moodT - 1.4) / 0.4)
            p[.spin] += 0.8 * smooth((moodT - 1.4) / 0.4)
        }

        // ---- being petted
        pet.energy *= exp(-2.4 * dt)
        let petting = pet.energy > 0.3 && (t - pet.lastReversal < 1.1 || (drag.active && drag.zone == .head))
        if petting {
            pet.time += dt
            pet.idle = 0
            lastTouch = t
            if pet.time >= 1 && !pet.fired {
                pet.fired = true
                onEvent(.pet)
            }
            if pet.time >= 2 && !pet.laughed && !busyWithMood() {
                pet.laughed = true
                start(.giggle)
                emit(.heart, headTop(), 3, 0)
                onEvent(.giggle)
            }
            if t > pet.heartAt && pet.time > 0.35 {
                pet.heartAt = t + rand(0.32, 0.5)
                var h = headTop()
                h.x += clamp(pet.x - headX, -0.4, 0.4)
                emit(.heart, h, 1, 0)
                onEvent(.heart)
            }
        } else {
            pet.idle += dt
            if pet.idle > 0.9 {
                pet.time = 0
                pet.fired = false
                pet.laughed = false
            }
        }
        petW = smoothDamp(petW, petting || pet.idle < 0.35 ? 1 : 0, &petV, 0.12, dt)
        let pw = petW
        if pw > 0.001 {
            mixTo(&p, BARS.merging([.arc: 1, .eyeRot: 1, .eyeY: 0.01, .mouth: 0, .sweat: 0]) { $1 }, pw)
            p[.squash] += (0.08 + 0.05 * min(1, pet.energy)) * pw
            p[.crouch] += 0.6 * pw
            p[.roll] += clamp(-(pet.x - headX) * 0.24, -0.15, 0.15) * pw
            p[.pitch] += 0.04 * pw
            p[.armL] += 0.32 * pw
            p[.armR] += 0.32 * pw
            p[.glow] += 0.55 * pw
            p[.spin] += 2.2 * pw
            p[.bend] = mix(p[.bend], clamp(-(pet.x - headX) * 0.9, -0.5, 0.5), pw)
            p[.lean] = mix(p[.lean], 0, pw)
        }

        // ---- eyes follow the finger or pointer
        let hovering = pointer.inside && t - pointer.lastMove < 4.5
        hoverW = smoothDamp(hoverW, hovering ? 1 : 0, &hoverV, 0.2, dt)
        if hoverW > 0.001 {
            let gx = clamp((pointer.x - headX) / 0.85, -1, 1)
            let gy = clamp((pointer.y - (Spec.eyeY + headY)) / 0.75, -1, 1)
            let wg = hoverW * 0.92 * (1 - pw) * (1 - 0.45 * (wPoint + wThink + wNerv))
            p[.gazeX] = mix(p[.gazeX], gx, wg)
            p[.gazeY] = mix(p[.gazeY], gy, wg)
            p[.yaw] += 0.09 * gx * wg
            p[.pitch] -= 0.03 * gy * wg
        }

        // ---- dragged like a jelly toy
        if drag.active && drag.zone == .body && drag.moved > 7 {
            jTarget.roll = clamp(-drag.dx * 0.85, -0.55, 0.55)
            jTarget.stretch = clamp(drag.dy * 0.45, -0.22, 0.26)
            jTarget.pitch = clamp(-drag.dy * 0.12, -0.1, 0.1)
            p[.eyeW] += 0.12
            p[.eyeH] += 0.06
            lastTouch = t
        }
        fx.roll += jRoll.step(jTarget.roll, dt)
        fx.pitch += jPitch.step(jTarget.pitch, dt)
        fx.squash -= jStretch.step(jTarget.stretch, dt)
        fx.x += -jRoll.x * 0.12

        // ---- idle quirks
        if mood != .idle || act != nil || pw > 0.05 || drag.active || t - lastTouch < 4 {
            if quirkAt - t < 3 { quirkAt = t + rand(4, 8) }
        } else if t > quirkAt {
            let pool = QUIRKS.filter { $0 != lastQuirk }
            let id = pool.randomElement()!
            lastQuirk = id
            quirkAt = t + rand(10, 20)
            start(id, Bool.random() ? -1 : 1)
        }

        // ---- falling in
        if let d = drop {
            let u = (t - d.at) / d.fall
            if u >= 1 {
                drop = nil
                dropY = 0
                jStretch.v += 5.5 * mix(0.4, 1, m)
                start(.land, 1)
                emit(.puff, parts.root.simdConvertPosition([0, 0.08, 0.25], to: nil), 2, 0)
                onEvent(.land)
            } else {
                dropY = d.height * (1 - u * u)
                // stretched tall while falling
                fx.squash -= 0.12 * u * m
                p[.eyeW] -= 0.06 * u
                lastTouch = t
            }
        }

        // ---- acts
        if act != nil { runAct(dt, &fx) }

        // ---- blinking (only bar-like eyes blink)
        if t > blinkAt {
            blinkT = 0
            blinkAt = t + (Float.random(in: 0 ..< 1) < 0.18 ? 0.3 : rand(2.2, 5.5) * (1 + wSad - 0.5 * wNerv))
        }
        if blinkT >= 0 {
            blinkT += dt
            let b = blinkT < 0.055 ? blinkT / 0.055 : 1 - (blinkT - 0.055) / 0.11
            if blinkT > 0.165 { blinkT = -1 }
            fx.lid *= 1 - 0.9 * smooth(b) * (1 - sat(p[.arc] + p[.chev] + p[.swirl]))
        }

        // ---- ease everything
        for c in Ch.allCases {
            if PASS.contains(c) { out[c] = p[c] }
            else if SPRUNG.contains(c) { out[c] = springs[c.rawValue].step(p[c], dt) }
            else { out[c] = smoothDamp(out[c], p[c], &vel[c.rawValue], c == .gazeX || c == .gazeY ? 0.085 : 0.065, dt) }
        }

        write(out, fx, dt)
    }

    private func headTop() -> SIMD3<Float> {
        parts.root.simdConvertPosition([0, Spec.bodyTop, 0.1], to: nil)
    }

    private func runAct(_ dt: Float, _ fx: inout Fx) {
        guard var a = act else { return }
        a.t += dt
        let u = a.t
        let m = motion
        let t = now
        var fire: (() -> Void)?
        func once(_ at: Float, _ fn: @escaping () -> Void) {
            if !a.fired && u >= at {
                a.fired = true
                fire = fn
            }
        }

        switch a.id {
        case .celebrate:
            let ha = hop(u, 0.17, 0.56)
            let hb = hop(u, 0.86, 0.3)
            fx.y += (0.36 * m + 0.03) * ha + 0.08 * m * hb
            fx.air = max(ha, hb * 0.5)
            p[.squash] += 0.2 * win(u, 0, 0.19, 0.09) - 0.15 * win(u, 0.17, 0.52, 0.1) + 0.26 * win(u, 0.71, 0.86, 0.05) + 0.1 * win(u, 1.14, 1.25, 0.05)
            p[.crouch] += 0.9 * win(u, 0, 0.19, 0.09) + 0.8 * win(u, 0.71, 0.88, 0.06)
            mixTo(&p, BARS.merging([.chev: 1, .eyeY: 0.02]) { $1 }, win(u, 0.03, 1.35, 0.1))
            let up = win(u, 0.1, 1.25, 0.14)
            p[.armL] = mix(p[.armL], 1.05, up)
            p[.armR] = mix(p[.armR], 1.05, up)
            fx.armL += 0.22 * sin(u * 34) * ha * m
            fx.armR += 0.22 * sin(u * 34 + 1.5) * ha * m
            if u > 0.17 {
                p[.glow] += 1.7 * exp(-(u - 0.17) * 2.2)
                p[.spin] += 10 * exp(-(u - 0.17) * 1.8)
                p[.star] += 0.45 * exp(-(u - 0.17) * 3)
            }
            once(0.22) { [self] in emit(.confetti, headTop(), m < 1 ? 6 : 16, 0) }
        case .nod:
            let n = sq(sin(.pi * sat((u - 0.25) / 1.3)))
            p[.pitch] += 0.17 * n
            p[.crouch] += 0.3 * n
            fx.lid *= 1 - 0.9 * bell(u, 0.9, 0.11)
        case .startle:
            fx.y += 0.11 * hop(u, 0, 0.3) * mix(0.3, 1, m)
            fx.air = hop(u, 0, 0.3) * 0.6
            mixTo(&p, BARS.merging([.round: 1, .mouth: 0]) { $1 }, win(u, 0, 0.7, 0.05))
            p[.armL] = mix(p[.armL], 0.55, win(u, 0, 0.45, 0.06))
            p[.armR] = mix(p[.armR], 0.55, win(u, 0, 0.45, 0.06))
            p[.star] += 0.5 * exp(-u * 6)
            p[.glow] += 1.3 * exp(-u * 5)
            p[.spin] += 8 * exp(-u * 4)
        case .sheepish:
            let e = win(u, 0, 1.3, 0.22)
            mixTo(&p, BARS.merging([.eyeH: 0.7, .gazeX: -a.dir * 0.75, .gazeY: -0.32, .mouth: 0]) { $1 }, e)
            p[.roll] += a.dir * 0.05 * e
            p[.armL] = mix(p[.armL], -0.62, e)
            p[.armR] = mix(p[.armR], -0.62, e)
            p[.crouch] += 0.3 * e
            fx.lid *= 1 - 0.9 * min(1, bell(u, 0.38, 0.05) + bell(u, 0.62, 0.05))
        case .dizzy:
            let e = win(u, 0, 1.8, 0.22)
            mixTo(&p, BARS.merging([.swirl: 1, .mouth: 0]) { $1 }, e)
            eyeSpin += dt * 8
            let ph = u * TAU * 1.15
            fx.roll += 0.13 * sin(ph) * e * mix(0.4, 1, m)
            fx.pitch += 0.07 * cos(ph) * e * mix(0.4, 1, m)
            fx.x += 0.03 * sin(ph + 1) * e * m
            p[.armL] = mix(p[.armL], -0.75, e)
            p[.armR] = mix(p[.armR], -0.75, e)
            p[.bend] += 0.7 * sin(ph - 0.8) * e
            fx.glow *= 1 - 0.35 * e * noise1(t * 11)
        case .annoyed:
            let e = win(u, 0, 1.4, 0.16)
            mixTo(&p, BARS.merging([.chev: 1, .eyeH: 0.78, .eyeY: -0.015, .mouth: 0]) { $1 }, e)
            p[.squash] += -0.085 * win(u, 0.08, 0.58, 0.14) + 0.13 * win(u, 0.56, 0.72, 0.05)
            p[.yaw] += 0.2 * a.dir * win(u, 0.2, 1.25, 0.2)
            p[.armL] = mix(p[.armL], 0.02, e)
            p[.armR] = mix(p[.armR], 0.02, e)
            p[.extL] -= 0.14 * e
            p[.extR] -= 0.14 * e
            p[.glow] += 0.9 * bell(u, 0.62, 0.1)
            let dir = a.dir
            once(0.58) { [self] in
                sAz.v += 7 * dir
                emit(.puff, parts.root.simdConvertPosition([0, Spec.armY + 0.1, 0.2], to: nil), 2, 0)
            }
        case .giggle:
            let e = win(u, 0, 1.0, 0.13)
            mixTo(&p, BARS.merging([.chev: 1, .eyeY: 0.02, .mouth: 1, .laugh: 1, .open: 0.85]) { $1 }, e)
            let beat = sin(u * TAU * 6)
            fx.squash += 0.05 * beat * e * m
            fx.y += 0.022 * max(0, -beat) * e * m
            fx.armL += 0.3 * sin(u * TAU * 6 + 0.8) * e * m
            fx.armR += 0.3 * sin(u * TAU * 6 + 2.2) * e * m
            fx.mouthW += 0.1 * beat * e
            p[.pitch] -= 0.05 * e
        case .whoa:
            mixTo(&p, BARS.merging([.round: 1, .mouth: 0]) { $1 }, win(u, 0, 0.6, 0.1))
        case .look:
            let l = win(u, 0.1, 1.15, 0.22)
            let r = win(u, 1.35, 2.4, 0.22)
            p[.gazeX] += a.dir * (0.95 * r - 0.95 * l)
            p[.gazeY] += 0.2 * (l + r)
            p[.yaw] += a.dir * 0.16 * (r - l)
            p[.bend] += a.dir * 0.25 * (l - r)
            fx.lid *= 1 - 0.9 * bell(u, 1.25, 0.06)
        case .yawn:
            let e = win(u, 0.15, 2.3, 0.55)
            mixTo(&p, BARS.merging([.eyeH: 0.13, .eyeY: 0.01, .mouth: 1, .laugh: 0, .open: 0.3 + 0.9 * e]) { $1 }, smooth(e * 1.6))
            p[.squash] -= 0.09 * e
            p[.pitch] -= 0.07 * e
            p[.armL] += 0.75 * e
            p[.armR] += 0.75 * e
            p[.bend] *= 1 - e
            fx.roll += 0.03 * sin(u * 42) * win(u, 2.35, 2.8, 0.12) * m
        case .tap:
            let e = win(u, 0.1, 2.2, 0.2)
            let ph = (u - 0.1) * TAU * 4.5
            fx.footL += 0.055 * max(0, sin(ph)) * e * mix(0.4, 1, m)
            fx.footR += 0.055 * max(0, sin(ph + .pi)) * e * mix(0.4, 1, m)
            fx.y += 0.012 * abs(sin(ph)) * e * m
            fx.rootRoll += 0.035 * sin(ph / 2) * e * m
            mixTo(&p, BARS.merging([.arc: 1, .eyeRot: 1]) { $1 }, e)
            p[.armL] += (0.45 + 0.2 * sin(ph / 2)) * e
            p[.armR] += (0.45 - 0.2 * sin(ph / 2)) * e
            p[.spin] += 2 * e
        case .sneeze:
            let aa = win(u, 0.1, 1.02, 0.3)
            let choo = win(u, 0.98, 1.18, 0.05)
            mixTo(&p, BARS.merging([.eyeH: 0.42]) { $1 }, aa * (1 - choo))
            mixTo(&p, BARS.merging([.eyeH: 0.12]) { $1 }, choo)
            mixTo(&p, BARS.merging([.round: 1]) { $1 }, win(u, 1.2, 1.6, 0.08))
            p[.pitch] += -0.1 * aa + 0.22 * choo
            p[.squash] += -0.06 * aa + 0.16 * choo
            p[.lean] += -0.6 * aa
            fx.y += 0.006 * sin(u * 50) * win(u, 0.5, 0.95, 0.1) * m
            if u > 1 { p[.glow] += 1.4 * exp(-(u - 1) * 6) }
            once(1.0) { [self] in
                sAx.v += 8
                sBx.v += 12
                emit(.spark, parts.star.simdWorldPosition, 1, 0)
            }
        case .land:
            // squash on impact, then a burst from the sprout and pleased eyes
            p[.squash] += 0.22 * win(u, 0, 0.32, 0.08)
            p[.crouch] += 0.7 * win(u, 0, 0.35, 0.1)
            p[.armL] = mix(p[.armL], 0.5, win(u, 0.0, 0.5, 0.1))
            p[.armR] = mix(p[.armR], 0.5, win(u, 0.0, 0.5, 0.1))
            mixTo(&p, BARS.merging([.round: 1]) { $1 }, win(u, 0.0, 0.4, 0.06))
            mixTo(&p, BARS.merging([.arc: 1, .eyeRot: 1]) { $1 }, win(u, 0.42, 1.3, 0.15))
            if u > 0.35 {
                p[.glow] += 2.2 * exp(-(u - 0.35) * 2.6)
                p[.spin] += 12 * exp(-(u - 0.35) * 2)
                p[.star] += 0.55 * exp(-(u - 0.35) * 3.2)
            }
            once(0.38) { [self] in
                emit(.spark, parts.star.simdWorldPosition, 6, 0)
                emit(.confetti, headTop(), m < 1 ? 4 : 12, 0)
                onEvent(.bloom)
            }
        case .wave:
            let e = win(u, 0, 1.7, 0.25)
            p[.armR] = mix(p[.armR], 1.25, e)
            fx.armR += 0.32 * sin(u * TAU * 2.6) * e * mix(0.3, 1, m)
            p[.extR] += 0.12 * e
            p[.roll] -= 0.05 * e
            mixTo(&p, BARS.merging([.arc: 1, .eyeRot: 1]) { $1 }, e)
            p[.spin] += 1.5 * e
            once(0.2) { [self] in onEvent(.wave) }
        case .hop:
            fx.y += 0.13 * hop(u, 0.08, 0.36) * mix(0.3, 1, m)
            fx.air = hop(u, 0.08, 0.36) * 0.6
            p[.squash] += 0.12 * win(u, 0, 0.1, 0.04) + 0.14 * win(u, 0.42, 0.56, 0.04)
            mixTo(&p, BARS.merging([.arc: 1, .eyeRot: 1]) { $1 }, win(u, 0.1, 0.7, 0.1))
            p[.glow] += 0.8 * bell(u, 0.3, 0.15)
            p[.spin] += 4 * bell(u, 0.3, 0.2)
        }

        if u >= ACT_LEN[a.id]! {
            if a.id == .startle { act = Act(id: .sheepish, t: 0, dir: a.dir, fired: false) }
            else if a.id == .dizzy { act = Act(id: .annoyed, t: 0, dir: a.dir, fired: false) }
            else { act = nil }
        } else {
            act = a
        }
        fire?()
    }

    private func write(_ o: Pose, _ fx: Fx, _ dt: Float) {
        let P = parts
        let t = now
        let m = motion

        // root: rocking and jumping carry the feet with them
        let x = fx.x
        let y = max(0, fx.y)
        P.root.simdPosition = [x, y + dropY, 0]
        P.root.simdOrientation = eulerXYZ(0, o[.yaw] + fx.yaw, o[.rootRoll] + fx.rootRoll)

        // body: squash and stretch from the base, leaning over planted feet
        let sqz = clamp(o[.squash] + fx.squash, -0.3, 0.42)
        let wide = 1 + sqz * 0.55
        P.body.simdScale = [wide, 1 - sqz, wide]
        let crouch = clamp(o[.crouch], -0.5, 1.4)
        P.body.simdPosition = [0, Spec.bodyY0 - crouch * 0.04, 0]
        let roll = o[.roll] + fx.roll
        P.body.simdOrientation = eulerXYZ(o[.pitch] + fx.pitch, 0, roll)
        let bulge = clamp(sqz * 2.4, -0.5, 1)
        P.body.morpher?.setWeight(CGFloat(bulge), forTargetAt: 0)

        // feet
        let air = sat(fx.air)
        func foot(_ f: SCNNode, _ sx: Float, _ lift: Float) {
            f.simdPosition = [sx * (Spec.footX + crouch * 0.012 + max(0, sqz) * 0.05), Spec.ankleY + lift - air * 0.03, 0.02]
            f.simdOrientation = eulerXYZ(-lift * 5 + air * 0.4, sx * (0.08 + crouch * 0.06), -sx * air * 0.12)
        }
        foot(P.footL, -1, fx.footL)
        foot(P.footR, 1, fx.footR)

        // arms
        let armOut = bulge * Spec.bulgeAt(Spec.armY) * Spec.armX * 0.7
        P.armL.simdPosition = [-(Spec.armX + armOut), Spec.armY - Spec.bodyY0, Spec.armZ]
        P.armR.simdPosition = [Spec.armX + armOut, Spec.armY - Spec.bodyY0, Spec.armZ]
        P.armL.simdOrientation = eulerXYZ(0, 0, -(o[.armL] + fx.armL))
        P.armR.simdOrientation = eulerXYZ(0, 0, o[.armR] + fx.armR)
        P.armL.simdScale = [1 + o[.extL], 1, 1]
        P.armR.simdScale = [1 + o[.extR], 1, 1]

        // face: slides over the surface with the gaze
        let ox = o[.gazeX] * 0.085
        let oy = o[.eyeY] + o[.gazeY] * 0.052
        func onSurface(_ obj: SCNNode, _ px: Float, _ py: Float, _ lift: Float, _ spin: Float) {
            let swell = 1 + bulge * Spec.bulgeAt(py)
            let z = Spec.bodySurfaceZ(px, py)
            let e: Float = 0.02
            let n = simd_normalize(SIMD3<Float>(
                -(Spec.bodySurfaceZ(px + e, py) - Spec.bodySurfaceZ(px - e, py)) / (2 * e),
                -(Spec.bodySurfaceZ(px, py + e) - Spec.bodySurfaceZ(px, py - e)) / (2 * e), 1))
            obj.simdPosition = [px * swell, py - Spec.bodyY0, z * swell + lift]
            obj.simdOrientation = simd_quatf(from: [0, 0, 1], to: n) * simd_quatf(angle: spin, axis: [0, 0, 1])
        }
        let swirl = sat(o[.swirl])
        let spinL = o[.eyeRot] * (.pi / 2) - o[.eyeTilt] + eyeSpin.truncatingRemainder(dividingBy: TAU) * swirl
        let lid = clamp(o[.eyeH] * fx.lid, 0.06, 1.4)
        onSurface(P.eyeL, -Spec.eyeX + ox, Spec.eyeY + oy, 0.004, spinL)
        onSurface(P.eyeR, Spec.eyeX + ox, Spec.eyeY + oy, 0.004, -spinL)
        let morphs = [sat(o[.chev]), sat(o[.arc]), sat(o[.round]), swirl]
        let total = morphs.reduce(0, +)
        let norm: Float = total > 1 ? 1 / total : 1
        for eye in [P.eyeL, P.eyeR] {
            eye.simdScale = [o[.eyeW], lid, 1]
            for i in 0 ..< 4 { eye.morpher?.setWeight(CGFloat(morphs[i] * norm), forTargetAt: i) }
        }

        let mouth = smooth(o[.mouth])
        P.mouth.isHidden = mouth <= 0.02
        if !P.mouth.isHidden {
            let open = sat(o[.open])
            let lg = sat(o[.laugh])
            onSurface(P.mouth, ox * 0.7, Spec.mouthY + oy * 0.6 - lg * 0.012, -0.004, 0)
            let size = mouth * (1.25 - 0.25 * lg)
            P.mouth.simdScale = [size * (0.85 + 0.15 * open + fx.mouthW), size * (0.2 + 0.8 * open), 1]
            P.mouth.morpher?.setWeight(CGFloat(lg), forTargetAt: 0)
        }

        // sweat drop: forms on the brow, slides, lets go
        let sweat = sat(o[.sweat])
        P.sweat.isHidden = sweat <= 0.02
        if !P.sweat.isHidden {
            let ph = (t * 0.5).truncatingRemainder(dividingBy: 1)
            let sx: Float = 0.36
            let sy = 0.93 - 0.2 * ph * ph
            let size = sweat * smooth(ph / 0.15) * (1 - smooth((ph - 0.82) / 0.18))
            P.sweat.simdPosition = [sx, sy - Spec.bodyY0, Spec.bodySurfaceZ(sx, sy) + 0.03]
            P.sweat.simdScale = SIMD3(repeating: max(0.001, size))
        }

        // sprout: two loose joints that lag behind the head and settle with a wobble
        let hx = x - (o[.rootRoll] + roll) * 0.95
        let hy = y + dropY - sqz * 0.9
        let vx = (hx - headX) / dt
        let vy = (hy - headLift) / dt
        headVx = mix(headVx, vx, 0.35)
        headVy = mix(headVy, vy, 0.35)
        headX = hx
        headLift = hy
        headY = y
        let lagZ = clamp(headVx * 0.5, -0.9, 0.9) * mix(0.4, 1, m)
        let lagX = clamp(-headVy * 0.22, -0.7, 0.7) * mix(0.4, 1, m)
        let sway = 0.035 * sin(t * 1.3) * m
        sAz.v += fx.kick
        // clamped so the star can whip about but never dips into the head
        stemA = [clamp(sAx.step(o[.lean] * 0.45 + lagX * 0.6, dt), -0.45, 0.45), 0,
                 clamp(sAz.step(o[.bend] * 0.42 + lagZ * 0.7 + sway - roll * 0.5, dt), -0.7, 0.7)]
        stemB = [clamp(sBx.step(o[.lean] * 0.6 + lagX, dt), -0.6, 0.6), 0,
                 clamp(sBz.step(o[.bend] * 0.6 + lagZ + sway * 1.5, dt), -0.95, 0.95)]
        P.stemA.simdOrientation = eulerXYZ(stemA.x, 0, stemA.z)
        P.stemB.simdOrientation = eulerXYZ(stemB.x, 0, stemB.z)

        // the star
        let glow = max(0.02, o[.glow] * fx.glow)
        spinAngle += dt * o[.spin] * mix(0.35, 1, m)
        P.flair.simdOrientation = eulerXYZ(-(stemA.x + stemB.x) * 0.7, 0, -(stemA.z + stemB.z) * 0.85)
        P.star.simdOrientation = eulerXYZ(0, 0, -spinAngle)
        P.star.simdScale = SIMD3(repeating: o[.star] * (1 + 0.035 * sin(t * 2.1) * m))
        let k = sat((glow - 0.12) / 0.75)
        let c = SIMD3<Float>(0xB5, 0x52, 0x2C) / 255 * (1 - k) + SIMD3<Float>(0xFF, 0xA4, 0x5E) / 255 * k
        P.glow.emission.contents = UIColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
        P.glow.emission.intensity = CGFloat((0.55 + 2.0 * min(glow, 3.2)) * MochiLook.starGlow * starGain)
        // ease the light off as the star swings close to the head, so it warms without a hot spot
        let lightPos = P.flair.simdConvertPosition([0, 0.05, 0.16], to: nil)
        let headPos = P.body.simdConvertPosition([0, Spec.bodyTop - Spec.bodyY0, 0.05], to: nil)
        let near = simd_distance(lightPos, headPos)
        light.intensity = CGFloat(MochiLook.sproutLight * 0.3 * pow(min(glow, 1.7), 1.3) * min(1, sq(near / 0.3)))
        glowOut = glow
        P.petals.isHidden = level < 3
        if level >= 3 { P.petals.simdScale = SIMD3(repeating: 0.72 + 0.28 * sat(Float(level - 3) / 3)) }
    }
}
