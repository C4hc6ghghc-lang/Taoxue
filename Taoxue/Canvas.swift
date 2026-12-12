import PDFKit
import PencilKit
import SwiftUI
import UIKit

enum Instrument: String, CaseIterable {
    case pen = "钢笔"
    case gel = "中性笔"
    case pencil = "铅笔"
    case highlight = "荧光笔"
    case eraser = "橡皮擦"
    case lasso = "套索"
    case size = "缩放笔迹"
    case select = "对象"
    case move = "移动"
    var symbol: String {
        switch self {
        case .pen: "fountainpen.tip"
        case .gel: "pencil.tip"
        case .pencil: "pencil"
        case .highlight: "highlighter"
        case .eraser: "eraser"
        case .lasso: "lasso"
        case .size: "rectangle.dashed"
        case .select: "cursorarrow"
        case .move: "hand.draw"
        }
    }
}
struct Tools: Equatable {
    var mode = Instrument.pen
    var width = 3.0, color = 0x162C3B, pencilOnly = false
    var pk: PKTool {
        let ink: PKInk.InkType
        switch mode {
        case .eraser: return PKEraserTool(.bitmap, width: max(width, 8))
        case .lasso: return PKLassoTool()
        case .gel: ink = .monoline
        case .pencil: ink = .pencil
        case .highlight: ink = .marker
        default: ink = .fountainPen
        }
        let range = ink.validWidthRange
        return PKInkingTool(
            ink, color: UIColor(rgb: color), width: min(range.upperBound, max(width, range.lowerBound)))
    }
}
@MainActor final class CanvasLink: ObservableObject {
    weak var board: Board?
    @Published var selected: UUID?
    var center: CGPoint { board?.centerOnPage ?? .zero }
    func resizeInk(_ factor: CGFloat) { board?.resizeInk(factor) }
}
final class Backing: UIView {
    var page = Leaf()
    var files: [Material] = []
    var cache: [UUID: UIImage] = [:]
    var selected: UUID?
    var region = CGRect.null
    func refresh(_ new: Leaf, _ materials: [Material], _ id: UUID?) {
        let previous = page
        page = new
        files = materials
        selected = id
        if previous.id != new.id { cache.removeAll() }
        for e in page.objects where cache[e.id] == nil {
            if e.kind == .photo {
                cache[e.id] = UIImage(contentsOfFile: Disk.url(e.value).path)
            } else if e.kind == .page, let file = materials.first(where: { $0.id == e.reference }) {
                let key = page.id
                DispatchQueue.global(qos: .userInitiated).async {
                    guard let pdf = PDFDocument(url: Disk.url(file.preview)), let p = pdf.page(at: e.page) else {
                        return
                    }
                    let image = p.thumbnail(of: CGSize(width: 1600, height: 2100), for: .cropBox)
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.page.id == key else { return }
                        self.cache[e.id] = image
                        self.setNeedsDisplay()
                    }
                }
            }
        }
        setNeedsDisplay()
    }
    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        Render.paper(page.paper, c)
        for e in page.objects {
            if e.kind != .page || cache[e.id] != nil { Render.object(e, files, c, cached: cache[e.id]) }
        }
        c.setStrokeColor(UIColor.systemTeal.cgColor)
        c.setLineWidth(2)
        c.setLineDash(phase: 0, lengths: [8, 5])
        if let e = page.objects.first(where: { $0.id == selected }) {
            c.saveGState()
            c.translateBy(x: e.rect.midX, y: e.rect.midY)
            c.rotate(by: e.angle)
            c.stroke(CGRect(x: -e.width / 2, y: -e.height / 2, width: e.width, height: e.height))
            c.restoreGState()
        }
        if !region.isNull { c.stroke(region) }
    }
}

