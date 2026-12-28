import PencilKit
import SwiftUI
import UIKit

extension Store {
    func memo(at address: PageAddress) -> PageMemo? {
        guard let book = library.books.first(where: { $0.id == address.bookID }),
            let index = address.resolve(in: book)
        else { return nil }
        return book.pages[index].memo
    }
    // A page does not acquire a note until the first keystroke or pen mark.
    private func ensureMemo(_ id: UUID, at address: PageAddress) -> (Int, Int)? {
        guard let i = library.books.firstIndex(where: { $0.id == address.bookID }),
            let j = address.resolve(in: library.books[i])
        else { return nil }
        if let existing = library.books[i].pages[j].memo {
            guard existing.id == id else { return nil }
        } else {
            library.books[i].pages[j].memo = PageMemo(id: id)
        }
        return (i, j)
    }
    func saveMemoText(_ text: String, id: UUID, at address: PageAddress) {
        guard text != (memo(at: address)?.text ?? ""), let (i, j) = ensureMemo(id, at: address) else { return }
        library.books[i].pages[j].memo?.text = text
    }
    func stageMemo(_ ink: PKDrawing, id: UUID, at address: PageAddress) {
        guard !ink.strokes.isEmpty || memo(at: address)?.id == id else { return }
        guard ensureMemo(id, at: address) != nil else { return }
        stage(ink, at: InkAddress(page: address, note: id))
    }
}

// The request is bound to the original book, page AND memo. A delayed
// confirmation can never consume a replacement note after paging.
struct DeletePageNote: View {
    @EnvironmentObject private var store: Store
    let address: PageAddress
    var fullTitle = false
    var pause: () -> Void = {}
    var finish: (Bool) -> Void = { _ in }
    @State private var request: InkAddress?

    var body: some View {
        Button(role: .destructive) {
            if let note = store.memo(at: address) {
                request = InkAddress(page: address, note: note.id)
            }
        } label: {
            Label(fullTitle ? "删除本页笔记" : "删除", systemImage: "trash")
                .font(.footnote.weight(.medium)).foregroundStyle(.red)
                .lineLimit(1).minimumScaleFactor(0.8).fixedSize(horizontal: true, vertical: false)
                .frame(minWidth: 52, minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("删除本页笔记")
        .accessibilityIdentifier("memo.delete")
        .disabled(store.memo(at: address) == nil)
        .alert("删除第 \(address.index + 1) 页的笔记？",
               isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } }),
               presenting: request) { original in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                guard original.page.id == address.id, original.page.bookID == address.bookID,
                    let id = original.note, store.memo(at: original.page)?.id == id else { return }
                pause()
                finish(store.removeMemo(id, at: original.page))
            }
        } message: { _ in
            Text("将删除这一页的接纸、手写笔迹和文字笔记，无法撤销。教材上的批注、独立草稿和其他页面都会保留。")
        }
    }
}

struct PageNotePanel: View {
    @Environment(\.taoStyle) private var style
    @EnvironmentObject private var store: Store
    @Environment(\.palette) private var colors
    @StateObject private var link = CanvasLink()
    @State private var blank = PageMemo()
    @State private var tools: Tools
    @State private var inkWidth: Double
    @State private var closed = false
    @State private var paletteOpen = false
    @AppStorage("memo.left") private var left = false
    @FocusState private var typing: Bool
    let address: PageAddress
    let available: CGSize
    let totalHeight: CGFloat
    @Binding var space: NoteSpace
    @Binding var savedFraction: Double
    let close: () -> Void
    let attach: (() -> Void)?

