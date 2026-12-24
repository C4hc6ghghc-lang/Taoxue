import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

enum SheetSize: String, CaseIterable {
    case a3 = "A3"
    case a4 = "A4"
    case a5 = "A5"
    case a6 = "A6"
    case a7 = "A7"
    case a8 = "A8"
    case b5 = "B5"
    var mm: (Double, Double) {
        switch self {
        case .a3: (297, 420)
        case .a4: (210, 297)
        case .a5: (148, 210)
        case .a6: (105, 148)
        case .a7: (74, 105)
        case .a8: (52, 74)
        case .b5: (182, 257)
        }
    }
    var label: String { rawValue + "   " + String(Int(mm.0)) + " × " + String(Int(mm.1)) + " mm" }
}
enum Stationery: String, CaseIterable {
    case study = "点线横罫"
    case broad = "7 mm 横线"
    case fine = "6 mm 横线"
    case graph = "5 mm 方格"
    case mark = "浅蓝十字"
    case notes = "康奈尔"
    case cream = "米白空白"
    case writing = "英语四线格"
}
extension Paper {
    static let mm = 96.0 / 25.4
    var pdfSize: CGSize {
        if let w = printWidth, let h = printHeight, w > 0, h > 0, w <= 20000, h <= 20000 {
            return CGSize(width: w, height: h)
        }
        return size
    }
    var format: SheetSize? {
        SheetSize.allCases.first {
            abs(min(width, height) - $0.mm.0 * Self.mm) < 0.1 && abs(max(width, height) - $0.mm.1 * Self.mm) < 0.1
        }
    }
    mutating func format(_ format: SheetSize) {
        let landscape = width > height
        let (w, h) = format.mm
        width = (landscape ? h : w) * Self.mm
        height = (landscape ? w : h) * Self.mm
        printWidth = width * 0.75
        printHeight = height * 0.75
    }
    mutating func style(_ style: Stationery) {
        margin = 9
        base = 0xFFFDF7
        line = school?.color ?? 0x6392B1
        opacity = 0.48
        step = 7 * Self.mm
        switch style {
        case .study: pattern = .ruledDots
        case .broad: pattern = .ruled
        case .fine:
            pattern = .ruled
            step = 6 * Self.mm
        case .graph:
            pattern = .grid
            step = 5 * Self.mm
            opacity = 0.32
        case .mark:
            pattern = .cross
            step = 5 * Self.mm
        case .notes: pattern = .cornell
        case .cream:
            pattern = .blank
            base = 0xFBF4E2
        case .writing:
            pattern = .english
            step = 4 * Self.mm
        }
    }
    var plainContinuation: Paper {
        var result = self
        result.exam = nil
        return result
    }
}

