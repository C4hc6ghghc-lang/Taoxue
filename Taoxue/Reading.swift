import PDFKit
import PencilKit
import SwiftUI
import UIKit

extension Store {
    func notebook(for file: Material, page: Int?) async throws -> Book {
        if let i = library.books.firstIndex(where: { $0.source == file.id && !$0.archived }) {
            if let page,
                let target = library.books[i].pages.firstIndex(where: {
                    $0.objects.contains { e in e.reference == file.id && e.kind == .page && e.page == page }
                })
            {
                library.books[i].current = target
            }
            return library.books[i]
        }
        let pages = try await Task.detached(priority: .userInitiated) { try file.makePages(nil) }.value
        try Task.checkCancellation()
        guard !pages.isEmpty,
            library.files.contains(where: { $0.id == file.id && $0.preview == file.preview })
        else { throw Failure.format }
        if let existing = library.books.first(where: { $0.source == file.id && !$0.archived }) {
            return existing
        }
        let book = Book(
            name: file.name + " · 批注", draft: false, pages: pages,
            current: PageDestination.safe(page ?? file.readingIndex ?? 0, count: pages.count), source: file.id
        )
        library.books.insert(book, at: 0)
        flush()
        guard lastSaveOK else { throw Failure.corrupt }
        return book
    }
    func printDocument(_ url: URL, temporary: Bool = false) {
        guard UIPrintInteractionController.canPrint(url) else {
            if temporary { Disk.cleanupTemporary([url]) }
            error = "当前文件无法打印。"
            return
        }
        let printer = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = url.deletingPathExtension().lastPathComponent
        printer.printInfo = info
        printer.printingItem = url
        if let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(
            where: { $0.activationState == .foregroundActive })?.keyWindow
        {
            let shown = printer.present(
                from: CGRect(x: window.bounds.midX, y: window.bounds.midY, width: 1, height: 1), in: window,
                animated: true
            ) { _, _, _ in if temporary { Disk.cleanupTemporary([url]) } }
            if shown { return }
        }
        if temporary { Disk.cleanupTemporary([url]) }
        error = "未能打开打印面板，请回到涛学后重试。"
    }
}
struct PDFReader: UIViewRepresentable {
    let document: PDFDocument
    @Binding var index: Int
    @Binding var zoom: Double
    var continuous: Bool
    var thumbnails: Bool
    final class Coordinator: NSObject {
        var owner: PDFReader
        weak var pdf: PDFView?
        weak var strip: PDFThumbnailView?
        var last: Int
        var applying = false
        init(_ owner: PDFReader) {
            self.owner = owner
            last = owner.index
        }
        func watch(_ view: PDFView) {
            pdf = view
            for name in [Notification.Name.PDFViewPageChanged, .PDFViewScaleChanged] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(changed), name: name, object: view)
            }
        }
        @objc func changed() {
            guard !applying else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let view = self.pdf, !self.applying, let page = view.currentPage else {
                    return
                }
                let n = self.owner.document.index(for: page)
                if n >= 0, n < self.owner.document.pageCount, n != self.last {
                    self.last = n
                    self.owner.index = n
                }
                let fit = view.scaleFactorForSizeToFit
                if fit > 0 {
                    let factor = Double(view.scaleFactor / fit)
                    if factor.isFinite && abs(factor - self.owner.zoom) > 0.02 { self.owner.zoom = factor }
                }
            }
        }
        func go(_ n: Int, restoreZoom: Bool) {
            guard let view = pdf, let p = owner.document.page(at: n) else { return }
            applying = true
            view.layoutIfNeeded()
            if restoreZoom {
                view.autoScales = true
                let fit = view.scaleFactorForSizeToFit
                if fit > 0, abs(owner.zoom - 1) > 0.02 {
                    view.scaleFactor = fit * owner.zoom.clamped(0.5...6)
                }
            }
            view.go(to: p)
            last = n
            applying = false
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> UIStackView {
        let view = PDFView()
        view.displayDirection = .vertical
        view.displayMode = continuous ? .singlePageContinuous : .singlePage
        view.autoScales = true
        view.document = document
        let strip = PDFThumbnailView()
        strip.layoutMode = .horizontal
        strip.thumbnailSize = CGSize(width: 46, height: 62)
        strip.isHidden = !thumbnails
        if thumbnails { strip.pdfView = view }
        let stack = UIStackView(arrangedSubviews: [view, strip])
        stack.axis = .vertical
        let height = strip.heightAnchor.constraint(equalToConstant: 74)
        height.priority = .defaultHigh
        height.isActive = true
        let coordinator = context.coordinator
        coordinator.strip = strip
        coordinator.applying = true
        coordinator.watch(view)
        DispatchQueue.main.async { [weak coordinator] in
            guard let coordinator else { return }
            coordinator.go(coordinator.owner.index, restoreZoom: true)
        }
        return stack
    }
    func updateUIView(_ stack: UIStackView, context: Context) {
        let coordinator = context.coordinator
        let modeChanged = coordinator.owner.continuous != continuous
        coordinator.owner = self
        if let strip = coordinator.strip, strip.isHidden == thumbnails {
            strip.pdfView = thumbnails ? coordinator.pdf : nil
            strip.isHidden = !thumbnails
        }
        if modeChanged { coordinator.pdf?.displayMode = continuous ? .singlePageContinuous : .singlePage }
        if modeChanged || coordinator.last != index { coordinator.go(index, restoreZoom: modeChanged) }
    }
}

