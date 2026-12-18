import AVFoundation

/// Mochi's sounds: the web app's synth, rendered to files by tools/export-sfx.py.
/// Uses the ambient audio session, so music keeps playing and the Ring/Silent switch mutes it.
@MainActor
enum Sound {
    static var on: Bool { UserDefaults.standard.object(forKey: "sounds") as? Bool ?? true }
    private static let master: Float = 0.35
    /// Same spacing as the web, so rapid taps and petting never pile up.
    private static let minGap: [String: TimeInterval] = ["tick": 0.03, "purr": 0.9, "pet": 0.25, "whoosh": 0.12]
    private static var players: [String: [AVAudioPlayer]] = [:]
    private static var last: [String: Date] = [:]
    private static var ready = false

    /// Loads every sound once, off the critical path of launch.
    static func prepare() {
        guard !ready else { return }
        ready = true
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        for name in ["tick", "pass", "fail", "allPass", "levelUp", "hint", "pet", "purr", "poke",
                     "giggle", "nervous", "whoosh", "slow", "card", "open", "close", "xp", "sad", "snore"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { continue }
            // two voices each, so a sound can overlap itself once
            players[name] = (0..<2).compactMap { _ in
                let p = try? AVAudioPlayer(contentsOf: url)
                p?.prepareToPlay()
                return p
            }
        }
    }

    static func play(_ name: String, volume: Float = 1, pitch: Float = 1) {
        guard on else { return }
        prepare()
        if let gap = minGap[name], let t = last[name], Date.now.timeIntervalSince(t) < gap { return }
        last[name] = .now
        guard let pool = players[name], let p = pool.first(where: { !$0.isPlaying }) ?? pool.first else { return }
        p.enableRate = pitch != 1
        p.rate = pitch
        p.volume = master * volume
        p.currentTime = 0
        p.play()
    }

    static func mochi(_ e: MochiEvent) {
        switch e {
        case .poke: play("poke", pitch: .random(in: 0.95...1.08))
        case .flick: play("whoosh")
        case .pet: play("pet")
        case .heart: play("purr", volume: 0.8)
        case .giggle: play("giggle")
        case .dizzy: play("nervous")
        case .celebrate: play("allPass")
        case .wobble: break
        case .land: play("slow", volume: 0.8)
        case .bloom: play("hint")
        case .wave: play("pet", pitch: 1.12)
        }
    }

    static func answer(_ right: Bool) { play(right ? "pass" : "fail") }
    static func tap() { play("tick", pitch: .random(in: 0.97...1.03)) }
}
