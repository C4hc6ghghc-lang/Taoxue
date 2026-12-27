import Foundation

// Layout is a per-device preference. Opening an old backup must not reset it or require a migration.
enum InterfaceStyle: String, Identifiable, CaseIterable {
    case simple, classic
    static let key = "taoxue.interface.v17"
    var id: Self { self }
    var title: String { self == .simple ? "简约" : "经典" }
    var hint: String { self == .simple ? "在页面内展开操作" : "保留原来的弹出菜单" }
}

enum HomeArea: Int, Identifiable, CaseIterable {
    case desk, library, focus, statistics
    var id: Self { self }
    var title: String {
        switch self {
        case .desk: "书桌"
        case .library: "资料库"
        case .focus: "专注"
        case .statistics: "统计"
        }
    }
    var symbol: String {
        switch self {
        case .desk: "book.closed"
        case .library: "books.vertical"
        case .focus: "sun.horizon"
        case .statistics: "chart.bar"
        }
    }
}

enum EditorCategory: String, CaseIterable, Identifiable {
    case page = "页面"
    case writing = "书写"
    case layout = "分栏"
    case share = "导出"
    case study = "学习"
    var id: Self { self }
}

// Commands must never outlive the canvas they refer to. One tray replaces a stack of menus.
struct EditorTray: Equatable {
    private(set) var category: EditorCategory?
    private(set) var target: DeskSlot?
    mutating func show(_ category: EditorCategory, on slot: DeskSlot) {
        self.category = category
        target = slot
    }
    mutating func toggle(_ category: EditorCategory, on slot: DeskSlot) {
        if self.category == category && target == slot { close() } else { show(category, on: slot) }
    }
    mutating func focusChanged(to slot: DeskSlot) { if target != slot { close() } }
    mutating func close() { self = EditorTray() }
}

enum LayoutRules {
    static func useRail(width: CGFloat, height: CGFloat) -> Bool { width >= 760 && height >= 460 }

    static func trayHeight(total: CGFloat, width: CGFloat) -> CGFloat {
        let bar: CGFloat = width >= 804 ? 60 : 109
        return min(244, max(108, (total - bar) * 0.46))
    }

    // Reopen an annotated page near the first handwritten line. Keep the paper origin when
    // that line already fits. This calculation is only applied on the first nonempty layout.
    static func noteOrigin(ink: CGRect, scale: CGFloat, height: CGFloat, last: CGFloat) -> CGFloat {
        guard !ink.isEmpty, ink.minY.isFinite, scale > 0, height > 0 else { return -3 }
        let top = ink.minY * scale
        let margin = min(24, height * 0.2)
        guard top > height - margin || (ink.maxY * scale > height - 3 && top > margin) else { return -3 }
        let room = max(margin, (height - ink.height * scale) / 2)
        return max(-3, min(last, top - room))
    }

}

// Screen coordinates for one live PencilKit viewport. The scroll strip indexes pages;
// its zoom view carries no ink and no paper bitmaps.
struct PaperWindow: Equatable {
    let cell: CGRect
    let frame: CGRect
    let scale: CGFloat
    let offset: CGPoint

    init?(
        cell: CGRect, paper: CGSize, viewport: CGRect, zoom: CGFloat, display: CGFloat, previous: PaperWindow?
    ) {
        guard paper.width > 0, zoom > 0, display > 0, !viewport.isEmpty else { return nil }
        let sheet = CGRect(
            x: cell.minX * zoom, y: cell.minY * zoom, width: cell.width * zoom, height: cell.height * zoom)
        let visible = sheet.intersection(viewport.insetBy(dx: -20, dy: -20))
        guard !visible.isEmpty else { return nil }
        let scale = (cell.width - 6) * zoom / paper.width
        if let previous, previous.cell == sheet, previous.scale == scale, previous.frame.contains(visible),
            previous.frame.width <= viewport.width + 340, previous.frame.height <= viewport.height + 340
        {
            self = previous
            return
        }
        let rect = sheet.intersection(viewport.insetBy(dx: -144, dy: -144))
        func aligned(_ v: CGFloat) -> CGFloat { (v * display).rounded() / display }
        let start = CGPoint(x: aligned(rect.minX), y: aligned(rect.minY))
        let size = CGSize(
            width: max(1, aligned(rect.maxX) - start.x), height: max(1, aligned(rect.maxY) - start.y))
        self.cell = sheet
        self.frame = CGRect(origin: start, size: size)
        self.scale = scale
        self.offset = CGPoint(
            x: start.x - aligned(sheet.minX + 3 * zoom), y: start.y - aligned(sheet.minY + 3 * zoom))
    }
}

