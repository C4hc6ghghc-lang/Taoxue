import SwiftUI
import UIKit

extension Palette {
    var page: Color { Color(uiColor: UIColor(rgb: background)) }
    var icon: Color { Color(uiColor: UIColor(rgb: symbols)) }
    var ink: Color { Color(uiColor: UIColor(rgb: text)) }
    var bar: Color { Color(uiColor: UIColor(rgb: toolbar)) }
    var accent: Color { Color(uiColor: UIColor(rgb: selection)) }
    var contrast: Color { usesDarkLabel ? .black : .white }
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
                // Keep the system lens untinted except for active controls.
                let glass = selected ? Glass.clear.tint(base.opacity(0.86)) : Glass.clear
                if interactive {
                    content.glassEffect(glass.interactive(), in: shape)
                } else {
                    content.glassEffect(glass, in: shape)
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
        foregroundStyle(colors.presented.ink).tint(colors.presented.accent).buttonStyle(TaoButton())
            .environment(\.palette, colors.presented)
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
    @State private var reset = false
    var body: some View {
        NavigationStack {
            Form {
                PanSettingsLink()
                InterfaceChooser()
                WritingPreferences()
                ColorChoice(palette: $palette)
                Section {
                    Toggle("液态玻璃", isOn: $palette.glass)
                    if palette.glass {
                        if #available(iOS 26.0, *) {
                            Text("清透").foregroundStyle(.secondary)
                        } else {
                            Adjust("着色浓度", $palette.opacity, 0.1...0.95)
                        }
                    }
                } footer: {
                    if #available(iOS 26.0, *) {
                        Text("使用原生清透玻璃。系统开启「降低透明度」时会改用实色。")
                    } else {
                        Text("当前系统使用磨砂玻璃。iOS 26 及以上支持系统液态玻璃。")
                    }
                }
                if palette.paletteIndex == 0 {
                    Section("界面色调") {
                        ColorPicker("背景", selection: $palette.background.color, supportsOpacity: false)
                        ColorPicker("图标", selection: $palette.symbols.color, supportsOpacity: false)
                        ColorPicker("文字", selection: $palette.text.color, supportsOpacity: false)
                        ColorPicker("工具栏", selection: $palette.toolbar.color, supportsOpacity: false)
                        ColorPicker("选中状态", selection: $palette.selection.color, supportsOpacity: false)
                    }
                }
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
                    Button("恢复默认黑白外观", role: .destructive) { reset = true }
                        .confirmationDialog("恢复默认黑白外观？", isPresented: $reset, titleVisibility: .visible) {
                            Button("恢复默认", role: .destructive) { palette = Palette() }
                        } message: {
                            Text("会重置界面配色与玻璃效果，笔迹、纸张和拖纸速度保持不变。")
                        }
                }
            }.scrollContentBackground(.hidden).background(palette.presented.page)
                .navigationTitle("外观").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                }
        }.environment(\.palette, palette.presented)
            .tint(palette.presented.accent).buttonStyle(.automatic)
    }
}

private struct ColorChoice: View {
    @Binding var palette: Palette
    private func sample(_ tone: PaperTone) -> Palette {
        var p = palette
        p.tone = tone
        return p.presented
    }
    var body: some View {
        Section {
            Picker("界面配色", selection: $palette.paletteIndex) {
                Text("自定义").tag(0)
                Text("月白").tag(1)
                Text("淡彩").tag(2)
            }.pickerStyle(.segmented)
            if palette.isMoon {
                Horizon(palette: palette.presented).frame(height: 78)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityLabel("月白，暖白底色与灰蓝色工具")
            } else if palette.tone != nil {
                HStack(spacing: 8) {
                    ForEach(PaperTone.allCases, id: \.self) { tone in
                        let picked = palette.tone == tone
                        let accent = Color(uiColor: UIColor(rgb: tone.tones.accent))
                        Button {
                            palette.lastTone = tone
                            palette.tone = tone
                        } label: {
                            VStack(spacing: 7) {
                                Horizon(palette: sample(tone)).frame(height: 52)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(alignment: .topLeading) {
                                        if picked {
                                            Image(systemName: "checkmark.circle.fill")
                                                .symbolRenderingMode(.palette).foregroundStyle(.white,accent)
                                                .font(.headline).padding(5)
                                        }
                                    }.padding(.horizontal, 5)
                                Text(tone.rawValue).font(.subheadline.weight(.medium))
                            }
                            .foregroundStyle(accent)
                            .padding(.vertical, 10).frame(maxWidth: .infinity)
                            .background(
                                accent.opacity(picked ? 0.10 : 0.035), in: RoundedRectangle(cornerRadius: 17)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 17).stroke(
                                    accent.opacity(picked ? 0.52 : 0), lineWidth: 1.5)
                            )
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(picked ? .isSelected : [])
                    }
                }
            }
        } footer: {
            Text("只改变界面，笔色和纸张保持原样。选择自定义可恢复原有配色。")
        }
    }
}