struct PageFinder: View {
    @Environment(\.dismiss) var dismiss
    let pdf: PDFDocument
    @Binding var index: Int
    let marks: [Int]
    let file: URL
    @State private var input = ""
    @State private var query = ""
    var body: some View {
        NavigationStack {
            Group {
                if query.isEmpty {
                    chapters
                } else {
                    PassageResults(file: file, book: nil, count: pdf.pageCount, term: query) { go($0.source) }
                }
            }.navigationTitle("跳页与目录").navigationBarTitleDisplayMode(.inline).searchable(
                text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "查找正文"
            ).toolbar { Button("关闭") { dismiss() } }
        }
    }
    private var chapters: some View {
        List {
            Section("共 \(pdf.pageCount) 页") {
                HStack {
                    TextField("输入页码", text: $input).keyboardType(.numberPad)
                    Button("跳转") {
                        if let i = PageDestination.index(for: input, count: pdf.pageCount) { go(i) }
                    }.disabled(PageDestination.index(for: input, count: pdf.pageCount) == nil)
                }
            }
            Section("书签") {
                if marks.isEmpty { Text("阅读时点书签图标收藏页面。").foregroundStyle(.secondary) }
                ForEach(marks.sorted(), id: \.self) { i in Button("第 \(i+1) 页") { go(i) } }
            }
            if let root = pdf.outlineRoot {
                Section("目录") {
                    ForEach(0..<root.numberOfChildren, id: \.self) { i in
                        if let item = root.child(at: i), let page = item.destination?.page {
                            Button(item.label ?? "章节") { go(pdf.index(for: page)) }
                        }
                    }
                }
            }
        }
    }
    private func go(_ n: Int) {
        index = PageDestination.safe(n, count: pdf.pageCount)
        dismiss()
    }
}

extension Editor {
    func extend(_ left: Bool) {
        guard let board = activeLink.board, board.inkLoaded else { return }
        let target = activeBook
        let leaf = activeLeaf
        board.finishText()
        board.cancelCleanup()
        let extra = min(3000 - leaf.paper.width, leaf.paper.width * 0.38)
        guard extra > 1 else { return }
        var value = leaf
        if let width = value.paper.printWidth {
            value.paper.printWidth = width * (1 + extra / value.paper.width)
        }
        value.paper.width += extra
        if left {
            for i in value.objects.indices { value.objects[i].x += extra }
            let delta = CGAffineTransform(translationX: extra, y: 0)
            let drawing = PKDrawing(
                strokes: board.ink.drawing.strokes.map { stroke in
                    var copy = stroke
                    copy.transform = stroke.transform.concatenating(delta)
                    return copy
                })
            board.ink.drawing = drawing
            board.ink.undoManager?.removeAllActions()
            store.stage(drawing, at: InkAddress(page: PageAddress(target.wrappedValue)))
        }
        target.wrappedValue.pages[target.wrappedValue.current] = value
        store.flush()
    }
}

// One worker owns the document through initialization. After the task finishes
// only the reader on the main actor may access it.
struct OpenPDF: @unchecked Sendable {
    let document: PDFDocument
    init?(_ url: URL) {
        guard let file = PDFDocument(url: url), !file.isLocked, file.pageCount > 0 else { return nil }
        document = file
    }
}
