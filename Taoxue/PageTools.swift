import QuickLookThumbnailing
import SwiftUI
import UIKit

actor CoverCache {
    static let shared = CoverCache()
    private let images = NSCache<NSString, UIImage>()
    init() {
        images.totalCostLimit = 12 * 1024 * 1024
        images.countLimit = 60
    }
    func load(_ name: String) async -> UIImage? {
        guard !Task.isCancelled else { return nil }
        if let cached = images.object(forKey: name as NSString) { return cached }
        let url = Disk.url(name)
        var image = autoreleasepool {
            url.pathExtension.lowercased() == "pdf"
                ? PagePreview.preview(Element(kind: .page), url: url, limit: 326)
                : PagePreview.image(url, limit: 326)
        }
        if image == nil && !Task.isCancelled {
            let request = QLThumbnailGenerator.Request(
                fileAt: url, size: CGSize(width: 230, height: 326), scale: 1, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
        }
        if let image {
            let pixels = image.cgImage
            images.setObject(
                image, forKey: name as NSString, cost: (pixels?.bytesPerRow ?? 1304) * (pixels?.height ?? 326))
        }
        return image
    }
}

struct FileCover: View {
    var file: Material
    var height: CGFloat
    @State private var cover: UIImage?
    var body: some View {
        ZStack {
            if let cover {
                Image(uiImage: cover).resizable().scaledToFit()
            } else {
                LinearGradient(
                    colors: [Color(white: 0.95), Color(white: 0.86)], startPoint: .topLeading,
                    endPoint: .bottomTrailing)
                Text(Disk.url(file.file).pathExtension.uppercased()).font(.caption2.bold()).foregroundStyle(.black)
            }
        }
        .frame(width: height * 0.735, height: height)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(.black.opacity(0.13), lineWidth: 0.6))
        .shadow(color: .black.opacity(0.12), radius: 2, y: 2)
        .accessibilityHidden(true)
        .task(id: file.preview) {
            cover = nil
            let result = await CoverCache.shared.load(file.preview)
            if !Task.isCancelled { cover = result }
        }
    }
}

struct ReturnTarget {
    let index: Int
    let action: () -> Void
}

struct JumpField: View {
    let index: Int
    let count: Int
    var back: ReturnTarget? = nil
    var go: (Int) -> Void
    @FocusState private var focused: Bool
    @State private var text = ""
    private var target: Int? { PageDestination.index(for: text, count: count) }
    private var invalid: Bool { focused && !text.isEmpty && target == nil }
    private var width: CGFloat { count > 9999 ? 53 : 43 }
    var body: some View {
        HStack(spacing: 1) {
            TextField("", text: $text, prompt: Text(String(index + 1)))
                .multilineTextAlignment(.center)
                .focused($focused).keyboardType(.numberPad).submitLabel(.go)
                .frame(width:width, height: 35)
                .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 11))
                .foregroundStyle(invalid ? Color.red : Color.primary)
                .accessibilityLabel("输入页码，共\(count)页")
                .accessibilityIdentifier("page.number")
                .onChange(of: focused, initial: true) { _, edit in text = edit ? "" : String(index + 1) }
                .onChange(of: index) { _, value in if !focused { text = String(value + 1) } }
                .onSubmit { submit() }
                .task(id: text) {
                    guard focused, let n = target else { return }
                    // Wait only if this could be the beginning of a longer page number.
                    let delay = (n + 1 <= count / 10) ? 430 : 90
                    do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                    if !Task.isCancelled && focused && index != n && target == n { go(n) }
                }
            Group {
                if focused {
                    Button(action: submit) {
                        Text(invalid ? "取消" : "完成").foregroundStyle(invalid ? Color.red : Color.accentColor)
                            .frame(maxWidth: .infinity, minHeight: 38).contentShape(Rectangle())
                    }
                } else if let back {
                    Button(action: back.action) {
                        VStack(spacing: 1) {
                            Text("/\(String(count))").foregroundStyle(.secondary).font(.caption2)
                            HStack(spacing: 2) {
                                Image(systemName: "arrow.uturn.backward")
                                Text(String(back.index + 1))
                            }.font(.caption2.bold()).foregroundStyle(Color.accentColor)
                        }.frame(maxWidth: .infinity, minHeight: 38).contentShape(Rectangle())
                    }.accessibilityLabel("回到第\(back.index + 1)页").accessibilityIdentifier("page.return")
                } else {
                    Text("/\(String(count))").foregroundStyle(.secondary)
                }
            }.frame(width:width).buttonStyle(.plain)
        }.font(.caption.monospacedDigit().bold()).lineLimit(1).minimumScaleFactor(0.78).fixedSize()
    }
    private func submit() {
        if let n = target, n != index { go(n) }
        focused = false
    }
}

struct PageHint: Equatable {
    var file: String?
    var page: Int = 0
    var star = false
    var note = false
    var ink = false
    var title = ""

    init(_ sheet: Leaf, in library: Library) {
        if let source = sheet.objects.first(where: { $0.kind == .page && $0.locked == true }),
            let item = library.allFiles.first(where: { $0.id == source.reference }) {
            file = item.preview
            page = source.page
        } else {
            title = String(sheet.title.prefix(20))
        }
        star = sheet.star
        note = sheet.memo?.hasContent == true
        ink = sheet.ink != nil
    }
    init(file: String, page: Int, star: Bool) {
        self.file = file
        self.page = page
        self.star = star
    }
}

