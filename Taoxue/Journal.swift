import Foundation

enum Usage: String, Codable { case book, file, newPage }
struct ActivityLog: Codable, Equatable {
    let when: Date, name: String, kind: Usage, count: Int
}
struct Span: Codable, Equatable {
    var start: Date, end: Date
    func seconds(in range: DateInterval) -> TimeInterval {
        max(0, min(end, range.end).timeIntervalSince(max(start, range.start)))
    }
}
struct Study: Codable, Equatable, Identifiable {
    var id = UUID()
    var subject: Subject
    var task: String
    var start: Date
    var end: Date?
    var runningSince: Date?
    var spans = [Span]()
    var events = [ActivityLog]()
    var completed = false
    var running: Bool { runningSince != nil }
    func periods(_ now: Date) -> [Span] {
        if let since = runningSince, now > since { return spans + [Span(start: since, end: now)] }
        return spans
    }
    func effective(_ now: Date) -> Double { periods(now).reduce(0) { $0 + $1.end.timeIntervalSince($1.start) } }
    mutating func pause(_ now: Date) {
        if let since = runningSince, now > since { spans.append(Span(start: since, end: now)) }
        runningSince = nil
    }
    mutating func retime(start newStart: Date, end newEnd: Date) throws {
        guard let end, newEnd > newStart else { throw Failure.dates }
        let old = start
        let ratio = newEnd.timeIntervalSince(newStart) / max(0.001, end.timeIntervalSince(old))
        func move(_ d: Date) -> Date { newStart.addingTimeInterval(d.timeIntervalSince(old) * ratio) }
        spans = spans.map { Span(start: move($0.start), end: move($0.end)) }
        events = events.map { ActivityLog(when: move($0.when), name: $0.name, kind: $0.kind, count: $0.count) }
        start = newStart
        self.end = newEnd
    }
}

