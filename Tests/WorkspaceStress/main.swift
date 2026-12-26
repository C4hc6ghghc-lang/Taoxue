// Interleave superseded index writes with live page moves. The deterministic
// bytes stand in for an encoded drawing. Real PencilKit runs in EditorChecks.
import Foundation

#if !CORE_TEST
    #error("Only run this test with the isolated CORE_TEST storage folder.")
#endif

_ = try Disk.load()
defer { try? FileManager.default.removeItem(at: Disk.root) }
var state = Library()
var book = Book(name: "重排测试", draft: false, pages: [])
for n in 1...1216 {
    var page = Leaf(title: "第 \(n) 页", paper: Paper(width: 794, height: n.isMultiple(of: 4) ? 900 : 1123))
    if n.isMultiple(of: 7) { page.memo = PageMemo(text: "第 \(n) 页随手记") }
    book.pages.append(page)
}
let paper = Paper(width: 3000, height: 3000)
let left = Book(name: "演算", pages: [Leaf(paper: paper)])
let right = Book(name: "归纳", pages: [Leaf(paper: paper)])
var layout = Workspace()
layout.attach(left.id, to: .first, beside: false)
layout.attach(right.id, to: .second, beside: true)
book.remember(layout)
state.books = [book, left, right]
try Disk.save(state)

let first = PageAddress(left)
let second = PageAddress(right)
var count = 0
for i in 1...72 {
    let index = (73 * i) % 1216
    let page = PageAddress(state.books[0], at: index)
    let note = state.books[0].pages[index].memo ?? PageMemo(text: "易错点 \(i)")
    state.books[0].pages[index].memo = note
    let keys = [
        InkAddress(page: first), InkAddress(page: second), InkAddress(page: page),
        InkAddress(page: page, note: note.id),
    ]
    let changes = keys.enumerated().map {
        InkUpdate(address: $0.element, bytes: Data(repeating: UInt8(i + $0.offset), count: 1 << 16))
    }
    let mismatch = try ShelfCheckpoint.prepare(state, changes: changes)
    state.books[0].pages.swapAt(index, 1215 - index)
    state.books[0].current = 1215 - index
    let candidate = try ShelfCheckpoint.prepare(state, changes: changes)
    if i.isMultiple(of: 2) {
        mismatch.discard()
        try candidate.publish()
    } else {
        try candidate.publish()
        mismatch.discard()
    }
    for n in candidate.retired { try FileManager.default.removeItem(at: Disk.url(n)) }
    state = try Disk.load()
    for (n, key) in keys.enumerated() {
        let (a, b) = key.resolve(state)!
        let leaf = state.books[a].pages[b]
        let f = (key.note == nil ? leaf.ink : leaf.memo?.ink)!
        let data = try Data(contentsOf: Disk.url(f))
        precondition(data == changes[n].bytes)
        count += 1
    }
    precondition(state.books[0].workspace == layout)
}
let files = try FileManager.default.contentsOfDirectory(atPath: Disk.root.path)
precondition(Set(files) == state.blobs.union(["library.json"]))
let backup = try Package.write(state)
defer { try? FileManager.default.removeItem(at: backup.deletingLastPathComponent()) }
let restored = try Package.read(backup, backup: true)
precondition(
    restored.books[0].pages.count == 1216 && restored.books.count == 3 && restored.books[0].workspace == layout)
for (index, b) in restored.books.enumerated() {
    for (n, page) in b.pages.enumerated() {
        let original = state.books[index].pages[n]
        precondition(page.id == original.id && page.memo?.text == original.memo?.text)
        for (a, c) in [(page.ink, original.ink), (page.memo?.ink, original.memo?.ink)] {
            if let a, let c {
                let da = try Data(contentsOf: Disk.url(a))
                let dc = try Data(contentsOf: Disk.url(c))
                precondition(da == dc)
            } else {
                precondition(a == nil && c == nil)
            }
        }
    }
}
print(
    "✓ repeated relocation and restore, 72 superseded writes, \(count) blob reads, \(files.count-1) live blobs, 0 stale or temporary files"
)
