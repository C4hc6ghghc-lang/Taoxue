import PDFKit
import PencilKit
import SwiftUI
import UIKit

struct Tools: Equatable {
    var mode = Instrument.pen
    var tidy = false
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
    var trackPet = false
    var drawing = false { didSet { if trackPet && oldValue != drawing { objectWillChange.send() } } }
    var center: CGPoint { board?.centerOnPage ?? .zero }
    var writingBoard: Board? { board?.flow?.editingBoard ?? board }
    func resizeInk(_ factor: CGFloat) { writingBoard?.resizeInk(factor) }
}
final class Backing: UIView {
    var doubleMargin = false { didSet { if doubleMargin != oldValue { invalidateTiles() } } }
    var isPreview = false
    var page = Leaf()
    var files: [Material] = []
    var cache: [UUID: UIImage] = [:]
    var omit: UUID? { didSet { if omit != oldValue { invalidateTiles() } } }
    var transient: Element? { didSet { if transient != oldValue { invalidateTiles() } } }
    var previewPixels: Int?
    private var requests = [UUID: Operation]()
    private var requestedPixels = [UUID: Int]()
    deinit {
        detailWork?.cancel()
        for operation in requests.values { operation.cancel() }
    }
    var selected: UUID?
    var highlight = UIColor.black { didSet { if highlight != oldValue { invalidateTiles() } } }
    var region = CGRect.null
    private var pictures: [Element] = []
    private var unavailable: Set<UUID> = []
    private var imagePlan: PreviewBudget?
    func refresh(_ new: Leaf, _ materials: [Material], _ id: UUID?) {
        let previous = page
        let oldFiles = files
        page = new
        files = materials
        selected = id
        let updated = new.objects.filter(\.isImage)
        for old in pictures {
            if previous.id == new.id, let item = updated.first(where: { $0.id == old.id }),
                old.kind == item.kind, old.value == item.value, old.reference == item.reference,
                old.page == item.page, old.locked == item.locked,
                old.reference == nil
                    || oldFiles.first(where: { $0.id == old.reference })?.preview
                        == files.first(where: { $0.id == item.reference })?.preview
            {
                continue
            }
            requests.removeValue(forKey: old.id)?.cancel()
            cache[old.id] = nil
            requestedPixels[old.id] = nil
            unavailable.remove(old.id)
            for tile in tiles.values where tile.detail?.element.id == old.id { tile.detail = nil }
        }
        pictures = updated
        imagePlan = nil
        if isPreview || rasterDensity > 0 { requestImages() }
        invalidateTiles()
        if previous.objects != page.objects { scheduleDetail() }
    }

    private func requestImages() {
        guard !pictures.isEmpty else { return }
        let budget = PreviewBudget(
            pixels: previewPixels ?? 2200, count: pictures.count, moving: moving, density: rasterDensity)
        guard imagePlan != budget else { return }
        imagePlan = budget
        for e in pictures where requests[e.id] == nil && !unavailable.contains(e.id) {
            let limit = budget.resolution(e)
            if let pixels = requestedPixels[e.id], pixels <= budget.maximum, pixels >= limit { continue }
            guard
                let name = e.kind == .photo ? e.value : files.first(where: { $0.id == e.reference })?.preview
            else {
                unavailable.insert(e.id)
                continue
            }
            let url = Disk.url(name)
            if e.kind == .page {
                let pool = PageResources.shared
                if let hit = pool.cached(pool.key(e, url: url, limit: limit)) {
                    cache[e.id] = hit
                    requestedPixels[e.id] = limit
                    invalidateTiles()
                    continue
                }
                if cache[e.id] == nil && limit > 768,
                    let small = pool.cached(pool.key(e, url: url, limit: 768))
                {
                    cache[e.id] = small
                    requestedPixels[e.id] = 768
                    invalidateTiles()
                }
            }
            let key = page.id
            let work = BlockOperation()
            work.addExecutionBlock { [weak self, weak work] in
                guard work?.isCancelled == false else { return }
                let image = autoreleasepool { PagePreview.preview(e, url: url, limit: limit) }
                DispatchQueue.main.async { [weak self, weak work] in
                    guard let self, let work, self.page.id == key, self.requests[e.id] === work else {
                        return
                    }
                    self.requests[e.id] = nil
                    if let image {
                        self.requestedPixels[e.id] = limit
                        self.cache[e.id] = image
                    } else {
                        self.unavailable.insert(e.id)
                    }
                    self.invalidateTiles()
                    if e.kind == .page && e.locked == true { self.scheduleDetail() }
                    if self.imagePlan != budget {
                        self.imagePlan = nil
                        self.requestImages()
                    }
                }
            }
            requests[e.id] = work
            PagePreview.queue.addOperation(work)
        }
    }
    func reclaim() {
        detailWork?.cancel()
        for value in requests.values { value.cancel() }
        requests.removeAll()
        requestedPixels.removeAll()
        cache.removeAll()
        imagePlan = nil
        plan = nil
        rasterDensity = 0
        for tile in tiles.values { tile.removeFromSuperview() }
        tiles.removeAll()
    }

