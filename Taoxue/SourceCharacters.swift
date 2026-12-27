import CoreGraphics
import Foundation

/// Per-export, bounded font data. Only read font objects via Core Graphics.
/// Keys include the source URL so different files may reuse a subset name.
final class SourceCharacters {
    private var captured: [String: [QuartzFont]] = [:]
    private var seen = Set<String>()
    private var count = 0
    private var overflow = false

    func record(_ page: CGPDFPage?, from file: URL) {
        guard !overflow else { return }
        Self.visit(page) { [self] name, dict in
            guard !overflow, seen.insert(file.lastPathComponent + "|" + name).inserted else { return }
            if seen.count > 4096 || count >= 384 {
                overflow = true
                return
            }
            guard let font = Self.decode(name, dict) else { return }
            captured[font.face, default: []].append(font)
            count += 1
        }
    }

    func finish(_ temp: URL) throws {
        guard !captured.isEmpty, !overflow else { return }
        let fixes = try corrections(temp)
        guard !fixes.isEmpty else { return }
        let data = try Data(contentsOf: temp, options: .alwaysMapped)
        guard let patch = try QuartzTextUpdate.appendix(for: data, corrections: fixes) else { return }
        try Task.checkCancellation()
        let output = try FileHandle(forWritingTo: temp)
        defer { try? output.close() }
        guard try output.seekToEnd() == UInt64(data.count) else { throw Failure.corrupt }
        try output.write(contentsOf: patch)
    }

    private func corrections(_ file: URL) throws -> [String: Data] {
        guard let pdf = CGPDFDocument(file as CFURL), pdf.numberOfPages > 0 else { return [:] }
        var used = Set<String>()
        var fixes = [String: Data]()
        for n in 1...pdf.numberOfPages {
            try Task.checkCancellation()
            Self.visit(pdf.page(at: n)) { [self] name, dict in
                guard used.insert(name).inserted, let inputs = captured[String(name.dropFirst(7))],
                    let font = Self.decode(name, dict)
                else { return }
                let matches = inputs.filter { source in
                    font.values.allSatisfy { source.values[$0.key] == $0.value }
                }
                guard let first = matches.first,
                    matches.dropFirst().allSatisfy({ $0.glyphs == first.glyphs && $0.values == first.values })
                else { return }
                fixes[name] = font.correction(from: first)
            }
            guard used.count <= 4096, fixes.count <= 384 else { return [:] }
        }
        return fixes
    }

    private static func visit(_ page: CGPDFPage?, _ body: @escaping (String, CGPDFDictionaryRef) -> Void) {
        var resources: CGPDFDictionaryRef?
        var fontList: CGPDFDictionaryRef?
        guard let root = page?.dictionary, CGPDFDictionaryGetDictionary(root, "Resources", &resources),
            let resources, CGPDFDictionaryGetDictionary(resources, "Font", &fontList), let fontList,
            CGPDFDictionaryGetCount(fontList) <= 512
        else { return }
        CGPDFDictionaryApplyBlock(
            fontList,
            { _, value, _ in
                var font: CGPDFDictionaryRef?
                var subtype: UnsafePointer<CChar>?
                var label: UnsafePointer<CChar>?
                if CGPDFObjectGetValue(value, .dictionary, &font), let font,
                    CGPDFDictionaryGetName(font, "Subtype", &subtype), let subtype,
                    String(cString: subtype) == "Type1", CGPDFDictionaryGetName(font, "BaseFont", &label),
                    let label
                {
                    let name = String(cString: label)
                    if name.utf8.count <= 180 { body(name, font) }
                }
                return true
            }, nil)
    }

    private static func decode(_ name: String, _ font: CGPDFDictionaryRef) -> QuartzFont? {
        var enc: CGPDFDictionaryRef?
        var differences: CGPDFArrayRef?
        var stream: CGPDFStreamRef?
        guard CGPDFDictionaryGetDictionary(font, "Encoding", &enc), let enc,
            CGPDFDictionaryGetArray(enc, "Differences", &differences), let differences,
            CGPDFArrayGetCount(differences) <= 512, CGPDFDictionaryGetStream(font, "ToUnicode", &stream),
            let stream
        else { return nil }
        var position: CGPDFInteger = -1
        var glyphs = [Int: Int]()
        for i in 0..<CGPDFArrayGetCount(differences) {
            var next: CGPDFInteger = 0
            if CGPDFArrayGetInteger(differences, i, &next) {
                position = next
                continue
            }
            var token: UnsafePointer<CChar>?
            guard (0...255).contains(position), CGPDFArrayGetName(differences, i, &token), let token else {
                return nil
            }
            let string = String(cString: token)
            guard string.hasPrefix("gid"), let gid = Int(string.dropFirst(3)), (0...65535).contains(gid),
                glyphs[Int(position)] == nil
            else { return nil }
            glyphs[Int(position)] = gid
            position += 1
        }
        var format = CGPDFDataFormat.raw
        var length: CGPDFInteger = 0
        guard let header = CGPDFStreamGetDictionary(stream),
            CGPDFDictionaryGetInteger(header, "Length", &length), (1...65536).contains(length),
            let bytes = CGPDFStreamCopyData(stream, &format), format == .raw, CFDataGetLength(bytes) < 65536
        else { return nil }
        return QuartzFont(name: name, glyphs: glyphs, unicode: bytes as Data)
    }
}
