import SwiftUI
import UIKit

struct DraftRequest: Identifiable {
    let slot: DeskSlot
    let beside: Bool
    var left: Bool?
    let id = UUID()
}

// Selecting a title attaches its ID. The picker never writes a detached copy
// of the pages back into the store.
struct DraftPicker: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.palette) private var colors
    let source: Book
    let request: DraftRequest
    let current: UUID?
    let excluded: UUID?
    let attach: (Book, Bool, Bool) -> Void
    @State private var query = ""
    @State private var create: Book?
    @State private var newDraft: Book?
    @State private var left: Bool
    let stacked: Bool
    init(
        source: Book, request: DraftRequest, desk: Workspace, stacked: Bool,
        attach: @escaping (Book, Bool, Bool) -> Void
    ) {
        self.source = source
        self.request = request
        self.current = desk.id(request.slot)
        self.excluded = desk.id(request.slot.other)
        self._left = State(initialValue: request.left ?? (desk.left == request.slot))
        self.attach = attach
        self.stacked = stacked
    }
    var choices: [Book] {
        store.library.books.filter {
            $0.draft && !$0.archived && $0.id != source.id && $0.id != excluded
                && $0.matches(query)
        }
    }
    private var proposed: Book {
        let title = source.name.replacingOccurrences(of: " · 批注", with: "") + " · 演算"
        let names = Set(store.library.books.map(\.name))
        var next = title
        var i = 2
        while names.contains(next) {
            next = title + " \(i)"
            i += 1
        }
        return Book(name: next, subject: source.subject)
    }
    var body: some View {
        NavigationStack {
            List {
                if !request.beside {
                    Section {
                        Picker("位置", selection: $left) {
                            Text(stacked ? "草稿在上" : "草稿在左").tag(true)
                            Text(stacked ? "草稿在下" : "草稿在右").tag(false)
                        }.pickerStyle(.segmented)
                    }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                Section {
                    Button {
                        attach(proposed, true, left)
                    } label: {
                        Label("新建草稿并打开", systemImage: "plus.circle.fill").font(.body.weight(.medium))
                    }
                    Button {
                        create = proposed
                    } label: {
                        Label("选择纸张和尺寸", systemImage: "doc.badge.plus")
                    }
                }
                Section {
                    if choices.isEmpty {
                        Text(query.isEmpty ? "暂无其他草稿" : "没有找到这份草稿").foregroundStyle(.secondary)
                    }
                    ForEach(choices) { value in
                        Button {
                            attach(value, false, left)
                        } label: {
                            HStack(spacing: 12) {
                                SheetPreview(sheet: value.pages[value.current], height: 53)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(value.name).font(.body.weight(.medium)).lineLimit(2)
                                    Text(
                                        "\(value.pages[value.current].paper.pattern.rawValue) · 第 \(value.current+1) / \(value.pages.count) 页"
                                    )
                                    .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if current == value.id { Image(systemName: "checkmark") }
                            }.contentShape(Rectangle())
                        }
                    }
                } header: {
                    Text("书桌上的草稿纸")
                } footer: {
                    Text("这里和书桌打开的是同一份草稿。收起或更换不会删除原稿。")
                }
            }
            .buttonStyle(.plain).navigationTitle(request.beside ? "再开一份草稿" : "选择草稿")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "查找书桌上的草稿")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .sheet(
                item: $create,
                onDismiss: {
                    if let newDraft { attach(newDraft, true, left) }
                }
            ) { item in
                BookForm(book: item) { result in newDraft = result }
            }
        }.themed(colors)
    }
}
extension Book {
    var paperSymbol: String {
        let page = pages[current].paper
        if page.school != nil { return "building.columns" }
        switch page.pattern {
        case .grid, .cross: return "square.grid.3x3"
        case .dots, .ruledDots: return "circle.grid.3x3"
        case .blank: return "doc"
        default: return "doc.text"
        }
    }
}

