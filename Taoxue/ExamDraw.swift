import UIKit

extension Render {
    static func exam(_ layout: ExamPage, size: CGSize, _ c: CGContext) {
        if let red = layout.red {
            RedPrinting(s: red, page: layout, c: c).draw(size)
            return
        }
        c.saveGState()
        defer { c.restoreGState() }
        c.scaleBy(x: size.width / 794, y: size.height / 1123)
        let black = UIColor(rgb: 0x18232D)
        let rule = UIColor(rgb: 0x74808A)
        func text(
            _ title: String, _ x: Double, _ y: Double, _ size: Double = 16, _ weight: UIFont.Weight = .regular,
            _ width: Double = 648
        ) {
            let p = NSMutableParagraphStyle()
            p.lineBreakMode = .byTruncatingTail
            (title as NSString).draw(
                in: CGRect(x: x, y: y, width: width, height: size * 1.4),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: black,
                    .paragraphStyle: p,
                ])
        }
        func line(_ x: Double, _ y: Double, _ u: Double, _ v: Double) {
            c.move(to: CGPoint(x: x, y: y))
            c.addLine(to: CGPoint(x: u, y: v))
        }
        c.setLineWidth(1)
        c.setStrokeColor(rule.cgColor)
        text(layout.heading, 44, 31, 29, .bold, 636)
        text(String(format: "%02d", layout.number), 695, 32, 27, .light, 64)
        line(44, 82, 750, 82)
        c.strokePath()
        text("姓名", 44, 95)
        line(96, 116, 278, 116)
        text("班级", 301, 95)
        line(353, 116, 510, 116)
        text("考号", 532, 95)
        line(584, 116, 750, 116)
        c.strokePath()
        for b in layout.blocks {
            let y = b.top
            let h = b.height
            let subtitle = b.kind.rawValue + (b.points.map { " · " + String($0) + " 分" } ?? "")
            c.setStrokeColor(rule.cgColor)
            c.setLineWidth(0.9)
            c.stroke(CGRect(x: 44, y: y, width: 706, height: h))
            guard b.last >= b.first, b.last <= 300, b.first > 0, h >= 40, h <= 920 else { continue }
            let opt = b.kind.options
            if !opt.isEmpty || b.kind == .fill {
                let slots = b.kind == .fill ? 2 : 3
                let width = 706.0 / Double(slots)
                for i in b.first...b.last {
                    let x = 44 + Double(i - b.first) * width
                    text("\(i)  " + subtitle, x + 12, y + 6, 13, .semibold, width - 16)
                    if i > b.first { line(x, y + 8, x, y + 58) }
                    if opt.isEmpty { line(x + 14, y + 51, x + width - 16, y + 51) }
                    for (j, a) in opt.enumerated() {
                        let dx = x + 14 + Double(j) * 51
                        c.stroke(CGRect(x: dx, y: y + 31, width: 36, height: 22))
                        text(a, dx + 11, y + 32, 14, .medium, 22)
                    }
                }
                c.strokePath()
            } else {
                text("\(b.first)   " + subtitle, 58, y + 11, 16, .semibold)
            }
            let right = b.picture ? 414.0 : 735.0
            let base = y + 44
            let bottom = y + h - 14
            c.setLineWidth(0.65)
            c.setStrokeColor(rule.withAlphaComponent(0.74).cgColor)
            switch b.kind {
            case .grid, .essay:
                let side = (right - 59) / (b.kind == .essay ? (b.picture ? 10 : 20) : (b.picture ? 17 : 32))
                let rows = floor((bottom - base) / side)
                for row in 0...max(0, Int(rows)) {
                    let v = base + Double(row) * side
                    line(59, v, right, v)
                }
                for x in stride(from: 59.0, through: right + 0.1, by: side) {
                    line(x, base, x, base + rows * side)
                }
            case .english:
                for top in stride(from: base, through: bottom - 27, by: 46) {
                    for n in 0...3 {
                        let v = top + Double(n) * 9
                        if n == 1 || n == 2 { c.setLineDash(phase: 0, lengths: [4, 4]) }
                        line(59, v, right, v)
                        c.strokePath()
                        c.setLineDash(phase: 0, lengths: [])
                    }
                }
            case .axes:
                let x = 89.0
                let v = bottom - 22
                c.setStrokeColor(black.cgColor)
                c.setLineWidth(1.25)
                line(x, base, x, bottom)
                line(x - 6, base + 10, x, base)
                line(x, base, x + 6, base + 10)
                line(62, v, right, v)
                line(right - 10, v - 6, right, v)
                line(right, v, right - 10, v + 6)
                text("O", 65, v + 1, 14)
                text("x", right - 15, v + 1, 14)
                text("y", 65, base, 14)
            case .triangle:
                let far = min(right - 35, 330)
                line(90, bottom - 24, far, bottom - 24)
                line(far, bottom - 24, 150, base + 20)
                line(150, base + 20, 90, bottom - 24)
                text("A", 143, base - 1)
                text("B", 75, bottom - 22)
                text("C", far, bottom - 22)
            default: break
            }
            c.strokePath()
        }
        text("涛学   /   答题卡", 44, 1077, 13, .medium)
        text("第 \(layout.number) 页", 687, 1077, 13, .medium, 78)
    }
    static func specialPaper(_ p: Paper, top: Double, pad: Double, _ c: CGContext, rules: PaperRuling) -> Bool {
        let w = p.width
        let h = p.height
        let d = p.step
        let color = UIColor(rgb: p.line).withAlphaComponent(p.opacity)
        let left = pad
        let right = w - pad
        let bottom = h - pad
        guard right > left, bottom > top else { return true }
        switch p.pattern {
        case .cornell, .english, .ruledDots, .cross: break
        default: return false
        }
        func line(_ x: Double, _ y: Double, _ a: Double, _ b: Double) {
            let startX: CGFloat = x == a ? rules.center(x) : x
            let startY: CGFloat = y == b ? rules.center(y) : y
            c.move(to: CGPoint(x: startX, y: startY))
            c.addLine(to: CGPoint(x: x == a ? startX : a, y: y == b ? startY : b))
        }
        let start = top + d
        if p.pattern == .cornell {
            let split = left + (right - left) * 0.27
            let summary = bottom - 0.18 * (bottom - top)
            c.setLineWidth(1.6)
            line(left, start, right, start)
            line(split, start, split, summary)
            line(left, summary, right, summary)
            c.strokePath()
            c.setLineWidth(rules.width(0.75))
            for y in stride(from: start + d, to: summary, by: d) { line(split, y, right, y) }
        } else if p.pattern == .english {
            for y in stride(from: start, through: bottom - 3 * d, by: 5 * d) {
                for k in 0..<4 {
                    let middle = k == 1 || k == 2
                    c.setLineDash(phase: 0, lengths: middle ? [4, 4] : [])
                    let v = y + Double(k) * d
                    line(left, v, right, v)
                    c.strokePath()
                }
            }
        } else {
            c.setFillColor(color.cgColor)
            let clip =
                rules.density == nil
                ? CGRect(origin: .zero, size: p.size) : c.boundingBoxOfClipPath.insetBy(dx: -6, dy: -6)
            let firstX = rules.start(left, step: d, from: clip.minX)
            let firstY = rules.start(start, step: d, from: clip.minY)
            for y in stride(from: firstY, through: min(bottom, clip.maxY), by: d) {
                if p.pattern == .ruledDots { line(left, y, right, y) }
                for x in stride(from: firstX, through: min(right, clip.maxX), by: d) {
                    if p.pattern == .cross {
                        line(x - 3, y, x + 3, y)
                        line(x, y - 3, x, y + 3)
                    } else {
                        c.fillEllipse(in: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3))
                    }
                }
                c.strokePath()
            }
        }
        c.strokePath()
        return true
    }
}
