// Replay a real sequence of writes across both sides of the 64-page cutoff.
// Check each committed and interrupted state against the full, uncached value.
import Foundation

#if !CORE_TEST
    #error("Use the isolated CORE_TEST folder")
#endif

_ = try Disk.load()
defer { try? FileManager.default.removeItem(at: Disk.root) }
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
let file = Material(name: "函数练习", file: try Disk.put(Data("raw".utf8), "pdf"))
let original = (0..<62).map { n in
    Leaf(title: "第 \(n+1) 页", objects: [Element(kind: .page, reference: file.id, page: n, locked: true)])
}
let lecture = Book(name: "课堂笔记", draft: false, subject: .math, pages: original, source: file.id)
let work = Book(name: "演算", pages: [Leaf(paper: Paper(width: 3000, height: 3000))])
var shelf = Library(books: [lecture, work], files: [file])
var committed = try encoder.encode(shelf)
try committed.write(to: Disk.index, options: .atomic)  // pre-2.0 local format
var base = try ShelfOpen.recover().base
var cold = 0
var cancelled = 0
var small = 0
var full = 0
var inkReads = 0
var expected = [UUID: Data]()

func reread(_ previous: Data) throws -> ShelfOpen {
    let result = try ShelfOpen.recover()
    let actual = try encoder.encode(result.value)
    precondition(previous == actual, "the restored library differs from the accepted revision")
    let protected = result.base?.protected ?? []
    var valid = result.value.blobs.union(protected).union(["library.json"])
    if let url = result.base?.url, FileManager.default.fileExists(atPath: url.path) {
        valid.insert(url.lastPathComponent)
    }
    let entries = try FileManager.default.contentsOfDirectory(atPath: Disk.root.path)
    precondition(Set(entries) == valid, "a referenced file disappeared or recovery kept an abandoned update")
    return result
}

for t in 1...420 {
    var edit = shelf
    if t == 4 || t == 8 || t == 19 { edit.books[0].pages.append(Leaf(title: "新增 \(t)")) }
    if t == 6 || t == 14 {
        edit.books[0].pages.removeLast()
        edit.books[0].current = 0
    }
    if t == 25 { edit.books[0].pages += (0..<70).map { Leaf(title: "例题 \($0)") } }
    let n = edit.books[0].pages.count
    let i = t < 25 ? 2 : (t * 17) % n
    var sheet = edit.books[0].pages[i]
    let point = PageAddress(edit.books[0], at: i)
    if t % 4 == 0 { sheet.star.toggle() }
    if sheet.memo == nil { sheet.memo = PageMemo(join: NoteJoin(sheet.paper.size)) }
    sheet.memo?.text = "解法 \(t)"
    sheet.memo?.join?.folded = t % 5 == 0
    sheet.memo?.join?.left = t % 7 == 0
    edit.books[0].pages[i] = sheet
    if t % 83 == 0 { edit.books[0].pages.swapAt(i, (i + 7) % n) }
    edit.books[0].current = point.resolve(in: edit.books[0])!
    edit.books[0].readingPoint = ReadingPoint(
        page: point.id, zoom: 1.5, horizontal: 0.2, top: Double(t % 17) / 20.0)
    edit.files[0].tags = "第 \(t/8) 组"
    edit.preferences.noteOpening(edit.books[t % 2].id)
    edit.preferences.look.tone = t % 2 == 0 ? .sea : nil
    if t % 57 == 0 {
        edit.journal.history.append(
            Study(subject: .math, task: "错题", start: Date(timeIntervalSince1970: Double(t))))
    }
    let keys = [
        InkAddress(page: point), InkAddress(page: point, note: sheet.memo!.id),
        InkAddress(page: PageAddress(edit.books[1])),
    ]
    let updates = keys.enumerated().map { j, key in
        InkUpdate(address: key, bytes: (t + j) % 11 == 0 ? nil : Data("\(t) · \(j)".utf8))
    }
    let obsolete = t % 9 == 0 ? try ShelfCheckpoint.prepare(shelf, changes: [], from: base) : nil
    let attempt = try ShelfCheckpoint.prepare(edit, changes: updates, from: base)
    if t % 13 == 0 {
        // Simulate a process disappearing between creating ink and atomic rename.
        let restored = try reread(committed)
        base = restored.base
        shelf = restored.value
        cold += 1
        continue
    }
    if t % 17 == 0 {
        attempt.discard()
        obsolete?.discard()
        let restored = try reread(committed)
        base = restored.base
        shelf = restored.value
        cancelled += 1
        continue
    }
    let candidate = try encoder.encode(attempt.value)
    try attempt.publish()
    obsolete?.discard()
    if attempt.destination == Disk.index { full += 1 } else { small += 1 }
    for name in attempt.retired { try FileManager.default.removeItem(at: Disk.url(name)) }
    for u in updates { expected[u.address.id] = u.bytes }
    let restored = try reread(candidate)
    committed = candidate
    base = restored.base
    shelf = restored.value
    for book in shelf.books {
        for page in book.pages {
            let files = [(page.id, page.ink), (page.memo?.id, page.memo?.ink)]
            for (id, name) in files {
                guard let id else { continue }
                let bytes = try name.map { try Data(contentsOf: Disk.url($0)) }
                precondition(bytes == expected[id], "wrong ink owner after recovery")
                if bytes != nil { inkReads += 1 }
            }
        }
    }
}
precondition(cold + cancelled + small + full == 420 && full > 5 && small > 300)
print(
    "✓ \(small) incremental, \(full) full, \(cold) interruptions, \(cancelled) cancellations, \(inkReads) drawing checks"
)
