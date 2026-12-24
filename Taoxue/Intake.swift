import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct FileSourcePicker: UIViewControllerRepresentable {
    let folder: Bool
    var compatibility = false
    var picked: ([URL]) -> Void
    class Handler: NSObject, UIDocumentPickerDelegate {
        let callback: ([URL]) -> Void
        init(_ callback: @escaping ([URL]) -> Void) { self.callback = callback }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            callback(urls)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { callback([]) }
    }
    func makeCoordinator() -> Handler { Handler(picked) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(
            forOpeningContentTypes: folder ? [.folder] : (compatibility ? [.data, .pdf, .text, .image] : [.item]),
            asCopy: compatibility)
        vc.delegate = context.coordinator
        vc.allowsMultipleSelection = !folder
        vc.shouldShowFileExtensions = true
        return vc
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
}

@MainActor final class Intake: ObservableObject {
    @Published var activity = ""
    @Published var fraction: Double?
    @Published var notice = ""
    @Published var errors: [String] = []
    @Published var last: UUID?
    @Published var working = false
    private var retryURLs: [URL] = []
    var canRetry: Bool { !retryURLs.isEmpty }
    var folder: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    private let guide = "涛学收件说明.txt"
    private let guideContent = Data("在这里放入资料原件，回到涛学的资料库，点「收取本机文件」。确认资料可打开后才清理本目录。".utf8)
    func prepareFolder() {
        let url = folder.appendingPathComponent(guide)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? guideContent.write(to: url, options: .withoutOverwriting)
    }
    private func inboxStamp(_ url: URL) -> String? {
        guard url.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path,
            let fields = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
            let date = fields.contentModificationDate, let bytes = fields.fileSize
        else { return nil }
        return String(bytes) + "-" + String(date.timeIntervalSince1970)
    }
    func retry(_ store: Store) { submit(retryURLs, store: store) }
    func submit(_ urls: [URL], store: Store) {
        guard !urls.isEmpty else { return }
        Task { await collect(urls, store: store) }
    }
    private func children(_ url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        )
        .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
    private var queue: [URL] = []
    func collect(_ urls: [URL], store: Store) async {
        guard store.loaded else { return }
        queue += urls
        if working { return }
        working = true
        errors = []
        notice = ""
        retryURLs = []
        defer {
            working = false
            activity = ""
            fraction = nil
        }
        var done = 0
        var skipped = 0
        let key = "inbox.received.v1"
        var stamps = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        while !queue.isEmpty {
            let root = queue.removeFirst()
            let access = root.startAccessingSecurityScopedResource()
            defer { if access { root.stopAccessingSecurityScopedResource() } }
            do {
                let files =
                    try root.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
                    ? children(root) : [root]
                if files.isEmpty { errors.append("这里没有文件。请先将资料存入所选文件夹。") }
                for url in files {
                    let stamp = inboxStamp(url)
                    if stamp != nil, url.lastPathComponent == guide,
                        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) == guideContent.count,
                        (try? Data(contentsOf: url)) == guideContent
                    {
                        continue
                    }
                    if let stamp, root != url, let recorded = stamps[url.lastPathComponent],
                        recorded.hasPrefix(stamp + "|"),
                        let id = UUID(uuidString: String(recorded.suffix(36))), let item = store.file(id),
                        FileManager.default.fileExists(atPath: Disk.url(item.file).path)
                    {
                        skipped += 1
                        continue
                    }
                    let ext = url.pathExtension.lowercased()
                    activity = "正在接收 " + url.lastPathComponent
                    fraction = nil
                    do {
                        if ext == "taobackup" {
                            errors.append("整库备份请从独立资料库的「恢复备份」打开。")
                            continue
                        }
                        if ext == "taoxue" {
                            try await store.receive(url, backup: false)
                            if let item = store.received?.material { last = item.id }
                        } else {
                            let item = try await copy(url)
                            store.library.files.insert(item, at: 0)
                            store.flush()
                            guard store.lastSaveOK else {
                                errors.append("索引写入失败，原件已保留。请检查剩余空间。")
                                continue
                            }
                            try? FileManager.default.removeItem(at: LocalFiles.pending(item))
                            if let stamp {
                                stamps[url.lastPathComponent] = stamp + "|" + item.id.uuidString
                                UserDefaults.standard.set(stamps, forKey: key)
                            }
                            last = item.id
                            activity = "已保存，正在准备预览"
                            fraction = nil
                            await preview(item, store: store)
                        }
                        done += 1
                        notice = "已保存到本机 · \(done) 份"
                    } catch {
                        errors.append(url.lastPathComponent + " · " + error.localizedDescription)
                        retryURLs.append(url)
                    }
                }
            } catch {
                errors.append(error.localizedDescription)
                retryURLs.append(root)
            }
        }
        if skipped > 0 { notice += (done == 0 ? "" : " · ") + "已收取过 \(skipped) 份" }
        if skipped == 0, done == 0, errors.isEmpty { errors = ["收件夹暂时为空。请从网盘下载资料原件并存到「涛学」文件夹。"] }
    }
    private func copy(_ url: URL) async throws -> Material {
        let report: @Sendable (Int64, Int64) -> Void = { [weak self] amount, total in
            Task { @MainActor in
                guard let self, self.working else { return }
                self.activity = url.lastPathComponent + " · " + LocalFiles.human(amount)
                self.fraction = total > 0 ? min(1, Double(amount) / Double(total)) : nil
            }
        }
        return try await Task.detached(priority: .userInitiated) {
            let coordinator = NSFileCoordinator(filePresenter: nil)
            var issue: NSError?
            var result: Result<Material, Error>?
            coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &issue) { local in
                result = Result {
                    try LocalFiles.stage(
                        local, title: url.deletingPathExtension().lastPathComponent, progress: report)
                }
            }
            if let issue { throw issue }
            guard let result else { throw Failure.format }
            return try result.get()
        }.value
    }
    func preview(_ item: Material, store: Store) async {
        var updated = item
        let ext = Disk.url(item.file).pathExtension.lowercased()
        updated.warning = nil
        if ext != "pdf", item.pdf == nil {
            let converted = await Import.material(item.name, file: item.file)
            updated.pdf = converted.pdf
            if updated.pdf == nil { updated.warning = "原件已保存，可用系统预览。需要批注时请转为 PDF。" }
        }
        let source = Disk.url(updated.preview)
        if source.pathExtension.lowercased() == "pdf" {
            let count = await Task.detached(priority: .utility) { () -> Int in
                guard let pdf = PDFDocument(url: source) else { return 0 }
                return pdf.isLocked ? -1 : pdf.pageCount
            }.value
            if count > 0 {
                updated.pageCount = count
            } else {
                updated.warning = count < 0 ? "原件已保存，需先解除 PDF 密码保护。" : "原件已保存，未能读取 PDF，请检查文件。"
            }
        }
        guard let i = store.library.files.firstIndex(where: { $0.id == item.id }) else { return }
        var result = store.library.files[i]
        result.pdf = updated.pdf
        result.pageCount = updated.pageCount
        result.warning = updated.warning
        store.library.files[i] = result
        store.flush()
    }

    /// NSItemProvider removes its temporary URL as soon as the callback returns.
    func drop(_ providers: [NSItemProvider], store: Store) {
        guard !providers.isEmpty else {
            errors = ["尚未复制文件。请先在文件 App 中选中资料并拷贝。"]
            return
        }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { raw, err in
                    let value =
                        (raw as? URL) ?? (raw as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                    Task { @MainActor in
                        if let value, value.isFileURL {
                            self.submit([value], store: store)
                        } else {
                            self.errors.append(err?.localizedDescription ?? "请先下载文件，再拖入。")
                        }
                    }
                }
                continue
            }
            guard
                let type = provider.registeredTypeIdentifiers.first(where: {
                    UTType($0)?.conforms(to: .data) == true
                })
            else {
                errors.append("未找到文件，请在网盘中选择原文件。")
                continue
            }
            let hint = provider.suggestedName
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, err in
                do {
                    guard let url else { throw err ?? Failure.format }
                    var name = hint ?? url.lastPathComponent
                    if (name as NSString).pathExtension.isEmpty {
                        name += "." + (UTType(type)?.preferredFilenameExtension ?? "bin")
                    }
                    let temp = try Disk.temp(name)
                    try FileManager.default.copyItem(at: url, to: temp)
                    Task { @MainActor in self.submit([temp], store: store) }
                } catch {
                    Task { @MainActor in self.errors.append(error.localizedDescription) }
                }
            }
        }
    }
}

