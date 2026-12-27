import CoreGraphics
import Foundation

/// Per-export, bounded font data. Only read font objects via Core Graphics.
/// Keys include the source URL so different files may reuse a subset name.
final class SourceCharacters {
    private var captured: [String: [QuartzFont]] = [:]
    private var seen = Set<String>()
    private var incomplete: [String: Int] = [:]
    private var count = 0
    private var overflow = false

    func record(_ page: CGPDFPage?, from file: URL) {
        guard !overflow else { return }
        var names = [String: (face: String, index: Int)]()
        Self.visit(page) { [self] resource, name, dict in
            guard !overflow else { return }
            let key = file.lastPathComponent + "|" + name
            if let index = incomplete[key] {
                names[resource] = (String(name.dropFirst(7)), index)
                return
            }
            guard seen.insert(key).inserted else { return }
            if seen.count > 4096 || count >= 384 {
                overflow = true
                return
            }
            guard let font = Self.decode(name, dict) else { return }
            if font.hasGaps {
                let index = captured[font.face]?.count ?? 0
                incomplete[key] = index
                names[resource] = (font.face, index)
            }
            captured[font.face, default: []].append(font)
            count += 1
        }
        if !overflow, let page, !names.isEmpty {
            let evidence = MarkedCharacter.scan(page, resources: Set(names.keys))
            for mark in evidence {
                guard let location = names[mark.resource] else { continue }
                captured[location.face]?[location.index].supplement(code: mark.code, text: mark.text)
            }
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
            Self.visit(pdf.page(at: n)) { [self] _, name, dict in
                guard used.insert(name).inserted, let inputs = captured[String(name.dropFirst(7))],
                    let font = Self.decode(name, dict)
                else { return }
                let matches = inputs.filter { source in
                    font.values.allSatisfy { source.values[$0.key] == $0.value }
                }
                guard let first = matches.first,
                    matches.dropFirst().allSatisfy({
                        $0.glyphs == first.glyphs && $0.values == first.values && $0.actual == first.actual
                    })
                else { return }
                fixes[name] = font.correction(from: first)
            }
            guard used.count <= 4096, fixes.count <= 384 else { return [:] }
        }
        return fixes
    }

    private static func visit(
        _ page: CGPDFPage?, _ body: @escaping (String, String, CGPDFDictionaryRef) -> Void
    ) {
        var resources: CGPDFDictionaryRef?
        var fontList: CGPDFDictionaryRef?
        guard let root = page?.dictionary, CGPDFDictionaryGetDictionary(root, "Resources", &resources),
            let resources, CGPDFDictionaryGetDictionary(resources, "Font", &fontList), let fontList,
            CGPDFDictionaryGetCount(fontList) <= 512
        else { return }
        CGPDFDictionaryApplyBlock(
            fontList,
            { resource, value, _ in
                var font: CGPDFDictionaryRef?
                var subtype: UnsafePointer<CChar>?
                var label: UnsafePointer<CChar>?
                if CGPDFObjectGetValue(value, .dictionary, &font), let font,
                    CGPDFDictionaryGetName(font, "Subtype", &subtype), let subtype,
                    String(cString: subtype) == "Type1", CGPDFDictionaryGetName(font, "BaseFont", &label),
                    let label
                {
                    let name = String(cString: label)
                    if name.utf8.count <= 180 { body(String(cString: resource), name, font) }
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

// CGPDFScanner supplies already decoded operands. Accept only an unambiguous
// /Span containing one UTF-16 code unit and one explicitly selected font with
// one one-byte Tj. Ignore nested spans, arrays, multi-character ligatures,
// alternative captions and conflicting evidence. Never read binary PDF syntax.
private struct MarkedCharacter: Hashable {
    var resource: String
    var code: Int
    var text: UInt16

    private final class State {
        let resources: Set<String>
        var depth = 0
        var selected: String?
        var text: UInt16?
        var mark: MarkedCharacter?
        var found = Set<MarkedCharacter>()
        var saturated = false
        init(_ resources: Set<String>) { self.resources = resources }
        static func get(_ pointer: UnsafeMutableRawPointer?) -> State {
            Unmanaged<State>.fromOpaque(pointer!).takeUnretainedValue()
        }
        func reset() {
            selected = nil
            text = nil
            mark = nil
        }
    }

    static func scan(_ page: CGPDFPage, resources: Set<String>) -> Set<Self> {
        guard let commands = CGPDFOperatorTableCreate() else { return [] }
        defer { CGPDFOperatorTableRelease(commands) }
        CGPDFOperatorTableSetCallback(commands, "BDC") { scanner, info in
            let state = State.get(info)
            state.reset()
            state.depth += 1
            var span: CGPDFDictionaryRef?
            var tag: UnsafePointer<CChar>?
            var value: CGPDFStringRef?
            guard state.depth == 1, !state.saturated, CGPDFScannerPopDictionary(scanner, &span), let span,
                CGPDFScannerPopName(scanner, &tag), let tag, String(cString: tag) == "Span",
                CGPDFDictionaryGetString(span, "ActualText", &value), let value,
                CGPDFStringGetLength(value) == 4, let bytes = CGPDFStringGetBytePtr(value), bytes[0] == 0xFE,
                bytes[1] == 0xFF
            else { return }
            state.text = UInt16(bytes[2]) << 8 | UInt16(bytes[3])
        }
        CGPDFOperatorTableSetCallback(commands, "BMC") { _, info in
            let state = State.get(info)
            state.reset()
            state.depth += 1
        }
        CGPDFOperatorTableSetCallback(commands, "Tf") { scanner, info in
            let state = State.get(info)
            guard state.text != nil else { return }
            var name: UnsafePointer<CChar>?
            var size: CGPDFReal = 0
            guard state.selected == nil, CGPDFScannerPopNumber(scanner, &size),
                CGPDFScannerPopName(scanner, &name), let name
            else {
                state.reset()
                return
            }
            let key = String(cString: name)
            if state.resources.contains(key) { state.selected = key } else { state.reset() }
        }
        CGPDFOperatorTableSetCallback(commands, "Tj") { scanner, info in
            let state = State.get(info)
            var value: CGPDFStringRef?
            guard let text = state.text else { return }
            guard state.mark == nil, let resource = state.selected, CGPDFScannerPopString(scanner, &value),
                let value, CGPDFStringGetLength(value) == 1, let code = CGPDFStringGetBytePtr(value)
            else {
                state.reset()
                return
            }
            state.mark = MarkedCharacter(resource: resource, code: Int(code.pointee), text: text)
        }
        for op in ["TJ", "'", "\"", "Do"] {
            CGPDFOperatorTableSetCallback(commands, op) { _, info in State.get(info).reset() }
        }
        CGPDFOperatorTableSetCallback(commands, "EMC") { _, info in
            let state = State.get(info)
            if state.depth == 1, let mark = state.mark {
                if state.found.count >= 4096 { state.saturated = true } else { state.found.insert(mark) }
            }
            state.reset()
            state.depth -= 1
        }
        let stream = CGPDFContentStreamCreateWithPage(page)
        defer { CGPDFContentStreamRelease(stream) }
        let state = State(resources)
        let scanner = CGPDFScannerCreate(stream, commands, Unmanaged.passUnretained(state).toOpaque())
        defer { CGPDFScannerRelease(scanner) }
        guard CGPDFScannerScan(scanner), state.depth == 0, !state.saturated else { return [] }
        return state.found
    }
}
