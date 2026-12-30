import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

func check(_ test: Bool, _ message: String) {
    precondition(test, message)
    print("✓", message)
}
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
let reference = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2))!
func at(_ seconds: Double) -> Date { reference.addingTimeInterval(seconds) }
let day = calendar.dateInterval(of: .day, for: reference)!
let yesterday = calendar.dateInterval(of: .day, for: at(-1))!
var journal = Journal()
journal.begin(.math, task: "函数", at: at(-60))
journal.begin(.physics, task: "不应生效", at: at(-20))
journal.toggle(at(120))
let encoded = try JSONEncoder().encode(journal)
journal = try JSONDecoder().decode(Journal.self, from: encoded)
check(journal.active?.effective(at(300)) == 180 && journal.active?.subject == .math, "暂停后重启且不重复开始")
journal.toggle(at(300))
journal.active?.events.append(ActivityLog(when: at(303), name: "数学卷", kind: .file, count: 1))
journal.stop(at(360), completed: false)
journal.stop(at(500), completed: true)
check(
    journal.report(yesterday, now: at(500)).total == 60 && journal.report(day, now: at(500)).total == 180,
    "按午夜拆分，排除暂停")
let today = journal.report(day, now: at(500))
check(today.files == ["数学卷"] && today.done.isEmpty && today.records.count == 1, "只统计真实资料，不推断任务完成")
let duplicate = Study(
    subject: .physics, task: "", start: at(1), end: at(5), spans: [Span(start: at(1), end: at(5))])
do {
    try journal.record(duplicate, now: at(500))
    fatalError()
} catch Failure.dates { print("✓ 拒绝重叠补录") }
journal.begin(.english, task: "阅读", at: at(600))
check(
    !journal.celebrate(at(22020), calendar: calendar) && journal.celebrate(at(22021), calendar: calendar)
        && !journal.celebrate(at(23000), calendar: calendar), "超过六小时仅触发一次")
let source = try Disk.load()
defer { try? FileManager.default.removeItem(at: Disk.root) }
var library = source
let data = Data(repeating: 42, count: 2_100_000)
let material = Material(name: "试卷", file: try Disk.put(data, "pdf"))
let page = Leaf(
    ink: try Disk.put(Data([1, 2, 3]), "ink"),
    objects: [Element(kind: .link, reference: material.id), Element(kind: .text, value: "测试")])
let b = Book(name: "草稿", pages: [page])
library.books = [b]
library.files = [material]
library.journal = journal
library.preferences.clock.visible = false
try Disk.save(library)
let recovered = try Disk.load()
check(recovered.books[0].pages[0] == page, "索引保存与恢复")
let url = try Package.write(library)
defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
let restored = try Package.read(url, backup: true)
check(
    !restored.preferences.clock.visible && restored.journal.active?.task == "阅读" && restored.books[0].id == b.id,
    "备份保留设置、计时与笔记身份")
let payload = try Data(contentsOf: Disk.url(restored.files[0].file))
check(payload == data, "分块读写大文件")
do {
    var checksum = CRC32()
    for chunk in ["", "123", "45", "", "6789"] { checksum.update(Data(chunk.utf8)) }
    check(checksum.value == 0xCBF43926, "新旧备份使用相同的分块 CRC-32")
    var done = [Int64]()
    let measured = try Package.write(library) { n, total in
        precondition(n <= total)
        done.append(n)
    }
    defer { Disk.cleanupTemporary([measured]) }
    let length = try measured.resourceValues(forKeys:[.fileSizeKey]).fileSize!
    check(done.count >= 6 && done == done.sorted() && done.last == Int64(length), "备份进度与实际字节数一致")
    let fm = FileManager.default
    let folder = measured.deletingLastPathComponent().deletingLastPathComponent()
    func entries(_ root: URL) throws -> Set<String> {
        try Set(fm.contentsOfDirectory(atPath: root.path))
    }
    let before = try entries(Disk.root)
    let files = try entries(folder)
    do {
        _ = try Package.read(measured, backup:true) { n, total in
            if n > 1_000_000 && n < total { throw CancellationError() }
        }
        preconditionFailure()
    } catch is CancellationError {
        check(try entries(Disk.root) == before,"取消恢复后删除本次分块，原件保留")
    }
    do {
        _ = try Package.write(library) { n, total in
            if n > 1_000_000 && n < total { throw CancellationError() }
        }
        preconditionFailure()
    } catch is CancellationError {
        check(try entries(folder) == files,"取消导出后移除临时大文件")
    }
    do {
        _ = try Package.read(measured, backup:true) { n,total in
            if n == total { throw CancellationError() }
        }
        preconditionFailure()
    } catch is CancellationError {
        check(try entries(Disk.root) == before,"最后一块写完时取消也不会替换原数据")
    }
}
let note = try Package.write(library, book: b)
defer { try? FileManager.default.removeItem(at: note.deletingLastPathComponent()) }
let copy = try Package.read(note, backup: false)
check(
    copy.books[0].id != b.id && copy.files[0].id != material.id
        && copy.books[0].pages[0].objects[0].reference == copy.files[0].id && copy.journal.active == nil,
    "源文件重映射引用且隔离个人记录")
var damaged = try Data(contentsOf: url)
damaged[damaged.count - 10] ^= 1
try damaged.write(to: url)
do {
    _ = try Package.read(url, backup: true)
    fatalError()
} catch Failure.corrupt { print("✓ 拒绝长度不变但内容损坏的备份") }
let handle = try FileHandle(forWritingTo: url)
try handle.truncate(atOffset: 1000)
try handle.close()
do {
    _ = try Package.read(url, backup: true)
    fatalError()
} catch { print("✓ 拒绝截断文件") }
if CommandLine.arguments.count == 3 {
    let writer = try WordWriter(URL(fileURLWithPath: CommandLine.arguments[2]))
    for _ in 0...1 {
        try writer.image(
            Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])),
            size: CGSize(width: 1000, height: 1000))
    }
    try writer.finish()
}

// The optional 1.1 fields must be absent in the legacy fixture.
let legacyData = try JSONEncoder().encode(library)
let legacyString = String(decoding: legacyData, as: UTF8.self)
let oldIndex = try JSONDecoder().decode(Library.self, from: legacyData).validated()
check(
    !legacyString.contains("appearance") && !legacyString.contains("recentBook")
        && oldIndex.preferences.look == Palette() && oldIndex.books[0].pages.first == page
        && oldIndex.preferences.clock.visible == false, "兼容不含 1.1 设置的旧索引和笔迹引用")
library.preferences.look.symbols = 0x324A5A
library.preferences.look.glass = false
library.preferences.recentBook = b.id
try Disk.save(library)
let modern = try Disk.load()
check(
    modern.preferences.look == library.preferences.look && modern.preferences.recentBook == b.id,
    "自定义色调、玻璃开关和最近笔记重启恢复")
let modernBackup = try Package.write(library)
defer { try? FileManager.default.removeItem(at: modernBackup.deletingLastPathComponent()) }
let imported = try Package.read(modernBackup, backup: true)
check(
    imported.preferences.look == library.preferences.look
        && imported.preferences.recentBook == imported.books.first?.id, "1.1 备份保留外观与续写位置")
for name in ["fdModel", "sjModel", "zjModel", "Orange"] {
    let path = URL(fileURLWithPath: "Taoxue/Assets.xcassets/\(name).dataset/\(name).txm")
    let raw = try Data(contentsOf: path)
    let model = try Mesh(data: raw)
    let count = model.batches.reduce(0) { $0 + $1.part.indices / 3 }
    for part in model.batches {
        let nv = part.part.vertices
        part.triangles.withUnsafeBytes { buf in
            precondition(buf.bindMemory(to: UInt32.self).allSatisfy({ Int($0) < nv }))
        }
        part.vertices.withUnsafeBytes { buf in
            precondition(buf.bindMemory(to: Float.self).allSatisfy({ $0.isFinite }))
        }
        if part.part.skin {
            let bones = model.manifest.bones.count
            part.joints.withUnsafeBytes { buf in
                precondition(buf.bindMemory(to: UInt16.self).allSatisfy({ Int($0) < bones }))
            }
            part.weights.withUnsafeBytes { buf in
                let w = buf.bindMemory(to: Float.self)
                for i in 0..<nv {
                    let start = i * 4
                    let sum = w[start..<(start + 4)].reduce(0, +)
                    precondition(abs(1 - sum) < 0.0001)
                }
            }
        }
    }
    if name == "Orange" {
        var animator = PetMotion()
        var clock = 0.0
        let bones = Set(model.manifest.bones.map(\.name))
        precondition(bones.count == 26 && model.batches.contains { $0.part.skin })
        for pose in Pose.allCases {
            let start = clock
            var frame = PetFrame()
            for _ in 0..<42 {
                frame = animator.frame(at: clock, pose: pose, since: start)
                clock += 1.0 / 30
                precondition(Set(frame.bends.keys) == bones)
                precondition(frame.bends.values.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }))
            }
            precondition((frame.book > 0.9) == (pose == .read || pose == .write))
            precondition((frame.quill > 0.9) == (pose == .write))
            precondition(frame.blush == (pose == .party || pose == .happy))
            precondition(frame.mouth == (pose == .yawn || pose == .happy || pose == .party))
        }
        print("✓ 小橘骨骼索引、归一权重及十种动作过渡")
    } else {
        let title = String(name.prefix(2)) + "Title"
        precondition(model.batches.contains { $0.part.material == title } && !model.manifest.lamps.isEmpty)
    }
    do {
        _ = try Mesh(data: Data(raw.dropLast()))
        fatalError("截断未被检测")
    } catch Failure.corrupt {}
    print("✓", name, count, "个三角形，网格解析、索引范围及截断检查")
}

// 1.2 edits must also survive transfer to an independently populated library.
check(
    Campus.allCases.count == 5 && Campus.focusDestinations == [.fd, .sj, .zj]
        && Campus.nj.rawValue == "南京大学" && Campus.tj.english == "TONGJI UNIVERSITY", "五校纸张与三处专注场景相互独立")
let sheetSize = Paper().size
let photoItem = Element(
    kind: .photo, value: try Disk.put(Data([7, 8, 9]), "png"), x: 100, y: 100, width: 150, height: 100)
let enlarged = photoItem.scaled(1.6, anchor: CGPoint(x: 100, y: 100), on: sheetSize)
check(enlarged.x == 100 && enlarged.y == 100 && enlarged.width == 240 && enlarged.height == 160, "拉角缩放保持对角、长宽比")
let movedItem = enlarged.moved(by: CGPoint(x: 55, y: -30), on: sheetSize)
let pinched = movedItem.scaled(0.75, anchor: movedItem.midpoint, translation: CGPoint(x: 7, y: 8), on: sheetSize)
check(
    pinched.midpoint == CGPoint(x: 282, y: 158) && pinched.width == 180 && pinched.height == 120, "平移和双指缩放保持指下位置")
var sideways = photoItem
sideways.angle = .pi / 2
check(
    sideways.contains(CGPoint(x: 175, y: 219)) && !sideways.contains(CGPoint(x: 245, y: 150))
        && photoItem.moved(by: CGPoint(x: -5000, y: 8000), on: sheetSize).x == -118, "旋转命中范围与拖出纸面保护")