struct ImportHelp: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    @EnvironmentObject var intake: Intake
    @State private var picking = false
    var body: some View {
        NavigationStack {
            List {
                Section("百度网盘与夸克网盘") {
                    Button("从系统文件位置复制", systemImage: "doc.on.doc") { picking = true }
                    Button("收取已下载到涛学的文件", systemImage: "tray.and.arrow.down") {
                        intake.submit([intake.folder], store: store)
                        dismiss()
                    }
                    Text("在网盘里先下载原文件，点「更多」里的「用其他应用打开」或「发送文件」，选择涛学。请发送文件本身，分享链接无法直接导入。")
                    Text("如果菜单里没有涛学，点「存储到文件」，选择「我的 iPad」或「我的 iPhone」下的「涛学」。回来点「收取本机文件」。")
                    Text("若网盘提供系统文件位置，可以在「文件 → 浏览 → … → 编辑」启用它，然后从涛学点「导入」。各网盘的菜单因版本而异。")
                }
                Section("系统文件列表空白") {
                    Text("先单独打开苹果「文件」并按系统提示解锁。点「浏览」展开位置，选择下载项或 iCloud 云盘，确认能看到原文件。")
                    Text("也可在 iPad 分屏时把下载好的文件拖到资料库，或复制文件后点「… → 粘贴文件」。")
                }
                Section("保存在这台设备") {
                    Text("「收取本机文件」会复制涛学文件夹顶层的文件。会跳过名称、大小和修改时间都没变化的普通资料。要重新导入单个文件，请点「导入」。确认能打开后可自行清理收件目录。")
                }
            }.sheet(isPresented: $picking) {
                FileSourcePicker(folder: false, compatibility: true) { urls in
                    picking = false
                    guard !urls.isEmpty else { return }
                    intake.submit(urls, store: store)
                    dismiss()
                }
            }.navigationTitle("导入帮助").navigationBarTitleDisplayMode(.inline).toolbar { Button("完成") { dismiss() } }
        }
    }
}
