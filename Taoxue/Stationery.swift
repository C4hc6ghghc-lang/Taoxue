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
}
struct ExamPage: Codable, Equatable {
    var heading: String
    var number: Int
    var blocks: [ExamBlock] = []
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
        case .chinese: "1-5 单选，6-9 解答，10 填空，11 作文一页"
        case .english: "1-20 单选，21-30 填空，31 英语作文半页，32 英语作文一页"
        case .physics: "1-7 单选，8-10 多选，11-12 填空，13 坐标系半页，14 解答半页"
        case .chemistry: "1-14 单选，15-16 填空，17 方格半页，18 解答半页"
        default: "1-8 单选 5分，9-11 多选 6分，12-14 填空，15 解答半页，16 坐标系半页，17-19 解答一页"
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
            if s.contains("多选") || s.contains("多项") {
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
    // Layout in 794 × 1123 design units. Every page reserves the same writable area.
    static func pages(_ text: String, title: String, pictures: Set<Int>) throws -> [ExamPage] {
        let rules = try parse(text)
        var pages = [ExamPage(heading: title, number: 1)]
        var y = 140.0
        for r in rules {
            var i = r.from
            while i <= r.to {
                let hasImage = pictures.contains(i) || r.picture
                let compact = !r.kind.options.isEmpty || r.kind == .fill
                let group = compact && !hasImage && r.share == 0 ? (r.kind == .fill ? 2 : 3) : 1
                var last = min(i + group - 1, r.to)
                while last > i && (i + 1...last).contains(where: { pictures.contains($0) }) { last -= 1 }
                let natural = compact ? 76.0 : (r.kind == .essay ? 920.0 : 230.0)
                let height = max(hasImage ? 306.0 : 0, r.share > 0 ? 920 * r.share : natural)
                if y + height > 1060.1 {
                    guard pages.count < 100 else { throw Invalid(line: "请分批生成，每次最多 100 页") }
                    pages.append(ExamPage(heading: title, number: pages.count + 1))
                    y = 140
                }
                pages[pages.count - 1].blocks.append(
                    ExamBlock(
                        kind: r.kind, first: i, last: last, points: r.score,
                        top: y, height: height - 9, picture: hasImage))
                y += height
                i = last + 1
            }
        }
        return pages
    }
    static func make(_ text: String, title: String, subject: Subject, pictures: [Int: Element]) throws -> Book {
        let layouts = try pages(text, title: title, pictures: Set(pictures.keys))
        var included = Set<Int>()
        let leaves = layouts.map { layout in
            var paper = Paper(pattern: .blank, base: 0xFFFFFF)
            paper.format(.a4)
            paper.exam = layout
            var photos: [Element] = []
            for block in layout.blocks {
                guard var e = pictures[block.first] else { continue }
                included.insert(block.first)
                e.questionNumber = block.first
                let scale = min(310 / e.width, (block.height - 70) / e.height)
                e.width = max(1, e.width * scale)
                e.height = max(1, e.height * scale)
                e.x = 430 + (310 - e.width) / 2
                e.y = block.top + 48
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
