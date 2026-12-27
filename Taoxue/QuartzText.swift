import Foundation

// When Quartz redraws only some pages, it can renumber a Type 1 subset
// but copy its original ToUnicode table unchanged. The glyphs still print
// correctly. Selecting a Chinese sentence then returns different words.
// Only reconcile a known source table, matching its original, named glyphs.
struct QuartzFont {
    let name: String
    let glyphs: [Int: Int]
    let values: [Int: String]
    // Quartz can omit punctuation from the map and store it in /ActualText
    // around the single glyph on the original page. Keep that evidence apart
    // from the copied code map used to identify the source font.
    private(set) var actual = [Int: String]()
    private var ambiguous = Set<Int>()
    var hasGaps: Bool { glyphs.keys.contains { values[$0] == nil } }
    mutating func supplement(code: Int, text: UInt16) {
        guard values[code] == nil, glyphs[code] != nil, !ambiguous.contains(code), text >= 0x20,
            !(0xD800...0xDFFF).contains(text), text < 0xFFFD
        else { return }
        let value = String(format: "%04X", Int(text))
        if let known = actual[code], known != value {
            actual[code] = nil
            ambiguous.insert(code)
        } else {
            actual[code] = value
        }
    }
    var face: String { String(name.dropFirst(7)) }

    init?(name: String, glyphs: [Int: Int], unicode: Data) {
        guard (8...180).contains(name.utf8.count), name.utf8.prefix(6).allSatisfy({ (65...90).contains($0) }),
            name.utf8.dropFirst(6).first == 43, !glyphs.isEmpty, glyphs.count <= 256, unicode.count < 65536,
            let table = String(data: unicode, encoding: .ascii), table.contains("/CMapType 2 def")
        else { return nil }
        var values = [Int: String]()
        var mode = 0
        for line in table.split(whereSeparator: \.isNewline) {
            if line.hasSuffix("beginbfrange") {
                mode = 3
                continue
            }
            if line.hasSuffix("beginbfchar") {
                mode = 2
                continue
            }
            if line.hasPrefix("endbf") {
                mode = 0
                continue
            }
            guard mode > 0 else { continue }
            // Only the simple, single-code mappings emitted by Quartz.
            let fields = line.split { $0 == "<" || $0 == ">" || $0.isWhitespace }
            guard fields.count == mode, fields[0].count == 2, let index = Int(fields[0], radix: 16),
                (0...255).contains(index), mode == 2 || fields[1] == fields[0], let hex = fields.last,
                (4...16).contains(hex.count), hex.count % 4 == 0, hex.allSatisfy(\.isHexDigit),
                values[index] == nil
            else { return nil }
            values[index] = hex.uppercased()
        }
        guard !values.isEmpty, mode == 0 else { return nil }
        self.name = name
        self.glyphs = glyphs
        self.values = values
    }

    // A patch is allowed only if the *existing* code map belongs to the same
    // source and every glyph resolves unambiguously. New text is left alone.
    func correction(from source: QuartzFont) -> Data? {
        guard face == source.face, glyphs != source.glyphs || !source.actual.isEmpty,
            values.allSatisfy({ source.values[$0.key] == $0.value })
        else { return nil }
        var original = [Int: String]()
        var seen = Set<Int>()
        for (code, gid) in source.glyphs {
            guard seen.insert(gid).inserted else { return nil }
            original[gid] = source.values[code] ?? source.actual[code]
        }
        var codes = [Int: String]()
        for (index, gid) in glyphs {
            guard (0...255).contains(index), let utf = original[gid] else { return nil }
            codes[index] = utf
        }
        guard codes.contains(where: { values[$0.key] != $0.value }) else { return nil }
        return Self.cmap(codes)
    }

    static func cmap(_ codes: [Int: String]) -> Data {
        var text = """
            /CIDInit /ProcSet findresource begin
            12 dict begin
            begincmap
            /CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def
            /CMapName /Adobe-Identity-UCS def
            /CMapType 2 def
            1 begincodespacerange
            <00><FF>
            endcodespacerange

            """
        let keys = codes.keys.sorted()
        for start in stride(from: 0, to: keys.count, by: 100) {
            let chunk = keys[start..<min(keys.count, start + 100)]
            text += "\(chunk.count) beginbfchar\n"
            for code in chunk {
                if let value = codes[code] { text += String(format: "<%02X>", code) + "<\(value)>\n" }
            }
            text += "endbfchar\n"
        }
        text += "endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n"
        return Data(text.utf8)
    }
}

