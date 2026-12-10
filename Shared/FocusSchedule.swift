import Foundation

struct FocusSchedule: Codable, Equatable {
    var days = Set(2...6) // Calendar weekday numbers. Sunday is 1.
    var start = 9 * 60
    var end = 17 * 60

    var duration: Int { (end - start + 1440) % 1440 }

    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = parts.weekday, let hour = parts.hour, let minute = parts.minute else { return false }
        let time = hour * 60 + minute
        if start < end { return days.contains(weekday) && (start..<end).contains(time) }
        guard start > end else { return false }
        let yesterday = weekday == 1 ? 7 : weekday - 1
        return (days.contains(weekday) && time >= start) || (days.contains(yesterday) && time < end)
    }
}
