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
            Text("将删除这一页的手写笔迹和文字笔记，无法撤销。教材上的批注、独立草稿和其他页面都会保留。")
        }
    }
}

// Turn the live sheet around its upper edge, without rasterizing the canvas
// or running a display link after the transition finishes.
private struct PaperTurn: ViewModifier {
    let folded: Bool
    func body(content: Content) -> some View {
        // Animate the transform itself, keeping PencilKit out of per-frame body updates.
        content
            .rotation3DEffect(.degrees(folded ? -68 : 0), axis: (x: 1, y: 0.08, z: 0),
                              anchor: .topTrailing, perspective: 0.5)
            .opacity(folded ? 0 : 1)
    }
}

extension AnyTransition {
    static var noteTurn: AnyTransition {
        .modifier(active: PaperTurn(folded: true), identity: PaperTurn(folded: false))
    }
}

struct PageNotePanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pinned = false
    @EnvironmentObject private var store: Store
    @Environment(\.palette) private var colors
    @StateObject private var link = CanvasLink()
    @State private var blank = PageMemo()
    @State private var tools: Tools
    @State private var inkWidth: Double
    @State private var closed = false
    @State private var paletteOpen = false
    @FocusState private var typing: Bool
    private enum Mode: Hashable { case text, both, ink }
    @State private var mode: Mode
    let address: PageAddress
    let close: () -> Void

    init(address: PageAddress, initialTools: Tools, hasText: Bool, hasWriting: Bool, close: @escaping () -> Void) {
        _mode = State(initialValue: hasText ? (hasWriting ? .both : .text) : .ink)
        self.address = address
        self.close = close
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
    var body: some View {
        GeometryReader { area in
            sheet(in: area.size)
        }
        .background(colors.page.ignoresSafeArea())
        .accessibilityAddTraits(.isModal)
        .onAppear {
            if !reduceMotion { pinned = true }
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

    private var pin: some View {
        Button(action: finishNote) {
            Image(systemName: "pin.fill")
                .font(.system(size: 18, weight: .medium))
                .symbolEffect(.bounce, value: pinned)
                .frame(width: 44, height: 44).contentShape(Circle())
        }.buttonStyle(WritingKey())
            .accessibilityLabel("收起本页笔记").accessibilityHint("回到原页")
            .accessibilityIdentifier("memo.close")
            .keyboardShortcut(.cancelAction)
    }

    // Hide, but never replace, the PencilKit board when the keyboard opens.
    private func sheet(in size: CGSize) -> some View {
        let wide = size.width >= 690
        let roomy = size.width >= 870
        let showText = typing || mode == .text || (wide && mode == .both)
        let showInk = !typing && mode != .text
        return VStack(spacing: 0) {
            HStack(spacing: wide ? 14 : 6) {
                if size.width >= 368 || typing {
                    Text(wide ? "第 \(pageNumber) 页笔记" : "第 \(pageNumber) 页")
                        .font(.subheadline.weight(.semibold)).lineLimit(1)
                        .minimumScaleFactor(0.7).monospacedDigit()
                    Spacer(minLength: 0)
                }
                if roomy && showInk { actions }
                if !typing {
                    switcher(wide: wide)
                    Spacer(minLength: 0)
                    deleteButton
                } else {
                    Button("完成") { typing = false }.frame(minWidth: 44, minHeight: 44)
                }
                pin
            }.padding(.horizontal, wide ? 18 : 9).padding(.vertical, 5)
            if !roomy && showInk && size.height >= 192 { actions.padding(.bottom, 6) }
            SaveWarning(feedback: store.saveFeedback) { store.flush() }
            HStack(spacing: 0) {
                typingArea
                    .frame(width: showText ? (showInk ? min(390, size.width * 0.31) : nil) : 0)
                    .clipped().opacity(showText ? 1 : 0)
                    .allowsHitTesting(showText).accessibilityHidden(!showText)
                if showInk && showText { Divider() }
                drawing
                    .background(Color.white).readingTint()
                    .frame(width: showInk ? nil : 0, height: showInk ? nil : 0)
                    .clipped().opacity(showInk ? 1 : 0)
                    .allowsHitTesting(showInk).accessibilityHidden(!showInk)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.bar)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .background {
                RoundedRectangle(cornerRadius: 6).fill(colors.bar)
                    .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
            }
            .padding([.horizontal, .bottom], wide ? 14 : 6)
        }.frame(width: size.width, height: size.height, alignment: .top)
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
    private var typingArea: some View {
        TextEditor(text: text)
            .scrollContentBackground(.hidden)
            .focused($typing)
            .font(.body)
            .overlay(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text("点这里打字").foregroundStyle(.secondary)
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
            }.frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(active ? colors.keyInk : colors.symbol(icon))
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
        }.frame(maxWidth: 314).writingCluster()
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
