import PencilKit
import SwiftUI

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
    @discardableResult
    func removeMemo(_ id: UUID, at address: PageAddress) -> Bool {
        flush()
        guard lastSaveOK, let (i, j) = InkAddress(page: address, note: id).resolve(library) else { return false }
        library.books[i].pages[j].memo = nil
        flush()
        return lastSaveOK
    }
}

struct PageNotePanel: View {
    @Environment(\.taoStyle) private var style
    @State private var writingText = false
    @EnvironmentObject private var store: Store
    @Environment(\.palette) private var colors
    @StateObject private var link = CanvasLink()
    @State private var blank = PageMemo()
    @State private var tools: Tools
    @State private var inkWidth: Double
    @State private var deleting = false
    @State private var closed = false
    @State private var paletteOpen = false
    @AppStorage("memo.left") private var left = false
    @FocusState private var typing: Bool
    let address: PageAddress
    let available: CGSize
    let close: () -> Void

    init(address: PageAddress, initialTools: Tools, available: CGSize, close: @escaping () -> Void) {
        self.address = address
        self.available = available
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
    private var panelWidth: CGFloat {
        min(max(1, available.width - 20), max(340, min(428, available.width * 0.37)))
    }
    private var panelHeight: CGFloat { min(max(1, available.height - 20), panelWidth * 1.24 + 174) }
    var body: some View {
        Group {
            if style == .simple { dockedPanel } else { classicPanel }
        }
        .onDisappear { store.flush() }
        .alert("删除第 \(pageNumber) 页的笔记？", isPresented: $deleting) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) {
                link.board?.cancelCleanup()
                closed = true
                if store.removeMemo(note.id, at: address) { close() } else { closed = false }
            }
        } message: {
            Text("只删除这里的文字和手写笔记。教材批注和草稿都会保留。")
        }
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

    // In compact widths switch between text and ink. Keep the same board alive so switching
    // keyboards, rotating or collecting a thought does not reset its stroke undo stack.
    private var dockedPanel: some View {
        let wide = available.width >= 690
        let compact = !wide || typing
        let showText = wide || writingText || typing
        let showInk = !typing && (wide || !writingText)
        let barInTitle = wide && !typing
        return VStack(spacing: 0) {
            Divider()
            HStack(spacing: 6) {
                Text("第 \(pageNumber) 页").font(.subheadline.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
                if !compact { Text("笔记").font(.subheadline).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                if barInTitle {
                    actions.frame(maxWidth: 366)
                } else if !wide && !typing {
                    Picker("记录方式", selection: $writingText) {
                        Text(!showInk && hasInk ? "手写 •" : "手写").tag(false)
                        Text(!showText && !note.text.isEmpty ? "文字 •" : "文字").tag(true)
                    }.pickerStyle(.segmented).frame(maxWidth: 136)
                }
                Spacer(minLength: 0)
                if typing {
                    Button("完成") { typing = false }.frame(minWidth: 44, minHeight: 44)
                } else {
                    Button(role: .destructive) {
                        deleting = true
                    } label: {
                        Image(systemName: "trash").frame(width: 42, height: 44)
                    }.disabled(store.memo(at: address) == nil).accessibilityLabel("删除本页笔记")
                }
                Button("收起") { finishNote() }
                    .font(.subheadline.weight(.semibold)).frame(minWidth: 44, minHeight: 44)
            }.buttonStyle(.plain).padding(.horizontal, 10)
            if !wide && showInk && available.height >= 156 { actions }
            if !wide && showInk && available.height >= 240 && !note.text.isEmpty {
                Button {
                    writingText = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "text.alignleft")
                        Text(note.summary).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                    }.font(.footnote).foregroundStyle(colors.ink.opacity(0.75))
                        .padding(.horizontal, 14).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint("查看文字笔记")
            }
            HStack(spacing: 0) {
                if showText {
                    typingArea
                        .frame(width: showInk ? available.width * 0.34 : nil)
                    if showInk { Divider() }
                }
                drawing
                    .background(Color.white).readingTint()
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding([.horizontal, .bottom], 7)
                    .frame(width: showInk ? nil : 0, height: showInk ? nil : 0)
                    .opacity(showInk ? 1 : 0).allowsHitTesting(showInk).accessibilityHidden(!showInk)
            }
        }
        .frame(width: available.width, height: available.height, alignment: .top)
        .background(colors.bar).clipped()
        .onAppear {
            if !note.text.isEmpty && !hasInk { writingText = true }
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
    private var titleBar: some View {
        HStack(spacing: 4) {
            if available.width > 535 {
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
                Menu {
                    Button("删除本页笔记", systemImage: "trash", role: .destructive) { deleting = true }
                        .disabled(store.memo(at: address) == nil)
                } label: {
                    Image(systemName: "ellipsis").frame(width: 40, height: 44)
                }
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
                .foregroundStyle(active ? colors.contrast : colors.icon)
                .background(active ? colors.accent : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }.accessibilityAddTraits(active ? .isSelected : [])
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
