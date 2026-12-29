import SwiftUI

extension Material {
    var hasPages: Bool { preview.lowercased().hasSuffix(".pdf") }
    var fileDetails: String {
        [
            Disk.url(file).pathExtension.uppercased(), pageCount.map { "\($0) 页" },
            byteCount.map { LocalFiles.human($0) },
        ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct MaterialCard: View {
    @Environment(\.palette) private var colors
    let file: Material
    let progress: Book?
    var selected: Bool
    var blocked: Bool
    var read: () -> Void
    var write: () -> Void
    var organize: () -> Void

    var body: some View {
        VStack(spacing: 5) {
            Button(action: file.hasPages ? write : read) {
                VStack(alignment: .leading, spacing: 7) {
                    ZStack {
                        ShelfVolume(file: file, marked: progress != nil).scaleEffect(selected ? 1.04 : 1)
                            .offset(y: selected ? -3 : 0)
                        if file.warning != nil {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.orange)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                                .padding(9)
                        }
                    }.frame(height: 158)
                    Text(file.name).font(.subheadline.weight(.semibold)).lineLimit(2, reservesSpace: true)
                        .truncationMode(.middle).foregroundStyle(colors.ink)
                    Text(file.fileDetails).font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(
                        0.76
                    ).foregroundStyle(colors.ink.opacity(0.63))
                    if let progress {
                        PageProgress(index: progress.current, count: progress.pages.count)
                    } else if let read = file.readingIndex, let total = file.pageCount, total > 0 {
                        PageProgress(index: read, count: total)
                    } else {
                        Color.clear.frame(height: 3)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
            }.buttonStyle(ShelfPress()).disabled(blocked && file.hasPages)
                .accessibilityIdentifier("material.cover").accessibilityLabel("打开《\(file.name)》，\(file.fileDetails)")
                .contextMenu {
                    Button("阅读原件", systemImage: "doc.text", action: read)
                    Button("整理", systemImage: "ellipsis", action: organize)
                }
            HStack(spacing: 0) {
                Button(action: file.hasPages ? write : read) {
                    HStack(spacing: 5) {
                        Text(file.hasPages ? "学习" : "打开").fontWeight(.medium)
                        if let progress {
                            Text("第 \(progress.current + 1) 页").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }.lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }.font(.subheadline).disabled(blocked && file.hasPages)
                    .accessibilityIdentifier(progress == nil ? "material.annotate" : "material.resume")
                Button(action: organize) {
                    Image(systemName: selected ? "xmark" : "ellipsis")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.accessibilityIdentifier(selected ? "material.fold" : "material.organize")
                    .accessibilityLabel((selected ? "收起" : "整理") + "《" + file.name + "》")
            }.buttonStyle(ShelfPress())
        }.padding(.horizontal, 6)
    }
}

/// Keep the command strip next to its selected row without forcing commands
/// into the narrow width of an individual cover.
struct MaterialRow: Identifiable {
    var items: [Material]
    var id: UUID { items[0].id }
    static func split(_ entries: [Material], columns: Int) -> [Self] {
        stride(from: 0, to: entries.count, by: columns).map { start in
            MaterialRow(items: Array(entries[start..<min(start + columns, entries.count)]))
        }
    }
}

private struct ShelfVolume: View {
    let file: Material
    let marked: Bool
    @Environment(\.palette) private var colors
    var body: some View {
        let edge = RoundedRectangle(cornerRadius: 4, style: .continuous)
        ZStack(alignment: .topTrailing) {
            edge.fill(.white).frame(width: 93, height: 126).overlay {
                edge.strokeBorder(colors.ink.opacity(0.09), lineWidth: 0.6)
            }.offset(x: 3, y: 3)
            FileCover(file: file, height: 126).overlay(alignment: .leading) {
                LinearGradient(
                    colors: [.black.opacity(0.12), .white.opacity(0.30), .black.opacity(0.06), .clear],
                    startPoint: .leading, endPoint: .trailing
                ).frame(width: 6)
            }.clipShape(edge)
            if marked {
                Image(systemName: "bookmark.fill").font(.system(size: 17)).foregroundStyle(colors.accent)
                    .shadow(color: .black.opacity(0.15), radius: 1, y: 1).offset(x: -9, y: -3)
            }
        }.shadow(color: colors.ink.opacity(0.15), radius: 6, x: 1, y: 5).accessibilityHidden(true)
    }
}
