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
    @State private var lastWriter = Instrument.pen
    @AppStorage("ink.color") private var savedColor = 0x111111
    @AppStorage("ink.width") private var savedWidth = 3.0
    @AppStorage("ink.pencilOnly.iPad") private var pencilOnlyOnPad = false
    @StateObject private var draftLink = CanvasLink()
    @State private var draftActive = false
    @State private var splitting = false
    @AppStorage("split.documentFirst") private var documentFirst = true
    @State private var ratio = 0.5
    @AppStorage("annotate.continuous") private var continuous = true
    private var scrolling: Bool { continuous && book.source != nil && book.pages.count > 1 }
    private var paired: Bool { splitting && !library && book.scratchID != nil }
    private var activeLink: CanvasLink { paired && draftActive ? draftLink : link }
    @State private var paneWidth = 0.38
    @State private var startWidth: Double?
    @State private var editingPin: Element?
    @State private var ready = false
    @AppStorage("ink.neaten") private var tidy = false
    @State private var typing: Element?
    @State private var opened: PageDestination?
    @State private var side: PageDestination?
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
            GeometryReader { workspace in
                HStack(spacing: 0) {
                    writingArea
                    if library && wide {
                        paneDivider(total: workspace.size.width)
                        pane.frame(
                            width: max(286, min(workspace.size.width - 340, workspace.size.width * paneWidth)))
                    }
                }
            }.background(colors.page.ignoresSafeArea()).toolbar(.hidden, for: .navigationBar)
        }.themed(colors).readingTint(.whole).sheet(isPresented: $timer) { TimerPanel() }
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
            .sheet(item: $opened) { destination in
                Reader(file: destination.file, insert: insert, startPage: destination.page)
            }
            .sheet(item: $editingPin) { item in
                if let file = store.file(item.reference) {
                    PinForm(file: file, initial: item.page, name: item.value) { changed in
                        var copy = item
                        copy.value = changed.value
                        copy.page = changed.page
                        apply(copy)
                    }
                }
            }
            .sheet(isPresented: $settings) {
                PenPanel(tools: $tools, apply: setColor, finish: { settings = false })
            }
            .sheet(isPresented: Binding(get: { library && !wide }, set: { library = $0 })) {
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
            .alert("清空本页笔迹和添加的内容？", isPresented: $clear) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) { book.pages[book.current] = leaf.cleared }
            } message: {
                Text("保留原始资料底页、答题卡题图和书签。")
            }
            .onChange(of: photo) { _, item in
                Task {
                    do {
                        guard let data = try await item?.loadTransferable(type: Data.self) else { return }
                        let (name, ratio) = try await Task.detached(priority: .userInitiated) {
                            let name = try Disk.put(data, "img")
                            guard let thumb = PagePreview.image(Disk.url(name), limit: 512), thumb.size.width > 0
                            else { throw Failure.format }
                            return (name, Double(thumb.size.height / thumb.size.width))
                        }.value
                        insert(
                            .element(
                                Element(
                                    kind: .photo, value: name, width: 340,
                                    height: min(12000, max(8, 340 * ratio)))))
                        photo = nil
                    } catch { store.error = error.localizedDescription }
                }
            }
            .onChange(of: tools.tidy) { _, v in tidy = v }
            .onChange(of: tools.color) { _, v in savedColor = v }
            .onChange(of: tools.width) { _, v in if tools.mode.canWrite { savedWidth = v } }
            .onChange(of: tools.pencilOnly) { _, v in
                if UIDevice.current.userInterfaceIdiom == .pad { pencilOnlyOnPad = v }
            }
            .onAppear {
                if !ready {
                    tools.tidy = tidy
                    tools.color = savedColor
                    tools.width = savedWidth.clamped(0.5...40)
                    penWidth = tools.width
                    tools.pencilOnly = UIDevice.current.userInterfaceIdiom == .pad && pencilOnlyOnPad
                    ready = true
                }
                #if DEBUG && targetEnvironment(simulator)
                    if ProcessInfo.processInfo.arguments.contains("-flowTest") {
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(800))
                            await testSpread()
                        }
                    }
                    if ProcessInfo.processInfo.arguments.contains("-checkEditor") {
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(600))
                            checkEditor()
                        }
                    }
                #endif
                store.library.preferences.recentBook = book.id
                store.use(book.name, kind: .book)
            }
            .onDisappear {
                link.board?.cancelCleanup()
                store.flush()
            }
            .onChange(of: leaf.id) { _, _ in
                if !scrolling {
                    link.drawing = false
                    link.selected = nil
                    store.flush()
                }
            }
    }
    var wide: Bool { size == .regular && UIDevice.current.userInterfaceIdiom == .pad }
    var writingArea: some View {
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                actions
                toolbar
                selectionTools
            }.padding(.vertical, 4).background(colors.bar)
            Divider()
            GeometryReader { space in
                DeskSplit(documentFirst: documentFirst, fraction: ratio) {
                    surface.frame(maxWidth: .infinity, maxHeight: .infinity)
                    if paired, let id = book.scratchID, let draft = store.book(id) {
                        ScratchDivider(width: space.size.width, documentFirst: documentFirst, ratio: $ratio)
                        ScratchSheet(draft: draft, tools: tools, link: draftLink) {
                            draftActive = true
                            link.selected = nil
                        }
                    }
                }.frame(width: space.size.width, height: space.size.height)
            }
        }.frame(maxWidth: .infinity)
    }
    @ViewBuilder var pane: some View {
        if let side {
            Reader(
                file: side.file, insert: insert,
                closePane: {
                    self.side = nil
                    library = false
                },
                startPage: side.page, backToFiles: { self.side = nil }
            )
            .id(side.id)
        } else {
            LibraryView(
                insert: insert, sideReader: { side = PageDestination(file: $0, page: $0.readingIndex ?? 0) })
        }
    }
    func paneDivider(total: CGFloat) -> some View {
        ZStack {
            colors.bar
            Capsule().fill(colors.ink.opacity(0.32)).frame(width: 4, height: 58)
        }.frame(width: 18).contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .onChanged { event in
                        if startWidth == nil { startWidth = paneWidth }
                        let dx = Double(event.translation.width / max(1, total))
                        paneWidth = ((startWidth ?? paneWidth) - dx).clamped(0.28...0.57)
                    }.onEnded { _ in startWidth = nil }
            )
            .accessibilityLabel("调整资料栏宽度")
            .accessibilityAdjustableAction { delta in
                paneWidth = (paneWidth + (delta == .increment ? 0.05 : -0.05)).clamped(0.28...0.57)
            }
    }
    var surface: some View {
        let p = leaf
        let host = CanvasHost(
            index: book.current, count: book.pages.count, turn: turn, page: p, files: store.library.allFiles,
            tools: tools, link: link, trackPet: store.library.preferences.editorCat.visible,
            saved: { drawing in
                store.stage(drawing, page: p.id)
            }, update: apply,
            open: { id, target in
                if let m = store.file(id) {
                    store.use(m.name, kind: .file)
                    let destination = PageDestination(file: m, page: target)
                    if wide {
                        side = destination
                        library = true
                    } else {
                        opened = destination
                    }
                }
            }, edit: { typing = $0 }, failure: { store.error = $0.localizedDescription },
            activated: { draftActive = false })
        return Group {
            if scrolling {
                FlowCanvas(
                    host: host, pages: book.pages, store: store,
                    select: { n in
                        if book.pages.indices.contains(n) {
                            book.current = n
                            draftActive = false
                        }
                    },
                    change: { id, e in
                        guard let n = book.pages.firstIndex(where: { $0.id == id }) else { return }
                        apply(e, at: n)
                    })
            } else {
                host
            }
        }
        .background(colors.page)
        .readingTint()
        .overlay { if let sparks { BurstView(point: sparks, kind: .gather).allowsHitTesting(false) } }
        .overlay {
            Companion(
                layout: $store.library.preferences.editorCat, writing: true,
                paused: paired || link.drawing || library || timer || paper || contents || appearance)
        }
        .overlay { PageRail(index: book.current, count: book.pages.count) { turn($0 - book.current) } }
        .clipped()
    }
    func setColor(_ rgb: Int) {
        if !tools.mode.canWrite { choose(lastWriter) }
        tools.color = rgb
        savedColor = rgb
        link.board?.installInk(tools)
    }
    func choose(_ mode: Instrument) {
        if mode.canWrite { lastWriter = mode }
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
        draftActive = false
        if scrolling, let flow = link.board?.flow {
            flow.jump(target)
        } else {
            store.flush()
            book.current = target
        }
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
            action("撤销", "arrow.uturn.backward") { activeLink.board?.undoInk() }
            action("重做", "arrow.uturn.forward") { activeLink.board?.undoInk(redo: true) }
            if size == .regular && !library {
                Text(book.name).lineLimit(1).font(.headline).frame(maxWidth: 200)
            }
            action("上一页", "chevron.left") { turn(-1) }.disabled(book.current == 0)
            JumpField(index: book.current, count: book.pages.count) { turn($0 - book.current) }
            action("下一页", "chevron.right") { turn(1) }.disabled(book.current + 1 == book.pages.count)
            if book.source != nil {
                splitMenu
            } else {
                action("加页", "plus.square") { add([Leaf(paper: leaf.paper.plainContinuation)]) }
            }
            action(library ? "收起" : "资料库", library ? "books.vertical.fill" : "books.vertical") { library.toggle() }
            Menu {
                Text(book.name)
                if book.source != nil {
                    Toggle(
                        "上下连续批注",
                        isOn: Binding(
                            get: { continuous },
                            set: { new in
                                link.board?.finishText()
                                store.flush()
                                continuous = new
                            }))
                    Button("在资料后加页", systemImage: "plus.square") {
                        add([Leaf(paper: leaf.paper.plainContinuation)])
                    }
                } else {
                    splitMenu
                }
                Button("学习计时", systemImage: "timer") { timer = true }
                Button("回到专注", systemImage: "sun.horizon") { leave(2) }
                Button("学习统计", systemImage: "chart.bar") { leave(3) }
                Button("外观、护眼与续航", systemImage: "paintpalette") { appearance = true }
                Button("隔空投送这本笔记", systemImage: "airplayaudio") { store.export(book) }
                Toggle("自动整理笔迹", isOn: $tools.tidy)
                Button("恢复手指和笔书写", systemImage: "hand.draw") {
                    tools.pencilOnly = false
                    choose(.pen)
                    link.board?.installInk(tools)
                }
                if let original = store.file(book.source) {
                    Button("导出原件", systemImage: "doc") { store.presentShare([Disk.url(original.file)]) }
                }
                Button("导出批注 PDF", systemImage: "square.and.arrow.up") { store.export(book, format: .pdf) }
                Button("打印", systemImage: "printer") { store.export(book, format: .pdf, printNow: true) }
                if leaf.paper.exam == nil {
                    Menu("本页增加留白") {
                        Button("在左边留白") { extend(true) }
                        Button("在右边留白") { extend(false) }
                    }.disabled(leaf.paper.width >= 2999)
                }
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
    private var splitMenu: some View {
        Menu {
            Button("居中 · 只看当前纸张", systemImage: "rectangle") {
                store.flush()
                splitting = false
                draftActive = false
            }
            Button("资料在左 · 草稿在右", systemImage: "rectangle.lefthalf.filled") { split(first: true) }
            Button("资料在右 · 草稿在左", systemImage: "rectangle.righthalf.filled") { split(first: false) }
            if paired {
                Button("左右互换", systemImage: "arrow.left.arrow.right") { documentFirst.toggle() }
                Button("两边等宽", systemImage: "rectangle.split.2x1") { ratio = 0.5 }
            }
        } label: {
            navigationLabel(paired ? "分栏" : "草稿", "rectangle.split.2x1")
        }.accessibilityLabel("扩展草稿区")
    }
    func split(first: Bool) {
        link.board?.finishText()
        store.flush()
        guard store.lastSaveOK else { return }
        if book.scratchID.flatMap({ store.book($0) }) == nil {
            let draft = Book(name: book.name + " · 演算", draft: true)
            store.library.books.append(draft)
            book.scratchID = draft.id
            store.flush()
        }
        library = false
        ratio = 0.5
        documentFirst = first
        splitting = true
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
                activeLink.board?.fitPaper()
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
            tool(.pen)
            Button {
                if !tools.mode.canWrite { choose(lastWriter) }
                settings = true
            } label: {
                VStack(spacing: 3) {
                    Circle().fill(toolsColor).frame(width: 20, height: 20)
                        .overlay(Circle().stroke(colors.ink.opacity(0.26)))
                    Text("笔色").font(.system(size: 11, weight: .medium))
                }.frame(width: 44, height: 49)
            }.buttonStyle(TaoButton(compact: true, radius: 15)).accessibilityLabel("笔色")
            tool(.move)
            Divider().frame(height: 28)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    tool(.eraser)
                    tool(.select)
                    PhotosPicker(selection: $photo, matching: .images) { toolLabel("图片", "photo") }
                    ForEach([Instrument.gel, .pencil, .highlight, .lasso, .size], id: \.self) { mode in tool(mode)
                    }
                    Button {
                        choose(.select)
                        link.board?.beginText(located(Element(kind: .text)))
                    } label: {
                        toolLabel("文字", "textformat")
                    }

                }.buttonStyle(TaoButton(compact: true, radius: 15))
            }
        }.padding(.horizontal, 5)
    }
    var toolsColor: Color { Color(uiColor: UIColor(rgb: tools.color)) }
    @ViewBuilder var selectionTools: some View {
        if let selected, tools.mode == .select {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button("写字") { choose(lastWriter) }.buttonStyle(TaoButton(selected: true))
                    if selected.kind == .link {
                        Button("打开资料") { link.board?.openPin(selected) }
                        Button("改标签") { editingPin = selected }
                    }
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
                    if selected.isImage { Text("拖动图片，捏合或拉角缩放").foregroundStyle(.secondary) }
                }.font(.caption.weight(.medium)).lineLimit(1).padding(.horizontal, 6)
            }
        }
        if tools.mode == .size {
            HStack {
                Text("框住完整笔迹").font(.caption)
                Button("缩小") { link.resizeInk(0.88) }
                Button("放大") { link.resizeInk(1.14) }
            }.padding(.top, 8)
        }
    }
    func apply(_ e: Element) { apply(e, at: book.current) }
    func apply(_ e: Element, at index: Int) {
        if e.kind == .text && e.value.isEmpty {
            book.pages[index].objects.removeAll { $0.id == e.id }
        } else if let i = book.pages[index].objects.firstIndex(where: { $0.id == e.id }) {
            book.pages[index].objects[i] = e
        } else {
            book.pages[index].objects.append(e)
        }
    }
    func scale(_ e: Element, by amount: Double) {
        if e.isImage {
            apply(e.scaled(amount, anchor: e.midpoint, on: leaf.paper.size))
            return
        }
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
        item.height = max(8, item.height * factor)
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
        if !wide {
            library = false
            opened = nil
        }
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
    func makePages(_ count: Int?) throws -> [Leaf] {
        guard let pdf = PDFDocument(url: Disk.url(preview)) else { throw Failure.format }
        guard !pdf.isLocked, pdf.pageCount > 0 else { throw Failure.format }
        var pages = [Leaf]()
        for i in 0..<min(count ?? pdf.pageCount, pdf.pageCount) {
            let leaf = try autoreleasepool { () throws -> Leaf in
                guard let p = pdf.page(at: i) else { throw Failure.format }
                let b = p.bounds(for: .cropBox)
                guard b.width > 0, b.height > 0 else { throw Failure.format }
                let ratio = p.rotation % 180 == 0 ? b.height / b.width : b.width / b.height
                let w = min(794, 3000 / ratio).clamped(240...3000)
                let h = (w * ratio).clamped(240...3000)
                let element = Element(
                    kind: .page, reference: id, page: i, x: 0, y: 0, width: w, height: h, locked: true)
                let printSize = p.rotation % 180 == 0 ? b.size : CGSize(width: b.height, height: b.width)
                return Leaf(
                    title: "\(name) · \(i+1)",
                    paper: Paper(
                        width: w, height: h, pattern: .blank, base: 0xFFFFFF, printWidth: printSize.width,
                        printHeight: printSize.height),
                    objects: [element])
            }
            pages.append(leaf)
        }
        return pages
    }
}

