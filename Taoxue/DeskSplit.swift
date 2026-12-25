import SwiftUI
import UIKit

// Change placement without rebuilding either canvas or losing its viewport.
struct DeskSplit: Layout {
    let documentFirst: Bool
    let fraction: CGFloat
    let gap: CGFloat = 26
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
            return
        }
        let space = max(0, bounds.width - gap)
        let width = space * fraction
        let left = documentFirst ? width : space - width
        func place(_ i: Int, _ x: CGFloat, _ w: CGFloat) {
            subviews[i].place(
                at: CGPoint(x: bounds.minX + x, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: w, height: bounds.height))
        }
        place(0, documentFirst ? 0 : left + gap, width)
        place(1, left, gap)
        place(2, documentFirst ? left + gap : 0, space - width)
    }
}

struct ScratchDivider: View {
    let width: CGFloat
    let documentFirst: Bool
    @Binding var ratio: Double
    @State private var origin: Double?
    @Environment(\.palette) private var colors
    var body: some View {
        ZStack {
            colors.bar
            Rectangle().fill(colors.ink.opacity(0.12)).frame(width: 1)
            Capsule().fill(colors.bar).frame(width: 19, height: 80)
            Capsule().fill(colors.ink.opacity(origin == nil ? 0.4 : 0.85)).frame(width: 5, height: 56)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { event in
                    if origin == nil { origin = ratio }
                    ratio = SheetSplit.adjust(
                        origin ?? ratio, translation: event.translation.width, width: width, first: documentFirst)
                }.onEnded { _ in origin = nil }
            )
            .onTapGesture(count: 2) { ratio = 0.5 }
            .accessibilityLabel("拖动调整两边大小，双击平分")
            .accessibilityValue("资料占\(Int(ratio*100))%")
            .accessibilityAdjustableAction {
                ratio = (ratio + ($0 == .increment ? 0.05 : -0.05)).clamped(0.22...0.78)
            }
    }
}

struct ScratchSheet: View {
    @Binding var draft: Book
    var tools: Tools
    @ObservedObject var link: CanvasLink
    @EnvironmentObject var store: Store
    var activate: () -> Void
    private func turn(_ by: Int) {
        let n = draft.current + by
        guard draft.pages.indices.contains(n) else { return }
        store.flush()
        draft.current = n
        activate()
    }
    var body: some View {
        let p = draft.pages[draft.current]
        CanvasHost(
            index: draft.current, count: draft.pages.count, turn: turn, page: p, files: store.library.allFiles,
            tools: tools, link: link, trackPet: false,
            saved: { store.stage($0, page: p.id) },
            update: { e in
                guard let i = draft.pages.firstIndex(where: { $0.id == p.id }),
                    let j = draft.pages[i].objects.firstIndex(where: { $0.id == e.id })
                else { return }
                draft.pages[i].objects[j] = e
            }, open: { _, _ in }, edit: { _ in }, failure: { store.error = $0.localizedDescription },
            activated: activate
        )
        .readingTint().clipped()
        .overlay(alignment: .bottom) {
            Menu {
                Button("上一页") { turn(-1) }.disabled(draft.current == 0)
                Button("下一页") { turn(1) }.disabled(draft.current + 1 == draft.pages.count)
                Button("加一页草稿", systemImage: "plus") {
                    store.flush()
                    draft.pages.append(Leaf(paper: p.paper.plainContinuation))
                    draft.current = draft.pages.count - 1
                    activate()
                }
                Button("草稿适宽") { link.board?.fitPaper() }
            } label: {
                Text("草稿 \(draft.current+1)/\(draft.pages.count)  ▾").font(.caption.bold())
                    .padding(.horizontal, 12).padding(.vertical, 7).background(.regularMaterial, in: Capsule())
            }.padding(.bottom, 5)
        }
    }
}
