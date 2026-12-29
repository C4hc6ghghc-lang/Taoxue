import SwiftUI

extension Editor {
    var continuousMode: Binding<Bool> {
        Binding(
            get: { scrolling },
            set: { on in
                checkpoint()
                guard store.lastSaveOK else { return }
                if book.source != nil || book.draft || desk.open {
                    continuous = on
                } else {
                    notebookContinuous = on
                }
            })
    }

    // Keep the inactive trays out of the toolbar's concrete type. On a device
    // the old nested conditional required resolving every tray on first open.
    @inline(never)
    func commandBar(width: CGFloat, height: CGFloat) -> AnyView {
        let plan = ToolLayout(width: width, longCount: book.pages.count > 9999)
        return AnyView(
            VStack(spacing: 5) {
                commandRows(plan)
                contextualTools(width: width, height: height)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, width < 380 ? 3 : 8).padding(.vertical, quietWriting ? 0 : 5)
            .accessibilityIdentifier("editor.simple")
        )
    }

    @inline(never)
    private func commandRows(_ plan: ToolLayout) -> AnyView {
        if usesFloatingBar {
            if quietWriting { return AnyView(EmptyView()) }
            return floatingHeader(plan)
        }
        if quietWriting { return glassGroup { compactTools(plan.width) } }
        if plan.single {
            return AnyView(HStack(spacing: 4) {
                glassGroup {
                    backToShelf
                    if plan.title && !desk.open { documentTitle(width: plan.titleWidth) }
                    if plan.arrows { rule }
                    pageNumber(arrows: plan.arrows)
                }
                Spacer(minLength: 0)
                glassGroup {
                    history(plan)
                    rule
                    instruments(plan)
                }
                Spacer(minLength: 0)
                glassGroup {
                    workspaceButtons(plan)
                    minimize
                }
            })
        }
        return AnyView(VStack(spacing: 5) {
            glassGroup {
                backToShelf
                Spacer(minLength: 0)
                pageNumber(arrows: plan.arrows)
                Spacer(minLength: 0)
                workspaceButtons(plan)
            }.padding(.horizontal, 3)
            glassGroup {
                history(plan)
                Spacer(minLength: 0)
                instruments(plan)
                Spacer(minLength: 0)
                minimize
            }
        })
    }

    @ViewBuilder private func history(_ plan: ToolLayout) -> some View {
        action("撤销", "arrow.uturn.backward") { undo() }
        if plan.redo { action("重做", "arrow.uturn.forward") { undo(true) } }
    }

    @inline(never)
    private func contextualTools(width: CGFloat, height: CGFloat) -> AnyView {
        if tray.quickInk && tray.target == active {
            return AnyView(VStack(spacing: 4) {
                QuickInkShelf(tools: tools, width: width, apply: { color in
                setColor(color)
                tray.close()
            }, weight: { value in
                setWidth(value)
                tray.close()
            }, more: openPenSettings)
                if !usesFloatingBar || width < 574 {
                    HStack(spacing: 6) {
                        favoritePens
                        Text("长按保存当前笔").font(.caption).foregroundStyle(colors.icon)
                    }
                }
            })
        }
        if let category = tray.category, tray.target == active {
            return trayContent(category, width: width, height: height)
        }
        return AnyView(selectionTools)
    }

