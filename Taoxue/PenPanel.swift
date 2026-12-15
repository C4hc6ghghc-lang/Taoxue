import SwiftUI
import UIKit

struct PenPanel: View {
    @Binding var tools: Tools
    let apply: (Int) -> Void
    let finish: () -> Void
    @Environment(\.palette) private var palette
    private let inks: [(String, Int)] = [
        ("黑色", 0x111111), ("红色", 0xD5263C), ("蓝色", 0x1257D5), ("绿色", 0x08875A),
        ("橙色", 0xE4740A), ("紫色", 0x803BD6), ("粉色", 0xDB347F), ("棕色", 0x895035),
    ]
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text(tools.mode.rawValue).font(.headline)
                        Spacer()
                        if tools.mode != .eraser {
                            Text("新笔迹").font(.caption)
                            Capsule().fill(Color(uiColor: UIColor(rgb: tools.color)))
                                .frame(width: 80, height: max(2, min(14, tools.width)))
                        }
                    }
                    if tools.mode != .eraser {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                            ForEach(inks, id: \.1) { name, rgb in
                                Button {
                                    apply(rgb)
                                    finish()
                                } label: {
                                    HStack(spacing: 4) {
                                        Circle().fill(Color(uiColor: UIColor(rgb: rgb))).frame(
                                            width: 26, height: 26
                                        )
                                        .overlay {
                                            if tools.color == rgb {
                                                Image(systemName: "checkmark").font(.caption.bold())
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                        Text(name).font(.caption).lineLimit(1)
                                    }.frame(maxWidth: .infinity, minHeight: 44)
                                }.buttonStyle(TaoButton(compact: true, radius: 14)).accessibilityLabel(name)
                            }
                        }
                        ColorPicker(
                            "自选颜色",
                            selection: Binding(
                                get: { Color(uiColor: UIColor(rgb: tools.color)) }, set: { apply(UIColor($0).rgb) }
                            ), supportsOpacity: false)
                    }
                    Adjust("粗细", $tools.width, tools.mode == .eraser ? 8...40 : 0.5...40)
                    Toggle("自动整理笔迹", isOn: $tools.tidy)
                    Text("停笔后轻微修顺新写的字，点撤销可恢复。画图或写公式时可以关闭。")
                        .font(.footnote).foregroundStyle(.secondary)
                    if UIDevice.current.userInterfaceIdiom == .pad {
                        Toggle("只用手写笔写字", isOn: $tools.pencilOnly)
                        Text("开启后手指不会留下笔迹。如果笔也写不出，请关闭此项。").font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Label("手指和手机能识别的触控笔都可以写。", systemImage: "hand.draw")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }.padding(20)
            }.background(palette.page).navigationTitle("笔的设置").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            if tools.mode.canWrite { apply(tools.color) }
                            finish()
                        }
                    }
                }
        }.presentationDetents([.height(560), .large]).presentationDragIndicator(.visible)
    }
}
