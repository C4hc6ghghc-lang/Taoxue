import PhotosUI
import SwiftUI

// The same actions serve the phone and both iPad orientations. Only the grouping changes.
extension Editor {
    @inline(never)
    func editorBar(width: CGFloat, height: CGFloat) -> AnyView {
        AnyView(VStack(spacing: 0) {
            if style == .simple {
                commandBar(width: width, height: height)
            } else {
                AnyView(classicBar(width: width))
            }
            AnyView(marginBar(width: width))
        }
        .photosPicker(isPresented: $photoPicker, selection: $photo, matching: .images))
    }
    func classicBar(width: CGFloat) -> some View {
        let oneRow = width >= 960
        return VStack(spacing: 4) {
            HStack(spacing: 6) {
                deskActions(width: width, oneRow: oneRow)
                if width >= 1140 && !desk.open || !oneRow && width >= 750 && !desk.open {
                    Text(book.name.replacingOccurrences(of: " · 批注", with: ""))
                        .font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: 180)
                }
                Spacer(minLength: 0)
                pageActions(arrows: width >= 554)
                if oneRow {
                    Spacer(minLength: 0)
                    penActions(width: width)
                }
                Spacer(minLength: 0)
                workspaceActions(width: width)
            }
            if !oneRow {
                HStack(spacing: 6) {
                    if width < 650 && width >= 354 { historyActions }
                    if width < 354 {
                        shelf { action("撤销", "arrow.uturn.backward") { undo() } }
                    }
                    Spacer(minLength: 0)
                    penActions(width: width)
                    if width >= 520 { Spacer(minLength: 0) }
                    if width >= 520 && book.source == nil {
                        shelf { action("加页", "plus.square") { addPage(.main) } }
                    } else if width >= 520 {
                        shelf { action("目录", "list.bullet") { catalog(.main) } }
                    }
                }
            }
            selectionTools
        }
        .padding(.horizontal, 6).padding(.vertical, 5)
        .background(colors.page)
    }
    @inline(never)
    func shelf<Content: View>(@ViewBuilder _ content: () -> Content) -> AnyView {
        let row = HStack(spacing: 0, content: content).padding(2).buttonStyle(WritingKey())
        return AnyView(GlassRow { row })
    }
    func cap(_ title: String, _ symbol: String, selected: Bool = false, marked: Bool = false) -> some View {
        EditorToolLabel(title: title, symbol: symbol, selected: selected, marked: marked,
                        modern: style == .simple, colors: colors)
    }
    func action(
        _ title: String, _ symbol: String, selected: Bool = false, marked: Bool = false,
        perform: @escaping () -> Void
    ) -> some View {
        Button(action: perform) { cap(title, symbol, selected: selected, marked: marked) }
            .buttonStyle(WritingKey(selected: selected))
            .accessibilityLabel(title).help(title).accessibilityAddTraits(selected ? .isSelected : [])
    }
    func undo(_ redo: Bool = false) {
        tray.close()
        activeLink.writingBoard?.undoInk(redo: redo)
    }
    @ViewBuilder var undoButtons: some View {
        action("撤销", "arrow.uturn.backward") { undo() }
        action("重做", "arrow.uturn.forward") { undo(true) }
    }
    var historyActions: some View { shelf { undoButtons } }
    func deskActions(width: CGFloat, oneRow: Bool) -> some View {
        shelf {
            backToShelf
            if oneRow || width >= 650 { undoButtons }
        }
    }
    func pageActions(arrows: Bool) -> some View {
        shelf {
            if arrows {
                action("上一页", "chevron.left") { jump(.main, by: -1) }.disabled(book.current == 0)
            }
            JumpField(index: book.current, count: book.pages.count, back: returnTarget(.main, in: book)) { jump(.main, by: $0 - book.current) }
                .padding(.horizontal, 5).frame(height: 44)
            if arrows {
                action("下一页", "chevron.right") { jump(.main, by: 1) }.disabled(
                    book.current + 1 >= book.pages.count)
            }
        }
    }
    var currentHasMemo: Bool {
        if let note = leaf.memo {
            return note.hasContent || store.pendingInk(note.id)?.strokes.isEmpty == false
        }
        return false
    }
    func workspaceActions(width: CGFloat) -> some View {
        shelf {
            action(
                width >= 410 ? "本页笔记" : "笔记", currentHasMemo ? "note.text" : "square.and.pencil",
                selected: memo?.id == leaf.id || changingMargin, marked: currentHasMemo || attached
            ) { toggleNote() }
            .accessibilityLabel(currentHasMemo ? "打开本页已有笔记" : "本页笔记")
            .contextMenu {
                Button("查看这本书的笔记", systemImage: "note.text") { catalog(.main, notes: true) }
            }
            action(
                desk.open ? "收起" : "草稿", desk.open ? "arrow.down.right.and.arrow.up.left" : "rectangle.split.2x1",
                selected: desk.open, marked: !desk.open && desk.id(desk.primary) != nil
            ) { showDraft() }
            .accessibilityLabel(desk.open ? "收起全部草稿" : "打开草稿")
            .contextMenu { layoutCommands }
            if width >= 355 {
                Menu {
                    layoutCommands
                } label: {
                    cap("分栏", "rectangle.3.group")
                }
            }
            if width >= 435 {
                action(library ? "收起" : "资料库", "books.vertical", selected: library) { library.toggle() }
            }
            Menu {
                moreActions(width: width)
            } label: {
                cap("更多", "ellipsis")
            }
        }
    }
    func tool(_ mode: Instrument, short: Bool = false) -> some View {
        let selected = tools.mode == mode
        let title = short && mode == .move ? "移动" : mode.rawValue
        return action(title, mode.symbol, selected: selected) {
            if selected && mode == .move {
                activeLink.board?.fitPaper()
            } else if selected && (mode.canWrite || mode == .eraser) {
                openPenSettings()
            } else {
                choose(mode)
            }
        }.accessibilityLabel(mode.rawValue)
            .accessibilityHint(mode == .move ? "单指拖动，双指缩放，再点一次适应宽度" : "再次轻点笔或橡皮擦调整参数")
    }
    func penActions(width: CGFloat) -> some View {
        let alternate = ![Instrument.pen, .move, .eraser, .highlight].contains(tools.mode)
        return shelf {
            tool(.pen)
            Button {
                if !tools.mode.canWrite { choose(lastWriter) }
                settings = true
            } label: {
                VStack(spacing: 2) {
                    Circle().fill(toolsColor).frame(width: 18, height: 18)
                        .overlay(Circle().stroke(colors.ink.opacity(0.24), lineWidth: 1))
                    Text("笔色").font(.system(size: 10, weight: .medium))
                }.frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel("笔色和粗细")
            tool(.eraser)
            tool(.move, short: width < 440)
            if width >= 435 { tool(.highlight) }
            if width >= 720 && width < 940 || width >= 1100 {
                action("图片", "photo") { photoPicker = true }
                action("文字", "textformat") { typeText() }
            }
            let chosen = alternate || tools.mode == .highlight && width < 435
            Menu {
                otherTools
            } label: {
                cap(
                    chosen ? tools.mode.rawValue : "工具", chosen ? tools.mode.symbol : "pencil.and.ruler",
                    selected: chosen)
            }.buttonStyle(WritingKey(selected: chosen)).accessibilityLabel("更多工具")
        }
    }
    func typeText() {
        choose(.select)
        activeLink.board?.beginText(located(Element(kind: .text)))
    }
    @ViewBuilder var otherTools: some View {
        Section("插入") {
            Button("图片", systemImage: "photo") { photoPicker = true }
            Button("文字", systemImage: "textformat") { typeText() }
        }
        Section("笔和选择") {
            ForEach([Instrument.gel, .pencil, .highlight, .select, .lasso, .size], id: \.self) { mode in
                Button(mode.rawValue, systemImage: mode.symbol) { choose(mode) }
            }
        }
        Button("调整笔色与粗细", systemImage: "paintpalette") { openPenSettings() }
    }
    @ViewBuilder func moreActions(width: CGFloat) -> some View {
        let target = activeBook.wrappedValue
        Section("\(target.name) · 第 \(target.current+1) 页") {
            Button("切换本子", systemImage: "books.vertical") { openSwitcher() }
            Button("目录与书签", systemImage: "list.bullet") { catalog(active) }
            Button("全部页边笔记", systemImage: "note.text") { catalog(.main, notes: true) }
            Button("加一页", systemImage: "plus.square") { addPage(active) }
            if width < 354 { Button("重做", systemImage: "arrow.uturn.forward") { undo(true) } }
            if width < 554 {
                Button("上一页", systemImage: "chevron.left") { jump(.main, by: -1) }.disabled(book.current == 0)
                Button("下一页", systemImage: "chevron.right") { jump(.main, by: 1) }.disabled(
                    book.current + 1 == book.pages.count)
            }
            if width < 435 {
                Button("资料库", systemImage: "books.vertical") { library.toggle() }
            }
            if width < 355 {
                Menu("分栏", systemImage: "rectangle.3.group") { layoutCommands }
            }
        }
        Menu("纸张与书写", systemImage: "pencil.and.ruler") {
            Toggle(
                "上下连续书写",
                isOn: continuousMode)
            Toggle("自动整理笔迹", isOn: $tools.tidy)
            Button("恢复手指和笔书写", systemImage: "hand.draw") {
                tools.pencilOnly = false
                choose(.pen)
                activeLink.board?.installInk(tools)
            }
            Button("纸张设置", systemImage: "doc") { editSheet(active) }
            if activeLeaf.paper.exam == nil {
                Menu("本页增加留白") {
                    Button("在左边留白") { extend(true) }
                    Button("在右边留白") { extend(false) }
                }.disabled(activeLeaf.paper.width >= 2999)
            }
        }
        Menu("导出与打印", systemImage: "square.and.arrow.up") { exportActions(target) }
        Menu("学习", systemImage: "timer") {
            Button("学习计时", systemImage: "timer") { timer = true }
            Button("回到专注", systemImage: "sun.horizon") { leave(.focus) }
            Button("学习统计", systemImage: "chart.bar") { leave(.statistics) }
            Button("小橘", systemImage: "cat") { store.library.preferences.editorCat.visible.toggle() }
        }
        Button("拖纸速度", systemImage: "hand.draw") { panSettings = true }
        Button("外观、护眼与续航", systemImage: "paintpalette") { appearance = true }
        Button("清空本页", role: .destructive) { clear = PageAddress(target) }
    }
    @ViewBuilder func exportActions(_ target: Book) -> some View {
        Text(target.name)
        if let original = store.file(target.source) {
            Button("导出原件", systemImage: "doc") { store.presentShare([Disk.url(original.file)]) }
        }
        Button("导出批注 PDF", systemImage: "square.and.arrow.up") { choosePDF(target) }
        Button("打印", systemImage: "printer") { choosePDF(target, printNow: true) }
        Button("隔空投送可编辑笔记", systemImage: "airplayaudio") { store.export(target) }
        Menu("更多格式") {
            ForEach(Output.allCases.filter { $0 != .pdf }, id: \.self) { output in
                Button(output.title) { store.export(target, format: output) }
            }
            Button("保存全部页到相册") { store.export(target, format: .jpg, album: true) }
        }
    }

    var toolsColor: Color { Color(uiColor: UIColor(rgb: tools.color)) }
    @ViewBuilder var selectionTools: some View {
        if let selected, tools.mode == .select {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button("写字") { choose(lastWriter) }.buttonStyle(TaoButton(selected: true))
                    if selected.kind == .link {
                        Button("打开资料") { activeLink.board?.openPin(selected) }
                        Button("改标签") { editingPin = selected }
                    }
                    Button("缩小") { scale(selected, by: 0.88) }
                    Button("放大") { scale(selected, by: 1.14) }
                    Button("旋转", systemImage: "rotate.right") {
                        var e = selected
                        e.angle += .pi / 12
                        apply(e)
                    }.labelStyle(.iconOnly)
                    if selected.kind == .text { Button("编辑") { typing = selected } }
                    Button("删除", role: .destructive) {
                        let target = activeBook
                        target.wrappedValue.pages[target.wrappedValue.current].objects.removeAll {
                            $0.id == selected.id
                        }
                        activeLink.selected = nil
                    }
                    if selected.isImage { Text("拖动图片，捏合或拉角缩放").foregroundStyle(.secondary) }
                }.font(.caption.weight(.medium)).lineLimit(1).padding(.horizontal, 6)
            }
        }
        if tools.mode == .size {
            HStack {
                Text("框住完整笔迹").font(.caption)
                Button("缩小") { activeLink.resizeInk(0.88) }
                Button("放大") { activeLink.resizeInk(1.14) }
            }.padding(.top, 8)
        }
    }

}

