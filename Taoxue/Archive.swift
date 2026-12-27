import Foundation

#if canImport(zlib)
    import zlib
#endif

// Header and payloads are length-prefixed. File names from an archive never become write targets.
enum Package {
    private struct Header: Codable {
        let signature: String
        let backup: Bool
        let library: Library
        let sizes: [String: UInt64]
    }
    typealias Report = (Int64, Int64) throws -> Void

    // An empty book still has a header. Bytes include framing so a 100% update
    // can only occur after the last file and the eight-byte checksum.
    private struct Count {
        var done: Int64
        var total: Int64
        init(header: Int, sizes: [String: UInt64]) throws {
            done = 16 + Int64(header)
            total = done + 8
            for size in sizes.values {
                guard size <= UInt64(Int64.max - total) else { throw Failure.corrupt }
                total += Int64(size)
            }
        }
    }

    private static func copy(
        _ source: FileHandle, to sink: FileHandle, size: UInt64, crc: inout CRC32, count: inout Count,
        report: Report
    ) throws {
        var left = size
        while left > 0 {
            try Task.checkCancellation()
            guard let data = try source.read(upToCount: Int(min(left, 1 << 20))), !data.isEmpty else {
                throw Failure.corrupt
            }
            crc.update(data)
            try sink.write(contentsOf: data)
            left -= UInt64(data.count)
            count.done += Int64(data.count)
            try report(count.done, count.total)
        }
    }
    static func write(
        _ input: Library, book: Book? = nil, material: Material? = nil, report: Report = { _, _ in }
    ) throws -> URL {
        try Task.checkCancellation()
        guard book == nil || material == nil else { throw Failure.format }
        var contents = input
        if let book {
            var ids = Set(book.pages.flatMap(\.objects).compactMap(\.reference))
            if let source = book.source { ids.insert(source) }
            var exported = book
            exported.workspace = nil
            exported.scratchID = nil
            contents = Library(books: [exported], files: input.allFiles.filter { ids.contains($0.id) })
        } else if let material {
            contents = Library(files: [material])
        }
        var sizes = [String: UInt64]()
        for name in contents.blobs {
            try Task.checkCancellation()
            let size = try Disk.url(name).resourceValues(forKeys: [.fileSizeKey]).fileSize
            guard let size else { throw Failure.corrupt }
            sizes[name] = UInt64(size)
        }
        let header = Header(
            signature: "TAOXUE-1", backup: book == nil && material == nil, library: contents, sizes: sizes)
        let data = try JSONEncoder().encode(header)
        guard data.count <= 134_217_728 else { throw Failure.format }
        var count = try Count(header: data.count, sizes: sizes)
        try report(0, count.total)
        let label = book?.name ?? material?.name
        let url = try Disk.temp(label.map { String($0.prefix(56)) + ".taoxue" } ?? "涛学备份.taobackup")
        var complete = false
        defer { if !complete { Disk.cleanupTemporary([url]) } }
        try Data(String(format: "%016llu", UInt64(data.count)).utf8).write(to: url)
        let target = try FileHandle(forWritingTo: url)
        defer { try? target.close() }
        try target.seekToEnd()
        var crc = CRC32()
        crc.update(data)
        try target.write(contentsOf: data)
        try report(count.done, count.total)
        for name in sizes.keys.sorted() {
            let input = try FileHandle(forReadingFrom: Disk.url(name))
            defer { try? input.close() }
            try copy(input, to: target, size: sizes[name]!, crc: &crc, count: &count, report: report)
        }
        try target.write(contentsOf: crc.trailer)
        try target.synchronize()
        try target.close()
        try Task.checkCancellation()
        try report(count.total, count.total)
        complete = true
        return url
    }
    static func read(_ url: URL, backup: Bool, report: Report = { _, _ in }) throws -> Library {
        try Task.checkCancellation()
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        guard let prefix = try input.read(upToCount: 16), prefix.count == 16,
            let n = Int(String(decoding: prefix, as: UTF8.self)), (1...134_217_728).contains(n),
            let bytes = try input.read(upToCount: n), bytes.count == n
        else { throw Failure.corrupt }
        let header = try JSONDecoder().decode(Header.self, from: bytes)
        var result = try header.library.validated()
        guard header.signature == "TAOXUE-1", header.backup == backup, Set(header.sizes.keys) == result.blobs,
            backup || result.books.count == 1 || (result.books.isEmpty && result.files.count == 1)
        else { throw Failure.corrupt }
        var count = try Count(header: bytes.count, sizes: header.sizes)
        // Check the framing before expanding any attachment. A cancelled
        // provider download must never displace the current library.
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size != count.total {
            throw Failure.corrupt
        }
        try report(count.done, count.total)
        var crc = CRC32()
        crc.update(bytes)
        var mapping = [String: String]()
        var complete = false
        defer {
            if !complete {
                for name in mapping.values { try? FileManager.default.removeItem(at: Disk.url(name)) }
            }
        }
        for name in header.sizes.keys.sorted() {
            let destination = try Disk.put(Data(), (name as NSString).pathExtension)
            mapping[name] = destination
            let target = try FileHandle(forWritingTo: Disk.url(destination))
            defer { try? target.close() }
            try copy(input, to: target, size: header.sizes[name]!, crc: &crc, count: &count, report: report)
            try target.close()
        }
        guard try input.read(upToCount: 8) == crc.trailer, (try input.read(upToCount: 1) ?? Data()).isEmpty
        else { throw Failure.corrupt }
        var references = [UUID: UUID]()
        let visibleCount = result.files.count
        result.files = result.allFiles
        result.attachments = nil
        for i in result.files.indices {
            var file = result.files[i]
            let id = backup ? file.id : UUID()
            references[file.id] = id
            file.id = id
            file.file = mapping[file.file]!
            file.pdf = file.pdf.flatMap { mapping[$0] }
            result.files[i] = file
        }
        if backup && result.files.count > visibleCount {
            result.attachments = Array(result.files.dropFirst(visibleCount))
            result.files.removeSubrange(visibleCount...)
        }
        for i in result.books.indices {
            try Task.checkCancellation()
            var book = result.books[i]
            if !backup {
                book.id = UUID()
                book.scratchID = nil
                book.workspace = nil
                book.readingPoint = nil
            }
            book.source = book.source.flatMap { references[$0] }
            book.cover = book.cover.flatMap { mapping[$0] }
            for j in book.pages.indices {
                var page = book.pages[j]
                if !backup {
                    page.id = UUID()
                    page.memo?.id = UUID()
                }
                if let ink = page.memo?.ink { page.memo?.ink = mapping[ink] }
                page.ink = page.ink.flatMap { mapping[$0] }
                for k in page.objects.indices {
                    var e = page.objects[k]
                    if e.kind == .photo { e.value = mapping[e.value]! }
                    if let id = e.reference {
                        guard let new = references[id] else { throw Failure.corrupt }
                        e.reference = new
                    }
                    page.objects[k] = e
                }
                book.pages[j] = page
            }
            result.books[i] = book
        }
        try Task.checkCancellation()
        try report(count.total, count.total)
        complete = true
        return result
    }
}