#if DEBUG && targetEnvironment(simulator)
    extension Editor {
        @MainActor func testSpread() async {
            guard let flow = link.board?.flow, book.pages.count == 1216 else { fatalError("No flow") }
            let drawing = try! PKDrawing(
                data: Data(
                    contentsOf: Disk.url(store.library.books.first(where: { $0.name == "数学笔记" })!.pages[0].ink!)))
            flow.jump(1215)
            try? await Task.sleep(for: .milliseconds(350))
            precondition(book.current == 1215 && flow.visibleBoards.count <= 5, "last page")
            flow.jump(155)
            try? await Task.sleep(for: .milliseconds(350))
            precondition(book.current == 155 && link.board?.backdrop.page.id == leaf.id, "page 156")
            split(first: false)
            try? await Task.sleep(for: .milliseconds(450))
            guard let scratch = draftLink.board, let main = link.board else { fatalError("split missing") }
            precondition(
                scratch.convert(scratch.bounds, to: nil as UIView?).midX
                    < main.convert(main.bounds, to: nil as UIView?).midX, "document right")
            scratch.replace(drawing)
            main.replace(drawing)
            store.flush()
            documentFirst = true
            ratio = 0.56
            try? await Task.sleep(for: .milliseconds(450))
            guard let left = link.board, let right = draftLink.board, let showing = left.flow else {
                fatalError("swap missing")
            }
            precondition(
                left.convert(left.bounds, to: nil as UIView?).midX
                    < right.convert(right.bounds, to: nil as UIView?).midX, "document left")
            let strip = PageStrip(book.pages)
            showing.contentOffset.y = strip.tops[156] * showing.zoomScale - showing.bounds.height * 0.52
            try? await Task.sleep(for: .milliseconds(400))
            precondition(showing.visibleBoards[155] != nil && showing.visibleBoards[156] != nil, "seam")
            let persisted = try! Disk.load()
            let sheet = persisted.books.first { $0.id == book.scratchID }!
            let source = persisted.books.first { $0.id == book.id }!
            for page in [sheet.pages[0], source.pages[155]] {
                let strokes = try! PKDrawing(data: Data(contentsOf: Disk.url(page.ink!)))
                precondition(strokes.strokes.count == 2)
            }
            let example = Material(name: "移除样本", file: try! Disk.put(Data("demo".utf8), "txt"))
            store.library.files.append(example)
            precondition(store.deleteSelection(file: example.id))
            precondition(!FileManager.default.fileExists(atPath: Disk.url(example.file).path))
            try! Data("OK".utf8).write(
                to: FileManager.default.temporaryDirectory.appendingPathComponent("flow-verified"))
        }
    }
#endif
