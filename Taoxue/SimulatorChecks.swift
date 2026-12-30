#if DEBUG && targetEnvironment(simulator)
    import PencilKit
    import UIKit
    import PDFKit
    import UniformTypeIdentifiers

    // Keep the last completed stage in the isolated simulator sandbox. This
    // survives crashes even when simctl has not attached its console yet.
    private func upgradeStage(_ stage: String) {
        try? Data((stage + "\n").utf8).write(to: FileManager.default.temporaryDirectory.appendingPathComponent("upgrade-check"))
    }

    // Used only on a clean simulator started by ci/smoke.sh.
    extension Store {
        func verifyLegacyNotebook() {
            upgradeStage("Opening data with speed \(UserDefaults.standard.double(forKey: PaperPan.key))")
            let speed = PanPreference.read()
            let effective = speed ?? PaperPan.initial
            precondition(effective == (speed == nil ? 6.0 : 3.25), "Old speed changed")
            let report = FileManager.default.temporaryDirectory.appendingPathComponent("upgrade-rate")
            try! Data("2.6.1 preference present \(speed != nil), effective speed \(effective)\n".utf8).write(to: report)
            guard let book = library.books.first, let page = book.pages.first, let ink = page.ink,
                let file = library.files.first, let link = page.objects.first
            else { fatalError("2.6.1 data missing") }
            upgradeStage("Index loaded")
            precondition(book.name == "数学笔记" && link.reference == file.id && link.page == 1)
            precondition(PDFDocument(url: Disk.url(file.preview))?.pageCount == 2)
            let drawing = try! PKDrawing(data: Data(contentsOf: Disk.url(ink)))
            precondition(drawing.strokes.count == 2)
            precondition(library.preferences.recentBook == book.id)
            guard let note = page.memo, let noteInk = note.ink else { fatalError("Legacy memo missing") }
            let legacy = try! PKDrawing(data: Data(contentsOf: Disk.url(noteInk)))
            precondition(note.text == "旧版随记" && note.join?.width == .whole
                && note.join?.left == true && note.join?.folded == true && legacy.strokes.count == 2)
            upgradeStage("Legacy ink, folded note and PDF verified")
            resume(book)
        }
        func verifyIntakeAndExport() async {
            let temp = try! Disk.temp("讲义.pdf")
            let original = library.files.first!
            try! FileManager.default.copyItem(at: Disk.url(original.preview), to: temp)
            let text = temp.deletingLastPathComponent().appendingPathComponent("复习清单.txt")
            try! Data("1. 复习导数".utf8).write(to: text)
            let bad = temp.deletingLastPathComponent().appendingPathComponent("empty.pdf")
            try! Data().write(to: bad)
            await intake.collect([bad, temp, text], store: self)
            precondition(!intake.errors.isEmpty && library.files.count == 3)
            intake.errors = []
            let inbox = intake.folder.appendingPathComponent("习题.pdf")
            try! FileManager.default.copyItem(at: temp, to: inbox)
            await intake.collect([intake.folder], store: self)
            await intake.collect([intake.folder], store: self)
            precondition(library.files.count == 4 && intake.errors.isEmpty)
            try! FileManager.default.removeItem(at: inbox)
            try! FileManager.default.removeItem(at: temp)
            let file = library.files.first { $0.name == "讲义" }!
            precondition(file.pageCount == 2 && FileManager.default.fileExists(atPath: Disk.url(file.file).path))
            let book = try! await notebook(for: file, page: 1)
            precondition(book.current == 1 && book.pages.count == 2)
            let reused = try! await notebook(for: file, page: nil)
            precondition(book.id == reused.id)
            let exportURL = try! Output.pdf.make(book, in: library)[0]
            precondition(PDFDocument(url: exportURL)?.pageCount == 2)
            let card = try! ExamPlan.make(
                ExamPlan.example(.math), title: "数学答题卡", subject: .math, pictures: [:], wide: false)
            let cardURL = try! Output.pdf.make(card, in: library)[0]
            let doc = PDFDocument(url: cardURL)!
            let size = doc.page(at: 0)!.bounds(for: .mediaBox).size
            precondition(
                abs(size.width - 595.28) < 1.0 && abs(size.height - 841.89) < 1.0
                    && doc.pageCount == card.pages.count)
            if UIDevice.current.userInterfaceIdiom == .pad {
                for (key, subject) in [
                    ("math", Subject.math), ("chinese", .chinese), ("english", .english), ("physics", .physics),
                    ("chemistry", .chemistry),
                ] {
                    let book = try! ExamPlan.make(
                        ExamPlan.example(subject), title: subject.rawValue + "答题卡", subject: subject, pictures: [:]
                    )
                    let url = try! Output.pdf.make(book, in: library)[0]
                    let redPDF = PDFDocument(url: url)!
                    let redSize = redPDF.page(at: 0)!.bounds(for: .mediaBox).size
                    precondition(
                        abs(redSize.width - 1190.55) < 1 && abs(redSize.height - 841.89) < 1
                            && redPDF.pageCount == book.pages.count)
                    try! FileManager.default.copyItem(
                        at: url,
                        to: FileManager.default.temporaryDirectory.appendingPathComponent(
                            "practice-" + key + ".pdf"))
                }
            }
            let representation = NSItemProvider()
            representation.suggestedName = "拷贝的课本.pdf"
            let source = try! Disk.temp("拷贝的课本.pdf")
            try! FileManager.default.copyItem(at: Disk.url(original.file), to: source)
            representation.registerFileRepresentation(
                forTypeIdentifier: UTType.pdf.identifier, fileOptions: [], visibility: .all
            ) { completion in
                completion(source, false, nil)
                return nil
            }
            intake.drop([NSItemProvider(), representation], store: self)
            for _ in 0..<120 {
                if !intake.busy { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            precondition(
                !intake.errors.isEmpty && library.files.first(where: { $0.name == "拷贝的课本" })?.pageCount == 2,
                "Provider did not deliver PDF")
            intake.errors = []
            var large = Paper(width: 3000, height: 3000)
            large.style(.study)
            let view = Board(page: Leaf(paper: large), link: CanvasLink(), failure: { _ in fatalError() })
            view.frame = CGRect(x: 0, y: 0, width: 820, height: 940)
            view.configure(Tools(), page: Leaf(paper: large), files: [])
            view.layoutIfNeeded()
            precondition(view.backdrop.renderedPixels > 0 && view.backdrop.renderedPixels < 10_000_000)
            precondition(
                abs(view.backdrop.rasterDensity - view.ink.zoomScale * max(1, view.traitCollection.displayScale))
                    < 0.01)
            let reloaded = try! Disk.load()
            precondition(reloaded.books.contains { $0.id == book.id } && reloaded.files.count == 5)
            tab = .library
            try! Data("OK".utf8).write(
                to: FileManager.default.temporaryDirectory.appendingPathComponent("intake-verified"))
        }
        func checkShare() async {
            let source = intake.inbox.appendingPathComponent("高中数学 · 导入测试.pdf")
            for _ in 0..<80 {
                if intake.available.contains(where: { $0.lastPathComponent == source.lastPathComponent }) { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            precondition(
                intake.available.contains(where: { $0.lastPathComponent == source.lastPathComponent }),
                "Inbox fallback did not discover document")
            importCopy(source)
            // submit() adds the input synchronously. Wait for the queue and
            // preview to finish before inspecting the receipt, including on
            // shared runners with slow disk I/O. Fail immediately on rejection.
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by: .seconds(90))
            while intake.busy {
                guard clock.now < deadline else {
                    fatalError("Inbox import timed out: \(intake.activity), progress \(intake.fraction ?? -1)")
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let item = file(intake.last) else {
                fatalError("Inbox import completed without a receipt: \(intake.errors), \(intake.notice)")
            }
            precondition(item.pageCount == 2 && (item.byteCount ?? 0) > 315_200_000 && intake.errors.isEmpty)
            await intake.collect([intake.folder], store: self)
            precondition(library.files.count == 6 && intake.last == item.id)
            try! FileManager.default.removeItem(at: source)
            let reloaded = try! Disk.load()
            precondition(
                reloaded.files.first?.id == item.id && PDFDocument(url: Disk.url(item.file))?.pageCount == 2)
            try! Data("OK".utf8).write(
                to: FileManager.default.temporaryDirectory.appendingPathComponent("share-verified"))
        }
        func checkPicker() async {
            tab = .library
            try? await Task.sleep(for: .milliseconds(800))
            let kinds: [DocumentAccess.Mode] = [.copy, .open, .directory]
            for kind in kinds {
                let native = kind.makePicker()
                precondition(native.allowsMultipleSelection == (kind != .directory))
            }
            intake.picker.present(.copy, intake: intake) { urls in self.intake.submit(urls, store: self) }
            for _ in 0..<100 {
                if frontController() is UIDocumentPickerViewController { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            precondition(frontController() is UIDocumentPickerViewController, "Native picker did not appear")
            try! Data("OK".utf8).write(
                to: FileManager.default.temporaryDirectory.appendingPathComponent("picker-verified"))
        }
        func openTestNotebook() {
            let bounds = CGRect(x: 0, y: 0, width: 480, height: 670)
            let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
                for line in ["第一节  函数", "第二节  导数"] {
                    context.beginPage()
                    (line as NSString).draw(
                        at: CGPoint(x: 40, y: 60), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 32)])
                }
            }
            let material = Material(name: "高等数学", file: try! Disk.put(data, "pdf"))
            var pin = PageDestination(file: material, page: 1).pin("导数")
            pin.x = 60
            pin.y = 192
            let campus: Campus = UIDevice.current.userInterfaceIdiom == .pad ? .tj : .nj
            let page = Leaf(paper: Paper(school: campus), objects: [pin])
            let book = Book(name: "数学笔记", pages: [page])
            library.files.append(material)
            library.books.append(book)
            resume(book)
        }
    }

    extension Editor {
        @MainActor func checkEditor() {
            upgradeStage("Editor open")
            guard let board = link.board, let pin = leaf.objects.first else {
                preconditionFailure("Editor not ready")
            }
            for tool in Instrument.allCases {
                precondition(UIImage(systemName: tool.symbol) != nil, "Missing symbol for \(tool.rawValue)")
            }
            precondition(UIImage(named: "njSeal") != nil && UIImage(named: "tjTitle") != nil)
            choose(.move)
            setColor(0x1257D5)
            precondition(board.ink.drawingPolicy == .anyInput && board.ink.drawingGestureRecognizer.isEnabled)
            precondition((board.ink.tool as? PKInkingTool)?.color.rgb == 0x1257D5)
            precondition(board.hit(pin.midpoint)?.page == 1)
            let points = (0..<12).map { i -> PKStrokePoint in
                let p = CGPoint(x: 60 + i * 3, y: 330 + i * 2 + i % 2)
                return PKStrokePoint(
                    location: p, timeOffset: Double(i) * 0.01, size: CGSize(width: 4, height: 4),
                    opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }
            let path = PKStrokePath(controlPoints: points, creationDate: Date())
            let sample = PKStroke(ink: PKInk(.pen, color: .blue), path: path)
            let original = PKDrawing(strokes: [sample, sample])
            let refined = Handwriting.refine(original, from: 1, paper: leaf.paper.size)
            precondition(refined?.strokes.count == 2 && refined?.strokes[0].path[1].location == points[1].location)
            precondition(refined?.strokes[1].path[1].location != points[1].location)
            upgradeStage("Writing tools verified")
            if wide { board.openPin(pin) }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                let paper = board.backdrop.frame
                precondition(
                    abs(paper.midX - board.bounds.midX) < 5 && abs(paper.minY - 3) < 5,
                    "Paper outside viewport: \(paper) vs \(board.bounds)")
                upgradeStage("Checking resolution")
                await PaperProbe.capture(in: board.window!, version: "new")
                let marker = FileManager.default.temporaryDirectory.appendingPathComponent("editor-verified")
                try! Data("OK".utf8).write(to: marker)
            }
        }
    }
#endif

// BEGIN PaperProbe
#if DEBUG && targetEnvironment(simulator)
    // Identical scene in the previous and current apps; only this harness is appended to
    // the previous Debug build. No document or saved settings are used by this fixture.
    @MainActor enum PaperProbe {
        static func capture(in window: UIWindow, version: String) async {
            let paper = Paper(width: 3000, height: 3000, pattern: .grid, step: 20, opacity: 0.42, base: 0xFFFFFF)
            let small = Typography(size: 11.5, color: 0x182536)
            let title = Element(
                kind: .text, value: "导数与单调性", x: 12, y: 12, width: 144, height: 25,
                style: Typography(size: 16, bold: true))
            let rule = Element(
                kind: .text, value: "当 f ′(x) > 0 时，函数递增。", x: 12, y: 43, width: 144, height: 32, style: small)
            let label = Element(
                kind: .text, value: "y = x² − 4", x: 87, y: 79, width: 74, height: 23, style: small)
            let page = Leaf(paper: paper, objects: [title, rule, label])
            let link = CanvasLink()
            let board = Board(page: page, link: link, failure: { _ in fatalError() })
            board.frame = CGRect(x: 16, y: 98, width: 338, height: 372)
            board.configure(Tools(), page: page, files: [])
            window.addSubview(board)
            defer { board.removeFromSuperview() }
            board.layoutIfNeeded()
            board.ink.setZoomScale(2, animated: false)
            board.ink.contentOffset = .zero
            board.scrollViewDidEndZooming(board.ink, with: nil, atScale: 2)
            let start = Date()
            func stroke(_ coords: [CGPoint], _ width: CGFloat, _ color: UIColor) -> PKStroke {
                let points = coords.enumerated().map { index, p in
                    PKStrokePoint(
                        location: p, timeOffset: Double(index) / 90, size: CGSize(width: width, height: width),
                        opacity: 1, force: 1, azimuth: 0, altitude: 1)
                }
                return PKStroke(
                    ink: PKInk(.pen, color: color), path: PKStrokePath(controlPoints: points, creationDate: start))
            }
            var curve = [CGPoint]()
            for i in -60...60 {
                let x = CGFloat(i)
                curve.append(CGPoint(x: 80 + x, y: 154 - x * x / 49))
            }
            board.ink.drawing = PKDrawing(strokes: [
                stroke([CGPoint(x: 12, y: 128), CGPoint(x: 154, y: 128)], 0.9, .darkGray),
                stroke([CGPoint(x: 80, y: 72), CGPoint(x: 80, y: 170)], 0.9, .darkGray),
                stroke(curve, 1.42, UIColor(rgb: 0x1554BE)),
            ])
            try? await Task.sleep(for: .milliseconds(500))
            precondition(abs(board.ink.zoomScale - 2) < 0.001)
            let renderer = UIGraphicsImageRenderer(size: board.bounds.size)
            let image = renderer.image { _ in
                _ = board.drawHierarchy(in: board.bounds, afterScreenUpdates: true)
            }
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("clarity-" + version + ".png")
            try! image.pngData()!.write(to: path)
        }
    }
#endif