check(
    PageDestination.index(for: " 12 ", count: 12) == 11 && PageDestination.index(for: "0", count: 12) == nil
        && PageDestination.index(for: "13", count: 12) == nil && PageDestination.safe(79, count: 12) == 11,
    "页码校验和越界保护")
let target = PageDestination(file: material, page: 11)
let bookmark = target.pin("  例题  ")
let singleBook = Book(
    name: "新笔记",
    pages: [
        Leaf(paper: Paper(school: .nj), objects: [bookmark, pinched]), Leaf(paper: Paper(school: .tj)),
    ])
let transfer = try Package.write(library, book: singleBook)
defer { try? FileManager.default.removeItem(at: transfer.deletingLastPathComponent()) }
let receivedLibrary = try Package.read(transfer, backup: false)
let receivedPin = receivedLibrary.books[0].pages[0].objects[0]
let receivedPhoto = receivedLibrary.books[0].pages[0].objects[1]
let photoBytes = try Data(contentsOf: Disk.url(receivedPhoto.value))
check(
    receivedPin.reference == receivedLibrary.files[0].id && receivedPin.reference != material.id
        && receivedPin.page == 11
        && receivedPin.pinTitle(receivedLibrary.files[0]) == "第12页 · 例题"
        && receivedLibrary.books[0].pages.map(\.paper.school) == [.nj, .tj],
    "传送笔记保留图钉标题、目标资料、页码及两校纸张")
check(
    receivedPhoto.midpoint == pinched.midpoint && receivedPhoto.width == pinched.width
        && photoBytes == Data([7, 8, 9]),
    "传送后图片保留位置、尺寸和原件")
let justFile = try Package.write(library, material: material)
defer { try? FileManager.default.removeItem(at: justFile.deletingLastPathComponent()) }
let alone = try Package.read(justFile, backup: false)
let aloneBytes = try Data(contentsOf: Disk.url(alone.files[0].file))
check(
    alone.files.count == 1 && alone.files[0].id != material.id && alone.books.isEmpty && aloneBytes == data
        && alone.journal.active == nil, "单份资料传送不携带其他笔记和学习记录")
do {
    _ = try Package.read(justFile, backup: true)
    fatalError()
} catch Failure.corrupt { print("✓ 普通接收包不能覆盖备份") }
let boxes = [
    CGRect(x: 45, y: 150, width: 20, height: 28), CGRect(x: 72, y: 151, width: 22, height: 32),
    CGRect(x: 105, y: 220, width: 25, height: 28), CGRect(x: 130, y: 230, width: 242, height: 230),
]
let fixed = Handwriting.align(boxes, paper: sheetSize)
check(
    fixed.count == 2 && fixed[0]!.scale > 1 && fixed[1]!.scale < 1 && fixed[0]!.offset > 0 && fixed[1]!.offset < 0,
    "相邻字轻量对齐、大小收敛，跳过跨行与大图")
let subtle = Handwriting.smooth(.zero, CGPoint(x: 3, y: 1), CGPoint(x: 6, y: 0))
let corner = Handwriting.smooth(.zero, CGPoint(x: 3, y: 0), CGPoint(x: 3, y: 4))
check(subtle.x == 3 && (0.51..<1).contains(subtle.y) && corner == CGPoint(x: 3, y: 0), "修顺小幅抖动并保留转折")

let intakeURL = try Disk.temp("云盘下载 物理·讲义.PDF")
defer { try? FileManager.default.removeItem(at: intakeURL.deletingLastPathComponent()) }
try data.write(to: intakeURL)
let staged = try LocalFiles.stage(intakeURL, progress: { _, _ in })
try FileManager.default.removeItem(at: intakeURL)
var interrupted = library
try LocalFiles.recover(&interrupted)
try LocalFiles.recover(&interrupted)
let afterRestart = try Disk.load()
let fullBytes = try Data(contentsOf: Disk.url(staged.file))
check(
    afterRestart.files.filter { $0.id == staged.id }.count == 1 && fullBytes == data && staged.name == "云盘下载 物理·讲义"
        && staged.file.hasSuffix(".pdf"), "复制后移除来源仍可重启恢复，无重复资料")
try Data().write(to: intakeURL)
do {
    _ = try LocalFiles.stage(intakeURL, progress: { _, _ in })
    fatalError()
} catch Failure.corrupt { print("✓ 空文件明确失败，不写入资料库") }
for size in SheetSize.allCases {
    var p = Paper()
    p.format(size)
    let book = Book(name: "尺寸", pages: [Leaf(paper: p)])
    _ = try Library(books: [book]).validated()
    precondition(abs(Double(p.pdfSize.width) * 25.4 / 72 - size.mm.0) < 0.001)
    precondition(abs(Double(p.pdfSize.height) * 25.4 / 72 - size.mm.1) < 0.001)
}
check(SheetSize.allCases.count == 7, "A3 至 A8、日规 B5 打印尺寸与存储校验")
for style in Stationery.allCases {
    var p = Paper()
    p.style(style)
    let encoded = try JSONEncoder().encode(p)
    let decoded = try JSONDecoder().decode(Paper.self, from: encoded)
    precondition(decoded == p)
}
check(Stationery.allCases.count == 8, "八种学习纸张保存后可读取")
for subject in ExamPlan.subjects {
    let book = try ExamPlan.make(
        ExamPlan.example(subject), title: subject.rawValue, subject: subject, pictures: [:])
    _ = try Library(books: [book]).validated()
    for page in book.pages {
        let list = page.paper.exam!.blocks
        let red = page.paper.exam!.red!
        precondition(page.paper.width > page.paper.height && red.columns == (subject == .chinese ? 3 : 2))
        precondition(
            list.allSatisfy {
                $0.top >= RedSheet.start && $0.top + $0.height <= RedSheet.end + 0.01 && $0.panel < red.columns
            })
        precondition(
            zip(list, list.dropFirst()).allSatisfy {
                $0.panel < $1.panel || ($0.panel == $1.panel && $0.top + $0.height <= $1.top + 0.01)
            })
    }
}
check(ExamPlan.subjects.count == 5, "语数英物化示例不越界、题块不重叠")
let examText = "制作一张A4数学答题卡，第1至8题为单选题，第9至11题为多选题，第12至14题为填空题，第15题留半页，第16题带图，第17至19题各留一页。"
let card = try ExamPlan.make(examText, title: "数学", subject: .math, pictures: [16: photoItem])
let cardItems = card.pages.flatMap { $0.paper.exam!.blocks }
check(
    cardItems.flatMap { Array($0.first...$0.last) } == Array(1...19) && cardItems.last!.height > 900
        && card.pages.flatMap(\.objects).count == 1, "中文题号指令、半页、整页和题图正确分配")
do {
    _ = try ExamPlan.parse("1-8单选，8填空")
    fatalError()
} catch is ExamPlan.Invalid { print("✓ 题号冲突时拒绝生成") }
let fileBook = Book(
    name: "PDF批注", draft: false,
    pages: [Leaf(objects: [Element(kind: .page, reference: material.id, locked: true)])], source: material.id)
let fileLib = Library(books: [fileBook, card], files: [material])
let newPackage = try Package.write(fileLib, book: fileBook)
defer { try? FileManager.default.removeItem(at: newPackage.deletingLastPathComponent()) }
let newCopy = try Package.read(newPackage, backup: false)
check(
    newCopy.books[0].source == newCopy.files[0].id && newCopy.books[0].pages[0].objects[0].locked == true,
    "批注本跨设备保持原件关系，底图不误移动")
let backup13 = try Package.write(fileLib)
defer { try? FileManager.default.removeItem(at: backup13.deletingLastPathComponent()) }
let read13 = try Package.read(backup13, backup: true)
check(
    read13.books[1].examDirections == examText && read13.books[1].pages[0].paper == card.pages[0].paper,
    "备份保留答题卡模板和页面")
let clearDoc = Leaf(title: "数学", star: true, ink: page.ink, objects: fileBook.pages[0].objects + [photoItem])
    .cleared
check(
    clearDoc.ink == nil && clearDoc.star && clearDoc.objects.count == 1 && clearDoc.objects[0].locked == true,
    "清空批注保留 PDF 底页和书签")
let clearQuestion = card.pages.map(\.cleared).flatMap(\.objects)
check(clearQuestion.count == 1 && clearQuestion.first?.questionNumber == 16, "清空答题卡保留题图和原题号")

let legacy = try JSONDecoder().decode(
    ExamPage.self,
    from: Data(
        #"{"heading":"旧数学","number":1,"blocks":[{"kind":"单选","first":1,"last":3,"top":140,"height":67,"picture":false}]}"#
            .utf8))
check(legacy.red == nil && legacy.blocks[0].column == nil && legacy.blocks[0].top == 140, "1.3 已写答题卡保持旧坐标")
let redMath = try ExamPlan.make(ExamPlan.example(.math), title: "数学", subject: .math, pictures: [:])
let allMath = redMath.pages.flatMap { $0.paper.exam!.blocks }
check(
    redMath.pages.count == 2 && allMath.flatMap { Array($0.first...$0.last) } == Array(1...19)
        && abs(redMath.pages.first!.paper.pdfSize.width * 25.4 / 72 - 420) < 0.01
        && allMath.compactMap { ($0.last - $0.first + 1) * ($0.points ?? 0) }.reduce(0, +) == 150,
    "数学 A3 双面共 4 栏，19 题 150 分")
let redChinese = try ExamPlan.pages(ExamPlan.example(.chinese), title: "语文", pictures: [], subject: .chinese)
check(
    redChinese.count == 2 && redChinese.last!.blocks.compactMap(\.essayStart) == [0, 400, 800]
        && redChinese.flatMap(\.blocks).contains { $0.kind.options.count == 8 }, "语文三栏作文 1200 格和断句题")
let redEnglish = try ExamPlan.pages(ExamPlan.example(.english), title: "英语", pictures: [], subject: .english)
check(
    redEnglish.flatMap(\.blocks).contains { $0.kind.options.last == "G" && $0.first == 36 && $0.last == 40 },
    "英语七选五连续涂框")
for subj in ExamPlan.subjects {
    let single = try ExamPlan.make(ExamPlan.example(subj), title: "单栏", subject: subj, pictures: [:], wide: false)
    _ = try Library(books: [single]).validated()
    precondition(single.pages.allSatisfy { $0.paper.exam?.red?.columns == 1 && $0.paper.width < $0.paper.height })
}
check(true, "五科 A4 单栏独立分页")
let photoCard = try ExamPlan.make(
    "1-26单选，27 解答半页，28 方格一页", title: "配图", subject: .math, pictures: [12: photoItem, 28: photoItem])
let pics = photoCard.pages.flatMap(\.objects)
check(
    pics.count == 2
        && pics.allSatisfy { $0.x > 0 && $0.x + $0.width < 420 * Paper.mm && $0.y + $0.height < RedSheet.end },
    "题图按所属栏与题号缩放")
