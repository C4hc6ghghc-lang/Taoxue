#if DEBUG && targetEnvironment(simulator)
    import PDFKit
    import PencilKit
    import UIKit

    enum StudyChecks {
        static func pdf(_ input: Book, in shelf: Library, saveExamples: Bool) throws {
            let temp = FileManager.default.temporaryDirectory
            func keep(_ url: URL, _ key: String) throws {
                if saveExamples {
                    let target = temp.appendingPathComponent("practice-\(key).pdf")
                    try FileManager.default.copyItem(at: url, to: target)
                }
            }
            let example = shelf.allFiles.first(where: { $0.id == input.source })!
            let source = Disk.url(example.preview)
            let sourceData = try Data(contentsOf: source)
            try keep(source, "source")
            let right = input.pages[155].paper.pdfSize
            var copy = input
            let span = 155...156
            let clean = try StudyPDF.write(copy, in: shelf, plan: PDFPlan(indices: span))
            defer { Disk.cleanupTemporary([clean]) }
            let original = PDFDocument(url: clean)!
            precondition(original.pageCount == 2)
            precondition(abs(original.page(at: 0)!.bounds(for: .mediaBox).width - right.width) < 0.5)
            try keep(clean, "clean")

            // A continuous PencilKit stroke spans tile boundaries. Three spreads
            // alternate sides and sizes. A long note must not truncate or replace
            // the next problem. Only the in-memory test copy gets this extra ink.
            let text = (1...94).map { n in "解题记录 \(n)    确定定义域，再判断导数的符号与单调区间。" }.joined(separator: "\n")
            let samples = (0...120).map { index in
                PKStrokePoint(
                    location: CGPoint(x: 40 + CGFloat(index) * 5.8, y: 540), timeOffset: Double(index) / 100,
                    size: CGSize(width: 6, height: 6), opacity: 1, force: 1, azimuth: 0, altitude: 1)
            }
            let stroke = PKStroke(
                ink: PKInk(.pen, color: UIColor(rgb: 0xB51955)),
                path: PKStrokePath(controlPoints: samples, creationDate: .now))
            let path = try Disk.put(PKDrawing(strokes: [stroke]).dataRepresentation(), "ink")
            defer { try? FileManager.default.removeItem(at: Disk.url(path)) }
            var duplicate = input.pages[155]
            duplicate.memo?.text = text + "\nTXEND"
            duplicate.memo?.join?.folded = true
            duplicate.memo?.join?.left = true
            duplicate.ink = path
            copy.pages[155] = duplicate
            let withNotes = try StudyPDF.write(
                copy, in: shelf, plan: PDFPlan(indices: span, includeNotes: true))
            defer { Disk.cleanupTemporary([withNotes]) }
            let extras = PDFDocument(url: withNotes)!
            precondition(extras.pageCount >= 5)
            let pageOne = extras.page(at: 0)!.bounds(for: .mediaBox)
            precondition(
                abs(pageOne.width - right.width * 1.5) < 0.5 && abs(pageOne.height - right.height) < 0.5)
            let last = extras.page(at: extras.pageCount - 1)!.bounds(for: .mediaBox)
            precondition(abs(last.width - right.width) < 0.5, "lost the next question")
            try keep(withNotes, "spread")

            for n in span {
                var note = input.pages[155].memo!
                note.text = ""
                note.join = NoteJoin(
                    copy.pages[n].paper.size, width: n == 155 ? .whole : .twice, left: n == 156)
                copy.pages[n].memo = note
            }
            let wide = try StudyPDF.write(copy, in: shelf, plan: PDFPlan(indices: span, includeNotes: true))
            defer { Disk.cleanupTemporary([wide]) }
            let wideDoc = PDFDocument(url: wide)!
            precondition(wideDoc.pageCount == 2)
            for i in 0..<2 {
                let size = wideDoc.page(at: i)!.bounds(for: .mediaBox)
                precondition(
                    abs(size.width - CGFloat(i + 2) * right.width) < 0.5
                        && abs(size.height - right.height) < 0.5)
            }
            try keep(wide, "wide")
            precondition(input.pages[156].memo == nil && input.pages[155].ink != path)
            let again = try Data(contentsOf: source)
            precondition(again == sourceData)
            let raw = PDFDocument(url: source)!
            let titles = ["由导数图像判断函数的单调性", "从单调区间到极值"]
            for i in 0...1 {
                let baseline = TextExcerpt.join(raw.page(at: 1 - i)!.string ?? "")
                precondition(baseline.contains(titles[i]), "the fixture is missing the Chinese text layer")
                for sample in [original, extras, wideDoc] {
                    let page = sample.page(at: i == 0 ? 0 : sample.pageCount - 1)!
                    let line = TextExcerpt.join(page.string ?? "")
                    let searchable = line.precomposedStringWithCompatibilityMapping.filter {
                        !$0.isWhitespace
                    }
                    precondition(
                        searchable.contains(titles[i]) && searchable.contains("先找出导函数图像与横轴的交点,再分区间判断符号。")
                            && searchable.contains("若导数在零点两侧不变号,结论有何不同?"),
                        "exported Chinese text no longer matches: \(line.prefix(130))")
                }
            }
        }

        static func findProblem(_ volume: Book, in shelf: Library) async throws {
            let source = shelf.allFiles.first(where: { $0.id == volume.source })!
            let file = Disk.url(source.preview)
            let worker = TextLookup(file, term: "单调性", in: volume, count: volume.pages.count)
            var found = [Int]()
            while true {
                let output = try await worker.next()
                precondition(output.total == 1216 && output.failed == 0)
                found.append(contentsOf: output.hits.map(\.id))
                if output.checked == output.total { break }
            }
            precondition(
                found == Array(stride(from: 1, to: 1216, by: 2)), "wrong source-to-book search mapping")
            let reader = TextLookup(file, term: "从单调区间", in: nil, count: 2)
            var originals = [Int]()
            while true {
                let output = try await reader.next()
                originals.append(contentsOf: output.hits.map(\.id))
                if output.checked == output.total { break }
            }
            precondition(originals == [0])
        }
    }

    extension Editor {
        @MainActor func verifySessionRouting() async {
            try? await Task.sleep(for: .milliseconds(800))
            precondition(
                store.writingID == book.id && link.board != nil, "the opened canvas has the wrong identity")
            if book.pages.count == 1216 {
                guard let window = link.board?.window else { fatalError("Missing editor") }
                func panel(_ name: String) {
                    let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                        _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    let output = FileManager.default.temporaryDirectory.appendingPathComponent(
                        "panel-\(name).png")
                    try! image.pngData()!.write(to: output)
                }
                activate(.main)
                choosePDF(book)
                try? await Task.sleep(for: .milliseconds(1160))
                panel("pdf")
                pdfRequest = nil
                try? await Task.sleep(for: .milliseconds(720))
                catalog(.main)
                try? await Task.sleep(for: .milliseconds(1560))
                panel("find")
                directory = nil
                try? await Task.sleep(for: .milliseconds(720))
                let oldRate = UserDefaults.standard.object(forKey: PaperPan.key)
                UserDefaults.standard.set(PaperPan.range.upperBound, forKey: PaperPan.key)
                panSettings = true
                try? await Task.sleep(for: .milliseconds(1100))
                panel("speed")
                panSettings = false
                try? await Task.sleep(for: .milliseconds(760))
                UserDefaults.standard.set(oldRate, forKey: PaperPan.key)
                // Exercise the local fallback across two real launches on the disposable simulator.
                try! PanPreference.mirror(4.75)
                UserDefaults.standard.removeObject(forKey: PaperPan.key)
                openPenSettings()
                try? await Task.sleep(for: .milliseconds(990))
                panel("ink")
                settings = false
                try? await Task.sleep(for: .milliseconds(760))
                guard let id = store.library.books.first(where: { $0.name == "数学笔记" })?.id else {
                    fatalError("No existing notebook")
                }
                nextDocument = id
                finishSwitch()
            } else {
                precondition(book.name == "数学笔记" && link.board?.ink.drawing.strokes.count == 1)
                checkpoint()
                let shelf = try! Disk.load()
                precondition(
                    shelf.recentBooks.first?.id == book.id
                        && shelf.recentBooks.dropFirst().first?.pages.count == 1216)
                precondition(shelf.recentBooks[1].pages[155].memo?.hasContent == true)
                openSwitcher()
                try? await Task.sleep(for: .milliseconds(850))
                precondition(switching)
                try! Data("OK".utf8).write(
                    to: FileManager.default.temporaryDirectory.appendingPathComponent("switch-verified"))
            }
        }
    }
