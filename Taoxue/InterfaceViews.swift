import UIKit
import SwiftUI

private struct InterfaceStyleKey: EnvironmentKey {
    static let defaultValue = InterfaceStyle.simple
}

extension EnvironmentValues {
    var taoStyle: InterfaceStyle {
        get { self[InterfaceStyleKey.self] }
        set { self[InterfaceStyleKey.self] = newValue }
    }
}

// System pickers in Forms commonly turn into an edge-anchored menu on iPad.
struct FormChoiceStyle: ViewModifier {
    @Environment(\.taoStyle) var style
    func body(content: Content) -> some View {
        if style == .simple {
            content.pickerStyle(.navigationLink)
        } else {
            content
        }
    }
}

extension View {
    func formChoices() -> some View { modifier(FormChoiceStyle()) }
}

struct InterfaceChooser: View {
    @AppStorage(InterfaceStyle.key) private var style = InterfaceStyle.simple
    @Environment(\.palette) private var colors
    var body: some View {
        Section("界面布局") {
            HStack(spacing: 14) {
                ForEach(InterfaceStyle.allCases) { choice in
                    let selected = choice == style
                    Button {
                        style = choice
                    } label: {
                        VStack(alignment: .leading, spacing: 9) {
                            miniature(choice)
                                .foregroundStyle(colors.ink)
                                .padding(8)
                                .background(colors.page, in: RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12).stroke(
                                        colors.accent.opacity(selected ? 1 : 0.12), lineWidth: selected ? 2 : 1))
                            HStack(spacing: 6) {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(colors.accent.opacity(selected ? 1 : 0.35))
                                Text(choice.title).font(.headline).foregroundStyle(colors.ink)
                            }
                            Text(choice.hint).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.title + "，" + choice.hint)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("layout." + choice.rawValue)
                }
            }.padding(.vertical, 4)
        }
    }

    private func miniature(_ choice: InterfaceStyle) -> some View {
        HStack(spacing: 6) {
            if choice == .simple {
                VStack(spacing: 5) {
                    ForEach(HomeArea.allCases) { item in
                        Image(systemName: item.symbol).font(.system(size: 8))
                    }
                }.frame(width: 18).frame(maxHeight: .infinity)
                    .background(colors.bar, in: RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Capsule().frame(width: 28, height: 4)
                    Spacer()
                    Image(systemName: choice == .simple ? "plus" : "ellipsis").font(.system(size: 9))
                }
                if choice == .simple {
                    HStack(spacing: 3) {
                        ForEach(0..<3) { _ in
                            Capsule().fill(colors.accent.opacity(0.18)).frame(height: 8)
                        }
                    }
                }
                ForEach(0..<3) { _ in
                    RoundedRectangle(cornerRadius: 3).fill(colors.ink.opacity(0.08))
                }
            }.padding(6).background(colors.bar, in: RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .topTrailing) {
                    if choice == .classic {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(0..<4) { _ in
                                Capsule().frame(width: 29, height: 2).opacity(0.6)
                            }
                        }.padding(8).background(colors.bar, in: RoundedRectangle(cornerRadius: 7))
                            .shadow(color: .black.opacity(0.20), radius: 3, y: 2).padding(5).padding(.top, 6)
                    }
                }
        }.frame(height: 76).accessibilityHidden(true)
    }
}

// One passive rim for the whole dock. UIKit still owns each lens and its touch tracking.
struct HomeNavigation: View {
    @Environment(\.palette) private var colors
    @Environment(\.glassAppearance) private var appearance
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Binding var selection: HomeArea
    let count: Int
    let vertical: Bool
    let tracking: (Bool) -> Void

    var body: some View {
        NativeDock(selection: $selection, count: count, vertical: vertical,
                   material: colors.glass && !solid ? appearance : nil, tracking: tracking)
            .frame(maxWidth: vertical ? 60 : 382)
            .frame(width: vertical ? 60 : nil, height: vertical ? 282 : 56)
            .background {
                Capsule(style: .continuous)
                    .fill(colors.ink.opacity(solid ? 0.12 : 0.065))
                    .overlay {
                        Capsule(style: .continuous).strokeBorder(colors.ink.opacity(0.09), lineWidth: 0.5)
                    }
                    .padding(-6).allowsHitTesting(false).accessibilityHidden(true)
            }
            .sensoryFeedback(.selection, trigger: selection)
    }
}

private struct NativeDock: UIViewRepresentable {
    @Binding var selection: HomeArea
    let count: Int
    let vertical: Bool
    let material: GlassAppearance?
    let tracking: (Bool) -> Void

    func makeUIView(context: Context) -> DockView { DockView(frame: .zero) }
    func updateUIView(_ view: DockView, context: Context) {
        view.choose = { selection = $0 }
        view.tracking = tracking
        view.update(selection, count: count, vertical: vertical, material: material)
    }
}