let unnamed = try Disk.temp("无后缀")
try Data("%PDF-1.7\n".utf8).write(to: unnamed)
let noSuffixPDF = try LocalFiles.stage(unnamed, progress: { _, _ in })
check(noSuffixPDF.file.hasSuffix(".pdf"), "通过文件开头识别缺失扩展名的 PDF")
let hundreds = try ExamPlan.pages("1-300单选", title: "测试", pictures: [])
check(hundreds.flatMap(\.blocks).flatMap { Array($0.first...$0.last) } == Array(1...300), "长题段分组换栏无漏题")

let longBook = (0..<1216).map { Leaf(title: String($0), paper: Paper(height: $0 % 3 == 0 ? 540 : 1123)) }
let strip = PageStrip(longBook)
check(
    longBook.indices.allSatisfy { i in
        strip.index(strip.frame(i).minY) == i && strip.index(strip.frame(i).maxY - 0.001) == i
    }, "1216 页混合尺寸连续定位与跨缝")
check(strip.index(-50) == 0 && strip.index(strip.height + 200) == 1215, "上下回弹不越界")
check(
    PageDestination.index(for: "156", count: 1216) == 155
        && PageDestination.index(for: "1217", count: 1216) == nil, "页码直达")
check(
    longBook.indices.allSatisfy { PageDestination.fromRail(CGFloat($0) / 1215, count: 1216) == $0 }, "右侧滑块可到达全部页码")
check(
    SheetSplit.adjust(0.5, translation: 100, width: 1026, first: true) == 0.6
        && SheetSplit.adjust(0.5, translation: 100, width: 1026, first: false) == 0.4, "左右互换后拖动方向")
check(SheetSplit.adjust(0.5, translation: 3000, width: 1000, first: true) == 0.78, "分隔条极限")
let independent = Book(name: "草稿")
let material15 = Material(name: "课本", file: try Disk.put(Data("page".utf8), "pdf"))
let marked = Book(name: "批注", draft: false, source: material15.id, scratchID: independent.id)
var selection = Library(books: [marked, independent], files: [material15])
selection.deleteSelection(file: material15.id)
check(
    selection.files.isEmpty && selection.allFiles.count == 1 && selection.blobs.contains(material15.file),
    "删除资料保留批注依赖")
let selectedCopy = try Package.read(Package.write(selection), backup: true)
check(
    selectedCopy.files.isEmpty && selectedCopy.allFiles.first?.id == material15.id
        && selectedCopy.books.first?.scratchID == independent.id, "备份还原保留附件和关联草稿")
selection.deleteSelection(book: marked.id)
check(selection.blobs.isEmpty && selection.books.first?.id == independent.id, "删除最后一册释放附件，不删除演算草稿")
var separate = Library(books: [marked, independent], files: [material15])
separate.deleteSelection(book: independent.id)
check(separate.books[0].scratchID == nil && separate.files.count == 1, "单删草稿不影响原件")

do {
    // The library has no new required keys. An old scratch pointer is read in place.
    let original = Book(name: "旧草稿", pages: [Leaf(paper: Paper(width: 3000, height: 3000))])
    let other = Book(name: "另一张纸")
    var textbook = Book(name: "物理", draft: false, pages: [Leaf(), Leaf(), Leaf()], scratchID: original.id)
    let old = Library(books: [textbook, original, other])
    let raw = try JSONEncoder().encode(old)
    let decoded = try JSONDecoder().decode(Library.self, from: raw).validated()
    var arrangement = decoded.books[0].layout(in: decoded, defaultLeft: true)
    check(arrangement.first == original.id && !arrangement.open && arrangement.firstOnLeft, "1.5 草稿关联原样沿用")
    arrangement.restore()
    check(arrangement.isShown(.first) && !arrangement.isShown(.second), "轻点恢复同一份草稿")
    arrangement.attach(other.id, to: .second, beside: true)
    check(
        arrangement.both && arrangement.visible(.second, wide: false) && !arrangement.visible(.first, wide: false),
        "横屏两侧，窄屏优先最近一份")
    arrangement.hideAll()
    let collapsed = try JSONDecoder().decode(Workspace.self, from: JSONEncoder().encode(arrangement))
    arrangement = collapsed
    check(!arrangement.open && arrangement.first == original.id && arrangement.second == other.id, "收起并重启不丢链接")
    arrangement.restore()
    check(arrangement.both, "双栏收起后同时恢复")
    arrangement.hide(.second)
    arrangement.hideAll()
    arrangement.restore()
    check(arrangement.firstShown && !arrangement.secondShown, "单独收起的一侧不会擅自弹出")
    arrangement.attach(original.id, to: .second, beside: true)
    check(!arrangement.both && arrangement.first != arrangement.second, "同一份笔迹最多一个写入画布")
    arrangement.reveal(.second, beside: true)
    let before = arrangement
    arrangement.firstOnLeft.toggle()
    check(arrangement.left == before.right && arrangement.first == before.first, "互换只改位置")
    for tablet in [false, true] {
        for dual in [false, true] {
            for left in [false, true] {
                var pair = arrangement
                pair.put(.first, onLeft: left)
                if !dual { pair.hide(.second) }
                for size in [
                    CGSize(width: 320, height: 493), CGSize(width: 430, height: 744),
                    CGSize(width: 520, height: 217), CGSize(width: 720, height: 920),
                    CGSize(width: 820, height: 1100), CGSize(width: 880, height: 604),
                    CGSize(width: 1180, height: 716), CGSize(width: 1366, height: 836),
                ] {
                    for delta: CGFloat in [-3000, -87, 0, 47, 3000] {
                        let geometry = DeskGeometry(size: size, layout: pair, tablet: tablet)
                        for slot in [DeskSlot.first, .second] where pair.visible(slot, wide: geometry.wide) {
                            let moved = geometry.dragged(slot, translation: delta)
                            let g = DeskGeometry(size: size, layout: moved, tablet: tablet)
                            let center = g.frame(.main)
                            let side = g.frame(slot)
                            let measured = g.stacked ? side.height : side.width
                            let gap = g.separator(slot)
                            precondition(center.width > 0 && center.height > 0 && measured > 0)
                            precondition(abs(measured - g.fraction(slot) * g.space) < 0.001)
                            let from = g.stacked ? side.minY : side.minX
                            let till = g.stacked ? side.maxY : side.maxX
                            let start = g.stacked ? center.minY : center.minX
                            let end = g.stacked ? center.maxY : center.maxX
                            precondition(
                                min(end, till) <= max(from, start) + 0.001 && from >= -0.001 && till <= g.axis + 0.001)
                            if g.stacked {
                                precondition(abs(gap.height - g.gap) < 0.001)
                            } else {
                                let cut = slot == moved.left ? center.minX : center.maxX
                                precondition(abs((slot == moved.left ? side.maxX : side.minX) - cut) < 0.001)
                                precondition(abs(gap.midX - cut) < 0.001 && gap.width == 44 && gap.height <= 74)
                            }
                            let sign: CGFloat = slot == moved.left ? 1 : -1
                            precondition((g.fraction(slot) - geometry.fraction(slot)) * delta * sign >= -0.0001)
                            if g.double {
                                precondition(abs(g.fraction(slot.other) - geometry.fraction(slot.other)) < 0.0001)
                            }
                        }
                    }
                }
            }
        }
    }
    check(true, "单双侧拖动极限、互换、分屏、手机上下排列无重叠")
    textbook.remember(arrangement)
    let first = PageAddress(textbook)
    let originalAddress = PageAddress(original)
    let n = PageMemo(text: "左右极限都存在且相等。", join: NoteJoin(textbook.pages[0].paper.size, width: .twice, left: true))
    textbook.pages[0].memo = n
    textbook.pages.swapAt(0, 2)
    let atPage = InkAddress(page: first)
    let atNote = InkAddress(page: first, note: n.id)
    let atDraft = InkAddress(page: originalAddress)
    var test = Library(books: [other, textbook, original])
    check(atNote.resolve(test)?.1 == 2 && atDraft.resolve(test)?.0 == 2, "重排页面后延迟保存仍写到原页")
    let pos = ReadingPoint(page: original.pages[0].id, zoom: 2.8, horizontal: 0.75, top: 0.24)
    test.books[2].readingPoint = pos
    check(pos.usable(for: originalAddress.id) && !pos.usable(for: first.id), "缩放与滚动锚点只适用于原页面")
    let pageInk = Data([1, 2, 3])
    let noteInk = Data([4, 5, 6])
    let draftInk = Data([7, 8, 9])
    try Disk.save(test)
    let stale = try ShelfCheckpoint.prepare(test, changes: [InkUpdate(address: atNote, bytes: Data([0]))])
    let oldInk = stale.value.books[1].pages[2].memo!.ink!
    check(try Disk.load().books[1].pages[2].memo?.ink == nil, "准备中的版本不改变原索引")
    let writes = [
        InkUpdate(address: atPage, bytes: pageInk), InkUpdate(address: atNote, bytes: noteInk),
        InkUpdate(address: atDraft, bytes: draftInk),
    ]
    let latest = try ShelfCheckpoint.prepare(test, changes: writes)
    try latest.publish()
    stale.discard()
    let saved = try Disk.load()
    check(!FileManager.default.fileExists(atPath: Disk.url(oldInk).path) && saved.blobs.count == 3, "旧版本作废不会清除新笔迹")
    check(try Data(contentsOf: Disk.url(saved.books[1].pages[2].ink!)) == pageInk, "教材笔迹独立保存")
    check(try Data(contentsOf: Disk.url(saved.books[1].pages[2].memo!.ink!)) == noteInk, "本页文字和手写同时保存")
    check(try Data(contentsOf: Disk.url(saved.books[2].pages[0].ink!)) == draftInk, "书桌和分栏使用同一本草稿")
    check(saved.books[2].readingPoint == pos && saved.books[1].workspace == arrangement, "重启恢复草稿位置、比例和左右布局")
    let edited = try Package.read(Package.write(saved, book: saved.books[1]), backup: false)
    let copied = edited.books[0]
    let annotation = copied.pages[2].memo!
    check(
        edited.books.count == 1 && copied.workspace == nil && copied.scratchID == nil && edited.blobs.count == 2,
        "发出可编辑教材不附带独立草稿")
    check(
        annotation.id != n.id && annotation.text == n.text && copied.pages[2].id != first.id, "跨设备接收时给页面和笔记分配独立标识")
    check(try Data(contentsOf: Disk.url(annotation.ink!)) == noteInk, "跨设备接收保留笔记笔迹")
    check(annotation.join == n.join && annotation.visibleJoin?.width == .twice, "可编辑分享保留接纸方向、宽度和数据")
    let restored = try Package.read(Package.write(saved), backup: true)
    check(restored.books[1].pages[2].memo?.join == n.join, "整库恢复保留原页接纸")
    check(
        restored.books[1].workspace == arrangement && restored.books[1].pages[2].memo?.id == n.id
            && restored.books[2].readingPoint == pos, "整库备份恢复位置、笔记和原始链接")
    var clearing = saved
    clearing.books[1].pages[2] = clearing.books[1].pages[2].cleared
    check(clearing.books[1].pages[2].memo?.id == n.id && atPage.resolve(clearing) == nil, "清空资料面保留笔记，旧笔迹不能回流")
    var erased = saved
    erased.books[1].pages[2].memo = nil
    check(atNote.resolve(erased) == nil && atPage.resolve(erased) != nil, "单删笔记不影响资料批注")
    erased.deleteSelection(book: other.id)
    check(
        erased.books[0].workspace?.second == nil && erased.books[0].scratchID == original.id
            && erased.books[0].workspace?.firstShown == true, "单删侧栏草稿仍保留另一侧")
    var collision = Library(books: [saved.books[1], Book(name: "复制", pages: saved.books[1].pages)])
    collision = try collision.validated()
    check(
        collision.books[0].pages[2].id != collision.books[1].pages[2].id
            && collision.books[0].pages[2].memo?.id != collision.books[1].pages[2].memo?.id, "修复旧文件中重复的页面和笔记标识")
    let shared = try ShelfCheckpoint.prepare(collision, changes: [InkUpdate(address: atPage, bytes: nil)])
    check(
        shared.retired.isEmpty && shared.value.books[0].pages[2].ink == nil
            && shared.value.books[1].pages[2].ink != nil, "擦除不回收另一页仍在使用的笔迹")
    shared.discard()
}

