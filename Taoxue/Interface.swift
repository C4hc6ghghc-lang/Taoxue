import Foundation

// Layout is a per-device preference. Opening an old backup must not reset it or require a migration.
enum InterfaceStyle: String, Identifiable, CaseIterable {
    case simple, classic
    static let key = "taoxue.interface.v17"
    var id: Self { self }
    var title: String { self == .simple ? "简约" : "经典" }
    var hint: String { self == .simple ? "在页面内展开操作" : "保留原来的弹出菜单" }
}

enum SettingsMetrics {
    static func width(for window: CGFloat) -> CGFloat {
        if window < 500 { return max(0, window) }
        return max(288, min(386, (window * 0.24).rounded()))
    }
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
    private enum Panel: Equatable {
        case ink
        case tools(EditorCategory, expanded: Bool)
    }
    private var panel: Panel?
    private(set) var target: DeskSlot?
    var category: EditorCategory? {
        if case .tools(let category, _) = panel { return category }
        return nil
    }
    var quickInk: Bool { panel == .ink }
    var expanded: Bool {
        get {
            if case .tools(_, let expanded) = panel { return expanded }
            return false
        }
        set {
            if let category { panel = .tools(category, expanded: newValue) }
        }
    }
    mutating func toggleInk(on slot: DeskSlot) {
        if quickInk && slot == target { close(); return }
        panel = .ink
        target = slot
    }
    mutating func show(_ category: EditorCategory, on slot: DeskSlot) {
        panel = .tools(category, expanded: false)
        target = slot
    }
    mutating func toggle(_ category: EditorCategory, on slot: DeskSlot) {
        if self.category == category && target == slot { close() } else { show(category, on: slot) }
    }
    mutating func focusChanged(to slot: DeskSlot) { if target != slot { close() } }
    mutating func close() { self = EditorTray() }
}

enum LayoutRules {
    // Eight 90 pt actions plus the divider and horizontal margins.
    static func quickTools(width: CGFloat) -> Bool { width >= 760 }
    static func useRail(width: CGFloat, height: CGFloat) -> Bool { width >= 760 && height >= 460 }

