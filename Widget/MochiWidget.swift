import SwiftUI
import WidgetKit

/// Mochi and the streak on the Home Screen. Reads what the app shares in the app group.
struct StreakEntry: TimelineEntry {
    let date: Date
    let streak: Int
    let practisedToday: Bool
    let todayTitle: String
}

struct StreakProvider: TimelineProvider {
    private static let group = "group.dev.zangeel.mochi"

    func placeholder(in context: Context) -> StreakEntry { StreakEntry(date: .now, streak: 4, practisedToday: false, todayTitle: "Delivery windows") }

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
        return StreakEntry(date: date, streak: streak, practisedToday: done, todayTitle: fresh ? d?.string(forKey: "todayTitle") ?? "" : "")
    }
}

struct MochiWidgetView: View {
    let entry: StreakEntry
    @Environment(\.widgetFamily) private var family

    private let orange = Color(red: 0xD9 / 255, green: 0x77 / 255, blue: 0x57 / 255)

    var body: some View {
        switch family {
        case .systemMedium: medium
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

struct MochiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MochiStreak", provider: StreakProvider()) { entry in
            MochiWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    ContainerRelativeShape().fill(
                        RadialGradient(colors: [Color(red: 0.98, green: 0.87, blue: 0.79), Color(red: 0.97, green: 0.94, blue: 0.91)],
                                       center: .init(x: 0.3, y: 0.4), startRadius: 4, endRadius: 220))
                }
        }
        .configurationDisplayName("Mochi")
        .description("Your streak, and Mochi. Asleep until you practise.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct MochiWidgets: WidgetBundle {
    var body: some Widget { MochiWidget() }
}
