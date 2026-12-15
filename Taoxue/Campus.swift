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
        // A shield and a round seal must keep their original proportions.
        let aspect = min(1, (logo?.size.width ?? 1) / max(1, logo?.size.height ?? 1))
        logo?.draw(
            in: CGRect(
                x: w * p.markX - length * aspect / 2, y: h * p.markY - length / 2, width: length * aspect,
                height: length),
            blendMode: .normal, alpha: p.markOpacity)
        guard
            let title = UIImage(named: school.code + "Title")?.withTintColor(color, renderingMode: .alwaysOriginal)
        else { return 146 * u }
        let a = 54 * u * title.size.width / title.size.height
        let subtitle = school.english as NSString
        let sub: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "TimesNewRomanPS-BoldMT", size: 12 * u) ?? .systemFont(ofSize: 12 * u),
            .foregroundColor: color, .kern: u,
        ]
        let b = subtitle.size(withAttributes: sub).width
        let left = (w - max(a, b) - 92 * u) / 2
        let mid = left + 92 * u + max(a, b) / 2
        logo?.draw(in: CGRect(x: left + 38 * u * (1 - aspect), y: 29 * u, width: 76 * u * aspect, height: 76 * u))
        title.draw(in: CGRect(x: mid - a / 2, y: 24 * u, width: a, height: 54 * u))
        subtitle.draw(at: CGPoint(x: mid - b / 2, y: 87 * u), withAttributes: sub)
        c.setFillColor(color.cgColor)
        c.fill(CGRect(x: w * 0.053, y: 123 * u, width: w * 0.894, height: 1.8 * u))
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
extension Campus {
    var place: String {
        switch self {
        case .fd: "邯郸校区"
        case .sj: "徐汇校区"
        case .zj: "紫金港校区"
        case .nj, .tj: ""
        }
    }
}

private struct Sky: View {
    let light: Light
    let weather: Weather
    var body: some View {
        let hues: [Int]
        switch light {
        case .dawn: hues = [0x9AC8E4, 0xFFEECD, 0xF9C0A7]
        case .day: hues = [0x92D2F7, 0xE1F4FE, 0xBDDFE5]
        case .dusk: hues = [0x696DAD, 0xFFBE91, 0xD88A72]
        case .night: hues = [0x070D27, 0x253B66, 0x111938]
        }
        return LinearGradient(
            colors: hues.map { Color(uiColor: UIColor(rgb: $0)) }, startPoint: .top, endPoint: .bottom
        )
        .overlay(
            weather == .rain
                ? Color.indigo.opacity(0.24) : (weather == .snow ? Color.white.opacity(0.34) : Color.clear)
        )
        .ignoresSafeArea()
    }
}
struct FocusView: View {
    @Environment(\.palette) private var colors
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
                        HStack {
                            Text("专注").font(.largeTitle.bold())
                            Spacer()
                            Button("计时", systemImage: "timer") { timer = true }
                        }.padding(.top, 12)
                        ForEach(Campus.focusDestinations, id: \.self) { school in
                            Button {
                                burst = true
                                withAnimation(.easeInOut(duration: 0.65)) { campus = school }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.95) { burst = false }
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    GeometryReader { size in
                                        Image(school.code).resizable().scaledToFit().frame(
                                            width: size.size.width, height: size.size.height
                                        ).background(Color(uiColor: UIColor(rgb: 0xc5d7e6))).clipped()
                                    }
                                    LinearGradient(
                                        colors: [.clear, .black.opacity(0.67)], startPoint: .center,
                                        endPoint: .bottom)
                                    HStack {
                                        VStack(alignment: .leading) {
                                            HStack(alignment: .lastTextBaseline) {
                                                Image(school.code + "Title").renderingMode(.template).resizable()
                                                    .scaledToFit().frame(height: 34)
                                                Text(school.place).font(.caption.weight(.semibold))
                                            }
                                            Text(school.english).font(.caption2).tracking(1)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right.circle.fill").font(.title)
                                    }.foregroundStyle(.white).padding(17)
                                }.frame(height: 233).clipShape(RoundedRectangle(cornerRadius: 23))
                            }.buttonStyle(TaoButton(compact: true, radius: 23)).accessibilityLabel(
                                school.rawValue + school.place)
                        }
                    }.padding(.horizontal, 20).padding(.bottom).frame(maxWidth: 760)
                }
            }
            if campus == nil && store.hearts { Celebration().allowsHitTesting(false) }
            if burst { BurstView(point: CGPoint(x: 0.5, y: 0.5), kind: .gather).allowsHitTesting(false) }
        }.background(colors.page.ignoresSafeArea()).sheet(isPresented: $timer) { TimerPanel() }
    }
}
struct FocusRoom: View {
    @EnvironmentObject var store: Store
    let campus: Campus
    @Binding var options: Preferences
    @Binding var timer: Bool
    var leave: () -> Void
    var body: some View {
        ZStack {
            Sky(light: options.light, weather: options.weather).animation(
                .easeInOut(duration: 0.68), value: options.light)
            Landscape(
                campus: campus, light: options.light, weather: options.weather, visible: store.tab == 2 && !timer
            )
            .id(campus)
            .shadow(color: .black.opacity(0.19), radius: 18, x: 1, y: 16)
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
                                    ).monospacedDigit()
                                } else {
                                    Label("开始学习", systemImage: "play.fill")
                                }
                            }.buttonStyle(TaoButton())
                        }
                    }
                    if options.exam.visible {
                        Floating(layout: $options.exam) {
                            Text("距高考  \(remaining(tick.date)) 天").font(.headline).panel()
                        }
                    }
                }
            }
            Companion(layout: $options.cat, writing: false, paused: timer)
            VStack {
                HStack {
                    Button(action: leave) {
                        HStack(spacing: 8) {
                            Image(systemName: "chevron.left")
                            Image(campus.code + "Title").renderingMode(.template).resizable().scaledToFit().frame(
                                height: 27)
                        }
                    }.accessibilityLabel("离开" + campus.rawValue)
                    Spacer()
                    Button("计时", systemImage: "timer") { timer = true }.labelStyle(.iconOnly)
                    optionsMenu
                }
                Spacer()
                HStack(spacing: 10) {
                    Button("书桌", systemImage: "book") { store.tab = 0 }
                    if let recent = store.recent {
                        Button("续写", systemImage: "pencil.tip") { store.resume(recent) }
                    }
                    Button("资料库", systemImage: "books.vertical") { store.tab = 1 }
                }.font(.subheadline.weight(.medium))
            }.padding(.horizontal, 14).padding(.vertical, 8)
        }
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
            Image(systemName: "slider.horizontal.3").accessibilityLabel("场景设置")
        }
    }
    func remaining(_ date: Date) -> Int {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let goal = c.date(from: DateComponents(year: 2027, month: 6, day: 7))!
        return max(0, c.dateComponents([.day], from: c.startOfDay(for: date), to: goal).day ?? 0)
    }
}
