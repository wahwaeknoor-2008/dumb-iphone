import DeviceActivity
import ManagedSettings
import SwiftUI

@main
struct OffGridUsageReport: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        UsageScene { UsageView(summary: $0) }
    }
}

struct UsageScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .offGridUsage
    let content: (UsageSummary) -> UsageView

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> UsageSummary {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let week = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        let previousWeek = calendar.date(byAdding: .day, value: -13, to: today) ?? week
        var summary = UsageSummary()
        var apps: [ApplicationToken: AppUsage] = [:]
        var currentDays = Set<Date>()
        var previousDays = Set<Date>()

        for await device in data {
            for await segment in device.activitySegments {
                let day = calendar.startOfDay(for: segment.dateInterval.start)
                summary.hasData = true
                if day == today { summary.today += segment.totalActivityDuration }
                if day >= week {
                    summary.week += segment.totalActivityDuration
                    for await category in segment.categories {
                        for await entry in category.applications {
                            guard let token = entry.application.token else { continue }
                            let name = entry.application.localizedDisplayName ?? "App"
                            apps[token, default: AppUsage(token: token, name: name)].duration += entry.totalActivityDuration
                        }
                    }
                }
                // Compare complete days only.
                if day >= week && day < today {
                    summary.currentComplete += segment.totalActivityDuration
                    currentDays.insert(day)
                } else if day > previousWeek && day < week {
                    summary.previousComplete += segment.totalActivityDuration
                    previousDays.insert(day)
                }
            }
        }
        summary.canCompare = currentDays.count == 6 && previousDays.count == 6 && summary.previousComplete > 0
        summary.apps = Array(apps.values.sorted { $0.duration > $1.duration }.prefix(3))
        return summary
    }
}

struct AppUsage: Identifiable {
    var id: ApplicationToken { token }
    let token: ApplicationToken
    let name: String
    var duration: TimeInterval = 0
}

struct UsageSummary {
    var hasData = false
    var today: TimeInterval = 0
    var week: TimeInterval = 0
    var currentComplete: TimeInterval = 0
    var previousComplete: TimeInterval = 0
    var canCompare = false
    var apps: [AppUsage] = []
}

struct UsageView: View {
    let summary: UsageSummary

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if summary.hasData {
                    LabeledContent("Today", value: duration(summary.today))
                    LabeledContent("Last 7 days", value: duration(summary.week))
                    if summary.canCompare {
                        let change = summary.currentComplete / summary.previousComplete - 1
                        LabeledContent("Change over complete days", value: change.formatted(.percent.precision(.fractionLength(0))))
                            .font(.footnote)
                    }
                    if !summary.apps.isEmpty {
                        Divider()
                        Text("Most used · Last 7 days").font(.subheadline.weight(.semibold))
                        ForEach(summary.apps) { app in
                            LabeledContent(app.name, value: duration(app.duration))
                        }
                    }
                } else {
                    Text("Screen Time has no usage data for this period.").foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if seconds > 0 && minutes == 0 { return "<1 min" }
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }
}