enum ResponseKind: String, Codable, CaseIterable {
    case single = "单选"
    case multi = "多选"
    case seven = "七选五"
    case breakText = "断句"
    case judge = "判断"
    case fill = "填空"
    case open = "解答"
    case essay = "作文"
    case english = "英语作文"
    case axes = "坐标系"
    case grid = "方格"
    case triangle = "三角形"
    var options: [String] {
        switch self {
        case .single, .multi: ["A", "B", "C", "D"]
        case .seven: ["A", "B", "C", "D", "E", "F", "G"]
        case .breakText: ["A", "B", "C", "D", "E", "F", "G", "H"]
        case .judge: ["对", "错"]
        default: []
        }
    }
}
struct ExamBlock: Codable, Equatable {
    var kind: ResponseKind
    var first: Int
    var last: Int
    var points: Int?
    var top: Double
    var height: Double
    var picture = false
    var column: Int?
    var essayStart: Int?
    var panel: Int { column ?? 0 }
    var choice: Bool { !kind.options.isEmpty }
    var rows: Int { min(5, max(1, Int(ceil(Double(last - first + 1) / Double(kind.options.count > 4 ? 2 : 4))))) }
}
struct ExamPage: Codable, Equatable {
    var heading: String
    var number: Int
    var blocks: [ExamBlock] = []
    // Nil means the original 1.3 renderer, with all ink coordinates unchanged.
    var red: RedSheet?
}
struct ExamPlan {
    struct Rule {
        var from: Int
        var to: Int
        var kind: ResponseKind
        var share: Double
        var score: Int?
        var picture: Bool
    }
    struct Invalid: LocalizedError {
        var line: String
        var errorDescription: String? { "请检查「" + line + "」。每段写明题号、题型，题号不能重复，范围为 1 至 300。" }
    }
    static let subjects: [Subject] = [.chinese, .math, .english, .physics, .chemistry]
    static func example(_ s: Subject) -> String {
        switch s {
        case .chinese: "1-3 单选，6-7 单选，10 断句，11-12 单选，15 单选，4-5 解答，8-9 解答，13-14 解答，16-17 解答，18-22 解答，23 作文一页"
        case .english: "21-35 单选，36-40 七选五，41-55 单选，56-65 填空，66 英语作文一页 15分，67 英语作文一页 25分"
        case .physics: "1-8 单选 3分，9-12 多选 4分，13-14 实验，15 计算半页，16 计算一页，17 计算一页"
        case .chemistry: "1-10 单选 2分，11-15 多选 4分，16 实验，17-18 解答半页，19-20 解答一页"
        default: "1-8 单选 5分，9-11 多选 6分，12-14 填空 5分，15 解答三分之一页 13分，16-17 解答半页 15分，18-19 解答一页 17分"
        }
    }
    static func parse(_ instructions: String) throws -> [Rule] {
        var used = Set<Int>()
        var rules: [Rule] = []
        let segments = instructions.components(separatedBy: CharacterSet(charactersIn: "，,;；。\n、"))
        for segment in segments {
            var s = segment.folding(options: .widthInsensitive, locale: nil).filter { !$0.isWhitespace }
            if s.isEmpty { continue }
            for word in ["至", "到", "—", "–", "~", "～"] { s = s.replacingOccurrences(of: word, with: "-") }
            s = s.replacingOccurrences(of: "第", with: "").replacingOccurrences(
                of: "A4", with: "", options: .caseInsensitive)
            if s.isEmpty || (s.contains("答题卡") && !s.contains(where: { $0.isNumber })) { continue }
            func capture(_ pattern: String) -> String? {
                guard let r = s.range(of: pattern, options: .regularExpression) else { return nil }
                return String(s[r])
            }
            guard let number = capture("[0-9]+(?:-[0-9]+)?(?![0-9分])") else {
                if s.contains("答题卡") || s == "A4" { continue }
                throw Invalid(line: segment)
            }
            let digits = number.split(separator: "-").compactMap { Int($0) }
            guard let start = digits.first, let end = digits.last, start >= 1, end >= start, end <= 300 else {
                throw Invalid(line: segment)
            }
            let share: Double =
                s.contains("四分之一")
                ? 0.25
                : s.contains("三分之一")
                    ? 1.0 / 3
                    : s.contains("半页") ? 0.5 : (s.contains("整页") || s.contains("一页") || s.contains("1页")) ? 1 : 0
            let picture = s.contains("带图") || s.contains("插图") || s.contains("附图")
            let kind: ResponseKind
            if s.contains("七选五") {
                kind = .seven
            } else if s.contains("断句") {
                kind = .breakText
            } else if s.contains("多选") || s.contains("多项") {
                kind = .multi
            } else if s.contains("单选") || s.contains("选择") {
                kind = .single
            } else if s.contains("判断") {
                kind = .judge
            } else if s.contains("填空") {
                kind = .fill
            } else if s.contains("英语") || s.contains("英文") {
                kind = .english
            } else if s.contains("作文") || s.contains("稿纸") {
                kind = .essay
            } else if s.contains("坐标") {
                kind = .axes
            } else if s.contains("方格") {
                kind = .grid
            } else if s.contains("三角形") {
                kind = .triangle
            } else if picture || share > 0
                || ["大题", "作图", "解答", "计算", "简答", "实验", "证明", "综合"].contains(where: { s.contains($0) })
            {
                kind = .open
            } else {
                throw Invalid(line: segment)
            }
            for n in start...end { guard used.insert(n).inserted else { throw Invalid(line: segment) } }
            let score = capture("[0-9]+(?=分(?!之))").flatMap { Int($0) }
            rules.append(Rule(from: start, to: end, kind: kind, share: share, score: score, picture: picture))
        }
        guard !rules.isEmpty else { throw Invalid(line: "尚未输入题型") }
        return rules
    }
    static func pages(
        _ text: String, title: String, pictures: Set<Int>,
        subject: Subject = .math, wide: Bool = true
    ) throws -> [ExamPage] {
        let rules = try parse(text)
        let spec = RedSheet(subject: subject, wide: wide)
        var sheets = [ExamPage(heading: title, number: 1, red: spec)]
        var flexible = Set<Int>()
        var col = 0
        var y = spec.headerBottom
        var choices = false
        func finishPanel() {
            let gap = RedSheet.end - y
            let sheet = sheets.count - 1
            if !flexible.isEmpty && gap > 0 && gap <= max(255, Double(flexible.count) * 90) {
                let extra = gap / Double(flexible.count)
                var delta = 0.0
                for i in sheets[sheet].blocks.indices where sheets[sheet].blocks[i].panel == col {
                    sheets[sheet].blocks[i].top += delta
                    if flexible.contains(i) {
                        sheets[sheet].blocks[i].height += extra
                        delta += extra
                    }
                }
            }
            flexible.removeAll()
        }
        func advance() throws {
            finishPanel()
            col += 1
            if col == spec.columns {
                guard sheets.count < 100 else { throw Invalid(line: "请分批生成，每次最多 100 面") }
                sheets.append(ExamPage(heading: title, number: sheets.count + 1, red: spec))
                col = 0
            }
            y = RedSheet.start
            choices = false
        }
        for r in rules {
            var i = r.from
            while i <= r.to {
                let picture = pictures.contains(i) || r.picture
                let choice = !r.kind.options.isEmpty
                let fullEssay = r.kind == .essay && !picture && (r.share == 0 || r.share == 1)
                let limit =
                    choice
                    ? (r.kind.options.count > 4 ? 10 : 20) : (r.kind == .fill ? (subject == .english ? 10 : 4) : 1)
                let count = picture || r.share > 0 ? 1 : limit
                var last = min(i + count - 1, r.to)
                while last > i && (i + 1...last).contains(where: { pictures.contains($0) }) { last -= 1 }
                let repetitions = fullEssay ? spec.essayPanels : 1
                if fullEssay && wide {
                    if col > 0 || y > RedSheet.start {
                        repeat { try advance() } while col != 0
                    }
                }
                for part in 0..<repetitions {
                    var block = ExamBlock(
                        kind: r.kind, first: i, last: last, points: r.score,
                        top: 0, height: 0, picture: picture)
                    if fullEssay { block.essayStart = part * (1200 / repetitions) }
                    func height() -> Double {
                        let natural: Double
                        if choice {
                            let compact = subject == .chinese && last - i < 3 && r.score == nil && !picture
                            natural = (choices ? 0.0 : 34.0) + (compact ? 18.0 : 31.0) + Double(block.rows) * 20
                        } else if r.kind == .fill {
                            natural = subject == .english ? 210 : 34 + 42 * Double(last - i + 1)
                        } else if fullEssay {
                            natural = 940
                        } else if subject == .chinese {
                            natural = 154
                        } else if subject == .physics {
                            natural = 209
                        } else {
                            natural = 235
                        }
                        return max(picture ? 308.0 : 0.0, r.share > 0 ? max(235, r.share * 940) : natural)
                    }
                    if y + height() > RedSheet.end + 0.001 { try advance() }
                    block.top = y
                    block.height = height()
                    block.column = col
                    if r.share == 0 && !picture && (r.kind == .open || (subject == .english && r.kind == .fill)) {
                        flexible.insert(sheets[sheets.count - 1].blocks.count)
                    }
                    sheets[sheets.count - 1].blocks.append(block)
                    y += block.height
                    choices = choice
                }
                i = last + 1
            }
        }
        finishPanel()
        let sheetCount = sheets.count
        for i in sheets.indices { sheets[i].red?.total = sheetCount }
        return sheets
    }
    static func make(_ text: String, title: String, subject: Subject, pictures: [Int: Element], wide: Bool = true)
        throws -> Book
    {
        let layouts = try pages(text, title: title, pictures: Set(pictures.keys), subject: subject, wide: wide)
        var included = Set<Int>()
        let leaves = layouts.map { layout in
            let red = layout.red!
            var paper = Paper(width: wide ? 1123 : 794, height: wide ? 794 : 1123, pattern: .blank, base: 0xFFFFFF)
            paper.format(wide ? .a3 : .a4)
            paper.exam = layout
            var photos: [Element] = []
            for block in layout.blocks {
                guard var e = pictures[block.first] else { continue }
                included.insert(block.first)
                e.questionNumber = block.first
                let slot = red.imageRect(block)
                let scale = min(slot.width / max(1, e.width), slot.height / max(1, e.height))
                e.width = max(1, e.width * scale)
                e.height = max(1, e.height * scale)
                e.x = slot.midX - e.width / 2
                e.y = slot.midY - e.height / 2
                photos.append(e)
            }
            return Leaf(title: "答题卡 · " + String(layout.number), paper: paper, objects: photos)
        }
        if let unknown = Set(pictures.keys).subtracting(included).first {
            throw Invalid(line: "第" + String(unknown) + "题配图没有对应题号")
        }
        return Book(name: title, draft: false, subject: subject, pages: leaves, examDirections: text)
    }
}

/// Layout coordinates are in 96 dpi print units; the PDF renderer maps them to mm.
struct RedSheet: Codable, Equatable {
    var subject: Subject
    var wide: Bool
    var total = 1
    static let start = 96.0
    static let end = 1036.0
    var columns: Int { wide ? (subject == .chinese ? 3 : 2) : 1 }
    var essayPanels: Int { columns == 3 ? 3 : 2 }
    var headerBottom: Double { columns == 3 ? 330 : 392 }
    var width: Double { (wide ? 420 : 210) * Paper.mm }
    var left: Double { wide ? 67 : 54 }
    var gutter: Double { columns == 3 ? 22 : 32 }
    var panelWidth: Double { (width - left - 42 - gutter * Double(columns - 1)) / Double(columns) }
    func x(_ col: Int) -> Double { left + Double(col) * (panelWidth + gutter) }
    func imageRect(_ b: ExamBlock) -> CGRect {
        let start = b.choice ? 96.0 : 42.0
        return CGRect(
            x: x(b.panel) + panelWidth * 0.54, y: b.top + start, width: panelWidth * 0.43,
            height: b.height - start - 12)
    }
}
