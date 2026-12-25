import PencilKit
import SwiftUI
import UIKit

@MainActor final class Store: ObservableObject {
    @Published var library = Library() { didSet { schedule() } }
    @Published var tab = 0
    @Published var resumeID: UUID?
    var recent: Book? { library.books.first { $0.id == library.preferences.recentBook && !$0.archived } }
    func resume(_ book: Book) {
        resumeID = book.id
        tab = 0
    }
    @Published var error: String?
    let intake = Intake()
    private(set) var lastSaveOK = true
    @Published var received: TransferReceipt?
    @Published var bubble = ""
    @Published var hearts = false
    private var task: Task<Void, Never>?
    private var lastEdit = Date.distantPast
    private var ready = false
    private var dirty = false
    private var pending: [UUID: PKDrawing] = [:]
    private var obsolete = Set<String>()
    private var saving = false
    var exports = 0
    func stage(_ drawing: PKDrawing, page: UUID) {
        pending[page] = drawing
        schedule()
    }
    init() {
        do {
            library = try Disk.load()
            intake.prepareFolder()
            ready = true
            try LocalFiles.recover(&library)
            // Incomplete intake jobs have a separate recovery record. Keep unknown files intact.
            let referenced = library.blobs
            for file in try FileManager.default.contentsOfDirectory(atPath: Disk.root.path)
            where file.hasSuffix(".ink") && UUID(uuidString: String(file.dropLast(4))) != nil
                && !referenced.contains(file)
            {
                try? FileManager.default.removeItem(at: Disk.url(file))
            }
        } catch { self.error = error.localizedDescription }
    }
    var loaded: Bool { ready }
    func attempt(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
    // One timer per edit burst. Checkpoint even during uninterrupted handwriting.
    private func schedule() {
        guard !saving, ready else { return }
        dirty = true
        lastEdit = Date()
        guard task == nil else { return }
        let began = lastEdit
        let delay = pending.isEmpty ? 0.65 : (Performance.constrained ? 2.2 : 1.4)
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let edit = self?.lastEdit else { return }
                let now = Date()
                let wait = min(delay - now.timeIntervalSince(edit), 8 - now.timeIntervalSince(began))
                if wait <= 0 { break }
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
            }
            guard let self, !Task.isCancelled else { return }
            let drawings = self.pending
            if drawings.isEmpty {
                self.flush()
                return
            }
            let bytes = await Task.detached(priority: .utility) {
                drawings.mapValues { $0.dataRepresentation() }
            }.value
            guard !Task.isCancelled else { return }
            self.commit(bytes: bytes, snapshot: drawings)
        }
    }
    func flush() {
        commit(bytes: [:], snapshot: [:])
    }
    private func commit(bytes: [UUID: Data], snapshot: [UUID: PKDrawing]) {
        guard ready, !saving else { return }
        task?.cancel()
        task = nil
        guard dirty || !pending.isEmpty else { return }
        saving = true
        lastSaveOK = false
        defer { saving = false }
        do {
            if !pending.isEmpty {
                var next = library
                for i in next.books.indices {
                    for j in next.books[i].pages.indices {
                        let page = next.books[i].pages[j]
                        guard let drawing = pending[page.id] else { continue }
                        next.books[i].pages[j].ink = try Disk.put(
                            snapshot[page.id] == drawing
                                ? (bytes[page.id] ?? drawing.dataRepresentation()) : drawing.dataRepresentation(),
                            "ink")
                        if let name = page.ink { obsolete.insert(name) }
                    }
                }
                library = next
                pending.removeAll()
            }
            try Disk.save(library)
            lastSaveOK = true
            dirty = false
            if exports == 0 && !obsolete.isEmpty {
                let unused = obsolete.subtracting(library.blobs)
                obsolete.removeAll()
                for name in unused { try? FileManager.default.removeItem(at: Disk.url(name)) }
            }
        } catch { self.error = error.localizedDescription }
    }
    func file(_ id: UUID?) -> Material? { library.allFiles.first { $0.id == id } }
    func pendingInk(_ id: UUID) -> PKDrawing? { pending[id] }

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
            try Disk.save(next.validated())
            library = next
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
                if let i = self.library.books.firstIndex(where: { $0.id == id }) { self.library.books[i] = value }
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
