import PencilKit
import SwiftUI
import UIKit

struct InkColor: Identifiable {
    let name: String
    let rgb: Int
    var id: Int { rgb }
    var value: Color { Color(uiColor: UIColor(rgb:rgb)) }
    init(_ name: String, _ rgb: Int) { self.name = name; self.rgb = rgb }
    static let standard: [InkColor] = [
        InkColor("黑色", 0x111111), InkColor("红色", 0xD5263C), InkColor("蓝色", 0x1257D5), InkColor("绿色", 0x08875A),
        InkColor("橙色",0xE4740A), InkColor("紫色", 0x803BD6), InkColor("粉色", 0xDB347F), InkColor("棕色", 0x895035)
    ]
    static let markers: [InkColor] = [
        InkColor("柠檬黄",0xFFCF30), InkColor("薄荷绿",0x65D9AA), InkColor("湖蓝",0x6AB9F1),
        InkColor("桃粉",0xFA93B1), InkColor("杏橙",0xFFA759), InkColor("浅紫",0xBC9DEF)
    ]
    static func choices(_ mode: Instrument) -> [InkColor] { mode == .highlight ? markers : standard }
}

struct QuickInkShelf: View {
    let tools: Tools
    let width: CGFloat
    let apply: (Int) -> Void
    let weight: (Double) -> Void
    let more: () -> Void
    @Environment(\.palette) private var palette
    var body: some View {
        let roomy = width >= 670
        let limit = max(3, min(8, Int((width - (roomy ? 320 : 205)) / 42)))
        let available = InkColor.choices(tools.mode).prefix(limit)
        let sizes = PenRack.widths(for: tools.mode)
        HStack(spacing:0) {
            if roomy {
                Text(tools.mode.rawValue).font(.footnote.weight(.medium)).foregroundStyle(palette.icon)
                    .padding(.horizontal, 10)
            }
            ForEach(available) { item in
                let selected = item.rgb == tools.color
                Button { apply(item.rgb) } label: {
                    Circle().fill(item.value.gradient).frame(width: 23, height: 23)
                        .overlay(Circle().stroke(.black.opacity(0.10),lineWidth:0.7))
                        .padding(4).overlay(Circle().stroke(selected ? item.value : .clear,lineWidth:2))
                        .frame(width: width < 360 ? 36 : 42, height:44).contentShape(Rectangle())
                }.accessibilityLabel(item.name).accessibilityAddTraits(selected ? .isSelected : [])
            }
            Divider().frame(height:24).padding(.horizontal, width < 364 ? 1 : 6)
            ForEach(sizes.indices, id:\.self) { i in
                let selected = abs(sizes[i] - tools.width) < 0.01
                let name = ["细","中","粗"][i]
                Button { weight(sizes[i]) } label: {
                    VStack(spacing: 1) {
                        Capsule().fill(selected ? palette.contrast : palette.icon)
                            .frame(width:21,height:[2.0,4.0,6.0][i])
                            .frame(height:12)
                        Text(name).font(.caption2.weight(.medium)).foregroundStyle(selected ? palette.contrast : palette.ink)
                    }
                    .frame(width:width < 360 ? 36 : 41,height:40)
                    .contentShape(Rectangle()).modifier(GlassChoice(selected:selected,radius:13))
                }.accessibilityLabel(name + "笔迹").accessibilityAddTraits(selected ? .isSelected : [])
            }
            Button(action: more) {
                HStack(spacing:5) {
                    Image(systemName:"slider.horizontal.3").font(.system(size:17,weight:.medium))
                    if roomy { Text("试笔与设置").font(.footnote.weight(.medium)) }
                }
                .foregroundStyle(palette.icon)
                .padding(.horizontal,roomy ? 10 : 0).frame(minWidth:44,minHeight:44).contentShape(Rectangle())
            }.accessibilityLabel("试笔与设置").accessibilityIdentifier("ink.settings")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, roomy ? 8 : 3).padding(.vertical, 3)
        .surfaceFinish(radius: 22)
        .accessibilityIdentifier("ink.quick")
    }
}

struct SaveLabel: View {
    @ObservedObject var feedback: SaveFeedback
    var compact = false
    var body: some View {
        let state = feedback.state
        let icon = state == .failed ? "exclamationmark.circle.fill" : (state == .writing ? "circle.dotted" : "checkmark.circle")
        let label = state == .failed ? "未保存" : (state == .writing ? "保存中" : "已存本机")
        HStack(spacing:4) {
            Image(systemName:icon)
            if !compact { Text(label) }
        }
        .font(.system(size: compact ? 10 : 12,weight:.medium))
        .foregroundStyle(state == .failed ? Color.red : Color.secondary)
        .accessibilityElement(children:.ignore).accessibilityLabel(label)
    }
}