do {
    check(
        HomeArea.allCases.map(\.rawValue) == [0, 1, 2, 3]
            && HomeArea.allCases.map(\.title) == ["书桌", "资料库", "专注", "统计"], "首页导航与旧入口逐项一致")
    check(
        InterfaceStyle.allCases.map { InterfaceStyle(rawValue: $0.rawValue) } == [.simple, .classic],
        "两套布局都可作为独立设备偏好还原")
    check(
        LayoutRules.useRail(width: 820, height: 1180)
            && LayoutRules.useRail(width: 1180, height: 820)
            && !LayoutRules.useRail(width: 760, height: 380)
            && !LayoutRules.useRail(width: 560, height: 960),
        "iPad 横竖屏侧栏、分屏与手机底栏")
    for width in [320, 375, 402, 500, 600, 780, 820, 1140, 1366] {
        for height in [260, 360, 580, 700, 1024, 1194] {
            let tray = LayoutRules.trayHeight(total: CGFloat(height), width: CGFloat(width))
            let remaining = max(0, CGFloat(height) - (width >= 820 ? 58 : 102) - tray)
            let note = NoteSpace().height(remaining, saved: 0.45, stacked: width < 525)
            precondition(note >= 0 && note <= remaining && tray <= 244 && tray >= 100)
            precondition(remaining > 0 && remaining - note > 0)
        }
    }
    check(NoteSpace().height(0, saved: 0.45, stacked: false) == 0, "窄屏、键盘、批注和本页笔记同时打开仍有文档空间")
    let noteInk = CGRect(x: 60, y: 330, width: 80, height: 22)
    for scale: CGFloat in [0.55, 0.8, 1, 1.75, 2.2] {
        for height: CGFloat in [48, 96, 145, 254, 480] {
            let bottom = max(-3, 670 * scale - height + 3)
            let y = LayoutRules.noteOrigin(ink: noteInk, scale: scale, height: height, last: bottom)
            precondition(
                y >= -3 && y <= bottom && noteInk.minY * scale - y >= 0 && noteInk.minY * scale - y < height)
        }
    }
    check(
        LayoutRules.noteOrigin(ink: .null, scale: 1, height: 200, last: 473) == -3
            && LayoutRules.noteOrigin(ink: noteInk, scale: 1, height: 420, last: 253) == -3
            && LayoutRules.noteOrigin(
                ink: CGRect(x: 7, y: 660, width: 12, height: 9), scale: 1, height: 120, last: 553) == 553,
        "重开本页笔记可见下半页笔迹，空白和顶部笔迹保持原位")
    let narrow = CGSize(width: 402, height: 368)
    let split = DeskGeometry(size: narrow, layout: Workspace(), tablet: false, keepNarrowStack: true)
    check(
        split.stacked && !DeskGeometry(size: narrow, layout: Workspace(), tablet: false).stacked,
        "简约模式展开笔记和命令不会让手机分栏突然转向")
    var tray = EditorTray()
    tray.toggle(.page, on: .first)
    tray.toggle(.layout, on: .first)
    check(tray.category == .layout && tray.target == .first, "页面内只能展开一组操作")
    tray.focusChanged(to: .first)
    precondition(tray.category == .layout)
    tray.focusChanged(to: .second)
    check(tray == EditorTray(), "切换草稿时收起上一栏的操作")
    tray.toggle(.page, on: .first)
    tray.toggle(.page, on: .second)
    precondition(tray.target == .second)
    tray.toggle(.page, on: .second)
    check(tray.category == nil && tray.target == nil, "重复点同一操作会收起，另一张纸可直接接管")
}
do {
    var session = Journal()
    check(session.nextCheck(after: at(1), calendar: calendar) == nil, "未计时不安排五秒轮询")
    session.begin(.chinese, task: "古文", at: at(0))
    let key = StudySchedule(session)
    session.active?.events.append(ActivityLog(when: at(1), name: "写字", kind: .newPage, count: 1))
    check(
        StudySchedule(session) == key && session.nextCheck(after: at(33), calendar: calendar) == at(21600.25),
        "手写活动不推迟六小时提醒，也不反复重设定时器")
    session.nextReminder = at(900)
    check(session.nextCheck(after: at(4), calendar: calendar) == at(900), "按最近一次随机提醒唤醒")
    session.toggle(at(100))
    check(session.nextCheck(after: at(222), calendar: calendar) == nil, "暂停学习后取消提醒检查")
    session.toggle(at(300))
    session.nextReminder = nil
    check(session.nextCheck(after: at(500), calendar: calendar) == at(21800.25), "恢复时排除暂停时间")
    check(
        !session.celebrate(at(21800), calendar: calendar) && session.celebrate(at(21800.25), calendar: calendar)
            && session.nextCheck(after: at(21801), calendar: calendar) == day.end,
        "超过六小时只庆祝一次，并按本地午夜更新")
    session.stop(at(22000), completed: true)
    session.begin(.math, task: "练习", at: at(86380))
    for now in [at(86420), at(86720)] {
        for range in [day, calendar.dateInterval(of: .day, for: now)!] {
            precondition(session.elapsed(in: range, now: now) == session.report(range, now: now).total)
        }
    }
    check(
        session.nextCheck(after: at(86420), calendar: calendar) == at(108000.25),
        "跨夜后按新一天累计，精简统计与完整报告一致")
}

do {
    let big = CGSize(width: 3000, height: 3000)
    let page = CGRect(x: 0, y: 141201.25, width: 800, height: 800)
    var n = 0
    for d: CGFloat in [2, 3] {
        for w: CGFloat in [308, 402, 520, 820, 1180, 1366] {
            for magnification: CGFloat in [1, 1.53, 2.7, 4, 5] {
                let z = w / 800 * magnification
                let target = CGRect(x: 0, y: page.minY * z, width: 800 * z, height: 800 * z)
                var previous: PaperWindow?
                for step in 0...20 {
                    let f = CGFloat(step) / 20
                    let v = CGRect(
                        x: (target.width - w) * f, y: target.minY + max(0, target.height - 680) * f, width: w,
                        height: 680)
                    let frame = PaperWindow(
                        cell: page, paper: big, viewport: v, zoom: z, display: d, previous: previous)!
                    precondition(frame.frame.insetBy(dx: -0.5, dy: -0.5).contains(v.intersection(target)))
                    precondition(frame.frame.width <= v.width + 342 && frame.frame.height <= v.height + 342)
                    let drift = frame.frame.minY - frame.offset.y - (page.minY + 3) * z
                    precondition(abs(drift * d) <= 0.501)
                    let logical = CGRect(
                        x: frame.offset.x / frame.scale, y: frame.offset.y / frame.scale,
                        width: frame.frame.width / frame.scale, height: frame.frame.height / frame.scale)
                    let density = d * frame.scale
                    let grid = PaperTiles(paper: big, visible: logical, density: density, padding: 40)!
                    let rects = grid.regions.values
                    let pixels = rects.reduce(CGFloat.zero) { $0 + $1.width * $1.height * density * density }
                    precondition(pixels <= (frame.frame.width * d + 1617) * (frame.frame.height * d + 1617))
                    let seen = logical.intersection(CGRect(origin: .zero, size: big))
                    let covered = rects.reduce(CGFloat.zero) { total, tile in
                        let r = tile.intersection(seen)
                        return total + (r.isNull ? 0 : r.width * r.height)
                    }
                    precondition(abs(covered - seen.width * seen.height) < 0.001)
                    let line = PaperRuling(density: density)
                    let thickness = line.width(0.75) * density
                    let edge = line.center(123.5) * density - thickness / 2
                    precondition(thickness >= 0.9999 && abs(edge - edge.rounded()) < 0.0001)
                    previous = frame
                    n += 1
                }
            }
        }
    }
    check(n == 1260, "3000 方纸在 1260 个窗口和倍率组合上覆盖完整，笔迹与格线误差不超过半像素")
    check(
        PaperRuling(density: nil).center(32.154) == 32.154 && PaperRuling(density: nil).width(0.75) == 0.75,
        "像素对齐只用于屏幕，不改打印线宽")
    let focus = PaperTiles(
        paper: big, visible: CGRect(x: 1600, y: 1100, width: 400, height: 300), density: 3, padding: 0)!
    check(focus.regions.count <= 9, "局部放大时只绘制附近纸面，不生成超大整页位图")
}
do {
    var note = NoteSpace()
    for h: CGFloat in [10, 133, 240, 400, 620, 819, 1000, 1300] {
        for stacked in [true, false] {
            let normal = note.height(h, saved: 0.44, stacked: stacked)
            note.dragFraction = NoteSpace.changed(start: normal / h, translation: -h * 0.42, available: h)
            let tall = note.height(h, saved: 0.44, stacked: stacked)
            precondition(tall >= normal - 0.01 && tall < h)
            note.full = true
            precondition(note.height(h, saved: 0.44, stacked: stacked) == h)
            note.full = false
            precondition(note.height(h, saved: 0.44, stacked: stacked) == tall)
            note.dragFraction = nil
        }
    }
    check(note.height(1000, saved: 0.74, stacked: false) == 740, "笔记自由调整与全屏还原，不再限制为 314 点")
}

