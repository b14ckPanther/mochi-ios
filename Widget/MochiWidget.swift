import SwiftUI
import WidgetKit

/// Mochi and the streak on the Home Screen. Reads what the app shares in the app group.
struct StreakEntry: TimelineEntry {
    let date: Date
    let streak: Int
    let practisedToday: Bool
    let todayTitle: String
    /// Cards answered today, toward the daily goal of 3.
    var doneToday = 0
    /// The last seven days, oldest first, true where the goal was met.
    var week: [Bool] = Array(repeating: false, count: 7)
    static let goal = 3
}

struct StreakProvider: TimelineProvider {
    private static let group = "group.dev.zangeel.mochi"

    func placeholder(in context: Context) -> StreakEntry { StreakEntry(date: .now, streak: 4, practisedToday: false, todayTitle: "Delivery windows",
                                                                            doneToday: 1, week: [true, true, false, true, true, true, false]) }

    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : read(.now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        // refresh after midnight, when "today" flips
        let midnight = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: .now)!)
        completion(Timeline(entries: [read(.now), read(midnight.addingTimeInterval(5))], policy: .after(midnight.addingTimeInterval(60))))
    }

    private func read(_ date: Date) -> StreakEntry {
        let d = UserDefaults(suiteName: Self.group)
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let key = String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let fresh = d?.string(forKey: "updatedDay") == key
        let y = Calendar.current.date(byAdding: .day, value: -1, to: date)!
        let cy = Calendar.current.dateComponents([.year, .month, .day], from: y)
        let yKey = String(format: "%04d-%02d-%02d", cy.year ?? 0, cy.month ?? 0, cy.day ?? 0)
        let stored = d?.integer(forKey: "streak") ?? 0
        let done = fresh && (d?.bool(forKey: "practisedToday") ?? false)
        // a streak saved yesterday still stands today; anything older has lapsed
        let alive = fresh || d?.string(forKey: "updatedDay") == yKey
        let streak = alive ? (fresh ? stored : (d?.bool(forKey: "practisedToday") ?? false ? stored : 0)) : 0
        // shift the stored week when the widget renders on a later day than the app saved it
        var week = (d?.array(forKey: "week") as? [Bool]) ?? Array(repeating: false, count: 7)
        if !fresh { week = Array((week + [false]).suffix(7)) }
        if !alive { week = Array(repeating: false, count: 7) }
        return StreakEntry(date: date, streak: streak, practisedToday: done, todayTitle: fresh ? d?.string(forKey: "todayTitle") ?? "" : "",
                           doneToday: fresh ? d?.integer(forKey: "doneToday") ?? 0 : 0, week: week)
    }
}

struct MochiWidgetView: View {
    let entry: StreakEntry
    @Environment(\.widgetFamily) private var family

    private let orange = Color(red: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255)

    var body: some View {
        switch family {
        case .systemMedium: medium
        case .systemLarge: large
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        default: small
        }
    }

    private var art: some View {
        Image(entry.practisedToday ? "MochiWidget" : "MochiSleep")
            .resizable().scaledToFit()
            .accessibilityHidden(true)
    }

    private var flame: some View {
        HStack(spacing: 4) {
            Image(systemName: entry.practisedToday ? "flame.fill" : "flame")
            Text("\(entry.streak)").contentTransition(.numericText())
        }
        .font(.system(.title3, design: .rounded).weight(.bold))
        .foregroundStyle(entry.streak > 0 ? orange : .secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.streak) day streak")
    }

    private var small: some View {
        VStack(spacing: 2) {
            art.frame(maxHeight: .infinity)
            flame
        }
    }

    private var medium: some View {
        HStack(spacing: 12) {
            art
            VStack(alignment: .leading, spacing: 6) {
                flame
                Text(entry.practisedToday ? "Today's done." : "Five cards waiting.")
                    .font(.headline)
                if !entry.todayTitle.isEmpty {
                    Text(entry.todayTitle).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension MochiWidgetView {
    private var today: Int { min(entry.doneToday, StreakEntry.goal) }
    private var todayLine: String {
        entry.practisedToday ? "Today's done." : "\(today) of \(StreakEntry.goal) cards today"
    }

    /// Big Mochi, the streak, and the week as seven dots.
    var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                flame
                Spacer()
                Text(entry.practisedToday ? "Today's done." : "Five cards waiting.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            art.frame(maxWidth: .infinity, maxHeight: .infinity)
            if !entry.todayTitle.isEmpty {
                Text(entry.todayTitle).font(.headline)
            }
            HStack(spacing: 6) {
                ForEach(Array(entry.week.enumerated()), id: \.offset) { i, met in
                    VStack(spacing: 4) {
                        Circle()
                            .fill(met ? orange : Color.primary.opacity(0.08))
                            .frame(height: 22)
                        Text(dayLetter(6 - i))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(i == 6 ? .primary : .secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Goal met on \(entry.week.filter { $0 }.count) of the last 7 days")
        }
    }

    private func dayLetter(_ back: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: -back, to: entry.date)!
        return String(d.formatted(.dateTime.weekday(.narrow)))
    }

    /// Lock Screen: a ring that fills with today's cards around the streak.
    var circular: some View {
        Gauge(value: Double(today), in: 0...Double(StreakEntry.goal)) {
            Image(systemName: "flame")
        } currentValueLabel: {
            VStack(spacing: -2) {
                Image(systemName: entry.practisedToday ? "flame.fill" : "flame").font(.caption2)
                Text("\(entry.streak)").font(.system(.title3, design: .rounded).weight(.bold))
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityLabel("\(entry.streak) day streak, \(todayLine)")
    }

    /// Lock Screen: streak, today's progress and today's lesson.
    var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label("\(entry.streak) day streak", systemImage: entry.practisedToday ? "flame.fill" : "flame")
                .font(.headline)
                .widgetAccentable()
            Text(todayLine).font(.caption)
            if !entry.todayTitle.isEmpty {
                Text(entry.todayTitle).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Lock Screen, above the clock.
    var inline: some View {
        Label("\(entry.streak) · \(entry.practisedToday ? "Today's done" : "\(today)/\(StreakEntry.goal) today")",
              systemImage: entry.practisedToday ? "flame.fill" : "flame")
    }
}

struct MochiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MochiStreak", provider: StreakProvider()) { entry in
            MochiWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    // the Lock Screen draws its own background and drops this one
                    ContainerRelativeShape().fill(
                        RadialGradient(colors: [Color(red: 0.98, green: 0.87, blue: 0.79), Color(red: 0.97, green: 0.94, blue: 0.91)],
                                       center: .init(x: 0.3, y: 0.4), startRadius: 4, endRadius: 220))
                }
        }
        .configurationDisplayName("Mochi")
        .description("Your streak, and Mochi. Asleep until you practise.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct MochiWidgets: WidgetBundle {
    var body: some Widget { MochiWidget() }
}
