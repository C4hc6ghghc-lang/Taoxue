import PencilKit
import SwiftUI
import UIKit

// Save feedback can refresh independently of the canvas hierarchy.
@MainActor final class SaveFeedback: ObservableObject {
    enum State: Equatable { case saved, writing, failed }
    @Published private(set) var state: State = .saved
    func mark(_ next: State) { if state != next { state = next } }
}

@MainActor final class Store: ObservableObject {
    @Published var library = Library() { didSet { schedule() } }
    @Published var tab = HomeArea.desk
    // A single editor presentation serves desk, library, reader, focus and
    // external shares. Switching notebooks replaces its content after saving.
    @Published private(set) var writingID: UUID?
    var recent: Book? { library.recentBooks.first }
    var editorPresented: Binding<Bool> {
        Binding(get: { self.writingID != nil }, set: { shown in
            guard !shown else { return }
            self.flush()
            if self.lastSaveOK { self.writingID = nil }
        })
    }
    func resume(_ book: Book) {
        guard ready, fileActivity?.mode != .restore, writingID != book.id else { return }
        // A card or asynchronous import may hold a stale snapshot. Use the
        // library's current identity and page before presenting the editor.
        guard let current = library.books.first(where: { $0.id == book.id }),
            current.pages.indices.contains(current.current)
        else {
            error = "这本笔记暂时无法打开，请返回书桌重新选择。"
            return
        }
        if writingID != nil {
            flush()
            guard lastSaveOK else { return }
        }
        if tab != .library && tab != .desk { tab = .desk }
        writingID = book.id
    }
    @Published var error: String?
    let intake = Intake()
    private(set) var lastSaveOK = true
    @Published var received: TransferReceipt?
    @Published var fileActivity: FileActivity?
    var revision: UInt64 { generation }
    @Published var bubble = ""
    @Published var hearts = false
    private var task: Task<Void, Never>?
    private var lastEdit = Date.distantPast
    @Published private(set) var starting = true
    private var opening = false
    private var ready = false
    private var deferredFiles = [ScopedInput]()
    private var base: ShelfBase?
    let saveFeedback = SaveFeedback()
    private var dirty = false
    private var pending: [UUID: (address: InkAddress, drawing: PKDrawing)] = [:]
    private var generation: UInt64 = 0
    private var dirtySince: Date?
    private var obsolete = Set<String>()
    private var saving = false
    var exports = 0 { didSet { if exports == 0 { retireFiles() } } }
    func stage(_ drawing: PKDrawing, at address: InkAddress) {
        pending[address.id] = (address, drawing)
        schedule()
    }
    func start() async {
        guard starting, !opening else { return }
        opening = true
        defer { opening = false }
        do {
            let shelf = try await Task.detached(priority: .userInitiated) {
                let result = try ShelfOpen.recover()
                PanPreference.restore()
                return result
            }.value
            library = shelf.value
            base = shelf.base
            intake.prepareFolder()
            ready = true
            starting = false
            deliverDeferredFiles()
        } catch {
            starting = false
            self.error = error.localizedDescription
        }
    }

    func deliverDeferredFiles() {
        guard ready, fileActivity?.mode != .restore else { return }
        let batch = deferredFiles
        deferredFiles.removeAll()
        withExtendedLifetime(batch) { for input in batch { importCopy(input.url) } }
    }
    func openFromSystem(_ url: URL) {
        if starting || fileActivity?.mode == .restore {
            // The incoming grant must outlive initial launch or a whole-library
            // restore. Do not deliver a newly accepted file into the old index.
            deferredFiles.append(ScopedInput(url))
        } else {
            importCopy(url)
        }
    }
    func retryOpen() async {
        guard !starting, !loaded else { return }
        starting = true
        await start()
    }

