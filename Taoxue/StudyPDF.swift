import CoreText
import PDFKit
import UIKit

/// Write one page at a time. Original PDFs are drawn into the PDF context;
/// only PencilKit ink and embedded photos need a bitmap. The print and share
/// paths use the same layout so the selected range cannot diverge.
enum StudyPDF {
    static func write(_ book: Book, in library: Library, plan: PDFPlan, progress: (Int) throws -> Void = { _ in })
        throws -> URL
    {
        guard book.pages.indices.contains(plan.indices.lowerBound),
            book.pages.indices.contains(plan.indices.upperBound)
        else { throw Failure.format }
        let url = try Disk.temp(plan.filename(book))
        var finished = false
        defer { if !finished { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) } }
        let files = library.allFiles
        let sources = Render.SourcePages(preserveText: true)
        var issue: Error?
        var written = 0
        let renderer = UIGraphicsPDFRenderer(bounds: textPage)
        try Task.checkCancellation()
        try renderer.writePDF(to: url) { context in
            for index in plan.indices {
                do {
                    try Task.checkCancellation()
                    try autoreleasepool {
                        let original = book.pages[index]
                        let layout = PrintedSheet(original, includeNotes: plan.includeNotes)
                        context.beginPage(withBounds: layout.bounds, pageInfo: [:])
                        let c = context.cgContext
                        try draw(
                            original, within: layout.page, materials: files, sources: sources, context: c)
                        if let margin = layout.margin, let attached = layout.note {
                            try draw(
                                attached, within: margin, materials: [], sources: sources, context: c,
                                doubleMargin: original.memo?.join?.width == .twice)
                            c.saveGState()
                            let seam = max(margin.minX, layout.page.minX)
                            c.setStrokeColor(UIColor(rgb: 0xC2C7CA).cgColor)
                            c.setLineWidth(0.55)
                            c.move(to: CGPoint(x: seam, y: 0))
                            c.addLine(to: CGPoint(x: seam, y: layout.bounds.height))
                            c.strokePath()
                            c.restoreGState()
                        }
                        written += 1
                        if let text = layout.text {
                            written += try appendText(
                                text, title: book.displayTitle, page: index + 1, to: context)
                        }
                    }
                    try progress(index - plan.indices.lowerBound + 1)
                } catch {
                    issue = error
                    break
                }
            }
        }
        if let issue { throw issue }
        try Task.checkCancellation()
        try sources.characters?.finish(url)
        guard written > 0, let document = CGPDFDocument(url as CFURL), document.numberOfPages == written
        else { throw Failure.corrupt }
        finished = true
        return url
    }

    private static func draw(
        _ sheet: Leaf, within frame: CGRect, materials: [Material], sources: Render.SourcePages,
        context c: CGContext, doubleMargin: Bool = false
    ) throws {
        c.saveGState()
        defer { c.restoreGState() }
        c.clip(to: frame)
        c.translateBy(x: frame.minX, y: frame.minY)
        c.scaleBy(x: frame.width / sheet.paper.width, y: frame.height / sheet.paper.height)
        try Render.full(sheet, materials, c, sources: sources, doubleMargin: doubleMargin)
    }

    static let textPage = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)

    // A long typed note flows onto additional A4 pages. Core Text returns
    // visible ranges in UTF-16, avoiding splits inside Chinese text or emoji.
    private static func appendText(
        _ text: String, title: String, page: Int, to context: UIGraphicsPDFRendererContext
    ) throws -> Int {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 6
        paragraph.paragraphSpacing = 8
        paragraph.lineBreakMode = .byWordWrapping
        let black = UIColor(rgb: 0x1F2731)
        let string = NSAttributedString(
            string: text,
            attributes: [
                .font: UIFont.systemFont(ofSize: 13.5), .foregroundColor: black, .paragraphStyle: paragraph,
            ])
        let setter = CTFramesetterCreateWithAttributedString(string as CFAttributedString)
        let pageRect = textPage
        let path = CGPath(
            rect: CGRect(x: 41, y: 52, width: pageRect.width - 82, height: pageRect.height - 146),
            transform: nil)
        var start = 0
        var count = 0
        while start < string.length {
            try Task.checkCancellation()
            let used: CFRange = autoreleasepool {
                context.beginPage(withBounds: pageRect, pageInfo: [:])
                let c = context.cgContext
                c.saveGState()
                defer { c.restoreGState() }
                let line = NSMutableParagraphStyle()
                line.lineBreakMode = .byTruncatingTail
                (title as NSString).draw(
                    in: CGRect(x: 41, y: 31, width: pageRect.width - 82, height: 26),
                    withAttributes: [
                        .font: UIFont.boldSystemFont(ofSize: 17), .foregroundColor: black,
                        .paragraphStyle: line,
                    ])
                let detail = "第 \(page) 页   /   本页笔记" + (count == 0 ? "" : "   ·   续 \(count)")
                (detail as NSString).draw(
                    at: CGPoint(x: 41, y: 57),
                    withAttributes: [
                        .font: UIFont.systemFont(ofSize: 11, weight: .medium),
                        .foregroundColor: UIColor(rgb: 0x486479),
                    ])
                c.setFillColor(UIColor(rgb: 0xCFDAE0).cgColor)
                c.fill(CGRect(x: 41, y: 79, width: pageRect.width - 82, height: 0.75))
                c.textMatrix = .identity
                c.translateBy(x: 0, y: pageRect.height)
                c.scaleBy(x: 1, y: -1)
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), path, nil)
                CTFrameDraw(frame, c)
                return CTFrameGetVisibleStringRange(frame)
            }
            guard used.location == start, used.length > 0 else { throw Failure.format }
            start += used.length
            count += 1
        }
        return count
    }
}