struct DeskDivider: View {
    let geometry: DeskGeometry
    let slot: DeskSlot
    let changed: (Workspace, Bool) -> Void
    @State private var origin: DeskGeometry?
    @Environment(\.palette) private var colors
    var body: some View {
        let upright = !geometry.stacked
        ZStack {
            colors.page
            Capsule().fill(colors.ink.opacity(origin == nil ? 0.34 : 0.84))
                .frame(width: upright ? 5 : 54, height: upright ? 54 : 5)
        }.contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .global).onChanged { value in
                    let start = origin ?? geometry
                    if origin == nil { origin = start }
                    let movement = upright ? value.translation.width : value.translation.height
                    changed(start.dragged(slot, translation: movement), false)
                }.onEnded { value in
                    let movement = upright ? value.translation.width : value.translation.height
                    changed((origin ?? geometry).dragged(slot, translation: movement), true)
                    origin = nil
                }
            )
            .overlay {
                if origin != nil {
                    Text("\(Int((geometry.fraction(slot) * 100).rounded()))%")
                        .font(.footnote.monospacedDigit().bold()).fixedSize()
                        .padding(.horizontal, 11).padding(.vertical, 6)
                        .foregroundStyle(colors.contrast).background(colors.accent, in: Capsule())
                        .offset(x: upright ? 0 : 67, y: upright ? -54 : 0)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onTapGesture(count: 2) {
                var result = geometry.layout
                result.resetWidths(dual: geometry.double)
                changed(result, true)
            }
            .accessibilityLabel("调整草稿大小，双击等分")
            .accessibilityValue("草稿占 \(Int(geometry.fraction(slot)*100))%")
            .accessibilityAdjustableAction { step in
                let direction: CGFloat = geometry.layout.left == slot ? 1 : -1
                changed(geometry.dragged(slot, translation: direction * (step == .increment ? 28 : -28)), true)
            }
    }
}

extension View {
    func placed(in frame: CGRect) -> some View {
        self.frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
    }
}