// Accidental corruption detection for both the editable archive and Office ZIP entries.
struct CRC32 {
    #if !canImport(zlib)
        private static let crcTable: [UInt32] = (0..<256).map { i in
            var v = UInt32(i)
            for _ in 0..<8 { v = (v >> 1) ^ ((v & 1) == 0 ? 0 : 0xedb8_8320) }
            return v
        }
    #endif
    private var state = UInt32.max
    mutating func update(_ data: Data) {
        // ZIP, Word and existing TAOXUE-1 backups use the same IEEE CRC-32.
        // iOS has a vectorized implementation. Keep a dependency-free fallback.
        data.withUnsafeBytes { raw in
            let bytes = raw.bindMemory(to: UInt8.self)
            #if canImport(zlib)
                guard var ptr = bytes.baseAddress else { return }
                var remaining = bytes.count
                while remaining > 0 {
                    let length = min(remaining, Int(UInt32.max))
                    state = ~UInt32(truncatingIfNeeded: zlib.crc32(UInt(~state), ptr, UInt32(length)))
                    ptr = ptr.advanced(by: length)
                    remaining -= length
                }
            #else
                for b in bytes { state = (state >> 8) ^ Self.crcTable[Int((state ^ UInt32(b)) & 255)] }
            #endif
        }
    }
    var value: UInt32 { ~state }
    var trailer: Data { Data(String(format: "%08x", value).utf8) }
}
