import SwiftUI
import UIKit

struct PenPanel: View {
    @Binding var tools: Tools
    let apply: (Int) -> Void
    let finish: () -> Void
    var selectPen: ((Instrument) -> Void)? = nil
    @Environment(\.palette) private var palette
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let selectPen, tools.mode.canWrite {
                        Picker("笔型", selection: Binding(get: { tools.mode }, set: selectPen)) {
                            ForEach(Instrument.allCases.filter { $0.canWrite }, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                    }
                    Adjust("粗细", $tools.width, tools.mode == .eraser ? 8...40 : 0.5...40)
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
                }.padding(18)
            }.background(palette.page).navigationTitle(tools.mode == .eraser ? "橡皮擦" : "画笔").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") {
                            if tools.mode.canWrite { apply(tools.color) }
                            finish()
                        }
                    }
                }
        }.presentationDetents(tools.mode == .eraser ? [.height(156)] : [.height(490), .large]).presentationDragIndicator(.visible)
    }
}
