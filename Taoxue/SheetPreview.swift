import PencilKit
import SwiftUI
import UIKit

/// Preview jobs are serial, cancellable at layer boundaries and bounded by the
/// displayed size. They never export a page or write thumbnails to disk.
private actor SheetPainter {
    static let shared = SheetPainter()

    func paint(_ sheet: Leaf, materials: [Material], pixels: Int) -> UIImage? {
        guard !Task.isCancelled else { return nil }
        return autoreleasepool {
            let p = sheet.paper
            let limit = Performance.constrained ? min(256, pixels) : pixels
            let scale = CGFloat(limit) / max(1, p.width, p.height)
            let size = CGSize(width: max(1, round(p.width * scale)), height: max(1, round(p.height * scale)))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            format.preferredRange = .standard
            let result = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let c = context.cgContext
                c.scaleBy(x: size.width / p.width, y: size.height / p.height)
                Render.paper(p, c)
                for item in sheet.objects {
                    guard !Task.isCancelled else { return }
                    switch item.kind {
                    case .photo, .page:
                        let source =
                            item.kind == .photo
                            ? item.value : materials.first(where: { $0.id == item.reference })?.preview
                        guard let source,
                            let image = PagePreview.preview(item, url: Disk.url(source), limit: limit)
                        else { continue }
                        Render.object(item, materials, c, cached: image)
                    case .link, .text: Render.object(item, materials, c)
                    }
                }
                if !Task.isCancelled, let name = sheet.ink,
                    let bytes = try? Data(contentsOf: Disk.url(name), options: .mappedIfSafe),
                    let drawing = try? PKDrawing(data: bytes), !drawing.strokes.isEmpty
                {
                    let rect = CGRect(origin: .zero, size: p.size)
                    drawing.image(from: rect, scale: scale).draw(in: rect)
                }
            }
            return Task.isCancelled ? nil : result
        }
    }
}

struct SheetPreview: View {
    let sheet: Leaf
    var height: CGFloat
    var pageRatio: CGFloat? = nil
    @EnvironmentObject private var store: Store
    @State private var page: UIImage?
    @State private var rendered: Leaf?

    var body: some View {
        let natural = sheet.paper.width / max(1, sheet.paper.height)
        let ratio: CGFloat = pageRatio ?? CGFloat(natural.clamped(0.60...1.05))
        let card = RoundedRectangle(cornerRadius: height < 65 ? 3 : 5, style: .continuous)
        ZStack {
            card.fill(Color(uiColor: UIColor(rgb: sheet.paper.base)))
            if let page, rendered?.id == sheet.id {
                Image(uiImage: page).resizable().scaledToFit()
            } else {
                Image(systemName: "doc.text").foregroundStyle(.gray.opacity(0.45))
            }
        }.frame(width: round(height * ratio), height: height).clipShape(card).overlay(
            card.stroke(.black.opacity(0.12), lineWidth: 0.6)
        ).shadow(color: .black.opacity(0.11), radius: height * 0.05, y: height * 0.03).accessibilityHidden(
            true
        ).task(id: sheet) {
            guard sheet != rendered else { return }
            // Fast flicks past a long page catalogue should not open a PDF per row.
            do { try await Task.sleep(for: .milliseconds(height > 70 ? 50 : 125)) } catch { return }
            let ids = Set(sheet.objects.compactMap(\.reference))
            let materials = ids.isEmpty ? [] : store.library.allFiles.filter { ids.contains($0.id) }
            let result = await SheetPainter.shared.paint(
                sheet, materials: materials, pixels: height > 70 ? 410 : 144)
            guard !Task.isCancelled, let result else { return }
            page = result
            rendered = sheet
        }
    }
}

struct PageProgress: View {
    @Environment(\.palette) private var colors
    let index: Int
    let count: Int
    var body: some View {
        GeometryReader { box in
            let progress = min(1, CGFloat(max(0, index + 1)) / CGFloat(max(1, count)))
            ZStack(alignment: .leading) {
                Capsule().fill(colors.accent.opacity(0.13))
                Capsule().fill(colors.accent).frame(
                    width: min(box.size.width, max(4, box.size.width * progress)))
            }
        }.frame(height: 3).accessibilityHidden(true)
    }
}
