import SwiftUI
import UIKit

extension Render {
    static func letterhead(_ p: Paper, _ c: CGContext) -> Double {
        guard let school = p.school else { return 0 }
        let w = p.width
        let h = p.height
        let u = min(w / 794, h / 540)
        let color = UIColor(rgb: school.color)
        let logo = UIImage(named: school.code + "Seal")
        let length = min(w, h) * p.markSize
        logo?.draw(
            in: CGRect(x: w * p.markX - length / 2, y: h * p.markY - length / 2, width: length, height: length),
            blendMode: .normal, alpha: p.markOpacity)
        let title = school.rawValue as NSString
        let subtitle = school.english as NSString
        let font = UIFont(name: "STKaitiSC-Bold", size: 39 * u) ?? .systemFont(ofSize: 36 * u, weight: .bold)
        let attr: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .kern: 4 * u]
        let sub: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "TimesNewRomanPS-BoldMT", size: 12 * u) ?? .systemFont(ofSize: 12 * u),
            .foregroundColor: color, .kern: u,
        ]
        let a = title.size(withAttributes: attr).width
        let b = subtitle.size(withAttributes: sub).width
        let left = (w - max(a, b) - 92 * u) / 2
        let mid = left + 92 * u + max(a, b) / 2
        logo?.draw(in: CGRect(x: left, y: 29 * u, width: 76 * u, height: 76 * u))
        title.draw(at: CGPoint(x: mid - a / 2, y: 31 * u), withAttributes: attr)
        subtitle.draw(at: CGPoint(x: mid - b / 2, y: 81 * u), withAttributes: sub)
        c.setFillColor(color.cgColor)
        c.fill(CGRect(x: w * 0.053, y: 123 * u, width: w * 0.894, height: 2.4 * u))
        c.fill(CGRect(x: w * 0.053, y: 128 * u, width: w * 0.894, height: 0.8 * u))
        return 146 * u
    }
}

struct Floating<Content: View>: View {
    @Binding var layout: Position
    var onDrag: (Bool) -> Void = { _ in }
    @ViewBuilder var content: () -> Content
    @GestureState private var offset = CGSize.zero
    @GestureState private var zoom = CGFloat(1)
    @State private var measured = CGSize(width: 90, height: 60)
    var body: some View {
        GeometryReader { proxy in
            let area = proxy.size
            let scale = (layout.scale * zoom).clamped(0.55...2.4)
            let dx = min(measured.width * scale / 2, area.width / 2)
            let dy = min(measured.height * scale / 2, area.height / 2)
            let px = min(area.width - dx, max(dx, area.width * layout.x + offset.width))
            let py = min(area.height - dy, max(dy, area.height * layout.y + offset.height))
            content().fixedSize().background {
                GeometryReader { box in
                    Color.clear.onAppear { measured = box.size }
                        .onChange(of: box.size) { _, size in measured = size }
                }
            }.scaleEffect(scale).contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .global)
                        .updating($offset) { value, state, _ in state = value.translation }
                        .onChanged { _ in onDrag(true) }
                        .onEnded { value in
                            layout.x = (layout.x + value.translation.width / max(1, area.width)).clamped(0...1)
                            layout.y = (layout.y + value.translation.height / max(1, area.height)).clamped(0...1)
                            onDrag(false)
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture().updating($zoom) { next, state, _ in state = next }
                        .onEnded { layout.scale = (layout.scale * $0).clamped(0.55...2.4) }
                )
                .position(x: px, y: py)
        }
    }
}
struct WeatherLayer: View {
    let weather: Weather
    var body: some View {
        if weather != .sun {
            let snow = weather == .snow
            TimelineView(.animation(minimumInterval: 1 / 24)) { tick in
                Canvas { context, size in
                    let time = tick.date.timeIntervalSinceReferenceDate
                    for i in 1...130 {
                        let k = Double(i)
                        let speed = (snow ? 30.0 : 420.0) + Double(i % 7) * (snow ? 5 : 40)
                        let y = (time * speed + 133 * k).truncatingRemainder(dividingBy: size.height + 25)
                        let x = (k * 173 + 30 * sin(k + time * 0.7) - (snow ? 0 : y * 0.16)).truncatingRemainder(
                            dividingBy: size.width + 10)
                        let rect = CGRect(x: x, y: y, width: Double(i % 4 + 2), height: Double(i % 4 + 2))
                        if snow {
                            context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.8)))
                        } else {
                            var path = Path()
                            path.move(to: CGPoint(x: x, y: y))
                            path.addLine(to: CGPoint(x: x - 3, y: y + 19))
                            context.stroke(path, with: .color(.white.opacity(0.45)), lineWidth: 1)
                        }
                    }
                }
            }.allowsHitTesting(false)
        }
    }
}
struct Landscape: View {
    let campus: Campus
    let light: Light
    let weather: Weather
    var tint: Color {
        switch light {
        case .day: .clear
        case .dawn: Color(uiColor: UIColor(rgb: 0xFFE5C0)).opacity(0.25)
        case .dusk: Color(uiColor: UIColor(rgb: 0xFF8349)).opacity(0.45)
        case .night: Color(uiColor: UIColor(rgb: 0x0D2052)).opacity(0.75)
        }
    }
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Image(campus.code).resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .saturation(weather == .sun ? 1 : 0.49)
                    .brightness(light == .night ? -0.22 : 0)
                LinearGradient(colors: [tint, tint.opacity(0.5), tint], startPoint: .top, endPoint: .bottom)
                if light == .night || light == .dusk {
                    RadialGradient(
                        colors: [.yellow.opacity(0.25), .clear], center: UnitPoint(x: 0.5, y: 0.61),
                        startRadius: 1, endRadius: 180
                    ).blendMode(.screen)
                }
                if weather == .rain { Color.indigo.opacity(0.23) }
                if weather == .snow { Color.white.opacity(0.27) }
                WeatherLayer(weather: weather)
            }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}