do {
    let old = try JSONDecoder().decode(
        PageMemo.self, from: Data(#"{"id":"5E9F99E9-6557-4DE4-8F2C-594E925E9990","text":"上次的笔记"}"#.utf8))
    check(old.join == nil && old.sheet.paper.width == 560 && old.hasContent, "1.8 的笔记保留原始坐标")
    var cases = 0
    for paper in [
        Paper(), Paper(width: 3000, height: 3000), Paper(width: 1600, height: 800),
        Paper(width: 360, height: 2250),
    ] {
        for left in [false, true] {
            for size in MarginWidth.allCases {
                var page = Leaf(paper: paper, memo: old)
                let drawing = CGRect(x: 10, y: 12, width: 1150, height: 1450)
                page.memo?.join = NoteJoin(paper.size, width: size, left: left, preserving: drawing)
                let strip = PageStrip([Leaf(), page, Leaf()])
                let row = PageSpread(page, top: strip.tops[1])
                let target = row.margin!
                let canvas = page.memo!.sheet.paper.size
                precondition(canvas.width >= drawing.maxX - 0.01 && canvas.height >= drawing.maxY - 0.01)
                precondition(abs(target.width / row.original.width - size.factor) < 0.00001)
                precondition(
                    abs(target.width / (target.height - 6) - canvas.width / canvas.height) < 0.00001)
                precondition(
                    abs(target.height - row.original.height) < 0.00001
                        && abs(target.maxY - strip.tops[2]) < 0.00001)
                precondition(
                    abs((left ? target.maxX - row.original.minX : row.original.maxX - target.minX)) < 0.0001)
                precondition(strip.index(target.midY) == 1 && strip.index(target.maxY + 0.01) == 2)
                for zoom: CGFloat in [0.4, 1, 2, 3.5] {
                    let cell = PaperWindow(
                        cell: target, paper: canvas,
                        viewport: CGRect(x: target.minX * zoom, y: target.minY * zoom, width: 320, height: 450),
                        zoom: zoom, display: 2, previous: nil)!
                    precondition(abs(cell.scale * canvas.height - (target.height - 6) * zoom) < 0.01)
                    for density: CGFloat in [2, 3] {
                        let x = (left ? target.maxX : target.minX) * zoom
                        let v = CGRect(x: x - 90, y: target.minY * zoom, width: 180, height: 340)
                        let a = PaperWindow(cell: row.original, paper: page.paper.size, viewport: v,
                                            zoom: zoom, display: density, previous: nil)!
                        let b = PaperWindow(cell: target, paper: canvas, viewport: v,
                                            zoom: zoom, display: density, previous: nil)!
                        let abut = left ? (b.frame.maxX - a.frame.minX) : (a.frame.maxX - b.frame.minX)
                        precondition(abs(abut) < 0.0001)
                        let seam = left ? a : b
                        precondition(abs(seam.offset.x) < 0.0001)
                    }
                    cases += 1
                }
                page.memo?.join?.folded = true
                precondition(PageSpread(page, top: 0).margin == nil && page.memo?.id == old.id)
                precondition(PageStrip([page]).height == PageStrip([Leaf(paper: paper)]).height)
            }
        }
    }
    check(cases == 96, "左右接纸、半张至两张、旧墨迹完整显示、不同方向及倍率下同高")
    var colors = Palette()
    colors.background = 0xDBE8E8
    let custom = colors
    for tone in PaperTone.allCases {
        colors.tone = tone
        let copy = try JSONDecoder().decode(Palette.self, from: JSONEncoder().encode(colors))
        precondition(copy.presented.selection == tone.tones.accent && copy.presented.glass)
        colors.tone = nil
        precondition(colors.presented == custom)
    }
    check(true, "淡彩切换后恢复自定义色和玻璃偏好")
}

// Finish the earlier extension-less file import in its original shelf.
let pendingImport = try ShelfOpen.recover()
check(pendingImport.value.files.contains { $0.file == noSuffixPDF.file }, "重启后接回无扩展名的资料")

// Simulate a 1.9 installation whose first 2.0 write establishes a new base.
// Test both sides of the publish point; a staged drawing must not become live early.
do {
    let old = try Disk.put(Data([1, 9]), "ink")
    var pages = (0..<128).map { Leaf(title: "第\($0 + 1)页") }
    pages[36].ink = old
    pages[36].memo = PageMemo(text: "旧笔记", join: NoteJoin(pages[36].paper.size))
    let book = Book(name: "续写测试", draft: false, pages: pages, current: 36)
    let before = Library(books: [book], journal: journal)
    try JSONEncoder().encode(before).write(to: Disk.index, options: .atomic)
    let original = try Disk.open()
    check(original.base == nil && original.value.books[0].pages == pages, "原样打开没有新版字段的 1.9 大本子")
    let initial = try ShelfCheckpoint.prepare(before, changes: [], from: original.base)
    try initial.publish()
    let base = initial.base!
    let full = try Data(contentsOf: Disk.index)
    let page = PageAddress(book)
    let key = InkAddress(page: page)
    let note = InkAddress(page: page, note: pages[36].memo!.id)
    let one = try ShelfCheckpoint.prepare(
        before,
        changes: [InkUpdate(address: key, bytes: Data([2])), InkUpdate(address: note, bytes: Data([11]))],
        from: base)
    check(try Disk.load().books[0].pages[36].ink == old && !one.retired.contains(old), "新索引发布前仍能读回之前的笔迹")
    try one.publish()
    var active = one.value
    active.books[0].pages[35].title = "跨页解题"
    active.books[0].pages[36].memo!.join?.left = true
    active.books[0].current = 35
    active.books[0].readingPoint = ReadingPoint(page: pages[35].id, zoom: 1.8, horizontal: 0.42, top: 0.32)
    active.preferences.recentBook = book.id
    active.journal.active?.task = "新任务"
    let stale = try ShelfCheckpoint.prepare(
        active, changes: [InkUpdate(address: key, bytes: Data([7]))], from: base)
    let latest = try ShelfCheckpoint.prepare(
        active, changes: [InkUpdate(address: key, bytes: Data([8]))], from: base)
    try latest.publish()
    stale.discard()
    for file in latest.retired { try FileManager.default.removeItem(at: Disk.url(file)) }
    let snapshot = try Data(contentsOf: base.url)
    let reloaded = try Disk.open()
    let current = reloaded.value.books[0]
    check(try Data(contentsOf: Disk.index) == full && snapshot.count < full.count / 8, "连续修改只替换同一个小索引")
    check(
        current.pages == latest.value.books[0].pages && current.readingPoint == active.books[0].readingPoint
            && current.current == 35 && reloaded.value.journal.history == before.journal.history
            && reloaded.value.journal.active?.task == "新任务"
            && reloaded.value.preferences.recentBook == book.id, "合并多次写入、翻页位置、接纸、计时和最近阅读")
    let ink = current.pages[36].ink!
    let noteInk = current.pages[36].memo!.ink!
    let noteBytes = try Data(contentsOf: Disk.url(noteInk))
    check(try Data(contentsOf: Disk.url(ink)) == Data([8]) && noteBytes == Data([11]), "较晚完成的旧写入未覆盖新版")
    let archive = try Package.write(reloaded.value)
    defer { try? FileManager.default.removeItem(at: archive.deletingLastPathComponent()) }
    let restored = try Package.read(archive, backup: true)
    check(
        try Data(contentsOf: Disk.url(restored.books[0].pages[36].ink!)) == Data([8])
            && restored.books[0].pages[35].title == "跨页解题", "增量保存后完整备份读到最新笔迹和页名")
    try snapshot.prefix(23).write(to: base.url, options: .atomic)
    do {
        _ = try ShelfOpen.recover()
        preconditionFailure("截断的增量记录不能被静默覆盖")
    } catch { check(try Data(contentsOf: Disk.url(ink)) == Data([8]), "损坏时停止恢复和清理，保留原笔迹") }
    try snapshot.write(to: base.url, options: .atomic)
    let ignored = try ShelfCheckpoint.prepare(
        active, changes: [InkUpdate(address: note, bytes: Data([91]))], from: base)
    let orphan = Disk.url(ignored.value.books[0].pages[36].memo!.ink!)
    let afterCrash = try ShelfOpen.recover()
    check(
        afterCrash.value.books[0].pages == current.pages
            && !FileManager.default.fileExists(atPath: orphan.path)
            && FileManager.default.fileExists(atPath: Disk.url(old).path), "模拟写入中断，只清理未发布的临时笔迹")
    var wide = afterCrash.value
    for j in 0..<65 { wide.books[0].pages[j].star = true }
    let compact = try ShelfCheckpoint.prepare(wide, changes: [], from: afterCrash.base)
    check(compact.destination == Disk.index && compact.base?.id != base.id, "累计超过 64 个改页后合并")
    compact.discard()
    var moved = afterCrash.value
    moved.books[0].pages.swapAt(36, 8)
    moved.journal.history.removeAll()
    let second = try ShelfCheckpoint.prepare(
        moved, changes: [InkUpdate(address: note, bytes: Data([92]))], from: afterCrash.base)
    try second.publish()
    // Simulate shutdown between the full rename and removal of an old sidecar.
    try snapshot.write(to: base.url)
    let restarted = try ShelfOpen.recover()
    let changedNote = restarted.value.books[0].pages[8].memo!
    check(
        try Data(contentsOf: Disk.url(changedNote.ink!)) == Data([92])
            && restarted.value.journal.history.isEmpty && restarted.value.books[0].pages[8].ink == ink
            && !FileManager.default.fileExists(atPath: base.url.path), "重排后旧记录失效，迟到的笔迹仍按页面身份写入")
    var noNote = restarted.value
    noNote.books[0].pages[8].memo = nil
    let deletion = try ShelfCheckpoint.prepare(
        noNote, changes: [InkUpdate(address: note, bytes: Data([8]))], from: restarted.base)
    try deletion.publish()
    check(try Disk.load().books[0].pages[8].memo == nil, "删除后不会因旧回调恢复笔记")
    let incomingURL = try Disk.temp("另一本.pdf")
    defer { try? FileManager.default.removeItem(at: incomingURL.deletingLastPathComponent()) }
    try Data("%PDF-1.5\n".utf8).write(to: incomingURL)
    let incoming = try LocalFiles.stage(incomingURL) { _, _ in }
    let combined = try ShelfOpen.recover()
    check(
        combined.value.files.first?.id == incoming.id && combined.value.books[0].pages[8].memo == nil
            && combined.value.books[0].pages[8].ink == ink && combined.base?.id != restarted.base?.id,
        "接回中断的资料导入时先合并所有已保存的页面")
    let restoredCopies = try JSONDecoder().decode(Library.self, from: Data(contentsOf: Disk.index))
    check(restoredCopies.books[0].pages == combined.value.books[0].pages, "完整索引仍兼容原 Library 格式")
}

do {
    let page = Element(kind: .page, width: 794, height: 1123, locked: true)
    let draft = PreviewBudget(pixels: 2300, count: 1, moving: false, density: 0.7)
    let board = PreviewBudget(pixels: 2300, count: 1, moving: false, density: 1.96)
    let swipe = PreviewBudget(pixels: 2300, count: 1, moving: true, density: 1.96)
    check(draft.resolution(page) == 960 && board.resolution(page) == 2300, "按栏宽分配教材预览像素")
    check(swipe.resolution(page) == 768, "快速翻页先请求小预览")
    let zoom = PreviewBudget(pixels: 2300, count: 1, moving: false, density: 20)
    check(zoom.resolution(page) == 1152, "高倍缩放预览限幅，局部细节由图块绘制")
    for n in 1...100 {
        let budget = PreviewBudget(pixels: 1440, count: n, moving: false, density: 1.2)
        precondition(budget.maximum <= 1440 && budget.maximum * budget.maximum * n <= 8_000_000)
    }
    check(true, "检查 100 组低功耗图片解码预算")
}

do {
    check(PageDestination.index(for: "  １５６ ", count: 1216) == 155, "页码接受中文全角数字")
    var cursor = PageScrub(index: 155, count: 1216)
    cursor.move(CGPoint(x: 0, y: 240), travel: 720)
    let coarse = cursor.index
    cursor.move(CGPoint(x: -58, y: 240), travel: 720)
    check(coarse == 560 && cursor.fine && cursor.index == coarse, "从 1216 页快速定位，左移微调不跳页")
    cursor.move(CGPoint(x: -40, y: 222), travel: 720)
    check(cursor.fine && cursor.index == coarse - 1, "微调 18 点只动一页")
    cursor.move(CGPoint(x: -10, y: 222), travel: 720)
    check(!cursor.fine && cursor.index == coarse - 1, "从微调回到快速模式，原页保持")
    cursor.move(CGPoint(x: 0, y: 9999), travel: 720)
    check(cursor.index == 1215 && cursor.fraction == 1, "翻页条底部边界")
    cursor.move(CGPoint(x: 0, y: -9999), travel: 720)
    check(cursor.index == 0 && cursor.fraction == 0, "翻页条顶部边界")
    var trail = PageTrail()
    var primary = Book(name: "题目", pages: (1...39).map { Leaf(title: "第\($0)页") })
    let secondary = Book(name: "草稿")
    for j in 1...24 {
        primary.current = j
        let point = ReadingPoint(page: primary.pages[j].id, zoom: 2.2, horizontal: 0.47, top: 0.38)
        trail.record(PageVisit(primary, at: point))
    }
    trail.record(PageVisit(secondary, at: nil))
    primary.current = 5
    primary.pages.swapAt(24, 27)
    let before = trail.previous(in: primary)!
    check(before.index == 27 && before.visit.position?.top == 0.38 && before.visit.position?.zoom == 2.2,
          "跨页查答案后，恢复重排前那一题及其缩放")
    trail.consume(before.visit, in: primary)
    primary.pages.remove(at:23)
    check(trail.count == 11 && trail.previous(in: primary)?.index == 22 && trail.previous(in: secondary) == nil,
          "返回记录限量，跳过已删页，教材和草稿互不串页")
}

do {
    var pens = PenRack.restore(Data("broken".utf8), color:0x123456, width:4.5)
    check(pens[.pen] == PenSetting(color:0x123456,width:4.5) && pens[.highlight].width == 16,
        "沿用原有钢笔设置，荧光笔独立")
    pens.remember(.gel, color:0x17636F,width:1.5)
    pens.remember(.eraser,color:0,width:25)
    pens.remember(.move,color:0,width:35)
    pens.remember(.highlight,color:0xFABB44,width:27)
    let copy = PenRack.restore(try JSONEncoder().encode(pens),color:0,width:1)
    check(copy == pens && copy.last == .highlight && copy.regular == .gel && copy[.eraser].width == 25
        && copy[.gel].width == 1.5 && copy[.pen].color == 0x123456,
        "笔型来回切换与重启后，各自颜色和粗细保持独立")
    var tray = EditorTray()
    tray.toggleInk(on: .first)
    tray.show(.page, on: .main)
    check(!tray.quickInk && tray.target == .main, "换栏和分页工具不会挤在调色条里")
    tray.toggleInk(on:.main)
    tray.focusChanged(to:.second)
    check(tray == EditorTray(), "换到第二张草稿时收起笔色条")
    var layouts = 0
    for size in 320...1400 {
        for long in [true,false] {
            let plan = ToolLayout(width:CGFloat(size),longCount:long)
            let pager = 135 + (long ? 20 : 0) + (plan.arrows ? (plan.single ? 97 : 88) : 0) + Int(plan.title ? plan.titleWidth : 0)
            let tools = 264 + (plan.marker ? 44 : 0) + (plan.redo ? 44 : 0)
            let doc = (size >= 410 ? 54 : 44) + 88 + (plan.split ? 44 : 0)
            let row = plan.single
                ? pager + tools + doc + 44 + 50 + 9
                : max(pager + doc + 12,tools + 44 + 6) + (size < 380 ? 6 : 16)
            precondition(row <= size, "toolbar \(row) exceeds \(size)")
            layouts += 1
        }
    }
    check(layouts == 2162, "常用按钮在 2162 种宽度与页码组合下的横向预算")
}

do {
    var collection = Library()
    var example = Book(name: "数学AB · 批注", draft: false, subject: .math, source: UUID())
    example.pages[0].paper.school = .fd
    let samples = (0..<10).map { Book(name: "练习\($0)") }
    collection.books = [example, Book(name: "旧笔记", archived: true)] + samples
    collection.preferences.recentBook = example.id
    check(collection.recentBooks.map(\.id) == [example.id], "旧版单个续写入口无需迁移")
    for book in samples { collection.preferences.noteOpening(book.id) }
    collection.preferences.noteOpening(example.id)
    collection.preferences.noteOpening(samples[9].id)
    let loaded = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(collection))
    let choices = BookSelection(loaded, excluding: example.id)
    check(loaded.recentBooks.count == 8 && choices.recent.count == 7 && choices.recent.first?.id == samples[9].id
        && choices.others.count == 3 && Set((choices.recent + choices.others).map(\.id)) == Set(samples.map(\.id)),
        "切换本子按最近排序、去重并过滤当前和旧收藏")
    let searched = BookSelection(loaded, query: " 复旦  数学 ab ")
    check(searched.recent.isEmpty && searched.others.first?.displayTitle == "数学AB"
        && searched.others.count == 1 && BookSelection(loaded, query: "草稿").others.count == 10,
        "书桌按学科、校名、书名和种类跨栏组合查找")
    collection.deleteSelection(book: samples[9].id)
    check(collection.preferences.recentBook == example.id && !(collection.preferences.recentlyOpened ?? []).contains(samples[9].id),
        "删除最近打开的本子退回上一本，清理失效入口")
}

do {
    var volume = Book(name: "长册", draft: false, pages: (1...1216).map { Leaf(title: "第\($0)页") })
    volume.pages[155].objects = [Element(kind: .page, locked: true)]
    volume.pages[156].objects = [Element(kind: .link, value: "函数最值")]
    volume.pages[158].ink = "ink.pk"
    volume.pages[158].memo = PageMemo(text: "导数变号")
    volume.pages[158].star = true
    volume.pages[160].memo = PageMemo(ink: "one.pk")
    check(PageFilter.all.entries(of: volume, query: "１５６").map(\.index) == [155]
        && PageFilter.all.entries(of: volume, query: "0").isEmpty
        && PageFilter.all.entries(of: volume, query: "1217").isEmpty, "目录精确跳转全角页码，不误选 1156")
    check(PageFilter.marked.entries(of: volume, query: "").map(\.index) == [156,158]
        && PageFilter.marked.entries(of: volume, query: "最值").first?.index == 156,
        "目录能查图钉文字，题目底页不算批注")
    check(PageFilter.starred.entries(of: volume, query: "变号").first?.index == 158
        && PageFilter.notes.entries(of: volume, query: "").map(\.index) == [158,160],
        "目录筛选书签、文字与手写页笔记")
}

do {
    let oldPage = CGSize(width: 760, height: 1100)
    var join = NoteJoin(oldPage, width: .half, left: true, preserving: CGRect(x: 10, y: 10, width: 470, height: 800))
    join.folded = true
    let next = CGSize(width: 1090, height: 810)
    let fitted = join.fitted(to: next)
    check(fitted.folded && fitted.left && fitted.width == .half && fitted.sheetSize.width >= join.sheetSize.width
        && fitted.sheetSize.height >= join.sheetSize.height && fitted.fitted(to: next) == fitted,
        "调纸或重开接纸保留坐标、左右与折叠状态，同尺寸重复操作不放大")
    check(abs(fitted.sheetSize.width / fitted.sheetSize.height - 0.5 * next.width / next.height) < 0.00001,
        "接纸随内容页的宽高比变化，书写区域不被截去")
    let file = UUID()
    let live = Book(name: "批注", source: file)
    let shelf = Library(books: [Book(name: "旧本", archived: true, source: file), live, Book(name: "批注2", source: file)])
    check(shelf.annotationsByFile[file]?.id == live.id && shelf.annotationsByFile.count == 1, "资料架与打开批注选择同一本，忽略旧收藏和重复来源")
}

do {
    let book = Book(name: "导数/练习 · 批注", draft: false, pages: (1...20).map { Leaf(title: "页\($0)") }, current: 9, source: UUID())
    var order = OutputRange(book)
    check(order.indices(in: book) == 9...9 && !order.includeNotes, "长册默认只导当前页，个人笔记须明确选入")
    order.scope = .span
    order.first = " ９"
    order.last = "１０ "
    check(order.indices(in: book) == 8...9, "可打印跨页题目，起止页包含两端")
    order.last = "8"
    check(order.indices(in: book) == nil, "拒绝倒序范围")
    order.last = "21"
    check(order.indices(in: book) == nil, "拒绝超出末尾的导出页码")
    order.scope = .all
    check(order.indices(in: book) == 0...19, "整本导出含第一页与最后一页")
    var page = book.pages[9]
    page.paper.printWidth = 570
    page.paper.printHeight = 808
    var valid = true
    for size in MarginWidth.allCases {
        for left in [true,false] {
            var join = NoteJoin(page.paper.size, width: size, left: left)
            join.folded = true
            page.memo = PageMemo(text: "折叠笔记", ink: "note.pk", join: join)
            let sheet = PrintedSheet(page, includeNotes: true)
            let width = CGFloat(570) * size.factor
            if sheet.page.size != page.paper.pdfSize || sheet.margin?.width != width
                || sheet.page.minX != (left ? width : 0) || sheet.margin?.minX != (left ? 0 : 570)
                || sheet.bounds != CGRect(x: 0, y: 0, width: width + 570, height: 808)
                || sheet.note?.ink != "note.pk" || sheet.text != "折叠笔记" { valid = false }
        }
    }
    check(valid, "左右半张、一张和两张附纸均沿原边拼接，含收起笔记，不改正文物理尺寸")
    let clean = PrintedSheet(page, includeNotes: false)
    check(clean.note == nil && clean.text == nil && clean.bounds.size == page.paper.pdfSize, "关闭笔记后 PDF 只剩原纸与正文批注")
    page.memo = PageMemo(text: "复习")
    let typed = PrintedSheet(page, includeNotes: true)
    check(typed.margin == nil && typed.text == "复习", "纯文字笔记另起页，避免插入空白页边")
    let old = PrintedSheet(Leaf(memo: PageMemo(ink: "old.pk")), includeNotes: true)
    check(old.note?.paper.pattern == .ruled && old.note?.ink == "old.pk", "旧版下方手写笔记沿用原规格和坐标")
    let spec = PDFPlan(indices: 8...9, includeNotes: true)
    check(spec.filename(book) == "导数-练习 · 第9-10页 · 含笔记.pdf", "导出文件名含范围与笔记标识，过滤路径分隔符")
    let rect = CGRect(x: 0,y: 0,width: 3000,height: 3000)
    let jobs = InkPatch.patches(page: rect.size, ink: rect)
    let area = jobs.reduce(CGFloat.zero) { $0 + $1.core.width * $1.core.height }
    check(abs(area - rect.width * rect.height) < 0.001 && jobs.count == 25
        && jobs.allSatisfy { patch in
            let frame = patch.raster, core = patch.core
            return frame.minX < core.minX && frame.maxX > core.maxX && frame.minY < core.minY && frame.maxY > core.maxY
                && frame.width * patch.scale <= 1284.01 && frame.height * patch.scale <= 1284.01
        },
        "3000 方纸导出分块带出血，覆盖全纸且每次栅格化不超过 1284 像素")
    let small = InkPatch.patches(page: rect.size, ink: CGRect(x: 10, y: 30, width: 26, height: 30))
    check(small.count == 1 && small[0].core.width < 40 && InkPatch.patches(page: rect.size, ink: .null).isEmpty,
        "局部笔迹裁边，空白纸不分配笔迹图")
}

do {
    let fm = FileManager.default
    let dest = try Disk.temp("题目.pdf")
    let other = dest.deletingLastPathComponent().appendingPathComponent("保留.pdf")
    let sample = Data([10, 13, 30])
    try sample.write(to: dest)
    try sample.write(to: other)
    let original = Disk.url(try Disk.put(sample, "pdf"))
    Disk.cleanupTemporary([dest, original])
    check(!fm.fileExists(atPath: dest.path) && fm.fileExists(atPath: original.path)
        && fm.fileExists(atPath: other.path), "分享结束仅释放临时副本，保留资料原件和同目录的其他文件")
    Disk.cleanupTemporary([other])
    check(!fm.fileExists(atPath: dest.deletingLastPathComponent().path), "分享取消或完成后回收空的临时工作目录")
    try fm.removeItem(at: original)
}

// In-PDF lookup is deliberately separate from notebook metadata filtering.
do {
    let novel = "题 　一 \n 函数 的单调\n区间为"
    let match = TextExcerpt(text: novel, term: " 单 调区间 ")
    check(match?.word == "单调区间" && match?.before == "题一函数的" && match?.after == "为",
        "正文搜索跨中文换行和排版空格，保留题目上下文")
    check(TextExcerpt(text: "The   Air\n  Pressure at ８ km", term: "AIR Pressure")?.word == "Air Pressure"
        && TextExcerpt(text: "题８与题９", term: "8")?.word == "８",
        "英文保留词边界，忽略大小写和全角差异")
    check(TextExcerpt(text: String(repeating: "甲", count: 300) + "🐱" + String(repeating: "乙", count: 300), term:"🐱")?.before.count == 19
        && TextExcerpt(text:"开头",term:"尾") == nil && TextExcerpt(text:"", term:" ") == nil,
        "正文截取限制长度且不拆开表情，空输入和不匹配时没有假结果")
    let id = UUID()
    let x = Element(kind:.page, reference:id, page: 55, locked:true)
    let foreign = Element(kind:.page,reference:UUID(),page:55,locked:true)
    let embedded = Element(kind:.page,reference:id,page:2,locked:false)
    let note = Leaf(paper:Paper(), objects:[x])
    var sample = Book(name:"混排",draft:false,pages:[
        Leaf(paper:Paper()), note, Leaf(paper:Paper(),objects:[foreign,embedded]), Leaf(paper:Paper(),objects:[x])
    ],source:id)
    let targets = TextLocation.locations(in:sample)
    check(targets.map(\.source) == [55,55] && targets.map(\.id) == [1,3], "正文查找只对应原资料底页，排除插图与空白页")
    sample.pages.swapAt(0,1)
    check(targets[0].target?.resolve(in:sample) == 0, "搜索结果按页面身份跳转，换序后仍回到正确页")
    sample.pages.removeFirst()
    check(targets[0].target?.resolve(in:sample) == nil, "查找时原页被删，不误跳到后一页")
}

do {
    let name = "AAAAAB+.Test-CN"
    let table = Data("""
        /CMapType 2 def
        2 beginbfrange
        <21><21><4ece>
        <22><22><7531>
        endbfrange
        """.utf8)
    let original = QuartzFont(name:name, glyphs:[33:11,34:22], unicode:table)!
    let exported = QuartzFont(name:"AAAAAC+.Test-CN", glyphs:[33:22,34:11], unicode:table)!
    let fixed = exported.correction(from:original)!
    let parsed = QuartzFont(name:name,glyphs:exported.glyphs,unicode:fixed)!
    check(parsed.values[33] == "7531" && parsed.values[34] == "4ECE", "按源字形恢复重排后教材的中文复制顺序")
    let other = QuartzFont(name:"AAAAAB+.Other",glyphs:[33:22,34:11],unicode:table)!
    let incomplete = QuartzFont(name:name,glyphs:[33:22,34:55],unicode:table)!
    check(original.correction(from:original) == nil && parsed.correction(from:original) == nil
        && other.correction(from:original) == nil && incomplete.correction(from:original) == nil,
        "原有文字正确、字体不同或缺少字形证据时保留默认输出")
    check(QuartzFont(name:name,glyphs:[33:3],unicode:Data("/CMapType 2 def\n1 beginbfchar\n<21><oops>\nendbfchar\n".utf8)) == nil, "不使用损坏的字符映射")
    var withPunctuation = QuartzFont(name:name,glyphs:[33:11,34:22,35:33],unicode:table)!
    let reshuffled = QuartzFont(name:name,glyphs:[33:22,34:33,35:11],unicode:table)!
    check(reshuffled.correction(from:withPunctuation) == nil, "不猜测缺失的中文标点")
    withPunctuation.supplement(code:35,text:0xFF0C)
    let punctuation = reshuffled.correction(from:withPunctuation)!
    let result = QuartzFont(name:name,glyphs:reshuffled.glyphs,unicode:punctuation)!
    check(result.values == [33:"7531",34:"FF0C",35:"4ECE"], "按单字 ActualText 补足标点并重排正文")
    withPunctuation.supplement(code:35,text:0xFF1F)
    check(reshuffled.correction(from:withPunctuation) == nil, "冲突的标点来源不写入导出文件")
    let codes = Dictionary(uniqueKeysWithValues: (0...255).map { ($0,"4E00") })
    let all = QuartzFont(name:name,glyphs:[0:22],unicode:QuartzFont.cmap(codes))
    check(all?.values == codes, "完整 256 字符映射按 PDF 规范分组")
    var data = Data("%PDF-1.4\n".utf8)
    var xref = "xref\n0 4\n0000000000 65535 f \n"
    for obj in ["1 0 obj\n<< /Type /Catalog >>\nendobj\n",
        "2 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /\(name)\n/ToUnicode 3 0 R >>\nendobj\n",
        "3 0 obj\n<< /Length 1 >>\nstream\nX\nendstream\nendobj\n"] {
        xref += String(format: "%010lld 00000 n \n", Int64(data.count))
        data.append(Data(obj.utf8))
    }
    let start = data.count
    xref += "trailer\n<< /Size 4 /Root 1 0 R >>\nstartxref\n\(start)\n%%EOF\n"
    data.append(Data(xref.utf8))
    let change = try QuartzTextUpdate.appendix(for:data,corrections:[name:fixed])!
    check(change.starts(with:Data("3 0 obj".utf8)) && String(decoding:change,as:UTF8.self).contains("/Prev \(start)"),
        "仅追加新导出 PDF 的文字表，原字形和页面内容不变")
    let again = try QuartzTextUpdate.appendix(for:data+change,corrections:[name:fixed])
    let wrong = try QuartzTextUpdate.appendix(for:data,corrections:["unknown":fixed])
    let cut = try QuartzTextUpdate.appendix(for:data.dropLast(50),corrections:[name:fixed])
    check(again == nil && wrong == nil && cut == nil, "未知、截断和已更新的文件都不二次追加")
}

do {
    let end = CGPoint(x: 2400, y: 2200)
    check(PaperPan.speed(99) == 6 && PaperPan.speed(0) == 0.5 && PaperPan.speed(.nan) == 1, "拖纸倍率安全范围")
    check(PaperPan.initial == 6 && PaperPan.label(6) == "6×", "新设备提供六倍拖纸")
    var pan = PaperPan(rate: 6, offset: .zero, translation: CGPoint(x: 4, y: 4))
    check(pan.move(CGPoint(x: -96, y: -46), lower: .zero, upper: end) == CGPoint(x: 600, y: 300), "6 倍拖纸，扣除起手位置")
    check(pan.move(CGPoint(x: -96, y: -46), lower: .zero, upper: end) == CGPoint(x: 600, y: 300), "相同事件不累积")
    check(pan.move(CGPoint(x: -700, y: -720), lower: .zero, upper: end) == end, "大纸边缘限位")
    check(pan.move(CGPoint(x: -699, y: -718), lower: .zero, upper: end) == CGPoint(x: 2394, y: 2188), "触边回拉无空程")
    var compatible = true
    for speed in stride(from: 0.5, through: 6.0, by: 0.25) {
        var test = PaperPan(rate: speed, offset: .zero)
        for i in 1...200 {
            let point = test.move(CGPoint(x: -i, y: -i), lower: .zero, upper: end)
            compatible = compatible && point.x == CGFloat(i) * CGFloat(speed) && point.x == point.y
        }
    }
    check(compatible, "23 档拖纸，保留旧版四分之一倍步进")
    var tiny = PaperPan(rate: 6, offset: .zero)
    check(tiny.move(CGPoint(x: 40, y: 50), lower: CGPoint(x: -8, y: -3), upper: CGPoint(x: -90, y: -20))
        == CGPoint(x: -8, y: -3), "纸面小于窗口时保留居中留白")
}

do {
    let suite = "test.speed." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    let destination = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    defer {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: destination)
    }
    check(PanPreference.restore(defaults, at: destination) == 6, "无本机速度配置时采用 6 倍")
    defaults.set(3.25, forKey: "paper.speed")
    check(PanPreference.restore(defaults, at: destination) == 3.25, "读取 2.0 旧键并建立本机副本")
    defaults.removeObject(forKey: PaperPan.key)
    check(PanPreference.restore(defaults, at: destination) == 3.25 && PanPreference.read(defaults) == 3.25, "偏好丢失后恢复原速度")
    try PanPreference.mirror(6, at: destination)
    defaults.set(2.75, forKey: "paper.speed")
    check(PanPreference.restore(defaults, at: destination) == 2.75, "当前偏好优先于过时副本")
    defaults.removeObject(forKey: PaperPan.key)
    try Data("nan".utf8).write(to: destination)
    check(PanPreference.restore(defaults, at: destination) == 6 && PanPreference.read(defaults) == nil, "忽略损坏的本机副本")
}