private final class DockView: UIView {
    var choose: (HomeArea) -> Void = { _ in }
    var tracking: (Bool) -> Void = { _ in }
    private var material: GlassAppearance?
    private var selection = HomeArea.desk
    private var vertical = true
    private var count = -1
    private let buttons = HomeArea.allCases.map { _ in UIButton(type: .system) }
    private let shade = UIView()
    private var pressed: UIButton?
    private let badge = UILabel()
    private var lens: UIVisualEffectView?
    private var sliding = false
    private var hover: Int?
    private let gap: CGFloat = 14

    override init(frame: CGRect) {
        super.init(frame: frame)
        // A flat, unfiltered selection behind the clear button. The rail
        // itself is on nearly white paper, so it has no contrast to refract.
        shade.isUserInteractionEnabled = false
        shade.isAccessibilityElement = false
        shade.backgroundColor = .black
        addSubview(shade)
        for (area, button) in zip(HomeArea.allCases, buttons) {
            addSubview(button)
            button.accessibilityIdentifier = "home.\(area.rawValue)"
            button.accessibilityLabel = area.title
            button.addAction(UIAction { [weak self] _ in self?.choose(area) }, for: .primaryActionTriggered)
            button.addTarget(self, action: #selector(beginTouch(_:)), for: [.touchDown, .touchDragEnter])
            button.addTarget(self, action: #selector(endTouch), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        }
        badge.font = .systemFont(ofSize: 10, weight: .bold)
        badge.textAlignment = .center
        badge.textColor = .white
        badge.backgroundColor = .systemRed
        badge.layer.cornerRadius = 8
        badge.clipsToBounds = true
        badge.isAccessibilityElement = false
        badge.isUserInteractionEnabled = false
        addSubview(badge)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(slide(_:)))
        pan.delaysTouchesBegan = false
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
    }
    required init?(coder: NSCoder) { nil }

    @objc private func beginTouch(_ sender: UIButton) {
        pressed = sender
        tracking(true)
        positionShade(under: sender.frame, held: true)
    }

    @objc private func endTouch() {
        pressed = nil
        guard !sliding else { return }
        tracking(false)
        setNeedsLayout()
    }

    // Leave the edge of the optical surface exposed. All highlights,
    // refraction, touch deformation and motion remain system-rendered.
    private func positionShade(under frame: CGRect, held: Bool) {
        guard #available(iOS 26.0, *), material == .clear, !frame.isEmpty else {
            shade.isHidden = true
            return
        }
        shade.isHidden = false
        shade.frame = frame.insetBy(dx: 3, dy: 3)
        shade.layer.cornerRadius = min(shade.bounds.width, shade.bounds.height) / 2
        shade.alpha = held ? 0.42 : 0.18
    }

    func update(_ current: HomeArea, count: Int, vertical: Bool, material: GlassAppearance?) {
        guard selection != current || self.count != count || self.vertical != vertical || self.material != material else { return }
        selection = current
        self.count = count
        self.vertical = vertical
        self.material = material
        badge.isHidden = count <= 0
        badge.text = count > 99 ? "99+" : String(count)
        buttons[HomeArea.library.rawValue].accessibilityValue = count > 0 ? "\(count) 项待导入" : nil
        configure()
        setNeedsLayout()
    }

    private func configure() {
        for (area, button) in zip(HomeArea.allCases, buttons) {
            let active = (hover ?? selection.rawValue) == area.rawValue
            var config = UIButton.Configuration.plain()
            if #available(iOS 26.0, *), let material {
                if !sliding {
                    config = material == .clear ? .clearGlass() : .glass()
                }
            } else {
                config.background.backgroundColor = active ? .systemGray4 : .systemBackground
            }
            config.cornerStyle = .capsule
            config.contentInsets = .zero
            config.imagePlacement = .top
            config.imagePadding = 3
            config.titleAlignment = .center
            config.baseForegroundColor = active ? .label : .darkGray
            let symbol = active ? UIImage(systemName: area.symbol + ".fill") : nil
            config.image = symbol ?? UIImage(systemName: area.symbol)
            config.preferredSymbolConfigurationForImage = .init(pointSize: 18, weight: active ? .bold : .regular)
            var title = AttributedString(area.title)
            title.font = UIFont.systemFont(ofSize: 12, weight: active ? .bold : .regular)
            config.attributedTitle = title
            button.configuration = config
            button.accessibilityTraits = area == selection ? [.button, .selected] : .button
        }
    }

    private var track: RailTrack {
        RailTrack(length: (vertical ? bounds.height : bounds.width) + gap, count: buttons.count)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let step = track.step
        for (i, button) in buttons.enumerated() {
            let start = CGFloat(i) * step
            let side = max(0, step - gap)
            button.frame = vertical
                ? CGRect(x: 0, y: start, width: bounds.width, height: side)
                : CGRect(x: start, y: 0, width: side, height: bounds.height)
        }
        if !sliding {
            positionShade(under: (pressed ?? buttons[selection.rawValue]).frame, held: pressed != nil)
        }
        let origin = buttons[HomeArea.library.rawValue].frame
        let width = max(16, badge.intrinsicContentSize.width + 7)
        badge.frame = CGRect(x: origin.maxX - width + 2, y: origin.minY, width: width, height: 16)
    }

