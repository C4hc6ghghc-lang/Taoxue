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

struct HomeNavigation: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.palette) private var colors
    @Binding var selection: HomeArea
    var count: Int
    var vertical: Bool
    @GestureState private var drag: CGFloat?
    @State private var size = CGSize.zero

    private var track: RailTrack {
        RailTrack(length: vertical ? size.height : size.width, count: HomeArea.allCases.count)
    }
    private var position: CGFloat {
        if let drag { return track.position(drag) }
        return CGFloat(selection.rawValue)
    }
    private func location(_ value: DragGesture.Value) -> CGFloat? {
        let pt = value.location
        guard CGRect(origin: .zero, size: size).insetBy(dx: -16, dy: -16).contains(pt) else { return nil }
        return vertical ? pt.y : pt.x
    }
    private var slide: some Gesture {
        DragGesture(minimumDistance: 7)
            .updating($drag) { value, state, _ in state = location(value) }
            .onEnded { value in
                guard let point = location(value), let item = HomeArea(rawValue: track.choice(point)) else { return }
                selection = item
            }
    }
    private var lens: some View {
        let step = track.step
        let offset = position * step
        return Color.clear
            .frame(width: vertical ? size.width : step, height: vertical ? step : size.height)
            .modifier(SelectionLens())
            .scaleEffect(drag == nil || still ? 1 : 1.07)
            .animation(still ? nil : .snappy(duration: 0.17), value: drag != nil)
            .allowsHitTesting(false)
            .offset(x: vertical ? 0 : offset, y: vertical ? offset : 0)
            .animation(still || drag != nil ? nil : .snappy(duration: 0.24), value: position)
            .accessibilityHidden(true)
    }
    var body: some View {
        let axis = vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        axis {
            ForEach(HomeArea.allCases) { area in
                let shown = Int(position.rounded()) == area.rawValue
                Button { selection = area } label: {
                    VStack(spacing: 3) {
                        Image(systemName: area.symbol).font(.system(size: 19, weight: .medium))
                            .frame(height: 22).symbolVariant(shown ? .fill : .none)
                            .overlay(alignment: .topTrailing) {
                                if area == .library && count > 0 {
                                    Text(count > 99 ? "99+" : String(count))
                                        .font(.system(size: 10, weight: .bold)).padding(.horizontal, 4)
                                        .frame(minWidth: 15, minHeight: 15)
                                        .foregroundStyle(.white).background(.red, in: Capsule())
                                        .offset(x: 13, y: -4)
                                }
                            }
                        Text(area.title).font(.caption.weight(shown ? .semibold : .regular))
                            .lineLimit(1).minimumScaleFactor(0.72)
                    }
                    .foregroundStyle(shown ? colors.accent : colors.ink.opacity(0.73))
                    .frame(maxWidth: .infinity).frame(height: vertical ? 60 : 52)
                    .contentShape(Rectangle())
                }.buttonStyle(SelectionKey(selected: drag == nil && shown))
                    .accessibilityIdentifier("home." + String(area.rawValue))
                    .accessibilityAddTraits(selection == area ? .isSelected : [])
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .background(alignment: .topLeading) { if drag != nil && size.width > 0 { lens } }
        .sensoryFeedback(.selection, trigger: selection)
        .contentShape(Rectangle())
        .highPriorityGesture(slide)
        .padding(4)
        .modifier(SelectionTrack())
        .frame(maxWidth: vertical ? 68 : 400)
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
