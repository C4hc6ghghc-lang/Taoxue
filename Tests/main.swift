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
