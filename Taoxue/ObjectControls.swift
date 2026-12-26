import ImageIO
import PDFKit
import UIKit

/// A decoded preview is bounded independently of the original file used for export.
enum PagePreview {
    static let queue: OperationQueue = {
        let work = OperationQueue()
        work.name = "com.taoxue.study.thumbnails"
        work.maxConcurrentOperationCount = 2
        work.qualityOfService = .userInitiated
        return work
    }()
    static func image(_ url: URL, limit: Int) -> UIImage? {
        let options: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary) else { return nil }
        let attributes: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: limit,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, attributes as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: photo)
    }
    static func preview(_ e: Element, url: URL, limit: Int) -> UIImage? {
        if e.kind == .photo { return image(url, limit: limit) }
        guard let document = PDFDocument(url: url), e.page >= 0, e.page < document.pageCount,
            let p = document.page(at: e.page)
        else { return nil }
        if e.locked == true && e.angle == 0 {
            return pdfImage(e, p, area: e.rect, density: CGFloat(limit) / max(1, e.width, e.height))
        }
        return p.thumbnail(of: CGSize(width: limit, height: limit), for: .cropBox)
    }
    static func pdfImage(_ item: Element, _ page: PDFPage, area: CGRect, density: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let size = CGSize(width: max(1, round(area.width * density)), height: max(1, round(area.height * density)))
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let c = context.cgContext
            c.scaleBy(x: size.width / area.width, y: size.height / area.height)
            c.translateBy(x: -area.minX, y: -area.minY)
            c.clip(to: item.rect)
            Render.object(item, [], c, resolved: page)
        }
    }
}

