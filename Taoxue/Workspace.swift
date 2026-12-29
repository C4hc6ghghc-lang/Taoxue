import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

// A slot stays with its canvas when the layout is reversed. It is not a position on screen.
enum DeskSlot: String, Codable, Identifiable, CaseIterable {
    case main, first, second
    var id: Self { self }
    var other: Self { self == .first ? .second : .first }
}

struct Workspace: Codable, Equatable {
    var first: UUID?
    var second: UUID?
    var firstOnLeft = false
    var firstShown = false
    var secondShown = false
    var preferSecond = false
    var reopenBoth = false
    var singleFraction = 0.46
    var firstFraction = 0.28
    var secondFraction = 0.28

    var left: DeskSlot { firstOnLeft ? .first : .second }
    var right: DeskSlot { left.other }
    var primary: DeskSlot { (preferSecond && second != nil) || first == nil && second != nil ? .second : .first }
    func id(_ slot: DeskSlot) -> UUID? {
        switch slot {
        case .main: nil
        case .first: first
        case .second: second
        }
    }
    func isShown(_ slot: DeskSlot) -> Bool {
        slot == .main || (id(slot) != nil && (slot == .first ? firstShown : secondShown))
    }
    var open: Bool { isShown(.first) || isShown(.second) }
    var both: Bool { isShown(.first) && isShown(.second) }
    func visible(_ slot: DeskSlot, wide: Bool) -> Bool {
        slot == .main || (isShown(slot) && (!both || wide || primary == slot))
    }
    mutating func hide(_ slot: DeskSlot) {
        guard slot != .main else { return }
        if slot == .first { firstShown = false } else { secondShown = false }
        if isShown(slot.other) { preferSecond = slot.other == .second }
    }
    mutating func hideAll() {
        reopenBoth = both
        firstShown = false
        secondShown = false
    }
    mutating func reveal(_ slot: DeskSlot, beside: Bool) {
        guard slot != .main, id(slot) != nil else { return }
        if !beside { hideAll() }
        reopenBoth = false
        preferSecond = slot == .second
        if slot == .first { firstShown = true } else { secondShown = true }
    }
    // The same book may be used by several textbooks, but only one canvas may own
    // its ink in a particular workspace.
    mutating func attach(_ draft: UUID, to slot: DeskSlot, beside: Bool) {
        guard slot != .main else { return }
        if id(slot.other) == draft {
            if !beside { firstOnLeft.toggle() }
            reveal(slot.other, beside: beside)
            return
        }
        if slot == .first { first = draft } else { second = draft }
        reveal(slot, beside: beside)
    }
    mutating func restore() {
        if reopenBoth && first != nil && second != nil {
            firstShown = true
            secondShown = true
            reopenBoth = false
        } else {
            reveal(primary, beside: false)
        }
    }
    mutating func disconnect(_ id: UUID) {
        if first == id {
            hide(.first)
            first = nil
        }
        if second == id {
            hide(.second)
            second = nil
        }
    }
    mutating func resetWidths(dual: Bool) {
        if dual {
            firstFraction = 1 / 3.0
            secondFraction = 1 / 3.0
        } else {
            singleFraction = 0.5
        }
    }
    mutating func put(_ slot: DeskSlot, onLeft: Bool) {
        guard slot != .main else { return }
        firstOnLeft = slot == .first ? onLeft : !onLeft
    }
}

extension Book {
    // 1.5 stored just one pointer. Do not migrate or copy any of the old pages.
    func layout(in library: Library, defaultLeft: Bool) -> Workspace {
        var state = workspace ?? Workspace(first: scratchID, firstOnLeft: defaultLeft)
        for slot in [DeskSlot.first, .second] {
            if let target = state.id(slot),
                !library.books.contains(where: { $0.id == target && target != self.id && $0.draft && !$0.archived }
                )
            {
                state.disconnect(target)
            }
        }
        if state.first == state.second {
            state.second = nil
            state.secondShown = false
        }
        return state
    }
    mutating func remember(_ state: Workspace) {
        workspace = state
        scratchID = state.id(state.primary)
    }
    mutating func unlink(_ deleted: UUID) {
        if var state = workspace, state.first == deleted || state.second == deleted {
            state.disconnect(deleted)
            remember(state)
        } else if scratchID == deleted {
            scratchID = nil
        }
    }
}