extension Palette {
    func symbol(_ name: String) -> Color {
        guard tone != nil else { return icon }
        switch name {
        case "pencil.and.ruler", "square.and.pencil", "note.text", "highlighter", "sun.horizon":
            return Color(uiColor: UIColor(rgb: 0xA05A13))
        case "rectangle.split.2x1", "rectangle.3.group", "photo", "books.vertical", "book.closed":
            return Color(uiColor: UIColor(rgb: 0x10776D))
        case "eraser", "timer", "heart", "paintpalette":
            return Color(uiColor: UIColor(rgb: 0xAD456E))
        default: return icon
        }
    }
}

struct GlassRow<Items: View>: View {
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceTransparency) private var solid
    @ViewBuilder var items: () -> Items
    var body: some View {
        if #available(iOS 26.0, *), colors.glass && !solid {
            GlassEffectContainer(spacing: 2) { items() }
        } else {
            items()
        }
    }
}

struct GlassChoice: ViewModifier {
    let selected: Bool
    var radius: CGFloat = 14
    @Environment(\.palette) private var colors
    func body(content: Content) -> some View {
        if selected {
            content.surfaceFinish(radius: radius, selected: true, interactive: true)
        } else {
            content
        }
    }
}

// One native interactive lens, on a quiet track. Avoid layering multiple
// glass surfaces over each other while a finger is moving.
struct SelectionLens: ViewModifier {
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceTransparency) private var solid
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *), colors.glass && !solid {
            content.glassEffect(.clear.tint(colors.accent.opacity(0.12))
                .interactive(), in: Capsule())
        } else {
            content.background(colors.accent.opacity(0.14), in: Capsule())
        }
    }
}

struct SelectionTrack: ViewModifier {
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceTransparency) private var solid
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *), colors.glass && !solid {
            content.glassEffect(.clear.interactive(), in: Capsule())
        } else {
            content.background(colors.bar.opacity(colors.glass && !solid ? 0.78 : 1), in: Capsule())
                .overlay { Capsule().strokeBorder(colors.ink.opacity(0.07), lineWidth: 0.6).allowsHitTesting(false) }
        }
    }
}

private struct WritingClusterKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var inWritingCluster: Bool {
        get { self[WritingClusterKey.self] }
        set { self[WritingClusterKey.self] = newValue }
    }
}

extension Palette {
    // Respect custom pale accents without letting a selected glyph disappear.
    var keyInk: Color {
        let a = Self.luminance(selection) + 0.05
        let b = Self.luminance(toolbar) + 0.05
        return max(a,b) / min(a,b) >= 3 ? accent : ink
    }
}

extension View {
    // One interactive native glass surface per related group. Child keys
    // supply their own tap target and state, with no glass stacked on glass.
    func writingCluster() -> some View {
        environment(\.inWritingCluster, true)
            .padding(3).surfaceFinish(radius: 25, interactive: true)
    }
}

struct WritingKey: ButtonStyle {
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.isEnabled) private var enabled
    @Environment(\.inWritingCluster) private var grouped
    var selected = false

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label.opacity(enabled ? 1 : 0.36)
        if grouped {
            label.background {
                Capsule().fill(colors.accent.opacity(configuration.isPressed ? 0.21 : selected ? 0.12 : 0))
                    .padding(2)
            }
        } else if #available(iOS 26.0, *), colors.glass && !solid {
            let glass = selected ? Glass.clear.tint(colors.accent.opacity(0.86)) : Glass.clear
            label.glassEffect(glass.interactive(), in: Capsule())
        } else {
            label.background(selected ? colors.accent : colors.bar, in: Capsule())
                .opacity(configuration.isPressed ? 0.57 : 1)
        }
    }
}

private struct WritingPreferences: View {
    @AppStorage(InterfaceStyle.key) private var layout = InterfaceStyle.simple
    @AppStorage("writing.floating") private var floating = false
    @AppStorage("writing.automatic") private var automatic = false
    var body: some View {
        if layout == .simple {
            Section {
                Picker("书写工具栏", selection: $floating) {
                    Text("顶部固定").tag(false)
                    Text("自由悬浮").tag(true)
                }
                Toggle("自动进入沉浸", isOn: $automatic)
            } header: {
                Text("书写")
            } footer: {
                Text("点书写界面右上角的向上箭头进入沉浸。开启自动模式后，连续书写并停笔片刻也可进入。悬浮时拖动左端的六个点，轻点可固定回顶部。")
            }
        }
    }
}
