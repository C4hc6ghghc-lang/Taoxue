import PencilKit
import SwiftUI
import UIKit

// Scale only touch translation. Pencil coordinates, zoom and native inertia remain independent.
@MainActor final class PanResponse {
    private var start = CGPoint.zero
    private var applying = false
    private var rate: CGFloat = 1
    func begin(_ scroll: UIScrollView) {
        start = scroll.contentOffset
        rate = CGFloat(UserDefaults.standard.object(forKey: "paper.speed") as? Double ?? 1)
    }
    func adjust(_ scroll: UIScrollView) {
        guard !applying, rate != 1, scroll.isDragging, scroll.panGestureRecognizer.state == .changed else {
            return
        }
        if scroll.isZooming {
            rate = 1
            return
        }
        let delta = scroll.panGestureRecognizer.translation(in: scroll.superview)
        let inset = scroll.adjustedContentInset
        let x = max(
            -inset.left,
            min(scroll.contentSize.width - scroll.bounds.width + inset.right, start.x - delta.x * rate))
        let y = max(
            -inset.top,
            min(scroll.contentSize.height - scroll.bounds.height + inset.bottom, start.y - delta.y * rate))
        applying = true
        scroll.setContentOffset(CGPoint(x: x, y: y), animated: false)
        applying = false
    }
}

struct FlowCanvas: UIViewRepresentable {
    var host: CanvasHost
    var pages: [Leaf]
    var store: Store
    var select: (Int) -> Void
    var change: (UUID, Element) -> Void
    @Environment(\.palette) var palette
    func makeUIView(context: Context) -> PaperScroll { PaperScroll(frame: .zero) }
    func updateUIView(_ view: PaperScroll, context: Context) { view.apply(self) }
    static func dismantleUIView(_ uiView: PaperScroll, coordinator: ()) { uiView.stop() }
}

