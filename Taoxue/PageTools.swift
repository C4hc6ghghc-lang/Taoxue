import QuickLookThumbnailing
import SwiftUI
import UIKit

private actor CoverCache {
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

struct JumpField: View {
    let index: Int
    let count: Int
    var go: (Int) -> Void
    @FocusState private var focused: Bool
    @State private var text = ""
    private var target: Int? { PageDestination.index(for: text, count: count) }
    var body: some View {
        HStack(spacing: 2) {
            TextField("", text: $text, prompt: Text(String(index + 1)))
                .multilineTextAlignment(.center)
                .focused($focused).keyboardType(.numberPad)
                .frame(width: count > 9999 ? 56 : 43, height: 34)
                .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 9))
                .foregroundStyle(focused && !text.isEmpty && target == nil ? Color.red : Color.primary)
                .accessibilityLabel("输入页码，共\(count)页")
                .onChange(of: focused, initial: true) { _, edit in text = edit ? "" : String(index + 1) }
                .onChange(of: index) { _, value in if !focused { text = String(value + 1) } }
                .onSubmit { submit() }
                .task(id: text) {
                    guard focused, let n = target else { return }
                    do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
                    if focused && index != n { go(n) }
                }
            if focused {
                Button("完成") { submit() }.buttonStyle(.plain).frame(minHeight: 36)
            } else {
                Text("/\(String(count))").foregroundStyle(.secondary)
            }
        }.font(.caption.monospacedDigit().bold()).fixedSize()
    }
    private func submit() {
        if let n = target {
            go(n)
            text = String(n + 1)
        }
        focused = false
    }
}

struct PageRail: View {
    let index: Int
    let count: Int
    var go: (Int) -> Void
    @GestureState private var dragging: CGFloat?
    var body: some View {
        if count > 1 {
            GeometryReader { area in
                let travel = max(1, area.size.height - 52)
                let progress = min(1, max(0, CGFloat(index) / CGFloat(count - 1) + (dragging ?? 0) / travel))
                let n = PageDestination.fromRail(progress, count: count)
                ZStack(alignment: .topTrailing) {
                    Capsule().fill(Color.secondary.opacity(0.16)).frame(width: 3).padding(.trailing, 10)
                        .allowsHitTesting(false)
                    HStack(spacing: 4) {
                        if dragging != nil {
                            Text("\(n + 1) / \(count)").font(.callout.monospacedDigit().bold()).fixedSize()
                                .padding(9).background(.regularMaterial, in: Capsule())
                        }
                        Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 48).background(.regularMaterial, in: Capsule())
                            .overlay(Capsule().stroke(.secondary.opacity(0.3), lineWidth: 0.5))
                            .frame(width: 34, height: 52, alignment: .trailing).contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                                    .updating($dragging) { value, state, _ in state = value.translation.height }
                                    .onEnded { value in
                                        go(
                                            PageDestination.fromRail(
                                                CGFloat(index) / CGFloat(count - 1) + value.translation.height
                                                    / travel, count: count))
                                    }
                            )
                            .accessibilityLabel("快速翻页").accessibilityValue("第\(n+1)页")
                            .accessibilityAdjustableAction {
                                go(PageDestination.safe(index + ($0 == .increment ? 1 : -1), count: count))
                            }
                    }.offset(y: progress * travel)
                }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }.padding(.vertical, 10).padding(.trailing, 2)
        }
    }
}