    private var tiles: [PaperTiles.Key: PaperTile] = [:]
    private var plan: PaperTiles?
    private var face: ExamFace?
    private(set) var rasterDensity: CGFloat = 0
    var renderedPixels: CGFloat {
        tiles.values.reduce(CGFloat.zero) { $0 + $1.bounds.width * $1.bounds.height }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if isPreview {
            if face == nil {
                let preview = ExamFace()
                preview.owner = self
                preview.contentMode = .redraw
                addSubview(preview)
                face = preview
            }
            face?.frame = bounds
        }
    }
    // Open the source once per settled viewport. A quick thumbnail remains visible
    // while the small print in a zoomed textbook is re-rasterized off the main thread.
    private var detailWork: BlockOperation?
    private var moving = false
    var detailCount: Int { tiles.values.filter { $0.detail != nil }.count }
    private func scheduleDetail() {
        detailWork?.cancel()
        detailWork = nil
        guard !isPreview, !moving, !tiles.isEmpty,
            let item = page.objects.first(where: { $0.kind == .page && $0.locked == true && $0.angle == 0 }),
            let material = files.first(where: { $0.id == item.reference }),
            let preview = requestedPixels[item.id],
            CGFloat(max(item.width, item.height)) * rasterDensity > CGFloat(preview) * 1.04
        else { return }
        let visible = tiles.compactMap { key, tile -> (PaperTiles.Key, CGRect)? in
            guard tile.detail?.element != item, item.rect.intersects(tile.area) else { return nil }
            return (key, tile.area)
        }
        guard !visible.isEmpty else { return }
        let url = Disk.url(material.preview)
        let scale = rasterDensity
        let op = BlockOperation()
        detailWork = op
        op.queuePriority = .low
        op.addExecutionBlock { [weak self, weak op] in
            guard op?.isCancelled == false else { return }
            PageResources.shared.withPage(at: url, index: item.page) { source in
                for (key, area) in visible {
                    guard op?.isCancelled == false else { return }
                    let image = autoreleasepool {
                        PagePreview.pdfImage(item, source, area: area, density: scale)
                    }
                    DispatchQueue.main.async { [weak self, weak op] in
                        guard let self, let op, self.detailWork === op, !op.isCancelled,
                            let tile = self.tiles[key], tile.area == area, tile.density == scale
                        else { return }
                        tile.detail = (item, image)
                        tile.setNeedsDisplay()
                    }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (Performance.constrained ? 0.32 : 0.16)) {
            [weak op] in
            guard let op, !op.isCancelled else { return }
            PagePreview.queue.addOperation(op)
        }
    }
    func present(visible: CGRect, density: CGFloat, moving: Bool, padding: CGFloat) {
        guard !isPreview else { return }
        // Reuse existing tiles during a pinch, then match the exact screen resolution at rest.
        let keep = moving && density >= rasterDensity * 0.74 && density <= rasterDensity * 1.4
        let pixels = keep ? rasterDensity : density
        let next = PaperTiles(paper: page.paper.size, visible: visible, density: pixels, padding: padding)
        let changed = self.moving != moving
        self.moving = moving
        guard next != plan else {
            if changed || imagePlan?.pixels != previewPixels && !pictures.isEmpty {
                requestImages()
                scheduleDetail()
            }
            return
        }
        let regions = next?.regions ?? [:]
        let reset = plan?.density != next?.density || plan?.paper != next?.paper
        plan = next
        rasterDensity = pixels
        requestImages()
        for (key, tile) in tiles where reset || regions[key] == nil {
            tile.removeFromSuperview()
            tiles[key] = nil
        }
        for (key, area) in regions where tiles[key] == nil {
            let tile = PaperTile(area, density: pixels, owner: self)
            tiles[key] = tile
            addSubview(tile)
        }
        scheduleDetail()
    }
    func invalidateTiles() {
        face?.setNeedsDisplay()
        for tile in tiles.values { tile.setNeedsDisplay() }
    }
    fileprivate func paint(_ c: CGContext, screen: CGFloat?, tile: PaperTile? = nil) {
        c.interpolationQuality = .high
        Render.paper(page.paper, c, screen: screen)
        if doubleMargin { Render.divider(page.paper, in: c) }
        let clip = c.boundingBoxOfClipPath
        for object in page.objects where object.id != omit {
            let e = transient?.id == object.id ? (transient ?? object) : object
            if e.angle == 0 && !e.rect.intersects(clip) { continue }
            if let tile, let detail = tile.detail, detail.element == e {
                detail.image.draw(in: tile.area)
            } else if !e.isImage || cache[e.id] != nil {
                Render.object(e, files, c, cached: cache[e.id])
            } else if unavailable.contains(e.id) && e.locked == true {
                let font = UIFont.systemFont(ofSize: max(12, e.width / 34), weight: .medium)
                ("底页读取失败，请重新打开资料" as NSString).draw(
                    in: e.rect.insetBy(dx: 20, dy: 32),
                    withAttributes: [.font: font, .foregroundColor: UIColor.darkGray])
            }
        }
        c.setStrokeColor(highlight.cgColor)
        c.setLineWidth(2)
        c.setLineDash(phase: 0, lengths: [8, 5])
        if !region.isNull { c.stroke(region) }
    }
}

// The logical paper is just a coordinate space. No page-sized bitmap, even on a
// 3000 x 3000 sheet. Each live tile owns at most 768 x 768 pixels.
private final class PaperTile: UIView {
    var detail: (element: Element, image: UIImage)?
    weak var owner: Backing?
    let area: CGRect
    let density: CGFloat
    init(_ area: CGRect, density: CGFloat, owner: Backing) {
        self.area = area
        self.density = density
        self.owner = owner
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = true
        contentScaleFactor = 1
        bounds = CGRect(x: 0, y: 0, width: area.width * density, height: area.height * density)
        transform = CGAffineTransform(scaleX: 1 / density, y: 1 / density)
        center = CGPoint(x: area.midX, y: area.midY)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if contentScaleFactor != 1 { contentScaleFactor = 1 }
    }
    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext(), let owner else { return }
        c.scaleBy(x: density, y: density)
        c.translateBy(x: -area.minX, y: -area.minY)
        owner.paint(c, screen: density, tile: self)
    }
}

private final class ExamFace: UIView {
    weak var owner: Backing?
    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext(), let owner else { return }
        c.scaleBy(x: bounds.width / owner.page.paper.width, y: bounds.height / owner.page.paper.height)
        owner.paint(c, screen: nil)
    }
}

