import PhotosUI
import SwiftUI
import UIKit

struct BookShelf: View {
    @Environment(\.taoStyle) private var style
    @Environment(\.palette) private var colors
    @State private var making = false
    @State private var appearances = false
    @State private var timer = false
    @EnvironmentObject var store: Store
    @State private var archived = false
    @State private var editing: Book?
    @State private var created: Book?
    @State private var draft = true
    @State private var finding = false
    @State private var search = ""
    @State private var subject: Subject?
    var books: [Book] {
        if style == .simple && finding && !archived {
            return store.library.books.filter { !$0.archived && $0.matches(search) }
        }
        return store.library.books.filter {
            $0.archived == archived && $0.draft == draft && (subject == nil || $0.subject == subject)
        }
    }
    var body: some View {
        NavigationStack {
            ZStack { if style == .simple { modernShelf } else { classicShelf } }.background(
                colors.page.ignoresSafeArea()
            ).navigationTitle("涛学").toolbar(style == .simple ? .hidden : .automatic, for: .navigationBar)
                #if DEBUG && targetEnvironment(simulator)
                    .onAppear {
                        let args = ProcessInfo.processInfo.arguments
                        if args.contains("-cardMaker") { making = true }
                        if args.contains("-showLayout") { appearances = true }
                    }
                #endif
                .sheet(
                    isPresented: $making,
                    onDismiss: {
                        if let b = created {
                            store.resume(b)
                            created = nil
                        }
                    }
                ) {
                    ExamBuilder { book in
                        store.library.books.insert(book, at: 0)
                        store.flush()
                        archived = false
                        draft = false
                        subject = nil
                        created = book
                    }.presentationDetents([.large]).presentationSizingForExam()
                }.sheet(isPresented: $appearances) {
                    AppearanceSettings(palette: $store.library.preferences.look)
                }.sheet(isPresented: $timer) { TimerPanel() }.toolbar {
                    if style == .classic {
                        Button("外观", systemImage: "paintpalette") { appearances = true }
                        Button("完整备份", systemImage: "externaldrive.badge.plus") { store.export(nil) }
                    }
                }.sheet(
                    item: $editing,
                    onDismiss: {
                        if let created {
                            store.resume(created)
                            self.created = nil
                        }
                    }
                ) { book in
                    BookForm(book: book) { result in
                        if let b = store.book(result.id) {
                            b.wrappedValue = result
                        } else {
                            store.library.books.insert(result, at: 0)
                            store.use(result.name, kind: .newPage)
                            created = result
                        }
                        draft = result.draft
                        archived = result.archived
                        subject = nil
                    }
                }
        }
    }
    private var classicShelf: some View {
        ScrollView {
            VStack(spacing: 20) {
                if !archived { shortcuts }
                Picker("空间", selection: $draft) {
                    Text("草稿纸").tag(true)
                    Text("笔记本").tag(false)
                }.pickerStyle(.segmented)
                HStack {
                    Menu {
                        Picker("学科", selection: $subject) {
                            Text("全部学科").tag(nil as Subject?)
                            ForEach(Subject.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                        }
                    } label: {
                        Label(subject?.rawValue ?? "全部学科", systemImage: "line.3.horizontal.decrease.circle")
                    }
                    Spacer()
                    if archived || store.library.books.contains(where: { $0.archived }) {
                        Button(archived ? "返回书桌" : "旧版收藏") { archived.toggle() }
                    }
                }.font(.subheadline)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 146, maximum: 230), spacing: 20)], spacing: 26
                ) {
                    if !archived {
                        Button {
                            editing = Book(name: "", draft: draft, subject: subject)
                        } label: {
                            VStack(spacing: 12) {
                                Image(systemName: "plus").font(.largeTitle.weight(.thin))
                                Text(draft ? "新建草稿纸" : "新建笔记本").font(.subheadline)
                            }.foregroundStyle(colors.icon).frame(maxWidth: .infinity).frame(height: 193)
                                .background(
                                    LinearGradient(
                                        colors: [colors.bar, colors.accent.opacity(0.065)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 18)
                                ).overlay(alignment: .topLeading) {
                                    Image(systemName: draft ? "doc" : "book.closed").foregroundStyle(
                                        colors.accent.opacity(0.42)
                                    ).padding(16)
                                }
                        }.buttonStyle(TaoButton(compact: true, radius: 18))
                    }
                    ForEach(books) { book in
                        VStack(alignment: .leading, spacing: 6) {
                            Button {
                                store.resume(book)
                            } label: {
                                Cover(book: book)
                            }.buttonStyle(TaoButton(compact: true, radius: 12))
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(book.name).font(.headline).lineLimit(1)
                                    Text((book.subject?.rawValue ?? "未分类") + " · \(book.pages.count) 页").font(
                                        .caption
                                    ).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    editing = book
                                } label: {
                                    Image(systemName: "ellipsis").frame(width: 34, height: 36)
                                }
                            }
                        }
                    }
                }
            }.frame(maxWidth: 1100).padding(.horizontal, 18).padding(.bottom, 24)
        }
    }
    var shortcuts: some View {
        VStack(spacing: 12) {
            if let book = store.recent {
                Button {
                    store.resume(book)
                } label: {
                    HStack(spacing: 15) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12).fill(colors.accent).frame(
                                width: 54, height: 65)
                            if let school = book.pages[book.current].paper.school {
                                Image(school.code + "Seal").resizable().scaledToFit().frame(
                                    width: 37, height: 37
                                ).padding(3).background(.white, in: Circle())
                            } else {
                                Image(systemName: "book.closed").font(.title2).foregroundStyle(
                                    colors.contrast)
                            }
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("继续上次书写").font(.caption).foregroundStyle(colors.ink.opacity(0.62))
                            Text(book.name).font(.headline).lineLimit(1).foregroundStyle(colors.ink)
                            Text("第 \(book.current+1) 页  /  共 \(book.pages.count) 页").font(
                                .caption.monospacedDigit())
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right").font(.headline)
                    }.padding(16)
                }.buttonStyle(TaoButton(compact: true, radius: 23))
            }
            HStack(spacing: 9) {
                Button {
                    making = true
                } label: {
                    Label("答题卡", systemImage: "list.clipboard").frame(maxWidth: .infinity)
                }
                Button {
                    timer = true
                } label: {
                    if let session = store.library.journal.active {
                        TimelineView(
                            .animation(
                                minimumInterval: 1,
                                paused: !session.running || store.tab != .desk || store.writingID != nil)
                        ) { tick in
                            Label(
                                clockText(session.effective(tick.date)),
                                systemImage: session.running ? "timer" : "pause"
                            ).monospacedDigit().frame(maxWidth: .infinity)
                        }
                    } else {
                        Label("计时", systemImage: "timer").frame(maxWidth: .infinity)
                    }
                }.buttonStyle(TaoButton(selected: true))
                Button {
                    store.tab = .focus
                } label: {
                    Label("专注", systemImage: "sun.horizon").frame(maxWidth: .infinity)
                }
                Button {
                    store.tab = .library
                } label: {
                    Label("资料", systemImage: "books.vertical").frame(maxWidth: .infinity)
                }
            }.font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
        }
    }
}
struct Cover: View {
    @EnvironmentObject var store: Store
    @Environment(\.palette) private var colors
    let book: Book
    var height: CGFloat = 193
    @State private var portrait: UIImage?
    var body: some View {
        ZStack {
            if let image = portrait {
                GeometryReader { g in
                    Image(uiImage: image).resizable().scaledToFill().frame(
                        width: g.size.width, height: g.size.height)
                }
            } else if let file = store.file(book.source) {
                FileCover(file: file, height: height)
            } else {
                LinearGradient(
                    colors: book.draft
                        ? [Color(white: 0.34), Color(white: 0.065)] : [colors.accent, Color(white: 0.22)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(alignment: .leading, spacing: 12) {
                    Text(book.draft ? "DRAFT" : "NOTES").font(.caption2.weight(.bold)).tracking(2)
                    Text(book.name).font(.system(.title3, design: .serif, weight: .semibold))
                        .multilineTextAlignment(.leading)
                    Spacer()
                    HStack {
                        Image(systemName: "water.waves")
                        Spacer()
                        Text("涛学").font(.caption)
                    }
                }.foregroundStyle(.white).padding(18).padding(.leading, 6)
            }
            HStack {
                Rectangle().fill(.black.opacity(0.12)).frame(width: 10)
                Spacer()
            }
        }.frame(height: height).clipShape(RoundedRectangle(cornerRadius: 12)).shadow(
            color: .black.opacity(0.12), radius: 7, y: 5
        ).task(id: book.cover) {
            portrait = nil
            guard let name = book.cover else { return }
            let image = await CoverCache.shared.load(name)
            if !Task.isCancelled { portrait = image }
        }
    }
}
struct BookForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var choosingPaper = false
    @State private var deleting = false
    @State var book: Book
    var save: (Book) -> Void
    @State private var photo: PhotosPickerItem?
    var body: some View {
        NavigationStack {
            Form {
                TextField("名称", text: $book.name)
                Picker("分类", selection: $book.subject) {
                    Text("未分类").tag(nil as Subject?)
                    ForEach(Subject.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }.formChoices()
                if !store.library.books.contains(where: { $0.id == book.id }) {
                    Button("选择纸张与尺寸", systemImage: "doc") { choosingPaper = true }.sheet(
                        isPresented: $choosingPaper
                    ) { PaperSheet(paper: $book.pages[0].paper) }
                }
                if book.archived { Button("移回书桌") { book.archived = false } }
                if store.book(book.id) != nil {
                    Button("删除", role: .destructive) { deleting = true }.alert(
                        "删除《\(book.name)》？", isPresented: $deleting
                    ) {
                        Button("取消", role: .cancel) {}
                        Button("永久删除", role: .destructive) {
                            if store.deleteSelection(book: book.id) { dismiss() }
                        }
                    } message: {
                        Text("删除本册所有页面和笔迹，不影响其他笔记、独立草稿和资料库中的原件。此操作无法撤销。")
                    }
                }
                PhotosPicker(selection: $photo, matching: .images) { Label("选择封面", systemImage: "photo") }
                if book.cover != nil { Cover(book: book) }
            }.navigationTitle(book.draft ? "草稿纸" : "笔记本").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        save(book)
                        dismiss()
                    }.disabled(book.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.onChange(of: photo) { _, item in
                Task {
                    do {
                        if let bytes = try await item?.loadTransferable(type: Data.self) {
                            book.cover = try Disk.put(bytes, "img")
                        }
                    } catch { store.error = error.localizedDescription }
                }
            }
        }
    }
}
struct Contents: View {
    @Environment(\.taoStyle) private var style
    @State private var movePage: PageAddress?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Binding var book: Book
    @Environment(\.palette) private var colors
    @State private var scope: PageFilter
    @State private var query = ""
    var openNote: ((PageAddress) -> Void)?
    @State private var pending: Leaf?

    init(book: Binding<Book>, notesOnly: Bool = false, openNote: ((PageAddress) -> Void)? = nil) {
        self._book = book
        let start: PageFilter = notesOnly ? .notes : .all
        #if DEBUG && targetEnvironment(simulator)
            let sample = ProcessInfo.processInfo.arguments.contains("-switchTest")
            self._scope = State(initialValue: sample ? .bodyText : start)
            self._query = State(initialValue: sample ? "单调性" : "")
        #else
            self._scope = State(initialValue: start)
        #endif
        self.openNote = openNote
    }
    private var notesOnly: Bool { scope == .notes }
    private var unfiltered: Bool { scope == .all && query.isEmpty }
    private var source: Material? {
        guard let item = store.file(book.source), item.hasPages else { return nil }
        return item
    }

    private var filters: some View {
        Picker("筛选页面", selection: $scope) {
            ForEach(PageFilter.allCases.filter { $0 != .bodyText || source != nil }, id: \.self) { choice in
                Text(choice.rawValue).tag(choice)
            }
        }.pickerStyle(.segmented).padding(.horizontal, 16).padding(.vertical, 8)
    }

    private var pageRows: some View {
        let rows = scope.entries(of: book, query: query)
        return ScrollViewReader { proxy in
            List {
                if rows.isEmpty {
                    if !query.isEmpty {
                        ContentUnavailableView.search(text: query)
                    } else {
                        ContentUnavailableView {
                            Label(
                                "还没有\(scope.rawValue)",
                                systemImage: scope == .starred ? "bookmark" : "note.text")
                        } description: {
                            Text(
                                scope == .starred
                                    ? "点页面旁的书签，就能在这里找到它。"
                                    : (notesOnly ? "阅读时点「本页笔记」，就能手写或打字。" : "在纸面写字、加图或插入文字后再来查看。"))
                        }
                    }
                }
                ForEach(rows) { address in
                    if let i = address.resolve(in: book) {
                        row(book.pages[i], index: i, address: address).swipeActions {
                            if unfiltered { Button("删除页面", role: .destructive) { pending = book.pages[i] } }
                        }.moveDisabled(!unfiltered)
                    }
                }.onMove { from, to in
                    guard unfiltered else { return }
                    var changed = book
                    let active = changed.pages[changed.current].id
                    changed.pages.move(fromOffsets: from, toOffset: to)
                    changed.current = changed.pages.firstIndex { $0.id == active } ?? 0
                    book = changed
                }
            }.listStyle(.plain).scrollDismissesKeyboard(.interactively).task(id: scope) {
                guard query.isEmpty, let near = rows.first(where: { $0.index >= book.current }) ?? rows.last
                else { return }
                await Task.yield()
                if !Task.isCancelled { proxy.scrollTo(near.id, anchor: .center) }
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                filters
                if scope == .bodyText, let file = source {
                    PassageResults(
                        file: Disk.url(file.preview), book: book, count: book.pages.count, term: query
                    ) { if let address = $0.target { go(address, showMemo: false) } }
                } else {
                    pageRows
                }
            }.sheet(item: $movePage) { source in
                NavigationStack {
                    if let i = source.resolve(in: book) {
                        List { destinations(book.pages[i]) }.navigationTitle("移入笔记本").toolbar {
                            Button("取消") { movePage = nil }
                        }
                    }
                }
            }.navigationTitle("目录与书签").navigationBarTitleDisplayMode(.inline).searchable(
                text: $query, placement: .navigationBarDrawer(displayMode: .always),
                prompt: scope == .bodyText ? "输入教材中的字词" : "页码、标题、页笔记或图钉文字"
            ).toolbar {
                if unfiltered { EditButton() }
                Button("完成") { dismiss() }
            }.alert(
                "删除此页？", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                presenting: pending
            ) { p in
                Button("删除", role: .destructive) { remove(p) }
                Button("取消", role: .cancel) {}
            } message: { _ in
                Text("这页的笔迹、图片和本页笔记会一起删除。")
            }
        }
    }
    func row(_ p: Leaf, index i: Int, address: PageAddress) -> some View {
        HStack(spacing: 8) {
            Button {
                go(address, showMemo: notesOnly)
            } label: {
                SheetPreview(sheet: p, height: 62).frame(minWidth: 49, minHeight: 66).overlay(
                    alignment: .bottom
                ) {
                    Text(String(i + 1)).font(.caption.bold().monospacedDigit()).frame(
                        minWidth: 24, minHeight: 18
                    ).padding(.horizontal, 4).foregroundStyle(
                        i == book.current ? colors.contrast : colors.ink
                    ).background(i == book.current ? colors.accent : colors.bar, in: Capsule()).overlay(
                        Capsule().stroke(colors.ink.opacity(0.14), lineWidth: 0.6))
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("跳到第 \(i+1) 页").accessibilityAddTraits(
                i == book.current ? .isSelected : [])
            VStack(alignment: .leading, spacing: 5) {
                TextField(
                    "第 \(i+1) 页",
                    text: Binding(
                        get: { address.resolve(in: book).map { book.pages[$0].title } ?? p.title },
                        set: { next in if let j = address.resolve(in: book) { book.pages[j].title = next } }))
                if let memo = p.memo, memo.hasContent, openNote != nil {
                    Button {
                        go(address, showMemo: true)
                    } label: {
                        Label(memo.summary, systemImage: "note.text").font(.callout).lineLimit(2)
                            .multilineTextAlignment(.leading).frame(
                                maxWidth: .infinity, minHeight: 36, alignment: .leading
                            ).contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel(
                        "打开第 \(i+1) 页的笔记，\(memo.summary)")
                }
            }
            Button {
                if let j = address.resolve(in: book) { book.pages[j].star.toggle() }
            } label: {
                Image(systemName: p.star ? "bookmark.fill" : "bookmark")
            }.buttonStyle(TaoButton()).accessibilityLabel(p.star ? "取消书签" : "加书签")
            if book.draft && unfiltered {
                if style == .simple {
                    Button {
                        movePage = address
                    } label: {
                        Image(systemName: "book.closed")
                    }.buttonStyle(TaoButton()).accessibilityLabel("移入笔记本")
                } else {
                    Menu {
                        destinations(p)
                    } label: {
                        Image(systemName: "book.closed")
                    }.accessibilityLabel("移入笔记本")
                }
            }
        }
    }
    @ViewBuilder private func destinations(_ p: Leaf) -> some View {
        ForEach(store.library.books.filter { !$0.draft }) { target in
            Button(target.name) {
                if let dest = store.book(target.id) {
                    dest.wrappedValue.pages.append(p)
                    remove(p)
                    movePage = nil
                }
            }
        }
        Button("转入新笔记本") {
            store.library.books.append(Book(name: book.name, draft: false, subject: book.subject, pages: [p]))
            remove(p)
            movePage = nil
        }
    }
    func go(_ address: PageAddress, showMemo: Bool) {
        guard let i = address.resolve(in: book) else { return }
        book.current = i
        if showMemo { openNote?(address) }
        dismiss()
    }
    func remove(_ p: Leaf) {
        var value = book
        let current = value.pages[value.current].id
        value.pages.removeAll { $0.id == p.id }
        if value.pages.isEmpty { value.pages = [Leaf(paper: p.paper)] }
        value.current =
            value.pages.firstIndex { $0.id == current } ?? min(value.current, value.pages.count - 1)
        book = value
    }
}

extension View {
    @ViewBuilder fileprivate func presentationSizingForExam() -> some View {
        if #available(iOS 18, *) { self.presentationSizing(.page) } else { self }
    }
}


extension BookShelf {
    fileprivate var modernShelf: some View {
        GeometryReader { space in
            let wide = space.size.width >= 708
            let visible = books
            let recent = store.library.recentBooks
            ScrollView {
                VStack(alignment: .leading, spacing: wide ? 20 : 13) {
                    HStack(spacing: 9) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("书桌").font(.largeTitle.bold()).lineLimit(1)
                            Text(Date.now, format: .dateTime.month().day().weekday(.wide)).font(.subheadline)
                                .foregroundStyle(colors.ink.opacity(0.62))
                        }
                        Spacer()
                        if !archived {
                            BarButton(
                                finding ? "收起" : "查找", finding ? "xmark" : "magnifyingglass",
                                selected: finding
                            ) {
                                search = ""
                                finding.toggle()
                            }.keyboardShortcut("f", modifiers: .command)
                        }
                        BarButton("完整备份", "externaldrive.badge.plus") { store.export(nil) }
                        BarButton("外观", "paintpalette") { appearances = true }
                    }.padding(.top, wide ? 22 : 12)
                    if finding && !archived {
                        StudySearch(text: $search, prompt: "书名、学科或学校", focusOnOpen: true)
                        Text("全部本子  ·  \(visible.count)").font(.headline)
                    } else if !archived {
                        if wide {
                            HStack(spacing: 16) {
                                ShelfHero(book: recent.first, wide: true, draft: draft, create: newBook)
                                deskShortcuts(wide: true).frame(width: min(space.size.width * 0.28, 267))
                            }
                        } else {
                            ShelfHero(book: recent.first, wide: false, draft: draft, create: newBook)
                            deskShortcuts(wide: false)
                        }
                        if recent.count > 1 { MoreRecent(books: Array(recent.dropFirst())) }
                    }
                    if !finding {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: wide ? 21 : 15) {
                                sectionTab("草稿纸", value: true)
                                sectionTab("笔记本", value: false)
                                Spacer(minLength: 0)
                                if !archived {
                                    Button("新建", systemImage: "plus") { newBook() }.font(.subheadline.bold())
                                        .frame(minHeight: 44).buttonStyle(TaoButton(selected: true))
                                }
                            }
                            if !store.library.books.isEmpty {
                                ChoiceStrip(
                                    choices: [nil] + Subject.allCases.map(Optional.some), selection: $subject,
                                    compact: !wide
                                ) { $0?.rawValue ?? (wide ? "全部学科" : "全部") }
                            }
                        }
                    }
                    if visible.isEmpty && finding {
                        ContentUnavailableView.search(text: search)
                    } else if visible.isEmpty {
                        ContentUnavailableView {
                            Label(draft ? "还没有草稿纸" : "还没有笔记本", systemImage: draft ? "doc" : "book.closed")
                        } description: {
                            if archived {
                                Text("这里没有旧版收藏。")
                            } else if subject != nil {
                                Text("可以选择其他学科，或新建一份。")
                            } else {
                                Text("点「新建」选择纸张和尺寸。")
                            }
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 282), spacing: 26)], spacing: 0) {
                            ForEach(visible) { book in
                                HStack(spacing: 3) {
                                    Button {
                                        store.resume(book)
                                    } label: {
                                        HStack(spacing: 15) {
                                            NotebookMark(book: book)
                                            VStack(alignment: .leading, spacing: 7) {
                                                Text(book.displayTitle).font(.headline).lineLimit(2)
                                                    .multilineTextAlignment(.leading)
                                                Text(
                                                    (book.subject.map { $0.rawValue + "  ·  " } ?? "")
                                                        + book.positionLabel
                                                ).font(.footnote).foregroundStyle(colors.ink.opacity(0.63))
                                                    .lineLimit(1).minimumScaleFactor(0.75)
                                                if book.pages.count > 1 {
                                                    PageProgress(index: book.current, count: book.pages.count)
                                                        .frame(maxWidth: 150)
                                                }
                                            }
                                            Spacer(minLength: 0)
                                        }.contentShape(Rectangle())
                                    }.buttonStyle(.plain)
                                    BarButton("整理", "slider.horizontal.3") { editing = book }
                                        .accessibilityLabel("整理《\(book.name)》")
                                }.padding(.vertical, 16).overlay(alignment: .bottom) { Divider() }
                            }
                        }
                    }
                    if archived || store.library.books.contains(where: { $0.archived }) {
                        Button(
                            archived ? "返回书桌" : "旧版收藏", systemImage: archived ? "chevron.left" : "archivebox"
                        ) {
                            archived.toggle()
                            finding = false
                            search = ""
                            subject = nil
                        }.font(.subheadline)
                    }
                }.frame(maxWidth: 1060).padding(.horizontal, wide ? 32 : 19).padding(.bottom, 28).frame(
                    maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively)
        }
    }

    fileprivate func newBook() { editing = Book(name: "", draft: draft, subject: subject) }

    fileprivate func sectionTab(_ label: String, value: Bool) -> some View {
        Button {
            draft = value
        } label: {
            Text(label).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.82).foregroundStyle(
                colors.ink.opacity(draft == value ? 1 : 0.50)
            ).frame(minHeight: 44).overlay(alignment: .bottomLeading) {
                if draft == value { Capsule().fill(colors.accent).frame(width: 29, height: 3) }
            }
        }.buttonStyle(.plain).accessibilityAddTraits(draft == value ? .isSelected : [])
    }

    fileprivate func deskShortcuts(wide: Bool) -> some View {
        let layout = wide ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            shortcut("答题卡", "list.clipboard", wide) { making = true }
            Divider()
            shortcut(store.library.journal.active == nil ? "计时" : "计时中", "timer", wide) { timer = true }
            Divider()
            shortcut("资料库", "books.vertical", wide) { store.tab = .library }
        }.frame(height: wide ? 178 : 54).surfaceFinish(radius: 20)
    }

    fileprivate func shortcut(_ title: String, _ symbol: String, _ wide: Bool, perform: @escaping () -> Void)
        -> some View
    {
        Button(action: perform) {
            HStack(spacing: 6) {
                Image(systemName: symbol).frame(width: 23).foregroundStyle(colors.symbol(symbol))
                if symbol == "timer", let session = store.library.journal.active {
                    TimelineView(
                        .animation(
                            minimumInterval: 1,
                            paused: !session.running || store.tab != .desk || store.writingID != nil)
                    ) { tick in Text(clockText(session.effective(tick.date))).monospacedDigit() }
                } else {
                    Text(title)
                }
                if wide {
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).opacity(0.45)
                }
            }.foregroundStyle(colors.icon).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(
                0.72
            ).padding(.horizontal, wide ? 18 : 2).frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

// Static engraved curves, independent of scroll position and the display refresh rate.
struct Contours: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        for line in 0..<25 {
            let t = CGFloat(line) / 24
            path.move(to: CGPoint(x: w * 0.25, y: h * (1.16 - 0.52 * t)))
            path.addCurve(
                to: CGPoint(x: w * 1.06, y: h * (0.68 - 0.75 * t)),
                control1: CGPoint(x: w * 0.77, y: h * (1.42 - t * 1.65)),
                control2: CGPoint(x: w * 0.86, y: h * (0.18 + 1.38 * t)))
        }
        return path
    }
}

