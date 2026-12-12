import PDFKit
import Photos
import PhotosUI
import QuickLook
import SwiftUI
import UIKit
import VisionKit
import WebKit

extension Store {
    func presentShare(_ urls: [URL]) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard
            var host = scenes.first(where: { $0.activationState == .foregroundActive })?.keyWindow?
                .rootViewController
        else { return }
        while let current = host.presentedViewController { host = current }
        let panel = UIActivityViewController(activityItems: urls, applicationActivities: nil)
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
    func make(_ book: Book, in library: Library) throws -> [URL] {
        if self == .taoxue { return [try Package.write(library, book: book)] }
        let url = try Disk.temp(book.name + "." + rawValue)
        switch self {
        case .txt:
            let text = book.pages.map { page in
                ([page.title]
                    + page.objects.compactMap { e in
                        e.kind == .text || e.kind == .link ? e.value : nil
                    }).joined(separator: "\n")
            }.joined(separator: "\n\n")
            try text.write(to: url, atomically: true, encoding: .utf8)
        case .pdf:
            var problem: Error?
            try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842)).writePDF(to: url) {
                context in
                for p in book.pages {
                    autoreleasepool {
                        context.beginPage(withBounds: CGRect(origin: .zero, size: p.paper.size), pageInfo: [:])
                        do { try Render.full(p, library.files, context.cgContext) } catch { problem = error }
                    }
                }
            }
            if let problem { throw problem }
        default:
            let doc = self == .docx ? try WordWriter(url) : nil
            var pages = [URL]()
            for (i, p) in book.pages.enumerated() {
                try autoreleasepool {
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = min(2, 3600 / max(p.paper.width, p.paper.height))
                    format.opaque = true
                    var issue: Error?
                    let image = UIGraphicsImageRenderer(size: p.paper.size, format: format).image { context in
                        do { try Render.full(p, library.files, context.cgContext) } catch { issue = error }
                    }
                    if let issue { throw issue }
                    guard let data = self == .png ? image.pngData() : image.jpegData(compressionQuality: 0.95)
                    else { throw Failure.format }
                    if let doc {
                        try doc.image(data, size: p.paper.size)
                    } else {
                        let dest = try Disk.temp("\(book.name)-\(i+1).\(rawValue)")
                        try data.write(to: dest)
                        pages.append(dest)
                    }
                }
            }
            if let doc { try doc.finish() } else { return pages }
        }
        return [url]
    }
}
extension Store {
    func export(_ book: Book?, format: Output = .taoxue, album: Bool = false) {
        flush()
        guard error == nil else { return }
        let snapshot = library
        let latest = snapshot.books.first { $0.id == book?.id }
        exports += 1
        Task {
            defer { exports -= 1 }
            do {
                let urls = try await Task.detached(priority: .userInitiated) {
                    if let latest { return try format.make(latest, in: snapshot) }
                    return [try Package.write(snapshot)]
                }.value
                if album {
                    try await PHPhotoLibrary.shared().performChanges {
                        for url in urls { PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url) }
                    }
                } else {
                    presentShare(urls)
                }
            } catch { self.error = error.localizedDescription }
        }
    }
    func receive(_ url: URL, backup: Bool) async throws {
        let value = try await Task.detached { try Package.read(url, backup: backup) }.value
        if backup {
            try Disk.save(value)
            library = value
            notify()
        } else {
            library.files += value.files
            library.books += value.books
        }
        flush()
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
            default:
                if let image = UIImage(contentsOfFile: url.path) { m.pdf = try images(1) { _ in image } }
            }
        } catch { return m }
        return m
    }
}
