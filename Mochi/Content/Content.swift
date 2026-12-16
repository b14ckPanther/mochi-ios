import Foundation

/// A paragraph or a code block, exported from the web app's lesson HTML.
struct Block: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case p, code }
    var kind: Kind
    var text: String
}

struct Lesson: Codable, Identifiable, Hashable, Sendable {
    struct Like: Codable, Hashable, Sendable { var number: Int; var title: String; var slug: String }
    struct Quiz: Codable, Hashable, Sendable { var question: String; var options: [String]; var answer: Int; var why: String }
    struct Complexity: Codable, Hashable, Sendable { var brute: String; var best: String; var say: String }
    var id: String
    var n: Int
    var title: String
    var pattern: String
    var difficulty: String
    var like: Like
    var why: String
    var idea: [Block]
    var statement: [Block]
    var stub: String
    var quiz: Quiz
    var hints: [String]
    var complexity: Complexity
    var reference: String
}

struct PatternCard: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var lessonId: String
    var name: String
    var hook: String
    var triggers: [String]
    var skeleton: String
    var complexity: String
    var trap: String
    var mnemonic: String
}

struct Drill: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var n: Int
    var title: String
    var skill: String
    var statement: [Block]
    var stub: String
    var peek: String
}

/// Phone-sized practice cards per lesson, built and checked by tools/practice.py.
struct LessonPractice: Codable, Hashable, Sendable {
    struct Predict: Codable, Hashable, Sendable { var call: String; var options: [String]; var answer: Int; var why: String }
    struct Bug: Codable, Hashable, Sendable { var code: String; var line: Int; var fix: String; var why: String }
    struct Pick: Codable, Hashable, Sendable { var options: [String]; var answer: Int; var why: String; var best: String }
    var predict: Predict
    var bug: Bug
    var complexity: Pick
}

/// Everything the app teaches, loaded once from the bundle.
final class Library: Sendable {
    static let shared = Library()

    let lessons: [Lesson]
    let cards: [PatternCard]
    let drills: [Drill]
    let practice: [String: LessonPractice]

    private struct File: Codable { var lessons: [Lesson]; var cards: [PatternCard]; var drills: [Drill] }

    private init() {
        func load<T: Decodable>(_ name: String, as: T.Type) -> T {
            guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let value = try? JSONDecoder().decode(T.self, from: data)
            else { fatalError("\(name).json is missing or broken") }
            return value
        }
        let f = load("content", as: File.self)
        lessons = f.lessons
        cards = f.cards
        drills = f.drills
        practice = load("practice", as: [String: LessonPractice].self)
    }

    func lesson(_ id: String) -> Lesson? { lessons.first { $0.id == id } }
    func card(for lessonID: String) -> PatternCard? { cards.first { $0.lessonId == lessonID } }
}
