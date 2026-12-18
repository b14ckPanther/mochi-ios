import Foundation
import SwiftData
import Testing
@testable import Mochi

/// Streaks, levels and mastery are all derived from the attempt log, so these pin the rules down.
@MainActor
struct StatsTests {
    let container = try! ModelContainer(for: Attempt.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let cal = Calendar.current
    let today = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!

    func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: today)! }

    func card(_ lesson: String = "two-sum", _ kind: PracticeCard.Kind = .predict) -> PracticeCard {
        PracticeCard(lessonID: lesson, kind: kind, prompt: "", code: nil, options: [], answer: 0, why: "")
    }

    /// `n` answered cards on the day `offset` days from today.
    func answers(_ n: Int, on offset: Int, correct: Bool = true) -> [Attempt] {
        (0..<n).map { _ in Attempt(card: card(), correct: correct, date: day(offset)) }
    }

    @Test func emptyLogIsAFreshStart() {
        let s = Stats(attempts: [], today: today)
        #expect(s.answered == 0 && s.streak == 0 && s.bestStreak == 0)
        #expect(s.level == 1 && s.accuracy == 0 && !s.practisedToday)
    }

    @Test func aDayCountsOnlyAfterTheDailyGoal() {
        #expect(Stats(attempts: answers(Stats.dailyGoal - 1, on: 0), today: today).streak == 0)
        let s = Stats(attempts: answers(Stats.dailyGoal, on: 0), today: today)
        #expect(s.streak == 1 && s.practisedToday)
    }

    @Test func streakSurvivesUntilTonightIfYesterdayCounted() {
        let s = Stats(attempts: answers(3, on: -1) + answers(3, on: -2), today: today)
        #expect(s.streak == 2)
        #expect(!s.practisedToday)
    }

    @Test func aMissedDayBreaksTheStreakButNotTheBest() {
        let log = answers(3, on: 0) + answers(3, on: -2) + answers(3, on: -3) + answers(3, on: -4)
        let s = Stats(attempts: log, today: today)
        #expect(s.streak == 1)
        #expect(s.bestStreak == 3)
    }

    @Test func xpLevelAndAccuracy() {
        let s = Stats(attempts: answers(4, on: 0) + answers(1, on: 0, correct: false), today: today)
        #expect(s.xp == 4 * 10 + 2)
        #expect(s.accuracy == 0.8)
        #expect(s.level == 1)
        #expect(s.levelProgress > 0.8 && s.levelProgress < 0.9)
    }

    @Test func levelsClimbAtTheThresholds() {
        var s = Stats()
        for (i, xp) in Stats.levels.enumerated() {
            s.correct = xp / 10
            s.answered = s.correct
            #expect(s.level == i + 1, "\(xp) xp should be level \(i + 1)")
        }
        #expect(s.levelProgress == 1)
    }

    @Test func masteryCountsDistinctKindsAnsweredRight() {
        let kinds: [PracticeCard.Kind] = [.predict, .bug, .predict]
        let log = kinds.map { Attempt(card: card("two-sum", $0), correct: true, date: today) }
            + [Attempt(card: card("two-sum", .complexity), correct: false, date: today)]
        let s = Stats(attempts: log, today: today)
        #expect(s.mastery["two-sum"] == 2.0 / Double(PracticeCard.Kind.allCases.count))
    }
}
