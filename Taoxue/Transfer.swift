import PDFKit
import Photos
import PhotosUI
import QuickLook
import SwiftUI
import UIKit
import VisionKit
import WebKit

extension Store {
    func presentShare(_ urls: [URL], temporary: Bool = false) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard
            var host = scenes.first(where: { $0.activationState == .foregroundActive })?.keyWindow?
                .rootViewController
        else {
            if temporary { Disk.cleanupTemporary(urls) }
            error = "分享时请让涛学停留在前台。"
            return
        }
        while let current = host.presentedViewController { host = current }
        let panel = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        if temporary {
            panel.completionWithItemsHandler = { _, _, _, _ in Disk.cleanupTemporary(urls) }
        }
        if let popover = panel.popoverPresentationController {
            popover.sourceView = host.view
            popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        host.present(panel, animated: true)
    }
}
enum Output: String, CaseIterable {
    case pdf, png, jpg, docx, txt, taoxue
    var title: String {
        switch self {
        case .taoxue: "可编辑源文件"
        case .docx: "Word · 图文版"
        case .txt: "TXT · 文字与标签"
        default: rawValue.uppercased()
        }
    }
    func make(_ book: Book, in library: Library, report: Package.Report = { _, _ in }) throws -> [URL] {
        if self == .taoxue { return [try Package.write(library, book: book, report: report)] }
        if self == .pdf {
            guard !book.pages.isEmpty else { throw Failure.format }
            return [try StudyPDF.write(book, in: library, plan: PDFPlan(indices: 0...(book.pages.count - 1))) {
                try report(Int64($0), Int64(book.pages.count))
            }]
        }
        let perPage = self == .png || self == .jpg
        let title = String(book.displayTitle.prefix(42))
        let url = try Disk.temp(title + (perPage ? "-1." : ".") + rawValue)
        var generated = [url]
        var complete = false
        defer { if !complete { Disk.cleanupTemporary(generated) } }
        let sources = Render.SourcePages()
        switch self {
        case .txt:
            let text = try book.pages.enumerated().map { index, page -> String in
                try report(Int64(index), Int64(book.pages.count))
                return ([page.title] + [page.memo?.text].compactMap { $0 }
                    + page.objects.compactMap { e in
                        if e.kind == .link { return e.pinTitle(library.allFiles.first { $0.id == e.reference }) }
                        return e.kind == .text ? e.value : nil
                    }).joined(separator: "\n")
            }.joined(separator: "\n\n")
            try text.write(to: url, atomically: true, encoding: .utf8)
        default:
            let doc = self == .docx ? try WordWriter(url) : nil
            try report(0, Int64(book.pages.count))
            for (i, p) in book.pages.enumerated() {
                try autoreleasepool {
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = min(2, 3600 / max(p.paper.width, p.paper.height))
                    format.opaque = true
                    var issue: Error?
                    let image = UIGraphicsImageRenderer(size: p.paper.size, format: format).image { context in
                        do { try Render.full(p, library.allFiles, context.cgContext, sources: sources) } catch {
                            issue = error
                        }
                    }
                    if let issue { throw issue }
                    guard let data = self == .png ? image.pngData() : image.jpegData(compressionQuality: 0.95)
                    else { throw Failure.format }
                    if let doc {
                        try doc.image(data, size: p.paper.size)
                    } else {
                        let dest = i == 0 ? url : try Disk.temp("\(title)-\(i+1).\(rawValue)")
                        if i != 0 { generated.append(dest) }
                        try data.write(to: dest)
                    }
                }
                try report(Int64(i + 1), Int64(book.pages.count))
            }
            if let doc { try doc.finish() }
        }
        try report(Int64(book.pages.count), Int64(book.pages.count))
        complete = true
        return generated
    }
}
extension Store {
    func export(_ book: Book?, format: Output = .taoxue, album: Bool = false, printNow: Bool = false) {
        flush()
        guard lastSaveOK, error == nil else { return }
        let snapshot = library
        let latest = snapshot.books.first { $0.id == book?.id }
        guard book == nil || latest != nil else {
            error = "这本笔记已不在书桌上。"
            return
        }
        let title = latest == nil ? "正在备份全部资料" : "正在导出" + format.title
        prepareFiles(title, mode: format == .taoxue ? .bytes : .pages, album: album, printNow: printNow) { report in
            if let latest { return try format.make(latest, in: snapshot, report: report) }
            return [try Package.write(snapshot, report: report)]
        }
    }
    func sendMaterial(_ file: Material) {
        guard loaded, let item = self.file(file.id) else { return }
        prepareFiles("正在准备资料", mode: .bytes) { report in
            [try Package.write(Library(), material: item, report: report)]
        }
    }