struct Journal: Codable {
    var history: [Study] = []
    var active: Study?
    var celebrated: Date?
    var nextReminder: Date?
    mutating func begin(_ subject: Subject, task: String, at now: Date) {
        guard active == nil else { return }
        active = Study(subject: subject, task: task, start: now, runningSince: now)
    }
    mutating func toggle(_ now: Date) {
        guard let current = active else { return }
        if current.running { active?.pause(now) } else { active?.runningSince = now }
    }
    mutating func stop(_ now: Date, completed: Bool) {
        guard var item = active else { return }
        item.pause(now)
        item.end = now
        item.completed = completed
        if !item.spans.isEmpty { history.append(item) }
        active = nil
        nextReminder = nil
    }
    mutating func record(_ item: Study, now: Date) throws {
        guard let end = item.end, end > item.start, end <= now, !item.spans.isEmpty,
            active.map({ end <= $0.start }) ?? true
        else { throw Failure.dates }
        for old in history where old.id != item.id {
            for span in item.spans where old.spans.contains(where: { $0.start < span.end && $0.end > span.start })
            {
                throw Failure.dates
            }
        }
        history.removeAll { $0.id == item.id }
        history.append(item)
    }
    func report(_ interval: DateInterval, now: Date) -> Report {
        var result = Report()
        for s in history + [active].compactMap({ $0 }) {
            let elapsed = s.periods(now).reduce(0) { $0 + $1.seconds(in: interval) }
            guard elapsed > 0 else { continue }
            result.subjects[s.subject, default: 0] += elapsed
            result.records.append(s)
            for e in s.events where e.when >= interval.start && e.when < interval.end {
                switch e.kind {
                case .file: result.files.insert(e.name)
                case .book: result.books.insert(e.name)
                case .newPage:
                    result.pages += e.count
                    result.books.insert(e.name)
                }
            }
            if !s.task.isEmpty, s.completed, let end = s.end, end > interval.start, end <= interval.end {
                result.done.append(s.task)
            }
        }
        return result
    }
    mutating func celebrate(_ now: Date, calendar: Calendar) -> Bool {
        guard let range = calendar.dateInterval(of: .day, for: now),
            celebrated.map({ !calendar.isDate($0, inSameDayAs: now) }) ?? true,
            elapsed(in: range, now: now) > Report.goal
        else { return false }
        celebrated = now
        return true
    }
}
struct Report {
    static let goal: Double = 21600
    var subjects: [Subject: Double] = [:]
    var records = [Study]()
    var books = Set<String>(), files = Set<String>()
    var done = [String]()
    var pages = 0
    var total: Double { subjects.values.reduce(0, +) }
    var summary: String {
        guard total > 0 else { return "今天还没有学习记录，距离 6 小时目标还有 6 小时。" }
        let courses = Subject.allCases.compactMap { s in subjects[s].map { s.rawValue + " " + duration($0) } }
        var parts = ["今天专注 \(records.count) 次，累计学习 \(duration(total))。", courses.joined(separator: "，") + "。"]
        if !files.isEmpty { parts.append("使用了资料《" + files.sorted().joined(separator: "》《") + "》。") }
        if !books.isEmpty { parts.append("打开了《" + books.sorted().joined(separator: "》《") + "》。") }
        if pages > 0 { parts.append("新增 \(pages) 页。") }
        if !done.isEmpty { parts.append("已完成：" + done.joined(separator: "、") + "。") }
        parts.append(total >= Self.goal ? "已达成今天的 6 小时学习目标。" : "距离 6 小时目标还差 \(duration(ceil(Self.goal-total)))。")
        return parts.joined(separator: "\n")
    }
}
func duration(_ time: Double) -> String {
    let seconds = Int(max(0, time))
    return (seconds >= 3600 ? "\(seconds/3600)小时" : "") + (seconds >= 60 ? "\(seconds/60%60)分" : "")
        + "\(seconds%60)秒"
}
func clockText(_ time: Double) -> String {
    let n = Int(max(0, time))
    return String(format: "%02d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
}

// In-app reminders and the six-hour celebration are deadlines, not a live clock.
// Changes to pen strokes, page position and the current session's event log do not reschedule these.
struct StudySchedule: Equatable {
    let started: Date?
    let reminder: Date?
    let celebrated: Date?
    let historyCount: Int
    let lastRecord: UUID?
    let lastStart: Date?
    let lastEnd: Date?

    init(_ journal: Journal) {
        started = journal.active?.runningSince
        reminder = journal.nextReminder
        celebrated = journal.celebrated
        historyCount = journal.history.count
        lastRecord = journal.history.last?.id
        lastStart = journal.history.last?.start
        lastEnd = journal.history.last?.end
    }
}

extension Journal {
    // Chart points and reminders need elapsed seconds only. Do not walk every usage event or
    // allocate seven reports with the full list of subjects, tasks, textbook names and pages.
    func elapsed(in interval: DateInterval, now: Date) -> TimeInterval {
        var total: TimeInterval = 0
        for record in history where record.start < interval.end && (record.end ?? now) > interval.start {
            for span in record.spans { total += span.seconds(in: interval) }
        }
        if let active {
            for span in active.spans { total += span.seconds(in: interval) }
            if let since = active.runningSince, now > since {
                total += Span(start: since, end: now).seconds(in: interval)
            }
        }
        return total
    }

    func nextCheck(after now: Date, calendar: Calendar) -> Date? {
        guard active?.running == true, let day = calendar.dateInterval(of: .day, for: now) else { return nil }
        var wake = day.end
        if let reminder = nextReminder { wake = min(wake, reminder) }
        if celebrated.map({ !calendar.isDate($0, inSameDayAs: now) }) ?? true {
            let remaining = Report.goal - elapsed(in: day, now: now)
            wake = min(wake, now.addingTimeInterval(max(0, remaining) + 0.25))
        }
        return max(wake, now.addingTimeInterval(0.1))
    }
}
