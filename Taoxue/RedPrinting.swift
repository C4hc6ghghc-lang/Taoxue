import UIKit

/// Printed with the same paths in the editor and the exported PDF. No scanned
/// artwork. Its registration marks are for practice, not machine grading.
struct RedPrinting {
    let s: RedSheet
    let page: ExamPage
    let c: CGContext
    private let red = UIColor(rgb: 0xDA3137)
    private let fine = UIColor(rgb: 0xE85F60)
    private let ink = UIColor(rgb: 0x121212)
    private var w: Double { s.panelWidth }
    private var narrow: Bool { s.columns == 3 }

    private func text(
        _ string: String, _ x: Double, _ y: Double, _ size: Double, _ width: Double,
        _ color: UIColor = .black, _ bold: Bool = false, _ alignment: NSTextAlignment = .left
    ) {
        let p = NSMutableParagraphStyle()
        p.alignment = alignment
        p.lineBreakMode = .byTruncatingTail
        let font =
            UIFont(name: bold ? "SongtiSC-Bold" : "SongtiSC-Regular", size: size)
            ?? UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        (string as NSString).draw(
            in: CGRect(x: x, y: y, width: max(1, width), height: size * 1.55),
            withAttributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: p,
            ])
    }
    private func line(_ x: Double, _ y: Double, _ u: Double, _ v: Double, _ color: UIColor, _ weight: Double = 0.8)
    {
        c.setStrokeColor(color.cgColor)
        c.setLineWidth(weight)
        c.move(to: CGPoint(x: x, y: y))
        c.addLine(to: CGPoint(x: u, y: v))
        c.strokePath()
    }
    private func box(
        _ x: Double, _ y: Double, _ width: Double, _ height: Double, _ color: UIColor, _ radius: Double = 0,
        _ weight: Double = 0.82
    ) {
        let path = CGPath(
            roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: radius,
            cornerHeight: radius, transform: nil)
        c.setLineWidth(weight)
        c.setStrokeColor(color.cgColor)
        c.addPath(path)
        c.strokePath()
    }
    private func mark(_ x: Double, _ y: Double, _ width: Double = 14, _ height: Double = 8) {
        c.setFillColor(ink.cgColor)
        c.fill(CGRect(x: x, y: y, width: width, height: height))
    }
    private func identity() {
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: 0, y: 53)
        c.scaleBy(x: w / 720, y: (s.headerBottom - 66) / 326)
        let elective = s.subject == .physics || s.subject == .chemistry
        let header = elective ? "山东省普通高中学业水平等级考试" : "普通高等学校招生全国统一考试"
        text(header, 0, 0, 25, 720, red, true, .center)
        text(page.heading, 0, 32, 23, 720, ink, true, .center)
        text("姓    名", 0, 87, 15, 74, ink, true)
        line(75, 106, 272, 106, red)
        text("座号", 300, 87, 15, 52)
        box(350, 76, 62, 36, red)
        line(381, 76, 381, 112, red)
        text("准考证号", 0, 136, 15, 74, ink, true)
        for i in 0..<11 { box(75 + Double(i) * 32, 125, 32, 38, fine) }
        c.setLineDash(phase: 0, lengths: [5, 3])
        box(453, 71, 267, 96, ink, 2)
        box(460, 78, 253, 82, red, 2)
        c.setLineDash(phase: 0, lengths: [])
        text("贴 条 形 码 区", 460, 98, 20, 253, red, true, .center)
        text("请核对姓名及准考证号", 460, 128, 12, 253, red, false, .center)
        box(0, 181, 547, 130, red, 5)
        line(40, 181, 40, 311, red)
        for (i, a) in ["注", "意", "事", "项"].enumerated() {
            text(a, 0, 192 + Double(i) * 27, 17, 40, red, true, .center)
        }
        let hints = [
            "1. 答题前，请先将姓名、准考证号及座号填写清楚，保持条形码完整。",
            "2. 选择题使用 2B 铅笔填涂，修改时请用橡皮擦净后重新填涂。",
            "3. 非选择题用 0.5 毫米黑色字迹签字笔书写，字体工整，笔迹清晰。",
            "4. 按题号顺序在答题区域内作答，超出黑色矩形边框的答案无效。",
            "5. 保持卡面清洁平整，勿折叠、破损，不使用涂改液或修正带。",
        ]
        for (i, hint) in hints.enumerated() { text(hint, 50, 190 + Double(i) * 23, 13.25, 490, ink) }
        box(556, 181, 164, 130, red, 5)
        text("考生禁填", 556, 191, 16, 164, ink, true, .center)
        text("缺考标记", 571, 224, 15, 86)
        box(668, 229, 23, 10, red)
        text("监考员核实后使用", 556, 256, 13, 164, red, false, .center)
        text("2B 铅笔填涂", 556, 277, 13, 164, red, false, .center)
        for i in 0..<32 { mark(Double(i) * 22.7, 320, 15, 7) }
    }
    func draw(_ paper: CGSize) {
        c.saveGState()
        defer { c.restoreGState() }
        c.scaleBy(x: paper.width / s.width, y: paper.height / (297 * Paper.mm))
        let width = s.width
        let tickCount = s.wide ? 11 : 5
        for n in 0...tickCount {
            let x = 36 + (width - 88) * Double(n) / Double(tickCount)
            mark(x, 31, 16, 11)
            mark(x, 1091, 16, 11)
        }
        mark(36, 1072, 16, 16)
        if page.number == 1 {
            for i in 0..<10 { mark(33, 144 + Double(i) * 20, 14, 9) }
        }
        for col in 0..<s.columns {
            c.saveGState()
            c.translateBy(x: s.x(col), y: 0)
            let front = page.number == 1 && col == 0
            if front { identity() }
            let top = front ? s.headerBottom : RedSheet.start
            let blocks = page.blocks.filter { $0.panel == col }
            let warning = "请在各题目的答题区域内作答，超出黑色矩形边框限定区域的答案无效"
            let footSize: Double = narrow ? 10.8 : 12.2
            if !front {
                text(warning, 0, 66, footSize, w, red, false, .center)
            }
            box(0, front ? top - 6 : top - 38, w, 1066 - (front ? top - 6 : top - 38), red, 7)
            let edge = 11.0
            if blocks.isEmpty {
                box(edge, top, w - 2 * edge, RedSheet.end - top, ink)
                text("请勿在此区域作答", 0, 535, 25, w, red, true, .center)
            } else {
                for (index, b) in blocks.enumerated() {
                    guard b.first > 0, b.last >= b.first, b.last <= 300, b.height >= 38, b.top >= 0,
                        b.top + b.height <= 1124
                    else { continue }
                    let prev = index > 0 ? blocks[index - 1] : nil
                    if b.choice {
                        choice(b, first: prev?.choice != true, ticks: col == 0)
                    } else {
                        response(b, intro: prev?.choice == true)
                    }
                }
            }
            text(warning, 0, 1044, footSize, w, red, false, .center)
            let number = (page.number - 1) * s.columns + col + 1
            text(
                "\(s.subject.rawValue)    第 \(number) 栏    共 \(s.total*s.columns) 栏", 0, 1069, 13, w, red, true,
                .center)
            c.restoreGState()
        }
        text("模拟练习", width - 164, 1070, 11, 118, red, false, .right)
    }

    private func choice(_ b: ExamBlock, first: Bool, ticks: Bool) {
        if first {
            text("选择题（用 2B 铅笔填涂）", 14, b.top + 6, narrow ? 14 : 16, w * 0.52, red, true)
            box(w - 207, b.top + 4, 194, 24, ink)
            text("填涂样例       正确填涂", w - 201, b.top + 7, 13, 161, ink, true)
            mark(w - 52, b.top + 12, 19, 9)
        }
        let top = b.top + (first ? 34 : 0)
        box(11, top, w - 22, b.top + b.height - top, ink)
        let name = b.kind == .single ? "单项选择题" : (b.kind == .multi ? "多项选择题" : b.kind.rawValue)
        let points = b.points.map { "（每题 \($0) 分）" } ?? ""
        let compact = s.subject == .chinese && b.last - b.first < 3 && b.points == nil && !b.picture
        if compact {
            text(name, 21, top + 6, 13, 81, ink, true)
        } else {
            text(name + points, 21, top + 3, 13.5, w - 48, ink, true)
        }
        let options = b.kind.options
        let columns = options.count > 4 ? 2 : 4
        let advance = min(22.5, (w - 45) / Double(columns) / Double(options.count + 2))
        let bw = advance * 0.80
        for n in b.first...b.last {
            let row = (n - b.first) % b.rows
            let offset = Double((n - b.first) / b.rows)
            let x = compact ? 94 + offset * (w - 118) / 3 : 17 + offset * (w - 30) / Double(columns)
            let y = top + (compact ? 9 : 25) + Double(row) * 20
            if ticks && n - b.first < b.rows { mark(33 - s.left, y + 2, 14, 9) }
            text(String(n), x, y - 2, 12.5, 26, ink, true, .right)
            for (j, letter) in options.enumerated() {
                let left = x + 31 + Double(j) * advance
                box(left, y, bw, 13.3, red, 0, 0.78)
                text(letter, left - 0.5, y - 1.4, 11.8, bw + 1, red, true, .center)
            }
        }
    }
    private func response(_ b: ExamBlock, intro: Bool) {
        let titleHeight = intro ? 31.0 : 0
        let top = b.top + titleHeight
        let bottom = b.top + b.height
        if intro { text("非选择题（用 0.5 毫米黑色字迹签字笔书写）", 14, b.top + 5, 14, w - 26, red, true) }
        box(11, top, w - 22, bottom - top, ink)
        let right = b.picture ? w * 0.51 : w - 26
        let left = 28.0
        let points = b.points.map { "（\($0) 分）" } ?? ""
        let y = top + 8
        if b.kind == .fill {
            let english = s.subject == .english
            let cols = english && !b.picture ? 3 : 1
            let rows = ceil(Double(b.last - b.first + 1) / Double(cols))
            let step = (right - left) / Double(cols)
            text("填空题" + (b.points.map { "（每题 \($0) 分）" } ?? ""), left, y, 14.5, right - left, ink, true)
            for n in b.first...b.last {
                let x = left + Double((n - b.first) % cols) * step
                let v = top + 24 + (bottom - top - 36) * (Double((n - b.first) / cols) + 0.72) / rows
                text("\(n).", x, v - 15, 14, 35)
                line(x + 30, v, x + step * (english ? 0.96 : 0.78), v, fine)
            }
            return
        }
        let caption =
            b.kind == .essay ? ((b.essayStart ?? 0) > 0 ? "作文（续）" : "作文") : (b.kind == .english ? "书面表达" : "")
        text("\(b.first). " + caption + points, left, y, 15, right - left, ink, true)
        let base = top + 38
        let end = bottom - 16
        switch b.kind {
        case .essay:
            let across = b.picture ? 10 : (narrow ? 16 : 20)
            let rows = b.essayStart != nil ? 1200 / s.essayPanels / across : max(1, Int((end - base) / 32))
            let pitch = min((right - left - 22) / Double(across), (end - base) / Double(rows))
            let cellY = b.essayStart == nil ? pitch : (end - base) / Double(rows)
            let x = left + (right - left - 20 - pitch * Double(across)) / 2
            for row in 0..<rows {
                let v = base + Double(row) * cellY
                let h = min(pitch, cellY - 1)
                for i in 0...across {
                    let p = x + Double(i) * pitch
                    line(p, v, p, v + h, fine, 0.68)
                }
                for y in [v, v + h] { line(x, y, x + Double(across) * pitch, y, fine, 0.68) }
                let count = (b.essayStart ?? 0) + (row + 1) * across
                if count % (narrow ? 80 : 100) == 0 {
                    text(String(count), x + pitch * Double(across) + 2, v + h - 13, 10.7, 32, red, count == 800)
                }
            }
        case .english:
            for v in stride(from: base + 18, through: end, by: 39) { line(left, v, right, v, fine) }
        case .axes:
            let x = left + 36
            let zero = end - 20
            line(x, base, x, end, ink, 1.3)
            line(x - 6, base + 10, x, base, ink)
            line(x, base, x + 6, base + 10, ink)
            line(left, zero, right, zero, ink, 1.3)
            line(right - 10, zero - 6, right, zero, ink)
            line(right, zero, right - 10, zero + 6, ink)
            text("O", x - 17, zero + 1, 14, 18)
            text("x", right - 12, zero + 1, 14, 16)
            text("y", x - 18, base, 14, 18)
        case .triangle:
            let far = min(right - 35, 321)
            let peak = left + 90
            line(left + 23, end - 24, far, end - 24, ink)
            line(far, end - 24, peak, base + 24, ink)
            line(peak, base + 24, left + 23, end - 24, ink)
            text("A", peak - 6, base, 15, 20)
            text("B", left + 10, end - 22, 15, 20)
            text("C", far, end - 22, 15, 20)
        case .grid:
            for x in stride(from: left, through: right, by: 18.9) { line(x, base, x, end, fine, 0.5) }
            for v in stride(from: base, through: end, by: 18.9) { line(left, v, right, v, fine, 0.5) }
        default:
            if s.subject == .chinese || s.subject == .chemistry {
                for v in stride(from: base + 8, through: end, by: 39) { line(left, v, right, v, fine) }
            }
        }
    }
}
