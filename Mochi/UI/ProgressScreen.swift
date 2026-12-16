import SwiftUI

struct ProgressScreen: View {
    @Environment(Coach.self) private var coach
    @State private var settings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                let s = coach.stats
                VStack(spacing: 16) {
                    streakCard(s)
                    HStack(spacing: 16) {
                        tile("\(s.answered)", "Cards answered", "square.stack.fill")
                        tile(s.answered == 0 ? "–" : "\(Int((s.accuracy * 100).rounded()))%", "Right first time", "target")
                    }
                    levelCard(s)
                    masteryCard(s)
                }
                .padding(16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Progress")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { settings = true } label: { Label("Settings", systemImage: "gearshape") }
                        .keyboardShortcut(",", modifiers: .command)
                }
            }
            .sheet(isPresented: $settings) { SettingsView() }
        }
    }

    private func card<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        c()
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func streakCard(_ s: Stats) -> some View {
        card {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: s.practisedToday ? "flame.fill" : "flame").font(.title).foregroundStyle(Color.mochiText)
                    Text("\(s.streak)").font(.system(size: 56, weight: .bold, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(s.streak)))
                    Text(s.streak == 1 ? "day streak" : "day streak").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(s.streak) day streak")
                Text(s.practisedToday ? "Today counts. See you tomorrow." : "Answer \(max(0, Stats.dailyGoal - s.doneToday)) more cards today to keep it going.")
                    .foregroundStyle(.secondary)
                Heatmap(perDay: s.perDay)
                if s.bestStreak > 0 {
                    Text("Best: \(s.bestStreak) \(s.bestStreak == 1 ? "day" : "days")").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func tile(_ value: String, _ label: String, _ symbol: String) -> some View {
        card {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: symbol).foregroundStyle(Color.mochiText)
                Text(value).font(.title.weight(.bold)).monospacedDigit()
                Text(label).font(.subheadline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func levelCard(_ s: Stats) -> some View {
        card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Level \(s.level)").font(.title2.weight(.bold))
                    Spacer()
                    Text("\(s.xp) xp").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                ProgressView(value: s.levelProgress).tint(Color.mochi)
                Text(levelNote(s.level)).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func levelNote(_ l: Int) -> String {
        if l < 3 { return "At level 3, Mochi's sprout grows petals." }
        if l < 6 { return "At level 6, an ember circles the sprout." }
        if l < 10 { return "At level 10, Mochi earns a crown of sparks." }
        return "Top level. Mochi wears the crown."
    }

    private func masteryCard(_ s: Stats) -> some View {
        card {
            VStack(alignment: .leading, spacing: 14) {
                Text("Patterns").font(.title3.weight(.bold))
                ForEach(Library.shared.lessons) { l in
                    let m = s.mastery[l.id] ?? 0
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(l.title).font(.subheadline.weight(.medium))
                            Spacer()
                            Text("\(Int(m * 100))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        ProgressView(value: m).tint(Color.mochi)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// Fifteen weeks of practice, one square a day.
struct Heatmap: View {
    let perDay: [String: Int]
    private let weeks = 15

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let weekday = cal.component(.weekday, from: today) - cal.firstWeekday
        let lastColumnDays = (weekday + 7) % 7 + 1
        let start = cal.date(byAdding: .day, value: -((weeks - 1) * 7 + lastColumnDays - 1), to: today)!
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0 ..< 7, id: \.self) { row in
                GridRow {
                    ForEach(0 ..< weeks, id: \.self) { col in
                        let d = cal.date(byAdding: .day, value: col * 7 + row, to: start)!
                        let n = perDay[d.dayKey] ?? 0
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(d > today ? Color.clear : n == 0 ? Color.primary.opacity(0.07) : Color.mochi.opacity(n >= 5 ? 1 : n >= 3 ? 0.7 : 0.4))
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Practice calendar")
        .accessibilityValue("\(perDay.filter { $0.value > 0 }.count) days practised")
    }
}
