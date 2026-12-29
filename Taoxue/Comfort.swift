import SwiftUI
import UIKit

enum Performance: String, CaseIterable {
    case quality = "极致画质"
    case balanced = "智能均衡"
    case saver = "长续航"
    static var current: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: "power.mode") ?? "") ?? .balanced
    }
    static let changed = Notification.Name("TaoxueQualityChanged")
    static var constrained: Bool {
        let process = ProcessInfo.processInfo
        return current == .saver || process.isLowPowerModeEnabled || process.thermalState == .serious
            || process.thermalState == .critical
    }
    static var canWarmPage: Bool {
        !constrained && (current == .quality || ProcessInfo.processInfo.thermalState == .nominal)
    }
    // Preserve text, grid and ink sharpness in every mode. Only preload distance varies.
    static var tilePadding: CGFloat {
        constrained ? 0 : (current == .quality ? 120 : 40)
    }
}
enum EyeStyle: String, CaseIterable {
    case off = "关闭"
    case ivory = "柔和米白"
    case warm = "浅暖黄"
    case mint = "豆沙绿"
    case night = "深色夜读"
    case custom = "自定义"
    var rgb: Int {
        switch self {
        case .ivory: 0xE8D6B3
        case .warm: 0xFFC45B
        case .mint: 0x94CBA8
        default: 0xFFFFFF
        }
    }
}
enum TintZone: String, CaseIterable {
    case both = "纸张和资料"
    case paper = "只调纸张"
    case pdf = "只调资料"
    case whole = "整个界面"
}
struct ReadingFilter: View {
    var zone: TintZone
    @AppStorage("eye.mode") private var mode = EyeStyle.off
    @AppStorage("eye.opacity") private var amount = 0.24
    @AppStorage("eye.zone") private var scope = TintZone.both
    @AppStorage("eye.rgb") private var rgb = 0xF7CE95
    var body: some View {
        if mode != .off && (zone == scope || (scope == .both && zone != .whole)) {
            if mode == .night {
                Color.white.opacity(0.83 + 0.17 * amount).blendMode(.difference)
            } else {
                Color(uiColor: UIColor(rgb: mode == .custom ? rgb : mode.rgb)).opacity(amount)
            }
        }
    }
}
extension View {
    func readingTint(_ zone: TintZone = .paper) -> some View {
        overlay { ReadingFilter(zone: zone).allowsHitTesting(false).accessibilityHidden(true) }
    }
}
struct PanSettingsLink: View {
    @AppStorage(PaperPan.key) private var speed = PaperPan.initial
    var body: some View {
        Section {
            NavigationLink {
                PanSettings()
            } label: {
                LabeledContent {
                    Text(PaperPan.label(speed)).monospacedDigit()
                } label: {
                    Label("拖纸速度", systemImage: "hand.draw")
                }
            }.buttonStyle(.automatic)
        }
    }
}

struct ComfortSettings: View {
    var powerOnly = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("power.mode") private var power = Performance.balanced
    @AppStorage("eye.mode") private var mode = EyeStyle.off
    @AppStorage("eye.opacity") private var amount = 0.24
    @AppStorage("eye.zone") private var scope = TintZone.both
    @AppStorage("eye.rgb") private var rgb = 0xF7CE95
    var body: some View {
        if powerOnly { Section("书写与续航") {
            Picker("性能模式", selection: $power) {
                ForEach(Performance.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
            }
            .modifier(PerformanceChoices(large: typeSize.isAccessibilitySize))
            .onChange(of: power) { _, _ in
                NotificationCenter.default.post(name: Performance.changed, object: nil)
            }
            Text("大纸按屏幕分区绘制。长续航减少预加载和动效，保留格线、笔迹与导出清晰度。")
                .font(.footnote).foregroundStyle(.secondary)
        }
        } else { Section("护眼显示") {
            Picker("色调", selection: $mode) {
                ForEach(EyeStyle.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
            }.formChoices()
            if mode != .off {
                Picker("范围", selection: $scope) {
                    ForEach(TintZone.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
                }.formChoices()
                if mode == .custom { ColorPicker("自定义颜色", selection: $rgb.color, supportsOpacity: false) }
                Adjust("强度", $amount, 0.05...0.6)
                Text("试写  ·  学而时习之").foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 55)
                    .background(.white).readingTint(scope).clipShape(RoundedRectangle(cornerRadius: 10))
                Text("只改变屏幕显示。打印和导出保留原色。").font(.footnote).foregroundStyle(.secondary)
            }
        }
        }
    }
}

private struct PerformanceChoices: ViewModifier {
    let large: Bool
    func body(content: Content) -> some View {
        if large { content.pickerStyle(.navigationLink) } else { content.pickerStyle(.segmented) }
    }
}

struct PanSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var colors
    var body: some View {
        NavigationStack {
            PanSettings()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }
                    }
                }
        }
        .buttonStyle(.automatic)
        .tint(colors.accent)
        .presentationDragIndicator(.visible)
    }
}

