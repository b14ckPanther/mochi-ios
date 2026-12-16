import Foundation

/// One question the app can grade on its own.
struct PracticeCard: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable, CaseIterable {
        case predict, bug, complexity, check, pattern

        var label: String {
            switch self {
            case .predict: "Predict the output"
            case .bug: "Spot the bug"
            case .complexity: "Pick the complexity"
            case .check: "Quick check"
            case .pattern: "Name the pattern"
            }
        }
        var symbol: String {
            switch self {
            case .predict: "arrow.right.circle"
            case .bug: "ladybug"
            case .complexity: "gauge.with.needle"
            case .check: "checkmark.circle"
            case .pattern: "square.on.square"
            }
        }
    }

    var id: String { "\(lessonID).\(kind.rawValue)" }
    var lessonID: String
    var kind: Kind
    /// Shown above the options. Markdown inline.
    var prompt: String
    /// Code to show, if any. For bug cards each line is a choice.
    var code: String?
    var options: [String]
    var answer: Int
    var why: String
    /// Bug cards: the corrected line.
    var fix: String?

    var codeLines: [String] { code?.components(separatedBy: "\n") ?? [] }
}

enum Practice {
    /// All five cards for a lesson, in the order a session plays them.
    static func cards(for lesson: Lesson, seed: Int = 0) -> [PracticeCard] {
        let lib = Library.shared
        var out: [PracticeCard] = []
        if let p = lib.practice[lesson.id] {
            out.append(PracticeCard(lessonID: lesson.id, kind: .predict, prompt: "What does this return?", code: p.predict.call,
                                    options: p.predict.options, answer: p.predict.answer, why: p.predict.why))
            out.append(PracticeCard(lessonID: lesson.id, kind: .bug, prompt: "One line is wrong. Tap it.", code: p.bug.code,
                                    options: [], answer: p.bug.line, why: p.bug.why, fix: p.bug.fix))
            out.append(PracticeCard(lessonID: lesson.id, kind: .complexity, prompt: "What's the best time complexity for **\(lesson.title)**?", code: nil,
                                    options: p.complexity.options, answer: p.complexity.answer, why: p.complexity.why))
        }
        out.append(PracticeCard(lessonID: lesson.id, kind: .check, prompt: lesson.quiz.question, code: nil,
                                options: lesson.quiz.options, answer: lesson.quiz.answer, why: lesson.quiz.why))
        if let pc = patternCard(for: lesson, seed: seed) { out.append(pc) }
        return out
    }

    /// "Which pattern fits?" from the pattern cards' trigger phrases, with three other patterns as decoys.
    static func patternCard(for lesson: Lesson, seed: Int) -> PracticeCard? {
        let lib = Library.shared
        guard let card = lib.card(for: lesson.id), !card.triggers.isEmpty else { return nil }
        var rng = SeededRandom(seed: UInt64(truncatingIfNeeded: seed &+ lesson.n &* 7919))
        let trigger = card.triggers[Int(rng.next() % UInt64(card.triggers.count))]
        var decoys = lib.lessons.filter { $0.id != lesson.id }.map(\.pattern)
        decoys.shuffle(using: &rng)
        var options = [lesson.pattern] + decoys.prefix(3)
        options.shuffle(using: &rng)
        return PracticeCard(lessonID: lesson.id, kind: .pattern,
                            prompt: "A problem says: “\(trigger)”. Which pattern do you reach for?",
                            code: nil, options: options, answer: options.firstIndex(of: lesson.pattern)!,
                            why: "\(card.name): \(card.hook)")
    }
}

/// Small deterministic generator, so a day's set stays the same all day.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension Date {
    /// "2026-12-16" in the user's calendar: one key per day for streaks.
    var dayKey: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: self)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    var dayNumber: Int {
        Calendar.current.dateComponents([.day], from: Date(timeIntervalSince1970: 0), to: Calendar.current.startOfDay(for: self)).day ?? 0
    }
}
