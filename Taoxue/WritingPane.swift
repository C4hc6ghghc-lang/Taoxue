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
    let trackPet: Bool
    let activate: () -> Void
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
            activated: activate, pending: store.pendingInk(leaf.id))
        Group {
            if continuous {
                FlowCanvas(
                    host: host, book: value, store: store,
                    select: { n in
                        guard value.pages.indices.contains(n), value.current != n else { return }
                        value.current = n
                    })
            } else {
                host
            }
        }
        .background(colors.page).readingTint()
        .overlay { PageRail(index: index, count: value.pages.count) { turn($0 - index) } }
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
    func stage(in size: CGSize) -> some View {
        let frames = DeskGeometry(size: size, layout: desk, tablet: tablet, keepNarrowStack: style == .simple)
        return ZStack(alignment: .topLeading) {
            paneContent(.main, $book, in: frames)
            if desk.visible(.first, wide: frames.wide), let first = bindingFor(.first) {
                paneContent(.first, first, in: frames).id(first.wrappedValue.id)
                DeskDivider(geometry: frames, slot: .first, changed: setWidths)
                    .placed(in: frames.separator(.first))
            }
            if desk.visible(.second, wide: frames.wide), let second = bindingFor(.second) {
                paneContent(.second, second, in: frames).id(second.wrappedValue.id)
                DeskDivider(geometry: frames, slot: .second, changed: setWidths)
                    .placed(in: frames.separator(.second))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(colors.page)
        .clipped()
        .onChange(of: size, initial: true) { _, now in
            if writingSize != now { writingSize = now }
            if !desk.visible(focus, wide: frames.wide) { focus = .main }
        }
    }
    private func paneContent(_ slot: DeskSlot, _ binding: Binding<Book>, in frames: DeskGeometry) -> some View {
        let value = binding.wrappedValue
        let frame = frames.frame(slot)
        let owner = linkFor(slot)
        let main = slot == .main
        let isActive = active == slot
        let useFlow = main ? scrolling : true
        return VStack(spacing: 0) {
            if desk.open {
                paneHeader(slot, value, active: isActive, width: frame.width)
                Divider()
            }
            WritingPane(
                value: binding, link: owner, tools: tools, continuous: useFlow,
                trackPet: main && !desk.open && store.library.preferences.editorCat.visible,
                activate: { activate(slot) },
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
        }.clipped().placed(in: frame)
    }
    func paneHeader(_ slot: DeskSlot, _ target: Book, active: Bool, width: CGFloat) -> some View {
        let main = slot == .main
        let label = main ? (book.source == nil ? "正文" : "资料") : "草稿"
        let name = target.name.replacingOccurrences(of: " · 批注", with: "")
        return HStack(spacing: 2) {
            Button {
                activate(slot)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: active ? "pencil.circle.fill" : (main ? "doc.text" : target.paperSymbol))
                        .font(.system(size: 15, weight: .medium))
                    Text(width < 175 ? label : name).font(.subheadline.weight(active ? .semibold : .regular))
                        .lineLimit(1).truncationMode(.middle)
                }
                .foregroundStyle(active ? colors.ink : colors.ink.opacity(0.62))
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .contentShape(Rectangle())
            }.accessibilityLabel("选择\(label)《\(name)》").accessibilityAddTraits(active ? .isSelected : [])
            if !main && width >= 296 {
                JumpField(index: target.current, count: target.pages.count) { jump(slot, by: $0 - target.current) }
            } else if main || width >= 220 {
                Button("第 \(target.current+1) 页") { catalog(slot) }
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                    .frame(minHeight: 40)
            }
            if !main && width >= 370 {
                Button {
                    addPage(slot)
                } label: {
                    Image(systemName: "plus").frame(width: 40, height: 40)
                }
                .accessibilityLabel("加一页草稿")
            }
            if style == .simple {
                Button {
                    activate(slot)
                    tray.toggle(.page, on: slot)
                } label: {
                    Image(
                        systemName: tray.target == slot && tray.category == .page
                            ? "chevron.up" : "slider.horizontal.3"
                    )
                    .frame(width: 38, height: 40).contentShape(Rectangle())
                }.accessibilityLabel("\(label)页面操作")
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
            if !main {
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
            .frame(height: 40).background(active ? colors.bar : colors.page)
            .overlay(alignment: .bottomLeading) {
                if active { Capsule().fill(colors.accent).frame(width: 28, height: 2).padding(.leading, 10) }
            }
    }
}
