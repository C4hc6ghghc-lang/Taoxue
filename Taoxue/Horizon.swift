import SwiftUI

/// A quiet, print-like landscape unique to the desk. All coordinates are tied
/// to the card, never to the screen; it has no clock, blur filters or display link.
struct Horizon: View {
    let palette: Palette
    var body: some View {
        let ink = palette.ink
        let base = palette.bar
        let tone = palette.tone
        let wash = palette.accent
        let sky = palette.isMoon ? Color(uiColor: UIColor(rgb: 0xBBCCD4)) : color(tone, sea: 0x93CDF9, pine: 0x87D7BB, iris: 0xC3ACF8, mono: ink.opacity(0.18))
        let lake = palette.isMoon ? Color(uiColor: UIColor(rgb: 0x8099A6)) : color(tone, sea: 0x42BED5, pine: 0x40AF93, iris: 0x819BE8, mono: ink.opacity(0.38))
        let sun = palette.isMoon ? Color(uiColor: UIColor(rgb: 0xE7C894)) : color(tone, sea: 0xFFBD76, pine: 0xF3CB70, iris: 0xFFA091, mono: base)
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 1 && h > 1 else { return }
            let rect = CGRect(origin: .zero, size: size)
            let horizon = h * 0.70
            let center = CGPoint(x: w * 0.60, y: h * 0.40)
            let r = min(h * 0.129, w * 0.058)
            context.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(colors: [sky, base]), startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
            context.fill(
                Path(rect),
                with: .radialGradient(
                    Gradient(colors: [sun.opacity(0.56), base.opacity(0)]), center: center,
                    startRadius: r * 0.7, endRadius: h * 0.48))
            for i in 0..<3 {
                let radius = r * (1 + 0.34 * CGFloat(i))
                let disk = Path(
                    ellipseIn: CGRect(
                        x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
                if i == 0 {
                    context.fill(
                        disk,
                        with: .linearGradient(
                            Gradient(colors: [sun, base]), startPoint: CGPoint(x: center.x, y: center.y - r),
                            endPoint: CGPoint(x: center.x, y: center.y + r)))
                } else {
                    context.stroke(disk, with: .color(base.opacity(0.52)), lineWidth: 0.55)
                }
            }
            // Offset the ridges independently so every valley has a second edge.
            for i in 0...3 {
                let k = CGFloat(i)
                var ridge = Path()
                ridge.move(to: CGPoint(x: 0, y: horizon))
                for x in 0...120 {
                    let t = CGFloat(x) / 120
                    let a = sin(t * 15.9 + k * 1.74) * 0.064
                    let b = cos(t * 37 - k * 2) * 0.039
                    let c = sin(t * 76 + k) * 0.011
                    let noise = sin(CGFloat(x * x) + k * 5.1) * 0.008
                    let level = min(0.695, 0.45 + k * 0.062 + a + b + c + noise)
                    ridge.addLine(to: CGPoint(x: t * w, y: level * h))
                }
                ridge.addLine(to: CGPoint(x: w, y: horizon))
                ridge.closeSubpath()
                let shade = (i == 1 || i == 3) ? wash : ink
                let alpha = 0.13 + Double(i) * 0.105
                context.fill(
                    ridge,
                    with: .linearGradient(
                        Gradient(colors: [shade.opacity(alpha), base.opacity(0.7)]),
                        startPoint: CGPoint(x: 0, y: h * 0.46), endPoint: CGPoint(x: 0, y: h * 0.72)))
                context.stroke(ridge, with: .color(base.opacity(0.56)), lineWidth: 0.62)
            }
            let sea = Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon))
            context.fill(
                sea,
                with: .linearGradient(
                    Gradient(colors: [base, lake, wash.opacity(0.76)]), startPoint: CGPoint(x: 0, y: horizon),
                    endPoint: CGPoint(x: 0, y: h * 1.09)))
            for i in 1...86 {
                let x = CGFloat((i * 71) % 97) / 97
                let y = CGFloat((i * i + i * 21) % 101) / 101
                let len = CGFloat(i % 9) * 1.35 + 2
                var wave = Path()
                let start = CGPoint(x: w * x, y: horizon + (h - horizon) * y)
                wave.move(to: start)
                wave.addLine(to: CGPoint(x: start.x + len, y: start.y))
                context.stroke(wave, with: .color(base.opacity(0.68)), lineWidth: 0.55 + 0.52 * y)
            }
            for i in 0..<15 {
                let t = CGFloat(i) / 15
                let x = center.x + sin(CGFloat(i) * 8.3) * r * t
                let y = horizon + h * 0.285 * t
                let length = (1.14 - t) * r * (1 + CGFloat(i % 5) * 0.22)
                let reflection = CGRect(x: x - length / 2, y: y, width: length, height: 0.8 + t * 1.25)
                context.fill(Path(roundedRect: reflection, cornerRadius: 1), with: .color(sun.opacity(0.70)))
            }
            for i in 0..<3 {
                let x = w * CGFloat([0.50, 0.547, 0.575][i])
                let y = h * CGFloat([0.25, 0.198, 0.152][i])
                let length = min(10, w * 0.021) * CGFloat([0.76, 1, 0.56][i])
                var gull = Path()
                gull.move(to: CGPoint(x: x - length, y: y - length * 0.46))
                gull.addQuadCurve(
                    to: CGPoint(x: x, y: y), control: CGPoint(x: x - length * 0.34, y: y - length * 0.43))
                gull.addQuadCurve(
                    to: CGPoint(x: x + length, y: y - length * 0.66),
                    control: CGPoint(x: x + length * 0.17, y: y - length * 0.50))
                context.stroke(
                    gull, with: .color(ink.opacity(0.67)),
                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round))
            }
            context.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: base, location: 0), .init(color: base.opacity(0.92), location: 0.32),
                        .init(color: base.opacity(0.42), location: 0.50),
                        .init(color: base.opacity(0), location: 0.64),
                    ]), startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func color(_ tone: PaperTone?, sea: Int, pine: Int, iris: Int, mono: Color) -> Color {
        guard let tone else { return mono }
        let value = tone == .sea ? sea : (tone == .pine ? pine : iris)
        return Color(uiColor: UIColor(rgb: value))
    }
}
