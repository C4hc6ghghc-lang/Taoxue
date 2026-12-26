import SwiftUI
import UIKit

extension Palette {
    var page: Color { Color(uiColor: UIColor(rgb: background)) }
    var icon: Color { Color(uiColor: UIColor(rgb: symbols)) }
    var ink: Color { Color(uiColor: UIColor(rgb: text)) }
    var bar: Color { Color(uiColor: UIColor(rgb: toolbar)) }
    var accent: Color { Color(uiColor: UIColor(rgb: selection)) }
    var contrast: Color {
        let rgb =
            Double((selection >> 16) & 255) * 0.299 + Double((selection >> 8) & 255) * 0.587 + Double(
                selection & 255) * 0.114
        return rgb > 158 ? .black : .white
    }
}
private struct PaletteKey: EnvironmentKey { static let defaultValue = Palette() }
extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
private struct Finish: ViewModifier {
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceTransparency) private var solid
    let radius: CGFloat
    let selected: Bool
    let interactive: Bool
    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let base = selected ? colors.accent : colors.bar
        let opacity = selected ? 0.93 : colors.opacity
        if colors.glass && !solid {
            if #available(iOS 26.0, *) {
                if interactive {
                    content.glassEffect(.regular.tint(base.opacity(opacity)).interactive(), in: shape)
                } else {
                    content.glassEffect(.regular.tint(base.opacity(opacity)), in: shape)
                }
            } else {
                content.background(base.opacity(opacity), in: shape)
                    .background(.ultraThinMaterial, in: shape)
                    .overlay(
                        shape.stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.96), .white.opacity(0.05), .white.opacity(0.55)],
                                startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.9
                        ).allowsHitTesting(false)
                    )
                    .shadow(color: .black.opacity(0.09), radius: 7, y: 3)
            }
        } else {
            content.background(base, in: shape).overlay(
                shape.stroke(colors.ink.opacity(0.1), lineWidth: 0.6).allowsHitTesting(false))
        }
    }
}
extension View {
    func surfaceFinish(radius: CGFloat = 20, selected: Bool = false, interactive: Bool = false) -> some View {
        modifier(Finish(radius: radius, selected: selected, interactive: interactive))
    }
    func panel() -> some View {
        padding(.horizontal, 16).padding(.vertical, 11).surfaceFinish(radius: 22)
    }
    func themed(_ colors: Palette) -> some View {
        foregroundStyle(colors.ink).tint(colors.accent).buttonStyle(TaoButton())
            .environment(\.palette, colors)
    }
}
struct TaoButton: ButtonStyle {
    @Environment(\.palette) private var colors
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduce
    var selected = false
    var compact = false
    var radius: CGFloat = 18
    func makeBody(configuration: Configuration) -> some View {
        let foreground =
            configuration.role == .destructive ? Color.red : (selected ? colors.contrast : colors.icon)
        return configuration.label
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 0 : 11).padding(.vertical, compact ? 0 : 7)
            .frame(minHeight: compact ? 0 : 36)
            .contentShape(RoundedRectangle(cornerRadius: radius))
            .surfaceFinish(radius: radius, selected: selected, interactive: true)
            .opacity(enabled ? (configuration.isPressed ? 0.76 : 1) : 0.36)
            .scaleEffect(configuration.isPressed && !reduce ? 0.955 : 1)
            .animation(reduce ? nil : .spring(duration: 0.24, bounce: 0.27), value: configuration.isPressed)
    }
}

struct AppearanceSettings: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var palette: Palette
    var body: some View {
        NavigationStack {
            Form {
                InterfaceChooser()
                Section {
                    HStack(spacing: 13) {
                        Image(systemName: Instrument.pen.symbol).foregroundStyle(palette.contrast)
                            .frame(width: 44, height: 44).surfaceFinish(radius: 16, selected: true)
                        Image(systemName: "hand.draw").foregroundStyle(palette.icon)
                            .frame(width: 44, height: 44).surfaceFinish(radius: 16)
                        Text("移动纸张").font(.callout.weight(.medium))
                        Spacer()
                    }.padding(10).background(palette.bar, in: RoundedRectangle(cornerRadius: 22))
                }.listRowBackground(palette.page)
                ComfortSettings()
                Section("关于涛学") {
                    LabeledContent(
                        "当前版本",
                        value: (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                            ?? "—") + " ("
                            + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—") + ")"
                    )
                }
                Section {
                    Toggle("液态玻璃", isOn: $palette.glass)
                    if palette.glass { Adjust("着色浓度", $palette.opacity, 0.1...0.95) }
                } footer: {
                    if #available(iOS 26.0, *) {
                        Text("使用系统液态玻璃。开启系统的降低透明度后，控件会使用实色。")
                    } else {
                        Text("当前系统使用磨砂玻璃。iOS 26 及以上支持系统液态玻璃。")
                    }
                }
                Section("界面色调") {
                    ColorPicker("背景", selection: $palette.background.color, supportsOpacity: false)
                    ColorPicker("图标", selection: $palette.symbols.color, supportsOpacity: false)
                    ColorPicker("文字", selection: $palette.text.color, supportsOpacity: false)
                    ColorPicker("工具栏", selection: $palette.toolbar.color, supportsOpacity: false)
                    ColorPicker("选中状态", selection: $palette.selection.color, supportsOpacity: false)
                }
                Button("恢复默认黑白外观") { palette = Palette() }
            }.scrollContentBackground(.hidden).background(palette.page)
                .navigationTitle("外观").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { dismiss() } }
        }.themed(palette)
    }
}
