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
    mutating func focusChanged(to slot: DeskSlot) {
        if target != slot { close() }
    }
    mutating func close() { self = EditorTray() }
}

enum LayoutRules {
    static func useRail(width: CGFloat, height: CGFloat) -> Bool {
        width >= 760 && height >= 460
    }

    static func trayHeight(total: CGFloat, width: CGFloat) -> CGFloat {
        let bar: CGFloat = width >= 820 ? 54 : 100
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

    // Keyboard and split-view resizing should leave a usable document above the memo.
    static func noteHeight(available: CGFloat) -> CGFloat {
        guard available > 0 else { return 0 }
        return min(314, max(174, available * 0.38), available * 0.68)
    }
}
