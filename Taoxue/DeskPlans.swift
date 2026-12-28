import SwiftUI

/// The filled panel always means the book. The ruled panels are independent
/// scratch notebooks. The same control turns vertically in a narrow window.
private struct DeskPlan: View {
    @Environment(\.palette) private var colors
    let title: String
    let order: [Bool]
    let selected: Bool
    let stacked: Bool
    let compact: Bool
    let choose: () -> Void

    var body: some View {
        let panels = stacked ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        let button = compact ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 9))
        let base = selected ? colors.contrast : colors.accent
        Button(action: choose) {
            button {
                panels {
                    ForEach(order.indices, id: \.self) { i in
                        let main = order[i]
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(
                            base.opacity(main ? 0.94 : 0.1)
                        ).overlay {
                            if !main {
                                RoundedRectangle(cornerRadius: 2.5).strokeBorder(
                                    base.opacity(0.68), lineWidth: 1)
                            }
                            VStack(spacing: 2) {
                                ForEach(0..<(stacked && order.count > 1 ? 1 : 3), id: \.self) { _ in
                                    Capsule().frame(height: 1)
                                }
                            }.padding(.horizontal, 3).foregroundStyle(
                                main ? (selected ? colors.accent : colors.contrast) : base.opacity(0.65))
                        }
                    }
                }.frame(width: stacked ? 32 : 45, height: 24).accessibilityHidden(true)
                Text(title).font((compact ? Font.caption : .subheadline).weight(.semibold)).lineLimit(1)
                    .minimumScaleFactor(0.76).foregroundStyle(selected ? colors.contrast : colors.ink)
            }.frame(maxWidth: .infinity, minHeight: compact ? 58 : 48).surfaceFinish(
                radius: 24, selected: selected, interactive: true
            ).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension Editor {
    func splitChoices(width: CGFloat) -> some View {
        let main = book.source == nil ? "正文" : "资料"
        let three = desk.both && allowsTwo
        let left = desk.left == desk.primary
        let compact = width < 522
        let row = width >= 960
        let layout = row ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 7))
        return layout {
            HStack(spacing: 6) {
                DeskPlan(
                    title: "只看" + main, order: [true], selected: !desk.open, stacked: stacked,
                    compact: compact
                ) { if desk.open { hide() } else { tray.close() } }
                DeskPlan(
                    title: main + (stacked ? "在上" : "在左"), order: [true, false],
                    selected: desk.open && !three && !left, stacked: stacked, compact: compact
                ) { openSingle(left: false) }
                DeskPlan(
                    title: main + (stacked ? "在下" : "在右"), order: [false, true],
                    selected: desk.open && !three && left, stacked: stacked, compact: compact
                ) { openSingle(left: true) }
                if allowsTwo && desk.id(desk.primary) != nil {
                    DeskPlan(
                        title: "两侧草稿", order: [false, true, false], selected: three, stacked: false,
                        compact: false
                    ) {
                        if three {
                            tray.close()
                        } else if desk.open {
                            expandOther()
                        } else if desk.first != nil && desk.second != nil {
                            var both = desk
                            both.reveal(.first, beside: false)
                            both.reveal(.second, beside: true)
                            library = false
                            arrange(both, focus: .main)
                        } else {
                            chooseDraft(desk.primary.other, beside: true)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                if desk.open {
                    Button(
                        stacked ? "上下互换" : "左右互换",
                        systemImage: stacked ? "arrow.up.arrow.down" : "arrow.left.arrow.right"
                    ) { swap() }
                    Button("等分", systemImage: stacked ? "square.split.1x2" : "square.split.2x1") {
                        var next = desk
                        next.resetWidths(dual: three)
                        setWidths(next, end: true)
                    }
                    if !allowsTwo && desk.id(desk.primary.other) != nil {
                        Button("切换", systemImage: "arrow.triangle.2.circlepath") {
                            openSide(desk.primary.other, beside: false)
                        }.accessibilityLabel("切换另一张草稿")
                    }
                }
                Button(
                    desk.id(desk.primary) == nil ? "选择草稿" : (compact ? "换草稿" : "更换草稿"),
                    systemImage: "doc.badge.plus"
                ) {
                    let target = active == .main ? desk.primary : active
                    chooseDraft(target, beside: three)
                }.accessibilityHint("从书桌选择已有草稿，或新建一张")
            }.buttonStyle(InlineButton())
                .frame(width: row ? (desk.open ? 335 : 120) : nil)
        }.frame(maxWidth: row ? 1000 : 660)
    }
}
