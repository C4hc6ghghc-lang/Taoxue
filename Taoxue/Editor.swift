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
                    toolbar
                    Divider()
                    surface
                    Divider()
                    footer
                }
                if library && size == .regular {
                    Divider()
                    if let side {
                        Reader(file: side, insert: insert, closePane: { self.side = nil })
                            .id(side.id).frame(minWidth: 320, idealWidth: 395, maxWidth: 480)
                    } else {
                        LibraryView(insert: insert, sideReader: { side = $0 }).frame(width: 325)
                    }
                }
            }.navigationTitle(book.name).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("返回") { dismiss() } }
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button("资料库", systemImage: "books.vertical") { library.toggle() }
                        Menu {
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
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
        }.sheet(isPresented: $paper) { PaperSheet(paper: $book.pages[book.current].paper) }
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
            .onAppear { store.use(book.name, kind: .book) }
            .onDisappear { store.flush() }
            .onChange(of: leaf.id) { _, _ in
                link.selected = nil
                store.flush()
            }
    }
    var surface: some View {
        let p = leaf
        return CanvasHost(
            page: p, files: store.library.files, tools: tools, link: link,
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
        .id(p.id).background(Color(uiColor: .secondarySystemBackground))
        .overlay { if let sparks { BurstView(point: sparks, kind: .gather).allowsHitTesting(false) } }
        .overlay { Companion(layout: $store.library.preferences.editorCat, writing: true) }
        .clipped()
    }
    func choose(_ mode: Instrument) {
        link.board?.finishText()
        tools.mode = mode
        if mode != .select { link.selected = nil }
    }
    var toolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(Instrument.allCases, id: \.self) { instrument in
                    Button {
                        choose(instrument)
                    } label: {
                        Image(systemName: instrument.symbol).frame(width: 39, height: 40)
                            .background(
                                tools.mode == instrument ? Color.sea.opacity(0.15) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10))
                    }.accessibilityLabel(instrument.rawValue)
                }
                Divider()
                Button {
                    settings.toggle()
                } label: {
                    Circle().fill(toolsColor).frame(width: 25, height: 25).padding(6)
                }
                .popover(isPresented: $settings) {
                    VStack {
                        ColorPicker("笔色", selection: $tools.color.color, supportsOpacity: false)
                        Adjust("粗细", $tools.width, 0.5...40)
                        Toggle("仅用 Apple Pencil 书写", isOn: $tools.pencilOnly)
                    }.padding().frame(width: 292).presentationCompactAdaptation(.popover)
                }
                Button("添加文字", systemImage: "textformat") {
                    choose(.select)
                    link.board?.beginText(located(Element(kind: .text)))
                }
                PhotosPicker(selection: $photo, matching: .images) { Image(systemName: "photo").padding(8) }
            }.labelStyle(.iconOnly).padding(.horizontal, 10).padding(.vertical, 4)
        }
    }
    var toolsColor: Color { Color(uiColor: UIColor(rgb: tools.color)) }
    @ViewBuilder var footer: some View {
        if let selected, tools.mode == .select {
            HStack(spacing: 24) {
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
            }.font(.subheadline).padding(.top, 8)
        }
        if tools.mode == .size {
            HStack {
                Text("框住完整笔迹").font(.caption)
                Button("缩小") { link.resizeInk(0.88) }
                Button("放大") { link.resizeInk(1.14) }
            }.padding(.top, 8)
        }
        HStack(spacing: 17) {
            Button("撤销", systemImage: "arrow.uturn.backward") { link.board?.ink.undoManager?.undo() }
            Button("重做", systemImage: "arrow.uturn.forward") { link.board?.ink.undoManager?.redo() }
            Spacer()
            Button("上一页", systemImage: "chevron.left") { book.current -= 1 }.disabled(book.current == 0)
            Button("\(book.current+1) / \(book.pages.count)") { contents = true }.monospacedDigit()
            Button("下一页", systemImage: "chevron.right") { book.current += 1 }.disabled(
                book.current == book.pages.count - 1)
            Spacer()
            Button("添加页面", systemImage: "plus.square") { add([Leaf(paper: leaf.paper)]) }
        }.labelStyle(.iconOnly).padding()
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
                } catch { store.error = error.localizedDescription }
            }
        }
        sparks = CGPoint(x: 0.5, y: 0.5)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) { sparks = nil }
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
