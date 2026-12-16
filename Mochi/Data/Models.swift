import Foundation
import SwiftData

/// One answered card. Progress is an append-only log of these, so syncing between devices never
/// has to merge conflicting edits. Every property has a default, as CloudKit requires.
@Model
final class Attempt {
    var cardID: String = ""
    var lessonID: String = ""
    var kind: String = ""
    var correct: Bool = false
    var date: Date = Date.now
    var day: String = ""

    init(card: PracticeCard, correct: Bool, date: Date = .now) {
        cardID = card.id
        lessonID = card.lessonID
        kind = card.kind.rawValue
        self.correct = correct
        self.date = date
        day = date.dayKey
    }
}

/// What the app shows about progress, worked out from the attempt log.
struct Stats: Equatable, Sendable {
    var answered = 0
    var correct = 0
    var streak = 0
    var bestStreak = 0
    var practisedToday = false
    var doneToday = 0
    /// day key to cards answered that day
    var perDay: [String: Int] = [:]
    /// lesson id to 0...1: the share of its card kinds answered right at least once
    var mastery: [String: Double] = [:]
    var xp: Int { correct * 10 + (answered - correct) * 2 }

    static let levels = [0, 50, 120, 220, 350, 500, 700, 950, 1250, 1600]
    var level: Int { (Self.levels.lastIndex { xp >= $0 } ?? 0) + 1 }
    /// 0...1 through the current level
    var levelProgress: Double {
        let l = level
        guard l < Self.levels.count else { return 1 }
        let lo = Self.levels[l - 1], hi = Self.levels[l]
        return Double(xp - lo) / Double(hi - lo)
    }
    var accuracy: Double { answered == 0 ? 0 : Double(correct) / Double(answered) }

    /// A day counts toward the streak once three cards are answered.
    static let dailyGoal = 3

    init() {}

    init(attempts: [Attempt], today: Date = .now) {
        answered = attempts.count
        correct = attempts.filter(\.correct).count
        for a in attempts { perDay[a.day, default: 0] += 1 }
        let kinds = Double(PracticeCard.Kind.allCases.count)
        var right: [String: Set<String>] = [:]
        for a in attempts where a.correct { right[a.lessonID, default: []].insert(a.kind) }
        for (l, k) in right { mastery[l] = min(1, Double(k.count) / kinds) }

        let cal = Calendar.current
        let goal = Set(perDay.filter { $0.value >= Self.dailyGoal }.keys)
        doneToday = perDay[today.dayKey] ?? 0
        practisedToday = goal.contains(today.dayKey)
        // the streak survives until the end of today if yesterday counted
        var day = practisedToday ? today : cal.date(byAdding: .day, value: -1, to: today)!
        while goal.contains(day.dayKey) {
            streak += 1
            day = cal.date(byAdding: .day, value: -1, to: day)!
        }
        // best run ever
        let sorted = goal.sorted()
        var run = 0
        var prev: Date?
        let f = DateFormatter()
        f.calendar = cal
        f.dateFormat = "yyyy-MM-dd"
        for key in sorted {
            guard let d = f.date(from: key) else { continue }
            if let p = prev, cal.dateComponents([.day], from: p, to: d).day == 1 { run += 1 } else { run = 1 }
            bestStreak = max(bestStreak, run)
            prev = d
        }
    }
}
