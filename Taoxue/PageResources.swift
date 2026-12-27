import Foundation
import PDFKit
import UIKit

/// Document ownership never overlaps between worker threads. A view/controller
/// (e.g. the independent PDF reader) always has its own separate PDFDocument.
final class PageResources: @unchecked Sendable {
    static let shared = PageResources()
    private struct OpenSource {
        let url: URL
        let pdf: PDFDocument
        var reads = 0
    }
    private let lock = NSLock()
    private var free = [OpenSource]()
    private var generation = 0
    private let bitmaps = NSCache<NSString, UIImage>()
    private var observers = [NSObjectProtocol]()

    private init() {
        bitmaps.totalCostLimit = 32 * 1024 * 1024
        bitmaps.countLimit = 24
        for event in [
            UIApplication.didReceiveMemoryWarningNotification, UIApplication.didEnterBackgroundNotification,
            Performance.changed, ProcessInfo.thermalStateDidChangeNotification,
            .NSProcessInfoPowerStateDidChange,
        ] {
            observers.append(
                NotificationCenter.default.addObserver(forName: event, object: nil, queue: nil) {
                    [weak self] _ in self?.purge()
                })
        }
    }

    func purge() {
        lock.lock()
        generation &+= 1
        free.removeAll()
        bitmaps.removeAllObjects()
        lock.unlock()
    }

    // Immutable asset names are assigned by Disk.put / LocalFiles. Replacing a
    // book or restoring a backup necessarily gets a new name, even for the same UUID.
    @discardableResult func withPage<T>(at url: URL, index: Int, _ read: (PDFPage) -> T) -> T? {
        guard index >= 0 else { return nil }
        lock.lock()
        let start = generation
        var cached: OpenSource?
        if let i = free.lastIndex(where: { $0.url == url }) { cached = free.remove(at: i) }
        lock.unlock()
        guard var source = cached ?? PDFDocument(url: url).map({ OpenSource(url: url, pdf: $0) }),
            !source.pdf.isLocked, index < source.pdf.pageCount, let page = source.pdf.page(at: index)
        else { return nil }
        let output = read(page)
        // Periodically release the PDFKit page/font caches in long sessions.
        source.reads += 1
        if source.reads < 48 {
            let limit = Performance.constrained ? 1 : 2
            lock.lock()
            if start == generation {
                if free.count >= limit { free.removeFirst(free.count - limit + 1) }
                free.append(source)
            }
            lock.unlock()
        }
        return output
    }

    func key(_ element: Element, url: URL, limit: Int) -> NSString {
        // Include the rendering method and aspect ratio. A preview cropped for
        // a pinned page is different from a book cover or an unlocked picture.
        let variant =
            element.locked == true && element.angle == 0 ? "\(element.width)x\(element.height)" : "cover"
        return "\(url.path)|\(element.page)|\(variant)|\(limit)" as NSString
    }

    func cached(_ key: NSString) -> UIImage? { bitmaps.object(forKey: key) }

    func preview(_ item: Element, url: URL, limit: Int) -> UIImage? {
        let id = key(item, url: url, limit: limit)
        if let image = cached(id) { return image }
        lock.lock()
        let start = generation
        lock.unlock()
        guard
            let image: UIImage = withPage(
                at: url, index: item.page,
                { page in
                    if item.locked == true && item.angle == 0 {
                        return PagePreview.pdfImage(
                            item, page, area: item.rect,
                            density: CGFloat(limit) / max(1, item.width, item.height))
                    }
                    return page.thumbnail(of: CGSize(width: limit, height: limit), for: .cropBox)
                })
        else { return nil }
        if let pixels = image.cgImage {
            let size = pixels.bytesPerRow * pixels.height
            let constrained = Performance.constrained
            lock.lock()
            if start == generation && (!constrained || size <= 2 * 1024 * 1024) {
                bitmaps.setObject(image, forKey: id, cost: size)
            }
            lock.unlock()
        }
        return image
    }
}
