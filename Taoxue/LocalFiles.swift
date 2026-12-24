import Foundation

/// Keep the old index intact until all bytes have arrived. A tiny pending record lets a
/// launch after interruption reconnect a complete file without rescanning its contents.
enum LocalFiles {
    static func stage(
        _ source: URL, title: String? = nil,
        progress: (Int64, Int64) -> Void
    ) throws -> Material {
        let values = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw Failure.format }
        let expected = Int64(values.fileSize ?? 0)
        let ext = source.pathExtension.lowercased()
        var safe = ext.isEmpty || ext.count > 20 ? "bin" : ext
        let uuid = UUID().uuidString
        let staging = Disk.url("incoming-" + uuid + ".part")
        try Data().write(to: staging)
        defer { try? FileManager.default.removeItem(at: staging) }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: staging)
        defer { try? output.close() }
        var count: Int64 = 0
        var last = Date.distantPast
        while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty {
            try Task.checkCancellation()
            if count == 0, chunk.prefix(1024).range(of: Data("%PDF-".utf8)) != nil { safe = "pdf" }
            try output.write(contentsOf: chunk)
            count += Int64(chunk.count)
            if Date().timeIntervalSince(last) > 0.18 {
                progress(count, expected)
                last = Date()
            }
        }
        guard count > 0, expected <= 0 || count == expected else { throw Failure.corrupt }
        try output.synchronize()
        try output.close()
        let name = uuid + "." + safe
        let label = title ?? source.deletingPathExtension().lastPathComponent
        let item = Material(name: label.isEmpty ? "新资料" : label, file: name, byteCount: count, importedAt: Date())
        let receipt = pending(item)
        try JSONEncoder().encode(item).write(to: receipt, options: .atomic)
        do { try FileManager.default.moveItem(at: staging, to: Disk.url(name)) } catch {
            try? FileManager.default.removeItem(at: receipt)
            throw error
        }
        return item
    }
    static func pending(_ file: Material) -> URL {
        Disk.url("incoming-" + file.id.uuidString + ".json")
    }
    static func recover(_ library: inout Library) throws {
        let fm = FileManager.default
        for path in try fm.contentsOfDirectory(atPath: Disk.root.path) where path.hasPrefix("incoming-") {
            let receipt = Disk.url(path)
            if path.hasSuffix(".part") {
                try? fm.removeItem(at: receipt)
                continue
            }
            guard path.hasSuffix(".json"),
                let m = try? JSONDecoder().decode(Material.self, from: Data(contentsOf: receipt)),
                !m.file.contains("/"), pending(m) == receipt
            else { continue }
            if !library.files.contains(where: { $0.id == m.id }), fm.fileExists(atPath: Disk.url(m.file).path) {
                library.files.insert(m, at: 0)
                try Disk.save(library)
            }
            try? fm.removeItem(at: receipt)
        }
    }
    static func human(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