private actor ScrubPreview {
    static let shared = ScrubPreview()
    func load(_ hint: PageHint) -> UIImage? {
        guard !Task.isCancelled, let name = hint.file else { return nil }
        return autoreleasepool {
            PagePreview.preview(Element(kind: .page, page: hint.page), url: Disk.url(name), limit: 224)
        }
    }
}

// A preview only requests the currently hovered page, never every page passed
// over. Rendering is isolated from the full-size document and never moves it.
struct PagePeek: View {
    let index: Int
    let count: Int
    let hint: PageHint?
    var showPicture: Bool
    var fine: Bool
    var leading = false
    @Environment(\.palette) private var colors
    @State private var displayed: PageHint?
    @State private var preview: UIImage?
    var body: some View {
        VStack(spacing: 5) {
            if showPicture, hint?.file != nil {
                ZStack {
                    RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.78))
                    if displayed == hint, let preview {
                        Image(uiImage: preview).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 4))
                    } else {
                        Image(systemName:"doc.text").font(.title2).foregroundStyle(colors.icon.opacity(0.35))
                    }
                }.frame(width:72,height:88)
            }
            HStack(spacing:4) {
                if hint?.star == true { Image(systemName: "bookmark.fill") }
                if hint?.note == true { Image(systemName: "note.text") }
                else if hint?.ink == true { Image(systemName: "pencil.tip") }
                Text(String(index + 1)).font(.headline.monospacedDigit())
                Text("/ \(String(count))").foregroundStyle(.secondary).font(.caption.monospacedDigit())
            }.foregroundStyle(colors.ink)
            if showPicture, let title = hint?.title, !title.isEmpty {
                Text(title).font(.caption).lineLimit(1).frame(maxWidth:120)
            }
            if showPicture && count > 35 {
                Text(fine ? "上下微调" : (leading ? "向右移可微调" : "向左移可微调")).font(.caption2.weight(.medium)).foregroundStyle(colors.icon)
            }
        }
        .font(.caption).lineLimit(1).minimumScaleFactor(0.76)
        .padding(.horizontal,12).padding(.vertical,9)
        .surfaceFinish(radius:18)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: hint) {
            guard showPicture, let hint, hint.file != nil, hint != displayed else { return }
            do { try await Task.sleep(for:.milliseconds(85)) } catch { return }
            let image = await ScrubPreview.shared.load(hint)
            if !Task.isCancelled { displayed = hint; preview = image }
        }
    }
}

struct PageRail: View {
    let index: Int
    let count: Int
    var leading = false
    var preview: ((Int) -> PageHint?)? = nil
    var go: (Int) -> Void
    @Environment(\.palette) private var colors
    @GestureState private var touching = false
    @State private var drag: PageScrub?
    // Global translation stays stable as the thumb moves. The only hit region
    // is the handle. Both Pencil and direct touches can begin here.
    private func scrub(travel: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($touching) { _, active, _ in active = true }
            .onChanged { value in
                var cursor = drag ?? PageScrub(index: index, count: count)
                let d = value.translation
                cursor.move(CGPoint(x: d.width, y: d.height), travel: travel, leading: leading)
                if drag != cursor { drag = cursor }
            }
            .onEnded { value in
                guard var cursor = drag, cursor.count == count else { drag = nil; return }
                let d = value.translation
                cursor.move(CGPoint(x: d.width, y: d.height), travel: travel, leading: leading)
                drag = nil
                if cursor.index != index { go(cursor.index) }
            }
    }

    var body: some View {
        if count > 1 {
            GeometryReader { area in
                let height = min(54, max(32, area.size.height * 0.34))
                let travel = max(1, area.size.height - height)
                let cursor = drag ?? PageScrub(index: index, count: count)
                let top = cursor.fraction * travel
                let roomy = area.size.height > 235 && area.size.width > 220
                let half: CGFloat = roomy ? 90 : 24
                let peekInset: CGFloat = roomy ? 109 : 86
                let peekX = leading ? min(area.size.width - 62, peekInset) : max(62, area.size.width - peekInset)
                ZStack(alignment: leading ? .topLeading : .topTrailing) {
                    Capsule().fill(colors.icon.opacity(0.12)).frame(width: 2).padding(leading ? .leading : .trailing, 11)
                        .allowsHitTesting(false)
                    if drag != nil {
                        PagePeek(index: cursor.index, count: count, hint: preview?(cursor.index),
                                 showPicture: roomy, fine: cursor.fine, leading: leading)
                            .fixedSize()
                            .position(x: peekX,
                                      y: max(half,min(area.size.height - half,top + height/2)))
                    }
                    Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(drag == nil ? colors.ink : colors.contrast)
                        .frame(width: drag == nil ? 22 : 28, height: height - 4)
                        .surfaceFinish(radius: 14, selected: drag != nil)
                        .frame(width: 48, height: height, alignment: leading ? .leading : .trailing)
                        .contentShape(Rectangle())
                        .highPriorityGesture(scrub(travel: travel))
                        .offset(y: top)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier(leading ? "rail.left" : "rail.right")
                        .accessibilityLabel("快速翻页").accessibilityValue("第\(cursor.index + 1)页")
                        .accessibilityHint("上下拖动快速浏览，向纸内移动后逐页调整，松手跳转")
                        .accessibilityAdjustableAction {
                            go(PageDestination.safe(index + ($0 == .increment ? 1 : -1), count: count))
                        }
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: leading ? .topLeading : .topTrailing)
            }.padding(.vertical, 10).padding(leading ? .leading : .trailing, 2)
                .onChange(of: count) { _, _ in drag = nil }
                .onChange(of: leading) { _, _ in drag = nil }
                .onChange(of: touching) { _, down in if !down { drag = nil } }
        }
    }
}
