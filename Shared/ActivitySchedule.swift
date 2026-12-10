import DeviceActivity
import Foundation

enum ActivitySchedule {
    static func recurring(_ id: UUID) -> DeviceActivityName {
        DeviceActivityName("offgrid.routine.\(id.uuidString)")
    }

    static func boundary(_ id: UUID) -> DeviceActivityName {
        DeviceActivityName("offgrid.boundary.\(id.uuidString)")
    }

    static func register(_ schedule: FocusSchedule, for id: UUID) throws {
        let interval = DeviceActivitySchedule(
            intervalStart: time(schedule.start),
            intervalEnd: time(schedule.end),
            repeats: true
        )
        try DeviceActivityCenter().startMonitoring(recurring(id), during: interval)
    }

    static func registerBoundary(_ date: Date, id: UUID) throws {
        let calendar = Calendar.current
        let fields: Set<Calendar.Component> = [.era, .year, .month, .day, .hour, .minute, .second]
        // Register an interval already in progress. Its end callback can reconcile shields
        // on the next device use, including after a long period with the phone locked.
        let start = Date().addingTimeInterval(-15 * 60)
        let schedule = DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(fields, from: start),
            intervalEnd: calendar.dateComponents(fields, from: date),
            repeats: false
        )
        try DeviceActivityCenter().startMonitoring(boundary(id), during: schedule)
    }

    static func stop(_ names: [DeviceActivityName]) {
        guard !names.isEmpty else { return }
        DeviceActivityCenter().stopMonitoring(names)
    }

    static func removeObsolete(_ state: FocusState) {
        let names = Set(state.modes.filter { $0.schedule != nil }.map { recurring($0.id) })
        let currentBoundaries = Set([state.session?.id, state.unlock?.id].compactMap { $0 }.map(boundary))
        let unused = DeviceActivityCenter().activities.filter { !names.contains($0) && !currentBoundaries.contains($0) }
        stop(unused)
    }

    private static func time(_ minutes: Int) -> DateComponents {
        DateComponents(hour: minutes / 60, minute: minutes % 60)
    }
}