// Add only replacement ToUnicode streams to the brand-new, local *output*.
// Recognize the writer's exact classic xref layout. If Quartz ever changes it,
// leave the file alone. No PDF source bytes or unselected pages are appended.
enum QuartzTextUpdate {
    static func appendix(for file: Data, corrections: [String: Data]) throws -> Data? {
        guard !corrections.isEmpty, file.count > 100,
            let marker = file.suffix(2048).range(of: Data("\nstartxref\n".utf8), options: .backwards),
            let trailer = file[max(0, marker.lowerBound - 768)..<marker.lowerBound].range(
                of: Data("trailer\n".utf8), options: .backwards),
            let metadata = String(data: file[trailer.upperBound..<marker.lowerBound], encoding: .ascii),
            metadata.hasPrefix("<< /Size "), metadata.hasSuffix(" >>"), metadata.contains(" /Root "),
            !metadata.contains("/Prev"), !metadata.contains("/Encrypt"),
            let xref = Int(
                String(
                    decoding: file[marker.upperBound...].prefix(while: { (48...57).contains($0) }),
                    as: UTF8.self)), xref > 0, xref < trailer.lowerBound,
            let prefix = String(data: file[xref..<trailer.lowerBound].prefix(36), encoding: .ascii),
            prefix.hasPrefix("xref\n0 "), let line = prefix.split(separator: "\n").dropFirst().first,
            let count = Int(line.dropFirst(2)), (1...250000).contains(count),
            metadata.hasPrefix("<< /Size \(count) ")
        else { return nil }
        let start = trailer.lowerBound - count * 20
        guard start == xref + "xref\n0 \(count)\n".utf8.count else { return nil }
        func offset(_ id: Int) -> Int? {
            guard (1..<count).contains(id) else { return nil }
            let record = start + 20 * id
            var position = 0
            for b in file[record..<(record + 10)] {
                guard (48...57).contains(b) else { return nil }
                position = 10 * position + Int(b - 48)
            }
            return position > 0 && position < xref ? position : nil
        }
        var replacements = [Int: Data]()
        let header = Data(" 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /".utf8)
        let endObject = Data("\nendobj".utf8)
        for id in 1..<count {
            if id % 1024 == 0 { try Task.checkCancellation() }
            guard let position = offset(id), let space = file[position..<xref].prefix(10).firstIndex(of: 32),
                file[space..<xref].starts(with: header)
            else { continue }
            let from = space + header.count
            guard let end = file[from..<min(xref, from + 16384)].range(of: endObject),
                let font = String(data: file[from..<end.lowerBound], encoding: .ascii)
            else { continue }
            let tokens = font.split(whereSeparator: \.isWhitespace)
            guard let name = tokens.first, let body = corrections[String(name)],
                let at = tokens.firstIndex(of: "/ToUnicode"), at + 3 < tokens.count,
                let ref = Int(tokens[at + 1]), tokens[at + 2] == "0", tokens[at + 3] == "R",
                let p = offset(ref), file[p..<xref].starts(with: Data("\(ref) 0 obj\n<< /Length ".utf8)),
                replacements[ref] == nil
            else { continue }
            replacements[ref] = body
        }
        guard replacements.count == corrections.count else { return nil }
        var patch = Data()
        var table = "xref\n"
        for id in replacements.keys.sorted() {
            guard let stream = replacements[id], file.count + patch.count < 10_000_000_000 else { return nil }
            table += "\(id) 1\n" + String(format: "%010lld 00000 n \n", Int64(file.count + patch.count))
            patch.append(Data("\(id) 0 obj\n<< /Length \(stream.count) >>\nstream\n".utf8))
            patch.append(stream)
            patch.append(Data("\nendstream\nendobj\n".utf8))
        }
        let newXref = file.count + patch.count
        table += "trailer\n" + metadata.dropLast(2) + "/Prev \(xref) >>\nstartxref\n\(newXref)\n%%EOF\n"
        patch.append(Data(table.utf8))
        return patch
    }
}
