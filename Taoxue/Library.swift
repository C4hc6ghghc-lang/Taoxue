import PDFKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VisionKit

struct LibraryView: View {
    @Environment(\.taoStyle) private var style
    @AppStorage("library.presentation.v2") private var presentation = "auto"
    @State private var showImports = false
    @State private var expanded: UUID?
    @EnvironmentObject var store: Store
    @Environment(\.palette) private var colors
    @EnvironmentObject var intake: Intake
    @State private var restoring = false
    @State private var help = false
    @State private var hovered = false
    @State private var category: String?
    @State private var standalone: Book?
    @State private var preparing = false
    @State private var scanning = false
    @State private var archived = false
    @State private var busy = false
    @State private var photo: PhotosPickerItem?
    @State private var deleting: Material?
    @State private var editing: Material?
    @State private var reader: Material?
    @State private var restore: ScopedInput?
    @State private var filter = ""
    var insert: ((Citation) -> Void)?
    var sideReader: ((Material) -> Void)?
    var results: [Material] {
        let terms = filter.split(whereSeparator: { $0.isWhitespace }).map { String($0) }
        return store.library.files.filter { f in
            f.archived == archived && (category == nil || category == f.category)
                && terms.allSatisfy { word in
                    f.name.localizedStandardContains(word) || f.category.localizedStandardContains(word)
                        || f.tags.localizedStandardContains(word)
                }
        }
    }
    var body: some View {
        ZStack {
            if style == .simple { AnyView(modernLibrary) } else { AnyView(classicLibrary) }
        }
        .scrollContentBackground(.hidden).background(colors.page.ignoresSafeArea())
        .overlay {
            if hovered {
                RoundedRectangle(cornerRadius: 18).stroke(colors.accent, lineWidth: 3).allowsHitTesting(false)
            }
        }
        .onDrop(of: [UTType.fileURL.identifier, UTType.data.identifier], isTargeted: $hovered) { providers in
            intake.drop(providers, store: store)
            return true
        }
        .onChange(of: intake.last) { _, _ in resetFilters() }
        .onAppear {
            intake.inspect(store)
            if intake.last != nil && !intake.notice.isEmpty { resetFilters() }
            #if DEBUG && targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-showActions") { expanded = results.first?.id }
            #endif
        }
        .alert(
            "删除这份资料？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { file in
            Button("取消", role: .cancel) {}
            Button("永久删除", role: .destructive) { store.deleteSelection(file: file.id) }
        } message: { file in
            Text(
                "《\(file.name)》将从资料库永久删除，外部原件不受影响。"
                    + (store.library.usesMaterial(file.id) ? "其他笔记仍引用它，将保留必要的附件，最后一本关联笔记删除时释放。" : "将清除本地副本。"))
        }
        .sheet(isPresented: $help) { ImportHelp() }
        .sheet(item: $editing) { f in MaterialForm(file: f) }
        .sheet(item: $reader, onDismiss: {
            if let pending = standalone {
                standalone = nil
                store.resume(pending)
            }
        }) { file in
            Reader(file: file, insert: insert, startWriting: { book in
                standalone = book
                reader = nil
            })
        }
        .sheet(isPresented: $scanning) {
            Scanner { result in
                scanning = false
                guard let result else { return }
                store.attempt {
                    let scan = try result.get()
                    let file = try Import.images(scan.pageCount) { scan.imageOfPage(at: $0) }
                    resetFilters()
                    store.library.files.insert(
                        Material(
                            name: scan.title.isEmpty ? "扫描文档" : scan.title, file: file, pageCount: scan.pageCount,
                            importedAt: Date()), at: 0)
                    store.flush()
                }
            }
        }
        .fileImporter(isPresented: $restoring, allowedContentTypes: [.data]) { result in
            if case let .success(url) = result { chooseBackup(url) }
        }
        .alert("用备份替换全部本地数据？", isPresented: Binding(
            get: { restore != nil }, set: { if !$0 { restore = nil } }), presenting: restore
        ) { source in
            Button("取消", role: .cancel) {}
            Button("恢复", role: .destructive) {
                Task {
                    do {
                        try await store.restoreLibrary(from: source)
                        resetFilters()
                    } catch is CancellationError {
                        intake.notice = "已取消恢复，本机内容未替换。"
                    } catch {
                        store.error = error.localizedDescription
                    }
                }
            }
        } message: { source in
            Text("「\(source.url.lastPathComponent)」将替换笔记、资料、计时和设置。请先导出当前备份。")
        }
        .onChange(of: photo) { _, item in
            Task {
                do {
                    guard let data = try await item?.loadTransferable(type: Data.self) else { return }
                    let ext = item?.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let file = try Disk.put(data, ext)
                    let material = await Import.material("图片 · " + Date().formatted(), file: file)
                    resetFilters()
                    store.library.files.insert(material, at: 0)
                    store.flush()
                    photo = nil
                } catch { store.error = error.localizedDescription }
            }
        }
    }
    @ViewBuilder private var notices: some View {
        if intake.busy || preparing {
            VStack(alignment: .leading) {
                Text(preparing ? "正在打开批注…" : (intake.working ? intake.activity : "正在从其他应用接收文件…")).lineLimit(1)
                    .font(.caption)
                ProgressView(value: preparing ? nil : intake.fraction)
            }.padding(.horizontal)
        }
        if !intake.errors.isEmpty {
            VStack(alignment: .leading) {
                Text(intake.errors.prefix(2).joined(separator: "\n")).font(.footnote).foregroundStyle(.red)
                HStack {
                    if intake.canRetry { Button("重试") { intake.retry(store) }.disabled(intake.working) }
                    Button("其他导入方法") { help = true }
                    Button("关闭") { intake.errors = [] }
                }.font(.caption)
            }.padding(.horizontal)
        }
        if !intake.busy && !intake.available.isEmpty { pendingFiles }
        if !intake.notice.isEmpty && !intake.working {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Label(intake.notice, systemImage: "checkmark.circle.fill").font(.subheadline).lineLimit(2)
                    Spacer(minLength: 3)
                    Button { intake.notice = "" } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("关闭提示")
                }
                if let item = store.file(intake.last) {
                    HStack(spacing: 12) {
                        if insert == nil && item.hasPages {
                            Button("开始批注", systemImage: "pencil.tip") { annotate(item) }
                                .disabled(preparing).buttonStyle(TaoButton(selected: true))
                        }
                        Button("打开原件", systemImage: "doc") { openMaterial(item) }
                    }.font(.footnote.weight(.semibold)).padding(.bottom, 10)
                }
            }.padding(.horizontal, 13)
            .background(colors.accent.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
        }
    }
    private var emptyState: some View {
        ContentUnavailableView {
            Label(
                filter.isEmpty && !archived ? "把资料放到这里" : "没有匹配的资料", systemImage: "tray.and.arrow.down"
            )
        } description: {
            Text("在「文件」中长按书本并拷贝，回到这里点「粘贴导入」。也可以直接拖入文件。")
        } actions: {
            Button("粘贴导入", systemImage: "doc.on.clipboard") { intake.paste(store) }.buttonStyle(
                TaoButton(selected: true))
            Button("文件列表空白？") { help = true }
        }
    }
    private var classicLibrary: some View {
        VStack(spacing: 0) {
            header
            notices
            if results.isEmpty {
                ScrollView {
                    emptyState
                }
            } else {
                List {
                    Section(archived ? "旧版收藏" : (category ?? "最近导入")) {
                        ForEach(results) { file in row(file) }
                    }
                }.listStyle(.plain)
            }
        }
    }
    private func resetFilters() {
        showImports = false
        expanded = nil
        archived = false
        filter = ""
        category = nil
    }
    private var pendingFiles: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("本机待收取 · \(intake.available.count) 份").font(.subheadline.bold())
                Spacer()
                if intake.available.count > 1 {
                    Button("全部收取") { intake.submit(intake.available, store: store) }.font(.caption)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(intake.available, id: \.self) { file in
                        Button {
                            intake.submit([file], store: store)
                        } label: {
                            Label(file.lastPathComponent, systemImage: "arrow.down.doc").lineLimit(1).frame(
                                maxWidth: 270)
                        }.font(.subheadline).buttonStyle(TaoButton(selected: true))
                    }
                }.padding(.vertical, 3)
            }
        }.padding(.horizontal)
    }
    private func openPicker(_ mode: DocumentAccess.Mode) {
        intake.picker.present(mode, intake: intake) { urls in
            if urls.count == 1, let url = urls.first, url.pathExtension.lowercased() == "taobackup" {
                chooseBackup(url)
            } else {
                resetFilters()
                intake.submit(urls, store: store)
            }
        }
    }
    private func chooseBackup(_ url: URL) {
        guard insert == nil, url.pathExtension.lowercased() == "taobackup" else {
            intake.errors = ["请从独立资料库选择 .taobackup 备份。"]
            return
        }
        // Hold the grant only. Asking for confirmation must not make a
        // second multi-GB copy or wait for a file provider to download it.
        restore = ScopedInput(url)
    }
    private var header: some View {
        VStack(spacing: 12) {
            HStack {
                Text("资料库").font(.title2.bold()).lineLimit(1)
                Spacer()
                Menu {
                    if archived || store.library.files.contains(where: { $0.archived }) {
                        Button(archived ? "全部资料" : "旧版收藏") {
                            archived.toggle()
                            category = nil
                        }
                    }
                    Button("直接打开文件", systemImage: "doc") { openPicker(.open) }
                    Button("导入文件夹", systemImage: "folder") { openPicker(.directory) }
                    Button("粘贴文件") { intake.paste(store) }
                    PhotosPicker(selection: $photo, matching: .images) { Label("相册", systemImage: "photo") }
                    if VNDocumentCameraViewController.isSupported {
                        Button("扫描", systemImage: "doc.viewfinder") { scanning = true }
                    }
                    if insert == nil { Button("恢复备份") { restoring = true } }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 24)
                }
                Button("导入", systemImage: "plus") { openPicker(.copy) }.buttonStyle(TaoButton(selected: true))
            }
            HStack {
                Image(systemName: "magnifyingglass")
                TextField("搜索资料和标签", text: $filter)
                if !filter.isEmpty {
                    Button {
                        filter = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain)
                }
            }.padding(11).background(colors.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button("粘贴导入", systemImage: "doc.on.clipboard") { intake.paste(store) }
                    Button("收取本机文件", systemImage: "tray") { intake.submit([intake.folder], store: store) }
                    Button("百度网盘 · 夸克", systemImage: "icloud.and.arrow.down") { help = true }
                    Button("全部") { resetFilters() }
                    ForEach(Set(store.library.files.map(\.category)).filter { !$0.isEmpty }.sorted(), id: \.self) {
                        folder in
                        Button(folder, systemImage: "folder") {
                            category = folder
                            archived = false
                        }
                        .buttonStyle(TaoButton(selected: category == folder))
                    }
                }.font(.footnote.weight(.medium)).padding(.vertical, 3)
            }
        }.padding(.horizontal).padding(.vertical, 10)
    }
    private func openMaterial(_ file: Material) {
        guard !preparing, reader == nil else { return }
        expanded = nil
        store.use(file.name, kind: .file)
        if let sideReader { sideReader(file) } else { reader = file }
    }

    private func row(_ file: Material, progress: Book? = nil) -> some View {
        let ext = Disk.url(file.file).pathExtension.uppercased()
        let details = [
            ext, file.pageCount.map { "\($0) 页" }, file.byteCount.map { LocalFiles.human($0) }, file.category,
            file.tags,
        ].compactMap { $0 }.filter { !$0.isEmpty }
        return HStack(spacing: 9) {
            Button {
                if style == .simple && insert == nil && file.hasPages {
                    if !preparing { expanded = nil; annotate(file) }
                } else { openMaterial(file) }
            } label: {
                HStack(spacing: 10) {
                    FileCover(file: file, height: 76)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(file.name).font(.body.weight(.medium)).lineLimit(2)
                        Text(details.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(2)
                        if let progress {
                            HStack(spacing: 5) {
                                Image(systemName: "bookmark.fill").font(.system(size: 10))
                                Text("上次批注到第 \(progress.current + 1) 页")
                            }.font(.caption.weight(.medium)).foregroundStyle(colors.ink.opacity(0.78)).lineLimit(1)
                        }
                        if let progress, progress.pages.count > 1 {
                            PageProgress(index: progress.current, count: progress.pages.count).frame(maxWidth: 188)
                        }
                        if let warning = file.warning { Text(warning).font(.caption).foregroundStyle(.secondary) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if insert == nil && file.preview.lowercased().hasSuffix(".pdf") {
                if style == .simple {
                    BarButton("学习", "pencil.tip") {
                        expanded = nil
                        annotate(file)
                    }.disabled(preparing)
                } else {
                    Button("学习") { annotate(file) }.font(.footnote.weight(.medium)).disabled(preparing)
                }
            }
            if style == .simple {
                BarButton(
                    expanded == file.id ? "收起" : "整理", expanded == file.id ? "chevron.up" : "slider.horizontal.3",
                    selected: expanded == file.id
                ) {
                    toggleOrganizing(file.id)
                }.accessibilityLabel((expanded == file.id ? "收起" : "整理") + "《" + file.name + "》")
            } else {
                Menu {
                    fileCommands(file)
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3).frame(width: 30, height: 40)
                }.buttonStyle(.borderless)
            }
        }.padding(.vertical, 6).listRowBackground(Color.clear)
    }
    private func toggleOrganizing(_ id: UUID) {
        guard !preparing, reader == nil else { return }
        showImports = false
        expanded = expanded == id ? nil : id
    }

    private func annotate(_ file: Material) {
        guard !preparing, reader == nil, store.writingID == nil else { return }
        preparing = true
        Task {
            defer { preparing = false }
            do {
                let book = try await store.notebook(for: file, page: nil)
                guard store.writingID == nil, store.tab == .library, reader == nil,
                      store.library.files.contains(where: { $0.id == file.id }) else { return }
                store.resume(book)
            } catch {
                intake.errors = [error.localizedDescription]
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
                TextField("文件夹名称", text: $file.category)
                TextField("标签", text: $file.tags)
                if file.archived { Button("移回资料库") { file.archived = false } }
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
struct Reader: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: Store
    var file: Material
    var insert: ((Citation) -> Void)?
    var closePane: (() -> Void)?
    var startPage: Int?
    @AppStorage("pdf.flow.v15") private var continuous = true
    @State private var thumbs = false
    @State private var finder = false
    @State private var zoom = 1.0
    @State private var marks: [Int] = []
    var startWriting: ((Book) -> Void)?
    @State private var prior: Int?
    @State private var seeking: Int?
    @State private var checkingDocument = true
    @State private var positionWrite: Task<Void, Never>?
    @State private var loading = false
    @State private var problem = ""
    var backToFiles: (() -> Void)?
    @State private var pinForm = false
    @State private var pendingPin: Element?
    @State private var pdf: PDFDocument?
    @State private var index = 0
    @State private var crop = false
    @State private var original = false
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if let backToFiles {
                    Button("资料库", systemImage: "chevron.left", action: backToFiles)
                }
                Text(file.name).font(.headline).lineLimit(1).frame(maxWidth: .infinity)
                if file.pdf != nil && pdf != nil {
                    Button(original ? "分页" : "原件") { original.toggle() }
                }
                Button("关闭") {
                    if let closePane { closePane() } else { dismiss() }
                }
            }.buttonStyle(TaoButton()).padding(.horizontal, 10).padding(.top, 8)
            Divider()
            if let pdf, !original {
                readingTools
                PDFReader(document: pdf, index: $index, zoom: $zoom, continuous: continuous, thumbnails: thumbs)
                    .readingTint(.pdf)
                    .overlay {
                        PageRail(index: index, count: pdf.pageCount, preview: { n in
                            PageHint(file: file.preview, page: n, star: marks.contains(n))
                        }, go: go)
                    }
                pageControls(pdf.pageCount)
            } else if checkingDocument {
                ProgressView("正在打开资料…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Preview(url: Disk.url(file.file))
            }
            if insert != nil && !checkingDocument { citationBar }
        }.padding(.bottom, 8).readingTint(.whole)
            .task(id: file.preview) { await openDocument() }
            .onDisappear { positionWrite?.cancel(); remember() }
            .onChange(of: index) { _, _ in rememberAfterInteraction() }
            .onChange(of: marks) { _, _ in remember() }
            .onChange(of: zoom) { _, _ in rememberAfterInteraction() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in remember() }
            .sheet(isPresented: $finder) {
                if let pdf {
                    PageFinder(pdf: pdf, index: Binding(get: { index }, set: go), marks: marks, file: Disk.url(file.preview))
                }
            }
            .alert("无法开始批注", isPresented: Binding(get: { !problem.isEmpty }, set: { _ in problem = "" })) {
                Button("知道了") {}
            } message: {
                Text(problem)
            }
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

    private func openDocument() async {
        guard pdf == nil else { return }
        let url = Disk.url(file.preview)
        defer { checkingDocument = false }
        guard url.pathExtension.lowercased() == "pdf" else { return }
        let source = await Task.detached(priority: .userInitiated) { OpenPDF(url) }.value
        guard !Task.isCancelled, let doc = source?.document else { return }
        let current = store.file(file.id) ?? file
        index = PageDestination.safe(startPage ?? current.readingIndex ?? 0, count: doc.pageCount)
        marks = (current.bookmarks ?? []).filter { $0 >= 0 && $0 < doc.pageCount }
        zoom = current.zoom ?? 1
        pdf = doc
    }

    private func go(_ target: Int) {
        if abs(target - index) > 1 { prior = index }
        index = target
    }
    private func rememberAfterInteraction() {
        positionWrite?.cancel()
        positionWrite = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
            if !Task.isCancelled { remember() }
            positionWrite = nil
        }
    }
    private func remember() {
        guard pdf != nil, let i = store.library.files.firstIndex(where: { $0.id == file.id }) else { return }
        var m = store.library.files[i]
        if m.readingIndex == index && m.bookmarks == marks && m.zoom == zoom { return }
        m.readingIndex = index
        m.bookmarks = marks
        m.zoom = zoom
        store.library.files[i] = m
    }
    private var readingTools: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                if insert == nil {
                    Button(loading ? "打开中" : "写批注", systemImage: "pencil.tip") {
                        loading = true
                        Task {
                            defer { loading = false }
                            do {
                                let book = try await store.notebook(for: file, page: index)
                                startWriting?(book)
                            } catch {
                                problem = error.localizedDescription
                            }
                        }
                    }.buttonStyle(TaoButton(selected: true)).disabled(loading)
                }
                Button("目录", systemImage: "list.bullet") { finder = true }
                Button {
                    if marks.contains(index) { marks.removeAll { $0 == index } } else { marks.append(index) }
                } label: {
                    Image(systemName: marks.contains(index) ? "bookmark.fill" : "bookmark")
                }.accessibilityLabel("切换书签")
                Button("缩略图") { thumbs.toggle() }.buttonStyle(TaoButton(selected: thumbs))
                Button(continuous ? "连续" : "单页") { continuous.toggle() }
                Button("原件分享") { store.presentShare([Disk.url(file.file)]) }
                Button("打印") { store.printDocument(Disk.url(file.preview)) }
            }.font(.footnote.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 2)
        }
    }
    private func pageControls(_ count: Int) -> some View {
        let position = Binding<Double>(
            get: { Double(seeking ?? index) },
            set: { seeking = PageDestination.safe(Int($0), count: count) })
        let back = prior.flatMap { n -> ReturnTarget? in
            guard n != index else { return nil }
            return ReturnTarget(index: n) { index = n; prior = nil }
        }
        return HStack(spacing: 4) {
            Button { index = max(0, index - 1) } label: {
                Image(systemName:"chevron.left").frame(width:38,height:44)
            }.disabled(index == 0).accessibilityLabel("上一页")
            if count > 1 {
                Slider(value: position, in: 0...Double(max(1, count - 1)), step: 1, onEditingChanged: { editing in
                    if !editing, let n = seeking { seeking = nil; go(n) }
                })
                .accessibilityLabel("浏览页码")
                .accessibilityAdjustableAction { go(PageDestination.safe(index + ($0 == .increment ? 1 : -1), count: count)) }
            }
            JumpField(index: seeking ?? index, count: count, back: back, go: go)
            Button { index = min(count - 1, index + 1) } label: {
                Image(systemName:"chevron.right").frame(width:38,height:44)
            }.disabled(index + 1 >= count).accessibilityLabel("下一页")
        }.buttonStyle(.plain).padding(.horizontal, 9).surfaceFinish(radius: 21).padding(.horizontal,10)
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

extension LibraryView {
    fileprivate var modernLibrary: some View {
        GeometryReader { space in
            let wide = space.size.width >= 648
            let entries = results
            let links = insert == nil ? store.library.annotationsByFile : [:]
            let offered = insert == nil && space.size.width >= 331
            let grid = offered && (presentation == "covers" || (presentation == "auto" && wide))
            let columns = max(2, min(5, Int((space.size.width - (wide ? 48 : 16)) / 182)))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Text("资料库").font(space.size.width < 365 ? .title2.bold() : .largeTitle.bold())
                            .lineLimit(1).minimumScaleFactor(0.75)
                        Spacer(minLength: 0)
                        BarButton(
                            showImports ? "收起" : "导入方式", showImports ? "chevron.up" : "square.and.arrow.down",
                            selected: showImports
                        ) {
                            expanded = nil
                            showImports.toggle()
                        }
                        Button("导入", systemImage: "plus") {
                            showImports = false
                            openPicker(.copy)
                        }.buttonStyle(TaoButton(selected: true)).font(.subheadline.bold())
                    }.padding(.top, wide ? 22 : 12)
                    if showImports {
                        InlineGrid(minimum: 114) {
                            Button("直接打开", systemImage: "doc") {
                                showImports = false
                                openPicker(.open)
                            }
                            Button("导入文件夹", systemImage: "folder") {
                                showImports = false
                                openPicker(.directory)
                            }
                            PhotosPicker(selection: $photo, matching: .images) {
                                Label("相册", systemImage: "photo")
                            }
                            if VNDocumentCameraViewController.isSupported {
                                Button("扫描", systemImage: "doc.viewfinder") {
                                    showImports = false
                                    scanning = true
                                }
                            }
                            if insert == nil {
                                Button("恢复备份", systemImage: "externaldrive") {
                                    showImports = false
                                    restoring = true
                                }
                            }
                            if archived || store.library.files.contains(where: { $0.archived }) {
                                Button(archived ? "全部资料" : "旧版收藏", systemImage: "archivebox") {
                                    showImports = false
                                    archived.toggle()
                                    category = nil
                                    filter = ""
                                }
                            }
                        }.padding(.bottom, 4)
                    }
                    StudySearch(text: $filter, prompt: "搜索资料、文件夹和标签")
                    if showImports { HStack(spacing: 1) {
                        importShortcut("粘贴导入", "doc.on.clipboard", wide) { intake.paste(store) }
                        Divider()
                        importShortcut("收取本机文件", "tray", wide) { intake.submit([intake.folder], store: store) }
                        Divider()
                        importShortcut("百度网盘 · 夸克", "icloud.and.arrow.down", wide) { help = true }
                    }.frame(height: wide ? 52 : 61).surfaceFinish(radius: 19) }
                    notices
                    if !folders.isEmpty {
                        ChoiceStrip(choices: [nil] + folders.map(Optional.some), selection: $category) {
                            $0 ?? "全部文件夹"
                        }
                    }
                    HStack {
                        Text(archived ? "旧版收藏" : (category ?? "最近导入")).font(.headline)
                        Text(String(entries.count)).monospacedDigit().foregroundStyle(.secondary)
                        Spacer()
                        if archived || !filter.isEmpty || category != nil {
                            Button("查看全部") { resetFilters() }.buttonStyle(.plain).font(.subheadline).frame(
                                minHeight: 44)
                        }
                        if offered {
                            BarButton(grid ? "列表" : "封面", grid ? "list.bullet" : "square.grid.2x2") {
                                presentation = grid ? "list" : "covers"
                                expanded = nil
                            }
                        }
                    }.padding(.top, 2)
                    if entries.isEmpty {
                        emptyState
                    } else if grid {
                        coverRows(entries, links: links, columns: columns)
                    } else {
                        ForEach(entries) { file in
                            VStack(spacing: 8) {
                                row(file, progress: links[file.id])
                                if expanded == file.id {
                                    organizationBar(file)
                                }
                                Divider()
                            }
                        }
                    }
                }
                .frame(maxWidth: 1060).padding(.horizontal, wide ? 32 : (space.size.width < 400 ? 12 : 19))
                .padding(.bottom, 28).frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively)
                .onChange(of: filter) { _, _ in expanded = nil }
                .onChange(of: category) { _, _ in expanded = nil }
        }
    }

    @ViewBuilder fileprivate func coverRows(_ entries: [Material], links: [UUID: Book], columns: Int) -> some View {
        ForEach(MaterialRow.split(entries, columns: columns)) { group in
            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(group.items) { file in
                        MaterialCard(
                            file: file, progress: links[file.id], selected: expanded == file.id, blocked: preparing,
                            read: { openMaterial(file) },
                            write: { expanded = nil; annotate(file) },
                            organize: { toggleOrganizing(file.id) }
                        ).frame(maxWidth: .infinity)
                    }
                    ForEach(0..<(columns - group.items.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                    }
                }
                if let selected = group.items.first(where: { $0.id == expanded }) {
                    if let warning = selected.warning {
                        Text(warning).font(.footnote).foregroundStyle(.secondary)
                    }
                    organizationBar(selected)
                }
            }
        }
    }

    fileprivate var folders: [String] {
        Set(store.library.files.map(\.category)).filter { !$0.isEmpty }.sorted()
    }

    fileprivate func importShortcut(
        _ title: String, _ symbol: String, _ wide: Bool, _ action: @escaping () -> Void
    ) -> some View {
        let layout = wide ? AnyLayout(HStackLayout(spacing: 7)) : AnyLayout(VStackLayout(spacing: 5))
        return Button {
            showImports = false
            action()
        } label: {
            layout {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                Text(title).font(wide ? .subheadline.weight(.medium) : .caption.weight(.medium)).lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    // One stable surface for the row. Inserting or removing a group of
    // interactive glass backgrounds inside a lazy grid isn't needed here.
    private func organizationBar(_ file: Material) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 6) {
            fileCommands(file)
        }
        .buttonStyle(OrganizationAction())
        .padding(6)
        .background(colors.bar, in: RoundedRectangle(cornerRadius: 18))
        .padding(.bottom, 6)
        .id(file.id)
    }

    @ViewBuilder fileprivate func fileCommands(_ file: Material) -> some View {
        if file.hasPages && insert == nil && style == .simple {
            Button("阅读原件", systemImage: "doc.text") {
                expanded = nil
                openMaterial(file)
            }.accessibilityIdentifier("material.read")
        }
        Button("资料与文件夹", systemImage: "folder") {
            expanded = nil
            editing = file
        }
        Button("重建预览", systemImage: "arrow.clockwise") {
            expanded = nil
            Task { await intake.preview(file, store: store) }
        }
        Button("隔空投送", systemImage: "airplayaudio") {
            expanded = nil
            store.sendMaterial(file)
        }
        Button("分享原件", systemImage: "square.and.arrow.up") {
            expanded = nil
            store.presentShare([Disk.url(file.file)])
        }
        if insert == nil {
            Button("删除", systemImage: "trash", role: .destructive) {
                expanded = nil
                deleting = file
            }
        }
    }
}

private struct OrganizationAction: ButtonStyle {
    @Environment(\.palette) private var colors
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(configuration.role == .destructive ? Color.red : colors.accent)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(colors.accent.opacity(configuration.isPressed ? 0.14 : 0.04),
                        in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
    }
}
