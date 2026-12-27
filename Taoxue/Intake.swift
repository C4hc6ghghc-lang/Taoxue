import PDFKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor final class Intake: ObservableObject {
    @Published var activity = ""
    @Published var fraction: Double?
    @Published var notice = ""
    @Published var errors: [String] = []
    @Published var last: UUID?
    @Published var working = false
    @Published private var waiting = Set<UUID>()
    var busy: Bool { working || !waiting.isEmpty || !queue.isEmpty }
    @Published var available: [URL] = []
    private var discovery: Task<Void, Never>?
    private var delivery: Task<Void, Never>?
    private weak var receipt: UIViewController?
    let picker = DocumentAccess()
    private var retryURLs: [URL] = []
    var canRetry: Bool { !retryURLs.isEmpty }
    var folder: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    var inbox: URL { folder.appendingPathComponent("Inbox", isDirectory: true) }
    private let guide = "涛学收件说明.txt"
    private let guideContent = Data("在这里放入资料原件，回到涛学的资料库，点「收取本机文件」。确认资料可打开后才清理本目录。".utf8)
    func prepareFolder() {
        let url = folder.appendingPathComponent(guide)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? guideContent.write(to: url, options: .withoutOverwriting)
    }
    private func inboxStamp(_ url: URL) -> String? {
        guard localKey(url) != nil,
            let fields = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
            let date = fields.contentModificationDate, let bytes = fields.fileSize
        else { return nil }
        return String(bytes) + "-" + String(date.timeIntervalSince1970)
    }
    private func localKey(_ url: URL) -> String? {
        let parent = url.deletingLastPathComponent().standardizedFileURL.path
        if parent == folder.standardizedFileURL.path { return url.lastPathComponent }
        if parent == inbox.standardizedFileURL.path { return "Inbox/" + url.lastPathComponent }
        return nil
    }
    private func known(_ url: URL, stamps: [String: String], store: Store) -> TransferReceipt? {
        guard let key = localKey(url), let stamp = inboxStamp(url), let recorded = stamps[key],
            recorded.hasPrefix(stamp + "|"), let id = UUID(uuidString: String(recorded.suffix(36)))
        else { return nil }
        if recorded == stamp + "|note|" + id.uuidString {
            guard let book = store.library.books.first(where: { $0.id == id && !$0.archived }) else {
                return nil
            }
            return TransferReceipt(book: book, material: nil, existing: true)
        }
        // Preserve pre-2.0 material stamps in Documents and Documents/Inbox.
        guard recorded == stamp + "|" + id.uuidString,
            let item = store.library.files.first(where: { $0.id == id }),
            FileManager.default.fileExists(atPath: Disk.url(item.file).path)
        else { return nil }
        return TransferReceipt(book: nil, material: item, existing: true)
    }
    private func isGuide(_ url: URL) -> Bool {
        localKey(url) == guide && (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) == guideContent.count
            && (try? Data(contentsOf: url)) == guideContent
    }
    // Inspect only our own Documents and the system's incoming copies. Do not
    // crawl private folders or import files automatically on every foreground.
    func inspect(_ store: Store) {
        discovery?.cancel()
        let places = [folder, inbox]
        discovery = Task {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard !busy, store.loaded else { return }
            let urls = await Task.detached(priority: .utility) {
                places.flatMap { (try? Self.children($0)) ?? [] }
            }.value
            guard !Task.isCancelled, !busy else { return }
            let stamps = UserDefaults.standard.dictionary(forKey: "inbox.received.v1") as? [String: String] ?? [:]
            available = urls.filter {
                !isGuide($0) && $0.pathExtension.lowercased() != "taobackup"
                    && known($0, stamps: stamps, store: store) == nil
            }
        }
    }
    func showReceipt(store: Store) {
        delivery?.cancel()
        delivery = Task { @MainActor in
            for _ in 0..<40 {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
                if receipt?.presentingViewController != nil { return }
                guard let host = frontController(), !host.isBeingPresented, host.transitionCoordinator == nil,
                    !(host is UIAlertController)
                else { continue }
                if let system = host as? UIDocumentPickerViewController {
                    system.dismiss(animated: true)
                    continue
                }
                let content = IncomingReceipt { [weak self, weak store] book in
                    self?.receipt?.dismiss(animated: true) {
                        if let book { store?.resume(book) }
                    }
                }.environmentObject(store).environmentObject(self).themed(store.library.preferences.look)
                    .environment(\.locale, Locale(identifier: "zh_CN")).preferredColorScheme(.light)
                let controller = UIHostingController(rootView: content)
                controller.modalPresentationStyle = .pageSheet
                controller.sheetPresentationController?.detents = [.medium(), .large()]
                receipt = controller
                host.present(controller, animated: true)
                return
            }
        }
    }

    func retry(_ store: Store) { submit(retryURLs, store: store) }
    private var queue: [ScopedInput] = []
    func submit(_ urls: [URL], store: Store) {
        enqueue(urls.map { ScopedInput($0) }, store: store)
    }
    private func enqueue(_ inputs: [ScopedInput], store: Store) {
        guard !inputs.isEmpty else {
            errors = ["没有收到文件，请在「文件」里拷贝原件。"]
            return
        }
        queue += inputs
        if !working { Task { await drain(store) } }
    }
    nonisolated private static func children(_ url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        )
        .filter {
            guard let v = try? $0.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else {
                return false
            }
            return v.isRegularFile == true && v.isSymbolicLink != true
        }
        .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }
    func collect(_ urls: [URL], store: Store) async {
        queue += urls.map { ScopedInput($0) }
        await drain(store)
    }
    private func drain(_ store: Store, continuing: Bool = false) async {
        guard store.loaded, !working, !queue.isEmpty else { return }
        working = true
        if !continuing {
            last = nil
            errors = []
            notice = ""
            retryURLs = []
        }
        defer {
            working = false
            activity = ""
            fraction = nil
            inspect(store)
        }
        var done = 0
        var skipped = 0
        let key = "inbox.received.v1"
        var stamps = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        while !queue.isEmpty {
            let input = queue.removeFirst()
            let root = input.url
            defer { withExtendedLifetime(input) {} }
            activity = "正在读取 " + root.lastPathComponent
            fraction = nil
            do {
                let isBox = root.standardizedFileURL == folder.standardizedFileURL
                let files = try await Task.detached(priority: .userInitiated) { () throws -> [URL] in
                    if isBox {
                        let inbox = root.appendingPathComponent("Inbox", isDirectory: true)
                        return try Self.children(root) + ((try? Self.children(inbox)) ?? [])
                    }
                    if (try? root.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                        return try Self.children(root)
                    }
                    return [root]
                }.value
                if files.isEmpty { errors.append("这个文件夹里没有可读取的文件。请先下载原件。") }
                for url in files {
                    if isGuide(url) { continue }
                    let stamp = inboxStamp(url)
                    if let existing = known(url, stamps: stamps, store: store) {
                        last = existing.material?.id
                        if root == url && url.pathExtension.lowercased() == "taoxue" {
                            store.received = existing
                        }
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
                            let receipt = try await store.receiveBook(url) { [weak self] done, total in
                                guard total > 0, done == total || done % (8 << 20) < (1 << 20) else { return }
                                Task { @MainActor in
                                    guard let self, self.working else { return }
                                    self.fraction = Double(done) / Double(total)
                                }
                            }
                            last = receipt.material?.id
                            if let stamp, let localName = localKey(url) {
                                if let book = receipt.book {
                                    stamps[localName] = stamp + "|note|" + book.id.uuidString
                                } else if let item = receipt.material {
                                    stamps[localName] = stamp + "|" + item.id.uuidString
                                }
                                UserDefaults.standard.set(stamps, forKey: key)
                            }
                            if input.temporary && root == url { try? FileManager.default.removeItem(at: root) }
                        } else {
                            let item = try await copy(url)
                            store.library.files.insert(item, at: 0)
                            store.flush()
                            guard store.lastSaveOK else {
                                errors.append("索引写入失败，原件已保留。请检查剩余空间。")
                                continue
                            }
                            try? FileManager.default.removeItem(at: LocalFiles.pending(item))
                            if let stamp, let localName = localKey(url) {
                                stamps[localName] = stamp + "|" + item.id.uuidString
                                UserDefaults.standard.set(stamps, forKey: key)
                            }
                            last = item.id
                            if input.temporary && root == url { try? FileManager.default.removeItem(at: root) }
                            activity = "已保存「" + item.name + "」，正在准备预览"
                            fraction = nil
                            await preview(item, store: store)
                        }
                        done += 1
                        notice =
                            done == 1
                            ? "已保存「" + url.deletingPathExtension().lastPathComponent + "」" : "已保存到本机 · \(done) 份"
                    } catch {
                        errors.append(
                            url.lastPathComponent + " · " + error.localizedDescription
                                + " 可改用「粘贴导入」或存到「我的 iPad → 涛学」。")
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
            try ProviderAccess.read(url) { local in
                try LocalFiles.stage(local, title: url.deletingPathExtension().lastPathComponent, progress: report)
            }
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

    func paste(_ store: Store) {
        drop(UIPasteboard.general.itemProviders, store: store)
    }
    func drop(_ providers: [NSItemProvider], store: Store) {
        guard !providers.isEmpty else {
            errors = ["没有读到文件。请在「文件」长按书本点「拷贝」，回来点「粘贴导入」并允许粘贴。"]
            return
        }
        if !busy {
            errors = []
            notice = ""
            retryURLs = []
            last = nil
        }
        for provider in providers {
            let token = UUID()
            waiting.insert(token)
            let timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(90)) } catch { return }
                guard let self, self.waiting.remove(token) != nil else { return }
                self.errors.append("有文件未能按时传到涛学。请把原件存到本机「涛学」文件夹，然后点「收取本机文件」。")
            }
            ProviderFile.read(provider) { [weak self, weak store] result in
                Task { @MainActor in
                    timeout.cancel()
                    guard let self, let store, self.waiting.remove(token) != nil else {
                        if case .success(let file) = result, file.temporary {
                            try? FileManager.default.removeItem(at: file.url)
                        }
                        return
                    }
                    switch result {
                    case .success(let file):
                        self.queue.append(file)
                        await self.drain(store, continuing: true)
                    case .failure(let issue):
                        self.errors.append("有文件未能粘贴。请确认拷贝了书本原件并允许粘贴。" + issue.localizedDescription)
                    }
                }
            }
        }
    }
}

