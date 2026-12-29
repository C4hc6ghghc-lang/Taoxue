import SwiftUI

struct StudySearch: View {
    @Binding var text: String
    let prompt: String
    var focusOnOpen = false
    @Environment(\.palette) private var colors
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundStyle(colors.icon.opacity(0.62))
            TextField(prompt, text: $text).focused($focused).submitLabel(.search).textInputAutocapitalization(
                .never
            ).autocorrectionDisabled()
            if !text.isEmpty {
                Button {
                    text = ""
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44).foregroundStyle(
                        colors.icon.opacity(0.6))
                }.buttonStyle(.plain).accessibilityLabel("清除搜索")
            }
        }.padding(.leading, 14).padding(.trailing, 5).frame(minHeight: 46).background(
            colors.ink.opacity(0.045), in: RoundedRectangle(cornerRadius: 15)
        ).overlay(
            RoundedRectangle(cornerRadius: 15).stroke(colors.accent.opacity(focused ? 0.55 : 0), lineWidth: 1)
        ).onAppear { if focusOnOpen { focused = true } }
    }
}

/// The whole card accepts a tap, while native horizontal paging selects a
/// different notebook without loading an editor or changing its reading point.
struct RecentDesk: View {
    let books: [Book]
    let wide: Bool
    let draft: Bool
    let create: () -> Void
    @State private var selection: UUID?
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 27, style: .continuous)
        let still = reduce
        Group {
            if books.count <= 1 {
                ShelfHero(book: books.first, wide: wide, draft: draft, current: true, create: create)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(books) { book in
                            ShelfHero(
                                book: book, wide: wide, draft: draft,
                                current: (selection ?? books.first?.id) == book.id, create: create
                            ).containerRelativeFrame(.horizontal).scrollTransition(
                                .interactive, axis: .horizontal
                            ) { card, phase in
                                card.opacity(still || phase.isIdentity ? 1 : 0.30).scaleEffect(
                                    still || phase.isIdentity ? 1 : 0.95)
                            }.id(book.id)
                        }
                    }.scrollTargetLayout()
                }.scrollTargetBehavior(.paging).scrollIndicators(.hidden).scrollPosition(id: $selection)
                    .overlay(alignment: .bottomLeading) { position }.onChange(
                        of: books.first?.id, initial: true
                    ) { _, first in selection = first }
            }
        }.frame(height: wide ? 194 : 170).background { Horizon(palette: colors) }.clipShape(shape).overlay {
            shape.strokeBorder(.white.opacity(0.47), lineWidth: 1).allowsHitTesting(false)
        }.shadow(color: colors.ink.opacity(0.075), radius: 12, y: 6)
    }

    private var position: some View {
        HStack(spacing: 4) {
            ForEach(books) { item in
                let picked = item.id == (selection ?? books.first?.id)
                Capsule().fill(colors.accent.opacity(picked ? 0.9 : 0.20)).frame(
                    width: picked ? 16 : 5, height: 5)
            }
        }.animation(reduce ? nil : .snappy(duration: 0.24), value: selection).padding(
            .leading, wide ? 26 : 20
        ).padding(.bottom, 15).allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct ShelfHero: View {
    @EnvironmentObject private var store: Store
    @Environment(\.palette) private var colors
    let book: Book?
    let wide: Bool
    let draft: Bool
    let current: Bool
    let create: () -> Void
    var body: some View {
        Button {
            if let book { store.resume(book) } else { create() }
        } label: {
            HStack(spacing: wide ? 34 : 15) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Image(systemName: book == nil ? "pencil.tip" : "clock")
                        Text(book == nil ? "开始书写" : "接着写")
                        Image(systemName: "chevron.right").font(.caption2.bold())
                    }.font(.subheadline.weight(.semibold)).foregroundStyle(colors.accent)
                    Text(book?.displayTitle ?? (draft ? "新建草稿纸" : "新建笔记本")).font(
                        wide ? .title.bold() : .title2.bold()
                    ).lineLimit(2).minimumScaleFactor(0.72).truncationMode(.middle)
                    if let book {
                        let page = book.pages[book.current]
                        HStack(spacing: 6) {
                            Text("第 \(String(book.current + 1)) / \(String(book.pages.count)) 页")
                            if page.star { Image(systemName: "bookmark.fill").accessibilityLabel("有书签") }
                            if page.memo?.hasContent == true {
                                Image(systemName: "note.text").accessibilityLabel("有本页笔记")
                            }
                        }.font(.subheadline.monospacedDigit()).foregroundStyle(colors.ink.opacity(0.72))
                            .lineLimit(1).minimumScaleFactor(0.73)
                        if book.pages.count > 1 {
                            PageProgress(index: book.current, count: book.pages.count).frame(
                                maxWidth: wide ? 174 : 105)
                        }
                    } else {
                        Text("选择纸张和尺寸").font(.footnote).foregroundStyle(colors.ink.opacity(0.68))
                    }
                }.foregroundStyle(colors.ink).padding(.bottom, 10).multilineTextAlignment(.leading).frame(
                    maxWidth: .infinity, alignment: .leading)
                preview
            }.padding(.leading, wide ? 26 : 20).padding(.trailing, wide ? 38 : 27).frame(
                maxWidth: .infinity, maxHeight: .infinity
            ).contentShape(Rectangle())
        }.buttonStyle(ShelfPress()).accessibilityIdentifier("desk.resume").accessibilityHint(
            "轻点打开，左右滑动可切换最近的本子")
    }
    private var preview: some View {
        let height: CGFloat = wide ? 126 : 100
        return ZStack {
            if let book, current, store.writingID == nil, store.tab == .desk {
                SheetPreview(sheet: book.pages[book.current], height: height)
            } else if let book {
                NotebookMark(book: book, height: height)
            } else {
                NewPaperMark(height: height)
            }
        }.background {
            RoundedRectangle(cornerRadius: 5).fill(.white).shadow(
                color: .black.opacity(0.12), radius: 4, y: 2
            ).rotationEffect(.degrees(-11)).offset(x: -6, y: 0)
        }.rotationEffect(.degrees(6)).shadow(color: colors.ink.opacity(0.22), radius: 10, y: 8).frame(
            width: wide ? 121 : 92
        ).accessibilityHidden(true)
    }
}

