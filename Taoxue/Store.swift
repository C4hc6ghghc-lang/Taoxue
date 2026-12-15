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
    @Published var received: TransferReceipt?
    @Published var bubble = ""
    @Published var hearts = false
    private var task: Task<Void, Never>?
    private var ready = false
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
            ready = true
            let used = library.blobs
            for name in try FileManager.default.contentsOfDirectory(atPath: Disk.root.path)
            where UUID(uuidString: String(name.prefix(36))) != nil && !used.contains(name) {
                try? FileManager.default.removeItem(at: Disk.url(name))
            }
        } catch { self.error = error.localizedDescription }
    }
    var loaded: Bool { ready }
    func attempt(_ action: () throws -> Void) {
        do { try action() } catch { self.error = error.localizedDescription }
    }
    private func schedule() {
        guard !saving else { return }
        task?.cancel()
        task = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            self?.flush()
        }
    }
    func flush() {
        guard ready, !saving else { return }
        task?.cancel()
        saving = true
        defer { saving = false }
        do {
            if !pending.isEmpty {
                var next = library
                for i in next.books.indices {
                    for j in next.books[i].pages.indices {
                        let page = next.books[i].pages[j]
                        guard let drawing = pending[page.id] else { continue }
                        next.books[i].pages[j].ink = try Disk.put(drawing.dataRepresentation(), "ink")
                        if let name = page.ink { obsolete.insert(name) }
                    }
                }
                library = next
                pending.removeAll()
            }
            try Disk.save(library)
            if exports == 0 && !obsolete.isEmpty {
                let unused = obsolete.subtracting(library.blobs)
                obsolete.removeAll()
                for name in unused { try? FileManager.default.removeItem(at: Disk.url(name)) }
            }
        } catch { self.error = error.localizedDescription }
    }
    func file(_ id: UUID?) -> Material? { library.files.first { $0.id == id } }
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
