import CoreData
import Foundation
import Observation
import SwiftData
import WidgetKit

/// Today's set, the stats, and recording answers. Main actor, shared through the environment.
@MainActor
@Observable
final class Coach {
    let account: Account
    private(set) var stats = Stats()
    private(set) var todayLessonID: String = ""
    private var remoteObserver: (any NSObjectProtocol)?

    static let appGroup = "group.dev.zangeel.mochi"

    init(account: Account) {
        self.account = account
        refresh()
        remoteObserver = NotificationCenter.default.addObserver(forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    var context: ModelContext { account.container.mainContext }

    var todayLesson: Lesson { Library.shared.lesson(todayLessonID) ?? Library.shared.lessons[0] }

    /// Today's five cards. The same all day.
    var todayCards: [PracticeCard] { Practice.cards(for: todayLesson, seed: Date.now.dayNumber) }

    func refresh() {
        let all = (try? context.fetch(FetchDescriptor<Attempt>())) ?? []
        stats = Stats(attempts: all)
        pickToday()
        shareWithWidget()
    }

    func record(_ card: PracticeCard, correct: Bool) {
        context.insert(Attempt(card: card, correct: correct))
        try? context.save()
        refresh()
    }

    /// The least practised lesson, rotating through ties by day, fixed once chosen for the day.
    private func pickToday() {
        let d = UserDefaults.standard
        let key = Date.now.dayKey
        if d.string(forKey: "todayKey") == key, let id = d.string(forKey: "todayLesson"), Library.shared.lesson(id) != nil {
            todayLessonID = id
            return
        }
        let lessons = Library.shared.lessons
        let offset = Date.now.dayNumber % lessons.count
        let rotated = Array(lessons[offset...] + lessons[..<offset])
        let pick = rotated.min { (stats.mastery[$0.id] ?? 0) < (stats.mastery[$1.id] ?? 0) } ?? lessons[0]
        todayLessonID = pick.id
        d.set(key, forKey: "todayKey")
        d.set(pick.id, forKey: "todayLesson")
    }

    /// The widget reads these from the shared app group.
    private func shareWithWidget() {
        guard let g = UserDefaults(suiteName: Self.appGroup) else { return }
        g.set(stats.streak, forKey: "streak")
        g.set(stats.practisedToday, forKey: "practisedToday")
        g.set(Date.now.dayKey, forKey: "updatedDay")
        g.set(stats.level, forKey: "level")
        g.set(todayLesson.title, forKey: "todayTitle")
        g.set(stats.doneToday, forKey: "doneToday")
        // the last seven days, oldest first: did each one meet the daily goal?
        let cal = Calendar.current
        let week = (0..<7).reversed().map { back -> Bool in
            let d = cal.date(byAdding: .day, value: -back, to: .now)!
            return (stats.perDay[d.dayKey] ?? 0) >= Stats.dailyGoal
        }
        g.set(week, forKey: "week")
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func resetLocalState() {
        UserDefaults.standard.removeObject(forKey: "todayKey")
        UserDefaults.standard.removeObject(forKey: "todayLesson")
        UserDefaults.standard.removeObject(forKey: "hintsSeen")
    }
}