do {
    var palette = Palette()
    check(!palette.usesDarkLabel && PaperTone.allCases.allSatisfy { tone in
        var choice = Palette()
        choice.tone = tone
        return !choice.presented.usesDarkLabel
    }, "新建按钮在黑白和三种淡彩主题下用浅色标签")
    var minimum = 21.0
    for r in stride(from: 0, through: 255, by: 15) {
        for g in stride(from: 0, through: 255, by: 15) {
            for b in stride(from: 0, through: 255, by: 15) {
                palette.selection = r << 16 | g << 8 | b
                let l = Palette.luminance(palette.selection)
                let ratio = palette.usesDarkLabel ? (l + 0.05) / 0.05 : 1.05 / (l + 0.05)
                minimum = min(minimum, ratio)
            }
        }
    }
    check(minimum >= 4.5, "5,832 个自定义实色均选择至少 4.5 比 1 对比度的文字")
}

do {
    let rail = RailTrack(length: 240, count: 4)
    check([-40, 0, 59, 60, 119, 120, 179, 180, 300].map(rail.choice)
        == [0, 0, 0, 1, 1, 2, 2, 3, 3], "导航拖动以四个实际热区为准")
    var tray = EditorTray()
    tray.show(.page, on: .main)
    tray.expanded = true
    tray.show(.writing, on: .first)
    check(!tray.expanded && tray.category == .writing && tray.target == .first, "工具切换时只显示新栏常用项")
    tray.toggleInk(on: .first)
    tray.expanded = true
    check(!tray.expanded && tray.quickInk && tray.category == nil, "笔色和工具面板互斥")
    let desk = Workspace(first: UUID(), second: UUID(), firstShown: true, secondShown: true)
    let g = DeskGeometry(size: CGSize(width: 1100, height: 788), layout: desk, tablet: true)
    check(g.bindingEdge(.main) == .both && g.bindingEdge(.first) == .left && g.bindingEdge(.second) == .right,
          "三栏正文占满中间，两侧草稿向各自接缝对齐")
    var pair = Workspace(first: UUID(), firstShown: true)
    for left in [false, true] {
        pair.firstOnLeft = left
        let panes = DeskGeometry(size: CGSize(width: 1100, height: 788), layout: pair, tablet: true)
        check(panes.bindingEdge(.main) == (left ? .left : .right) &&
              panes.bindingEdge(.first) == (left ? .right : .left), "教材和草稿向内对齐，左草稿 \(left)")
    }
    let phone = DeskGeometry(size: CGSize(width: 385, height: 800), layout: desk, tablet: false)
    check(phone.bindingEdge(.first) == .free, "上下分栏不改变原有横向手势")
    for viewport in stride(from: CGFloat(190), through: 1500, by: 7) {
        for scale in [CGFloat(0.72), 0.8, 0.99, 1, 1.5, 5] {
            for edge: BindingEdge in [.free, .left, .right] {
                let paper = viewport * scale
                let x = edge.restingX(viewport: viewport, paper: paper, proposed: 12)
                let room = edge.room(viewport: viewport, paper: paper, margin: 0)
                if edge == .free { precondition(x == 12); continue }
                precondition(x >= -room && x <= paper - viewport + room)
                if scale <= 1 {
                    precondition(x == (edge == .left ? 0 : paper - viewport))
                    precondition(room >= viewport - paper)
                }
            }
        }
    }
    check(true, "缩小、放大和拖动分隔线后保留两边平移空间")
}

