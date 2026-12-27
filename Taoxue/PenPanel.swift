import SwiftUI
import UIKit

struct PenPanel: View {
    @Binding var tools: Tools
    let apply: (Int) -> Void
    let finish: () -> Void
    @Environment(\.palette) private var palette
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
                        TestPaper(tools: tools)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 8) {
                            ForEach(InkColor.choices(tools.mode)) { color in
                                let name = color.name
                                let rgb = color.rgb
                                Button {
                                    apply(rgb)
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
                }.padding(18)
            }.background(palette.page).navigationTitle("笔的设置").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            if tools.mode.canWrite { apply(tools.color) }
                            finish()
                        }
                    }
                }
        }.presentationDetents([.height(670), .large]).presentationDragIndicator(.visible)
    }
}
