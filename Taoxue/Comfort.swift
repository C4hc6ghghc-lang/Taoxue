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
    static func scale(size: CGSize, zoom: CGFloat, display: CGFloat) -> CGFloat {
        let low = constrained
        let high = current == .quality && !low
        let extent = CGFloat(low ? 2150 : (high ? 3900 : 3020))
        let density = max(0.5, min(display, display * zoom * (low ? 1 : 1.18)))
        return min(extent / max(1, size.width, size.height), high ? display : density)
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
struct ComfortSettings: View {
    @AppStorage("paper.speed") private var speed = 1.0
    @AppStorage("power.mode") private var power = Performance.balanced
    @AppStorage("eye.mode") private var mode = EyeStyle.off
    @AppStorage("eye.opacity") private var amount = 0.24
    @AppStorage("eye.zone") private var scope = TintZone.both
    @AppStorage("eye.rgb") private var rgb = 0xF7CE95
    var body: some View {
        Section("书写与续航") {
            HStack {
                Text("拖动灵敏度")
                Slider(value: $speed, in: 0.5...4, step: 0.25)
                Text(String(format: "%.3g×", speed)).monospacedDigit()
                Button("还原") { speed = 1 }.buttonStyle(.borderless)
            }
            Text("移动纸张时单指拖动，书写时双指拖动。只改变移动距离，不改变笔尖位置。").font(.footnote).foregroundStyle(.secondary)
            Picker("性能模式", selection: $power) {
                ForEach(Performance.allCases, id: \.self) { v in Text(v.rawValue).tag(v) }
            }
            .pickerStyle(.segmented)
            .onChange(of: power) { _, _ in NotificationCenter.default.post(name: Performance.changed, object: nil)
            }
            Text("在大纸上长时间写字，可选长续航。仅调整纸面预览、保存节奏和动效，笔迹与导出清晰度不变。")
                .font(.footnote).foregroundStyle(.secondary)
        }
        Section("护眼显示") {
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
