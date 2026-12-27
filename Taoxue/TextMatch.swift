import Foundation

struct TextExcerpt: Equatable {
    let before: String
    let word: String
    let after: String

    // A PDF text layer often puts a line break or an extra space between
    // Chinese characters. Keep a bounded excerpt and its original spelling.
    init?(text: String, term: String) {
        let wanted = Self.join(term)
        guard !wanted.isEmpty else { return nil }
        let folded = Self.join(text)
        guard let range = folded.range(of: wanted, options: [.caseInsensitive, .widthInsensitive]) else {
            return nil
        }
        let prefix = folded[..<range.lowerBound]
        let suffix = folded[range.upperBound...]
        let lead = prefix.suffix(18)
        let tail = suffix.prefix(32)
        before = (lead.startIndex == folded.startIndex ? "" : "…") + String(lead)
        word = String(folded[range].prefix(64))
        after = String(tail) + (tail.endIndex == folded.endIndex ? "" : "…")
    }
    static func join(_ value: String) -> String {
        // Keep spaces between Latin words, join CJK rows split by extraction.
        var s = ""
        var space = false
        var cjk = false
        for ch in value {
            if ch.isWhitespace {
                space = !s.isEmpty
                continue
            }
            let next =
                ch.unicodeScalars.first.map {
                    (0x3400...0x9FFF).contains($0.value) || (0xF900...0xFAFF).contains($0.value)
                        || (0x20000...0x323AF).contains($0.value)
                } ?? false
            if space, !(cjk || next) { s.append(" ") }
            s.append(ch)
            space = false
            cjk = next
        }
        return s
    }
}

// The same source page can appear more than once in a notebook. A new blank
// sheet or a manually pasted illustration must not displace a search result.
struct TextLocation: Identifiable, Equatable {
    let source: Int
    let target: PageAddress?
    var id: Int { target?.index ?? source }

    static func locations(in book: Book) -> [Self] {
        guard let source = book.source else { return [] }
        return book.pages.indices.compactMap { i in
            guard
                let item = book.pages[i].objects.first(where: {
                    $0.kind == .page && $0.reference == source && $0.locked == true
                })
            else { return nil }
            return Self(source: item.page, target: PageAddress(book, at: i))
        }
    }
}
