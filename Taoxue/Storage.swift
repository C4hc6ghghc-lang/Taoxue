import Foundation

enum Failure: String, LocalizedError {
    case corrupt = "文件不完整或版本不兼容，未覆盖原数据。"
    case format = "无法读取此文件，请检查格式与密码，或先转成 PDF。"
    case dates = "结束时间须晚于开始时间，不能与其他专注时段重叠或超过现在。"
    var errorDescription: String? { rawValue }
}

struct Disk {
    #if CORE_TEST
        static let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    #else
        static let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Taoxue")
    #endif
    static var index: URL { root.appendingPathComponent("library.json") }
    static func url(_ file: String) -> URL { root.appendingPathComponent(file) }
    static func temp(_ name: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(name.replacingOccurrences(of: "/", with: "-"))
    }
    static func open() throws -> ShelfOpen {
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        guard fm.fileExists(atPath: index.path) else { return ShelfOpen(value: Library()) }
        let decoder = JSONDecoder()
        let image = try decoder.decode(ShelfImage.self, from: Data(contentsOf: index, options: .mappedIfSafe))
        let base = ShelfBase(image)
        var value = image.value
        if let base, fm.fileExists(atPath: base.url.path) {
            let changes = try decoder.decode(PageChanges.self, from: Data(contentsOf: base.url))
            value = try changes.applying(to: base)
        }
        return ShelfOpen(value: try value.validated(), base: base)
    }
    static func load() throws -> Library { try open().value }
    @discardableResult static func save(_ library: Library) throws -> ShelfBase? {
        let image = ShelfImage(library)
        try JSONEncoder().encode(image).write(to: index, options: .atomic)
        return ShelfBase(image)
    }
    static func put(_ data: Data, _ ext: String) throws -> String {
        let name = UUID().uuidString + "." + ext
        try data.write(to: url(name), options: .atomic)
        return name
    }
}
extension Library {
    func validated() throws -> Self {
        guard version == 1, books.allSatisfy({ $0.pages.indices.contains($0.current) }),
            Set(books.map(\.id)).count == books.count, Set(allFiles.map(\.id)).count == allFiles.count,
            blobs.allSatisfy({ !$0.contains("/") && UUID(uuidString: String($0.prefix(36))) != nil })
        else { throw Failure.corrupt }
        var recovered = self
        var inkKeys = Set<UUID>()
        // Older imports did not check page IDs across different books.
        for (i, book) in books.enumerated() {
            for (j, p) in book.pages.enumerated() {
                if !inkKeys.insert(p.id).inserted { recovered.books[i].pages[j].id = UUID() }
                if let id = p.memo?.id, !inkKeys.insert(id).inserted {
                    recovered.books[i].pages[j].memo?.id = UUID()
                }
                guard (190...3000).contains(p.paper.width), (190...3000).contains(p.paper.height),
                    (8...120).contains(p.paper.step),
                    p.paper.exam?.blocks.allSatisfy({
                        $0.first >= 1 && $0.last >= $0.first && $0.last <= 300 && $0.top >= 0
                            && $0.height >= 1 && $0.top + $0.height <= 1124
                    }) ?? true,
                    p.objects.allSatisfy({
                        (1...12000).contains($0.width) && (1...12000).contains($0.height)
                            && (5...200).contains($0.style.size) && $0.page >= 0
                    })
                else { throw Failure.corrupt }
            }
        }
        return recovered
    }
}

// A save prepares new ink and a sibling index off the main thread. Only the
// owner of the current revision may publish the index. Exports can keep using
// the previous, immutable files until the share completes.
struct InkUpdate {
    let address: InkAddress
    let bytes: Data?
}

struct ShelfCheckpoint {
    let value: Library
    private let staging: URL
    private let added: [String]
    let retired: Set<String>

    let base: ShelfBase?
    let destination: URL
    private let superseded: URL?

    static func prepare(_ original: Library, changes: [InkUpdate], from base: ShelfBase? = nil) throws
        -> ShelfCheckpoint
    {
        var next = original
        var additions: [String] = []
        var old = Set<String>()
        let url = Disk.url("checkpoint-" + UUID().uuidString + ".part")
        do {
            for change in changes {
                guard change.address.resolve(next) != nil else { continue }
                let fresh = try change.bytes.map { try Disk.put($0, "ink") }
                if let fresh { additions.append(fresh) }
                if let name = change.address.assign(fresh, in: &next) { old.insert(name) }
            }
            let snapshot: Data
            let target: URL
            let active: ShelfBase?
            if let base, let delta = PageChanges(next, from: base) {
                snapshot = try JSONEncoder().encode(delta)
                target = base.url
                active = base
                old.subtract(base.protected)
            } else {
                let image = ShelfImage(next)
                snapshot = try JSONEncoder().encode(image)
                target = Disk.index
                active = ShelfBase(image)
                if let base { old.formUnion(base.protected.filter { $0.hasSuffix(".ink") }) }
            }
            try snapshot.write(to: url, options: .withoutOverwriting)
            if !old.isEmpty { old.subtract(next.blobs) }
            return ShelfCheckpoint(
                value: next, staging: url, added: additions, retired: old, base: active, destination: target,
                superseded: target == Disk.index ? base?.url : nil)
        } catch {
            try? FileManager.default.removeItem(at: url)
            for name in additions { try? FileManager.default.removeItem(at: Disk.url(name)) }
            throw error
        }
    }
    func publish() throws {
        guard rename(staging.path, destination.path) == 0 else {
            let code = POSIXErrorCode(rawValue: errno) ?? .EIO
            discard()
            throw POSIXError(code)
        }
        if let superseded { try? FileManager.default.removeItem(at: superseded) }
    }
    func discard() {
        try? FileManager.default.removeItem(at: staging)
        for name in added { try? FileManager.default.removeItem(at: Disk.url(name)) }
    }
}
