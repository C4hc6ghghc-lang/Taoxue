import SwiftUI
import PencilKit

@MainActor final class Store: ObservableObject {
    @Published var library = Library() { didSet { schedule() } }
    @Published var error: String?
    @Published var share: [URL] = []
    @Published var bubble = ""
    @Published var hearts = false
    private var task: Task<Void,Never>?
    private var ready = false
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
        task?.cancel()
        task = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            self?.flush()
        }
    }
    func flush() {
        task?.cancel()
        if ready { attempt { try Disk.save(library) } }
    }
    func file(_ id: UUID?) -> Material? { library.files.first { $0.id == id } }
    func book(_ id: UUID) -> Binding<Book>? {
        guard let fallback = library.books.first(where: { $0.id == id }) else { return nil }
        return Binding(get: { self.library.books.first { $0.id == id } ?? fallback }, set: { value in
            if let i = self.library.books.firstIndex(where: { $0.id == id }) { self.library.books[i] = value }
        })
    }
}

extension UIColor {
    convenience init(rgb: Int) {
        self.init(red: CGFloat((rgb >> 16) & 255)/255, green: CGFloat((rgb >> 8) & 255)/255, blue: CGFloat(rgb & 255)/255, alpha: 1)
    }
    var rgb: Int {
        var r = CGFloat.zero, g = r, b = r, a = r
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return Int(r*255)<<16 | Int(g*255)<<8 | Int(b*255)
    }
}
extension Binding where Value == Int {
    var color: Binding<Color> {
        Binding<Color>(get: { Color(uiColor: UIColor(rgb: wrappedValue)) }, set: { wrappedValue = UIColor($0).rgb })
    }
}
extension Color {
    static let sea = Color(red: 0.04, green: 0.46, blue: 0.45)
}
struct Adjust: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    init(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) {
        self.name = name; self._value = value; self.range = range
    }
    var body: some View {
        HStack {
            Text(name).font(.subheadline)
            Slider(value: $value, in: range)
            Text(value, format: .number.precision(.fractionLength(range.upperBound <= 2 ? 2 : 0))).monospacedDigit().font(.caption)
        }
    }
}
