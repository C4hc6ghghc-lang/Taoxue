#if DEBUG && targetEnvironment(simulator)
    import PencilKit
    import UIKit
    import SwiftUI

    extension Store {
        // Only used by the simulator after the 2.0 upgrade check. Keep the old PDF untouched.
        func studyFixture() -> Material {
            let size = CGRect(x: 0, y: 0, width: 530, height: 740)
            let data = UIGraphicsPDFRenderer(bounds: size).pdfData { context in
                let blue = UIColor(rgb: 0x156490)
                let black = UIColor(rgb: 0x1B2634)
                let gray = UIColor(rgb: 0x627683)
                func label(
                    _ line: String, _ x: CGFloat, _ y: CGFloat, _ scale: CGFloat,
                    _ weight: UIFont.Weight = .regular, _ color: UIColor? = nil
                ) {
                    (line as NSString).draw(
                        at: CGPoint(x: x, y: y),
                        withAttributes: [
                            .font: UIFont.systemFont(ofSize: scale, weight: weight),
                            .foregroundColor: color ?? black,
                        ])
                }
                func line(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat) {
                    let path = UIBezierPath()
                    path.move(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x + width, y: y))
                    path.lineWidth = 0.65
                    gray.withAlphaComponent(0.44).setStroke()
                    path.stroke()
                }
                for number in [157, 156] {
                    context.beginPage()
                    label("专题  04     /     函数与导数", 40, 32, 11, .medium, gray)
                    label("方法例析", 438, 32, 11, .medium, gray)
                    line(40, 58, 450)
                    label(number == 156 ? "由导数图像判断函数的单调性" : "从单调区间到极值", 40, 84, 23, .bold)
                    label("例 \(number == 156 ? 1 : 2)", 40, 143, 16, .bold, blue)
                    label("已知函数  f (x)  的导函数图像如下图所示。", 92, 144, 16)
                    label(
                        number == 156 ? "试写出函数在区间 [−3, 3] 上的单调区间，并说明理由。" : "判断函数在  x = −1  和  x = 1  处是否取得极值。", 40,
                        178, 15)
                    let axes = UIBezierPath()
                    axes.move(to: CGPoint(x: 98, y: 320))
                    axes.addLine(to: CGPoint(x: 406, y: 320))
                    axes.move(to: CGPoint(x: 252, y: 399))
                    axes.addLine(to: CGPoint(x: 252, y: 214))
                    axes.move(to: CGPoint(x: 246, y: 222))
                    axes.addLine(to: CGPoint(x: 252, y: 214))
                    axes.addLine(to: CGPoint(x: 258, y: 222))
                    axes.move(to: CGPoint(x: 398, y: 314))
                    axes.addLine(to: CGPoint(x: 406, y: 320))
                    axes.addLine(to: CGPoint(x: 398, y: 326))
                    black.setStroke()
                    axes.stroke()
                    let curve = UIBezierPath()
                    for i in -100...100 {
                        let x = CGFloat(i) / 50
                        let p = CGPoint(x: 252 + x * 58, y: 320 - (x * x - 1) * 31)
                        if i == -100 { curve.move(to: p) } else { curve.addLine(to: p) }
                    }
                    curve.lineWidth = 2.4
                    blue.setStroke()
                    curve.stroke()
                    label("x", 413, 314, 15)
                    label("y", 239, 202, 15)
                    label("−1", 178, 327, 14)
                    label("1", 314, 327, 14)
                    label("O", 232, 323, 14)
                    label("y = f ′(x)", 357, 246, 15, .medium, blue)
                    label("思路分析", 40, 440, 16, .bold, blue)
                    line(123, 452, 367)
                    label("先找出导函数图像与横轴的交点，再分区间判断符号。", 40, 481, 15)
                    label("当  f ′(x) > 0  时，原函数在相应区间上单调递增。", 40, 517, 15)
                    label("当  f ′(x) < 0  时，原函数在相应区间上单调递减。", 40, 553, 15)
                    label("想一想", 40, 618, 15, .bold, blue)
                    label("若导数在零点两侧不变号，结论有何不同？", 113, 618, 15)
                    line(40, 683, 450)
                    label(String(number), 249, 699, 12, .semibold, gray)
                }
            }
            let item = Material(name: "高中数学 · 函数与导数", file: try! Disk.put(data, "pdf"), pageCount: 2)
            library.files.append(item)
            return item
        }
    }

    // Headless iPad simulators may decline scene rotation. The fixture lays out the
    // *live* editor at the landscape dimensions of this device and turns the host.
    // Page widths, touch boards, drawing and persistence use production code.
    struct WideEditorFixture: View {
        @Binding var book: Book
        var body: some View {
            GeometryReader { area in
                let w = area.size.width
                let h = area.size.height
                Editor(book: $book)
                    .frame(width: max(w, h), height: min(w, h))
                    .rotationEffect(.degrees(h > w ? 90 : 0))
                    .position(x: w / 2, y: h / 2)
            }.ignoresSafeArea()
        }
    }

    extension Editor {
        func runEditorChecks() {
            let commands = ProcessInfo.processInfo.arguments
            if commands.contains("-flowTest") {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(800))
                    await testSpread()
                }
            }
            if commands.contains("-switchTest") {
                Task { @MainActor in await verifySessionRouting() }
            }
            if commands.contains("-checkEditor") {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(600))
                    checkEditor()
                }
            }
        }
        private func snapshot(_ label: String) {
            guard let window = link.board?.window else { fatalError("No live window") }
            let turn = tablet && window.bounds.height > window.bounds.width
            let size = turn ? CGSize(width: window.bounds.height, height: window.bounds.width) : window.bounds.size
            let renderer = UIGraphicsImageRenderer(size: size)
            let image = renderer.image { context in
                if turn {
                    context.cgContext.translateBy(x: 0, y: window.bounds.width)
                    context.cgContext.rotate(by: -.pi / 2)
                }
                _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let output = FileManager.default.temporaryDirectory.appendingPathComponent("workspace-\(label).png")
            try! image.pngData()!.write(to: output)
        }
        private func settle(_ ms: Int = 400) async { try? await Task.sleep(for: .milliseconds(ms)) }
        private func before(_ a: Board, _ b: Board) -> Bool {
            let x = a.convert(a.bounds, to: nil as UIView?)
            let y = b.convert(b.bounds, to: nil as UIView?)
            let turned = tablet && (a.window?.bounds.height ?? 0) > (a.window?.bounds.width ?? 0)
            return stacked || turned ? x.midY < y.midY : x.midX < y.midX
        }
        private func noteBoard(in root: UIView, matching id: UUID) -> Board? {
            if let board = root as? Board, board.backdrop.page.id == id { return board }
            for child in root.subviews {
                if let found = noteBoard(in: child, matching: id) { return found }
            }
            return nil
        }
        private func verifyInk(_ name: String?, _ count: Int) {
            guard let name else { fatalError("No ink saved") }
            let snapshot = try! PKDrawing(data: Data(contentsOf: Disk.url(name)))
            precondition(
                snapshot.strokes.count == count,
                "Unexpected stroke count \(snapshot.strokes.count) expected \(count)")
        }
        // Exercise the real AppStorage preference while both live scroll views and PencilKit
        // histories are mounted. A layout must never construct a second copy of the book.
        @MainActor private func verifyLayouts(on document: PaperScroll, draft: Board, page: PageAddress) async {
            precondition(style == .simple, "fresh installs start in the simple layout")
            let savedLayout = desk
            let activeDocument = book.id
            let pageInk = link.board?.ink.drawing.strokes.count
            let undo = draft.ink.undoManager
            activate(.main)
            tray.show(.layout, on: .main)
            await settle(550)
            precondition(tray.category == .layout && tray.target == .main)
            snapshot("commands")
            document.checkRepeatedUpdates()
            tray.show(.writing, on: .main)
            await settle(480)
            snapshot("tools")
            choose(.pen)
            setColor(0x1257D5)
            setWidth(2.5)
            choose(.gel)
            setColor(0xA35713)
            setWidth(4)
            choose(.eraser)
            choose(.pen)
            precondition(tools.color == 0x1257D5 && abs(tools.width - 2.5) < 0.01)
            tray.toggleInk(on: .main)
            await settle()
            precondition(tray.quickInk && pens[.gel].color == 0xA35713 && pens[.gel].width == 4)
            snapshot("ink")
            activate(.first)
            await settle(330)
            precondition(tray.target == nil, "changing document must dismiss the previous tools")
            tray.show(.page, on: .first)
            await settle(450)
            snapshot("page")
            style = .classic
            await settle(750)
            precondition(style == .classic && tray.category == nil, "classic preference dismisses commands")
            precondition(UserDefaults.standard.string(forKey: InterfaceStyle.key) == "classic")
            snapshot("classic")
            style = .simple
            await settle(750)
            precondition(UserDefaults.standard.string(forKey: InterfaceStyle.key) == "simple")
            precondition(
                book.id == activeDocument && desk == savedLayout && page.id == leaf.id, "layout switch moved book")
            precondition(
                link.board?.flow === document && firstLink.board === draft,
                "canvases replaced during layout switch")
            precondition(draft.ink.undoManager === undo && draft.ink.drawing.strokes.count == 1, "draft identity")
            precondition(link.board?.ink.drawing.strokes.count == pageInk, "layout switch changed ink")
            precondition(store.memo(at: page)?.text.contains("变号") == true, "lost page note")
            precondition(document.visibleBoards.count <= 6, "page working set grew")
            activate(.main)
            await settle(250)
        }
        @MainActor private func checkNoteSpace(_ card: Board, window: UIWindow, id: UUID) async {
            let old = card.bounds.height
            let history = card.ink.undoManager
            noteSpace.dragFraction = 0.72
            await settle(350)
            precondition(card.bounds.height > old + 30, "dragging the upper edge should make room to write")
            let enlarged = card.bounds.height
            snapshot("note-tall")
            noteSpace.full = true
            await settle(400)
            precondition(card.bounds.height > enlarged && noteBoard(in: window, matching: id) === card)
            precondition(card.ink.undoManager === history && card.ink.drawing.strokes.count == 1)
            snapshot("note-full")
            noteSpace.full = false
            await settle(380)
            precondition(abs(card.bounds.height - enlarged) < 2 && card.ink.undoManager === history)
            card.undoInk(redo: true)
            await settle(150)
            precondition(card.ink.drawing.strokes.count == 2)
            card.undoInk()
            await settle(170)
            precondition(card.ink.drawing.strokes.count == 1)
            noteSpace.dragFraction = nil
            await settle(300)
        }

        @MainActor private func checkFloating(_ draft: Board, main: PaperScroll) async {
            let old = store.library.preferences.look
            let history = draft.ink.undoManager
            let page = book.current
            tray.close()
            marginControls = nil
            activate(.first)
            choose(.pen)
            store.library.preferences.look.paletteIndex = 1
            floating = true
            automatic = true
            await settle(650)
            precondition(usesFloatingBar && !quietWriting && firstLink.board === draft)
            let defaults = UserDefaults.standard
            let previous = defaults.string(forKey: GlassAppearance.key)
            defaults.set(GlassAppearance.original.rawValue, forKey: GlassAppearance.key)
            await settle(660)
            snapshot("floating")
            defaults.set(GlassAppearance.clear.rawValue, forKey: GlassAppearance.key)
            await settle(660)
            snapshot("clear")
            defaults.set(previous, forKey: GlassAppearance.key)
            await settle(520)
            precondition(firstLink.board === draft && draft.ink.undoManager === history)
            precondition(link.board?.flow === main && book.current == page)
            for _ in 0..<4 {
                draft.strokeContact?(true)
                draft.strokeContact?(false)
            }
            await settle(1750)
            precondition(quietWriting && usesFloatingBar, "continuous strokes enter immersion after the pause")
            snapshot("immersive")
            quietWriting = false
            automatic = false
            floating = false
            store.library.preferences.look = old
            activate(.main)
            await settle(600)
            precondition(!usesFloatingBar && draft.ink.undoManager === history && firstLink.board === draft)
            precondition(link.board?.flow === main && book.current == page)
        }

        @MainActor private func checkReadingSpace(_ board: Board, main: PaperScroll) async {
            let saved = desk
            let history = board.ink.undoManager
            let old = board.flow!.bounds.size
            let n = book.current
            isolate(.first)
            await settle(440)
            precondition(solo == .first && firstLink.board === board && link.board?.flow === main)
            let enlarged = board.flow!.bounds.size
            precondition(enlarged.width > old.width + 30 || enlarged.height > old.height + 30)
            snapshot("solo")
            quietWriting = true
            await settle(420)
            precondition(board.flow!.bounds.height > enlarged.height)
            snapshot("quiet")
            quietWriting = false
            isolate(.first)
            await settle(470)
            precondition(solo == nil && desk == saved && book.current == n && firstLink.board === board)
            precondition(board.ink.undoManager === history && board.ink.drawing.strokes.count == 1)
            precondition(
                abs(board.flow!.bounds.width - old.width) < 2 && abs(board.flow!.bounds.height - old.height) < 2)
        }

        @MainActor private func checkLargePaper(_ board: Board) async {
            guard let scroll = board.flow else { fatalError("missing flow") }
            isolate(.second)
            await settle()
            board.zoomToWrite()
            await settle()
            precondition(board.ink.zoomScale >= 0.99 && board.ink.zoomScale <= 1.02)
            scroll.contentOffset = CGPoint(x: 0, y: 30)
            await settle(430)
            snapshot("detail")
            let manager = board.ink.undoManager
            for ratio: CGFloat in [1.2, 0.82, 1.45] {
                scroll.setZoomScale((3000.0 / PageSpread.width) * ratio, animated: false)
                for amount: CGFloat in [0, 0.42, 0.91] {
                    scroll.contentOffset = CGPoint(
                        x: max(0, scroll.contentSize.width - scroll.bounds.width) * amount,
                        y: max(0, scroll.contentSize.height - scroll.bounds.height) * amount)
                    await settle(75)
                    guard let pane = board.paperWindow else { fatalError("no visible window") }
                    let actual = board.ink.zoomScale
                    precondition(abs(actual - pane.scale) < 0.002, "ink zoom \(actual) expected \(pane.scale)")
                    precondition(
                        abs(board.ink.contentOffset.x - pane.offset.x) < 1.1
                            && abs(board.ink.contentOffset.y - pane.offset.y) < 1.1, "page and pen offset")
                    let d = board.window!.screen.scale
                    precondition(abs(board.backdrop.rasterDensity - actual * d) < 0.025, "display scale mismatch")
                    let peak = (board.bounds.width * d + 1800) * (board.bounds.height * d + 1800)
                    precondition(board.backdrop.renderedPixels > 0 && board.backdrop.renderedPixels <= peak)
                    let x = scroll.bounds.midX
                    let y = scroll.bounds.midY
                    let mapped = scroll.convert(CGPoint(x: x, y: y), to: board.backdrop)
                    let intended = CGPoint(
                        x: x / actual, y: (y - 3 * scroll.zoomScale) / actual)
                    precondition(
                        abs(mapped.x - intended.x) < 1.4 && abs(mapped.y - intended.y) < 1.4, "ink registration")
                    precondition(board.ink.undoManager === manager && board.ink.drawing.strokes.count == 2)
                }
            }
            scroll.fitWidth()
            isolate(.second)
            await settle()
        }

        @MainActor private func checkJoinedPage(_ flow: PaperScroll, drawing: PKDrawing) async {
            let source = leaf
            let pos = book.current
            let count = book.pages.count
            let originalPaper = leaf.paper
            let identity = leaf.memo!.id
            let oldInk = link.board!.ink.drawing.strokes.count
            toggleNote()
            await settle(650)
            guard let side = flow.visibleMargins[pos], let paper = link.board else {
                fatalError("no attached paper")
            }
            precondition(changingMargin && leaf.memo?.visibleJoin?.width == .half)
            precondition(side.frame.midX > paper.frame.midX && !side.isHidden)
            precondition(side.ink.drawing.strokes.count == 1 && side.ink.undoManager !== paper.ink.undoManager)
            func joined(_ a: Board, _ b: Board) -> Bool {
                let one = a.backdrop.convert(a.backdrop.bounds, to: flow)
                let two = b.backdrop.convert(b.backdrop.bounds, to: flow)
                return abs(one.maxX - two.minX) < 1.2
            }
            precondition(joined(paper, side), "right margin gap")
            snapshot("half")
            let history = side.ink.undoManager
            side.activatePage?()
            side.replace(drawing)
            await settle(180)
            undo()
            await settle(260)
            precondition(
                side.ink.drawing.strokes.count == 1 && paper.ink.drawing.strokes.count == oldInk,
                "margin undo crossed documents")
            joinMargin(.whole, left: true)
            await settle(480)
            precondition(side === flow.visibleMargins[pos] && side.frame.midX < paper.frame.midX, "fail to swap")
            precondition(abs(side.frame.width - paper.frame.width) < 2)
            precondition(joined(side, paper), "left margin gap")
            snapshot("left")
            joinMargin(.twice, left: false)
            await settle(400)
            precondition(
                side.ink.undoManager === history && side.backdrop.doubleMargin
                    && side.frame.width > paper.frame.width * 1.8)
            precondition(joined(paper, side), "double margin gap")
            snapshot("double")
            flow.zoomMargin()
            marginControls = nil
            await settle(400)
            precondition(!side.isHidden && side.ink.zoomScale > 0)
            snapshot("zoom")
            let zoom = flow.zoomScale
            toggleNote()
            await settle(350)
            precondition(abs(flow.zoomScale - zoom) < 0.01, "opening margin settings reset zoom")
            marginControls = nil
            flow.fitWidth()
            checkpoint()
            let disk = try! Disk.load().books.first(where: { $0.id == book.id })!.pages[pos]
            precondition(
                disk.id == source.id && disk.memo?.id == identity && disk.memo?.visibleJoin?.width == .twice)
            verifyInk(disk.memo?.ink, 1)
            flow.jump(pos + 1)
            await settle()
            precondition(leaf.memo == nil && book.current == pos + 1)
            flow.jump(pos)
            await settle()
            precondition(leaf.memo?.id == identity && flow.visibleMargins[pos]?.ink.drawing.strokes.count == 1)
            foldMargin()
            await settle()
            precondition(flow.visibleMargins[pos] == nil && leaf.memo?.join?.folded == true)
            joinMargin(.half, left: false)
            await settle()
            precondition(leaf.memo?.id == identity && flow.visibleMargins[pos]?.ink.drawing.strokes.count == 1)
            openDock(text: true)
            await settle()
            precondition(
                memo?.pageID == source.id && flow.visibleMargins[pos] == nil
                    && leaf.memo?.text == source.memo?.text)
            snapshot("text")
            memo = nil
            await settle()
            precondition(
                leaf.paper == originalPaper && leaf.objects == source.objects && book.pages.count == count)
        }
        @MainActor func testSpread() async {
            guard let flow = link.board?.flow, book.pages.count == 1216 else { fatalError("No flow") }
            if tablet { precondition(allowsTwo, "iPad must exercise a wide layout") }
            let original = store.library.books.first(where: { $0.name == "数学笔记" })!
            let drawing = try! PKDrawing(data: Data(contentsOf: Disk.url(original.pages[0].ink!)))
            let one = PKDrawing(strokes: Array(drawing.strokes.prefix(1)))
            flow.jump(1215)
            await settle()
            precondition(book.current == 1215 && flow.visibleBoards.count <= 5, "last page")
            flow.jump(155)
            await settle()
            precondition(book.current == 155 && link.board?.backdrop.page.id == leaf.id, "page 156")
            let at156 = PageAddress(book)
            flow.zoomForWriting()
            flow.jump(155)
            flow.contentOffset.x = 0
            for _ in 0..<40 {
                if let board = link.board, board.backdrop.detailCount > 0 { break }
                await settle(100)
            }
            precondition((link.board?.backdrop.detailCount ?? 0) > 0, "PDF detail is missing")
            await settle(350)
            snapshot("textbook")
            let origin = flow.point()!
            jump(.main, by: 315)
            await settle(420)
            precondition(book.current == 470 && returnTarget(.main, in: book)?.index == 155)
            snapshot("return")
            returnTarget(.main, in: book)!.action()
            await settle(430)
            precondition(book.current == 155 && abs(flow.point()!.zoom - origin.zoom) < 0.05, "return did not restore zoom")
            precondition(abs(flow.point()!.horizontal - origin.horizontal) < 0.06, "return moved the question")
            flow.fitWidth()
            flow.jump(155)
            await settle()
            let note = PageMemo()
            store.saveMemoText("易错点：先看清是导函数图像。横轴上方递增，下方递减，过零点后还要看有没有变号。", id: note.id, at: at156)
            store.stageMemo(one, id: note.id, at: at156)
            openDock()
            await settle(600)
            precondition(memo?.pageID == at156.pageID && leaf.memo?.text.isEmpty == false)
            guard let window = link.board?.window, let card = noteBoard(in: window, matching: note.id) else {
                fatalError("No note canvas")
            }
            precondition(card.ink.undoManager !== link.board?.ink.undoManager, "note must own its history")
            precondition(card.ink.drawing.strokes.count == 1, "memo did not load hand drawing")
            card.replace(drawing)
            await settle(220)
            card.undoInk()
            await settle(170)
            precondition(
                card.ink.drawing.strokes.count == 1 && link.board?.ink.drawing.strokes.isEmpty == true, "memo undo"
            )
            let visibleInk = card.backdrop.convert(card.ink.drawing.bounds, to: card)
            precondition(
                card.bounds.intersects(visibleInk), "memo opens on blank area: \(visibleInk) vs \(card.bounds)")
            snapshot("note")
            await checkNoteSpace(card, window: window, id: note.id)
            flow.jump(156)
            await settle()
            precondition(memo == nil && leaf.memo == nil, "a note must stay on its own page")
            let otherPage = PageAddress(book)
            let temporaryID = UUID()
            let originalObjects = leaf.objects
            store.saveMemoText("待删笔记", id: temporaryID, at: otherPage)
            store.stageMemo(one, id: temporaryID, at: otherPage)
            joinMargin()
            await settle(260)
            precondition(!store.removeMemo(note.id, at: otherPage), "stale deletion removed a newer note")
            precondition(store.removeMemo(temporaryID, at: otherPage), "memo delete refused")
            marginControls = nil
            await settle(320)
            let reloaded = try! Disk.load().books.first(where: { $0.id == book.id })!
            precondition(reloaded.pages[156].memo == nil && flow.visibleMargins[156] == nil)
            precondition(reloaded.pages[156].objects == originalObjects && reloaded.pages[155].memo?.id == note.id)
            precondition(reloaded.pages[155].memo?.ink != nil && store.pendingInk(temporaryID) == nil)
            flow.jump(155)
            await settle()
            precondition(leaf.memo?.id == note.id)
            await checkJoinedPage(flow, drawing: drawing)
            let request = DraftRequest(slot: .first, beside: false)
            attachDraft(original, new: false, left: true, request: request)
            await settle(550)
            guard let scratch = firstLink.board, let main = link.board, let scroll = scratch.flow else {
                fatalError("split missing")
            }
            precondition(before(scratch, main), "draft before document")
            precondition(
                scratch.ink.drawing.strokes.count == 2 && desk.first == original.id, "reuse 1.5 pencil marks")
            precondition(scratch.ink.undoManager !== main.ink.undoManager, "sibling pages share history")
            scratch.replace(one)
            main.replace(drawing)
            await settle(250)
            activate(.first)
            flow.scrollViewWillBeginDragging(flow)
            flow.scrollViewWillBeginZooming(flow, with: nil)
            precondition(active == .first, "navigating the document took focus from the draft")
            undo()
            await settle(140)
            precondition(
                scratch.ink.drawing.strokes.count == 2 && main.ink.drawing.strokes.count == 2, "undo crossed panes"
            )
            undo(true)
            await settle(140)
            precondition(
                scratch.ink.drawing.strokes.count == 1 && main.ink.drawing.strokes.count == 2, "redo crossed panes"
            )
            scroll.setZoomScale(scroll.zoomScale * 1.42, animated: false)
            await settle(250)
            let expectedZoom = scroll.point()!.zoom
            precondition(expectedZoom > 1.2 && abs(flow.point()!.zoom - 1) < 0.07, "independent zoom")
            hide()
            await settle(300)
            precondition(!desk.open)
            showDraft()
            await settle(480)
            guard let reopened = firstLink.board, let restored = reopened.flow else { fatalError("reopen") }
            precondition(reopened.ink.drawing.strokes.count == 1, "pending draft ink did not survive hide")
            precondition(abs(restored.point()!.zoom - expectedZoom) < 0.04, "draft zoom restore")
            restored.fitWidth()
            swap()
            var adjusted = desk
            adjusted.singleFraction = 0.44
            setWidths(adjusted)
            await settle(550)
            guard let left = link.board, let right = firstLink.board, let showing = left.flow else {
                fatalError("swap missing")
            }
            precondition(before(left, right), "document before draft")
            precondition(right.ink.drawing.strokes.count == 1, "swap reused the same draft")
            precondition(abs(restored.contentOffset.y) < 1, "fit width should show the draft header")
            if tablet {
                let scale = restored.zoomScale * 0.76
                restored.setZoomScale(scale, animated: false)
                restored.scrollViewDidEndZooming(restored, with: nil, atScale: scale)
                await settle(260)
                precondition(abs(restored.contentOffset.x) < 1, "gap at the divider after pinching")
                precondition(abs(restored.contentInset.left) < 0.01 && restored.contentInset.right >= restored.bounds.width * 0.22)
                let a = showing.convert(showing.bounds, to: nil as UIView?)
                let b = restored.convert(restored.bounds, to: nil as UIView?)
                let distance = min(abs(a.maxX - b.minX), abs(b.maxX - a.minX),
                                   abs(a.maxY - b.minY), abs(b.maxY - a.minY))
                precondition(distance < 1.5, "gap between panes")
                snapshot("edge")
                restored.contentOffset.x = -30
                restored.scrollViewDidEndDragging(restored, willDecelerate: false)
                await settle(200)
                precondition(abs(restored.contentOffset.x) < 1, "draft separated after pan")
                swap()
                await settle(350)
                precondition(abs(restored.contentOffset.x - (restored.contentSize.width - restored.bounds.width)) < 2)
                swap()
                await settle(350)
                precondition(abs(restored.contentOffset.x) < 1 && firstLink.board === right)
                restored.fitWidth()
                await settle(220)
            }
            snapshot("paired")
            if tablet {
                let previous = showing.zoomScale
                let full = restored.zoomScale
                writeCloser(.first)
                await settle(450)
                precondition(restored.zoomScale > full * 1.5 && abs(previous - showing.zoomScale) < 0.01)
                precondition(firstLink.board === right && right.ink.drawing.strokes.count == 1)
                snapshot("near")
                writeCloser(.first)
                await settle(450)
                precondition(abs(restored.zoomScale - full) < 0.01)
            }
            await checkFloating(right, main: showing)
            await checkReadingSpace(right, main: showing)
            await verifyLayouts(on: showing, draft: right, page: at156)
            let prefs = store.library.preferences.look
            store.library.preferences.look.tone = .sea
            joinMargin(.half, left: true)
            await settle(660)
            precondition(firstLink.board === right && showing.visibleMargins[155]?.ink.drawing.strokes.count == 1)
            precondition(store.library.preferences.look.interfaceColors.selection == Palette().selection)
            snapshot("study")
            marginControls = nil
            tray.show(.writing, on: .main)
            await settle(450)
            snapshot("tint")
            tray.expanded = true
            await settle(480)
            snapshot("more")
            tray.close()
            foldMargin()
            store.library.preferences.look = prefs
            await settle(570)
            showing.jump(155)
            await settle(320)
            let strip = PageStrip(book.pages)
            showing.contentOffset.y = strip.tops[156] * showing.zoomScale - showing.bounds.height * 0.52
            await settle()
            precondition(showing.visibleBoards[155] != nil && showing.visibleBoards[156] != nil, "seam")
            showing.jump(156)
            await settle()
            precondition(
                desk.first == original.id && firstLink.board?.ink.drawing.strokes.count == 1,
                "manual draft switch only")
            showing.jump(155)
            let grid = Paper(width: 3000, height: 3000, pattern: .grid, step: 28)
            let title = Element(
                kind: .text, value: "例 1    单调区间", x: 42, y: 63, width: 314, height: 44,
                style: Typography(size: 24, bold: true))
            let steps = Element(
                kind: .text, value: "f ′(x) = x² − 1\n\n令  f ′(x) = 0，得  x = ±1。\n\n把数轴分成三个区间，\n分别判断导数的正负。", x: 42,
                y: 119, width: 328, height: 202, style: Typography(size: 18))
            let second = Book(name: "随堂演算", pages: [Leaf(paper: grid, objects: [title, steps])])
            attachDraft(second, new: true, left: true, request: DraftRequest(slot: .second, beside: true))
            await settle(550)
            guard let extra = secondLink.board else { fatalError("New linked draft missing") }
            extra.replace(drawing)
            if allowsTwo {
                precondition(before(extra, link.board!) && before(link.board!, firstLink.board!), "two side panes")
                snapshot("triple")
            } else {
                precondition(!desk.visible(.first, wide: false), "narrow visibility")
            }
            hide()
            await settle(250)
            showDraft()
            await settle(500)
            precondition(desk.both && secondLink.board?.ink.drawing.strokes.count == 2, "restore two sides")
            await checkLargePaper(secondLink.board!)
            checkpoint()
            let persisted = try! Disk.load()
            let sheet = persisted.books.first { $0.id == original.id }!
            let source = persisted.books.first { $0.id == book.id }!
            let created = persisted.books.first { $0.id == second.id }!
            verifyInk(sheet.pages[0].ink, 1)
            verifyInk(created.pages[0].ink, 2)
            verifyInk(source.pages[155].ink, 2)
            verifyInk(source.pages[155].memo?.ink, 1)
            precondition(
                source.workspace?.both == true && source.workspace?.first == original.id
                    && source.workspace?.second == second.id, "layout disk")
            precondition(source.pages[156].memo == nil && source.pages[155].memo?.text.contains("变号") == true)
            try! await Task.detached {
                try StudyChecks.pdf(source, in: persisted, saveExamples: true)
                try await StudyChecks.findProblem(source, in: persisted)
            }.value
            let example = Material(name: "移除样本", file: try! Disk.put(Data("demo".utf8), "txt"))
            store.library.files.append(example)
            precondition(store.deleteSelection(file: example.id))
            precondition(!FileManager.default.fileExists(atPath: Disk.url(example.file).path))
            openSide(.first, beside: false, left: false)
            await settle()
            try! Data("OK".utf8).write(
                to: FileManager.default.temporaryDirectory.appendingPathComponent("flow-verified"))
        }
    }
#endif
