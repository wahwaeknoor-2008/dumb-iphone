import Foundation

@main
struct ScheduleChecks {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        func time(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
        }

        let workday = FocusSchedule(days: [2], start: 9 * 60, end: 17 * 60)
        check(workday.duration == 480, "Workday duration")
        check(!workday.contains(time(7, 8, 59), calendar: calendar), "Before start")
        check(workday.contains(time(7, 9), calendar: calendar), "Inclusive start")
        check(!workday.contains(time(7, 17), calendar: calendar), "Exclusive end")
        check(!workday.contains(time(8, 9), calendar: calendar), "Disabled weekday")

        let overnight = FocusSchedule(days: [7], start: 22 * 60, end: 7 * 60)
        check(overnight.duration == 540, "Overnight duration")
        check(!overnight.contains(time(5, 5), calendar: calendar), "No Friday start for Saturday schedule")
        check(overnight.contains(time(5, 22), calendar: calendar), "Saturday evening")
        check(overnight.contains(time(6, 6, 59), calendar: calendar), "Carry over from Saturday to Sunday")
        check(!overnight.contains(time(6, 7), calendar: calendar), "Overnight end")
        check(!overnight.contains(time(6, 22), calendar: calendar), "Sunday start is disabled")

        let zeroLength = FocusSchedule(days: [2], start: 600, end: 600)
        check(zeroLength.duration == 0 && !zeroLength.contains(time(7, 10), calendar: calendar), "Equal endpoints")
        let empty = FocusSchedule(days: [], start: 540, end: 1020)
        check(!empty.contains(time(7, 12), calendar: calendar), "No configured weekdays")

        let restored = try! PropertyListDecoder().decode(
            FocusSchedule.self,
            from: PropertyListEncoder().encode(overnight)
        )
        check(restored == overnight, "Schedule persistence")
        print("Schedule checks passed.")
    }

    private static func check(_ condition: Bool, _ label: String) {
        guard condition else { fatalError(label) }
    }
}
