import Foundation

func check(_ test: Bool, _ message: String) {
    precondition(test, message)
    print("✓", message)
}
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
let reference = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2))!
func at(_ seconds: Double) -> Date { reference.addingTimeInterval(seconds) }
let day = calendar.dateInterval(of: .day, for: reference)!
let yesterday = calendar.dateInterval(of: .day, for: at(-1))!
var journal = Journal()
journal.begin(.math, task: "函数", at: at(-60))
journal.begin(.physics, task: "不应生效", at: at(-20))
journal.toggle(at(120))
let encoded = try JSONEncoder().encode(journal)
journal = try JSONDecoder().decode(Journal.self, from: encoded)
check(journal.active?.effective(at(300)) == 180 && journal.active?.subject == .math, "暂停后重启且不重复开始")
journal.toggle(at(300))
journal.active?.events.append(ActivityLog(when: at(303), name: "数学卷", kind: .file, count: 1))
journal.stop(at(360), completed: false)
journal.stop(at(500), completed: true)
check(
    journal.report(yesterday, now: at(500)).total == 60 && journal.report(day, now: at(500)).total == 180,
    "按午夜拆分，排除暂停")
let today = journal.report(day, now: at(500))
check(today.files == ["数学卷"] && today.done.isEmpty && today.records.count == 1, "只统计真实资料，不推断任务完成")
let duplicate = Study(
    subject: .physics, task: "", start: at(1), end: at(5), spans: [Span(start: at(1), end: at(5))])
do {
    try journal.record(duplicate, now: at(500))
    fatalError()
} catch Failure.dates { print("✓ 拒绝重叠补录") }
journal.begin(.english, task: "阅读", at: at(600))
check(
    !journal.celebrate(at(22020), calendar: calendar) && journal.celebrate(at(22021), calendar: calendar)
        && !journal.celebrate(at(23000), calendar: calendar), "超过六小时仅触发一次")
let source = try Disk.load()
defer { try? FileManager.default.removeItem(at: Disk.root) }
var library = source
let data = Data(repeating: 42, count: 2_100_000)
let material = Material(name: "试卷", file: try Disk.put(data, "pdf"))
let page = Leaf(
    ink: try Disk.put(Data([1, 2, 3]), "ink"),
    objects: [Element(kind: .link, reference: material.id), Element(kind: .text, value: "测试")])
let b = Book(name: "草稿", pages: [page])
library.books = [b]
library.files = [material]
library.journal = journal
library.preferences.clock.visible = false
try Disk.save(library)
let recovered = try Disk.load()
check(recovered.books[0].pages[0] == page, "索引保存与恢复")
let url = try Package.write(library)
defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
let restored = try Package.read(url, backup: true)
check(
    !restored.preferences.clock.visible && restored.journal.active?.task == "阅读" && restored.books[0].id == b.id,
    "备份保留设置、计时与笔记身份")
let payload = try Data(contentsOf: Disk.url(restored.files[0].file))
check(payload == data, "分块读写大文件")
let note = try Package.write(library, book: b)
defer { try? FileManager.default.removeItem(at: note.deletingLastPathComponent()) }
let copy = try Package.read(note, backup: false)
check(
    copy.books[0].id != b.id && copy.files[0].id != material.id
        && copy.books[0].pages[0].objects[0].reference == copy.files[0].id && copy.journal.active == nil,
    "源文件重映射引用且隔离个人记录")
var damaged = try Data(contentsOf: url)
damaged[damaged.count - 10] ^= 1
try damaged.write(to: url)
do {
    _ = try Package.read(url, backup: true)
    fatalError()
} catch Failure.corrupt { print("✓ 拒绝长度不变但内容损坏的备份") }
let handle = try FileHandle(forWritingTo: url)
try handle.truncate(atOffset: 1000)
try handle.close()
do {
    _ = try Package.read(url, backup: true)
    fatalError()
} catch { print("✓ 拒绝截断文件") }
if CommandLine.arguments.count == 3 {
    let writer = try WordWriter(URL(fileURLWithPath: CommandLine.arguments[2]))
    for _ in 0...1 {
        try writer.image(
            Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])),
            size: CGSize(width: 1000, height: 1000))
    }
    try writer.finish()
}