/// Object touches are routed here before PencilKit. All other touches stay on the paper.
final class ObjectControls: UIView {
    weak var board: Board?
    private let outline = CAShapeLayer()
    private let grips = CAShapeLayer()
    private let preview = UIImageView()
    private var start: CGPoint = .zero
    private var base: Element?
    private var proposed: Element?
    private var anchor: CGPoint?
    private var pinching = false
    private var previousPoint: CGPoint = .zero
    private var selected: Element? {
        guard let board, board.tools.mode == .select else { return nil }
        return board.backdrop.page.objects.first { $0.id == board.link?.selected }
    }
    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        preview.isHidden = true
        addSubview(preview)
        outline.fillColor = UIColor.clear.cgColor
        outline.lineWidth = 2
        grips.fillColor = UIColor.white.cgColor
        grips.lineWidth = 2.5
        layer.addSublayer(outline)
        layer.addSublayer(grips)
        let drag = UIPanGestureRecognizer(target: self, action: #selector(pan(_:)))
        drag.maximumNumberOfTouches = 1
        addGestureRecognizer(drag)
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap(_:))))
    }
    required init?(coder: NSCoder) { fatalError() }
    private func corners(_ item: Element) -> [CGPoint] {
        guard let board else { return [] }
        let mid = item.midpoint
        return [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].map { d in
            let dx = d.0 * item.width / 2
            let dy = d.1 * item.height / 2
            let x = Double(mid.x) + dx * cos(item.angle) - dy * sin(item.angle)
            let y = Double(mid.y) + dy * cos(item.angle) + dx * sin(item.angle)
            return board.backdrop.convert(CGPoint(x: x, y: y), to: self)
        }
    }
    private func handle(_ at: CGPoint, of item: Element) -> Int? {
        guard item.isImage else { return nil }
        var closest: Int?
        var radius: CGFloat = 22
        for (i, p) in corners(item).enumerated() {
            let d = hypot(p.x - at.x, p.y - at.y)
            if d < radius {
                radius = d
                closest = i
            }
        }
        return closest
    }
    override func point(inside p: CGPoint, with event: UIEvent?) -> Bool {
        guard let board, bounds.contains(p), !board.linkIsDrawing else { return false }
        if base != nil { return true }
        if let e = selected, handle(p, of: e) != nil { return true }
        let loc = convert(p, to: board.backdrop)
        if board.tools.mode == .select { return board.hit(loc) != nil }
        // A real Pencil can annotate the paper even over a pin. Finger taps follow the link.
        guard board.tools.mode.canWrite || board.tools.mode == .move else { return false }
        if event?.allTouches?.contains(where: { $0.type == .pencil }) == true && board.tools.mode.canWrite {
            return false
        }
        return board.hit(loc)?.kind == .link
    }
    func sync() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let board, let item = proposed ?? selected else {
            outline.path = nil
            grips.path = nil
            return
        }
        let points = corners(item)
        let border = UIBezierPath()
        let handles = UIBezierPath()
        for (idx, p) in points.enumerated() {
            if idx == 0 { border.move(to: p) } else { border.addLine(to: p) }
            if item.isImage {
                handles.append(UIBezierPath(ovalIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)))
            }
        }
        border.close()
        outline.strokeColor = board.backdrop.highlight.cgColor
        grips.strokeColor = outline.strokeColor
        outline.path = border.cgPath
        grips.path = handles.cgPath
        if let proposed, !preview.isHidden {
            preview.bounds = CGRect(
                origin: .zero,
                size: CGSize(
                    width: proposed.width * board.ink.zoomScale, height: proposed.height * board.ink.zoomScale))
            preview.center = board.backdrop.convert(proposed.midpoint, to: self)
            preview.transform = CGAffineTransform(rotationAngle: proposed.angle)
        }
    }
    @objc private func tap(_ g: UITapGestureRecognizer) {
        guard let board, let e = board.hit(g.location(in: board.backdrop)) else { return }
        board.activatePage?()
        board.finishText()
        if e.kind == .link {
            if board.tools.mode == .select { board.link?.selected = e.id }
            board.openPin(e)
            return
        }
        if board.link?.selected == e.id && e.kind == .text { board.edit?(e) }
        board.link?.selected = e.id
        sync()
    }
    private func begin(_ e: Element, at p: CGPoint) {
        guard let board else { return }
        board.activatePage?()
        board.finishText()
        board.link?.selected = e.id
        base = e
        start = p
        proposed = e
        if let image = board.backdrop.cache[e.id] {
            preview.image = image
            preview.isHidden = false
            board.backdrop.omit = e.id
        }
        sync()
    }
    private func display(_ e: Element) {
        proposed = e
        if preview.isHidden { board?.backdrop.transient = e }
        sync()
    }
    func finish(commit: Bool) {
        guard let board else { return }
        let result = proposed
        base = nil
        proposed = nil
        anchor = nil
        pinching = false
        preview.isHidden = true
        preview.image = nil
        board.backdrop.omit = nil
        board.backdrop.transient = nil
        if commit, let result { board.update?(result) }
        sync()
    }
    @objc private func pan(_ g: UIPanGestureRecognizer) {
        guard let board, board.tools.mode == .select, !pinching else { return }
        let p = g.location(in: board.backdrop)
        if g.state == .began {
            let shift = g.translation(in: self)
            let hit = g.location(in: self)
            let origin = CGPoint(x: hit.x - shift.x, y: hit.y - shift.y)
            let local = convert(origin, to: board.backdrop)
            if let current = selected, let corner = handle(origin, of: current) {
                anchor = convert(corners(current)[(corner + 2) % 4], to: board.backdrop)
                begin(current, at: local)
            } else if let e = board.hit(local) {
                begin(e, at: local)
            }
        }
        guard let base else { return }
        if g.state == .cancelled || g.state == .failed {
            finish(commit: false)
            return
        }
        if let a = anchor {
            let x = start.x - a.x
            let y = start.y - a.y
            let f = ((p.x - a.x) * x + (p.y - a.y) * y) / max(1, x * x + y * y)
            display(base.scaled(max(0.01, f), anchor: a, on: board.backdrop.bounds.size))
        } else {
            display(base.moved(by: CGPoint(x: p.x - start.x, y: p.y - start.y), on: board.backdrop.bounds.size))
        }
        if g.state == .ended { finish(commit: true) }
    }
    @objc private func pinch(_ g: UIPinchGestureRecognizer) {
        guard let board, board.tools.mode == .select else { return }
        let p = g.location(in: board.backdrop)
        if g.state == .began {
            guard let e = board.hit(p) ?? selected, e.isImage else { return }
            pinching = true
            previousPoint = p
            begin(e, at: p)
        }
        guard pinching, let base else { return }
        if g.state == .cancelled || g.state == .failed {
            finish(commit: false)
            return
        }
        if g.numberOfTouches >= 2 { previousPoint = p }
        let delta = CGPoint(x: previousPoint.x - start.x, y: previousPoint.y - start.y)
        display(base.scaled(g.scale, anchor: start, translation: delta, on: board.backdrop.bounds.size))
        if g.state == .ended { finish(commit: true) }
    }
}