do {
    check(!LayoutRules.quickTools(width: 759) && LayoutRules.quickTools(width: 760),
          "窄屏显示完整工具面板，宽屏默认只显示一排")
    var state = Workspace(first: UUID(), firstShown: true)
    state.singleFraction = 0.5
    for (width, height) in [(1194,834), (390,844)] {
        for left in [false, true] {
            state.firstOnLeft = left
            let g = DeskGeometry(size: CGSize(width: width, height: height), layout: state, tablet: width > 500)
            let center = g.resize(.first, translation: 5, final: true)
            check(center.singleFraction == 0.5 && g.resize(.first, translation: .nan, final: true) == state,
                  "中线轻吸附，数值异常时保持原位置")
            let final = g.resize(.first, translation: 51.75, final: true)
            check(final == g.dragged(.first, translation: 51.75) && state.singleFraction == 0.5,
                  "松手精确落点，预览不改书桌布局")
            var last: Workspace?
            var updates = 0
            for i in 0...400 {
                let value = g.resize(.first, translation: CGFloat(i) / 4, final: false)
                if value != last { updates += 1 }
                last = value
            }
            check(updates <= 51, "连续 401 次细小移动最多产生 51 个分栏预览位置")
        }
    }
    state.second = UUID()
    state.secondShown = true
    state.resetWidths(dual: true)
    let triple = DeskGeometry(size: CGSize(width: 1180, height: 820), layout: state, tablet: true)
    let near = triple.resize(.first, translation: -4, final: true)
    check(abs(near.firstFraction - 1/3.0) < 1e-6 && abs(near.secondFraction - 1/3.0) < 1e-6,
          "三栏吸附到三等分，保持对侧草稿不变")
}