struct PaperTiles: Equatable {
    struct Key: Hashable {
        var column: Int
        var row: Int
    }
    let density: CGFloat
    let first: Key
    let last: Key
    let paper: CGSize
    let edge: CGFloat
    init?(paper: CGSize, visible: CGRect, density: CGFloat, padding: CGFloat) {
        guard density.isFinite, density > 0, !visible.isEmpty else { return nil }
        let edge = 768 / density
        let extra = padding / density
        let region = visible.insetBy(dx: -extra, dy: -extra).intersection(CGRect(origin: .zero, size: paper))
        guard !region.isEmpty, region.maxX.isFinite, region.maxY.isFinite else { return nil }
        self.paper = paper
        self.density = density
        self.edge = edge
        self.first = Key(column: Int(region.minX / edge), row: Int(region.minY / edge))
        self.last = Key(column: Int(region.maxX / edge), row: Int(region.maxY / edge))
    }
    var regions: [Key: CGRect] {
        var result = [Key: CGRect]()
        let page = CGRect(origin: .zero, size: paper)
        for row in first.row...last.row {
            for column in first.column...last.column {
                let rect = CGRect(
                    x: CGFloat(column) * edge, y: CGFloat(row) * edge, width: edge, height: edge
                ).intersection(page)
                if !rect.isEmpty { result[Key(column: column, row: row)] = rect }
            }
        }
        return result
    }
}

// The note has its own height on this device. Its open/closed state belongs to the
// current page and is deliberately independent of both the textbook and the drafts.
struct NoteSpace: Equatable {
    var full = false
    var dragFraction: CGFloat?
    func ratio(_ saved: Double) -> CGFloat { min(0.86, max(0.18, dragFraction ?? CGFloat(saved))) }
    func height(_ available: CGFloat, saved: Double, stacked: Bool) -> CGFloat {
        guard available > 0 else { return 0 }
        if full { return available }
        let floor = min(218, available * 0.54)
        let ceiling = max(floor, available - (stacked ? 156 : 88))
        return min(ceiling, max(floor, available * ratio(saved)))
    }
    static func changed(start: CGFloat, translation: CGFloat, available: CGFloat) -> CGFloat {
        min(0.86, max(0.18, start - translation / max(1, available)))
    }
}

// Screen-only ruling. The unmodified path (density nil) is used by PDF and printing.
struct PaperRuling {
    let density: CGFloat?
    func width(_ value: CGFloat) -> CGFloat {
        guard let density, density > 0 else { return value }
        return max(1, (value * density).rounded()) / density
    }
    func center(_ value: CGFloat, weight: CGFloat = 0.75) -> CGFloat {
        guard let density, density > 0 else { return value }
        let phase = max(1, (weight * density).rounded()).truncatingRemainder(dividingBy: 2) / 2
        return ((value * density - phase).rounded() + phase) / density
    }
    func start(_ origin: CGFloat, step: CGFloat, from minimum: CGFloat) -> CGFloat {
        guard density != nil, step > 0 else { return origin }
        return origin + max(0, ((minimum - origin) / step).rounded(.down)) * step
    }
}

// The preview budget is determined by this pane's actual display area. High
// magnification is handled by local detail tiles, not a huge full-page bitmap.
struct PreviewBudget: Equatable {
    let pixels: Int
    let count: Int
    let moving: Bool
    let density: CGFloat

    var maximum: Int { min(pixels, max(256, Int(sqrt(8_000_000.0 / Double(max(1, count)))))) }

    func resolution(_ element: Element) -> Int {
        let length = max(element.width, element.height)
        guard element.kind == .page && element.locked == true else {
            return min(maximum, max(480, Int(ceil(length * 2.4))))
        }
        guard !moving else { return min(768, maximum) }
        guard density.isFinite, density > 0 else { return min(960, maximum) }
        let goal = ceil(length * Double(density))
        if goal > Double(maximum) * 1.04 { return min(maximum, 1152) }
        for step in [512, 768, 960, 1280, 1600, 1920, 2304, 2600] where Double(step) >= goal {
            return min(maximum, step)
        }
        return maximum
    }
}