private struct EditorToolLabel: View {
    @Environment(\.inWritingCluster) private var grouped
    private var symbolOnly: Bool {
        guard grouped else { return false }
        switch symbol {
        case "arrow.uturn.backward", "arrow.uturn.forward", "chevron.left", "chevron.right",
             "chevron.up", "chevron.down": return true
        default: return false
        }
    }
    private var chosen: Color { grouped ? colors.keyInk : colors.contrast }
    let title: String
    let symbol: String
    let selected: Bool
    let marked: Bool
    let modern: Bool
    let colors: Palette

    var body: some View {
        return VStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: modern ? 17 : 16, weight: selected ? .semibold : .medium))
                .frame(height: 19)
                .foregroundStyle(selected ? chosen : colors.symbol(symbol))
                .overlay(alignment: .topTrailing) {
                    if marked {
                        Circle().fill(selected ? chosen : colors.accent)
                            .frame(width: 6, height: 6).offset(x: 6, y: -1)
                    }
                }
            if !symbolOnly {
                Text(title).font(.system(size: modern ? 11 : 10, weight: selected ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .foregroundStyle(selected ? chosen : colors.ink)
            }
        }
        .frame(width: title.count >= 4 ? 54 : 44, height: 44)
        .contentShape(Rectangle())
    }
}
