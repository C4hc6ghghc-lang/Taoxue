import PencilKit
import SwiftUI
import UIKit

// All live books use this adapter. An ink callback captures a stable address,
// never "the document that happens to be active" when the callback fires.
struct WritingPane: View {
    @Binding var value: Book
    @ObservedObject var link: CanvasLink
    @EnvironmentObject var store: Store
    @Environment(\.palette) private var colors
    let tools: Tools
    let continuous: Bool
    let edge: BindingEdge
    let resizing: Bool
    let trackPet: Bool
    let activate: () -> Void
    let strokeContact: (Bool) -> Void
    let open: (UUID, Int) -> Void
    let edit: (Element) -> Void
    let turn: (Int) -> Void
    var body: some View {
        let index = value.current
        let leaf = value.pages[index]
        let address = PageAddress(value)
        let host = CanvasHost(
            index: index, count: value.pages.count, turn: turn, page: leaf, files: store.library.allFiles,
            tools: tools, link: link, trackPet: trackPet,
            saved: { store.stage($0, at: InkAddress(page: address)) },
            update: { store.replaceElement($0, at: address) },
            open: open, edit: edit, failure: { store.error = $0.localizedDescription },
            activated: activate, strokeContact: strokeContact, pending: store.pendingInk(leaf.id), edge: edge)
        Group {
            if continuous || leaf.memo?.visibleJoin != nil {
                FlowCanvas(
                    host: host, book: value, singlePage: !continuous, edge: edge, resizing: resizing, store: store,
                    select: { n in
                        guard value.pages.indices.contains(n), value.current != n else { return }
                        value.current = n
                    })
            } else {
                host
            }
        }
        .background(colors.page).readingTint()
        .overlay {
            PageRail(index: index, count: value.pages.count, leading: edge == .right, preview: { n in
                guard value.pages.indices.contains(n) else { return nil }
                var hint = PageHint(value.pages[n], in: store.library)
                let sheet = value.pages[n]
                if let pending = store.pendingInk(sheet.id) { hint.ink = !pending.strokes.isEmpty }
                if let id = sheet.memo?.id, let drawing = store.pendingInk(id) {
                    hint.note = !drawing.strokes.isEmpty || sheet.memo?.text.isEmpty == false
                }
                return hint
            }) { turn($0 - index) }
        }
        .clipped()
        .onChange(of: leaf.id) { _, _ in
            if !continuous {
                link.selected = nil
                link.drawing = false
            }
        }
    }
}

