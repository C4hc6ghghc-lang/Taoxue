// The two executables share only a copy of Application Support, not Swift types.
import Foundation

#if !CORE_TEST
#error("Use the isolated core storage only.")
#endif

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let fm = FileManager.default
let ink = Data(repeating: 0x5a, count: 65536)
let annotation = Data(repeating: 0x0f, count: 131072)
let draftBytes = Data(repeating: 0x57, count: 1048576)
defer { try? fm.removeItem(at: Disk.root) }

#if LEGACY
_ = try Disk.load()
var state = Library()
var book = Book(name: "数学资料", draft: false, pages: (1...1216).map { Leaf(title: "第 \($0) 页") })
book.current = 155
var join = NoteJoin(book.pages[155].paper.size, width: .whole, left: true)
join.folded = true
book.pages[155].memo = PageMemo(text: "二次函数", ink: try Disk.put(annotation, "ink"), join: join)
book.pages[155].ink = try Disk.put(ink, "ink")
let draft = Book(name: "演算", pages: [Leaf(paper: Paper(width: 3000, height: 3000), ink: try Disk.put(draftBytes, "ink"))])
var workspace = Workspace()
workspace.attach(draft.id, to: .first, beside: false)
book.remember(workspace)
state.books = [book, draft]
state.preferences.noteOpening(book.id)
state.preferences.look.tone = .pine
state.preferences.look.symbols = 0x883355
try Disk.save(state)
try fm.copyItem(at: Disk.root, to: folder)
print("✓ 2.3 已写入 1216 页测试教材、接纸与草稿")
#else
try fm.copyItem(at: folder, to: Disk.root)
var state = try Disk.load()
let oldIDs = state.books.map(\.id)
func verify(_ data: Library) throws {
    let book = data.books[0], draft = data.books[1]
    precondition(data.books.map(\.id) == oldIDs && book.id == data.preferences.recentBook)
    precondition(book.current == 155 && book.pages.count == 1216 && book.workspace?.first == draft.id)
    let page = book.pages[155]
    precondition(page.memo?.text == "二次函数" && page.memo?.join?.folded == true && page.memo?.join?.left == true)
    precondition(draft.pages.first?.paper.width == 3000)
    for (file, expected) in [(page.ink, ink), (page.memo?.ink, annotation), (draft.pages[0].ink, draftBytes)] {
        let bytes = try Data(contentsOf: Disk.url(file!))
        precondition(bytes == expected)
    }
    precondition(data.preferences.look.tone == .pine && data.preferences.look.symbols == 0x883355)
}
try verify(state)
precondition(!state.preferences.look.isMoon)
state.preferences.look.paletteIndex = 1
try Disk.save(state)
let reopened = try Disk.load()
precondition(reopened.preferences.look.isMoon)
try verify(reopened)
print("✓ 2.4 读回 2.3 本地目录，切换月白、保存再打开，页码、关联、旧配色与三份模拟笔迹字节一致")
#endif