// UIKit otherwise permits sibling responders to share the window's undo manager.
// Isolate live pages, including floating notes, and cap the lifetime of old drawings.
final class InkCanvas: PKCanvasView {
    private let history: UndoManager = {
        let value = UndoManager()
        value.levelsOfUndo = 48
        return value
    }()
    override var undoManager: UndoManager? { history }
}

final class Board: UIView, PKCanvasViewDelegate, UITextViewDelegate {
    let ink = InkCanvas()
    let backdrop = Backing()
    private let controls = ObjectControls(frame: .zero)
    var linkIsDrawing: Bool { link?.drawing == true }
    weak var link: CanvasLink?
    var tools = Tools()
    private(set) var inkLoaded = true
    var saved: ((PKDrawing) -> Void)?
    var update: ((Element) -> Void)?
    var open: ((UUID, Int) -> Void)?
    var edit: ((Element) -> Void)?
    private var start = CGPoint.zero
    private var previousSize = CGSize.zero, pageSize = CGSize.zero
    var bindingEdge: BindingEdge = .free {
        didSet {
            if oldValue != bindingEdge && flow == nil && !bounds.isEmpty {
                align()
                settleEdge()
            }
        }
    }
    private func settleEdge() {
        guard flow == nil, bindingEdge != .free, !layingOut, pageSize.width > 0 else { return }
        let fit = bounds.width / pageSize.width
        if bindingEdge == .both && ink.zoomScale < fit { ink.zoomScale = fit }
        let x = bindingEdge.restingX(viewport: bounds.width, paper: pageSize.width * ink.zoomScale,
                                     proposed: ink.contentOffset.x)
        if abs(ink.contentOffset.x - x) > 0.01 { ink.contentOffset.x = x }
    }
    var initialNoteBounds: CGRect?
    private lazy var drag = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
    private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
    weak var flow: PaperScroll?
    var activatePage: (() -> Void)?
    var strokeContact: ((Bool) -> Void)?
    private let response = PanResponse()
    private(set) var paperWindow: PaperWindow?
    private var tilePadding: CGFloat = 40
    private var flowMoving = false
    func place(in next: PaperWindow, moving: Bool) {
        let changed = next != paperWindow
        guard changed || flowMoving != moving || backdrop.rasterDensity == 0 else { return }
        flowMoving = moving
        if changed {
            let zoomChanged = paperWindow?.scale != next.scale
            paperWindow = next
            layingOut = true
            if frame != next.frame { frame = next.frame }
            if controls.frame != bounds { controls.frame = bounds }
            if ink.frame != bounds { ink.frame = bounds }
            if zoomChanged || backdrop.bounds.size != pageSize {
                ink.minimumZoomScale = min(0.01, next.scale)
                ink.maximumZoomScale = max(8, next.scale)
                if backdrop.bounds.size != pageSize {
                    ink.zoomScale = 1
                    ink.contentSize = pageSize
                    backdrop.bounds = CGRect(origin: .zero, size: pageSize)
                    backdrop.layer.shadowPath = UIBezierPath(rect: backdrop.bounds).cgPath
                }
                ink.zoomScale = next.scale
            }
            let margin = max(24, max(-next.offset.x, -next.offset.y) + 1)
            let inset = UIEdgeInsets(top: margin, left: margin, bottom: margin, right: margin)
            if ink.contentInset != inset { ink.contentInset = inset }
            if ink.contentOffset != next.offset { ink.contentOffset = next.offset }
            layingOut = false
        }
        sync()
    }
    func zoomToWrite() {
        if let flow {
            flow.zoomForWriting()
            return
        }
        guard pageSize.width > 0 else { return }
        let center = centerOnPage
        let fit = bounds.width / pageSize.width
        let goal = min(ink.maximumZoomScale, max(1, fit * 1.75))
        if ink.zoomScale >= goal * 0.96 {
            fitPaper()
            return
        }
        ink.setZoomScale(goal, animated: false)
        let x = center.x * goal - bounds.midX
        let y = center.y * goal - bounds.midY
        ink.contentOffset = CGPoint(
            x: max(-3, min(pageSize.width * goal - bounds.width + 3, x)),
            y: max(-3, min(pageSize.height * goal - bounds.height + 3, y)))
        sync()
    }
    var centerOnPage: CGPoint {
        if let flow { return flow.convert(CGPoint(x: flow.bounds.midX, y: flow.bounds.midY), to: backdrop) }
        return convert(CGPoint(x: bounds.midX, y: bounds.midY), to: backdrop)
    }
    init(page: Leaf, link: CanvasLink, failure: @escaping (Error) -> Void, pending: PKDrawing? = nil) {
        super.init(frame: .zero)
        self.link = link
        link.board = self
        clipsToBounds = true
        addSubview(backdrop)
        addSubview(ink)
        controls.board = self
        addSubview(controls)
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
        if let pending {
            ink.drawing = pending
        } else if let name = page.ink {
            do { ink.drawing = try PKDrawing(data: Data(contentsOf: Disk.url(name))) } catch {
                inkLoaded = false
                DispatchQueue.main.async { failure(error) }
            }
        }
        ink.undoManager?.removeAllActions()
        ink.delegate = self
        for name in [
            Performance.changed, ProcessInfo.thermalStateDidChangeNotification,
            .NSProcessInfoPowerStateDidChange,
        ] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(updateResolution), name: name, object: nil)
        }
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
            x: max(6, min(bounds.width - width - 6, box.minX)),
            y: max(0, min(box.minY, bounds.height - height)), width: width, height: height)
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
    func installInk(_ t: Tools) {
        guard inkLoaded, t.mode.canWrite else { return }
        ink.drawingPolicy =
            t.pencilOnly && UIDevice.current.userInterfaceIdiom == .pad ? .pencilOnly : .anyInput
        if #available(iOS 18, *) { ink.isDrawingEnabled = true }
        ink.drawingGestureRecognizer.isEnabled = true
        ink.panGestureRecognizer.minimumNumberOfTouches = 2
        ink.tool = t.pk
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
            if tools.mode != t.mode || !t.tidy { cancelCleanup() }
            configured = true
            tools = t
            if t.mode != .select { controls.finish(commit: false) }
            drag.isEnabled = t.mode == .size
            tap.isEnabled = t.mode == .select
            let writing = inkLoaded && (t.mode.canWrite || t.mode == .eraser || t.mode == .lasso)
            // iPhone also receives capacitive styluses as ordinary direct touches.
            ink.drawingPolicy =
                t.pencilOnly && UIDevice.current.userInterfaceIdiom == .pad ? .pencilOnly : .anyInput
            if writing { ink.tool = t.pk }
            if #available(iOS 18, *) { ink.isDrawingEnabled = writing }
            ink.drawingGestureRecognizer.isEnabled = writing
            ink.panGestureRecognizer.minimumNumberOfTouches = t.mode == .move ? 1 : 2
            if t.mode != .size && !backdrop.region.isNull {
                backdrop.region = .null
                backdrop.invalidateTiles()
            }
        }
        controls.sync()
    }
    private var cleanupTask: Task<Void, Never>?
    private var burstStart: Int?
    private var writingSequence = false
    private var allowsCleanup: Bool { tools.tidy && tools.mode.canWrite && tools.mode != .highlight }
    func cancelCleanup() {
        cleanupTask?.cancel()
        cleanupTask = nil
        burstStart = nil
    }
    private var configured = false
    private var layingOut = false
    func fitPaper() {
        if let flow {
            flow.fitWidth()
            return
        }
        previousSize = .zero
        setNeedsLayout()
        layoutIfNeeded()
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard flow == nil, bounds.width > 0, bounds.height > 0, pageSize.width > 0,
            previousSize != bounds.size
        else { return }
        let first = previousSize == .zero
        // bounds has already changed, while ink still represents the previous viewport.
        let previousOffset = ink.contentOffset
        let previousZoom = max(0.01, ink.zoomScale)
        let oldCenter = CGPoint(
            x: (previousOffset.x + previousSize.width / 2) / previousZoom,
            y: (previousOffset.y + previousSize.height / 2) / previousZoom)
        let oldFit = max(0.05, previousSize.width / pageSize.width)
        let relativeZoom = previousZoom / oldFit
        let fitted = first || abs(relativeZoom - 1) < 0.01
        let ratio = fitted ? 1 : relativeZoom
        previousSize = bounds.size
        layingOut = true
        controls.frame = bounds
        ink.frame = bounds
        ink.minimumZoomScale = 0.01
        ink.maximumZoomScale = 8
        ink.zoomScale = 1
        ink.contentSize = pageSize
        backdrop.bounds = CGRect(origin: .zero, size: pageSize)
        backdrop.layer.shadowPath = UIBezierPath(rect: backdrop.bounds).cgPath

        let fit = max(0.05, bounds.width / pageSize.width)
        ink.minimumZoomScale = min(fit, bounds.height / pageSize.height) * 0.6
        ink.zoomScale = min(8, max(ink.minimumZoomScale, fit * ratio))
        layingOut = false
        align()
        var offset = CGPoint(
            x: oldCenter.x * ink.zoomScale - bounds.midX, y: oldCenter.y * ink.zoomScale - bounds.midY)
        if fitted {
            offset.x = (pageSize.width * ink.zoomScale - bounds.width) / 2
            let last = max(-3, pageSize.height * ink.zoomScale - bounds.height + 3)
            offset.y = first || previousOffset.y <= 1 ? -3 : min(last, max(-3, offset.y))
            if first, let initialNoteBounds {
                offset.y = LayoutRules.noteOrigin(
                    ink: initialNoteBounds, scale: ink.zoomScale, height: bounds.height, last: last)
                self.initialNoteBounds = nil
            }
        }
        ink.contentOffset = offset
        settleEdge()
        sync()
    }
    func align() {
        guard !layingOut else { return }
        let paperWidth = pageSize.width * ink.zoomScale
        let paperHeight = pageSize.height * ink.zoomScale
        let dx = bindingEdge.room(viewport: bounds.width, paper: paperWidth, margin: bounds.width * 0.36)
        let dy = max(bounds.height * 0.33, (bounds.height - paperHeight) / 2)
        let inset = UIEdgeInsets(
            top: dy, left: dx, bottom: max(dy, bounds.height - paperHeight - 3), right: dx)
        if ink.contentInset != inset { ink.contentInset = inset }
    }
    func sync() {
        guard !layingOut else { return }
        displayPaper()
        let transform = CGAffineTransform(scaleX: ink.zoomScale, y: ink.zoomScale)
        if backdrop.transform != transform { backdrop.transform = transform }
        let location = CGPoint(
            x: pageSize.width * ink.zoomScale / 2 - ink.contentOffset.x,
            y: pageSize.height * ink.zoomScale / 2 - ink.contentOffset.y)
        if backdrop.center != location { backdrop.center = location }
        positionText()
        controls.sync()
        (superview as? PageStack)?.positionCorners()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { updateResolution() }
    }
    @objc private func updateResolution() {
        tilePadding = Performance.tilePadding
        backdrop.previewPixels = Performance.constrained ? 1440 : 2300
        displayPaper()
    }
    private func displayPaper() {
        guard !layingOut, pageSize.width > 0, !bounds.isEmpty, !isHidden else { return }
        let scale = ink.zoomScale
        let display = max(1, window?.screen.scale ?? traitCollection.displayScale)
        let rect = CGRect(
            x: ink.contentOffset.x / scale, y: ink.contentOffset.y / scale, width: bounds.width / scale,
            height: bounds.height / scale)
        backdrop.present(
            visible: rect, density: display * scale, moving: flowMoving || (flow == nil && ink.isZooming),
            padding: tilePadding)
    }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        settleEdge()
        updateResolution()
    }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        // Reading with a finger does not transfer the undo target.
        response.begin(scrollView)
    }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        response.cancel()
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if flow == nil && !response.shouldRefresh(scrollView) { return }
        sync()
    }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !layingOut, flow == nil else { return }
        align()
        sync()
    }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settleEdge() }
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settleEdge() }
    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        activatePage?()
        cleanupTask?.cancel()
        writingSequence = true
        if allowsCleanup && burstStart == nil { burstStart = canvasView.drawing.strokes.count }
        link?.drawing = true
        strokeContact?(true)
    }
    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        writingSequence = false
        link?.drawing = false
        if tools.mode.canWrite { strokeContact?(false) }
        guard allowsCleanup, let start = burstStart else {
            cancelCleanup()
            return
        }
        cleanupTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(950)) } catch { return }
            guard let self, !Task.isCancelled, !self.writingSequence, self.allowsCleanup,
                self.link?.board === self
            else { return }
            burstStart = nil
            guard let next = Handwriting.refine(ink.drawing, from: start, paper: pageSize) else { return }
            replace(next)
            ink.undoManager?.setActionName("整理笔迹")
        }
    }
    func undoInk(redo: Bool = false) {
        cancelCleanup()
        if redo { ink.undoManager?.redo() } else { ink.undoManager?.undo() }
    }
    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        if inkLoaded { saved?(canvasView.drawing) }
    }
    func hit(_ pos: CGPoint) -> Element? {
        backdrop.page.objects.reversed().first { $0.locked != true && $0.contains(pos) }
    }
    func openPin(_ e: Element) { if e.kind == .link, let id = e.reference { open?(id, e.page) } }
    @objc func tapped(_ t: UITapGestureRecognizer) {
        activatePage?()
        finishText()
        link?.selected = nil
        controls.sync()
    }
    @objc func pan(_ g: UIPanGestureRecognizer) {
        guard tools.mode == .size else { return }
        let p = g.location(in: backdrop)
        if g.state == .began {
            activatePage?()
            finishText()
            start = p
        }
        backdrop.region =
            CGRect(x: start.x, y: start.y, width: p.x - start.x, height: p.y - start.y).standardized
        backdrop.invalidateTiles()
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
        backdrop.invalidateTiles()
    }
    func replace(_ drawing: PKDrawing) {
        guard inkLoaded else { return }
        let old = ink.drawing
        let history = ink.undoManager
        history?.disableUndoRegistration()
        ink.drawing = drawing
        history?.enableUndoRegistration()
        history?.registerUndo(withTarget: self) { $0.replace(old) }
        saved?(drawing)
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
            previous?.cancelCleanup()
            previous?.ink.delegate = nil
            let fresh = Board(page: host.page, link: host.link, failure: host.failure, pending: host.pending)
            if host.revealNote { fresh.initialNoteBounds = fresh.ink.drawing.bounds }
            fresh.frame = bounds
            board = fresh
            pageID = host.page.id
        }
        guard let board else { return }
        host.link.trackPet = host.trackPet
        board.activatePage = host.activated
        board.strokeContact = host.strokeContact
        board.bindingEdge = host.edge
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
            if let previous, abs(host.index - index) == 1, window != nil, !Performance.constrained,
                !UIAccessibility.isReduceMotionEnabled
            {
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
    let trackPet: Bool
    let saved: (PKDrawing) -> Void
    let update: (Element) -> Void
    let open: (UUID, Int) -> Void
    let edit: (Element) -> Void
    let failure: (Error) -> Void
    var activated: (() -> Void)? = nil
    var strokeContact: ((Bool) -> Void)? = nil
    var pending: PKDrawing? = nil
    var edge: BindingEdge = .free
    var revealNote = false
    func makeUIView(context: Context) -> PageStack { PageStack(frame: .zero) }
    func updateUIView(_ stack: PageStack, context: Context) { stack.show(self) }
}
