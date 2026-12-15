import Foundation
#if canImport(CoreGraphics)
    import CoreGraphics
#endif

/// Geometry-only adjustments for a recent burst of writing. All coordinates are in paper space.
enum Handwriting {
    struct Adjustment {
        let center: CGPoint
        let scale: CGFloat
        let offset: CGFloat
    }
    private struct Cluster {
        var rect: CGRect
        var indices: [Int]
    }
    private static func median(_ values: [CGFloat]) -> CGFloat {
        let sorted = values.sorted()
        return (sorted[sorted.count / 2] + sorted[(sorted.count - 1) / 2]) / 2
    }

    /// Limit each correction. Do not pull separate lines, punctuation or large diagrams together.
    static func align(_ bounds: [CGRect], paper: CGSize) -> [Int: Adjustment] {
        guard bounds.count >= 2 && bounds.count <= 128 else { return [:] }
        let maxHeight = min(155, paper.height * 0.25)
        var words: [Cluster] = []
        for (i, rect) in bounds.enumerated() {
            guard !rect.isNull, !rect.isEmpty, rect.maxX.isFinite, rect.maxY.isFinite,
                rect.height < maxHeight, rect.width < maxHeight * 1.6,
                rect.width < max(35, rect.height * 8)
            else { continue }
            if let last = words.last {
                let expanded = last.rect.insetBy(dx: -1.7, dy: -max(5, last.rect.height * 0.4))
                let union = rect.union(last.rect)
                if expanded.intersects(rect) && union.width < max(25, union.height * 1.9)
                    && union.height < maxHeight
                {
                    words[words.count - 1].indices.append(i)
                    words[words.count - 1].rect = union
                    continue
                }
            }
            words.append(Cluster(rect: rect, indices: [i]))
        }
        var result: [Int: Adjustment] = [:]
        var row: [Cluster] = []
        func correctLine() {
            guard row.count >= 2 else { return }
            let height = median(row.map { $0.rect.height })
            let baseline = median(row.map { $0.rect.maxY })
            for word in row {
                let r = word.rect
                guard (0.68...1.4).contains(r.height / height), abs(r.maxY - baseline) < height * 0.43 else {
                    continue
                }
                let scale = min(1.07, max(0.93, 1 + (height / r.height - 1) * 0.42))
                let dy = max(-0.14 * height, min(0.14 * height, (baseline - r.maxY) * 0.64))
                let offset = dy - (scale - 1) * r.height / 2
                guard abs(offset) > 0.08 || abs(scale - 1) > 0.008 else { continue }
                let new = CGRect(
                    x: r.midX - r.width * scale / 2, y: r.midY + offset - r.height * scale / 2,
                    width: r.width * scale, height: r.height * scale)
                guard CGRect(origin: .zero, size: paper).contains(new) else { continue }
                let adjust = Adjustment(center: CGPoint(x: r.midX, y: r.midY), scale: scale, offset: offset)
                for index in word.indices { result[index] = adjust }
            }
        }
        for word in words {
            let r = word.rect
            guard r.height > 7, r.width > 3, r.width < r.height * 2.3 else { continue }
            if let previous = row.last?.rect {
                let gap = r.minX - previous.maxX
                if gap < -1 || gap > previous.height * 1.35
                    || abs(r.midY - previous.midY) > max(r.height, previous.height) * 0.48
                {
                    correctLine()
                    row.removeAll(keepingCapacity: true)
                }
            }
            row.append(word)
        }
        correctLine()
        return result
    }

    /// Keep corners, endpoints, deliberate long segments and stroke direction intact.
    static func smooth(_ left: CGPoint, _ p: CGPoint, _ right: CGPoint) -> CGPoint {
        let a = CGPoint(x: p.x - left.x, y: p.y - left.y)
        let b = CGPoint(x: right.x - p.x, y: right.y - p.y)
        let u = hypot(a.x, a.y)
        let v = hypot(b.x, b.y)
        guard min(u, v) > 0.04, max(u, v) < 13, a.x * b.x + a.y * b.y > 0.38 * u * v else { return p }
        let x = (b.x * u - a.x * v) / (u + v)
        let y = (b.y * u - a.y * v) / (u + v)
        let d = hypot(x, y)
        guard d > 0.045 else { return p }
        let weight = min(0.32, 0.48 / d)
        return CGPoint(x: p.x + weight * x, y: p.y + weight * y)
    }
}

#if canImport(PencilKit) && !CORE_TEST
    import PencilKit
    import UIKit

    extension Handwriting {
        static func refine(_ drawing: PKDrawing, from start: Int, paper: CGSize) -> PKDrawing? {
            var strokes = drawing.strokes
            guard start >= 0, start < strokes.count, strokes.count - start <= 128 else { return nil }
            let recent = strokes[start...]
            guard recent.reduce(0, { $0 + $1.path.count }) <= 16000 else { return nil }
            let bounds = recent.map(\.renderBounds)
            let adjustments = align(bounds, paper: paper)
            var changed = false
            for index in start..<strokes.count {
                var stroke = strokes[index]
                let bounds = stroke.renderBounds
                let path = stroke.path
                if path.count >= 5 && path.count <= 1000 && max(bounds.height, bounds.width) < 155
                    && bounds.width < max(28, bounds.height * 8)
                {
                    var points = Array(path)
                    var moved = false
                    for j in 1..<(points.count - 1) {
                        let original = path[j]
                        let loc = smooth(path[j - 1].location, original.location, path[j + 1].location)
                        guard loc != original.location else { continue }
                        moved = true
                        points[j] = PKStrokePoint(
                            location: loc, timeOffset: original.timeOffset, size: original.size,
                            opacity: original.opacity, force: original.force, azimuth: original.azimuth,
                            altitude: original.altitude)
                    }
                    if moved {
                        stroke.path = PKStrokePath(controlPoints: points, creationDate: path.creationDate)
                        changed = true
                    }
                }
                if let a = adjustments[index - start] {
                    let m = CGAffineTransform(translationX: a.center.x, y: a.center.y + a.offset)
                        .scaledBy(x: a.scale, y: a.scale).translatedBy(x: -a.center.x, y: -a.center.y)
                    stroke.transform = stroke.transform.concatenating(m)
                    changed = true
                }
                strokes[index] = stroke
            }
            return changed ? PKDrawing(strokes: strokes) : nil
        }
    }
#endif
