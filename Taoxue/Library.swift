import PDFKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VisionKit

struct LibraryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.palette) private var colors
    @State private var picking = false
    @State private var scanning = false
    @State private var archived = false
    @State private var busy = false
    @State private var photo: PhotosPickerItem?
    @State private var editing: Material?
    @State private var reader: Material?
    @State private var restore: URL?
    @State private var filter = ""
    var insert: ((Citation) -> Void)?
    var sideReader: ((Material) -> Void)?
    var results: [Material] {
        store.library.files.filter { f in
            f.archived == archived
                && (filter.isEmpty
                    || [f.name, f.category, f.tags].joined().localizedCaseInsensitiveContains(filter))
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("资料库").font(.title2.bold())
                Spacer()
                Button(archived ? "全部资料" : "已归档") { archived.toggle() }
                Menu {
                    Button("文件与源文件", systemImage: "folder") { picking = true }
                    PhotosPicker(selection: $photo, matching: .images) { Label("相册", systemImage: "photo") }
                    if VNDocumentCameraViewController.isSupported {
                        Button("扫描文档", systemImage: "doc.viewfinder") { scanning = true }
                    }
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                }.disabled(busy)
            }.padding()
            TextField("搜索资料、分类或标签", text: $filter).textFieldStyle(.roundedBorder).padding(.horizontal)
            if busy { ProgressView("正在处理资料…").padding() }
            if results.isEmpty {
                ContentUnavailableView(
                    "没有匹配的资料", systemImage: "doc.on.doc", description: Text("通过右上角 ＋ 导入文件、照片或扫描件"))
            } else {
                List {
                    ForEach(Set(results.map(\.category)).sorted(), id: \.self) { category in
                        Section(category.isEmpty ? "未分类" : category) {
                            ForEach(results.filter { $0.category == category }) { file in
                                HStack {
                                    Button {
                                        store.use(file.name, kind: .file)
                                        if let sideReader { sideReader(file) } else { reader = file }
                                    } label: {
                                        Label {
                                            VStack(alignment: .leading) {
                                                Text(file.name).foregroundStyle(colors.ink)
                                                Text(
                                                    Disk.url(file.file).pathExtension.uppercased() + "  "
                                                        + file.tags
                                                ).font(.caption).foregroundStyle(.secondary)
                                            }
                                        } icon: {
                                            Image(systemName: "doc.richtext").foregroundStyle(colors.accent)
                                        }
                                    }.buttonStyle(TaoButton())
                                    Spacer()
                                    Menu {
                                        Button("编辑资料") { editing = file }
                                        Button("隔空投送资料", systemImage: "square.and.arrow.up") {
                                            store.sendMaterial(file)
                                        }
                                        Button("分享原件") { store.presentShare([Disk.url(file.file)]) }
                                    } label: {
                                        Image(systemName: "ellipsis.circle").padding(6)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden).background(colors.page.ignoresSafeArea())
        .sheet(item: $editing) { f in MaterialForm(file: f) }
        .sheet(item: $reader) { f in Reader(file: f, insert: insert) }
        .sheet(isPresented: $scanning) {
            Scanner { result in
                scanning = false
                guard let result else { return }
                store.attempt {
                    let scan = try result.get()
                    let file = try Import.images(scan.pageCount) { scan.imageOfPage(at: $0) }
                    store.library.files.append(
                        Material(name: scan.title.isEmpty ? "扫描文档" : scan.title, file: file))
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data], allowsMultipleSelection: true) {
            result in
            Task {
                busy = true
                defer { busy = false }
                do {
                    for url in try result.get() {
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let ext = url.pathExtension.lowercased()
                        if ext == "taoxue" {
                            try await store.receive(url, backup: false)
                            continue
                        }
                        let name = UUID().uuidString + "." + ext
                        let target = Disk.url(name)
                        try await Task.detached {
                            try FileManager.default.copyItem(at: url, to: target)
                        }.value
                        if ext == "taobackup" {
                            if insert != nil {
                                store.error = "请返回独立资料库恢复完整备份，以免覆盖正在编辑的笔记。"
                            } else {
                                restore = target
                            }
                            continue
                        }
                        let item = await Import.material(url.deletingPathExtension().lastPathComponent, file: name)
                        store.library.files.append(item)
                    }
                } catch { store.error = error.localizedDescription }
            }
        }
        .alert("用备份替换全部本地数据？", isPresented: Binding(get: { restore != nil }, set: { if !$0 { restore = nil } })) {
            Button("取消", role: .cancel) {}
            Button("恢复", role: .destructive) {
                guard let url = restore else { return }
                Task {
                    do { try await store.receive(url, backup: true) } catch {
                        store.error = error.localizedDescription
                    }
                }
            }
        } message: {
            Text("将替换笔记、资料、计时和设置。请先导出当前备份。")
        }
        .onChange(of: photo) { _, item in
            Task {
                do {
                    guard let data = try await item?.loadTransferable(type: Data.self) else { return }
                    let ext = item?.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let file = try Disk.put(data, ext)
                    let material = await Import.material("图片 · " + Date().formatted(), file: file)
                    store.library.files.append(material)
                    photo = nil
                } catch { store.error = error.localizedDescription }
            }
        }
    }
}

struct MaterialForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var file: Material
    var body: some View {
        NavigationStack {
            Form {
                TextField("资料名", text: $file.name)
                TextField("分类", text: $file.category)
                TextField("标签", text: $file.tags)
                Toggle("归档", isOn: $file.archived)
            }.navigationTitle("整理资料").toolbar {
                Button("保存") {
                    if let i = store.library.files.firstIndex(where: { $0.id == file.id }) {
                        store.library.files[i] = file
                    }
                    dismiss()
                }.disabled(file.name.isEmpty)
            }
        }
    }
}

enum Citation {
    case element(Element)
    case document(Material, Int)
}
struct PDFReader: UIViewRepresentable {
    let document: PDFDocument
    @Binding var index: Int
    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePage
        view.autoScales = true
        view.document = document
        if index > 0, let target = document.page(at: index) { view.go(to: target) }
        return view
    }
    func updateUIView(_ view: PDFView, context: Context) {
        if let p = document.page(at: index), view.currentPage !== p {
            view.go(to: p)
            view.autoScales = true
        }
    }
}
struct Reader: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: Store
    var file: Material
    var insert: ((Citation) -> Void)?
    var closePane: (() -> Void)?
    var startPage = 0
    @State private var pinForm = false
    @State private var pendingPin: Element?
    @State private var pdf: PDFDocument?
    @State private var index = 0
    @State private var crop = false
    @State private var original = false
    var body: some View {
        NavigationStack {
            VStack {
                if let pdf, !original {
                    PDFReader(document: pdf, index: $index)
                    pageControls(pdf.pageCount)
                } else {
                    Preview(url: Disk.url(file.file))
                }
                if insert != nil { citationBar }
            }
            .navigationTitle(file.name)
            .toolbar(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        if let closePane { closePane() } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    if file.pdf != nil && pdf != nil {
                        Button(original ? "分页" : "原件") { original.toggle() }
                    }
                }
            }
            .onAppear(perform: openDocument)
            .sheet(isPresented: $crop) { cropSheet }
            .sheet(
                isPresented: $pinForm,
                onDismiss: {
                    if let item = pendingPin {
                        pendingPin = nil
                        send(.element(item))
                    }
                }
            ) {
                PinForm(file: file, initial: index, name: file.name, knownCount: pdf?.pageCount) {
                    pendingPin = $0
                }
            }
        }
    }

    private func openDocument() {
        let url = Disk.url(file.preview)
        guard pdf == nil, url.pathExtension.lowercased() == "pdf", let doc = PDFDocument(url: url),
            doc.pageCount > 0, !doc.isLocked
        else { return }
        index = PageDestination.safe(startPage, count: doc.pageCount)
        pdf = doc
    }

    private func pageControls(_ count: Int) -> some View {
        let position = Binding<Double>(
            get: { Double(index) },
            set: { index = max(0, min(count - 1, Int($0))) })
        return HStack {
            Button("上一页") { index -= 1 }.disabled(index == 0)
            Slider(value: position, in: 0...Double(max(1, count - 1)), step: 1)
                .disabled(count < 2)
            Text("\(index + 1)/\(count)").font(.caption.monospacedDigit())
            Button("下一页") { index += 1 }.disabled(index + 1 >= count)
        }.padding(.horizontal)
    }

    private var citationBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                Button(pdf == nil ? "钉住资料" : "钉住第\(index+1)页", systemImage: "pin.fill") {
                    send(.element(PageDestination(file: file, page: index).pin(file.name)))
                }
                Button(pdf == nil ? "自定标签" : "指定页码") { pinForm = true }
                if let pdf, !original, let page = pdf.page(at: index) {
                    Button("当前页") { sendPage(page) }
                    Button("框选局部") { crop = true }
                    Button("插入整份") { send(.document(file, pdf.pageCount)) }
                }
            }.buttonStyle(TaoButton()).padding(.horizontal)
        }
    }

    private func sendPage(_ page: PDFPage) {
        let box = page.bounds(for: .cropBox)
        guard box.width > 0, box.height > 0 else { return }
        let ratio = page.rotation % 180 == 0 ? box.height / box.width : box.width / box.height
        let element = Element(
            kind: .page, reference: file.id, page: index, width: 380,
            height: min(12000, 380 * Double(ratio)))
        send(.element(element))
    }

    @ViewBuilder private var cropSheet: some View {
        if let page = pdf?.page(at: index) {
            let image = page.thumbnail(of: CGSize(width: 2000, height: 2600), for: .cropBox)
            CropPage(image: image, save: sendCrop)
        }
    }

    private func sendCrop(_ bytes: Data, _ size: CGSize) {
        guard size.width > 0 else { return }
        store.attempt {
            let name = try Disk.put(bytes, "png")
            let element = Element(
                kind: .photo, value: name, reference: file.id, page: index, width: 330,
                height: min(12000, 330 * Double(size.height / size.width)))
            crop = false
            send(.element(element))
        }
    }

    func send(_ citation: Citation) {
        if closePane == nil { dismiss() }
        insert?(citation)
    }
}
struct PinForm: View {
    let file: Material
    let initial: Int
    let name: String
    var knownCount: Int? = nil
    var save: (Element) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var number = ""
    @State private var count = 1
    private var page: Int? { PageDestination.index(for: number, count: count) }
    var body: some View {
        NavigationStack {
            Form {
                Section("标签名称") { TextField(file.name, text: $caption) }
                if count > 1 {
                    Section("跳转到哪一页") {
                        HStack {
                            Text("第")
                            TextField("页码", text: $number).keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                            Text("页，共 \(count) 页")
                        }
                        if page == nil { Text("请输入 1 到 \(count) 之间的页码").foregroundStyle(.red) }
                    }
                }
                Text("点纸上的图钉就能打开资料。").foregroundStyle(.secondary)
            }.navigationTitle("资料图钉").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("确定") {
                            guard let page else { return }
                            save(PageDestination(file: file, page: page).pin(caption))
                            dismiss()
                        }.disabled(page == nil)
                    }
                }
                .onAppear {
                    caption = name
                    if let knownCount {
                        count = max(1, knownCount)
                    } else if file.preview.lowercased().hasSuffix(".pdf") {
                        count = max(1, PDFDocument(url: Disk.url(file.preview))?.pageCount ?? 1)
                    }
                    number = String(PageDestination.safe(initial, count: count) + 1)
                }
        }.presentationDetents([.medium, .large])
    }
}
struct CropPage: View {
    @Environment(\.palette) private var colors
    let image: UIImage
    let save: (Data, CGSize) -> Void
    @State private var region = CGRect.zero
    var body: some View {
        VStack {
            Text("在页面上拖出选框").font(.headline)
            GeometryReader { proxy in
                let scale = min(proxy.size.width / image.size.width, proxy.size.height / image.size.height)
                let w = image.size.width * scale
                let h = image.size.height * scale
                ZStack(alignment: .topLeading) {
                    Image(uiImage: image).resizable().frame(width: w, height: h)
                    Rectangle().fill(colors.accent.opacity(0.18)).overlay(
                        Rectangle().stroke(colors.accent, lineWidth: 2)
                    )
                    .frame(width: region.width, height: region.height).offset(x: region.minX, y: region.minY)
                }.gesture(
                    DragGesture(minimumDistance: 1).onChanged { value in
                        let r = CGRect(
                            origin: value.startLocation,
                            size: CGSize(width: value.translation.width, height: value.translation.height))
                        let area = r.standardized.intersection(CGRect(x: 0, y: 0, width: w, height: h))
                        region = area.isNull ? .zero : area
                        pixelRegion = region.applying(
                            CGAffineTransform(scaleX: image.scale / scale, y: image.scale / scale))
                    }
                ).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button("插入选区") {
                guard let cg = image.cgImage, let part = cg.cropping(to: pixelRegion),
                    let data = UIImage(cgImage: part).pngData()
                else { return }
                save(data, CGSize(width: part.width, height: part.height))
            }.buttonStyle(TaoButton(selected: true)).disabled(region.width < 3 || region.height < 3)
        }.padding()
    }
    @State private var pixelRegion = CGRect.zero
}