    @inline(never)
    private func glassGroup<Items: View>(@ViewBuilder items: () -> Items) -> AnyView {
        AnyView(HStack(spacing: 0, content: items).buttonStyle(WritingKey()).writingCluster())
    }
    private func documentTitle(width: CGFloat) -> some View {
        let slot = solo ?? .main
        let source = bindingFor(slot)?.wrappedValue ?? book
        let title = source.name.replacingOccurrences(of: " · 批注", with: "")
        return Button { catalog(slot) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing:4) {
                    Text(title).font(.system(size:14,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                    Image(systemName:"chevron.down").font(.system(size:9,weight:.semibold))
                }
                SaveLabel(feedback:store.saveFeedback)
            }.padding(.horizontal,4).frame(width:width, height:44, alignment:.leading).contentShape(Rectangle())
        }.accessibilityLabel(title + "，目录与书签").accessibilityIdentifier("pages.open")
    }
    private var minimize: some View {
        action("精简", "chevron.up") {
            tray.close()
            quietWriting = true
        }.accessibilityLabel("进入沉浸").accessibilityIdentifier("writing.immerse")
            .accessibilityHint("只保留书写、移动和撤销等常用按钮")
    }
    private var draftZoomKey: some View {
        action("近写", "plus.magnifyingglass") {
            writeCloser(active == .main ? desk.primary : active)
        }.accessibilityLabel("放大草稿书写，再点适应纸宽")
    }
    private func compactTools(_ width: CGFloat) -> some View {
        HStack(spacing: 0) {
            exitImmersion
            if width >= 612 { pageNumber(arrows: false) }
            Spacer(minLength: 0)
            action("撤销", "arrow.uturn.backward") { undo() }
            if width >= 386 { action("重做", "arrow.uturn.forward") { undo(true) } }
            if width >= 480 { rule }
            tool(lastWriter)
            swatch
            tool(.eraser)
            tool(.move, short: true)
            Spacer(minLength: 0)
            if width >= 700 && desk.open && solo == nil { draftZoomKey }
            if width >= 520 { noteButton(width) }
            if solo != nil {
                action("还原", "arrow.down.right.and.arrow.up.left") { solo = nil }
            } else {
                action(desk.open ? "收起" : "草稿", "rectangle.split.2x1") { showDraft() }
            }
        }.padding(.horizontal, 2)
    }
    private var swatch: some View {
        Button {
            if !tools.mode.canWrite { choose(lastWriter) }
            marginControls = nil
            tray.toggleInk(on: active)
        } label: {
            VStack(spacing: 2) {
                Circle().fill(toolsColor).frame(width: 18, height: 18)
                    .overlay(Circle().stroke(tray.quickInk ? colors.keyInk : colors.ink.opacity(0.24), lineWidth: 1))
                Text("笔色").font(.system(size: 10, weight: .medium))
                    .foregroundStyle(tray.quickInk ? colors.keyInk : colors.ink)
            }.frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(WritingKey(selected: tray.quickInk)).accessibilityLabel("笔色和粗细").accessibilityIdentifier("ink.swatch")
            .accessibilityAddTraits(tray.quickInk ? .isSelected : [])
    }
    private var rule: some View { Divider().frame(height: 23).padding(.horizontal, 4) }

    @ViewBuilder private func pageNumber(arrows: Bool) -> some View {
        let slot = solo ?? .main
        let document = bindingFor(slot)?.wrappedValue ?? book
        if arrows {
            action("上一页", "chevron.left") {
                tray.close()
                jump(slot, by: -1)
            }
            .disabled(document.current == 0)
        }
        JumpField(index: document.current, count: document.pages.count, back: returnTarget(slot, in: document)) {
            tray.close()
            jump(slot, by: $0 - document.current)
        }.padding(.horizontal, 2).frame(height: 44)
        if arrows {
            action("下一页", "chevron.right") {
                tray.close()
                jump(slot, by: 1)
            }
            .disabled(document.current + 1 >= document.pages.count)
        }
    }

    private func noteButton(_ width: CGFloat) -> some View {
        action(
            width >= 410 ? "本页笔记" : "笔记", currentHasMemo ? "note.text" : "square.and.pencil",
            selected: memo?.id == leaf.id || changingMargin, marked: currentHasMemo || attached
        ) { toggleNote() }
        .accessibilityLabel(currentHasMemo ? "打开本页已有笔记" : "本页笔记")
    }
    @ViewBuilder private func workspaceButtons(_ plan: ToolLayout) -> some View {
        noteButton(plan.width)
        let small = usesFloatingBar && plan.width < 420
        if !small || plan.width >= 362 {
            action(
                desk.open ? "收起" : "草稿",
                desk.open ? "arrow.down.right.and.arrow.up.left" : "rectangle.split.2x1",
                marked: !desk.open && desk.id(desk.primary) != nil
            ) {
                showDraft()
            }.accessibilityLabel(desk.open ? "收起全部草稿" : "打开草稿")
        }
        if plan.split && !small {
            action("分栏", "rectangle.3.group", selected: tray.category == .layout) {
                solo = nil
                tray.toggle(.layout, on: active)
            }.accessibilityIdentifier("editor.split")
        }
        action(
            tray.category == nil ? "功能" : "关闭", tray.category == nil ? "square.grid.2x2" : "xmark"
        ) {
            if tray.category == nil { tray.show(.page, on: active) } else { tray.close() }
        }.accessibilityIdentifier("editor.tray")
    }

    @ViewBuilder private func instruments(_ plan: ToolLayout) -> some View {
        tool(pens.regular)
        swatch
        tool(.eraser)
        tool(.move, short: true)
        if plan.marker { tool(.highlight) }
        writingButton(marker: plan.marker)
    }

    private func writingButton(marker: Bool) -> some View {
        let alternate = tools.mode == .select || tools.mode == .lasso || tools.mode == .size
            || tools.mode == .highlight && !marker
        return action(
            alternate ? (tools.mode == .size ? "缩放" : tools.mode.rawValue) : "工具",
            alternate ? tools.mode.symbol : "pencil.and.ruler", selected: alternate || tray.category == .writing
        ) {
            tray.toggle(.writing, on: active)
        }.accessibilityLabel("书写工具")
    }

    @inline(never)
    private func trayContent(_ category: EditorCategory, width: CGFloat, height: CGFloat) -> AnyView {
        if category == .writing && !tray.expanded && LayoutRules.quickTools(width: width) {
            return AnyView(quickWritingTools)
        }
        if category == .layout && width >= 530 {
            return AnyView(splitChoices(width: width).padding(.horizontal, 5))
        }
        let target = activeBook.wrappedValue
        let limit = LayoutRules.trayHeight(total: height, width: width)
        let compact = width < 545
        return AnyView(VStack(spacing: 4) {
            HStack(spacing: 8) {
                TrayPicker(selected:category) { option in
                    tray.show(option, on: active)
                }
                if category == .page || category == .writing || category == .share {
                    Button {
                        tray.expanded.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Text(tray.expanded ? "常用" : "更多").font(.subheadline.weight(.semibold))
                            Image(systemName: tray.expanded ? "chevron.up" : "chevron.down").font(
                                .caption2.bold())
                        }.frame(width: compact ? 62 : 80, height: 44)
                            .foregroundStyle(colors.accent)
                            .surfaceFinish(radius: 20, interactive: true)
                    }.buttonStyle(.plain)
                        .accessibilityLabel(tray.expanded ? "只看常用工具" : "显示全部工具")
                }
            }
            FittedActions(maximum: max(54, limit - 50)) {
                GlassRow {
                    categoryTools(category, target: target, width: width)
                }.padding(.horizontal, 6).padding(.vertical, 7)
            }.id(category).scrollClipDisabled()
        }
        .padding(.horizontal, compact ? 1 : 10).padding(.bottom, 3)
        .frame(maxWidth: 900)
        .accessibilityIdentifier("editor.commands"))
    }