extension Editor {
    // GestureState resets on interruption (rotation, system gestures, etc.).
    // Only the committed width lives in the book and triggers an autosave.
    private func divider(_ slot: DeskSlot, in frames: DeskGeometry, origin: DeskGeometry) -> some View {
        DeskDivider(geometry: frames, slot: slot, changed: setWidths, adjusting: dividerPreview?.slot == slot)
            .simultaneousGesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .updating($dividerPreview) { value, preview, _ in
                    let delta = origin.stacked ? value.translation.height : value.translation.width
                    let next = origin.resize(slot, translation: delta, final: false)
                    let sample = DividerPreview(slot: slot, layout: next)
                    if preview != sample { preview = sample }
                }
                .onEnded { value in
                    let delta = origin.stacked ? value.translation.height : value.translation.width
                    setWidths(origin.resize(slot, translation: delta, final: true))
                })
            .opacity(solo == nil ? 1 : 0).allowsHitTesting(solo == nil).accessibilityHidden(solo != nil)
            .placed(in: frames.separator(slot)).zIndex(1)
    }
    func stage(in size: CGSize) -> some View {
        let origin = DeskGeometry(size: size, layout: desk, tablet: tablet, keepNarrowStack: style == .simple)
        let frames = dividerPreview.map {
            DeskGeometry(size: size, layout: $0.layout, tablet: tablet, keepNarrowStack: style == .simple)
        } ?? origin
        return ZStack(alignment: .topLeading) {
            paneContent(.main, $book, in: frames)
            if desk.visible(.first, wide: frames.wide), let first = bindingFor(.first) {
                paneContent(.first, first, in: frames).id(first.wrappedValue.id)
                divider(.first, in: frames, origin: origin)
            }
            if desk.visible(.second, wide: frames.wide), let second = bindingFor(.second) {
                paneContent(.second, second, in: frames).id(second.wrappedValue.id)
                divider(.second, in: frames, origin: origin)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(colors.page)
        .clipped()
        .onChange(of: size, initial: true) { _, now in
            if writingSize != now { writingSize = now }
            if !desk.visible(focus, wide: frames.wide) { focus = .main }
            if let solo, !desk.visible(solo, wide: frames.wide) { self.solo = nil }
        }
    }
    private func paneContent(_ slot: DeskSlot, _ binding: Binding<Book>, in frames: DeskGeometry) -> some View {
        let value = binding.wrappedValue
        let hidden = solo != nil && solo != slot
        let frame = solo == slot ? CGRect(origin: .zero, size: frames.size) : frames.frame(slot)
        let owner = linkFor(slot)
        let main = slot == .main
        let isActive = active == slot
        let useFlow = main ? scrolling : true
        return VStack(spacing: 0) {
            if desk.open && !quietWriting {
                paneHeader(slot, value, active: isActive, width: frame.width)
                Divider()
            }
            WritingPane(
                value: binding, link: owner, tools: tools, continuous: useFlow,
                edge: solo == nil ? frames.bindingEdge(slot) : .free,
                resizing: dividerPreview != nil,
                trackPet: main && !desk.open && store.library.preferences.editorCat.visible,
                activate: { activate(slot) },
                strokeContact: { down in penContact(down, slot: slot) },
                open: { id, n in
                    activate(slot)
                    openMaterial(id, n)
                },
                edit: { item in
                    activate(slot)
                    typing = item
                },
                turn: { jump(slot, by: $0) }
            )
            .overlay {
                if sparkSlot == slot, let sparks {
                    BurstView(point: sparks, kind: .gather).allowsHitTesting(false)
                }
            }.overlay {
                if main && !desk.open {
                    Companion(
                        layout: $store.library.preferences.editorCat, writing: true,
                        paused: link.drawing || library || timer || editPaper != nil || directory != nil
                            || appearance || memo != nil || tray.category != nil)
                }
            }
        }.clipped()
            .overlay(alignment: .top) {
                if quietWriting && desk.open && isActive && solo == nil {
                    Capsule().fill(colors.accent.opacity(0.7)).frame(width: 32, height: 2)
                        .allowsHitTesting(false)
                }
            }
            .opacity(hidden ? 0 : 1).allowsHitTesting(!hidden).accessibilityHidden(hidden)
            .placed(in: frame)
    }
    private var framesNeedIndividualClose: Bool { desk.both && allowsTwo }

    func paneHeader(_ slot: DeskSlot, _ target: Book, active: Bool, width: CGFloat) -> some View {
        let main = slot == .main
        let simple = style == .simple
        let label = main ? (book.source == nil ? "正文" : "资料") : "草稿"
        let name = target.name.replacingOccurrences(of: " · 批注", with: "")
        return HStack(spacing: 2) {
            Button {
                if simple && active { tray.toggle(.page, on: slot) } else { activate(slot) }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: active ? "pencil.circle.fill" : (main ? "doc.text" : target.paperSymbol))
                        .font(.system(size: 15, weight: .medium))
                    Text(width < (simple ? 480 : 175) ? label : name)
                        .font((simple ? Font.footnote : .subheadline).weight(active ? .medium : .regular))
                        .lineLimit(1).truncationMode(.middle)
                    if simple && active {
                        Image(systemName: tray.target == slot && tray.category == .page ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                }
                .foregroundStyle(active ? colors.ink : colors.ink.opacity(0.62))
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .contentShape(Rectangle())
            }.accessibilityLabel(simple && active ? "\(label)页面操作" : "选择\(label)《\(name)》")
                .accessibilityAddTraits(active ? .isSelected : [])
            if !main && width >= (simple ? 345 : 296) {
                JumpField(index: target.current, count: target.pages.count, back: returnTarget(slot, in: target)) { jump(slot, by: $0 - target.current) }
            } else if (!simple && main) || (!main && width >= 268) {
                Button("第 \(target.current+1) 页") { catalog(slot) }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                    .frame(minHeight: 40)
            }
            if !main && width >= (simple ? 418 : 370) {
                Button {
                    addPage(slot)
                } label: {
                    Image(systemName: "plus").frame(width: 40, height: 40)
                }
                .accessibilityLabel("加一页草稿")
            }
            if simple {
                if !main && width >= 380 {
                    Button { writeCloser(slot) } label: {
                        Image(systemName: "plus.magnifyingglass")
                            .font(.system(size: 16)).frame(width: 40, height: 40).contentShape(Rectangle())
                    }.accessibilityLabel("放大草稿书写，再点适应纸宽")
                }
                Button {
                    isolate(slot)
                } label: {
                    HStack(spacing: 4) {
                        Image(
                            systemName: solo == slot
                                ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    }
                    .font(.system(size: 14, weight: .medium)).frame(minWidth: 40, minHeight: 40).contentShape(
                        Rectangle())
                }.accessibilityLabel(solo == slot ? "还原分栏" : "单独放大" + label)
            } else {
                Menu {
                    Text(target.name + " · 第 \(target.current+1) 页")
                    if !main {
                        Button("更换草稿", systemImage: "arrow.triangle.2.circlepath") {
                            chooseDraft(slot, beside: allowsTwo && desk.both)
                        }
                    }
                    Button("加一页", systemImage: "plus.square") { addPage(slot) }
                    Button("目录与书签", systemImage: "list.bullet") { catalog(slot) }
                    Button("纸张设置", systemImage: "doc") { editSheet(slot) }
                    Button("恢复适宽", systemImage: "arrow.left.and.right") {
                        activate(slot)
                        linkFor(slot).board?.fitPaper()
                    }
                    if !main {
                        Button("导出这份草稿", systemImage: "square.and.arrow.up") { store.export(target, format: .pdf) }
                    }
                    Divider()
                    layoutCommands
                } label: {
                    Image(systemName: "ellipsis").frame(width: 38, height: 40).contentShape(Rectangle())
                }.accessibilityLabel("\(label)页面操作")
            }
            if !main && (!simple || (solo == nil && framesNeedIndividualClose)) {
                Button {
                    hide(slot)
                } label: {
                    Image(
                        systemName: stacked
                            ? (desk.left == slot ? "chevron.up" : "chevron.down")
                            : (desk.left == slot ? "chevron.left" : "chevron.right")
                    )
                    .font(.system(size: 14, weight: .semibold)).frame(width: 38, height: 40).contentShape(
                        Rectangle())
                }.accessibilityLabel("收起\(target.name)")
            }
        }.padding(.leading, 10).padding(.trailing, 3)
            .buttonStyle(.plain).foregroundStyle(colors.icon)
            .frame(height: 40).background(!simple && active ? colors.bar.opacity(0.65) : colors.page)
            .overlay(alignment: .bottomLeading) {
                if active { Capsule().fill(colors.accent).frame(width: 28, height: 2).padding(.leading, 10) }
            }
    }
}
