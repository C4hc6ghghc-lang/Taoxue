// Compare the inexpensive daily counter with the full report for an entire year.
// Exercise 23/25-hour days and half-hour time shifts, not only UTC+8.
import Foundation

for zone in ["Asia/Shanghai", "America/Los_Angeles", "Europe/Berlin", "Australia/Lord_Howe"] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
    var history = Journal()
    var comparisons = 0
    var previous: Date?
    var counts: Set<Int> = []
    for i in 0..<365 {
        let dayStart = calendar.date(byAdding: .day, value: i, to: start)!
        let range = calendar.dateInterval(of: .day, for: dayStart)!
        if let previous { precondition(previous == range.start) }
        counts.insert(Int(range.duration))
        history.begin(.math, task: "笔记", at: dayStart)
        history.toggle(dayStart.addingTimeInterval(1200))
        history.toggle(dayStart.addingTimeInterval(1470))
        let time = dayStart.addingTimeInterval(3700)
        let due = history.nextCheck(after: time, calendar: calendar)!
        precondition(abs(due.timeIntervalSince(dayStart) - 21870.25) < 0.01)
        precondition(history.celebrate(due, calendar: calendar))
        precondition(history.nextCheck(after: due, calendar: calendar) == range.end)
        history.stop(range.end.addingTimeInterval(-1), completed: true)
        precondition(history.nextCheck(after: range.end, calendar: calendar) == nil)
        for span in [
            range, calendar.dateInterval(of: .weekOfYear, for: dayStart)!,
            calendar.dateInterval(of: .month, for: dayStart)!,
        ] {
            let t = history.elapsed(in: span, now: range.end)
            let full = history.report(span, now: range.end).total
            precondition(abs(t - full) < 0.01)
            comparisons += 1
        }
        previous = range.end
    }
    print(zone, comparisons, "totals match, day lengths", counts.sorted())
}
