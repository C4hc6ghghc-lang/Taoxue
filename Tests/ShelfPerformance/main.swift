import Foundation

#if !CORE_TEST
    #error("This test must use isolated storage")
#endif

func sample(_ count: Int) throws -> Library {
    let file = Material(name: "高考语文备考集成", file: try Disk.put(Data("test".utf8), "pdf"))
    let rows = (0..<count).map { n in
        Leaf(
            title: "\(file.name) · \(n+1)",
            paper: Paper(pattern: .blank, base: 0xFFFFFF, printWidth: 595, printHeight: 842),
            objects: [
                Element(
                    kind: .page, reference: file.id, page: n, x: 0, y: 0, width: 794, height: 1123,
                    locked: true)
            ])
    }
    var study = Book(name: "备考批注", draft: false, pages: rows, current: 155, source: file.id)
    study.pages[155].memo = PageMemo(text: "此处易错", join: NoteJoin(rows[155].paper.size))
    let scratch = Book(name: "演算草稿", pages: [Leaf(paper: Paper(width: 3000, height: 3000))])
    var work = Workspace()
    work.attach(scratch.id, to: .first, beside: false)
    study.remember(work)
    return Library(books: [study, scratch], files: [file])
}

_ = try Disk.load()
defer { try? FileManager.default.removeItem(at: Disk.root) }
let fixture = try sample(1216)
let cycles = 21
func run(_ fast: Bool) throws -> (Int, Double) {
    var state = fixture
    var base = try Disk.save(state)
    let address = PageAddress(state.books[0])
    let note = InkAddress(page: address, note: state.books[0].pages[155].memo!.id)
    let draw = InkAddress(page: PageAddress(state.books[1]))
    var costs: [Double] = []
    var bytes = 0
    for n in 0..<cycles {
        state.books[0].readingPoint = ReadingPoint(
            page: address.id, zoom: 1.8, horizontal: 0.5, top: Double(n) / 100)
        let updates = [
            InkUpdate(address: note, bytes: Data(repeating: UInt8(n), count: 16384)),
            InkUpdate(address: draw, bytes: Data(repeating: 0, count: 65536)),
        ]
        let begin = DispatchTime.now().uptimeNanoseconds
        let batch = try ShelfCheckpoint.prepare(state, changes: updates, from: fast ? base : nil)
        base = batch.base
        try batch.publish()
        state = batch.value
        for file in batch.retired { try FileManager.default.removeItem(at: Disk.url(file)) }
        let nanos = DispatchTime.now().uptimeNanoseconds - begin
        costs.append(Double(nanos) / 1e6)
        let url = batch.destination
        bytes += try url.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    }
    let restored = try Disk.load()
    precondition(
        restored.books[0].pages == state.books[0].pages && restored.books[1].pages == state.books[1].pages)
    precondition(restored.books[0].readingPoint == state.books[0].readingPoint)
    let median = costs.sorted()[cycles / 2]
    let label = fast ? "incremental" : "full"
    print(
        "\(label): 1216 pages, \(cycles) commits, avg index \(bytes/cycles) B, median \(String(format:"%.3f",median)) ms, p95 \(String(format:"%.3f",costs.sorted()[19])) ms"
    )
    return (bytes, median)
}
let old = try run(false)
let fast = try run(true)
precondition(fast.0 < old.0 / 100)
print("✓ identical page contents and reading position. Incremental metadata volume below 1% of full save.")
