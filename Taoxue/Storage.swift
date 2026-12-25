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
    static func load() throws -> Library {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: index.path) else { return Library() }
        return try JSONDecoder().decode(Library.self, from: Data(contentsOf: index)).validated()
    }
    static func save(_ library: Library) throws {
        try JSONEncoder().encode(library).write(to: index, options: .atomic)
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
        for p in books.flatMap(\.pages) {
            guard (190...3000).contains(p.paper.width), (190...3000).contains(p.paper.height),
                (8...120).contains(p.paper.step),
                p.paper.exam?.blocks.allSatisfy({
                    $0.first >= 1 && $0.last >= $0.first && $0.last <= 300 && $0.top >= 0 && $0.height >= 1
                        && $0.top + $0.height <= 1124
                }) ?? true,
                p.objects.allSatisfy({
                    (1...12000).contains($0.width) && (1...12000).contains($0.height)
                        && (5...200).contains($0.style.size) && $0.page >= 0
                })
            else { throw Failure.corrupt }
        }
        return self
    }
}