final class PaperScroll: UIScrollView, UIScrollViewDelegate {
    private let stack = UIView()
    private let response = PanResponse()
    private var model: FlowCanvas?
    private var strip = PageStrip([])
    private(set) var visibleBoards: [Int: Board] = [:]
    private var working = false
    private var previousHeight: CGFloat = 0
    private var previousWidth: CGFloat = 0
    private var current = 0
    private var needsJump = true
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        delaysContentTouches = false
        delegate = self
        panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        addSubview(stack)
    }
    required init?(coder: NSCoder) { fatalError() }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { stack }
    func stop() {
        delegate = nil
        for board in visibleBoards.values {
            board.cancelCleanup()
            board.ink.delegate = nil
        }
        model = nil
    }
    func apply(_ input: FlowCanvas) {
        let i = input.host.index
        guard input.pages.indices.contains(i) else { return }
        let old = model
        let changed =
            old.map { prior in
                if prior.pages.count != input.pages.count { return true }
                let shared = prior.pages.withUnsafeBufferPointer { a in
                    input.pages.withUnsafeBufferPointer { b in a.baseAddress == b.baseAddress }
                }
                if shared { return false }
                return zip(prior.pages, input.pages).contains { x, y in
                    x.id != y.id || x.paper.size != y.paper.size
                }
            } ?? true
        model = input
        input.host.link.trackPet = input.host.trackPet
        let tools = input.host.tools
        let fingers = tools.mode == .move || (tools.pencilOnly && tools.mode.canWrite) ? 1 : 2
        if panGestureRecognizer.minimumNumberOfTouches != fingers {
            panGestureRecognizer.minimumNumberOfTouches = fingers
        }
        if changed { strip = PageStrip(input.pages) }
        if changed || current != i {
            current = i
            needsJump = true
            rebuild()
        }
        refresh(configure: true)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if previousWidth != bounds.width || needsJump {
            rebuild()
        } else if !working, model != nil, previousHeight != bounds.height {
            previousHeight = bounds.height
            insets()
            refresh(configure: false)
        }
    }
    func fitWidth() {
        previousWidth = 0
        rebuild()
    }
    private func rebuild() {
        guard !working, model != nil, bounds.width > 1, bounds.height > 1 else { return }
        working = true
        let prior = previousWidth
        let anchor = contentOffset.y / max(zoomScale, 0.001)
        let centerX = (contentOffset.x + prior / 2) / max(zoomScale, 0.001)
        let magnification = prior > 0 ? zoomScale * strip.width / prior : 1
        previousWidth = bounds.width
        let fit = bounds.width / strip.width
        minimumZoomScale = 0.01
        maximumZoomScale = max(8, fit * 6)
        zoomScale = 1
        stack.frame = CGRect(x: 0, y: 0, width: strip.width, height: strip.height)
        contentSize = stack.bounds.size
        minimumZoomScale = fit * 0.72
        maximumZoomScale = max(6, fit * 5)
        zoomScale = max(minimumZoomScale, min(maximumZoomScale, fit * magnification))
        insets()
        let y = (needsJump ? strip.tops[current] : anchor) * zoomScale
        let x = prior > 0 ? centerX * zoomScale - bounds.width / 2 : 0
        contentOffset = CGPoint(
            x: max(-contentInset.left, min(x, contentSize.width - bounds.width + contentInset.right)), y: y)
        needsJump = false
        working = false
        refresh(configure: true)
    }
    private func insets() {
        let x = max(0, (bounds.width - strip.width * zoomScale) / 2)
        let lower = max(0, bounds.height - strip.frame(strip.tops.count - 2).height * zoomScale)
        let inset = UIEdgeInsets(top: 0, left: x, bottom: lower, right: x)
        if contentInset != inset { contentInset = inset }
    }
    func jump(_ n: Int) {
        guard let model, model.pages.indices.contains(n), !working else { return }
        working = true
        setContentOffset(CGPoint(x: contentOffset.x, y: strip.tops[n] * zoomScale), animated: false)
        working = false
        activate(n)
        refresh(configure: false)
    }
    private func activate(_ n: Int) {
        guard let model, n != current, !working else { return }
        current = n
        model.host.activated?()
        model.host.link.board?.finishText()
        model.host.link.selected = nil
        model.host.link.board = visibleBoards[n]
        model.select(n)
    }
    private func refresh(configure: Bool) {
        guard !working, let model, previousWidth > 0, !needsJump else { return }
        let host = model.host
        let first = strip.index((contentOffset.y - 14) / zoomScale)
        let last = strip.index((contentOffset.y + bounds.height + 14) / zoomScale)
        for (i, board) in visibleBoards where i < first || i > last || model.pages[i].id != board.backdrop.page.id
        {
            board.cancelCleanup()
            board.ink.delegate = nil
            board.removeFromSuperview()
            visibleBoards[i] = nil
        }
        for i in first...last {
            if !configure && visibleBoards[i] != nil { continue }
            let page = model.pages[i]
            let board: Board
            if let old = visibleBoards[i] {
                board = old
            } else {
                board = Board(
                    page: page, link: host.link, failure: host.failure, pending: model.store.pendingInk(page.id))
                visibleBoards[i] = board
                stack.addSubview(board)
                board.flow = self
                board.activatePage = { [weak self] in
                    self?.model?.host.activated?()
                    self?.activate(i)
                }
                let id = page.id
                board.saved = { [weak self] ink in self?.model?.store.stage(ink, page: id) }
                board.update = { [weak self] item in self?.model?.change(id, item) }
                board.open = { [weak self] id, page in self?.model?.host.open(id, page) }
                board.edit = { [weak self] item in self?.model?.host.edit(item) }
            }
            board.frame = strip.frame(i)
            board.backdrop.highlight = UIColor(rgb: model.palette.selection)
            board.backdrop.previewPixels = Performance.constrained ? 1440 : 2300
            board.configure(host.tools, page: page, files: host.files)
            board.ink.panGestureRecognizer.isEnabled = false
            board.ink.pinchGestureRecognizer?.isEnabled = false
            board.layoutIfNeeded()
            board.flowZoom(zoomScale)
        }
        host.link.board = visibleBoards[current]
    }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { response.begin(self) }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !working, !needsJump, model != nil else { return }
        response.adjust(self)
        refresh(configure: false)
        if isDragging || isDecelerating || isZooming {
            activate(strip.index((contentOffset.y + min(bounds.height * 0.32, 180)) / zoomScale))
        }
    }
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        guard !working, model != nil, !needsJump else { return }
        insets()
        refresh(configure: false)
    }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        for board in visibleBoards.values { board.flowZoom(scale) }
    }
}