// Geometry is independent from the SwiftUI lifecycle. Both divider drags use a
// fixed initial extent, so a fast direction reversal never feeds back on itself.
struct DeskGeometry {
    let size: CGSize
    let layout: Workspace
    let wide: Bool
    let stacked: Bool
    var double: Bool { layout.both && wide }
    var axis: CGFloat { stacked ? size.height : size.width }
    var gap: CGFloat { stacked ? min(22, axis / 12) : 0 }
    var space: CGFloat { max(0, axis - (layout.open ? (double ? gap * 2 : gap) : 0)) }
    init(size: CGSize, layout: Workspace, tablet: Bool, keepNarrowStack: Bool = false) {
        self.size = size
        self.layout = layout
        wide = tablet && size.width >= 880
        // A docked memo or a command group changes height without changing device orientation.
        stacked = size.width < 525 && (keepNarrowStack || size.height > size.width)
    }
    private var lower: CGFloat { min(double ? 0.285 : 0.42, max(0.18, 184 / max(space, 1))) }
    private var centerMin: CGFloat { min(0.41, max(0.29, 258 / max(space, 1))) }
    func fraction(_ slot: DeskSlot) -> CGFloat {
        guard slot != .main && layout.visible(slot, wide: wide) else { return 0 }
        if !double { return max(lower, min(1 - lower, CGFloat(layout.singleFraction))) }
        let f = max(lower, min(1 - centerMin - lower, CGFloat(layout.firstFraction)))
        let s = max(lower, min(1 - centerMin - lower, CGFloat(layout.secondFraction)))
        let room = max(0, 1 - centerMin - 2 * lower)
        let scale = min(1, room / max(0.0001, f + s - 2 * lower))
        return lower + ((slot == .first ? f : s) - lower) * scale
    }
    private func rect(_ start: CGFloat, _ length: CGFloat) -> CGRect {
        stacked
            ? CGRect(x: 0, y: start, width: size.width, height: max(0, length))
            : CGRect(x: start, y: 0, width: max(0, length), height: size.height)
    }
    func frame(_ slot: DeskSlot) -> CGRect {
        // All three panes share the same two cut coordinates, including at odd widths.
        let left = space * fraction(layout.left)
        let right = axis - space * fraction(layout.right)
        if slot == layout.left { return rect(0, left) }
        if slot == layout.right { return rect(right, axis - right) }
        let start = left > 0 ? left + gap : 0
        return rect(start, (right < axis ? right - gap : axis) - start)
    }
    func bindingEdge(_ slot: DeskSlot) -> BindingEdge {
        guard !stacked, layout.open, layout.visible(slot, wide: wide) else { return .free }
        if slot == .main {
            if double { return .both }
            return layout.visible(layout.left, wide: wide) ? .left : .right
        }
        return slot == layout.left ? .right : .left
    }
    func separator(_ slot: DeskSlot) -> CGRect {
        let cut = slot == layout.left ? frame(slot).maxX : frame(slot).minX
        // Only the short handle captures input. The rest of the seam is writable.
        if !stacked {
            return CGRect(x: cut - 22, y: max(0, (size.height - 74) / 2),
                          width: 44, height: min(74, size.height))
        }
        let value = space * fraction(slot)
        return rect(slot == layout.left ? value : axis - value - gap, gap)
    }
    // A transient preview is derived from the original layout, never from
    // the previous drag event. On release retain full precision away from center.
    func resize(_ slot: DeskSlot, translation: CGFloat, final: Bool) -> Workspace {
        guard translation.isFinite, slot != .main, layout.visible(slot, wide: wide) else { return layout }
        let proposed = fraction(slot) * space + (slot == layout.left ? translation : -translation)
        var ideal = space / (double ? 3 : 2)
        if !double && lower <= 0.30 {
            if abs(proposed - space * 0.30) <= 6 { ideal = space * 0.30 }
            if abs(proposed - space * 0.70) <= 6 { ideal = space * 0.70 }
        }
        let delta: CGFloat
        if abs(proposed - ideal) <= 6 {
            delta = (ideal - fraction(slot) * space) * (slot == layout.left ? 1 : -1)
        } else {
            delta = final ? translation : (translation / 2).rounded() * 2
        }
        return dragged(slot, translation: delta)
    }
    func dragged(_ slot: DeskSlot, translation: CGFloat) -> Workspace {
        var result = layout
        guard slot != .main, layout.visible(slot, wide: wide) else { return result }
        let next = fraction(slot) + (slot == layout.left ? 1 : -1) * translation / max(1, space)
        if !double {
            result.singleFraction = Double(min(1 - lower, max(lower, next)))
        } else {
            let change = min(1 - centerMin - fraction(slot.other), max(lower, next))
            result.firstFraction = Double(slot == .first ? change : fraction(.first))
            result.secondFraction = Double(slot == .second ? change : fraction(.second))
        }
        return result
    }
}