struct ShelfPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(!reduce && configuration.isPressed ? 0.975 : 1).opacity(
            configuration.isPressed ? 0.82 : 1
        ).animation(reduce ? nil : .snappy(duration: 0.22), value: configuration.isPressed)
    }
}

private struct NewPaperMark: View {
    let height: CGFloat
    @Environment(\.palette) private var colors
    var body: some View {
        Canvas { context, size in
            var path = Path()
            for y in stride(from: size.height * 0.24, to: size.height - 6, by: size.height / 13) {
                path.move(to: CGPoint(x: 7, y: y))
                path.addLine(to: CGPoint(x: size.width - 7, y: y))
            }
            context.stroke(path, with: .color(colors.accent.opacity(0.25)), lineWidth: 0.7)
        }.frame(width: height * 0.71, height: height).background(.white).overlay(alignment: .topLeading) {
            Image(systemName: "water.waves").font(.footnote).foregroundStyle(colors.accent).padding(7)
        }.clipShape(RoundedRectangle(cornerRadius: 4)).shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}

struct MoreRecent: View {
    let books: [Book]
    @EnvironmentObject private var store: Store
    @Environment(\.palette) private var colors
    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(books) { book in
                    Button {
                        store.resume(book)
                    } label: {
                        HStack(spacing: 10) {
                            NotebookMark(book: book, height: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(book.displayTitle).font(.subheadline.weight(.semibold)).truncationMode(
                                    .middle)
                                Text(book.positionLabel).font(.caption.monospacedDigit()).foregroundStyle(
                                    colors.ink.opacity(0.65))
                            }.lineLimit(1).minimumScaleFactor(0.85).frame(maxWidth: 168, alignment: .leading)
                        }.padding(.vertical, 8).padding(.horizontal, 11).background(
                            colors.bar, in: RoundedRectangle(cornerRadius: 14)
                        ).contentShape(Rectangle())
                    }.buttonStyle(ShelfPress()).accessibilityIdentifier(book.source == nil ? "desk.resume" : "desk.recent")
                }
            }
        }.frame(height: 64).scrollIndicators(.hidden)
    }
}