    init(
        address: PageAddress, initialTools: Tools, available: CGSize, totalHeight: CGFloat,
        space: Binding<NoteSpace>, savedFraction: Binding<Double>, startText: Bool, attach: (() -> Void)?,
        close: @escaping () -> Void
    ) {
        self.totalHeight = totalHeight
        self._space = space
        self._savedFraction = savedFraction
        self.address = address
        self.available = available
        self.close = close
        self.attach = attach
        self._mode = State(initialValue: startText ? .text : .both)
        var chosen = initialTools
        if !chosen.mode.canWrite || chosen.mode == .highlight {
            chosen.mode = .pen
            chosen.width = 3
        }
        self._tools = State(initialValue: chosen)
        self._inkWidth = State(initialValue: chosen.width)
    }
    private var note: PageMemo { store.memo(at: address) ?? blank }
    private var hasInk: Bool {
        if let pending = store.pendingInk(note.id) { return !pending.strokes.isEmpty }
        return note.ink != nil
    }
    private var text: Binding<String> {
        let id = note.id
        return Binding(
            get: { store.memo(at: address)?.text ?? "" },
            set: { new in
                if !closed { store.saveMemoText(new, id: id, at: address) }
            })
    }
    private var pageNumber: Int {
        guard let book = store.book(address.bookID)?.wrappedValue else { return address.index + 1 }
        return (address.resolve(in: book) ?? address.index) + 1
    }
    private var panelWidth: CGFloat {
        space.full
            ? max(1, available.width - 20)
            : min(max(1, available.width - 20), max(340, min(428, available.width * 0.37)))
    }
    private var panelHeight: CGFloat {
        space.full ? max(1, available.height - 20) : min(max(1, available.height - 20), panelWidth * 1.24 + 174)
    }
    var body: some View {
        Group {
            if style == .simple { dockedPanel } else { classicPanel }
        }
        .onDisappear { store.flush() }
        .sheet(isPresented: $paletteOpen) {
            PenPanel(
                tools: $tools,
                apply: { color in
                    if !tools.mode.canWrite { select(.pen) }
                    tools.color = color
                    link.board?.installInk(tools)
                }, finish: { paletteOpen = false })
        }
    }
    private var classicPanel: some View {
        VStack(spacing: 0) {
            titleBar
            Divider()
            if panelHeight > 165 || typing {
                typingArea.frame(height: typing ? max(42, panelHeight - 50) : min(104, panelHeight * 0.2))
                Divider()
            }
            if !typing { actions }
            // Preserve the canvas and its private undo history while using the keyboard.
            drawing
                .background(Color.white)
                .readingTint()
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding([.horizontal, .bottom], 8)
                .frame(height: typing ? 0 : nil)
                .opacity(typing ? 0 : 1)
                .allowsHitTesting(!typing)
                .accessibilityHidden(typing)
        }
        .frame(width: panelWidth, height: panelHeight, alignment: .top)
        .background(colors.bar, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20).stroke(colors.ink.opacity(0.18), lineWidth: 0.75).allowsHitTesting(
                false)
        )
        .shadow(color: .black.opacity(0.14), radius: 16, y: 6)
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: left ? .topLeading : .topTrailing)
    }

    private enum Mode: String, Hashable { case text, both, ink }
    @State private var mode: Mode = .both
    private var expandButton: some View {
        Button {
            typing = false
            space.full.toggle()
        } label: {
            VStack(spacing: 2) {
                Image(
                    systemName: space.full
                        ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
                )
                .font(.system(size: 15, weight: .medium))
                Text(space.full ? "还原" : "全屏").font(.system(size: 10, weight: .medium))
            }.frame(width: 44, height: 44).contentShape(Rectangle())
        }.accessibilityLabel(space.full ? "还原笔记大小" : "全屏笔记")
    }
    private func nudge(_ delta: CGFloat) {
        guard totalHeight > 0 else { return }
        savedFraction = Double(
            NoteSpace.changed(
                start: available.height / totalHeight,
                translation: delta, available: totalHeight))
    }

    private var resizeHandle: some View {
        HStack(spacing: 0) {
            if let attach {
                Button {
                    typing = false
                    link.board?.cancelCleanup()
                    store.flush()
                    if store.lastSaveOK {
                        closed = true
                        attach()
                    }
                } label: {
                    Label("接纸", systemImage: "rectangle.split.2x1")
                        .font(.footnote.weight(.medium)).frame(width: 76, height: 44)
                }.accessibilityHint("把这份笔记接在教材旁边")
            }
            NoteGrip(height: available.height, total: totalHeight, space: $space, fraction: $savedFraction)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay {
                    Capsule().fill(colors.ink.opacity(space.dragFraction == nil ? 0.3 : 0.72))
                        .frame(width: 60, height: 6).allowsHitTesting(false)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("调整笔记高度，双击恢复默认")
                .accessibilityValue("\(Int(available.height * 100 / max(1,totalHeight)))%")
                .accessibilityAdjustableAction { step in nudge(step == .increment ? -64 : 64) }
                .accessibilityAction { savedFraction = 0.45 }
            Button {
                nudge(-72)
            } label: {
                Image(systemName: "chevron.up").frame(width: 44, height: 44)
            }.accessibilityLabel("加高笔记")
            Button {
                nudge(72)
            } label: {
                Image(systemName: "chevron.down").frame(width: 44, height: 44)
            }.accessibilityLabel("缩小笔记")
        }.buttonStyle(.plain).foregroundStyle(colors.icon).frame(height: 44)
    }
    private func switcher(wide: Bool) -> some View {
        let selection = Binding<Mode>(
            get: { !wide && mode == .both ? .ink : mode },
            set: { mode = $0 })
        return Picker("记录方式", selection: selection) {
            Text(mode == .text && hasInk ? "手写 •" : "手写").tag(Mode.ink)
            if wide { Text("并排").tag(Mode.both) }
            Text(selection.wrappedValue == .ink && !note.text.isEmpty ? "文字 •" : "文字").tag(Mode.text)
        }.pickerStyle(.segmented).frame(maxWidth: wide ? 184 : 126)
    }

    // Keep the same PKCanvasView and TextEditor mounted while changing display modes,
    // opening the keyboard, dragging the top edge or expanding to full screen.
    private var dockedPanel: some View {
        let wide = available.width >= 690
        let roomy = available.width >= 838
        let showText = typing || mode == .text || (wide && mode == .both)
        let showInk = !typing && mode != .text
        let handle = !space.full && !typing && available.height > 148
        return VStack(spacing: 0) {
            Divider()
            if handle { resizeHandle }
            HStack(spacing: wide ? 8 : 1) {
                if available.width >= 364 || typing {
                    Text(wide ? "第 \(pageNumber) 页笔记" : "第 \(pageNumber) 页")
                    .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.64)
                    .monospacedDigit()
                }
                Spacer(minLength: 0)
                if !typing { switcher(wide: wide) }
                if roomy && showInk {
                    Spacer(minLength: 0)
                    actions.frame(maxWidth: 342)
                }
                Spacer(minLength: 0)
                if typing {
                    Button("完成") { typing = false }.frame(minWidth: 44, minHeight: 44)
                } else {
                    deleteButton
                    expandButton
                }
                Button("收起") { finishNote() }
                    .font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
            }.buttonStyle(.plain).padding(.horizontal, wide ? 14 : 7)
            if !roomy && showInk && available.height >= 193 { actions }
            if !wide && showInk && available.height >= 282 && !note.text.isEmpty {
                Button {
                    mode = .text
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "text.alignleft")
                        Text(note.summary).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                    }.font(.footnote).foregroundStyle(colors.ink.opacity(0.75))
                        .padding(.horizontal, 14).frame(minHeight: 42).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("查看文字笔记")
            }
            HStack(spacing: 0) {
                typingArea
                    .frame(width: showText ? (showInk ? min(390, available.width * 0.31) : nil) : 0)
                    .clipped().opacity(showText ? 1 : 0)
                    .allowsHitTesting(showText).accessibilityHidden(!showText)
                if showInk && showText { Divider() }
                drawing
                    .background(Color.white).readingTint()
                    .clipShape(RoundedRectangle(cornerRadius: 9))
                    .padding([.horizontal, .bottom], 6)
                    .frame(width: showInk ? nil : 0, height: showInk ? nil : 0)
                    .opacity(showInk ? 1 : 0).allowsHitTesting(showInk).accessibilityHidden(!showInk)
            }
        }
        .frame(width: available.width, height: available.height, alignment: .top)
        .background(colors.bar).clipped().zIndex(3)
        .onAppear {
            if !wide && !note.text.isEmpty && !hasInk { mode = .text }
        }
        .accessibilityIdentifier("memo.docked")
    }
    private func finishNote() {
        typing = false
        link.board?.cancelCleanup()
        store.flush()
        if store.lastSaveOK {
            closed = true
            close()
        }
    }
    private var deleteButton: some View {
        DeletePageNote(address: address, pause: {
            link.board?.cancelCleanup()
            closed = true
        }, finish: { ok in
            if ok { close() } else { closed = false }
        })
    }
    private var titleBar: some View {
        HStack(spacing: 4) {
            if available.width > 535 && !space.full {
                Button {
                    left.toggle()
                } label: {
                    Image(systemName: left ? "arrow.right.to.line" : "arrow.left.to.line").frame(
                        width: 40, height: 44)
                }.accessibilityLabel(left ? "把笔记移到右边" : "把笔记移到左边")
            }
            Text("第 \(pageNumber) 页 · 笔记").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.76)
            Spacer(minLength: 2)
            if typing {
                Button("完成") { typing = false }.frame(minHeight: 44)
            } else {
                expandButton
                deleteButton
            }
            Button("收起") { finishNote() }.font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
        }.buttonStyle(.plain).padding(.horizontal, 12)
    }
    private var typingArea: some View {
        TextEditor(text: text)
            .scrollContentBackground(.hidden)
            .focused($typing)
            .font(.body)
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(style == .simple ? "点这里打字" : "点这里打字，下方可以手写").foregroundStyle(.secondary)
                        .padding(.top, 8).padding(.leading, 5).allowsHitTesting(false)
                }
            }.padding(.horizontal, 10).padding(.vertical, 2)
            .accessibilityLabel("第 \(pageNumber) 页的文字笔记")
    }
    private func select(_ mode: Instrument) {
        if tools.mode.canWrite { inkWidth = tools.width }
        tools.mode = mode
        tools.width = mode == .eraser ? 14 : inkWidth
    }
    private func item(_ title: String, _ icon: String, active: Bool = false, _ perform: @escaping () -> Void)
        -> some View
    {
        Button(action: perform) {
            VStack(spacing: 1) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium)).frame(height: 19)
                Text(title).font(.system(size: 10))
            }.frame(maxWidth: .infinity, minHeight: 42)
                .foregroundStyle(active ? colors.contrast : colors.symbol(icon))
                .contentShape(Rectangle())
        }.buttonStyle(WritingKey(selected: active)).accessibilityAddTraits(active ? .isSelected : [])
    }
    private var actions: some View {
        HStack(spacing: 3) {
            item("手写", "pencil.tip", active: tools.mode.canWrite) { select(.pen) }
            item("笔色", "paintpalette") {
                if !tools.mode.canWrite { select(.pen) }
                paletteOpen = true
            }
            item("橡皮", "eraser", active: tools.mode == .eraser) { select(.eraser) }
            item("移动", "hand.draw", active: tools.mode == .move) {
                if tools.mode == .move { link.board?.fitPaper() } else { select(.move) }
            }
            item("撤销", "arrow.uturn.backward") { link.board?.undoInk() }
            item("重做", "arrow.uturn.forward") { link.board?.undoInk(redo: true) }
        }.padding(.horizontal, 8).padding(.vertical, 4).buttonStyle(.plain)
    }
    private var drawing: some View {
        let value = note
        return CanvasHost(
            index: 0, count: 1, turn: { _ in }, page: value.sheet, files: [], tools: tools, link: link,
            trackPet: false,
            saved: { ink in if !closed { store.stageMemo(ink, id: value.id, at: address) } },
            update: { _ in }, open: { _, _ in }, edit: { _ in },
            failure: { store.error = $0.localizedDescription },
            pending: store.pendingInk(value.id), revealNote: true)
    }
}