    // Erase each complete grid, never its individual cells. LazyVGrid must
    // still see each button as a separate child.
    @inline(never)
    private func categoryTools(_ category: EditorCategory, target: Book, width: CGFloat) -> AnyView {
        let minimum: CGFloat = width < 545 ? 110 : 116
        let maximum: CGFloat = tray.expanded ? 840 : (category == .study || category == .writing ? 642 : 506)
        switch category {
        case .layout: return AnyView(splitChoices(width: width))
        case .page: return grid(minimum, maximum) { pageCommands(target, width: width) }
        case .writing: return grid(minimum, maximum) { writingCommands }
        case .share: return grid(minimum, maximum) { shareCommands(target) }
        case .study: return grid(minimum, maximum) { studyCommands }
        }
    }

    @inline(never)
    private func grid<Items: View>(_ minimum: CGFloat, _ maximum: CGFloat,
                                   @ViewBuilder items: @escaping () -> Items) -> AnyView {
        AnyView(InlineGrid(minimum: minimum, content: items).frame(maxWidth: maximum))
    }

    @ViewBuilder private func pageCommands(_ target: Book, width: CGFloat) -> some View {
        Button("目录与书签", systemImage: "list.bullet") {
            tray.close()
            catalog(active)
        }
        Button("切换本子", systemImage: "books.vertical") { openSwitcher() }
        Button(library ? "收起资料库" : "资料库", systemImage: "books.vertical.fill") {
            tray.close()
            library.toggle()
        }
        if active == .main && leaf.memo != nil && memo == nil {
            deleteCurrentNote(fullTitle: true)
        }
        if target.source == nil || tray.expanded {
            Button("加一页", systemImage: "plus.square") {
                tray.close()
                addPage(active)
            }
        }
        if target.source != nil || tray.expanded {
            Button("放大书写", systemImage: "plus.magnifyingglass") {
                tray.close()
                activeLink.board?.zoomToWrite()
            }
        }
        Button("恢复适宽", systemImage: "arrow.left.and.right") {
            tray.close()
            activeLink.board?.fitPaper()
        }
        if tray.expanded {
            if active != .main {
                Button("更换草稿", systemImage: "arrow.triangle.2.circlepath") {
                    chooseDraft(active, beside: allowsTwo && desk.both)
                }
            }
            Button("全部页笔记", systemImage: "note.text") {
                tray.close()
                catalog(.main, notes: true)
            }
            Button("纸张设置", systemImage: "doc") {
                tray.close()
                editSheet(active)
            }
            Button("外观与护眼", systemImage: "paintpalette") {
                tray.close()
                appearance = true
            }
            if !ToolLayout(width: width, longCount: book.pages.count > 9999).arrows {
                Button("上一页", systemImage: "chevron.left") {
                    tray.close()
                    jump(active, by: -1)
                }
                .disabled(target.current == 0)
                Button("下一页", systemImage: "chevron.right") {
                    tray.close()
                    jump(active, by: 1)
                }
                .disabled(target.current + 1 == target.pages.count)
            }
            if activeLeaf.paper.exam == nil {
                Button("左边留白", systemImage: "rectangle.lefthalf.inset.filled") {
                    tray.close()
                    extend(true)
                }
                .disabled(activeLeaf.paper.width >= 2999)
                Button("右边留白", systemImage: "rectangle.righthalf.inset.filled") {
                    tray.close()
                    extend(false)
                }
                .disabled(activeLeaf.paper.width >= 2999)
            }
            Button(scrolling ? "连续书写 ✓" : "连续书写", systemImage: "rectangle.portrait.on.rectangle.portrait") {
                tray.close()
                continuousMode.wrappedValue.toggle()
            }
            Button("清空本页", systemImage: "trash", role: .destructive) {
                tray.close()
                clear = PageAddress(target)
            }
        }
    }