struct PanSettings: View {
    private static let mirrorQueue = DispatchQueue(label: "com.taoxue.study.speed", qos: .utility)
    @AppStorage(PaperPan.key) private var saved = PaperPan.initial
    @Environment(\.palette) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    private var rate: Double { PaperPan.speed(saved) }
    private var value: Binding<Double> {
        Binding(get: { rate }, set: { saved = PaperPan.speed($0) })
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    Stepper(value: value, in: PaperPan.range, step: PaperPan.step) {
                        Text(PaperPan.label(rate))
                            .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                            .foregroundStyle(colors.accent).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }.accessibilityLabel("微调速度").accessibilityValue("\(PaperPan.label(rate))")
                    Slider(value: value, in: PaperPan.range, step: PaperPan.step) {
                        Text("拖纸速度")
                    } minimumValueLabel: {
                        Image(systemName: "tortoise").accessibilityHidden(true)
                    } maximumValueLabel: {
                        Image(systemName: "hare").accessibilityHidden(true)
                    }
                    .accessibilityValue(PaperPan.label(rate))
                    .accessibilityIdentifier("paper.speed.slider")
                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 2 : 4)
                    ) {
                        ForEach([1.0, 2.0, 4.0, 6.0], id: \.self) { preset in
                            let picked = rate == preset
                            Button {
                                saved = preset
                            } label: {
                                Text(PaperPan.label(preset)).font(.body.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .foregroundStyle(picked ? colors.contrast : colors.accent)
                                    .background(
                                        picked ? colors.accent : colors.accent.opacity(0.08), in: Capsule()
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(picked ? .isSelected : [])
                            .accessibilityIdentifier("paper.preset.\(Int(preset))")
                        }
                    }
                }.padding(.vertical, 5)
            } footer: {
                Text("移动纸张时用单指拖，书写时用双指拖。写字和捏合缩放保持原来的手感。")
            }
            Section {
                PanSample(rate: rate, tint: colors.accent)
                    .frame(height: 164)
                    .listRowInsets(EdgeInsets())
            } header: {
                Text("在这里试拖")
            } footer: {
                Text("单指左右拖动方格纸，松手回到中间。设置自动保存，草稿和资料批注共用。")
            }
        }
        .buttonStyle(.automatic)
        .navigationTitle("拖纸速度").navigationBarTitleDisplayMode(.inline)
        .onChange(of: saved) { _, value in
            // Serialize small writes so the last tick always wins. No writes on pan.
            Self.mirrorQueue.async { try? PanPreference.mirror(value) }
        }
    }
}

// Only this small sample updates while tracking. It owns no real page, undo
// manager, or storage, and never writes to the user's book.
private struct PanSample: View {
    let rate: Double
    let tint: Color
    @GestureState private var travel: CGFloat = 0
    var body: some View {
        GeometryReader { proxy in
            let factor = CGFloat(rate)
            let shift = travel * factor
            let center = proxy.size.width / 2
            ZStack {
                Canvas { context, size in
                    var grid = Path()
                    let step: CGFloat = 20
                    let start = (center + shift).truncatingRemainder(dividingBy: step) - step
                    for x in stride(from: start, through: size.width, by: step) {
                        grid.move(to: CGPoint(x: x, y: 0))
                        grid.addLine(to: CGPoint(x: x, y: size.height))
                    }
                    for y in stride(from: CGFloat(2), through: size.height, by: step) {
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                    }
                    context.stroke(grid, with: .color(tint.opacity(0.18)), lineWidth: 0.7)
                    let pitch: CGFloat = 200
                    let head = (center + shift).truncatingRemainder(dividingBy: pitch) - pitch
                    let number = Int(((head - center - shift) / pitch).rounded())
                    for (index, x) in stride(from: head, through: size.width + 35, by: pitch).enumerated() {
                        let marker = Text("\(number + index)").font(.title3.monospacedDigit().weight(.medium))
                            .foregroundColor(tint)
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - 24, y: 58, width: 48, height: 48)),
                            with: .color(tint.opacity(0.12)))
                        context.draw(marker, at: CGPoint(x: x, y: 82))
                    }
                }
                VStack {
                    Image(systemName: "arrowtriangle.down.fill")
                    Spacer()
                    Image(systemName: "arrow.left.and.right")
                }.padding(10).foregroundStyle(tint)
            }
            .clipped().contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 8).updating($travel) { drag, value, _ in
                    value = drag.translation.width
                })
        }.accessibilityHidden(true)
    }
}
