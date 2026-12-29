import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

extension Element {
    func pinTitle(_ file: Material?) -> String {
        let caption = value.isEmpty ? (file?.name ?? "资料") : value
        guard file?.preview.lowercased().hasSuffix(".pdf") == true else { return caption }
        return "第\(max(0,min(page,Int.max-1))+1)页 · " + caption
    }
    var isImage: Bool { kind == .photo || kind == .page }
    var midpoint: CGPoint { CGPoint(x: x + width / 2, y: y + height / 2) }
    func contains(_ point: CGPoint) -> Bool {
        let dx = Double(point.x) - x - width / 2
        let dy = Double(point.y) - y - height / 2
        return abs(dx * cos(angle) + dy * sin(angle)) <= width / 2
            && abs(dy * cos(angle) - dx * sin(angle)) <= height / 2
    }
    func moved(by delta: CGPoint, on sheet: CGSize) -> Element {
        var next = self
        let marginX = min(32, width / 2)
        let marginY = min(32, height / 2)
        next.x = min(Double(sheet.width) - marginX, max(marginX - width, x + Double(delta.x)))
        next.y = min(Double(sheet.height) - marginY, max(marginY - height, y + Double(delta.y)))
        return next
    }
    // Translate the same point under the fingers while retaining the original aspect.
    func scaled(_ factor: Double, anchor: CGPoint, translation: CGPoint = .zero, on sheet: CGSize) -> Element {
        guard isImage, width > 0, height > 0, factor.isFinite, factor > 0 else { return self }
        let maxFactor = min(
            6000 / width, 12000 / height, 4 * Double(sheet.width) / width, 4 * Double(sheet.height) / height)
        let minFactor = max(1 / width, 8 / height, 52 / max(width, height))
        guard maxFactor >= minFactor else { return self }
        let f = min(maxFactor, max(factor, minFactor))
        var next = self
        next.width *= f
        next.height *= f
        next.x = Double(anchor.x) + (x - Double(anchor.x)) * f
        next.y = Double(anchor.y) + (y - Double(anchor.y)) * f
        return next.moved(by: translation, on: sheet)
    }
}

struct PageDestination: Identifiable {
    let file: Material
    var page: Int = 0
    let id = UUID()
    static func index(for text: String, count: Int) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 18 else { return nil }
        let normalized = trimmed.folding(options: .widthInsensitive, locale: nil)
        guard let page = Int(normalized), page > 0 && page <= count else { return nil }
        return page - 1
    }
    static func safe(_ index: Int, count: Int) -> Int { min(max(0, index), max(0, count - 1)) }
    func pin(_ label: String) -> Element {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return Element(
            kind: .link, value: trimmed.isEmpty ? file.name : String(trimmed.prefix(80)),
            reference: file.id, page: max(0, page), width: 290, height: 60)
    }
}

extension PageDestination {
    static func fromRail(_ position: CGFloat, count: Int) -> Int {
        Int((max(0, min(1, position)) * CGFloat(max(0, count - 1))).rounded())
    }
}

// A compact height index. Only views intersecting the viewport are instantiated.
struct PageStrip {
    let width = PageSpread.width
    private(set) var tops: [CGFloat] = [0]
    init(_ pages: [Leaf]) {
        tops.reserveCapacity(pages.count + 1)
        for p in pages {
            let top = tops.last ?? 0
            tops.append(PageSpread(p, top: top).original.maxY)
        }
    }
    var height: CGFloat { tops.last ?? 0 }
    func index(_ y: CGFloat) -> Int {
        var l = 0
        var r = tops.count - 1
        while l + 1 < r {
            let mid = (l + r) / 2
            if tops[mid] <= y { l = mid } else { r = mid }
        }
        return l
    }
    func frame(_ i: Int) -> CGRect {
        CGRect(x: 0, y: tops[i], width: width, height: tops[i + 1] - tops[i])
    }
}

enum SheetSplit {
    static func adjust(_ origin: Double, translation: CGFloat, width: CGFloat, first: Bool) -> Double {
        let diff = Double(translation / max(1, width - 26))
        return min(0.78, max(0.22, origin + (first ? diff : -diff)))
    }
}