    // Include the dock switch in the first row on wide screens.
    // The complete panel stays available in narrow windows and via More.
    @inline(never)
    private var quickWritingTools: AnyView {
        AnyView(HStack(spacing: 0) {
            basicWritingTools
            Divider().frame(height: 20).padding(.horizontal, 4)
            Button("更多", systemImage: "ellipsis") { tray.expanded = true }
                .accessibilityLabel("显示全部书写工具")
        }
        .buttonStyle(StripButton())
        .writingCluster().frame(maxWidth: 940)
        .accessibilityIdentifier("editor.writing.quick"))
    }

    @ViewBuilder private var basicWritingTools: some View {
        Button(floating ? "固定" : "悬浮", systemImage: floating ? "pin" : "rectangle.on.rectangle") {
            tray.close()
            floating.toggle()
        }.accessibilityLabel(floating ? "固定工具栏" : "悬浮工具栏")
            .accessibilityIdentifier("writing.float")
        Button("拖纸速度", systemImage: "hand.draw") {
            tray.close()
            panSettings = true
        }
        ForEach([Instrument.pen, .gel, .pencil, .lasso, .select].filter { $0 != pens.regular }, id: \.self) { mode in
            Button(mode.rawValue, systemImage: mode.symbol) { choose(mode) }
        }
        Button("图片", systemImage: "photo") {
            tray.close()
            photoPicker = true
        }
        Button("文字", systemImage: "textbox") {
            tray.close()
            typeText()
        }
    }

