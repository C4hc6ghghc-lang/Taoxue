import PDFKit
import PencilKit
import SwiftUI
import UIKit

extension Element {
    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    var attributed: NSAttributedString {
        let t = style
        let p = NSMutableParagraphStyle()
        p.lineSpacing = t.spacing
        p.paragraphSpacing = t.paragraph
        p.alignment = NSTextAlignment(rawValue: t.alignment) ?? .left
        let weight = UIFont.Weight(rawValue: t.bold ? max(0.4, t.weight) : t.weight)
        var font = UIFont(name: t.font, size: t.size) ?? .systemFont(ofSize: t.size, weight: weight)
        if t.font != "系统" {
            let descriptor = font.fontDescriptor.addingAttributes([
                .traits: [UIFontDescriptor.TraitKey.weight: weight]
            ])
            font = UIFont(descriptor: descriptor, size: t.size)
        }
        return NSAttributedString(
            string: value,
            attributes: [
                .font: font, .foregroundColor: UIColor(rgb: t.color), .paragraphStyle: p,
                .kern: t.kern, .obliqueness: t.italic ? 0.22 : 0,
                .underlineStyle: t.underline ? 1 : 0, .strikethroughStyle: t.strike ? 1 : 0,
                .backgroundColor: t.highlight ? UIColor.systemYellow.withAlphaComponent(0.45) : UIColor.clear,
            ])
    }
    mutating func fitText() {
        height = ceil(
            attributed.boundingRect(
                with: CGSize(width: width, height: 12000),
                options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
            ).height + 10
        ).clamped(36...12000)
    }
}
extension Double {
    func clamped(_ range: ClosedRange<Double>) -> Double { min(range.upperBound, max(self, range.lowerBound)) }
}