struct DividerPreview: Equatable {
    let slot: DeskSlot
    let layout: Workspace
}

// Align the page in display coordinates. PencilKit and the page index keep
// exactly the same coordinates in every pane.
enum BindingEdge {
    case free, left, right, both

    func restingX(viewport: CGFloat, paper: CGFloat, proposed: CGFloat) -> CGFloat {
        guard self != .free else { return proposed }
        let excess = paper - viewport
        if excess <= 0 { return self == .right ? excess : 0 }
        return min(excess, max(0, proposed))
    }

    func room(viewport: CGFloat, paper: CGFloat, margin: CGFloat) -> CGFloat {
        max(margin, (viewport - paper) * (self == .free ? 0.5 : 1))
    }
}

struct ReadingPoint: Codable, Equatable {
    var page: UUID
    var zoom: Double
    var horizontal: Double
    var top: Double
    // The active sheet can start below the top edge when two pages are visible.
    func usable(for id: UUID) -> Bool {
        page == id && zoom.isFinite && zoom > 0 && horizontal.isFinite && top.isFinite
    }
}

// A margin belongs to one page. Its logical size is independent of the display
// size, so fitting an old, wider note never rewrites PencilKit coordinates.
enum MarginWidth: String, Codable, CaseIterable {
    case half, whole, twice
    var factor: CGFloat {
        switch self {
        case .half: 0.5
        case .whole: 1
        case .twice: 2
        }
    }
    var title: String {
        switch self {
        case .half: "标准"
        case .whole: "大"
        case .twice: "超大"
        }
    }
    var measure: String {
        switch self {
        case .half: "半张"
        case .whole: "一张"
        case .twice: "两张"
        }
    }
}

struct NoteJoin: Codable, Equatable {
    var width: MarginWidth = .half
    var left = false
    var folded = false
    var sheetSize: CGSize
    init(_ page: CGSize, width: MarginWidth = .half, left: Bool = false, preserving ink: CGRect = .null) {
        self.width = width
        self.left = left
        let w = max(1, page.width * width.factor)
        let h = max(1, page.height)
        let fit: CGFloat = ink.isNull || ink.isInfinite ? 1 : max(1, ink.maxX / w, ink.maxY / h)
        sheetSize = CGSize(width: w * fit, height: h * fit)
    }
    // Editing the underlying paper size must not squeeze the separate ink
    // coordinate system. Keep the old extent and add only the missing space.
    func fitted(to page: CGSize) -> Self {
        guard valid else { return NoteJoin(page, width: width, left: left) }
        let ratio = max(1, page.width * width.factor) / max(1, page.height)
        guard abs(sheetSize.width / sheetSize.height - ratio) > 0.000001 else { return self }
        var result = NoteJoin(page, width: width, left: left, preserving: CGRect(origin: .zero, size: sheetSize))
        result.folded = folded
        return result.valid ? result : self
    }
    var valid: Bool {
        sheetSize.width.isFinite && sheetSize.height.isFinite && sheetSize.width > 0 && sheetSize.height > 0
            && max(sheetSize.width, sheetSize.height) <= 100000
    }
}

// One row, one zoom scale, two independent ink histories. Neither cell has
// horizontal padding. The two frames share an exact cut, leaving only
// vertical room for the boundary between successive pages.
struct PageSpread {
    static let width: CGFloat = 800
    let original: CGRect
    let margin: CGRect?
    init(_ page: Leaf, top: CGFloat) {
        let join = page.memo?.visibleJoin
        let body = Self.width / (1 + (join?.width.factor ?? 0))
        let height = body * CGFloat(page.paper.height / page.paper.width) + 6
        let cut = join?.left == true ? Self.width - body : body
        let left = CGRect(x: 0, y: top, width: cut, height: height)
        let right = CGRect(x: cut, y: top, width: Self.width - cut, height: height)
        original = join?.left == true ? right : left
        margin = join == nil ? nil : (join?.left == true ? left : right)
    }
}