    @ViewBuilder private var writingCommands: some View {
        basicWritingTools
        if tray.expanded {
            Button(automatic ? "自动沉浸 ✓" : "自动沉浸", systemImage: "viewfinder") {
                automatic.toggle()
            }.accessibilityValue(automatic ? "开" : "关")
            ForEach([Instrument.highlight, .size], id: \.self) { mode in
                Button(mode.rawValue, systemImage: mode.symbol) { choose(mode) }
            }
            Button("试笔与设置", systemImage: "paintpalette") { openPenSettings() }
            Button(tools.tidy ? "整理笔迹 ✓" : "整理笔迹", systemImage: "textformat") { tools.tidy.toggle() }
                .accessibilityValue(tools.tidy ? "开" : "关")
            Button("手指和笔写", systemImage: "hand.draw") {
                tools.pencilOnly = false
                choose(.pen)
                activeLink.board?.installInk(tools)
            }
            Button("重做", systemImage: "arrow.uturn.forward") { undo(true) }
        }
    }

    @ViewBuilder private func shareCommands(_ target: Book) -> some View {
        if let original = store.file(target.source) {
            Button("导出原件", systemImage: "doc") {
                tray.close()
                store.presentShare([Disk.url(original.file)])
            }
        }
        Button("批注 PDF", systemImage: "square.and.arrow.up") {
            tray.close()
            choosePDF(target)
        }
        Button("打印", systemImage: "printer") {
            tray.close()
            choosePDF(target, printNow: true)
        }
        Button("隔空投送", systemImage: "airplayaudio") {
            tray.close()
            store.export(target)
        }
        .accessibilityLabel("隔空投送可编辑笔记")
        if tray.expanded {
            ForEach(Output.allCases.filter { $0 != .pdf }, id: \.self) { output in
                Button(output.title) {
                    tray.close()
                    store.export(target, format: output)
                }
            }
            Button("存入相册", systemImage: "photo.on.rectangle") {
                tray.close()
                store.export(target, format: .jpg, album: true)
            }
        }
    }

    @ViewBuilder private var studyCommands: some View {
        Button("学习计时", systemImage: "timer") {
            tray.close()
            timer = true
        }
        Button("回到专注", systemImage: "sun.horizon") {
            tray.close()
            leave(.focus)
        }
        Button("学习统计", systemImage: "chart.bar") {
            tray.close()
            leave(.statistics)
        }
        Button(store.library.preferences.editorCat.visible ? "隐藏小橘" : "显示小橘", systemImage: "cat") {
            tray.close()
            store.library.preferences.editorCat.visible.toggle()
        }
        Button("外观与护眼", systemImage: "paintpalette") {
            tray.close()
            appearance = true
        }
    }
}

extension Editor {
    private func deleteCurrentNote(fullTitle: Bool = false) -> some View {
        let address = PageAddress(book)
        return DeletePageNote(address: address, fullTitle: fullTitle, pause: {
            let noteID = store.memo(at: address)?.id
            link.board?.flow?.visibleMargins.values.first { $0.backdrop.page.id == noteID }?.cancelCleanup()
        }, finish: { ok in
            guard ok else { return }
            marginControls = nil
            tray.close()
        })
    }

