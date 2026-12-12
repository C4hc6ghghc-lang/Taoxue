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
    case move = "移动纸张"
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
    var width = 3.0, color = 0x111111, pencilOnly = false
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
    @Published var drawing = false
    var center: CGPoint { board?.centerOnPage ?? .zero }
    func resizeInk(_ factor: CGFloat) { board?.resizeInk(factor) }
}
final class Backing: UIView {
    var page = Leaf()
    var files: [Material] = []
    var cache: [UUID: UIImage] = [:]
    var selected: UUID?
    var highlight = UIColor.black { didSet { if highlight != oldValue { setNeedsDisplay() } } }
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
        c.setStrokeColor(highlight.cgColor)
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
        backdrop.layer.shadowColor = UIColor.black.cgColor
        backdrop.layer.shadowOpacity = 0.14
        backdrop.layer.shadowRadius = 4
        backdrop.layer.shadowOffset = CGSize(width: 0, height: 2)
        ink.backgroundColor = .clear
        ink.delaysContentTouches = false
        ink.alwaysBounceHorizontal = true
        ink.showsHorizontalScrollIndicator = false
        ink.showsVerticalScrollIndicator = false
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
        view.layer.borderColor = backdrop.highlight.cgColor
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
    private var layingOut = false
    func fitPaper() {
        previousSize = .zero
        setNeedsLayout()
        layoutIfNeeded()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0, pageSize.width > 0, previousSize != bounds.size else { return }
        let first = previousSize == .zero
        let oldCenter = centerOnPage
        let oldFit = max(0.05, (previousSize.width - 6) / pageSize.width)
        let ratio = first ? 1 : ink.zoomScale / oldFit
        previousSize = bounds.size
        layingOut = true
        ink.frame = bounds
        ink.minimumZoomScale = 0.01
        ink.maximumZoomScale = 8
        ink.zoomScale = 1
        ink.contentSize = pageSize
        backdrop.bounds = CGRect(origin: .zero, size: pageSize)
        backdrop.layer.shadowPath = UIBezierPath(rect: backdrop.bounds).cgPath
        backdrop.contentScaleFactor = min(3, 3600 / max(pageSize.width, pageSize.height))
        let fit = max(0.05, (bounds.width - 6) / pageSize.width)
        ink.minimumZoomScale = min(fit, bounds.height / pageSize.height) * 0.6
        ink.zoomScale = min(8, max(ink.minimumZoomScale, fit * ratio))
        layingOut = false
        align()
        let offset = CGPoint(
            x: oldCenter.x * ink.zoomScale - bounds.midX, y: oldCenter.y * ink.zoomScale - bounds.midY)
        ink.contentOffset = first ? CGPoint(x: (pageSize.width * ink.zoomScale - bounds.width) / 2, y: -3) : offset
        sync()
    }
    func align() {
        guard !layingOut else { return }
        let paperWidth = pageSize.width * ink.zoomScale
        let paperHeight = pageSize.height * ink.zoomScale
        let dx = max(bounds.width * 0.36, (bounds.width - paperWidth) / 2)
        let dy = max(bounds.height * 0.33, (bounds.height - paperHeight) / 2)
        let inset = UIEdgeInsets(top: dy, left: dx, bottom: max(dy, bounds.height - paperHeight - 3), right: dx)
        if ink.contentInset != inset { ink.contentInset = inset }
    }
    func sync() {
        guard !layingOut else { return }
        backdrop.transform = CGAffineTransform(scaleX: ink.zoomScale, y: ink.zoomScale)
        backdrop.center = CGPoint(
            x: pageSize.width * ink.zoomScale / 2 - ink.contentOffset.x,
            y: pageSize.height * ink.zoomScale / 2 - ink.contentOffset.y)
        positionText()
        (superview as? PageStack)?.positionCorners()
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) { sync() }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        align()
        sync()
    }
    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) { link?.drawing = true }
    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) { link?.drawing = false }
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
/// Only the small folds intercept a finger. Pencil input passes straight through.
private final class PaperFold: UIView {
    let forward: Bool
    let flap = CAShapeLayer()
    var turn: (() -> Void)?
    private var start = CGPoint.zero
    init(forward: Bool) {
        self.forward = forward
        super.init(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = forward ? "下一页" : "上一页"
        layer.addSublayer(flap)
        flap.fillColor = UIColor(white: 0.92, alpha: 0.98).cgColor
        flap.strokeColor = UIColor(white: 0.3, alpha: 0.24).cgColor
        flap.lineWidth = 0.6
        flap.shadowColor = UIColor.black.cgColor
        flap.shadowOpacity = 0.23
        flap.shadowRadius = 4
        flap.shadowOffset = CGSize(width: forward ? -2 : 2, height: -2)
        fold(0)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func accessibilityActivate() -> Bool {
        turn?()
        return true
    }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if event?.allTouches?.contains(where: { $0.type == .pencil }) == true { return false }
        return super.point(inside: point, with: event)
    }
    private func fold(_ extent: CGFloat) {
        let d: CGFloat = forward ? -1 : 1
        let x: CGFloat = forward ? bounds.width : 0
        let y = bounds.height
        let edge = 21 + min(95, max(0, extent * 0.82))
        let p = UIBezierPath()
        p.move(to: CGPoint(x: x + d * edge, y: y))
        p.addQuadCurve(
            to: CGPoint(x: x + d * edge * 0.87, y: y - edge * 0.87),
            controlPoint: CGPoint(x: x + d * edge * 0.71, y: y - edge * 0.39))
        p.addQuadCurve(
            to: CGPoint(x: x, y: y - edge), controlPoint: CGPoint(x: x + d * edge * 0.4, y: y - edge * 0.74))
        p.close()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flap.path = p.cgPath
        CATransaction.commit()
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        start = touches.first?.location(in: superview) ?? .zero
        fold(14)
    }
    private func progress(_ p: CGPoint) -> CGFloat {
        (forward ? start.x - p.x : p.x - start.x) + max(0, start.y - p.y) * 0.72
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let p = touches.first?.location(in: superview) { fold(progress(p)) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        fold(0)
        guard let p = touches.first?.location(in: superview) else { return }
        if progress(p) > 25 || hypot(start.x - p.x, start.y - p.y) < 9 { turn?() }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { fold(0) }
}

final class PageStack: UIView {
    private let left = PaperFold(forward: false)
    private let right = PaperFold(forward: true)
    private var pageID: UUID?
    private var index = 0
    private var board: Board?
    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        addSubview(left)
        addSubview(right)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() {
        super.layoutSubviews()
        board?.frame = bounds
        positionCorners()
    }
    func positionCorners() {
        guard let rect = board?.backdrop.frame else { return }
        let y = max(0, min(bounds.maxY, rect.maxY) - 40)
        left.frame.origin = CGPoint(x: max(0, rect.minX), y: y)
        right.frame.origin = CGPoint(x: min(bounds.maxX, rect.maxX) - 40, y: y)
    }
    func show(_ host: CanvasHost) {
        let change = pageID != host.page.id
        let previous = board
        let forward = host.index > index
        if change {
            previous?.ink.delegate = nil
            let fresh = Board(page: host.page, link: host.link, failure: host.failure)
            fresh.frame = bounds
            board = fresh
            pageID = host.page.id
        }
        guard let board else { return }
        board.saved = host.saved
        board.update = host.update
        board.open = host.open
        board.edit = host.edit
        board.backgroundColor = UIColor(rgb: host.palette.background)
        board.backdrop.highlight = UIColor(rgb: host.palette.selection)
        board.configure(host.tools, page: host.page, files: host.files)
        left.isHidden = host.index == 0
        right.isHidden = host.index + 1 >= host.count
        let turn = host.turn
        left.turn = { turn(-1) }
        right.turn = { turn(1) }
        if change {
            board.layoutIfNeeded()
            if let previous, host.index != index, window != nil, !UIAccessibility.isReduceMotionEnabled {
                let curl: UIView.AnimationOptions = forward ? .transitionCurlUp : .transitionCurlDown
                UIView.transition(with: self, duration: 0.46, options: [curl, .beginFromCurrentState]) {
                    previous.removeFromSuperview()
                    self.insertSubview(board, at: 0)
                }
            } else {
                previous?.removeFromSuperview()
                insertSubview(board, at: 0)
            }
            positionCorners()
        }
        index = host.index
    }
}

struct CanvasHost: UIViewRepresentable {
    let index: Int
    let count: Int
    let turn: (Int) -> Void
    @Environment(\.palette) var palette
    let page: Leaf
    let files: [Material]
    let tools: Tools
    @ObservedObject var link: CanvasLink
    let saved: (PKDrawing) -> Void
    let update: (Element) -> Void
    let open: (UUID) -> Void
    let edit: (Element) -> Void
    let failure: (Error) -> Void
    func makeUIView(context: Context) -> PageStack { PageStack(frame: .zero) }
    func updateUIView(_ stack: PageStack, context: Context) { stack.show(self) }
}