    // Only one active share can be presented. Source files stay pinned until
    // the snapshot is copied. The resulting independent files belong to the
    // activity controller or to the Photos transaction.
    private func prepareFiles(
        _ title: String, mode: FileActivity.Mode, album: Bool = false, printNow: Bool = false,
        produce: @escaping @Sendable (Package.Report) throws -> [URL]
    ) {
        guard fileActivity == nil else {
            error = "正在处理另一份文件，请等它完成或点取消。"
            return
        }
        let job = FileActivity(title, mode: mode)
        let report = job.reporter()
        fileActivity = job
        exports += 1
        Task {
            defer {
                exports -= 1
                fileActivity = nil
            }
            do {
                let urls = try await Task.detached(priority: .userInitiated) {
                    try produce(report)
                }.value
                var handedOff = false
                defer { if !handedOff { Disk.cleanupTemporary(urls) } }
                try job.seal()
                if printNow, let url = urls.first {
                    handedOff = true
                    printDocument(url, temporary: true)
                } else if album {
                    try await PHPhotoLibrary.shared().performChanges {
                        for url in urls { PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url) }
                    }
                } else {
                    handedOff = true
                    presentShare(urls, temporary: true)
                }
            } catch is CancellationError {
                // A cancelled snapshot never reaches the system share sheet.
            } catch { self.error = error.localizedDescription }
        }
    }
    func importCopy(_ url: URL) {
        guard loaded else {
            error = "请先恢复本机资料库，再接收文件。"
            return
        }
        guard url.isFileURL else {
            intake.last = nil
            intake.notice = ""
            intake.errors = ["只收到了链接。请先下载原件，再选择用涛学打开。"]
            tab = .library
            intake.showReceipt(store: self)
            return
        }
        intake.submit([url], store: self)
        if url.pathExtension.lowercased() != "taoxue" {
            if frontController()?.presentingViewController == nil { tab = .library }
            intake.showReceipt(store: self)
        }
    }
    func receiveBook(_ url: URL, report: @escaping @Sendable (Int64, Int64) throws -> Void) async throws -> TransferReceipt {
        guard loaded, fileActivity?.mode != .restore else { throw Failure.corrupt }
        let value = try await Task.detached(priority: .userInitiated) {
            try ProviderAccess.read(url) { try Package.read($0, backup: false, report: report) }
        }.value
        library.files.insert(contentsOf: value.files, at: 0)
        library.books.insert(contentsOf: value.books, at: 0)
        flush()
        guard lastSaveOK else { throw FileIssue.unsaved }
        let receipt = TransferReceipt(book: value.books.first, material: value.files.first)
        received = receipt
        return receipt
    }

    enum FileIssue: String, LocalizedError {
        case busy = "请等待当前的资料读写完成，退出书写页后再恢复。"
        case changed = "恢复期间本机有新内容，已保留当前资料，请确认后重试。"
        case unsaved = "未能保存到本机，请检查可用空间后重试。"
        var errorDescription: String? { rawValue }
    }

    func restoreLibrary(from source: ScopedInput) async throws {
        guard loaded, writingID == nil, exports == 0, fileActivity == nil, !intake.busy else {
            throw FileIssue.busy
        }
        flush()
        guard lastSaveOK else { throw FileIssue.unsaved }
        let start = revision
        let job = FileActivity("正在校验并恢复备份", mode: .restore)
        let report = job.reporter()
        let progress = job.progress
        fileActivity = job
        defer {
            fileActivity = nil
            deliverDeferredFiles()
        }
        let value = try await Task.detached(priority: .userInitiated) {
            try withExtendedLifetime(source) {
                try ProviderAccess.read(source.url, cancelling: progress) {
                    try Package.read($0, backup: true, report: report)
                }
            }
        }.value
        // Package.read always assigns fresh storage names, including on a
        // full restore. Only these new files are ours to remove on failure.
        do {
            try job.seal()
            guard revision == start, writingID == nil, !intake.busy, exports == 0 else {
                throw FileIssue.changed
            }
            try install(value)
        } catch {
            for name in value.blobs { try? FileManager.default.removeItem(at: Disk.url(name)) }
            throw error
        }
        notify()
        intake.last = nil
        intake.errors = []
        intake.notice = "已恢复 \(value.books.count) 本笔记与草稿、\(value.files.count) 份资料"
        intake.inspect(self)
    }
}