    static func trayHeight(total: CGFloat, width: CGFloat) -> CGFloat {
        let bar: CGFloat = ToolLayout(width: width, longCount: false).single ? 60 : 109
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
        let scale = cell.width * zoom / paper.width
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
            x: start.x - aligned(sheet.minX), y: start.y - aligned(sheet.minY + 3 * zoom))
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

enum Instrument: String, CaseIterable, Codable {
    case pen = "钢笔"
    case gel = "中性笔"
    case pencil = "铅笔"
    case highlight = "荧光笔"
    case eraser = "橡皮擦"
    case lasso = "套索"
    case size = "缩放笔迹"
    case select = "移对象"
    case move = "移动纸张"
    var canWrite: Bool { [.pen, .gel, .pencil, .highlight].contains(self) }
    var symbol: String {
        switch self {
        case .pen: "pencil.tip"
        case .gel: "pencil.line"
        case .pencil: "pencil"
        case .highlight: "highlighter"
        case .eraser: "eraser"
        case .lasso: "lasso"
        case .size: "rectangle.dashed"
        case .select: "cursorarrow"
        case .move: "hand.draw"
        }
    }
}

struct PenSetting: Equatable, Codable {
    var color: Int
    var width: Double
    func bounded(for mode: Instrument) -> PenSetting {
        let low: Double = mode == .eraser ? 8 : 0.5
        return PenSetting(color: min(0xFFFFFF, max(0, color)), width: width.isFinite ? min(40, max(low,width)) : 3)
    }
}

// Only the writing instruments carry ink. Selection, pan and eraser changes
// must never copy marker width/color onto a pen when returning to it.
struct PenRack: Codable, Equatable {
    private var values = [String: PenSetting]()
    private(set) var last = Instrument.pen
    private(set) var regular = Instrument.pen
    init(color: Int = 0x111111, width: Double = 3) {
        let existing = PenSetting(color: color, width: width).bounded(for: .pen)
        values[Instrument.pen.rawValue] = existing
        values[Instrument.gel.rawValue] = existing
        values[Instrument.pencil.rawValue] = PenSetting(color: existing.color, width: 4)
    }
    subscript(_ mode: Instrument) -> PenSetting {
        var fallback: PenSetting
        switch mode {
        case .highlight: fallback = PenSetting(color: 0xFFCF30, width: 16)
        case .eraser: fallback = PenSetting(color: 0, width: 12)
        default: fallback = PenSetting(color: 0x111111, width: 3)
        }
        return (values[mode.rawValue] ?? fallback).bounded(for: mode)
    }
    mutating func remember(_ mode: Instrument, color: Int, width: Double) {
        if mode.canWrite {
            last = mode
            if mode != .highlight { regular = mode }
        } else if mode != .eraser { return }
        values[mode.rawValue] = PenSetting(color: mode == .eraser ? 0 : color, width: width).bounded(for: mode)
    }
    static func widths(for mode: Instrument) -> [Double] {
        switch mode {
        case .highlight: [8, 16, 28]
        case .eraser: [8, 14, 26]
        case .pencil: [2, 4, 8]
        default: [1.5, 3, 5]
        }
    }
    static func restore(_ data: Data, color: Int, width: Double) -> PenRack {
        guard let decoded = try? JSONDecoder().decode(PenRack.self, from: data),
            decoded.last.canWrite && decoded.regular.canWrite && decoded.regular != .highlight
        else { return PenRack(color: color, width: width) }
        return decoded
    }
}

// Reserve actual hit widths before adding optional actions. This keeps the bar
// in one row on a narrow iPad pane without clipping controls on an iPhone.
struct ToolLayout {
    let width: CGFloat
    let longCount: Bool
    private var minimum: CGFloat { 650 + (longCount ? 20 : 0) }
    var single: Bool { width >= minimum }
    var split: Bool { single ? width >= minimum + 44 : width >= (longCount ? 375 : 355) }
    var redo: Bool { single ? width >= minimum + 88 : width >= 390 }
    var marker: Bool { single ? width >= minimum + 132 : width >= 440 }
    var arrows: Bool { single ? width >= minimum + 296 : width >= 560 }
    var title: Bool { single && width >= minimum + 368 }
    var titleWidth: CGFloat { min(198, max(104, width - minimum - 278)) }
}

// A single moving selection tracks the finger. Only the final cell is
// committed, so passing Focus never starts a renderer during a drag.
struct RailTrack {
    let length: CGFloat
    let count: Int
    var step: CGFloat { max(1, length / CGFloat(max(1, count))) }
    func position(_ location: CGFloat) -> CGFloat {
        min(CGFloat(max(0, count - 1)), max(0, location / step - 0.5))
    }
    func choice(_ location: CGFloat) -> Int { Int(position(location).rounded()) }
}

// Relative position in the usable area, independent of screen inches and
// orientation. A shorter dock never ends up underneath a keyboard or a note.
struct FloatingLayout {
    let size: CGSize
    let header: Bool
    var includeDraft = false
    var draftZoom: Bool { includeDraft && size.width >= 640 }
    var redo: Bool { size.width >= 372 }
    var marker: Bool { size.width >= 416 }
    var presets: Bool { size.width >= 574 }
    var extent: CGFloat { CGFloat(7 + (redo ? 1 : 0) + (marker ? 1 : 0)) * 44 + 6 + (presets ? 150 : 0) + (draftZoom ? 44 : 0) }
    var canFloat: Bool { size.width >= 320 && size.height >= (header ? 116 : 72) }
    private var xInset: CGFloat { min(14, max(0, (size.width - extent) / 2)) }
    private var yInset: CGFloat { header ? 50 : 10 }
    private var travel: CGSize {
        CGSize(width: max(0, size.width - extent - 2*xInset), height: max(0, size.height - yInset - 62))
    }
    private func valid(_ n: CGFloat) -> CGFloat { n.isFinite ? min(1, max(0, n)) : 0.5 }
    func position(_ anchor: CGPoint, drag: CGSize = .zero) -> CGPoint {
        let next = moved(anchor, by: drag)
        return CGPoint(x: xInset + extent / 2 + travel.width * next.x, y: yInset + 25 + travel.height * next.y)
    }
    func moved(_ anchor: CGPoint, by delta: CGSize) -> CGPoint {
        func move(_ start: CGFloat, _ shift: CGFloat, _ span: CGFloat) -> CGFloat {
            valid(start + (span > 1 && shift.isFinite ? shift / span : 0))
        }
        return CGPoint(x: move(anchor.x, delta.width, travel.width), y: move(anchor.y, delta.height, travel.height))
    }
}

// Only consecutive pen strokes count. Panning, undo, automatic tidy, loading
// saved drawings and idle time must never trigger immersion.
struct WritingBurst {
    private var last: TimeInterval?
    private var count = 0
    private var blockedUntil: TimeInterval = 0
    mutating func reset(until: TimeInterval = 0) {
        count = 0
        last = nil
        blockedUntil = max(blockedUntil, until)
    }
    mutating func finish(at now: TimeInterval) -> Bool {
        guard now.isFinite, now >= blockedUntil else { return false }
        if let last, now - last > 2 || now < last { count = 0 }
        last = now
        count = min(4, count + 1)
        return count == 4
    }
}

struct SavedPen: Codable, Equatable {
    let mode: Instrument
    let color: Int
    let width: Double
    static let defaults = [
        SavedPen(mode: .pen, color: 0x191D25, width: 2.5),
        SavedPen(mode: .gel, color: 0xC53840, width: 2),
        SavedPen(mode: .highlight, color: 0xFFCF30, width: 16)
    ]
    static func load(_ data: Data) -> [SavedPen] {
        guard let list = try? JSONDecoder().decode([SavedPen].self, from: data), list.count == 3,
            list.allSatisfy({ $0.mode.canWrite && (0...0xFFFFFF).contains($0.color)
                && (0.5...40).contains($0.width) })
        else { return defaults }
        return list
    }
}

@MainActor final class ImmersionPace {
    private var burst = WritingBurst()
    private var pending: Task<Void, Never>?
    func cancel() {
        pending?.cancel()
        pending = nil
    }
    func reset(pause: Bool = false) {
        cancel()
        burst.reset(until: pause ? ProcessInfo.processInfo.systemUptime + 15 : 0)
    }
    func ended(_ enter: @escaping @MainActor () -> Void) {
        cancel()
        guard burst.finish(at: ProcessInfo.processInfo.systemUptime) else { return }
        pending = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(1250)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pending = nil
            enter()
        }
    }
}