    @ViewBuilder func marginBar(width: CGFloat) -> some View {
        if changingMargin, let joined = leaf.memo?.visibleJoin, memo == nil, tray.category == nil {
            let wide = width >= 704
            let layout = wide ? AnyLayout(HStackLayout(spacing: 9)) : AnyLayout(VStackLayout(spacing: 4))
            layout {
                HStack(spacing: 3) {
                    if width >= 920 {
                        Text("第 \(book.current + 1) 页").font(.subheadline.weight(.semibold))
                            .monospacedDigit().padding(.horizontal, 9)
                    }
                    ForEach([true, false], id: \.self) { left in
                        let selected = left == joined.left
                        Button {
                            joinMargin(left: left)
                        } label: {
                            VStack(spacing: 0) {
                                Image(
                                    systemName: left
                                        ? "rectangle.lefthalf.inset.filled" : "rectangle.righthalf.inset.filled"
                                )
                                .font(.system(size: 16)).frame(width: 40, height: 22)
                                Text(left ? "接左边" : "接右边").font(.system(size: 10))
                            }
                        }.buttonStyle(NoteChoice(selected: selected))
                            .accessibilityLabel(left ? "接在资料左边" : "接在资料右边")
                    }
                    Divider().frame(height: 23).padding(.horizontal, 2)
                    ForEach(MarginWidth.allCases, id: \.self) { size in
                        Button {
                            joinMargin(size)
                        } label: {
                            VStack(spacing: 0) {
                                Text(size.title).font(.system(size: 13, weight: .semibold)).frame(height: 19)
                                Text(size.measure).font(.system(size: 10))
                            }
                        }.buttonStyle(NoteChoice(selected: joined.width == size))
                            .accessibilityLabel(size.title + "，" + size.measure)
                    }
                }.writingCluster()
                HStack(spacing: 2) {
                    action("文字", "text.alignleft", marked: leaf.memo?.text.isEmpty == false) {
                        openDock(text: true)
                    }
                    action("下方", "rectangle.bottomhalf.inset.filled") { openDock() }
                    action("放大", "plus.magnifyingglass") {
                        link.board?.flow?.zoomMargin()
                        marginControls = nil
                    }.accessibilityLabel("放大接纸区域")
                    Divider().frame(height: 23).padding(.horizontal, 4)
                    action("收纸", "arrow.down.right.and.arrow.up.left") { foldMargin() }
                        .accessibilityHint("隐藏这一页的接纸，保留笔记")
                    deleteCurrentNote()
                    action("完成", "checkmark", selected: true) { marginControls = nil }
                        .accessibilityHint("保留接纸，隐藏设置")
                }.buttonStyle(.plain).writingCluster()
            }.padding(.horizontal, 6).padding(.bottom, 4).frame(maxWidth: .infinity)
                .background(colors.page)
                .accessibilityIdentifier("memo.margin.controls")
        }
    }
}

struct StripButton: ButtonStyle {
    @Environment(\.palette) private var colors
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(colors.icon)
            .padding(.horizontal, 3).frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .background(colors.accent.opacity(configuration.isPressed ? 0.14 : 0), in: Capsule())
    }
}

private struct NoteChoice: ButtonStyle {
    @Environment(\.palette) var colors
    let selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 1) { configuration.label }
            .frame(width: 50, height: 44)
            .foregroundStyle(selected ? colors.contrast : colors.icon)
            .surfaceFinish(radius: 22, selected: selected, interactive: true)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.68 : 1)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Tap, or slide across the labels and release. Only the highlight moves
/// during tracking, so a taller command grid cannot shift the user's target.
private struct TrayPicker: View {
    let selected: EditorCategory
    let pick: (EditorCategory) -> Void
    @Namespace private var highlight
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduce
    @GestureState private var tracking: EditorCategory?
    private var shown: EditorCategory { tracking ?? selected }
    var body: some View {
        GeometryReader { size in
            HStack(spacing:0) {
                ForEach(EditorCategory.allCases) { option in
                    Button {
                        if selected != option { pick(option) }
                    } label: {
                        Text(option.rawValue).font(.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.72)
                            .foregroundStyle(option == shown ? colors.accent : colors.ink.opacity(0.72))
                            .frame(maxWidth:.infinity,minHeight:34)
                            .background {
                                if option == shown {
                                    Color.clear.modifier(SelectionLens())
                                        .matchedGeometryEffect(id:"tray",in:highlight)
                                }
                            }
                            .frame(height:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(option == selected ? .isSelected : [])
                }
            }
            .animation(reduce ? nil : .snappy(duration:0.20), value:shown)
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 7)
                .updating($tracking) { drag, value, _ in
                    value = choice(drag, width:size.size.width)
                }.onEnded { drag in
                    if let value = choice(drag,width:size.size.width), value != selected { pick(value) }
                })
        }.frame(height:44).padding(.horizontal,4).frame(maxWidth:355).modifier(SelectionTrack())
    }

    private func choice(_ drag:DragGesture.Value,width:CGFloat) -> EditorCategory? {
        guard abs(drag.translation.width)>abs(drag.translation.height),
            drag.location.y >= -14, drag.location.y<=58, width > 1 else {return nil}
        let all = EditorCategory.allCases
        let part = min(1,max(0,drag.location.x / width))
        return all[min(all.count-1, Int(part * CGFloat(all.count)))]
    }
}

