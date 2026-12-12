import PDFKit
import PencilKit
import PhotosUI
import SwiftUI
import UIKit

struct Editor: View {
    @Binding var book: Book
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Environment(\.horizontalSizeClass) private var size
    @Environment(\.palette) private var colors
    @State private var timer = false
    @State private var eraserWidth = 12.0
    @State private var penWidth = 3.0
    @State private var appearance = false
    @StateObject var link = CanvasLink()
    @State private var tools = Tools()
    @State private var typing: Element?
    @State private var opened: Material?
    @State private var side: Material?
    @State private var preparing = false
    @State private var photo: PhotosPickerItem?
    @State private var paper = false
    @State private var contents = false
    @State private var library = false
    @State private var settings = false
    @State private var clear = false
    @State private var sparks: CGPoint?
    var leaf: Leaf { book.pages[book.current] }
    var selected: Element? { leaf.objects.first { $0.id == link.selected } }
    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        actions
                        toolbar
                        selectionTools
                    }.padding(.vertical, 4).background(colors.bar)
                    Divider()
                    surface.frame(maxWidth: .infinity, maxHeight: .infinity)
                }.frame(maxWidth: .infinity)
                if library && size == .regular {
                    Divider()
                    if let side {
                        Reader(file: side, insert: insert, closePane: { self.side = nil })
                            .id(side.id).frame(minWidth: 320, idealWidth: 395, maxWidth: 480)
                    } else {
                        LibraryView(insert: insert, sideReader: { side = $0 }).frame(width: 325)
                    }
                }
            }.background(colors.page.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
        }.themed(colors).sheet(isPresented: $timer) { TimerPanel() }
            .sheet(isPresented: $appearance) { AppearanceSettings(palette: $store.library.preferences.look) }
            .sheet(isPresented: $paper) { PaperSheet(paper: $book.pages[book.current].paper) }
            .sheet(isPresented: $contents) { Contents(book: $book) }
            .sheet(item: $typing) { item in
                TextSheet(item: item) {
                    apply($0)
                    choose(.select)
                    link.selected = $0.id
                }
            }
            .sheet(item: $opened) { file in Reader(file: file, insert: insert) }
            .sheet(isPresented: Binding(get: { library && size != .regular }, set: { library = $0 })) {
                LibraryView(insert: insert)
            }
            .overlay {
                if preparing {
                    ProgressView("正在整理页面…").padding().background(
                        .regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .disabled(preparing)
            .interactiveDismissDisabled(preparing)
            .alert("清空本页全部内容？", isPresented: $clear) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) { book.pages[book.current] = Leaf(paper: leaf.paper) }
            }
            .onChange(of: photo) { _, item in
                Task {
                    do {
                        guard let data = try await item?.loadTransferable(type: Data.self),
                            let image = UIImage(data: data)
                        else { return }
                        let name = try Disk.put(data, "img")
                        insert(
                            .element(
                                Element(
                                    kind: .photo, value: name, width: 340,
                                    height: 340 * image.size.height / image.size.width)))
                        photo = nil
                    } catch { store.error = error.localizedDescription }
                }
            }
            .onAppear {
                store.library.preferences.recentBook = book.id
                store.use(book.name, kind: .book)
            }
            .onDisappear { store.flush() }
            .onChange(of: leaf.id) { _, _ in
                link.drawing = false
                link.selected = nil
                store.flush()
            }
    }
    var surface: some View {
        let p = leaf
        return CanvasHost(
            index: book.current, count: book.pages.count, turn: turn, page: p, files: store.library.files,
            tools: tools, link: link,
            saved: { drawing in
                store.stage(drawing, page: p.id)
            }, update: apply,
            open: { id in
                if let m = store.file(id) {
                    store.use(m.name, kind: .file)
                    if size == .regular {
                        side = m
                        library = true
                    } else {
                        opened = m
                    }
                }
            }, edit: { typing = $0 }, failure: { store.error = $0.localizedDescription }
        )
        .background(colors.page)
        .overlay { if let sparks { BurstView(point: sparks, kind: .gather).allowsHitTesting(false) } }
        .overlay {
            Companion(
                layout: $store.library.preferences.editorCat, writing: true,
                paused: link.drawing || library || timer || paper || contents || appearance)
        }
        .clipped()
    }
    func choose(_ mode: Instrument) {
        link.board?.finishText()
        if tools.mode == .eraser { eraserWidth = tools.width } else { penWidth = tools.width }
        tools.width = mode == .eraser ? eraserWidth : penWidth
        tools.mode = mode
        if mode != .select { link.selected = nil }
    }
    func turn(_ delta: Int) {
        let target = book.current + delta
        guard book.pages.indices.contains(target) else { return }
        link.board?.finishText()
        link.selected = nil
        store.flush()
        book.current = target
    }
    func leave(_ destination: Int) {
        link.board?.finishText()
        store.flush()
        dismiss()
        store.tab = destination
    }
    func navigationLabel(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(height: 16).foregroundStyle(
                colors.icon)
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(colors.ink).lineLimit(1)
                .minimumScaleFactor(0.75)
        }.frame(maxWidth: .infinity, minHeight: 37)
    }
    func action(_ caption: String, _ symbol: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            navigationLabel(caption, symbol)
        }.accessibilityLabel(caption)
    }
    var actions: some View {
        HStack(spacing: 3) {
            action("书桌", "chevron.backward") { leave(0) }
            action("撤销", "arrow.uturn.backward") { link.board?.ink.undoManager?.undo() }
            action("重做", "arrow.uturn.forward") { link.board?.ink.undoManager?.redo() }
            if size == .regular {
                Text(book.name).lineLimit(1).font(.headline).frame(maxWidth: 200)
            }
            action("上一页", "chevron.left") { turn(-1) }.disabled(book.current == 0)
            Button {
                link.board?.finishText()
                store.flush()
                contents = true
            } label: {
                Text("\(book.current+1) / \(book.pages.count)").monospacedDigit().font(.caption.bold())
                    .frame(minWidth: 54, minHeight: 36)
            }.accessibilityLabel("目录与书签，第\(book.current+1)页")
            action("下一页", "chevron.right") { turn(1) }.disabled(book.current + 1 == book.pages.count)
            action("加页", "plus.square") { add([Leaf(paper: leaf.paper)]) }
            action("资料库", library ? "books.vertical.fill" : "books.vertical") { library.toggle() }
            Menu {
                Text(book.name)
                Button("学习计时", systemImage: "timer") { timer = true }
                Button("回到专注", systemImage: "sun.horizon") { leave(2) }
                Button("学习统计", systemImage: "chart.bar") { leave(3) }
                Button("外观", systemImage: "paintpalette") { appearance = true }
                Button("纸张设置", systemImage: "doc") { paper = true }
                Button("目录与书签", systemImage: "list.bullet") {
                    store.flush()
                    contents = true
                }
                Button("小橘", systemImage: "cat") {
                    store.library.preferences.editorCat.visible.toggle()
                }
                Menu("导出与分享") {
                    ForEach(Output.allCases, id: \.self) { output in
                        Button(output.title) { store.export(book, format: output) }
                    }
                    Button("保存全部页到相册") { store.export(book, format: .jpg, album: true) }
                }
                Button("清空本页", role: .destructive) { clear = true }
            } label: {
                navigationLabel("更多", "ellipsis")
            }.accessibilityLabel("更多")
        }.font(.system(size: 15, weight: .medium)).buttonStyle(TaoButton(compact: true, radius: 13)).padding(
            .horizontal, 5)
    }
    func toolLabel(_ name: String, _ symbol: String, selected: Bool = false) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(height: 20)
                .foregroundStyle(selected ? colors.contrast : colors.icon)
            Text(name).font(.system(size: 11, weight: .medium)).lineLimit(1)
                .foregroundStyle(selected ? colors.contrast : colors.ink)
        }.frame(minWidth: name.count > 3 ? 58 : 45, minHeight: 49)
    }
    func tool(_ mode: Instrument) -> some View {
        let active = mode == tools.mode
        return Button {
            if active && mode == .move {
                link.board?.fitPaper()
            } else if active && [.pen, .pencil, .gel, .highlight, .eraser].contains(mode) {
                settings.toggle()
            } else {
                choose(mode)
            }
        } label: {
            toolLabel(mode.rawValue, mode.symbol, selected: active)
        }.buttonStyle(TaoButton(selected: active, compact: true, radius: 15))
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityHint(mode == .move ? "单指拖动，双指缩放，再点一次铺满宽度" : "再次轻点笔或橡皮擦调整参数")
    }
    var toolbar: some View {
        HStack(spacing: 5) {
            tool(.move)
            Divider().frame(height: 28)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(Instrument.allCases.filter { $0 != .move }, id: \.self) { mode in tool(mode) }
                    Button {
                        settings.toggle()
                    } label: {
                        VStack(spacing: 3) {
                            Circle().fill(toolsColor).frame(width: 19, height: 19)
                                .overlay(Circle().stroke(colors.ink.opacity(0.26)))
                            Text("笔色").font(.system(size: 11, weight: .medium))
                        }.frame(width: 45, height: 49)
                    }
                    Button {
                        choose(.select)
                        link.board?.beginText(located(Element(kind: .text)))
                    } label: {
                        toolLabel("文字", "textformat")
                    }
                    PhotosPicker(selection: $photo, matching: .images) { toolLabel("图片", "photo") }
                }.buttonStyle(TaoButton(compact: true, radius: 15))
            }
        }.padding(.horizontal, 5)
            .popover(isPresented: $settings) {
                VStack(spacing: 16) {
                    HStack {
                        Text(tools.mode.rawValue).font(.headline)
                        Spacer()
                        Button("完成") { settings = false }
                    }
                    if tools.mode != .eraser {
                        ColorPicker("笔色", selection: $tools.color.color, supportsOpacity: false)
                    }
                    Adjust("粗细", $tools.width, tools.mode == .eraser ? 8...40 : 0.5...40)
                    Toggle("仅用 Apple Pencil 书写", isOn: $tools.pencilOnly)
                }.padding().frame(width: 292).presentationCompactAdaptation(.popover)
            }
    }
    var toolsColor: Color { Color(uiColor: UIColor(rgb: tools.color)) }
    @ViewBuilder var selectionTools: some View {
        if let selected, tools.mode == .select {
            HStack(spacing: 6) {
                Button("缩小") { scale(selected, by: 0.88) }
                Button("放大") { scale(selected, by: 1.14) }
                Button("旋转", systemImage: "rotate.right") {
                    var e = selected
                    e.angle += .pi / 12
                    apply(e)
                }.labelStyle(.iconOnly)
                if selected.kind == .text { Button("编辑") { typing = selected } }
                Button("删除", role: .destructive) {
                    book.pages[book.current].objects.removeAll { $0.id == selected.id }
                    link.selected = nil
                }
            }.font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
        }
        if tools.mode == .size {
            HStack {
                Text("框住完整笔迹").font(.caption)
                Button("缩小") { link.resizeInk(0.88) }
                Button("放大") { link.resizeInk(1.14) }
            }.padding(.top, 8)
        }
    }
    func apply(_ e: Element) {
        if e.kind == .text && e.value.isEmpty {
            book.pages[book.current].objects.removeAll { $0.id == e.id }
        } else if let i = leaf.objects.firstIndex(where: { $0.id == e.id }) {
            book.pages[book.current].objects[i] = e
        } else {
            book.pages[book.current].objects.append(e)
        }
    }
    func scale(_ e: Element, by amount: Double) {
        var item = e
        item.width *= amount
        item.height *= amount
        guard (20...6000).contains(item.width), (8...12000).contains(item.height) else { return }
        if item.kind == .text {
            item.style.size = (item.style.size * amount).clamped(5...200)
            item.fitText()
        }
        item.x = e.rect.midX - item.width / 2
        item.y = e.rect.midY - item.height / 2
        apply(item)
    }
    func located(_ e: Element) -> Element {
        var item = e
        let factor = min(1, leaf.paper.width * 0.84 / e.width, leaf.paper.height * 0.84 / e.height)
        item.width = max(1, item.width * factor)
        item.height = max(1, item.height * factor)
        item.x = (link.center.x - item.width / 2).clamped(0...(leaf.paper.width - item.width))
        item.y = (link.center.y - item.height / 2).clamped(0...(leaf.paper.height - item.height))
        return item
    }
    func add(_ pages: [Leaf]) {
        guard !pages.isEmpty else { return }
        link.board?.finishText()
        link.selected = nil
        store.flush()
        let i = book.current + 1
        book.pages.insert(contentsOf: pages, at: i)
        book.current = i
        store.use(book.name, kind: .newPage, count: pages.count)
    }
    func insert(_ citation: Citation) {
        if size != .regular { library = false }
        switch citation {
        case .element(let e):
            let item = located(e)
            apply(item)
            choose(.select)
            link.selected = item.id
            var point = CGPoint(x: 0.5, y: 0.5)
            if let board = link.board, board.bounds.width > 0, board.bounds.height > 0 {
                let c = board.backdrop.convert(CGPoint(x: item.rect.midX, y: item.rect.midY), to: board)
                point = CGPoint(x: c.x / board.bounds.width, y: c.y / board.bounds.height)
            }
            gather(at: point)
        case .document(let file, let count):
            preparing = true
            Task {
                defer { preparing = false }
                do {
                    let pages = try await Task.detached(priority: .userInitiated) {
                        try file.makePages(count)
                    }.value
                    add(pages)
                    choose(.pen)
                    gather(at: CGPoint(x: 0.5, y: 0.5))
                } catch { store.error = error.localizedDescription }
            }
        }
    }
    private func gather(at point: CGPoint) {
        sparks = point
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { if sparks == point { sparks = nil } }
    }
}
extension Material {
    fileprivate func makePages(_ count: Int) throws -> [Leaf] {
        guard let pdf = PDFDocument(url: Disk.url(preview)) else { throw Failure.format }
        var pages = [Leaf]()
        for i in 0..<count {
            let leaf = try autoreleasepool { () throws -> Leaf in
                guard let p = pdf.page(at: i) else { throw Failure.format }
                let b = p.bounds(for: .cropBox)
                guard b.width > 0, b.height > 0 else { throw Failure.format }
                let ratio = p.rotation % 180 == 0 ? b.height / b.width : b.width / b.height
                let w = min(794, 3000 / ratio).clamped(240...3000)
                let h = (w * ratio).clamped(240...3000)
                let element = Element(kind: .page, reference: id, page: i, x: 0, y: 0, width: w, height: h)
                return Leaf(
                    title: "\(name) · \(i+1)", paper: Paper(width: w, height: h, pattern: .blank, base: 0xFFFFFF),
                    objects: [element])
            }
            pages.append(leaf)
        }
        return pages
    }
}