// These short strips have at most a few dozen items. Prefer fewer lines, then
// balance the whitespace so a single command isn't stranded on the last row.
struct CommandPlan {
    let frames: [CGRect]
    let size: CGSize

    init(sizes: [CGSize], available: CGFloat?) {
        let gap: CGFloat = 8
        let n = sizes.count
        let natural = sizes.reduce(CGFloat.zero) { $0 + $1.width } + CGFloat(max(0, n - 1)) * gap
        let limit = max(0, available?.isFinite == true ? (available ?? natural) : natural)
        let widths = sizes.map { min(limit, $0.width) }
        var next = Array(repeating: n, count: n + 1)
        var rows = Array(repeating: Int.max, count: n + 1)
        var cost = Array(repeating: CGFloat.infinity, count: n + 1)
        rows[n] = 0
        cost[n] = 0
        for i in sizes.indices.reversed() {
            var span: CGFloat = 0
            for j in i..<n {
                span += widths[j] + (i == j ? 0 : gap)
                if span > limit { break }
                let slack = limit - span
                let value = slack * slack + cost[j + 1]
                if rows[j + 1] + 1 < rows[i] || (rows[j + 1] + 1 == rows[i] && value < cost[i]) {
                    next[i] = j + 1
                    rows[i] = rows[j + 1] + 1
                    cost[i] = value
                }
            }
        }
        var result: [CGRect] = []
        var y: CGFloat = 0
        var i = 0
        while i < n {
            let row = i..<next[i]
            let span = widths[row].reduce(0, +) + CGFloat(row.count - 1) * gap
            let height = max(44, sizes[row].map(\.height).max() ?? 0)
            var x = (limit - span) / 2
            for j in row {
                result.append(CGRect(x: x, y: y, width: widths[j], height: height))
                x += widths[j] + gap
            }
            y += height
            i = next[i]
        }
        frames = result
        size = CGSize(width: limit, height: y)
    }
}