struct PageMemo: Identifiable, Codable, Equatable {
    var id = UUID()
    var text = ""
    var ink: String?
    var join: NoteJoin?
    var visibleJoin: NoteJoin? {
        guard let join, join.valid, !join.folded else { return nil }
        return join
    }
    var hasContent: Bool { ink != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var summary: String {
        let caption = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return caption.isEmpty ? "手写笔记" : String(caption.prefix(60))
    }
    func sheet(fitting page: CGSize) -> Leaf {
        var copy = self
        copy.join = join?.fitted(to: page)
        return copy.sheet
    }
    var sheet: Leaf {
        if let join, join.valid {
            let size = join.sheetSize
            return Leaf(
                id: id,
                paper: Paper(
                    width: Double(size.width), height: Double(size.height),
                    pattern: .grid, step: 26, opacity: 0.22, base: 0xFFFEFA, line: 0x739598, margin: 0), ink: ink)
        }
        return Leaf(
            id: id, paper: Paper(width: 560, height: 670, pattern: .ruled, step: 36, opacity: 0.24), ink: ink)
    }
}

// Keep a fast index hint while checking real identifiers. A delayed callback can
// never land on another page after a move, a clear, or a change of draft.
struct PageAddress: Equatable, Identifiable {
    let bookID: UUID
    let pageID: UUID
    let index: Int
    var id: UUID { pageID }
    init(_ book: Book, at hint: Int? = nil) {
        bookID = book.id
        index = hint ?? book.current
        pageID = book.pages[index].id
    }
    func resolve(in value: Book) -> Int? {
        guard value.id == bookID else { return nil }
        if value.pages.indices.contains(index) && value.pages[index].id == pageID { return index }
        return value.pages.firstIndex { $0.id == pageID }
    }
}

struct InkAddress: Equatable {
    var page: PageAddress
    var note: UUID?
    var id: UUID { note ?? page.id }
    func resolve(_ value: Library) -> (Int, Int)? {
        guard let i = value.books.firstIndex(where: { $0.id == page.bookID }),
            let j = page.resolve(in: value.books[i])
        else { return nil }
        if let note, value.books[i].pages[j].memo?.id != note { return nil }
        return (i, j)
    }
    func assign(_ name: String?, in value: inout Library) -> String? {
        guard let (i, j) = resolve(value) else { return nil }
        if note != nil {
            let old = value.books[i].pages[j].memo?.ink
            value.books[i].pages[j].memo?.ink = name
            return old
        }
        let old = value.books[i].pages[j].ink
        value.books[i].pages[j].ink = name
        return old
    }
}

// Restrict results to data the user can actually edit. Searching a large book
// never asks PDFKit to unpack all pages or guesses what handwriting means.
enum PageFilter: String, CaseIterable {
    case all = "全部"
    case starred = "书签"
    case marked = "批注"
    case notes = "页笔记"
    case bodyText = "正文"

    func accepts(_ sheet: Leaf) -> Bool {
        switch self {
        case .all: return true
        case .starred: return sheet.star
        case .marked:
            return sheet.ink != nil || sheet.objects.contains { $0.locked != true && $0.questionNumber == nil }
        case .notes: return sheet.memo?.hasContent == true
        case .bodyText: return false // A separate, explicit search reads the source PDF.
        }
    }

    func entries(of book: Book, query: String) -> [PageAddress] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let numbers = term.compactMap(\.wholeNumberValue)
        if !term.isEmpty, numbers.count == term.count, numbers.allSatisfy({ $0 <= 9 }),
            let page = Int(numbers.map { String($0) }.joined()) {
            guard page > 0 && page <= book.pages.count, accepts(book.pages[page - 1]) else { return [] }
            return [PageAddress(book, at: page - 1)]
        }
        return book.pages.indices.compactMap { index in
            let sheet = book.pages[index]
            guard accepts(sheet) else { return nil }
            if !term.isEmpty {
                guard sheet.title.localizedStandardContains(term)
                    || sheet.memo?.text.localizedStandardContains(term) == true
                    || sheet.objects.contains(where: { item in
                        (item.kind == .text || item.kind == .link) && item.value.localizedStandardContains(term)
                    }) else { return nil }
            }
            return PageAddress(book, at: index)
        }
    }
}
