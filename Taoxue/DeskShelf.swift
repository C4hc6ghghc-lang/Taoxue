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

struct ShelfHero: View {
    @EnvironmentObject private var store: Store
    @Environment(\.palette) private var colors
    let book: Book?
    let wide: Bool
    let draft: Bool
    let create: () -> Void

    var body: some View {
        Button {
            if let book { store.resume(book) } else { create() }
        } label: {
            HStack(spacing: wide ? 24 : 15) {
                preview
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: book == nil ? "pencil.tip" : "clock")
                        Text(book == nil ? "开始书写" : "接着写")
                    }.font(.subheadline.weight(.medium)).foregroundStyle(colors.accent)
                    Text(book?.displayTitle ?? (draft ? "新建草稿纸" : "新建笔记本")).font(
                        wide ? .title2.bold() : .title3.bold()
                    ).foregroundStyle(colors.ink).lineLimit(2).minimumScaleFactor(0.82).truncationMode(
                        .middle)
                    if let book {
                        let page = book.pages[book.current]
                        HStack(spacing: 5) {
                            Text("第 \(String(book.current + 1)) / \(String(book.pages.count)) 页")
                            if page.star { Image(systemName: "bookmark.fill").accessibilityLabel("有书签") }
                            if page.memo?.hasContent == true {
                                Image(systemName: "note.text").accessibilityLabel("有本页笔记")
                            }
                        }.font(.footnote.monospacedDigit()).foregroundStyle(colors.ink.opacity(0.7))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        if book.pages.count > 1 {
                            PageProgress(index: book.current, count: book.pages.count).frame(maxWidth: 212)
                        }
                    } else {
                        Text("选择纸张和尺寸").font(.footnote).foregroundStyle(colors.ink.opacity(0.66))
                    }
                }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: book == nil ? "plus" : "arrow.up.right").font(
                    .system(size: 16, weight: .semibold)
                ).frame(width: 38, height: 38).foregroundStyle(colors.contrast).background(
                    colors.accent, in: Circle())
            }.padding(.horizontal, wide ? 24 : 16).padding(.vertical, 16).frame(
                maxWidth: .infinity, minHeight: wide ? 178 : 148
            ).background {
                ZStack {
                    LinearGradient(
                        colors: [colors.accent.opacity(colors.tone == nil ? 0.055 : 0.115), .clear],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                    Contours().stroke(colors.accent.opacity(0.135), lineWidth: 0.55).mask(
                        LinearGradient(
                            colors: [.clear, .clear, .black], startPoint: .leading, endPoint: .trailing))
                }.allowsHitTesting(false)
            }.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)).surfaceFinish(
                radius: 24, interactive: true
            ).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("desk.resume")
    }

    private var preview: some View {
        let height: CGFloat = wide ? 124 : 93
        return ZStack {
            if let book, store.writingID == nil, store.tab == .desk {
                SheetPreview(sheet: book.pages[book.current], height: height)
            } else if let book {
                NotebookMark(book: book, height: height)
            } else {
                NewPaperMark(height: height)
            }
        }.background {
            RoundedRectangle(cornerRadius: 5).fill(.white).shadow(
                color: .black.opacity(0.13), radius: 4, y: 2
            ).rotationEffect(.degrees(8)).offset(x: 1, y: 1)
        }.rotationEffect(.degrees(-5)).accessibilityHidden(true)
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
                            colors.bar.opacity(0.66), in: RoundedRectangle(cornerRadius: 15)
                        ).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }.frame(height: 64).scrollIndicators(.hidden)
    }
}