do {
    let dock = CGPoint(x: 0.5, y: 0.96)
    for width in 320...1600 {
        for header in [false, true] {
            let layout = FloatingLayout(size: CGSize(width: width, height: 410), header: header)
            precondition(layout.canFloat && layout.extent <= CGFloat(width))
            let paired = FloatingLayout(size: layout.size, header: header, includeDraft: true)
            precondition(paired.extent <= CGFloat(width) && paired.draftZoom == (width >= 640))
            for offset in [-2000, -35, 0, 10, 2000] {
                let shift = CGSize(width: offset, height: offset)
                let end = layout.moved(dock, by: shift)
                let center = layout.position(dock, drag: shift)
                precondition(center == layout.position(end))
                precondition(center.x >= layout.extent / 2 && center.x <= CGFloat(width) - layout.extent / 2)
                precondition(center.y >= (header ? 75 : 35) && center.y <= 373)
            }
        }
    }
    check(!FloatingLayout(size: CGSize(width: 319, height: 740), header: false).canFloat &&
          !FloatingLayout(size: CGSize(width: 1024, height: 110), header: true).canFloat,
          "悬浮工具栏在不同窗口内停靠且避开标题，极小窗口退回固定")
    var burst = WritingBurst()
    check(!burst.finish(at: 0) && !burst.finish(at: 0.1) && !burst.finish(at: 0.4) &&
          !burst.finish(at: 3) && !burst.finish(at: 4) && !burst.finish(at: 5) && burst.finish(at: 6),
          "短写和长停顿不触发，连续四笔才允许沉浸")
    burst.reset(until: 21)
    burst.reset()
    check(!(7...23).contains(where: { burst.finish(at: Double($0)) }) && burst.finish(at: 24),
          "手动返回后保留十五秒，不把期间的笔画计入下一次")
    var previous = Palette()
    previous.symbols = 0x953488
    var palette = try! JSONDecoder().decode(Palette.self, from: JSONEncoder().encode(previous))
    precondition(!palette.isMoon)
    palette.paletteIndex = 1
    precondition(palette.isMoon && palette.presented.symbols != previous.symbols)
    palette.paletteIndex = 0
    check(previous == palette, "旧版外观仍可读，月白切回原有自选色")
    var saved = SavedPen.defaults
    saved[0] = SavedPen(mode: .pencil, color: 0xAB5512, width: 4)
    check(SavedPen.load(try! JSONEncoder().encode(saved)) == saved && SavedPen.load(Data()) == SavedPen.defaults,
          "三支常用笔保存笔型颜色粗细，遇到损坏数据恢复默认")
    saved[0] = SavedPen(mode: .eraser, color: 0, width: 2)
    check(SavedPen.load(try! JSONEncoder().encode(saved)) == SavedPen.defaults, "拒绝将橡皮擦作为画笔载入")
    for left in [true, false] {
        var w = Workspace(first: UUID(), firstShown: true)
        w.firstOnLeft = left
        w.singleFraction = 0.5
        let split = DeskGeometry(size: CGSize(width: 1180, height: 820), layout: w, tablet: true)
        for ratio in [0.3, 0.7] {
            let shift = ((ratio - 0.5) * Double(split.space) + 5) * (left ? 1 : -1)
            let result = split.resize(.first, translation: shift, final: true)
            check(abs(result.singleFraction - ratio) < 0.00001, "两栏轻吸附到三七分，左右方向均可")
        }
    }
}

@MainActor func checkImmersionPause() async throws {
    let pace = ImmersionPace()
    var entries = 0
    for _ in 0..<4 { pace.ended { entries += 1 } }
    try await Task.sleep(for: .milliseconds(100))
    pace.cancel()
    try await Task.sleep(for: .milliseconds(1350))
    check(entries == 0, "抬笔后重新落笔会取消等待中的沉浸")
    pace.ended { entries += 1 }
    try await Task.sleep(for: .milliseconds(1500))
    check(entries == 1, "连续书写结束并停笔后只进入一次沉浸")
    pace.reset(pause: true)
    for _ in 0..<4 { pace.ended { entries += 1 } }
    try await Task.sleep(for: .milliseconds(1350))
    check(entries == 1, "手动展开后不被下一组笔画立即收起")
}
try await checkImmersionPause()

do {
    let landscape = CGSize(width: 1180, height: 820)
    check(DockLocation.automatic.vertical(landscape) && DockLocation.left.vertical(landscape)
        && !DockLocation.bottom.vertical(landscape), "平板可切换底部和竖向导航")
    check(!DockLocation.left.vertical(CGSize(width: 375, height: 720)), "窄窗口导航不遮挡书桌")
    for count in [2, 12, 334, 1216] {
        var left = PageScrub(index: 0, count: count)
        var right = left
        for pt in [CGPoint(x:0,y:128), CGPoint(x:72,y:186), CGPoint(x:80,y:168),
                   CGPoint(x:1,y:720), CGPoint(x:0,y:0)] {
            left.move(pt, travel: 720, leading: true)
            right.move(CGPoint(x:-pt.x,y:pt.y), travel: 720)
            precondition(left == right)
        }
        precondition(left.index == 0)
    }
    check(true, "两侧翻页条镜像拖动、微调和返回首页一致")
    var saved = Palette()
    saved.tone = .pine
    saved.moonlight = true
    saved.glass = false
    let mono = saved.interfaceColors
    check(!mono.glass && mono.tone == nil && !mono.isMoon && mono.selection == Palette().selection
        && saved.tone == .pine && saved.isMoon, "旧主题不再着色，保留玻璃开关和原始存档")
}

do {
    let desktop = [1180, 1194, 1366, 1440, 1600].map { CGFloat($0) }
    check(desktop.allSatisfy { (0.2...0.25).contains(SettingsMetrics.width(for: $0) / $0) } &&
          SettingsMetrics.width(for: 390) == 390, "横屏设置侧栏占五分之一到四分之一，手机全宽")
    let commands = [146, 126, 106, 106, 126].map { CGSize(width: $0, height: 44) }
    let full = CommandPlan(sizes: commands, available: 980)
    let compact = CommandPlan(sizes: commands, available: 540)
    check(full.size.height == 44 && compact.size.height == 88 &&
          compact.frames.filter { $0.minY == 44 }.count >= 2, "五项页面工具有空间时排一行，换行时末行不落单")
    for width in stride(from: 260, through: 1100, by: 4) {
        for scale: CGFloat in [1, 1.4, 2] {
            let targets = commands.map { CGSize(width: $0.width * scale, height: 36 * scale) }
            let plan = CommandPlan(sizes: targets, available: CGFloat(width))
            precondition(plan.frames.count == targets.count)
            for (i, rect) in plan.frames.enumerated() {
                precondition(rect.minX >= -0.001 && rect.maxX <= CGFloat(width) + 0.001 && rect.height >= 44)
                precondition(plan.frames.prefix(i).allSatisfy { $0.intersection(rect).isEmpty })
            }
        }
    }
    check(true, "633 组字号与工具栏宽度组合中，命令热区不交叠、不越界")
}