    var loaded: Bool { ready }
    func attempt(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
    // One timer per edit burst. Checkpoint even during uninterrupted handwriting.
    private func schedule() {
        guard !saving, ready else { return }
        if lastSaveOK { saveFeedback.mark(.writing) }
        dirty = true
        generation &+= 1
        lastEdit = Date()
        if dirtySince == nil { dirtySince = lastEdit }
        guard task == nil else { return }
        let began = dirtySince ?? lastEdit
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let edit = self?.lastEdit else { return }
                let now = Date()
                let delay = self?.pending.isEmpty == true ? 0.85 : (Performance.constrained ? 2.2 : 1.4)
                let wait = min(delay - now.timeIntervalSince(edit), 8 - now.timeIntervalSince(began))
                if wait <= 0 { break }
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            }
            guard let self, !Task.isCancelled else { return }
            let revision = self.generation
            let drawings = self.pending
            let snapshot = self.library
            let source = self.base
            do {
                let batch = try await Task.detached(priority: .utility) {
                    try ShelfCheckpoint.prepare(
                        snapshot,
                        changes: drawings.values.map { entry in
                            InkUpdate(
                                address: entry.address,
                                bytes: entry.drawing.strokes.isEmpty
                                    ? nil : entry.drawing.dataRepresentation())
                        }, from: source)
                }.value
                if Task.isCancelled {
                    batch.discard()
                    return
                }
                self.task = nil
                guard self.generation == revision else {
                    batch.discard()
                    if Date().timeIntervalSince(began) >= 8 { self.flush() } else { self.schedule() }
                    return
                }
                try self.accept(batch)
            } catch {
                guard !Task.isCancelled else { return }
                self.task = nil
                self.lastSaveOK = false
                self.saveFeedback.mark(.failed)
                self.error = error.localizedDescription
            }
        }
    }
    // Publish the removal before dropping the in-memory note. Failed
    // writes leave both the editor and the last checkpoint intact.
    @discardableResult
    func removeMemo(_ id: UUID, at address: PageAddress) -> Bool {
        guard ready, !saving, memo(at: address)?.id == id else { return false }
        flush()
        guard lastSaveOK, let (i, j) = InkAddress(page: address, note: id).resolve(library) else { return false }
        var next = library
        let prior = next.books[i].pages[j].memo
        next.books[i].pages[j].memo = nil
        if prior?.visibleJoin != nil, next.books[i].readingPoint?.page == address.id {
            next.books[i].readingPoint = nil
        }
        do {
            let batch = try ShelfCheckpoint.prepare(next, changes: [], from: base)
            try accept(batch, replace: true)
            generation &+= 1
            if let ink = prior?.ink, ink.hasSuffix(".ink"), base?.protected.contains(ink) != true,
                !next.blobs.contains(ink) {
                obsolete.insert(ink)
                retireFiles()
            }
            return true
        } catch {
            self.error = "删除未保存，原笔记已保留。" + error.localizedDescription
            return false
        }
    }

    func flush() {
        guard ready, !saving else { return }
        task?.cancel()
        task = nil
        guard dirty || !pending.isEmpty else { return }
        do {
            let changes = pending.values.map { entry in
                InkUpdate(
                    address: entry.address,
                    bytes: entry.drawing.strokes.isEmpty ? nil : entry.drawing.dataRepresentation())
            }
            try accept(ShelfCheckpoint.prepare(library, changes: changes, from: base))
        } catch {
            lastSaveOK = false
            saveFeedback.mark(.failed)
            self.error = error.localizedDescription
        }
    }
    private func accept(_ batch: ShelfCheckpoint, replace: Bool = false) throws {
        saving = true
        defer { saving = false }
        try batch.publish()
        base = batch.base
        if replace || !pending.isEmpty {
            library = batch.value
            pending.removeAll()
        }
        lastSaveOK = true
        saveFeedback.mark(.saved)
        dirty = false
        dirtySince = nil
        obsolete.formUnion(batch.retired)
        retireFiles()
    }
    private func retireFiles() {
        if exports == 0 && !obsolete.isEmpty {
            for name in obsolete { try? FileManager.default.removeItem(at: Disk.url(name)) }
            obsolete.removeAll()
        }
    }
    // Finish pending edits before replacing the shelf. In particular, drawings
    // from the old session must not land in a restored page with the same UUID.
    func install(_ value: Library) throws {
        flush()
        guard lastSaveOK else { throw Failure.corrupt }
        let newBase = try Disk.save(value)
        saving = true
        defer { saving = false }
        if let url = base?.url { try? FileManager.default.removeItem(at: url) }
        base = newBase
        library = value
    }
    func savePoint(_ point: ReadingPoint, book id: UUID) {
        guard let i = library.books.firstIndex(where: { $0.id == id }) else { return }
        let book = library.books[i]
        guard point.usable(for: book.pages[book.current].id), book.readingPoint != point else { return }
        library.books[i].readingPoint = point
    }
    func replaceElement(_ e: Element, at address: PageAddress) {
        guard let i = library.books.firstIndex(where: { $0.id == address.bookID }),
            let j = address.resolve(in: library.books[i])
        else { return }
        var objects = library.books[i].pages[j].objects
        if e.kind == .text && e.value.isEmpty {
            objects.removeAll { $0.id == e.id }
        } else if let k = objects.firstIndex(where: { $0.id == e.id }) {
            objects[k] = e
        } else {
            objects.append(e)
        }
        library.books[i].pages[j].objects = objects
    }
    func file(_ id: UUID?) -> Material? { library.allFiles.first { $0.id == id } }
    func pendingInk(_ id: UUID) -> PKDrawing? { pending[id]?.drawing }

    @discardableResult func deleteSelection(book: UUID? = nil, file: UUID? = nil) -> Bool {
        guard ready, exports == 0, !intake.busy else {
            error = "请等文件读写完成后再删除。"
            return false
        }
        flush()
        guard lastSaveOK else { return false }
        var next = library
        next.deleteSelection(book: book, file: file)
        let removed = library.blobs.subtracting(next.blobs)
        do {
            try install(next.validated())
            if let file, file == intake.last {
                intake.last = nil
                intake.notice = ""
            }
            for name in removed where FileManager.default.fileExists(atPath: Disk.url(name).path) {
                do { try FileManager.default.removeItem(at: Disk.url(name)) } catch {
                    self.error = "已删除条目，部分磁盘空间未能释放。"
                }
            }
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
    func book(_ id: UUID) -> Binding<Book>? {
        guard let fallback = library.books.first(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.library.books.first { $0.id == id } ?? fallback },
            set: { value in
                if let i = self.library.books.firstIndex(where: { $0.id == id }) {
                    self.library.books[i] = value
                }
            })
    }
}

extension UIColor {
    convenience init(rgb: Int) {
        self.init(
            red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    var rgb: Int {
        var r = CGFloat.zero
        var g = r
        var b = r
        var a = r
        let value = resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        if !value.getRed(&r, green: &g, blue: &b, alpha: &a) {
            guard value.getWhite(&r, alpha: &a) else { return 0x111111 }
            g = r
            b = r
        }
        func channel(_ n: CGFloat) -> Int { Int((min(1, max(0, n)) * 255).rounded()) }
        return channel(r) << 16 | channel(g) << 8 | channel(b)
    }
}
extension Binding where Value == Int {
    var color: Binding<Color> {
        Binding<Color>(
            get: { Color(uiColor: UIColor(rgb: wrappedValue)) }, set: { wrappedValue = UIColor($0).rgb })
    }
}
struct Adjust: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    init(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) {
        self.name = name
        self._value = value
        self.range = range
    }
    var body: some View {
        HStack {
            Text(name).font(.subheadline)
            Slider(value: $value, in: range)
            Text(value, format: .number.precision(.fractionLength(range.upperBound <= 2 ? 2 : 0)))
                .monospacedDigit().font(.caption)
        }
    }
}
