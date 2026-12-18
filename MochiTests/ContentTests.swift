import Foundation
import Testing
@testable import Mochi

/// The bundled lessons and generated cards are what students see, so every one must be answerable.
struct ContentTests {
    let lib = Library.shared

    @Test func libraryLoads() {
        #expect(lib.lessons.count == 10)
        #expect(lib.cards.count >= lib.lessons.count)
        #expect(!lib.drills.isEmpty)
    }

    @Test(arguments: Library.shared.lessons)
    func everyLessonMakesFiveValidCards(_ lesson: Lesson) {
        let cards = Practice.cards(for: lesson, seed: 7)
        #expect(cards.count == 5, "\(lesson.id) made \(cards.count) cards")
        #expect(Set(cards.map(\.kind)) == Set(PracticeCard.Kind.allCases))
        for c in cards {
            if c.kind == .bug {
                #expect(c.codeLines.indices.contains(c.answer), "\(c.id): bug line out of range")
                #expect(c.fix?.isEmpty == false)
            } else {
                #expect(c.options.indices.contains(c.answer), "\(c.id): answer out of range")
                #expect(Set(c.options).count == c.options.count, "\(c.id): duplicate options")
            }
            #expect(!c.why.isEmpty)
        }
    }

    @Test func patternCardIsStableForADayAndNamesTheRightPattern() {
        let lesson = lib.lessons[0]
        let a = Practice.patternCard(for: lesson, seed: 42)!, b = Practice.patternCard(for: lesson, seed: 42)!
        #expect(a == b)
        #expect(a.options[a.answer] == lesson.pattern)
    }

    @Test func noCompanyOrPlatformNamesShip() throws {
        // App Store guideline 5.2: no third-party trademarks in the content
        for name in ["content", "practice"] {
            let url = try #require(Bundle.main.url(forResource: name, withExtension: "json"))
            let text = try String(contentsOf: url, encoding: .utf8).lowercased()
            for banned in ["amazon", "leetcode", "google", "meta ", "facebook", "microsoft", "hackerrank"] {
                #expect(!text.contains(banned), "\(name).json mentions \(banned)")
            }
        }
    }
}

struct DayTests {
    @Test func dayKeyIsZeroPadded() {
        let d = Calendar.current.date(from: DateComponents(year: 2027, month: 3, day: 5, hour: 23, minute: 59))!
        #expect(d.dayKey == "2027-03-05")
    }

    @Test func seededRandomRepeats() {
        var a = SeededRandom(seed: 99), b = SeededRandom(seed: 99), c = SeededRandom(seed: 100)
        let x = (0..<5).map { _ in a.next() }
        #expect(x == (0..<5).map { _ in b.next() })
        #expect(x != (0..<5).map { _ in c.next() })
    }
}