struct ImportHelp: View {
    @Environment(\.taoStyle) private var style
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    @EnvironmentObject var intake: Intake

    var body: some View {
        NavigationStack {
            List {
                Section("百度网盘与夸克网盘") {
                    Button("从系统文件位置复制", systemImage: "doc.on.doc") {
                        intake.picker.present(.copy, intake: intake) { [weak intake] urls in
                            intake?.submit(urls, store: store)
                            dismiss()
                        }
                    }
                    Button("收取已下载到涛学的文件", systemImage: "tray.and.arrow.down") {
                        intake.submit([intake.folder], store: store)
                        dismiss()
                    }
                    Text("在网盘里先下载原文件，点「更多」里的「用其他应用打开」或「发送文件」，选择涛学。请发送文件本身，分享链接无法直接导入。")
                    Text("如果菜单里没有涛学，点「存储到文件」，选择「我的 iPad」或「我的 iPhone」下的「涛学」。回来点「收取本机文件」。")
                    Text("若网盘提供系统文件位置，可以在「文件 → 浏览 → … → 编辑」启用它，然后从涛学点「导入」。各网盘的菜单因版本而异。")
                }
                Section("系统文件列表空白") {
                    Text("点左上角 × 退出。单独打开苹果「文件」，长按书本选「拷贝」。回到涛学资料库，点「粘贴导入」，按提示允许粘贴。")
                    Text(
                        style == .simple
                            ? "也可在 iPad 分屏时把书拖到资料库。点「导入方式」中的「导入文件夹」，进入要收取的目录后点「打开」。"
                            : "也可在 iPad 分屏时把书拖到资料库。整批收取请从「…」选「导入文件夹」，进入要收取的目录后点「打开」。")
                }
                Section("保存在这台设备") {
                    Text("「收取本机文件」会复制涛学文件夹顶层的文件。会跳过名称、大小和修改时间都没变化的普通资料。要重新导入单个文件，请点「导入」。确认能打开后可自行清理收件目录。")
                }
            }.navigationTitle("导入帮助").navigationBarTitleDisplayMode(.inline).toolbar { Button("完成") { dismiss() } }
        }
    }
}