struct NotebookMark: View {
    @EnvironmentObject var store: Store
    let book: Book
    var height: CGFloat = 68
    @State private var portrait: UIImage?
    var body: some View {
        let sheet = book.pages[book.current].paper
        let ink = Color(uiColor: UIColor(rgb: sheet.school?.color ?? 0x25282B))
        ZStack {
            if let portrait {
                Image(uiImage: portrait).resizable().scaledToFill()
            } else if let file = store.file(book.source) {
                FileCover(file: file, height: height)
            } else {
                Color(uiColor: UIColor(rgb: sheet.base))
                VStack(alignment: .leading, spacing: 4) {
                    if let school = sheet.school {
                        Image(school.code + "Title").resizable().scaledToFit().frame(height: height * 0.16)
                    } else {
                        Image(systemName: sheet.exam == nil ? "water.waves" : "checklist").font(.caption)
                    }
                    Rectangle().frame(height: 1)
                    Spacer()
                    ForEach(0..<4) { _ in Rectangle().frame(height: 0.5).opacity(0.3) }
                }.foregroundStyle(ink).padding(.horizontal, 8).padding(.vertical, 11).padding(.leading, 3)
                Rectangle().fill(ink).frame(width: 5).frame(maxWidth: .infinity, alignment: .leading)
            }
        }.frame(width: height * 0.735, height: height).clipShape(RoundedRectangle(cornerRadius: 5)).overlay(
            RoundedRectangle(cornerRadius: 5).stroke(.black.opacity(0.08), lineWidth: 0.7)
        ).shadow(color: .black.opacity(0.11), radius: 3, y: 2).accessibilityHidden(true).task(id: book.cover)
        {
            portrait = nil
            guard let name = book.cover else { return }
            let image = await CoverCache.shared.load(name)
            if !Task.isCancelled { portrait = image }
        }
    }
}
