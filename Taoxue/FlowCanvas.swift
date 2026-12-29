import PencilKit
import SwiftUI
import UIKit

// Scale only touch translation. Pencil coordinates, zoom and native inertia remain independent.
@MainActor final class PanResponse {
    private var pan: PaperPan?
    private var applying = false

    func begin(_ scroll: UIScrollView) {
        let value = PanPreference.read() ?? PaperPan.initial
        guard PaperPan.speed(value) != 1, !scroll.isZooming else { cancel(); return }
        pan = PaperPan(rate: value, offset: scroll.contentOffset,
                       translation: scroll.panGestureRecognizer.translation(in: scroll.superview))
    }
    func cancel() { pan = nil }

    // Setting contentOffset may synchronously reenter scrollViewDidScroll.
    // Only the outer callback needs to refresh the visible paper and page index.
    func shouldRefresh(_ scroll: UIScrollView) -> Bool {
        guard !applying else { return false }
        guard pan != nil, scroll.isDragging, scroll.panGestureRecognizer.state == .changed else { return true }
        guard !scroll.isZooming else { cancel(); return true }
        let inset = scroll.adjustedContentInset
        let lower = CGPoint(x: -inset.left, y: -inset.top)
        let upper = CGPoint(x: scroll.contentSize.width - scroll.bounds.width + inset.right,
                            y: scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let delta = scroll.panGestureRecognizer.translation(in: scroll.superview)
        if let position = pan?.move(delta, lower: lower, upper: upper), position != scroll.contentOffset {
            applying = true
            scroll.setContentOffset(position, animated: false)
            applying = false
        }
        return true
    }
}

struct FlowCanvas: UIViewRepresentable {
    var host: CanvasHost
    var book: Book
    var singlePage = false
    var edge: BindingEdge = .free
    var resizing = false
    var pages: [Leaf] { singlePage ? [host.page] : book.pages }
    var store: Store
    var select: (Int) -> Void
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
    private var activeRange: ClosedRange<Int>?
    private var incoming: ReadingPoint?
    private var warmPage: UUID?
    private var warmWork: BlockOperation?
    private var direction = 1
    private var configuredSelection: UUID?
    private var configuredAccent: Int?
    #if DEBUG && targetEnvironment(simulator)
    private var skippedConfigurations = 0
    func checkRepeatedUpdates() {
        guard var sample = model, let board = visibleBoards[current] else { fatalError("current page") }
        let history = board.ink.undoManager
        apply(sample)
        let before = skippedConfigurations
        for tick in 0..<32 {
            sample.resizing = tick < 31
            apply(sample)
        }
        precondition(skippedConfigurations == before + 32, "redundant reconfiguration")
        precondition(visibleBoards[current] === board && board.ink.undoManager === history)
    }
    #endif
    override init(frame: CGRect) {
        super.init(frame: frame)
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        delaysContentTouches = false
        delegate = self
        panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        stack.isUserInteractionEnabled = false
        addSubview(stack)
    }
    required init?(coder: NSCoder) { fatalError() }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { stack }
    func stop() {
        warmWork?.cancel()
        delegate = nil
        for board in visibleBoards.values {
            board.cancelCleanup()
            board.backdrop.reclaim()
            board.ink.delegate = nil
        }
        for i in Array(visibleMargins.keys) { detachMargin(i) }
        model = nil
    }
    func apply(_ input: FlowCanvas) {
        let i = input.singlePage ? 0 : input.host.index
        guard input.pages.indices.contains(i) else { return }
        let old = model
        if !input.singlePage, old == nil, let start = input.book.readingPoint,
            start.usable(for: input.host.page.id)
        {
            incoming = start
        }
        // Keep closures and bindings fresh even when all the visual inputs
        // are unchanged. The arrays are simultaneously alive, so identical
        // storage means identical pages (including objects and attached notes).
        model = input
        input.host.link.trackPet = input.host.trackPet
        let selected = input.host.link.selected
        let accent = input.palette.selection
        let shared = old.map { prior in
            !prior.singlePage && !input.singlePage && prior.book.pages.count == input.book.pages.count
                && prior.book.pages.withUnsafeBufferPointer { a in
                    input.book.pages.withUnsafeBufferPointer { b in a.baseAddress == b.baseAddress }
                }
        } ?? false
        if input.resizing && old?.resizing != true {
            warmWork?.cancel()
            warmPage = nil
        }
        if shared, let old, !needsJump, previousWidth > 0, current == i,
            old.host.index == i, old.host.tools == input.host.tools, old.edge == input.edge,
            old.host.link === input.host.link, configuredSelection == selected,
            configuredAccent == accent, visibleBoards[i] != nil,
            old.host.files.count == input.host.files.count,
            old.host.files.withUnsafeBufferPointer({ a in
                input.host.files.withUnsafeBufferPointer { b in a.baseAddress == b.baseAddress }
            })
        {
            // layoutSubviews handles actual size changes. On lift (or a
            // cancelled gesture) restore native density even at the same width.
            if old.resizing != input.resizing { updateWindows() }
            #if DEBUG && targetEnvironment(simulator)
            skippedConfigurations += 1
            #endif
            return
        }
        configuredSelection = selected
        configuredAccent = accent
        let changed =
            old.map { prior in
                if prior.pages.count != input.pages.count { return true }
                if shared { return false }
                return zip(prior.pages, input.pages).contains { x, y in
                    x.id != y.id || x.paper.size != y.paper.size || x.memo?.visibleJoin != y.memo?.visibleJoin
                }
            } ?? true
        let tools = input.host.tools
        let fingers = tools.mode == .move || (tools.pencilOnly && tools.mode.canWrite) ? 1 : 2
        if panGestureRecognizer.minimumNumberOfTouches != fingers {
            panGestureRecognizer.minimumNumberOfTouches = fingers
        }
        if changed {
            // Fitting an open, folded or resized margin must not send the reader to
            // the beginning of a long document. Retain depth within this row.
            if let old, old.pages.indices.contains(current), previousWidth > 0,
                old.pages[current].id == input.pages[i].id,
                old.pages[current].memo?.visibleJoin != input.pages[i].memo?.visibleJoin
            {
                let row = strip.frame(current)
                let relative = (bounds.minY / max(0.001, zoomScale) - row.minY) / max(1, row.height)
                incoming = ReadingPoint(
                    page: input.pages[i].id, zoom: 1, horizontal: 0.5,
                    top: Double(max(0, min(0.95, relative))))
            }
            strip = PageStrip(input.pages)
        }
        if changed || current != i {
            if current != i { writingMargin = nil }
            current = i
            needsJump = true
            rebuild()
        } else if old?.edge != input.edge {
            // A left/right swap can keep exactly the same pane width.
            rebuild()
        } else {
            refresh(configure: true)
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if previousWidth != bounds.width || needsJump {
            rebuild(configure: needsJump || previousWidth <= 0)
        } else if !working, model != nil, previousHeight != bounds.height {
            previousHeight = bounds.height
            insets()
            refresh(configure: false)
        }
    }
    func point() -> ReadingPoint? {
        guard let model, model.pages.indices.contains(current), previousWidth > 1, !working, !needsJump else {
            return nil
        }
        let frame = strip.frame(current)
        return ReadingPoint(
            page: model.pages[current].id, zoom: Double(zoomScale * strip.width / previousWidth),
            horizontal: Double((contentOffset.x + previousWidth / 2) / (strip.width * zoomScale)),
            top: Double((contentOffset.y / zoomScale - frame.minY) / frame.height))
    }
    func remember() {
        if let model, !model.singlePage, let point = point() {
            model.store.savePoint(point, book: model.book.id)
        }
    }
    func fitWidth() {
        let top = model?.book.draft == true ? strip.tops[current] : contentOffset.y / max(0.001, zoomScale)
        previousWidth = 0
        rebuild()
        contentOffset.y = max(
            -contentInset.top,
            min(top * zoomScale, max(0, contentSize.height - bounds.height + contentInset.bottom)))
        remember()
    }
    private func rebuild(configure: Bool = true) {
        guard !working, model != nil, bounds.width > 1, bounds.height > 1 else { return }
        working = true
        let prior = previousWidth
        let anchor = contentOffset.y / max(zoomScale, 0.001)
        var centerX = prior > 0 ? (contentOffset.x + prior / 2) / max(zoomScale, 0.001) : strip.width / 2
        var magnification = prior > 0 ? zoomScale * strip.width / prior : 1
        var top = needsJump ? strip.tops[current] : anchor
        if let position = incoming {
            magnification = CGFloat(position.zoom)
            centerX = CGFloat(position.horizontal) * strip.width
            let frame = strip.frame(current)
            top = frame.minY + CGFloat(position.top) * frame.height
            incoming = nil
        }
        previousWidth = bounds.width
        previousHeight = bounds.height
        let fit = bounds.width / strip.width
        let target = CGSize(width: strip.width, height: strip.height)
        if stack.bounds.size != target {
            minimumZoomScale = 0.01
            maximumZoomScale = max(8, fit * 6)
            zoomScale = 1
            stack.frame = CGRect(origin: .zero, size: target)
            contentSize = target
        }
        minimumZoomScale = model?.edge == .both ? fit : fit * 0.72
        maximumZoomScale = max(6, fit * 5)
        zoomScale = max(minimumZoomScale, min(maximumZoomScale, fit * magnification))
        insets()
        let proposed = centerX * zoomScale - bounds.width / 2
        let x = (model?.edge ?? .free).restingX(
            viewport: bounds.width, paper: strip.width * zoomScale, proposed: proposed)
        let maxY = max(0, contentSize.height - bounds.height + contentInset.bottom)
        contentOffset = CGPoint(
            x: max(-contentInset.left, min(x, contentSize.width - bounds.width + contentInset.right)),
            y: max(-contentInset.top, min(maxY, top * zoomScale)))
        needsJump = false
        working = false
        refresh(configure: configure)
    }
    private func insets() {
        guard let model, strip.tops.count >= 2 else { return }
        let margin = model.book.draft ? min(72, bounds.width * 0.12) : 0
        let x = model.edge.room(viewport: bounds.width, paper: strip.width * zoomScale, margin: margin)
        let lower = max(0, bounds.height - strip.frame(strip.tops.count - 2).height * zoomScale)
        let inset = UIEdgeInsets(top: margin, left: model.edge == .free || model.edge == .right ? x : 0,
                                 bottom: lower + margin, right: model.edge == .free || model.edge == .left ? x : 0)
        if contentInset != inset { contentInset = inset }
    }
    func jump(_ n: Int, returning: ReadingPoint? = nil) {
        guard let model, model.pages.indices.contains(n), !working else { return }
        if let returning, returning.usable(for: model.pages[n].id) {
            model.host.activated?()
            activate(n)
            incoming = returning
            needsJump = true
            rebuild()
            remember()
            return
        }
        working = true
        setContentOffset(CGPoint(x: contentOffset.x, y: strip.tops[n] * zoomScale), animated: false)
        working = false
        model.host.activated?()
        activate(n)
        refresh(configure: false)
        remember()
    }
    private func activate(_ n: Int) {
        guard let model, n != current, !working else { return }
        writingMargin = nil
        direction = n > current ? 1 : -1
        current = n
        model.host.link.board?.finishText()
        if model.host.link.selected != nil { model.host.link.selected = nil }
        model.host.link.board = visibleBoards[n]
        model.select(n)
    }
    func zoomMargin() {
        guard let model, let board = visibleMargins[current], previousWidth > 0,
            let frame = PageSpread(model.pages[current], top: strip.tops[current]).margin
        else { return }
        let aim = board.ink.drawing.bounds
        let top =
            aim.isNull ? 0 : max(0, aim.minY - 28) * frame.width / board.backdrop.page.paper.size.width
        working = true
        setZoomScale(min(maximumZoomScale, bounds.width / frame.width), animated: false)
        insets()
        let y = min(frame.minY + top, max(frame.minY, frame.maxY - bounds.height / zoomScale))
        contentOffset = CGPoint(
            x: min(max(0, contentSize.width - bounds.width), max(0, frame.minX * zoomScale)), y: y * zoomScale
        )
        working = false
        refresh(configure: false)
        remember()
    }
    func zoomForWriting(nearInk: Bool = false) {
        guard let model, model.pages.indices.contains(current), previousWidth > 0 else { return }
        let spread = PageSpread(model.pages[current], top: strip.tops[current])
        let source =
            editingBoard === visibleMargins[current] ? (spread.margin ?? spread.original) : spread.original
        let width = editingBoard?.backdrop.page.paper.size.width ?? model.pages[current].paper.size.width
        let target = min(
            maximumZoomScale, max(bounds.width / strip.width * 1.75, width / max(1, source.width)))
        if zoomScale >= target * 0.96 {
            fitWidth()
            return
        }
        let logicalCenter = CGPoint(x: bounds.midX / zoomScale, y: bounds.midY / zoomScale)
        let sheet = strip.frame(current)
        var center = CGPoint(
            x: spread.margin == nil ? logicalCenter.x : source.midX,
            y: max(sheet.minY, min(sheet.maxY, logicalCenter.y)))
        if nearInk, let board = editingBoard {
            // Go straight to the latest stroke, leaving room to continue below it.
            // On a blank draft start beside the textbook, at the top of the page.
            let scale = source.width / max(1, width)
            if let last = board.ink.drawing.strokes.last {
                let box = last.renderBounds
                center.x = source.minX + box.midX * scale
                center.y = source.minY + 3 + box.midY * scale + bounds.height * 0.18 / target
            } else {
                center.x = model.edge == .right ? source.maxX : source.minX
                center.y = source.minY
            }
        }
        working = true
        setZoomScale(target, animated: false)
        insets()
        contentOffset = CGPoint(
            x: max(0, min(contentSize.width - bounds.width, center.x * target - bounds.width / 2)),
            y: max(
                sheet.minY * target,
                min(
                    max(sheet.minY * target, sheet.maxY * target - bounds.height),
                    center.y * target - bounds.height / 2)))
        working = false
        refresh(configure: false)
        remember()
    }
    // A note is a sibling of its source, never an overlay on the question.
    // The parent scroll view is the only authority on offset and zoom.
    private(set) var visibleMargins = [Int: Board]()
    private var marginLinks = [Int: CanvasLink]()
    private weak var writingMargin: Board?
    var editingBoard: Board? {
        if let writingMargin, visibleMargins[current] === writingMargin { return writingMargin }
        return visibleBoards[current]
    }
    var singlePage: Bool { model?.singlePage == true }
    private func detachMargin(_ i: Int) {
        guard let board = visibleMargins.removeValue(forKey: i) else { return }
        if writingMargin === board { writingMargin = nil }
        board.cancelCleanup()
        board.ink.delegate = nil
        board.backdrop.reclaim()
        board.saved = nil
        board.removeFromSuperview()
        marginLinks[i] = nil
    }
    private func syncMargin(_ i: Int, _ page: Leaf, _ input: FlowCanvas) {
        guard let note = page.memo, let join = note.visibleJoin else {
            detachMargin(i)
            return
        }
        let sheet = note.sheet(fitting: page.paper.size)
        if visibleMargins[i]?.backdrop.page.id != note.id { detachMargin(i) }
        let board: Board
        if let existing = visibleMargins[i] {
            board = existing
        } else {
            let link = CanvasLink()
            marginLinks[i] = link
            board = Board(
                page: sheet, link: link, failure: input.host.failure, pending: input.store.pendingInk(note.id)
            )
            visibleMargins[i] = board
            board.flow = self
            board.strokeContact = { [weak self] down in self?.model?.host.strokeContact?(down) }
            addSubview(board)
            let address = PageAddress(input.book, at: input.singlePage ? input.host.index : i)
            let id = note.id
            board.activatePage = { [weak self, weak board] in
                guard let self, let board else { return }
                self.model?.host.activated?()
                self.activate(i)
                self.writingMargin = board
            }
            board.saved = { [weak self] drawing in
                guard let store = self?.model?.store, store.memo(at: address)?.id == id else { return }
                store.stageMemo(drawing, id: id, at: address)
            }
        }
        board.backdrop.doubleMargin = join.width == .twice
        board.configure(input.host.tools, page: sheet, files: [])
        board.ink.panGestureRecognizer.isEnabled = false
        board.ink.pinchGestureRecognizer?.isEnabled = false
    }

    private func updateWindows(settled: Bool = false) {
        guard let model else { return }
        let display = max(1, window?.screen.scale ?? traitCollection.displayScale)
        let moving = model.resizing || (!settled && (isZooming || isZoomBouncing || isDragging || isDecelerating))
        func place(_ board: Board, in frame: CGRect) {
            guard
                let next = PaperWindow(
                    cell: frame, paper: board.backdrop.page.paper.size, viewport: bounds, zoom: zoomScale,
                    display: display, previous: board.paperWindow)
            else {
                if !board.isHidden && !moving { board.backdrop.reclaim() }
                board.isHidden = true
                return
            }
            board.isHidden = false
            board.place(in: next, moving: moving)
        }
        for (index, board) in visibleBoards {
            let spread = PageSpread(model.pages[index], top: strip.tops[index])
            place(board, in: spread.original)
            if let other = visibleMargins[index], let frame = spread.margin { place(other, in: frame) }
        }
    }
    private func refresh(configure: Bool) {
        guard !working, let model, previousWidth > 0, !needsJump else { return }
        let host = model.host
        let first = strip.index((contentOffset.y - 14) / zoomScale)
        let last = strip.index((contentOffset.y + bounds.height + 14) / zoomScale)
        let visible = first...last
        defer { updateWindows() }
        if !configure && activeRange == visible {
            host.link.board = visibleBoards[current]
            return
        }
        let newlyVisible = activeRange != visible
        activeRange = visible
        if newlyVisible && !isDragging && !isDecelerating && !isZooming { warmNeighbor() }
        for (i, board) in visibleBoards
        where i < first || i > last || !model.pages.indices.contains(i)
            || model.pages[i].id != board.backdrop.page.id
        {
            board.finishText()
            board.cancelCleanup()
            board.ink.delegate = nil
            board.backdrop.reclaim()
            board.removeFromSuperview()
            visibleBoards[i] = nil
            detachMargin(i)
        }
        for i in first...last {
            if !configure && visibleBoards[i] != nil { continue }
            let page = model.pages[i]
            let board: Board
            if let old = visibleBoards[i] {
                board = old
            } else {
                board = Board(
                    page: page, link: host.link, failure: host.failure,
                    pending: model.store.pendingInk(page.id))
                visibleBoards[i] = board
                // UIScrollView scales only the transparent index. Actual canvases are
                // siblings in content coordinates, with native PencilKit zoom.
                board.flow = self
                board.strokeContact = { [weak self] down in self?.model?.host.strokeContact?(down) }
                addSubview(board)
                board.activatePage = { [weak self] in
                    self?.model?.host.activated?()
                    self?.writingMargin = nil
                    self?.activate(i)
                }
                let address = PageAddress(model.book, at: model.singlePage ? model.host.index : i)
                board.saved = { [weak self] ink in
                    self?.model?.store.stage(ink, at: InkAddress(page: address))
                }
                board.update = { [weak self] item in self?.model?.store.replaceElement(item, at: address) }
                board.open = { [weak self] id, page in self?.model?.host.open(id, page) }
                board.edit = { [weak self] item in self?.model?.host.edit(item) }
            }
            board.backdrop.highlight = UIColor(rgb: model.palette.selection)
            board.backdrop.previewPixels = Performance.constrained ? 1440 : 2300
            board.configure(host.tools, page: page, files: host.files)
            board.ink.panGestureRecognizer.isEnabled = false
            board.ink.pinchGestureRecognizer?.isEnabled = false
            syncMargin(i, page, model)
        }
        host.link.board = visibleBoards[current]
    }
    // At rest, warm at most one small next page. Never decode intermediate
    // pages while the reader is flinging through hundreds of rows.
    private func warmNeighbor() {
        guard let model, !model.singlePage, !model.resizing, let activeRange else { return }
        let next = direction > 0 ? activeRange.upperBound + 1 : activeRange.lowerBound - 1
        guard model.pages.indices.contains(next), warmPage != model.pages[next].id else { return }
        warmWork?.cancel()
        warmPage = nil
        let page = model.pages[next]
        guard let item = page.objects.first(where: { $0.kind == .page && $0.locked == true }),
            let source = model.host.files.first(where: { $0.id == item.reference }), Performance.canWarmPage
        else { return }
        let url = Disk.url(source.preview)
        warmPage = page.id
        let job = BlockOperation()
        job.queuePriority = .veryLow
        job.addExecutionBlock { [weak job] in
            guard job?.isCancelled == false, Performance.canWarmPage else { return }
            autoreleasepool { _ = PagePreview.preview(item, url: url, limit: 768) }
        }
        warmWork = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak job] in
            if let job, !job.isCancelled { PagePreview.queue.addOperation(job) }
        }
    }
    private func settlePaper() {
        if let edge = model?.edge, edge != .free, !working && !needsJump {
            let x = edge.restingX(viewport: bounds.width, paper: strip.width * zoomScale, proposed: contentOffset.x)
            if abs(contentOffset.x - x) > 0.01 { contentOffset.x = x }
        }
        updateWindows(settled: true)
        warmNeighbor()
        remember()
    }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        warmWork?.cancel()
        warmPage = nil
        // A swipe or pinch can change the reading page without taking
        // undo away from the other pane. Pencil contact still activates it.
        response.begin(self)
    }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        response.cancel()
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settlePaper() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate && !isZooming { settlePaper() }
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !working, !needsJump, model != nil else { return }
        guard response.shouldRefresh(self) else { return }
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
        settlePaper()
    }
}
