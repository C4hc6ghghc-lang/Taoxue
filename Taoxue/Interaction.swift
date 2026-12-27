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
        guard let page = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)), page > 0 && page <= count
        else { return nil }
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
    let width: CGFloat = 800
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
