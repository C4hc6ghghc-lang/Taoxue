import Foundation

// library.json remains a complete Library readable by 1.x. Only local storage
// knows this extra key. Portable .taoxue and .taobackup files keep their format.
struct ShelfImage: Codable {
    private enum Key: String, CodingKey { case checkpointID }
    let value: Library
    let id: UUID?
    var changesURL: URL? { id.map { Disk.url("pages-\($0.uuidString).json") } }
    init(_ value: Library) {
        self.value = value
        id = UUID()
    }
    init(from decoder: Decoder) throws {
        value = try Library(from: decoder)
        id = try decoder.container(keyedBy: Key.self).decodeIfPresent(UUID.self, forKey: .checkpointID)
    }
    func encode(to encoder: Encoder) throws {
        try value.encode(to: encoder)
        var container = encoder.container(keyedBy: Key.self)
        try container.encodeIfPresent(id, forKey: .checkpointID)
    }
}

// One replaceable, cumulative set of changes, never a chain of transactions.
// Both files are published by atomic rename. A full save gets a new identity, so
// a power loss before the previous changes file is removed cannot replay it.
struct ShelfBase {
    let id: UUID
    let url: URL
    let value: Library
    let protected: Set<String>

    init?(_ image: ShelfImage) {
        guard let id = image.id, let url = image.changesURL,
            image.value.books.reduce(0, { $0 + $1.pages.count }) >= 64
        else { return nil }
        self.id = id
        self.url = url
        value = image.value
        protected = image.value.blobs
    }
}

struct PageChanges: Codable {
    private struct Entry: Codable {
        let book: Int
        let index: Int
        let leaf: Leaf
    }
    private let parent: UUID
    private let header: Library
    private let edits: [Entry]
    private let unchangedHistory: Bool

    // If a page or a book is inserted, moved or deleted, publish another full
    // index instead. Array equality alone cannot detect a changed page's index.
    init?(_ value: Library, from base: ShelfBase) {
        let original = base.value
        guard value.version == original.version, value.books.count == original.books.count else { return nil }
        var compact = value
        var entries: [Entry] = []
        for i in value.books.indices {
            let a = original.books[i]
            let b = value.books[i]
            guard a.id == b.id, a.pages.count == b.pages.count else { return nil }
            compact.books[i].pages = []
            let unchanged = a.pages.withUnsafeBufferPointer { x in
                b.pages.withUnsafeBufferPointer { y in x.baseAddress == y.baseAddress }
            }
            if unchanged { continue }
            for j in a.pages.indices where a.pages[j] != b.pages[j] {
                guard entries.count < 64, a.pages[j].id == b.pages[j].id else { return nil }
                entries.append(Entry(book: i, index: j, leaf: b.pages[j]))
            }
        }
        unchangedHistory = original.journal.history == value.journal.history
        if unchangedHistory { compact.journal.history = [] }
        parent = base.id
        header = compact
        edits = entries
    }

    func applying(to base: ShelfBase) throws -> Library {
        guard base.id == parent, header.version == base.value.version,
            header.books.count == base.value.books.count, edits.count <= 64
        else { throw Failure.corrupt }
        var merged = header
        if unchangedHistory { merged.journal.history = base.value.journal.history }
        for i in merged.books.indices {
            let original = base.value.books[i]
            guard merged.books[i].id == original.id, merged.books[i].pages.isEmpty else {
                throw Failure.corrupt
            }
            merged.books[i].pages = original.pages
        }
        var seen = Set<UUID>()
        for e in edits {
            guard merged.books.indices.contains(e.book), merged.books[e.book].pages.indices.contains(e.index),
                merged.books[e.book].pages[e.index].id == e.leaf.id, seen.insert(e.leaf.id).inserted
            else { throw Failure.corrupt }
            merged.books[e.book].pages[e.index] = e.leaf
        }
        return merged
    }
}

struct ShelfOpen {
    var value: Library
    var base: ShelfBase?

    // All launch I/O, including interrupted imports and stale-file cleanup,
    // finishes before the first editor can open or receive external files.
    static func recover() throws -> ShelfOpen {
        var shelf = try Disk.open()
        let before = shelf.value.files.count
        try LocalFiles.recover(&shelf.value)
        if shelf.value.files.count != before { shelf = try Disk.open() }
        let live = shelf.value.blobs.union(shelf.base?.protected ?? [])
        for file in try FileManager.default.contentsOfDirectory(atPath: Disk.root.path) {
            let oldInk =
                file.hasSuffix(".ink") && UUID(uuidString: String(file.dropLast(4))) != nil
                && !live.contains(file)
            let aborted = file.hasPrefix("checkpoint-") && file.hasSuffix(".part")
            let oldChanges =
                file.hasPrefix("pages-") && file.hasSuffix(".json")
                && UUID(uuidString: String(file.dropFirst(6).dropLast(5))) != nil
                && file != shelf.base?.url.lastPathComponent
            if oldInk || aborted || oldChanges { try? FileManager.default.removeItem(at: Disk.url(file)) }
        }
        return shelf
    }
}