extension Editor {
    @inline(never)
    private func floatingHeader(_ plan: ToolLayout) -> AnyView {
        if !plan.single {
            return glassGroup {
                backToShelf
                Spacer(minLength: 0)
                pageNumber(arrows: plan.arrows)
                Spacer(minLength: 0)
                workspaceButtons(plan)
                minimize
            }
        }
        return AnyView(HStack(spacing: 6) {
            glassGroup {
                backToShelf
                if plan.width >= 850 && !desk.open { documentTitle(width: min(220, plan.width - 680)) }
                if plan.arrows { rule }
                pageNumber(arrows: plan.arrows)
            }
            Spacer(minLength: 0)
            glassGroup {
                workspaceButtons(plan)
                minimize
            }
        })
    }

    private var exitImmersion: some View {
        action("展开", "chevron.down") {
            tray.close()
            quietWriting = false
        }.accessibilityLabel("退出沉浸").accessibilityIdentifier("writing.expand")
    }

    private var favoritePens: some View {
        FavoritePens(tools: tools) { pen in
            choose(pen.mode)
            tools.color = pen.color
            tools.width = pen.width
            rememberPen()
            activeLink.writingBoard?.installInk(tools)
        }
    }

    @inline(never)
    func floatingTools(in size: CGSize) -> AnyView {
        let layout = FloatingLayout(size: size, header: desk.open && !quietWriting,
                                    includeDraft: quietWriting && desk.open && solo == nil)
        return AnyView(FloatingInstruments(layout: layout, pin: {
            tray.close()
            floating = false
        }) {
            action("撤销", "arrow.uturn.backward") { undo() }
            if layout.redo { action("重做", "arrow.uturn.forward") { undo(true) } }
            if layout.presets {
                rule
                favoritePens
                rule
            }
            tool(pens.regular)
            swatch
            tool(.eraser)
            tool(.move, short: true)
            if layout.marker { tool(.highlight) }
            if layout.draftZoom { draftZoomKey }
            if quietWriting { exitImmersion } else { writingButton(marker: layout.marker) }
        })
    }
}

// Only the handle owns the drag. Changes in its translation are local to the
// overlay, so the underlying PencilKit scroll views never follow the gesture.
private struct FloatingInstruments<Items: View>: View {
    let layout: FloatingLayout
    let pin: () -> Void
    @ViewBuilder let items: () -> Items
    @AppStorage("writing.anchorX") private var x = 0.5
    @AppStorage("writing.anchorY") private var y = 0.96
    @GestureState private var drag = CGSize.zero
    @Environment(\.palette) private var colors
    private var anchor: CGPoint { CGPoint(x: x, y: y) }

    private func shift(_ delta: CGSize) {
        let next = layout.moved(anchor, by: delta)
        x = Double(next.x)
        y = Double(next.y)
    }

    private var handle: some View {
        VStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 4) {
                    Circle().frame(width: 3.5, height: 3.5)
                    Circle().frame(width: 3.5, height: 3.5)
                }
            }
        }
        .foregroundStyle(drag == .zero ? colors.icon.opacity(0.68) : colors.keyInk)
        .frame(width: 44, height: 44).contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($drag) { value, delta, _ in delta = value.translation }
            .onEnded { value in
                if abs(value.translation.width) < 4 && abs(value.translation.height) < 4 { pin() }
                else { shift(value.translation) }
            })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("移动工具栏").accessibilityHint("拖动调整位置，轻点固定到顶部")
        .accessibilityIdentifier("writing.handle").accessibilityAddTraits(.isButton)
        .accessibilityAction { pin() }
        .accessibilityAction(named: "靠上") { y = 0 }
        .accessibilityAction(named: "靠下") { y = 1 }
        .accessibilityAction(named: "靠左") { x = 0 }
        .accessibilityAction(named: "靠右") { x = 1 }
        .help("拖动调整位置，轻点固定到顶部")
    }
    var body: some View {
        HStack(spacing: 0) {
            handle
            items()
        }
        .buttonStyle(WritingKey())
        .writingCluster()
        .frame(width: layout.extent, height: 50)
        .position(layout.position(anchor, drag: drag))
    }
}