enum Render {
    static func paper(_ p: Paper, _ c: CGContext, screen: CGFloat? = nil) {
        c.saveGState()
        defer { c.restoreGState() }
        let w = p.width
        let h = p.height
        let step = p.step
        c.clip(to: CGRect(origin: .zero, size: p.size))
        c.setFillColor(UIColor(rgb: p.base).cgColor)
        c.fill(CGRect(origin: .zero, size: p.size))
        if let exam = p.exam {
            Render.exam(exam, size: p.size, c)
            return
        }
        let margin = min(min(w, h) * 0.28, max(0, p.margin ?? 0) * Paper.mm)
        let top = max(margin, letterhead(p, c))
        let line = UIColor(rgb: p.line).withAlphaComponent(p.opacity).cgColor
        c.setStrokeColor(line)
        c.setFillColor(line)
        let rules = PaperRuling(density: screen)
        c.setLineWidth(rules.width(0.75))
        guard step > 0, p.pattern != .blank else { return }
        let pad = max(margin, p.school == nil ? 0.0 : w * 0.053)
        if specialPaper(p, top: top, pad: pad, c, rules: rules) { return }
        let dx = (w - 2 * pad).truncatingRemainder(dividingBy: step) / 2 + pad
        let dy = (h - top - pad).truncatingRemainder(dividingBy: step) / 2 + top
        let clip =
            screen == nil ? CGRect(origin: .zero, size: p.size) : c.boundingBoxOfClipPath.insetBy(dx: -6, dy: -6)
        let firstX = rules.start(dx, step: step, from: clip.minX)
        let firstY = rules.start(dy, step: step, from: clip.minY)
        let dot = screen.map { max(2.7, 1.55 / $0) } ?? 2.7
        for row in stride(from: firstY, through: min(h - pad, clip.maxY), by: step) {
            let y = rules.center(row)
            if p.pattern == .dots {
                for x in stride(from: firstX, through: min(w - pad, clip.maxX), by: step) {
                    c.fillEllipse(in: CGRect(x: x - dot / 2, y: row - dot / 2, width: dot, height: dot))
                }
            } else {
                c.move(to: CGPoint(x: pad, y: y))
                c.addLine(to: CGPoint(x: w - pad, y: y))
            }
        }
        if p.pattern == .grid {
            for column in stride(from: firstX, through: min(w - pad, clip.maxX), by: step) {
                let x = rules.center(column)
                c.move(to: CGPoint(x: x, y: top))
                c.addLine(to: CGPoint(x: x, y: h - pad))
            }
        }
        c.strokePath()
    }
    static func object(
        _ e: Element, _ files: [Material], _ c: CGContext, cached: UIImage? = nil, resolved: PDFPage? = nil
    ) {
        c.saveGState()
        defer { c.restoreGState() }
        let r = e.rect
        c.translateBy(x: r.midX, y: r.midY)
        c.rotate(by: e.angle)
        c.translateBy(x: -r.midX, y: -r.midY)
        let file = files.first { $0.id == e.reference }
        switch e.kind {
        case .text: e.attributed.draw(in: r)
        case .photo: (cached ?? UIImage(contentsOfFile: Disk.url(e.value).path))?.draw(in: r)
        case .link:
            let path = UIBezierPath(roundedRect: r, cornerRadius: r.height * 0.32)
            UIColor(rgb: 0xFFF1BD).setFill()
            path.fill()
            let title = "📌 " + e.pinTitle(file)
            let para = NSMutableParagraphStyle()
            para.lineBreakMode = .byTruncatingTail
            (title as NSString).draw(
                in: r.insetBy(dx: r.height * 0.26, dy: r.height * 0.22),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: r.height * 0.36, weight: .semibold),
                    .foregroundColor: UIColor(rgb: 0x5B4012), .paragraphStyle: para,
                ])
        case .page:
            if let cached {
                cached.draw(in: r)
            } else if let page = resolved
                ?? file.flatMap({ PDFDocument(url: Disk.url($0.preview))?.page(at: e.page) })
            {
                let b = page.bounds(for: .cropBox)
                let rotated = page.rotation % 180 != 0
                c.translateBy(x: r.minX, y: r.maxY)
                c.scaleBy(
                    x: r.width / (rotated ? b.height : b.width), y: -r.height / (rotated ? b.width : b.height))
                page.draw(with: .cropBox, to: c)
            }
        }
    }
    final class SourcePages {
        let characters: SourceCharacters?
        init(preserveText: Bool = false) {
            characters = preserveText ? SourceCharacters() : nil
        }
        private var current: URL?
        private var document: PDFDocument?
        func page(_ file: Material, _ index: Int) throws -> PDFPage {
            let url = Disk.url(file.preview)
            if current != url {
                current = url
                document = PDFDocument(url: url)
            }
            guard let document, !document.isLocked, index >= 0, index < document.pageCount,
                let page = document.page(at: index)
            else { throw Failure.format }
            characters?.record(page.pageRef, from: url)
            return page
        }
    }
    static func divider(_ page: Paper, in c: CGContext) {
        c.saveGState()
        defer { c.restoreGState() }
        let x = page.size.width / 2
        c.setStrokeColor(UIColor(rgb: page.line).withAlphaComponent(0.55).cgColor)
        c.setLineWidth(1.25)
        c.setLineDash(phase: 0, lengths: [6, 4])
        c.move(to: CGPoint(x: x, y: 0))
        c.addLine(to: CGPoint(x: x, y: page.size.height))
        c.strokePath()
    }
    static func full(_ p: Leaf, _ files: [Material], _ c: CGContext, sources: SourcePages = SourcePages(),
        doubleMargin: Bool = false) throws {
        c.saveGState()
        defer { c.restoreGState() }
        c.clip(to: CGRect(origin: .zero, size: p.paper.size))
        paper(p.paper, c)
        if doubleMargin { divider(p.paper, in: c) }
        for e in p.objects {
            try Task.checkCancellation()
            if e.kind == .page {
                guard let material = files.first(where: { $0.id == e.reference }) else { throw Failure.format }
                object(e, files, c, resolved: try sources.page(material, e.page))
            } else if e.kind == .photo {
                let budget = Int(max(1152, min(4096, max(e.width, e.height) * 3)))
                guard let image = PagePreview.image(Disk.url(e.value), limit: budget) else { throw Failure.format }
                object(e, files, c, cached: image)
            } else {
                object(e, files, c)
            }
        }
        if let name = p.ink {
            let ink = try PKDrawing(data: Data(contentsOf: Disk.url(name), options: .mappedIfSafe))
            for patch in InkPatch.patches(page: p.paper.size, ink: ink.bounds) {
                try Task.checkCancellation()
                autoreleasepool {
                    c.saveGState()
                    c.clip(to: patch.core)
                    ink.image(from: patch.raster, scale: patch.scale).draw(in: patch.raster)
                    c.restoreGState()
                }
            }
        }
    }
}