#endif

#if DEBUG && targetEnvironment(simulator)
    extension Store {
        // Runs last, after all captures, in a disposable simulator only.
        @MainActor func exerciseBackup() async throws {
            precondition(PanPreference.read() == 4.75, "Local speed missing after cold launch")
            flush()
            let original = library
            let bytes = original.files.compactMap(\.byteCount).reduce(Int64(0), +)
            precondition(bytes >= 315_200_000)
            let job = FileActivity("正在备份全部资料", mode: .bytes)
            let report = job.reporter()
            fileActivity = job
            let output = try await Task.detached { try Package.write(original, report: report) }.value
            defer { Disk.cleanupTemporary([output]) }
            precondition(job.progress.completedUnitCount == job.progress.totalUnitCount)
            try job.seal()
            fileActivity = nil
            let before = original.books.count
            let sample = Book(name: "跨设备笔记", pages: [Leaf(title: "导数与极值")])
            let temp = try Package.write(Library(books: [sample]), book: sample)
            defer { Disk.cleanupTemporary([temp]) }
            let file = intake.inbox.appendingPathComponent("跨设备笔记.taoxue")
            try FileManager.default.createDirectory(at: intake.inbox, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: temp, to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            await intake.collect([file], store: self)
            precondition(library.books.count == before + 1 && library.books.first?.name == sample.name)
            received = nil
            await intake.collect([intake.folder], store: self)
            precondition(library.books.count == before + 1)
            try await restoreLibrary(from: ScopedInput(output))
            precondition(library.books.map(\.id) == original.books.map(\.id))
            let restored = try Disk.load()
            let large = restored.files.first { ($0.byteCount ?? 0) >= 315_200_000 }!
            precondition(PDFDocument(url: Disk.url(large.preview))?.pageCount == 2)
            let volume = restored.books.first { $0.pages.count == 1216 }!
            precondition(volume.pages[155].memo?.hasContent == true)
            precondition(restored.files.map(\.id) == original.files.map(\.id))
            try Data("OK".utf8).write(
                to: FileManager.default.temporaryDirectory.appendingPathComponent("backup-verified"))
        }
    }
#endif
