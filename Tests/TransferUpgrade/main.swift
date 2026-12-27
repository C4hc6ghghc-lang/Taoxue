import Foundation

#if !CORE_TEST
    #error("Never use a real sandbox")
#endif
_ = try Disk.load()
let fm = FileManager.default
defer { try? fm.removeItem(at: Disk.root) }
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let big = folder.appendingPathComponent("data.pdf")
let old = folder.appendingPathComponent("source.taobackup")
let new = folder.appendingPathComponent("result.taobackup")
let ink = Data((0...255).map { UInt8($0) })
let marker = "第 156 页 · 复合函数的单调性"
func verify(_ decoded: Library) throws {
    let page = decoded.books[0].pages[155]
    precondition(decoded.books[0].pages.count == 1216 && decoded.books[0].current == 155)
    precondition(
        page.memo?.text == marker && page.memo?.join?.left == true && page.memo?.join?.folded == true)
    precondition(decoded.books[0].source == decoded.files.first?.id)
    let checked = try Data(contentsOf: Disk.url(page.memo!.ink!))
    precondition(ink == checked)
    precondition(fm.contentsEqual(atPath: big.path, andPath: Disk.url(decoded.files[0].file).path))
}
func save(_ url: URL, as target: URL) throws {
    try fm.moveItem(at: url, to: target)
    try fm.removeItem(at: url.deletingLastPathComponent())
}
#if LEGACY
    if CommandLine.arguments[2] == "write" {
        let name = UUID().uuidString + ".pdf"
        try fm.linkItem(at: big, to: Disk.url(name))
        let file = Material(name: "导数大题", file: name)
        var b = Book(
            name: "高三练习", pages: (1...1216).map { Leaf(title: "第 \($0) 页") }, current: 155, source: file.id)
        var join = NoteJoin(b.pages[155].paper.size, width: .whole, left: true)
        join.folded = true
        b.pages[155].memo = PageMemo(text: marker, ink: try Disk.put(ink, "ink"), join: join)
        let lib = Library(books: [b], files: [file])
        try save(Package.write(lib), as: old)
        print("1.9 produced original")
    } else {
        try verify(Package.read(new, backup: true))
        print("1.9 read back verified")
    }
#else
    let index = try fm.contentsOfDirectory(atPath: Disk.root.path)
    for fraction in [1, 50, 99, 100] {
        do {
            _ = try Package.read(old, backup: true) { x, y in
                if x * 100 >= y * Int64(fraction) { throw CancellationError() }
            }
            fatalError("Read not cancelled")
        } catch is CancellationError {
            let after = try fm.contentsOfDirectory(atPath: Disk.root.path)
            precondition(after == index)
        }
    }
    var last: Int64 = 0
    let restored = try Package.read(old, backup: true) { x, y in
        precondition(x >= last && x <= y)
        last = x
    }
    try verify(restored)
    print("2.0 read and cancel at 1/50/99/100% OK", last)
    last = 0
    try save(
        Package.write(restored) { x, y in
            precondition(x >= last && x <= y)
            last = x
        }, as: new)
    print("2.0 output OK", last)
#endif
