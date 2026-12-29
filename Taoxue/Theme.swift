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
// A local display preference. Changing material never changes stored ink or paper.
enum GlassAppearance: String, CaseIterable {
    static let key = "interface.glassAppearance"
    case original, clear

    @available(iOS 26.0, *)
    var material: Glass {
        switch self {
        case .original: .regular
        case .clear: .clear
        }
    }
}

private struct GlassAppearanceKey: EnvironmentKey {
    static let defaultValue = GlassAppearance.original
}
extension EnvironmentValues {
    var glassAppearance: GlassAppearance {
        get { self[GlassAppearanceKey.self] }
        set { self[GlassAppearanceKey.self] = newValue }
    }
}

// Let the system animate the material. Give the glyph a separate, immediate
// response even for a short tap or a white backdrop. Never shrink the hit area.
private struct PressResponse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    let down: Bool
    func body(content: Content) -> some View {
        content
            .scaleEffect(down && !still ? 0.89 : 1)
            .opacity(down ? (still ? 0.54 : 0.72) : 1)
            .animation(still || down ? nil : .spring(duration: 0.30, bounce: 0.27), value: down)
    }
}

struct IconPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(PressResponse(down: configuration.isPressed))
            .contentShape(Rectangle())
    }
}

private struct Finish: ViewModifier {
    @Environment(\.glassAppearance) private var appearance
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
                let material = appearance.material
                let glass = selected ? material.tint(base.opacity(0.88)) : material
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
        foregroundStyle(colors.interfaceColors.ink).tint(colors.interfaceColors.accent).buttonStyle(TaoButton())
            .environment(\.palette, colors.interfaceColors)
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

extension Palette {
    func symbol(_ name: String) -> Color { icon }
}

struct QuickPreferences: View {
    @EnvironmentObject var store: Store
    @Environment(\.taoStyle) private var style
    @AppStorage("eye.mode") private var eye = EyeStyle.off
    @AppStorage("ink.neaten") private var tidy = false
    @AppStorage("writing.floating") private var floating = false
    let close: () -> Void
    let expand: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("设置").font(.title2.bold())
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("关闭设置")
            }
            Divider()
            Toggle("液态玻璃", isOn: $store.library.preferences.look.glass)
            if style == .simple { Toggle("悬浮工具栏", isOn: $floating) }
            Toggle("整理笔迹", isOn: $tidy)
            HStack {
                Text("护眼显示")
                Spacer()
                Picker("护眼显示", selection: $eye) {
                    ForEach(EyeStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden()
            }
            Divider()
            Button(action: expand) {
                HStack {
                    Text("全部设置").fontWeight(.medium)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.accessibilityIdentifier("settings.all")
        }.buttonStyle(IconPress()).padding(20).background(.background, in: RoundedRectangle(cornerRadius: 26))
            .shadow(color: .black.opacity(0.1), radius: 20, y: 5)
            .accessibilityAddTraits(.isModal)
    }
}

private enum SettingPage: String, CaseIterable {
    case display = "外观与显示", layout = "导航与布局", pen = "画笔与书写", pan = "手势与拖纸"
    case paper = "纸张与模板", reading = "资料与阅读", focus = "专注与计时", power = "性能与节能"
    case storage = "存储与备份", about = "关于涛学"
    var details: (String, String) {
        switch self {
        case .display: ("sun.max", "护眼 色调 原版 清透 液态玻璃 夜读")
        case .layout: ("rectangle.split.2x1", "简约 经典 位置 左侧 底部 自动隐藏 悬浮 固定 工具栏 沉浸")
        case .pen: ("pencil.tip", "自动整理笔迹 钢笔 中性笔 铅笔 粗细 颜色 手指 手写笔")
        case .pan: ("hand.draw", "移动 速度 灵敏度 试拖")
        case .paper: ("doc", "新建 默认 规格 A4 大学 信纸 方格 横线")
        case .reading: ("books.vertical", "连续 滚动 翻页 分栏 草稿 封面 列表")
        case .focus: ("timer", "小橘 提醒 休息")
        case .power: ("battery.75percent", "续航 省电 画质 耗电 性能")
        case .storage: ("externaldrive", "完整备份 恢复 原件 本地")
        case .about: ("info.circle", "版本 构建号")
        }
    }
}

struct StudySettings: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @AppStorage(InterfaceStyle.key) private var layout = InterfaceStyle.simple
    @AppStorage(GlassAppearance.key) private var glassAppearance = GlassAppearance.original
    @AppStorage("home.dock") private var dock = DockLocation.automatic
    @AppStorage("home.hide") private var hide = true
    @AppStorage("paper.format") private var format = SheetSize.a4
    @AppStorage("paper.pattern") private var pattern = Pattern.grid
    @AppStorage("paper.campus") private var campus = ""
    @AppStorage("annotate.continuous") private var continuous = true
    @AppStorage("notebook.continuous") private var notebooks = false
    @AppStorage("split.documentFirst") private var first = true
    @AppStorage("library.presentation.v2") private var library = "auto"
    let backup: () -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(SettingPage.allCases.filter { search.isEmpty ||
                    ($0.rawValue + " " + $0.details.1).localizedStandardContains(search)
                }, id: \.self) { page in
                    NavigationLink {
                        destination(page).navigationTitle(page.rawValue).navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label(page.rawValue, systemImage: page.details.0).frame(minHeight: 36)
                    }
                }
            }.navigationTitle("设置").searchable(text: $search, prompt: "搜索设置")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }.buttonStyle(.automatic).tint(Color.primary)
    }
    private func destination(_ page: SettingPage) -> AnyView {
        switch page {
        case .display:
            return AnyView(Form {
                Section {
                    Toggle("液态玻璃", isOn: $store.library.preferences.look.glass)
                    if #available(iOS 26.0, *), store.library.preferences.look.glass {
                        Picker("玻璃样式", selection: $glassAppearance) {
                            Text("原版").tag(GlassAppearance.original)
                            Text("清透").tag(GlassAppearance.clear)
                        }.pickerStyle(.segmented).accessibilityIdentifier("settings.glass")
                    }
                } footer: {
                    Text("系统 26 起可选原版或清透玻璃。开启系统的降低透明度后显示实色。")
                }
                ComfortSettings()
            })
        case .layout:
            return AnyView(Form {
                InterfaceChooser()
                if layout == .simple {
                    Section {
                        Picker("导航位置", selection: $dock) {
                            ForEach(DockLocation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.accessibilityIdentifier("settings.dock")
                        Toggle("5 秒后自动隐藏", isOn: $hide)
                    } footer: {
                        Text("上下滚动或点边缘的小把手唤回。窄窗口使用底部导航。")
                    }
                    WritingPreferences()
                }
            })
        case .pen: return AnyView(HomePenPreferences())
        case .pan: return AnyView(PanSettings())
        case .power: return AnyView(Form { ComfortSettings(powerOnly: true) })
        case .paper:
            return AnyView(Form {
                Section("书桌新建时使用") {
                    Picker("尺寸", selection: $format) {
                        ForEach(SheetSize.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    Picker("底纹", selection: $pattern) {
                        ForEach(Pattern.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("大学信纸", selection: $campus) {
                        Text("无").tag("")
                        ForEach(Campus.allCases, id: \.self) { Text($0.rawValue).tag($0.rawValue) }
                    }
                }
            })
        case .reading:
            return AnyView(Form {
                Section("连续翻页") {
                    Toggle("资料和草稿", isOn: $continuous)
                    Toggle("笔记本", isOn: $notebooks)
                }
                Section {
                    Toggle("新分栏默认资料在左", isOn: $first)
                    Picker("资料库显示", selection: $library) {
                        Text("自动").tag("auto")
                        Text("封面").tag("covers")
                        Text("列表").tag("list")
                    }
                }
            })
        case .focus:
            return AnyView(Form {
                Toggle("计时中提醒休息", isOn: $store.library.preferences.remind)
                    .onChange(of: store.library.preferences.remind) { _, _ in store.notify() }
                Toggle("书写时显示小橘", isOn: $store.library.preferences.editorCat.visible)
            })
        case .storage:
            return AnyView(Form {
                LabeledContent("本地本子", value: String(store.library.books.count))
                LabeledContent("本地资料", value: String(store.library.files.count))
                Section {
                    Button("完整备份", action: backup)
                } footer: {
                    Text("恢复时请前往资料库，在导入方式中选择「恢复备份」。")
                }
            })
        case .about:
            return AnyView(Form {
                LabeledContent("版本", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                LabeledContent("构建号", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—")
            })
        }
    }
}

private struct HomePenPreferences: View {
    @AppStorage("ink.neaten") private var tidy = false
    @AppStorage("ink.pencilOnly.iPad") private var pencilOnly = false
    @AppStorage("ink.rack.v20") private var data = Data()
    @AppStorage("ink.color") private var color = 0x111111
    @AppStorage("ink.width") private var width = 3.0
    private var rack: PenRack { PenRack.restore(data, color: color, width: width) }
    private func save(_ mode: Instrument, value: Double? = nil) {
        var next = rack
        next.remember(mode, color: next[mode].color, width: value ?? next[mode].width)
        if let encoded = try? JSONEncoder().encode(next) { data = encoded }
    }
    var body: some View {
        Form {
            Section("下次打开时使用") {
                Picker("常用笔", selection: Binding(get: { rack.last }, set: { save($0) })) {
                    ForEach(Instrument.allCases.filter { $0.canWrite }, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Adjust("粗细", Binding(get: { rack[rack.last].width }, set: { save(rack.last, value: $0) }), 0.5...40)
            }
            Section {
                Toggle("自动整理笔迹", isOn: $tidy)
                if UIDevice.current.userInterfaceIdiom == .pad {
                    Toggle("只用手写笔写字", isOn: $pencilOnly)
                }
            } footer: {
                Text("若第三方笔不能书写，请关闭「只用手写笔写字」。在纸上再点当前笔，可随时换笔和颜色。")
            }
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

// Keep the track quiet. Only the selection moves and refracts the background.
// Use the same material at rest, under a finger, and during a slide.
struct SelectionLens: ViewModifier {
    @Environment(\.palette) private var colors
    @Environment(\.glassAppearance) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var solid
    var visible = true
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.0, *), colors.glass && !solid {
            let lens = appearance.material.tint(colors.ink.opacity(0.14)).interactive()
            content.glassEffect(visible ? lens : .identity, in: Capsule())
        } else {
            content.background(colors.accent.opacity(visible ? 0.14 : 0), in: Capsule())
        }
    }
}

struct SelectionKey: ButtonStyle {
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(PressResponse(down: configuration.isPressed))
            .modifier(SelectionLens(visible: selected || configuration.isPressed))
            .contentShape(Rectangle())
    }
}

struct SelectionTrack: ViewModifier {
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceTransparency) private var solid
    func body(content: Content) -> some View {
        content.background(colors.bar.opacity(colors.glass && !solid ? 0.72 : 1), in: Capsule())
            .overlay { Capsule().strokeBorder(colors.ink.opacity(0.075), lineWidth: 0.6).allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.05), radius: 7, y: 3)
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
    // Share a rendering container, not one touch surface. Each button
    // owns its glass so a press only deforms the control under the finger.
    func writingCluster() -> some View {
        GlassRow { self.environment(\.inWritingCluster, true).padding(3) }
    }
}

struct WritingKey: ButtonStyle {
    @Environment(\.palette) private var colors
    @Environment(\.glassAppearance) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.isEnabled) private var enabled
    @Environment(\.inWritingCluster) private var grouped
    var selected = false

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        let down = enabled && configuration.isPressed
        let label = configuration.label
            .modifier(PressResponse(down: down))
            .opacity(enabled ? 1 : 0.36)
            .contentShape(Rectangle())
        if #available(iOS 26.0, *), colors.glass && !solid {
            let glass = appearance.material
            let dark = selected && !grouped
            let base = dark ? glass.tint(colors.accent.opacity(0.9)) : glass
            label.background {
                // Keep selection visible even where adjacent glass keys merge.
                Capsule().fill(colors.ink.opacity(down ? 0.22 : selected && grouped ? 0.13 : 0))
                    .padding(2)
            }
            .glassEffect(base.interactive(), in: Capsule())
        } else {
            let active = grouped ? colors.ink.opacity(0.13) : colors.accent
            label.background(selected ? active : colors.bar, in: Capsule())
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
                Text("点书写界面右上角的向上箭头进入沉浸。开启自动模式后，连续书写并停笔片刻也可进入。悬浮时拖动左端的六个点，轻点可在本次书写中固定回顶部。")
            }
        }
    }
}
