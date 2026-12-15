#if DEBUG && targetEnvironment(simulator)
    import PencilKit
    import UIKit

    // Used only on a clean simulator started by ci/smoke.sh.
    extension Store {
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
            guard let board = link.board, let pin = leaf.objects.first else {
                preconditionFailure("Editor not ready")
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
            if wide { board.openPin(pin) }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                let paper = board.backdrop.frame
                precondition(
                    abs(paper.midX - board.bounds.midX) < 5 && abs(paper.minY - 3) < 5,
                    "Paper outside viewport: \(paper) vs \(board.bounds)")
                let marker = FileManager.default.temporaryDirectory.appendingPathComponent("editor-verified")
                try! Data("OK".utf8).write(to: marker)
            }
        }
    }
#endif