struct TextSheet: View {
    @Environment(\.dismiss) var dismiss
    @State var item: Element
    var save: (Element) -> Void
    var body: some View {
        NavigationStack {
            Form {
                Section("文字 · 可直接粘贴") {
                    TextEditor(text: $item.value).frame(minHeight: 100)
                    Text(AttributedString(item.attributed)).frame(maxWidth: .infinity, alignment: .leading)
                }
                Section("排版") {
                    Picker("字体", selection: $item.style.font) {
                        Text("系统").tag("系统")
                        ForEach(UIFont.familyNames.sorted(), id: \.self) { name in
                            Text(name).font(.custom(name, size: 16)).tag(
                                UIFont.fontNames(forFamilyName: name).first ?? name)
                        }
                    }.formChoices()
                    ColorPicker("字色", selection: $item.style.color.color, supportsOpacity: false)
                    Adjust("字号", $item.style.size, 8...120)
                    Adjust("字重", $item.style.weight, -0.6...0.6)
                    Adjust("框宽", $item.width, 60...2000)
                    Picker("对齐", selection: $item.style.alignment) {
                        Text("左").tag(0)
                        Text("中").tag(1)
                        Text("右").tag(2)
                        Text("两端").tag(3)
                    }.pickerStyle(.segmented)
                    HStack {
                        Toggle("粗", isOn: $item.style.bold)
                        Toggle("斜", isOn: $item.style.italic)
                        Toggle("下划", isOn: $item.style.underline)
                        Toggle("删除线", isOn: $item.style.strike)
                        Toggle("高亮", isOn: $item.style.highlight)
                    }.toggleStyle(.button).font(.caption)
                    Adjust("行距", $item.style.spacing, 0...50)
                    Adjust("字距", $item.style.kern, 0...20)
                    Adjust("段距", $item.style.paragraph, 0...60)
                }
            }.navigationTitle("文字").navigationBarTitleDisplayMode(.inline).toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        item.fitText()
                        save(item)
                        dismiss()
                    }.disabled(item.value.isEmpty)
                }
            }
        }
    }
}
struct PaperSheet: View {
    @Environment(\.taoStyle) private var layoutStyle
    @State private var showSizes = false
    @State private var showStyles = false
    @Binding var paper: Paper
    @Environment(\.dismiss) var dismiss
    private var sizeButtons: some View {
        ForEach(SheetSize.allCases, id: \.self) { fmt in
            Button(fmt.label) {
                paper.format(fmt)
                showSizes = false
            }
        }
    }
    private var styleButtons: some View {
        ForEach(Stationery.allCases, id: \.self) { style in
            Button(style.rawValue) {
                paper.style(style)
                showStyles = false
            }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Canvas { context, size in
                        let scale = min(size.width / paper.width, size.height / paper.height)
                        context.translateBy(x: (size.width - paper.width * scale) / 2, y: 0)
                        context.scaleBy(x: scale, y: scale)
                        context.withCGContext { cg in
                            UIGraphicsPushContext(cg)
                            Render.paper(paper, cg)
                            UIGraphicsPopContext()
                        }
                    }.frame(height: 160).shadow(radius: 3)
                    if layoutStyle == .simple {
                        DisclosureGroup(isExpanded: $showSizes) {
                            InlineGrid(minimum: 126) { sizeButtons }
                        } label: {
                            HStack {
                                Text("标准尺寸")
                                Spacer()
                                Text(paper.format?.rawValue ?? "自定义").foregroundStyle(.secondary)
                            }
                        }
                        DisclosureGroup("日系与学习纸张", isExpanded: $showStyles) {
                            InlineGrid(minimum: 103) { styleButtons }
                        }
                    } else {
                        Menu {
                            sizeButtons
                        } label: {
                            HStack {
                                Text("标准尺寸")
                                Spacer()
                                Text(paper.format?.label ?? "自定义")
                            }
                        }
                        Menu("日系与学习纸张", systemImage: "rectangle.grid.2x2") { styleButtons }
                    }
                    Picker("信笺", selection: $paper.school) {
                        Text("基础纸").tag(nil as Campus?)
                        ForEach(Campus.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }.formChoices().onChange(of: paper.school) { _, new in paper.line = new?.color ?? 0x6E999C }
                    Picker("纸面", selection: $paper.pattern) {
                        ForEach(Pattern.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.formChoices()
                    Adjust("页边距 mm", Binding(get: { paper.margin ?? 0 }, set: { paper.margin = $0 }), 0...24)
                    Adjust(
                        "宽度",
                        Binding(
                            get: { paper.width },
                            set: {
                                paper.width = $0
                                paper.printWidth = nil
                                paper.printHeight = nil
                            }), 190...3000)
                    Adjust(
                        "高度",
                        Binding(
                            get: { paper.height },
                            set: {
                                paper.height = $0
                                paper.printWidth = nil
                                paper.printHeight = nil
                            }), 190...3000)
                    Button("切换横纵向", systemImage: "rectangle.rotate") {
                        let w = paper.width
                        paper.width = paper.height
                        paper.height = w
                        let pts = paper.printWidth
                        paper.printWidth = paper.printHeight
                        paper.printHeight = pts
                    }
                    ColorPicker("纸色", selection: $paper.base.color, supportsOpacity: false)
                    ColorPicker("线色", selection: $paper.line.color, supportsOpacity: false)
                    Adjust("间距", $paper.step, 8...120)
                    Adjust("透明度", $paper.opacity, 0...1)
                }
                if paper.school != nil {
                    Section("校徽水印") {
                        Adjust("水平", $paper.markX, 0...1)
                        Adjust("垂直", $paper.markY, 0...1)
                        Adjust("尺寸", $paper.markSize, 0.1...1)
                        Adjust("透明度", $paper.markOpacity, 0...1)
                    }
                }
            }.navigationTitle("纸张").navigationBarTitleDisplayMode(.inline).toolbar { Button("完成") { dismiss() } }
        }
    }
}