struct FocusView: View {
    @EnvironmentObject var store: Store
    @State private var campus: Campus?
    @State private var burst = false
    @State private var timer = false
    var body: some View {
        ZStack {
            if let campus {
                FocusRoom(campus: campus, options: $store.library.preferences, timer: $timer) {
                    withAnimation { self.campus = nil }
                }.transition(.opacity.combined(with: .scale(scale: 1.06)))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("你要进入哪一所大学？").font(.title.bold()).padding(.vertical, 14)
                        ForEach(Campus.allCases, id: \.self) { school in
                            Button {
                                burst = true
                                withAnimation(.easeInOut(duration: 0.65)) { campus = school }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) { burst = false }
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    GeometryReader { size in
                                        Image(school.code).resizable().scaledToFill().frame(
                                            width: size.size.width, height: size.size.height
                                        ).clipped()
                                    }
                                    LinearGradient(
                                        colors: [.clear, .black.opacity(0.67)], startPoint: .center,
                                        endPoint: .bottom)
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(school.rawValue).font(.title2.bold())
                                            Text(school.english).font(.caption2).tracking(1)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right.circle.fill").font(.title)
                                    }.foregroundStyle(.white).padding(17)
                                }.frame(height: 186).clipShape(RoundedRectangle(cornerRadius: 21))
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 20).frame(maxWidth: 760)
                }
            }
            if campus == nil && store.hearts { Celebration().allowsHitTesting(false) }
            if burst { BurstView(point: CGPoint(x: 0.5, y: 0.5), kind: .gather).allowsHitTesting(false) }
        }.sheet(isPresented: $timer) { TimerPanel() }
    }
}
struct FocusRoom: View {
    @EnvironmentObject var store: Store
    let campus: Campus
    @Binding var options: Preferences
    @Binding var timer: Bool
    var leave: () -> Void
    @State private var notes = false
    @State private var files = false
    var body: some View {
        ZStack {
            Landscape(campus: campus, light: options.light, weather: options.weather)
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                ZStack {
                    if options.clock.visible {
                        Floating(layout: $options.clock) {
                            Text(tick.date, format: .dateTime.hour().minute().second())
                                .font(.system(size: 38, weight: .light, design: .rounded)).monospacedDigit()
                                .panel()
                        }
                    }
                    if options.timer.visible {
                        Floating(layout: $options.timer) {
                            Button {
                                timer = true
                            } label: {
                                if let s = store.library.journal.active {
                                    Label(
                                        s.subject.rawValue + "  " + clockText(s.effective(tick.date)),
                                        systemImage: s.running ? "timer" : "pause.fill"
                                    ).monospacedDigit().panel()
                                } else {
                                    Label("开始学习", systemImage: "play.fill").panel()
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                    if options.exam.visible {
                        Floating(layout: $options.exam) {
                            Text("距高考  \(remaining(tick.date)) 天").font(.headline).panel()
                        }
                    }
                }
            }
            Companion(layout: $options.cat, writing: false)
            VStack {
                HStack {
                    Button(action: leave) { Label(campus.rawValue, systemImage: "chevron.left") }
                    Spacer()
                    Button("计时", systemImage: "timer") { timer = true }.labelStyle(.iconOnly)
                    optionsMenu
                }.panel()
                Spacer()
                HStack(spacing: 26) {
                    Button("书桌", systemImage: "book") { notes = true }
                    Button("资料库", systemImage: "books.vertical") { files = true }
                }.panel()
            }.padding()
        }.fullScreenCover(isPresented: $notes) {
            VStack(spacing: 0) {
                Button("返回专注") { notes = false }.padding(.top)
                BookShelf()
            }
        }.sheet(isPresented: $files) { LibraryView() }
    }
    var optionsMenu: some View {
        Menu {
            Picker("时段", selection: $options.light) {
                ForEach(Light.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("天气", selection: $options.weather) {
                ForEach(Weather.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Toggle("时钟", isOn: $options.clock.visible)
            Toggle("学习计时", isOn: $options.timer.visible)
            Toggle("高考倒计时", isOn: $options.exam.visible)
            Toggle("小橘", isOn: $options.cat.visible)
        } label: {
            Image(systemName: "slider.horizontal.3").padding(.leading, 14)
        }
    }
    func remaining(_ date: Date) -> Int {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let goal = c.date(from: DateComponents(year: 2027, month: 6, day: 7))!
        return max(0, c.dateComponents([.day], from: c.startOfDay(for: date), to: goal).day ?? 0)
    }
}
extension View {
    func panel() -> some View {
        padding(.horizontal, 17).padding(.vertical, 12).foregroundStyle(.white)
            .background(.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 21))
    }
}
