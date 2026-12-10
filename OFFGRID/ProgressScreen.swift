import DeviceActivity
import SwiftUI

struct ProgressScreen: View {
    @AppStorage("offgrid.weeklyFocusGoalMinutes") private var goal = 150
    let state: FocusState
    let isAuthorized: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    focusProgress
                    screenTime
                    recentSessions
                }
                .padding(20)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Progress")
        }
    }

    private var focusProgress: some View {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today
        let weeklyMinutes = Int(total(since: week) / 60)
        return VStack(alignment: .leading, spacing: 14) {
            Text("Timed focus").font(.headline).accessibilityAddTraits(.isHeader)
            LabeledContent("Today", value: format(total(since: today)))
            LabeledContent("This week", value: format(total(since: week)))
            LabeledContent("Focus streak", value: "\(streak) days")
            Divider()
            Picker("Weekly goal", selection: $goal) {
                ForEach([60, 90, 150, 240, 300, 450, 600], id: \.self) { minutes in
                    Text("\(minutes) min").tag(minutes)
                }
            }
            ProgressView(value: Double(min(weeklyMinutes, goal)), total: Double(goal))
                .accessibilityLabel("Weekly goal progress")
        }
        .offGridPanel()
    }

    private var screenTime: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Screen Time").font(.headline).accessibilityAddTraits(.isHeader)
            if isAuthorized {
                #if targetEnvironment(simulator)
                Text("Screen Time reports require a physical iPhone.").foregroundStyle(.secondary)
                #else
                usageReport
                #endif
            } else {
                Text("Enable Screen Time in Settings to see iPhone usage.").foregroundStyle(.secondary)
            }
        }
        .offGridPanel()
    }

    @ViewBuilder
    private var usageReport: some View {
        if let start = Calendar.current.date(byAdding: .day, value: -13, to: .now) {
            DeviceActivityReport(
                .offGridUsage,
                filter: DeviceActivityFilter(
                    segment: .daily(during: DateInterval(start: Calendar.current.startOfDay(for: start), end: .now)),
                    devices: .init([.iPhone])
                )
            )
            .frame(height: 292)
        }
    }

    private var recentSessions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Recent sessions").font(.headline).accessibilityAddTraits(.isHeader)
            if state.history.isEmpty {
                Text("Your completed timed sessions will appear here.").foregroundStyle(.secondary)
            }
            ForEach(state.history.prefix(10)) { session in
                LabeledContent {
                    Text(format(session.duration))
                } label: {
                    Text(session.name)
                    Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                }
            }
        }
        .offGridPanel()
    }

    private func total(since boundary: Date) -> TimeInterval {
        state.history.reduce(0) { sum, session in
            guard let end = session.finishedAt else { return sum }
            return sum + max(0, end.timeIntervalSince(max(boundary, session.startedAt)))
        }
    }

    private var streak: Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        var days = Set<Date>()
        for session in state.history {
            guard let end = session.finishedAt else { continue }
            days.insert(calendar.startOfDay(for: session.startedAt))
            days.insert(calendar.startOfDay(for: end.addingTimeInterval(-0.001)))
        }
        guard var day = days.contains(today) ? today : calendar.date(byAdding: .day, value: -1, to: today)
        else { return 0 }
        var result = 0
        while days.contains(day) {
            result += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return result
    }

    private func format(_ interval: TimeInterval) -> String {
        let minutes = Int(interval / 60)
        if interval > 0 && minutes == 0 { return "<1 min" }
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

private extension View {
    func offGridPanel() -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }
}