// UIKit owns this hit target for the entire drag, even as the sheet moves.
// Gesture translation is independent of the changing height of its parent.
private struct NoteGrip: UIViewRepresentable {
    let height: CGFloat
    let total: CGFloat
    @Binding var space: NoteSpace
    @Binding var fraction: Double
    func makeCoordinator() -> Handler { Handler(self) }
    func makeUIView(context: Context) -> UIView {
        let surface = UIView()
        surface.backgroundColor = .clear
        surface.accessibilityIdentifier = "memo.grip"
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Handler.pan(_:)))
        pan.maximumNumberOfTouches = 1
        surface.addGestureRecognizer(pan)
        let reset = UITapGestureRecognizer(target: context.coordinator, action: #selector(Handler.reset))
        reset.numberOfTapsRequired = 2
        surface.addGestureRecognizer(reset)
        return surface
    }
    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.input = self }
    @MainActor final class Handler: NSObject {
        var input: NoteGrip
        private var origin: CGFloat?
        private var span: CGFloat = 1
        init(_ input: NoteGrip) { self.input = input }
        @objc func reset() {
            origin = nil
            input.space.dragFraction = nil
            input.fraction = 0.45
        }
        @objc func pan(_ sender: UIPanGestureRecognizer) {
            if sender.state == .began {
                span = max(1, input.total)
                origin = input.height / span
            }
            guard let origin else { return }
            let y = sender.translation(in: sender.view).y
            let value = NoteSpace.changed(start: origin, translation: y, available: span)
            switch sender.state {
            case .began, .changed: input.space.dragFraction = value
            case .ended, .cancelled, .failed:
                if sender.state == .ended { input.fraction = Double(value) }
                input.space.dragFraction = nil
                self.origin = nil
            default: break
            }
        }
    }
}