struct TransferReceipt: Identifiable {
    let id = UUID()
    let book: Book?
    let material: Material?
    var existing = false
    var message: String {
        if existing { return "「\(book?.name ?? material?.name ?? "文件")」已收取过，可以接着使用。" }
        if let book { return "《" + book.name + "》已加入书桌，原笔记不变。" }
        if let material { return "《" + material.name + "》已加入资料库" + (material.archived ? "的旧版收藏。" : "。") }
        return "已保存副本。"
    }
}
struct Scanner: UIViewControllerRepresentable {
    var result: (Result<VNDocumentCameraScan, Error>?) -> Void
    class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        var parent: Scanner
        init(_ parent: Scanner) { self.parent = parent }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.result(nil)
        }
        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController, didFailWithError error: Error
        ) { parent.result(.failure(error)) }
        func documentCameraViewController(
            _ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan
        ) { parent.result(.success(scan)) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let view = VNDocumentCameraViewController()
        view.delegate = context.coordinator
        return view
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
}
struct Preview: UIViewControllerRepresentable {
    var url: URL
    class Source: NSObject, QLPreviewControllerDataSource {
        var url: URL
        init(_ url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
    func makeCoordinator() -> Source { Source(url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let view = QLPreviewController()
        view.dataSource = context.coordinator
        return view
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
}

private class PrintPages: UIPrintPageRenderer {
    override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 595, height: 842) }
    override var printableRect: CGRect { paperRect.insetBy(dx: 24, dy: 24) }
    @MainActor func save(_ formatter: UIPrintFormatter) throws -> String {
        addPrintFormatter(formatter, startingAtPageAt: 0)
        let destination = UUID().uuidString + ".pdf"
        var count = 0
        try UIGraphicsPDFRenderer(bounds: paperRect).writePDF(to: Disk.url(destination)) { context in
            count = numberOfPages
            prepare(forDrawingPages: NSRange(location: 0, length: count))
            for i in 0..<count {
                context.beginPage()
                drawPage(at: i, in: paperRect)
            }
        }
        guard count > 0 else { throw Failure.format }
        return destination
    }
}
// WebKit is only used for local Office print conversion. Never navigate to remote documents.
@MainActor private final class OfficePrint: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<String, Error>?
    private var web: WKWebView?
    func pdf(_ url: URL) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            let config = WKWebViewConfiguration()
            config.defaultWebpagePreferences.allowsContentJavaScript = false
            config.websiteDataStore = .nonPersistent()
            let browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 768, height: 1024), configuration: config)
            self.web = browser
            browser.navigationDelegate = self
            browser.loadFileURL(url, allowingReadAccessTo: url)
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                self?.finish(.failure(Failure.format))
            }
        }
    }
    func finish(_ result: Result<String, Error>) {
        let callback = continuation
        continuation = nil
        web = nil
        callback?.resume(with: result)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finish(Result { try PrintPages().save(webView.viewPrintFormatter()) })
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(.failure(error))
    }
    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) { finish(.failure(error)) }
}
enum Import {
    static func images(_ count: Int, at: (Int) -> UIImage) throws -> String {
        let name = UUID().uuidString + ".pdf"
        try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).writePDF(to: Disk.url(name))
        { context in
            for i in 0..<count {
                autoreleasepool {
                    let image = at(i)
                    let rect = CGRect(origin: .zero, size: image.size)
                    context.beginPage(withBounds: rect, pageInfo: [:])
                    image.draw(in: rect)
                }
            }
        }
        return name
    }
    @MainActor static func material(_ name: String, file: String) async -> Material {
        var m = Material(name: name, file: file)
        let url = Disk.url(file)
        do {
            switch url.pathExtension.lowercased() {
            case "doc", "docx", "ppt", "pptx", "xls", "xlsx":
                let printer = OfficePrint()
                m.pdf = try await printer.pdf(url)
            case "txt":
                var encoding = String.Encoding.utf8
                let content = try String(contentsOf: url, usedEncoding: &encoding)
                let formatter = UISimpleTextPrintFormatter(text: content)
                formatter.font = .systemFont(ofSize: 13)
                formatter.color = .black
                m.pdf = try PrintPages().save(formatter)
            case "pdf": break
            default:
                if let image = await Task.detached(
                    priority: .utility, operation: { PagePreview.image(url, limit: 3000) }
                ).value {
                    m.pdf = try images(1) { _ in image }
                }
            }
        } catch { return m }
        return m
    }
}