    // During a slide only the background passes through the optical surface.
    // Keep the plain button glyphs and badges above it so every target stays legible.
    @objc private func slide(_ pan: UIPanGestureRecognizer) {
        let pt = pan.location(in: self)
        let axis = (vertical ? pt.y : pt.x) + gap / 2
        let valid = bounds.insetBy(dx: -14, dy: -14).contains(pt)
        switch pan.state {
        case .began, .changed:
            if !sliding {
                sliding = true
                pressed = nil
                tracking(true)
                if #available(iOS 26.0, *), let material {
                    let effect = UIGlassEffect(style: material == .clear ? .clear : .regular)
                    effect.isInteractive = true
                    let surface = UIVisualEffectView(effect: effect)
                    surface.isUserInteractionEnabled = false
                    surface.cornerConfiguration = .capsule()
                    insertSubview(surface, aboveSubview: shade)
                    lens = surface
                }
            }
            let index = track.choice(axis)
            if hover != index {
                hover = index
                configure()
            }
            var rect = buttons[index].frame
            let offset = track.position(axis) * track.step
            if vertical { rect.origin.y = offset } else { rect.origin.x = offset }
            // The neutral selection sits on a key. Glass follows the finger
            // continuously across its edges, including the space between keys.
            positionShade(under: valid ? buttons[index].frame : .zero, held: true)
            lens?.frame = rect
            lens?.isHidden = !valid
        default:
            sliding = false
            lens?.removeFromSuperview()
            lens = nil
            hover = nil
            tracking(false)
            if pan.state == .ended && valid { choose(HomeArea.allCases[track.choice(axis)]) }
            configure()
            setNeedsLayout()
        }
    }
}

// One touch target for compact top bars. Use labels even at the smallest widths.
struct BarButton: View {
    @Environment(\.palette) private var colors
    let title: String
    let symbol: String
    var selected = false
    var perform: () -> Void
    init(_ title: String, _ symbol: String, selected: Bool = false, perform: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.selected = selected
        self.perform = perform
    }
    var body: some View {
        Button(action: perform) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(height: 20)
                    .foregroundStyle(selected ? colors.contrast : colors.symbol(symbol))
                Text(title).font(.system(size: 11, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(selected ? colors.contrast : colors.icon)
            .padding(.horizontal, 4).frame(minWidth: 44, minHeight: 44)
            .background(selected ? colors.accent : Color.clear, in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct InlineButton: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.palette) private var colors
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium)).lineLimit(2).minimumScaleFactor(0.78)
            .foregroundStyle(configuration.role == .destructive ? Color.red : colors.icon)
            .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 44)
            .surfaceFinish(radius: 17, interactive: true)
            .scaleEffect(configuration.isPressed && !reduce ? 0.97 : 1)
            .contentShape(Rectangle()).opacity(enabled ? 1 : 0.38)
    }
}

struct InlineGrid<Content: View>: View {
    var minimum: CGFloat = 122
    @ViewBuilder var content: () -> Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 8)], spacing: 8) {
            content()
        }.buttonStyle(InlineButton())
    }
}

struct ChoiceStrip<Value: Hashable>: View {
    @Environment(\.palette) private var colors
    let choices: [Value]
    @Binding var selection: Value
    var compact = false
    let label: (Value) -> String
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: compact ? 2 : 5) {
                    ForEach(choices, id: \.self) { item in
                        let picked = item == selection
                        Button {
                            selection = item
                        } label: {
                            Text(label(item))
                                .font(
                                    (compact ? Font.footnote : .subheadline).weight(picked ? .semibold : .regular)
                                )
                                .fixedSize().padding(.horizontal, compact ? 6 : 14)
                                .frame(minWidth: 44, minHeight: 34)
                                .foregroundStyle(picked ? colors.contrast : colors.ink)
                                .background(picked ? colors.accent : colors.ink.opacity(0.05), in: Capsule())
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }.id(item).buttonStyle(.plain).accessibilityAddTraits(picked ? .isSelected : [])
                    }
                }
            }.scrollIndicators(.hidden)
                .onChange(of: selection, initial: true) { _, value in proxy.scrollTo(value, anchor: .center) }
        }.fixedSize(horizontal: false, vertical: true)
    }
}

// Measure just the action group. Short groups occupy only one row on wide screens,
// while large text, small devices and long groups can scroll without covering the document.
struct FittedActions<Content: View>: View {
    var maximum: CGFloat
    @ViewBuilder var content: () -> Content
    @State private var measured: CGFloat?
    var body: some View {
        ScrollView {
            VStack(spacing: 4) { content() }
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height.rounded(.up)
                } action: { value in
                    if value > 0 && measured != value { measured = value }
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(maximum, measured ?? maximum))
    }
}