extension Editor {
    func linkFor(_ slot: DeskSlot) -> CanvasLink {
        switch slot {
        case .main: link
        case .first: firstLink
        case .second: secondLink
        }
    }
    func bindingFor(_ slot: DeskSlot) -> Binding<Book>? {
        guard slot != .main else { return $book }
        guard let id = desk.id(slot) else { return nil }
        return store.book(id)
    }
    var active: DeskSlot { desk.visible(focus, wide: allowsTwo) ? focus : .main }
    var activeLink: CanvasLink { linkFor(active) }
    var activeBook: Binding<Book> { bindingFor(active) ?? $book }
    var activeLeaf: Leaf {
        let target = activeBook.wrappedValue
        return target.pages[target.current]
    }
    func isolate(_ slot: DeskSlot) {
        guard desk.open, desk.visible(slot, wide: allowsTwo) else { return }
        tray.close()
        recordPositions()
        activate(slot)
        solo = solo == slot ? nil : slot
    }
    func activate(_ slot: DeskSlot) {
        guard desk.visible(slot, wide: allowsTwo), focus != slot else { return }
        if let solo, solo != slot { self.solo = nil }
        let previous = linkFor(focus)
        previous.board?.finishText()
        if previous.selected != nil { previous.selected = nil }
        if slot != .main && desk.both && desk.primary != slot {
            desk.preferSecond = slot == .second
            book.remember(desk)
        }
        focus = slot
    }
    func recordPositions() {
        for slot in DeskSlot.allCases {
            let board = linkFor(slot).board
            board?.finishText()
            board?.flow?.remember()
        }
    }
    func arrange(_ new: Workspace, focus target: DeskSlot) {
        solo = nil
        tray.close()
        recordPositions()
        book.remember(new)
        desk = new
        activate(new.visible(target, wide: allowsTwo) ? target : .main)
    }
    func chooseDraft(_ slot: DeskSlot, beside: Bool, left: Bool? = nil) {
        tray.close()
        recordPositions()
        draftRequest = DraftRequest(slot: slot, beside: beside, left: left)
    }
    func attachDraft(_ draft: Book, new: Bool, left: Bool, request: DraftRequest) {
        guard draft.draft, draft.id != book.id else { return }
        if new {
            guard store.book(draft.id) == nil else { return }
            store.library.books.insert(draft, at: 0)
        } else if store.book(draft.id) == nil {
            return
        }
        var next = desk
        if request.beside && !next.open {
            next.reveal(request.slot.other, beside: false)
        }
        next.put(request.slot, onLeft: left)
        next.attach(draft.id, to: request.slot, beside: request.beside)
        library = false
        linkFor(request.slot).selected = nil
        arrange(next, focus: request.slot)
        draftRequest = nil
    }
    func openSide(_ slot: DeskSlot, beside: Bool, left: Bool? = nil) {
        guard let id = desk.id(slot), store.book(id) != nil else {
            chooseDraft(slot, beside: beside, left: left)
            return
        }
        var next = desk
        if let left { next.put(slot, onLeft: left) }
        next.reveal(slot, beside: beside)
        library = false
        arrange(next, focus: slot)
    }
    func expandOther() {
        let other = desk.primary.other
        if desk.both { return }
        openSide(other, beside: true)
    }
    func hide(_ slot: DeskSlot? = nil) {
        var next = desk
        if let slot, allowsTwo { next.hide(slot) } else { next.hideAll() }
        arrange(next, focus: active == slot || !next.open ? .main : active)
    }
    func swap() {
        var next = desk
        next.firstOnLeft.toggle()
        arrange(next, focus: active)
    }
    func openSingle(left: Bool) {
        let slot = active == .main ? desk.primary : active
        openSide(slot, beside: false, left: left)
    }
    func showDraft() {
        tray.close()
        if desk.open {
            hide()
        } else if desk.id(desk.primary) == nil {
            chooseDraft(desk.primary, beside: false)
        } else {
            var next = desk
            next.restore()
            library = false
            arrange(next, focus: next.primary)
        }
    }
    func setWidths(_ next: Workspace, end: Bool) {
        solo = nil
        desk = next
        if end {
            tray.close()
            book.remember(next)
        }
    }
    @ViewBuilder var layoutCommands: some View {
        let simple = style == .simple
        let main = book.source == nil ? "正文" : "资料"
        let start = stacked ? "在上" : "在左"
        let end = stacked ? "在下" : "在右"
        let near = main + start + " · 草稿" + end
        let far = main + end + " · 草稿" + start
        Button(simple ? "只看" + main : "居中 · 收起草稿", systemImage: "rectangle") { hide() }.disabled(!desk.open)
        Button(
            simple ? main + start : near,
            systemImage: stacked ? "rectangle.tophalf.filled" : "rectangle.lefthalf.filled"
        ) {
            openSingle(left: false)
        }.accessibilityLabel(near)
        Button(
            simple ? main + end : far,
            systemImage: stacked ? "rectangle.bottomhalf.filled" : "rectangle.righthalf.filled"
        ) {
            openSingle(left: true)
        }.accessibilityLabel(far)
        if desk.open {
            Button(
                stacked ? "上下互换" : "左右互换", systemImage: stacked ? "arrow.up.arrow.down" : "arrow.left.arrow.right"
            ) { swap() }
            Button("等分空间", systemImage: "square.split.2x1") {
                var next = desk
                next.resetWidths(dual: allowsTwo && next.both)
                setWidths(next, end: true)
            }
            if allowsTwo && !desk.both {
                Button(simple ? "两侧草稿" : "另一侧也开草稿", systemImage: "rectangle.split.3x1") { expandOther() }
            }
            if !allowsTwo && desk.id(desk.primary.other) != nil {
                Button(simple ? "切换草稿" : "切换到另一份草稿", systemImage: "arrow.triangle.2.circlepath") {
                    openSide(desk.primary.other, beside: false)
                }
            }
        }
        Button(
            simple ? (desk.id(desk.primary) == nil ? "选择草稿" : "更换草稿") : "从书桌选择或新建", systemImage: "doc.badge.plus"
        ) {
            let target = active == .main ? desk.primary : active
            chooseDraft(target, beside: desk.both && allowsTwo)
        }.accessibilityHint("从书桌选择已有草稿，或新建一张")
    }
}
