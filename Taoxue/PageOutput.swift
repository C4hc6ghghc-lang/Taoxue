import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

enum OutputScope: String, CaseIterable {
    case current = "本页"
    case span = "指定范围"
    case all = "整本"
}

struct OutputRange: Equatable {
    var scope: OutputScope
    var first: String
    var last: String
    var includeNotes: Bool

    init(_ book: Book) {
        scope = book.source != nil || book.pages.count > 16 ? .current : .all
        first = String(book.current + 1)
        last = String(min(book.current + 2, book.pages.count))
        includeNotes = false
    }
    func indices(in book: Book) -> ClosedRange<Int>? {
        guard book.pages.indices.contains(book.current) else { return nil }
        switch scope {
        case .current: return book.current...book.current
        case .all: return 0...(book.pages.count - 1)
        case .span:
            guard let start = PageDestination.index(for: first, count: book.pages.count),
                let end = PageDestination.index(for: last, count: book.pages.count), start <= end
            else { return nil }
            return start...end
        }
    }
}

struct PDFPlan {
    let indices: ClosedRange<Int>
    var includeNotes = false

    func filename(_ book: Book) -> String {
        let title = String(book.displayTitle.prefix(44)).replacingOccurrences(of: "/", with: "-")
        let page =
            indices.count == book.pages.count
            ? ""
            : (indices.count == 1
                ? " · 第\(indices.lowerBound+1)页" : " · 第\(indices.lowerBound+1)-\(indices.upperBound+1)页")
        return (title.isEmpty ? "涛学" : title) + page + (includeNotes ? " · 含笔记" : "") + ".pdf"
    }
}

/// A margin extends the PDF media box; neither the source data nor the
/// physical dimensions of the underlying problem page are altered.
struct PrintedSheet {
    let page: CGRect
    var margin: CGRect?
    var note: Leaf?
    var text: String?
    var bounds: CGRect { page.union(margin ?? .null) }

    init(_ source: Leaf, includeNotes: Bool) {
        let size = source.paper.pdfSize
        guard includeNotes, let memo = source.memo, memo.hasContent else {
            page = CGRect(origin: .zero, size: size)
            return
        }
        if !memo.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = memo.text }
        guard memo.ink != nil else {
            page = CGRect(origin: .zero, size: size)
            return
        }
        let sheet = memo.sheet(fitting: source.paper.size)
        note = sheet
        let width: CGFloat
        // Old docked notes were ruled 560 × 670 sheets without a join.
        if let join = memo.join, join.valid {
            width = size.width * join.width.factor
        } else {
            width = size.height * sheet.paper.size.width / sheet.paper.size.height
        }
        let left = memo.join?.left == true
        margin = CGRect(x: left ? 0 : size.width, y: 0, width: width, height: size.height)
        page = CGRect(x: left ? width : 0, y: 0, width: size.width, height: size.height)
    }
}

// Crop sparse handwriting and snap tile edges to the raster grid. Bleed is
// rendered on all sides and clipped back to the core in the PDF context.
struct InkPatch: Equatable {
    let core: CGRect
    let raster: CGRect
    let scale: CGFloat

    static func patches(page: CGSize, ink: CGRect) -> [Self] {
        let full = CGRect(origin: .zero, size: page)
        guard page.width > 0, page.height > 0, !ink.isNull, !ink.isEmpty, full.intersects(ink) else {
            return []
        }
        let scale = min(3, 5400 / max(page.width, page.height))
        let area = full.intersection(ink.insetBy(dx: -4, dy: -4))
        let x0 = Int(floor(area.minX * scale))
        let y0 = Int(floor(area.minY * scale))
        let x1 = Int(ceil(area.maxX * scale))
        let y1 = Int(ceil(area.maxY * scale))
        let side = 1280
        var result = [Self]()
        for y in stride(from: y0, to: y1, by: side) {
            for x in stride(from: x0, to: x1, by: side) {
                let box = CGRect(
                    x: CGFloat(x) / scale, y: CGFloat(y) / scale, width: CGFloat(min(side, x1 - x)) / scale,
                    height: CGFloat(min(side, y1 - y)) / scale)
                let padded = box.insetBy(dx: -2 / scale, dy: -2 / scale)
                result.append(InkPatch(core: box.intersection(full), raster: padded, scale: scale))
            }
        }
        return result
    }
}