final class Board: UIView, PKCanvasViewDelegate, UITextViewDelegate {
    let ink = PKCanvasView()
    let backdrop = Backing()
    weak var link: CanvasLink?
    var tools = Tools()
    var saved: ((PKDrawing) -> Void)?
    var update: ((Element) -> Void)?
    var open: ((UUID) -> Void)?
    var edit: ((Element) -> Void)?
    private var start = CGPoint.zero, original: Element?
    private var previousSize = CGSize.zero, pageSize = CGSize.zero
    private lazy var drag = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
    var centerOnPage: CGPoint { convert(CGPoint(x: bounds.midX, y: bounds.midY), to: backdrop) }
    init(page: Leaf, link: CanvasLink, failure: @escaping (Error) -> Void) {
        super.init(frame: .zero)
        self.link = link
        link.board = self
        clipsToBounds = true
        addSubview(backdrop)
        addSubview(ink)
        ink.backgroundColor = .clear
        ink.isOpaque = false
        ink.overrideUserInterfaceStyle = .light
        ink.contentInsetAdjustmentBehavior = .never
        ink.alwaysBounceVertical = true
        if let name = page.ink {
            do { ink.drawing = try PKDrawing(data: Data(contentsOf: Disk.url(name))) } catch {
                DispatchQueue.main.async { failure(error) }
            }
        }
        ink.delegate = self
        drag.maximumNumberOfTouches = 1
        ink.addGestureRecognizer(drag)
        ink.addGestureRecognizer(tap)
    }
    required init?(coder: NSCoder) { fatalError() }
    private var inline: UITextView?
    private var typing: Element?
    func beginText(_ item: Element) {
        finishText()
        let view = UITextView()
        typing = item
        inline = view
        view.delegate = self
        view.overrideUserInterfaceStyle = .light
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.font = UIFont.systemFont(ofSize: max(16, item.style.size * ink.zoomScale))
        view.textColor = UIColor(rgb: item.style.color)
        view.backgroundColor = UIColor.white.withAlphaComponent(0.94)
        view.layer.borderColor = UIColor.systemTeal.cgColor
        view.layer.borderWidth = 1
        view.layer.cornerRadius = 4
        let bar = UIToolbar()
        bar.items = [
            UIBarButtonItem(barButtonSystemItem: .undo, target: self, action: #selector(undoText)),
            UIBarButtonItem(barButtonSystemItem: .redo, target: self, action: #selector(redoText)),
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            UIBarButtonItem(title: "排版", style: .plain, target: self, action: #selector(styleText)),
            UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(finishText)),
        ]
        bar.sizeToFit()
        view.inputAccessoryView = bar
        addSubview(view)
        positionText()
        view.becomeFirstResponder()
    }
    func positionText() {
        guard let item = typing, let view = inline else { return }
        let box = backdrop.convert(item.rect, to: self)
        let width = min(bounds.width - 12, max(box.width, 130))
        let height = min(
            max(64, view.sizeThatFits(CGSize(width: width, height: 10000)).height + 12),
            max(64, bounds.height * 0.6))
        view.frame = CGRect(
            x: max(6, min(bounds.width - width - 6, box.minX)), y: max(0, min(box.minY, bounds.height - height)),
            width: width, height: height)
    }
    func textViewDidChange(_ textView: UITextView) {
        guard var value = typing else { return }
        value.value = textView.text
        value.fitText()
        typing = value
        update?(value)
        positionText()
    }
    func textViewDidEndEditing(_ textView: UITextView) { finishText() }
    @objc func undoText() { inline?.undoManager?.undo() }
    @objc func redoText() { inline?.undoManager?.redo() }
    @objc func styleText() {
        guard let item = typing else { return }
        finishText()
        edit?(item)
    }
    @objc func finishText() {
        guard let view = inline else { return }
        let id = typing?.id
        typing = nil
        inline = nil
        view.delegate = nil
        view.resignFirstResponder()
        view.removeFromSuperview()
        if !view.text.isEmpty { link?.selected = id }
    }
    func configure(_ t: Tools, page: Leaf, files: [Material]) {
        if pageSize != page.paper.size {
            pageSize = page.paper.size
            previousSize = .zero
            setNeedsLayout()
        }
        if backdrop.page.id != page.id || backdrop.page.paper != page.paper
            || backdrop.page.objects != page.objects || backdrop.selected != link?.selected
        {
            backdrop.refresh(page, files, link?.selected)
        }
        if tools != t || !configured {
            configured = true
            tools = t
            ink.tool = t.pk
            ink.drawingPolicy = t.pencilOnly ? .pencilOnly : .anyInput
            drag.isEnabled = t.mode == .select || t.mode == .size
            tap.isEnabled = t.mode == .select || t.mode == .move
            ink.drawingGestureRecognizer.isEnabled = !drag.isEnabled && t.mode != .move
            ink.panGestureRecognizer.minimumNumberOfTouches = t.mode == .move ? 1 : 2
            if t.mode != .size {
                backdrop.region = .null
                backdrop.setNeedsDisplay()
            }
        }
    }
    private var configured = false
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, pageSize.width > 0, previousSize != bounds.size else { return }
        previousSize = bounds.size
        ink.frame = bounds
        ink.minimumZoomScale = 0.01
        ink.maximumZoomScale = 8
        ink.zoomScale = 1
        ink.contentSize = pageSize
        backdrop.bounds = CGRect(origin: .zero, size: pageSize)
        backdrop.contentScaleFactor = min(2, 3200 / max(pageSize.width, pageSize.height))
        let fit = max(0.05, (bounds.width - 24) / pageSize.width)
        ink.minimumZoomScale = min(fit, bounds.height / pageSize.height) * 0.7
        ink.zoomScale = min(8, fit)
        align()
        ink.contentOffset = CGPoint(x: -ink.contentInset.left, y: -ink.contentInset.top)
        sync()
    }
    func align() {
        let dx = max(0, (bounds.width - pageSize.width * ink.zoomScale) / 2)
        let dy = max(12, (bounds.height - pageSize.height * ink.zoomScale) / 2)
        let inset = UIEdgeInsets(top: dy, left: dx, bottom: dy, right: dx)
        if ink.contentInset != inset { ink.contentInset = inset }
    }
    func sync() {
        backdrop.transform = CGAffineTransform(scaleX: ink.zoomScale, y: ink.zoomScale)
        backdrop.center = CGPoint(
            x: pageSize.width * ink.zoomScale / 2 - ink.contentOffset.x,
            y: pageSize.height * ink.zoomScale / 2 - ink.contentOffset.y)
        positionText()
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) { sync() }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        align()
        sync()
    }
    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { saved?(canvasView.drawing) }
    func hit(_ pos: CGPoint) -> Element? {
        backdrop.page.objects.reversed().first { e in
            let p = CGPoint(x: pos.x - e.rect.midX, y: pos.y - e.rect.midY).applying(
                CGAffineTransform(rotationAngle: -e.angle))
            return abs(p.x) <= e.width / 2 && abs(p.y) <= e.height / 2
        }
    }
    @objc func tapped(_ t: UITapGestureRecognizer) {
        finishText()
        let obj = hit(t.location(in: backdrop))
        if tools.mode == .select {
            if let obj, obj.id == link?.selected, obj.kind == .text { edit?(obj) }
            link?.selected = obj?.id
        }
        if obj?.kind == .link, let id = obj?.reference { open?(id) }
    }
    @objc func pan(_ g: UIPanGestureRecognizer) {
        let p = g.location(in: backdrop)
        if g.state == .began {
            finishText()
            start = p
            original = hit(p)
            if tools.mode == .select { link?.selected = original?.id }
        }
        if tools.mode == .size {
            backdrop.region =
                CGRect(x: start.x, y: start.y, width: p.x - start.x, height: p.y - start.y).standardized
            backdrop.setNeedsDisplay()
        } else if var e = original {
            e.x = (e.x + p.x - start.x).clamped((20 - e.width)...(pageSize.width - 20))
            e.y = (e.y + p.y - start.y).clamped((20 - e.height)...(pageSize.height - 20))
            update?(e)
        }
    }
    func resizeInk(_ factor: CGFloat) {
        let r = backdrop.region
        guard !r.isNull else { return }
        let matrix = CGAffineTransform(translationX: r.midX, y: r.midY).scaledBy(x: factor, y: factor)
            .translatedBy(x: -r.midX, y: -r.midY)
        let strokes = ink.drawing.strokes.map { s -> PKStroke in
            guard r.contains(s.renderBounds) else { return s }
            var copy = s
            copy.transform = s.transform.concatenating(matrix)
            return copy
        }
        replace(PKDrawing(strokes: strokes))
        backdrop.region = r.applying(matrix)
        backdrop.setNeedsDisplay()
    }
    func replace(_ drawing: PKDrawing) {
        let old = ink.drawing
        ink.undoManager?.registerUndo(withTarget: self) { $0.replace(old) }
        ink.drawing = drawing
    }
}
struct CanvasHost: UIViewRepresentable {
    let page: Leaf
    let files: [Material]
    let tools: Tools
    @ObservedObject var link: CanvasLink
    let saved: (PKDrawing) -> Void
    let update: (Element) -> Void
    let open: (UUID) -> Void
    let edit: (Element) -> Void
    let failure: (Error) -> Void
    func makeUIView(context: Context) -> Board { Board(page: page, link: link, failure: failure) }
    func updateUIView(_ board: Board, context: Context) {
        board.saved = saved
        board.update = update
        board.open = open
        board.edit = edit
        board.configure(tools, page: page, files: files)
    }
}