struct SaveWarning: View {
    @ObservedObject var feedback: SaveFeedback
    var retry: () -> Void
    var body: some View {
        if feedback.state == .failed {
            HStack {
                Label("保存失败，请先别退出", systemImage:"exclamationmark.triangle.fill")
                    .font(.footnote.bold()).foregroundStyle(Color.red)
                Spacer(minLength:4)
                Button("重新保存", action:retry).buttonStyle(TaoButton(compact:true))
            }.padding(.horizontal,12).padding(.vertical,6).background(Color.red.opacity(0.06))
        }
    }
}

// A real PencilKit surface, independent of the notebook, autosave and the
// editor's undo stack. This also allows checking non-Bluetooth touch input.
private struct TestInk: UIViewRepresentable {
    let tools: Tools
    var clear: Int
    final class Pad: PKCanvasView {
        var lastClear = 0
        var last: Tools?
        private let testHistory = UndoManager()
        override var undoManager: UndoManager? { testHistory }
    }
    func makeUIView(context: Context) -> Pad {
        let canvas = Pad(frame:.zero)
        canvas.isOpaque = false
        canvas.backgroundColor = .clear
        canvas.isScrollEnabled = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.undoManager?.levelsOfUndo = 8
        return canvas
    }
    func updateUIView(_ pad: Pad, context: Context) {
        if pad.lastClear != clear {
            pad.lastClear = clear
            pad.drawing = PKDrawing()
            pad.undoManager?.removeAllActions()
        }
        guard tools != pad.last else { return }
        pad.last = tools
        pad.drawingPolicy = tools.pencilOnly && UIDevice.current.userInterfaceIdiom == .pad ? .pencilOnly : .anyInput
        pad.tool = tools.pk
    }
}

struct TestPaper: View {
    let tools: Tools
    @State private var generation = 0
    @Environment(\.palette) private var palette
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:6) {
                Text("试笔").font(.headline)
                Text("不写入笔记").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    generation &+= 1
                } label: {
                    Label("清除",systemImage:"arrow.counterclockwise").font(.caption.bold()).frame(minHeight: 40)
                }.buttonStyle(.plain)
            }.padding(.horizontal,14)
            ZStack {
                Canvas { context, size in
                    var grid = Path()
                    for x in stride(from: CGFloat(2), through:size.width, by:20) {
                        grid.move(to: CGPoint(x:x,y:0));grid.addLine(to: CGPoint(x:x,y:size.height))
                    }
                    for y in stride(from: CGFloat(1), through:size.height, by:20) {
                        grid.move(to: CGPoint(x:0,y:y));grid.addLine(to: CGPoint(x:size.width,y:y))
                    }
                    context.stroke(grid, with:.color(palette.accent.opacity(0.10)),lineWidth:0.55)
                }
                TestInk(tools:tools,clear:generation).accessibilityLabel("试笔区")
                    .accessibilityIdentifier("ink.test")
            }.frame(height:116).clipped()
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius:18))
        .overlay(RoundedRectangle(cornerRadius:18).stroke(palette.icon.opacity(0.1),lineWidth:0.75))
        .clipShape(RoundedRectangle(cornerRadius:18))
    }
}

// Presets belong to this device. They never edit the ink of an existing stroke.
struct FavoritePens: View {
    let tools: Tools
    let apply: (SavedPen) -> Void
    @AppStorage("writing.savedPens") private var data = Data()
    @Environment(\.palette) private var colors

    private func store(_ index: Int) {
        guard tools.mode.canWrite else { return }
        var list = SavedPen.load(data)
        list[index] = SavedPen(mode: tools.mode, color: tools.color, width: tools.width)
        if let encoded = try? JSONEncoder().encode(list) { data = encoded }
    }

    var body: some View {
        let list = SavedPen.load(data)
        HStack(spacing: 0) {
            ForEach(list.indices, id: \.self) { i in
                let pen = list[i]
                let selected = pen.mode == tools.mode && pen.color == tools.color && abs(pen.width - tools.width) < 0.01
                Button { apply(pen) } label: {
                    let color = Color(uiColor: UIColor(rgb: pen.color))
                    VStack(spacing: 3) {
                        Image(systemName: pen.mode.symbol).font(.system(size: 16, weight: .medium))
                            .foregroundStyle(colors.icon)
                        Capsule().fill(color).frame(width: 21, height: pen.mode == .highlight ? 7 : 4)
                            .overlay(Capsule().stroke(.black.opacity(0.1), lineWidth: 0.5))
                    }
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                    .background(colors.accent.opacity(selected ? 0.12 : 0), in: Circle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("保存当前笔到第 \(i+1) 位", systemImage: "pin") { store(i) }
                        .disabled(!tools.mode.canWrite)
                    Button("恢复这个笔位", systemImage: "arrow.counterclockwise") {
                        var next = SavedPen.load(data)
                        next[i] = SavedPen.defaults[i]
                        if let encoded = try? JSONEncoder().encode(next) { data = encoded }
                    }
                }
                .accessibilityLabel("常用笔 \(i+1)，\(pen.mode.rawValue)")
                .accessibilityHint("长按可以替换这个笔位")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("writing.favorite.\(i)")
            }
        }
    }
}