// Vertical movement remains continuous when changing precision. In particular,
// moving horizontally over the threshold must not jump to a different page.
struct PageScrub: Equatable {
    private var position: CGFloat
    private var lastY: CGFloat = 0
    private(set) var fine = false
    let count: Int
    init(index: Int, count: Int) {
        self.count = max(1, count)
        position = CGFloat(PageDestination.safe(index, count: count))
    }
    var index: Int { Int(position.rounded()) }
    var fraction: CGFloat { position / CGFloat(max(1, count - 1)) }
    mutating func move(_ shift: CGPoint, travel: CGFloat, leading: Bool = false) {
        let translation = CGPoint(x: leading ? -shift.x : shift.x, y: shift.y)
        guard travel > 0, translation.x.isFinite, translation.y.isFinite else { return }
        let speed = CGFloat(count - 1) / travel
        if speed > 1.0 / 18 { fine = translation.x < (fine ? -34 : -54) }
        let delta = (translation.y - lastY) * (fine ? 1.0 / 18 : speed)
        position = min(CGFloat(count - 1), max(0, position + delta))
        lastY = translation.y
    }
}

// History is session-only and private to each book. Store stable page IDs so a
// deletion, move or draft switch can never land a return on an unrelated page.
struct PageVisit {
    let address: PageAddress
    let position: ReadingPoint?
    init(_ book: Book, at position: ReadingPoint?) {
        let key = PageAddress(book)
        address = key
        self.position = position?.usable(for: key.id) == true ? position : nil
    }
}
struct PageTrail {
    private var visits = [PageVisit]()
    var count: Int { visits.count }
    mutating func record(_ visit: PageVisit) {
        visits.removeAll { $0.address.id == visit.address.id }
        visits.append(visit)
        if visits.count > 12 { visits.removeFirst() }
    }
    func previous(in book: Book) -> (index: Int, visit: PageVisit)? {
        for v in visits.reversed() where v.address.bookID == book.id {
            if let i = v.address.resolve(in: book), i != book.current { return (i, v) }
        }
        return nil
    }
    mutating func consume(_ visit: PageVisit, in book: Book) {
        visits.removeAll {
            guard $0.address.bookID == book.id else { return false }
            if $0.address.id == visit.address.id { return true }
            guard let i = $0.address.resolve(in: book) else { return true }
            return i == book.current
        }
    }
}

// Pan is the only gesture that uses a multiplier. Work in screen points,
// not page coordinates, so the response stays constant at every zoom.
struct PaperPan {
    static let key = "paper.speed"
    static let range = 0.5...6.0
    static let step = 0.25
    static let initial = range.upperBound

    static func speed(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(range.upperBound, max(range.lowerBound, (value / step).rounded() * step))
    }

    static func label(_ value: Double) -> String {
        String(format: "%.3g×", speed(value))
    }

    let factor: CGFloat
    private(set) var offset: CGPoint
    private var last: CGPoint
    init(rate: Double, offset: CGPoint, translation: CGPoint = .zero) {
        factor = CGFloat(Self.speed(rate))
        self.offset = offset
        last = translation
    }

    // Consume translation even when clamped. Reversing direction at the edge
    // must move the paper immediately, without undoing a long overshoot.
    mutating func move(_ translation: CGPoint, lower: CGPoint, upper: CGPoint) -> CGPoint {
        guard translation.x.isFinite, translation.y.isFinite else { return offset }
        offset.x = max(lower.x, min(upper.x, offset.x - (translation.x - last.x) * factor))
        offset.y = max(lower.y, min(upper.y, offset.y - (translation.y - last.y) * factor))
        last = translation
        return offset
    }
}

// Device preference, deliberately outside the editable library. The original
// 2.0 key wins. Mirror only explicit choices, never a fallback default.
enum PanPreference {
    static var local: URL { Disk.url("pan-speed.txt") }
    static func read(_ defaults: UserDefaults = .standard) -> Double? {
        guard let value = defaults.object(forKey: PaperPan.key) as? Double,
              value.isFinite, PaperPan.range.contains(value) else { return nil }
        return PaperPan.speed(value)
    }
    static func mirror(_ value: Double, at url: URL = local) throws {
        try Data(String(PaperPan.speed(value)).utf8).write(to: url, options: .atomic)
    }
    // Called once on the storage worker after the application support folder exists.
    @discardableResult
    static func restore(_ defaults: UserDefaults = .standard, at url: URL = local) -> Double {
        let disk = (try? String(contentsOf: url, encoding: .utf8)).flatMap { Double($0) }
        if let value = read(defaults) {
            if disk != value { try? mirror(value, at: url) }
            return value
        }
        guard let disk, PaperPan.range.contains(disk) else { return PaperPan.initial }
        let value = PaperPan.speed(disk)
        defaults.set(value, forKey: PaperPan.key)
        return value
    }
}
