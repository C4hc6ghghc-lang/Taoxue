import Foundation

#if canImport(CoreGraphics)
    import CoreGraphics
#endif

enum Subject: String, Codable, CaseIterable {
    case chinese = "语文"
    case math = "数学"
    case english = "英语"
    case physics = "物理"
    case chemistry = "化学"
    case biology = "生物"
}
enum Pattern: String, Codable, CaseIterable {
    case grid = "方格"
    case dots = "点阵"
    case ruled = "横线"
    case blank = "空白"
    case ruledDots = "点线横罫"
    case cross = "十字点阵"
    case cornell = "康奈尔"
    case english = "英语四线格"
}
enum Campus: String, Codable, CaseIterable {
    case fd = "复旦大学"
    case sj = "上海交通大学"
    case zj = "浙江大学"
    case nj = "南京大学"
    case tj = "同济大学"
    static let focusDestinations: [Campus] = [.fd, .sj, .zj]
    var code: String {
        switch self {
        case .fd: "fd"
        case .sj: "sj"
        case .zj: "zj"
        case .nj: "nj"
        case .tj: "tj"
        }
    }
    var english: String {
        switch self {
        case .fd: "FUDAN UNIVERSITY"
        case .sj: "SHANGHAI JIAO TONG UNIVERSITY"
        case .zj: "ZHEJIANG UNIVERSITY"
        case .nj: "NANJING UNIVERSITY"
        case .tj: "TONGJI UNIVERSITY"
        }
    }
    var color: Int {
        switch self {
        case .fd: 0x104587
        case .sj: 0xAB1E30
        case .zj: 0x003F88
        case .nj: 0x6A005F
        case .tj: 0x005C94
        }
    }
}
struct Paper: Codable, Equatable {
    var width = 794.0, height = 1123.0
    var pattern = Pattern.grid
    var step = 24.0, opacity = 0.31
    var base = 0xFFFEFA, line = 0x6E999C
    var school: Campus?
    var markX = 0.5, markY = 0.53, markSize = 0.48, markOpacity = 0.075
    var margin: Double?
    var printWidth: Double?
    var printHeight: Double?
    var exam: ExamPage?
    var size: CGSize { CGSize(width: width, height: height) }
}
struct Typography: Codable, Equatable {
    var font = "系统", size = 25.0, color = 0x162C3B, weight = 0.0
    var bold = false, italic = false, underline = false, strike = false, highlight = false
    var spacing = 4.0, paragraph = 6.0, kern = 0.0, alignment = 0
}
struct Element: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case text, photo, link, page }
    var id = UUID()
    var kind: Kind
    var value = ""
    var reference: UUID?
    var page = 0
    var x = 30.0, y = 90.0, width = 300.0, height = 86.0, angle = 0.0
    var style = Typography()
    var locked: Bool?
    var questionNumber: Int?
}
struct Leaf: Codable, Identifiable, Equatable {
    var id = UUID()
    var title = "", star = false
    var paper = Paper()
    var ink: String?
    var objects: [Element] = []
    var memo: PageMemo?
    var cleared: Leaf {
        Leaf(
            title: title, star: star, paper: paper,
            objects: objects.filter { $0.locked == true || $0.questionNumber != nil }, memo: memo)
    }
}
struct Book: Codable, Identifiable {
    var id = UUID()
    var name: String
    var draft = true, archived = false
    var subject: Subject?
    var cover: String?
    var pages = [Leaf()]
    var current = 0
    var source: UUID?
    var scratchID: UUID?
    var examDirections: String?
    var workspace: Workspace?
    var readingPoint: ReadingPoint?
}
extension Book {
    var displayTitle: String {
        let suffix = " · 批注"
        return source != nil && name.hasSuffix(suffix) ? String(name.dropLast(suffix.count)) : name
    }
    var kindTitle: String {
        if source != nil { return "资料批注" }
        if pages.first?.paper.exam != nil { return "答题卡" }
        return draft ? "草稿纸" : "笔记本"
    }
    var positionLabel: String { "\(kindTitle)  ·  第 \(current + 1) / \(pages.count) 页" }
    func matches(_ query: String) -> Bool {
        let terms = query.split(whereSeparator: { $0.isWhitespace })
        if terms.isEmpty { return true }
        let school = pages.first?.paper.school
        let fields = [name, kindTitle, subject?.rawValue ?? "", school?.rawValue ?? "", school?.english ?? ""]
        return terms.allSatisfy { token in
            fields.contains { $0.localizedStandardContains(String(token)) }
        }
    }
}

struct BookSelection {
    var recent: [Book]
    var others: [Book]
    var searching: Bool

    init(_ shelf: Library, excluding current: UUID? = nil, query: String = "") {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searching = !term.isEmpty
        recent = searching ? [] : shelf.recentBooks.filter { $0.id != current }
        let omit = Set(recent.map(\.id))
        others = shelf.books.filter {
            !$0.archived && $0.id != current && !omit.contains($0.id) && (term.isEmpty || $0.matches(term))
        }
    }
}

struct Material: Codable, Identifiable {
    var id = UUID()
    var name: String, file: String
    var pdf: String?
    var category = "", tags = "", archived = false
    var byteCount: Int64?
    var pageCount: Int?
    var importedAt: Date?
    var readingIndex: Int?
    var bookmarks: [Int]?
    var zoom: Double?
    var warning: String?
    var preview: String { pdf ?? file }
}
struct Library: Codable {
    var version = 1
    var books: [Book] = []
    var files: [Material] = []
    var attachments: [Material]?
    var allFiles: [Material] { attachments.map { files + $0 } ?? files }
    var journal = Journal()
    var preferences = Preferences()
    var blobs: Set<String> {
        var result = Set(allFiles.flatMap { [$0.file, $0.preview] })
        for book in books {
            if let cover = book.cover { result.insert(cover) }
            for p in book.pages {
                if let ink = p.ink { result.insert(ink) }
                if let ink = p.memo?.ink { result.insert(ink) }
                for e in p.objects where e.kind == .photo { result.insert(e.value) }
            }
        }
        return result
    }
}

extension Library {
    // Same first-active-book precedence as Store.notebook, without scanning
    // the shelf again for every visible item in a large collection.
    var annotationsByFile: [UUID: Book] {
        var index = [UUID: Book]()
        for book in books where !book.archived {
            guard let source = book.source, index[source] == nil else { continue }
            index[source] = book
        }
        return index
    }
    var recentBooks: [Book] {
        var ids = preferences.recentlyOpened ?? []
        if let id = preferences.recentBook { ids.insert(id, at: 0) }
        var seen = Set<UUID>()
        return ids.prefix(9).compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return books.first { $0.id == id && !$0.archived }
        }
    }
    func usesMaterial(_ id: UUID) -> Bool {
        books.contains { book in
            book.source == id || book.pages.contains { page in page.objects.contains { $0.reference == id } }
        }
    }
    mutating func deleteSelection(book: UUID? = nil, file: UUID? = nil) {
        if let book {
            books.removeAll { $0.id == book }
            preferences.recentlyOpened?.removeAll { $0 == book }
            if preferences.recentBook == book { preferences.recentBook = recentBooks.first?.id }
            for i in books.indices { books[i].unlink(book) }
        }
        if let file, let index = files.firstIndex(where: { $0.id == file }) {
            let removed = files.remove(at: index)
            if usesMaterial(file) { attachments = (attachments ?? []) + [removed] }
        }
        attachments = attachments?.filter { usesMaterial($0.id) }
    }
}
