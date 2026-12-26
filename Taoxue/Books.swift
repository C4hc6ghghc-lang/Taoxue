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
    @State private var opened: Book?
    @State private var draft = true
    @State private var subject: Subject?
    var books: [Book] {
        store.library.books.filter {
            $0.archived == archived && $0.draft == draft && (subject == nil || $0.subject == subject)
        }
    }
    var body: some View {
        NavigationStack {
            ZStack {
                if style == .simple { modernShelf } else { classicShelf }
            }.background(colors.page.ignoresSafeArea()).navigationTitle("涛学")
                .toolbar(style == .simple ? .hidden : .automatic, for: .navigationBar)
                #if DEBUG && targetEnvironment(simulator)
                    .onAppear {
                        let args = ProcessInfo.processInfo.arguments
                        if args.contains("-cardMaker") { making = true }
                        if args.contains("-showLayout") { appearances = true }
                    }
                #endif
                .onChange(of: store.resumeID, initial: true) { _, id in resume(id) }
                .onChange(of: store.tab) { _, tab in if tab == .desk { resume(store.resumeID) } }
                .sheet(
                    isPresented: $making,
                    onDismiss: {
                        if let b = created {
                            opened = b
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
                }
                .sheet(isPresented: $appearances) { AppearanceSettings(palette: $store.library.preferences.look) }
                .sheet(isPresented: $timer) { TimerPanel() }
                .toolbar {
                    if style == .classic {
                        Button("外观", systemImage: "paintpalette") { appearances = true }
                        Button("完整备份", systemImage: "externaldrive.badge.plus") { store.export(nil) }
                    }
                }
                .sheet(
                    item: $editing,
                    onDismiss: {
                        if let created {
                            opened = created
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
                .fullScreenCover(item: $opened) { b in
                    if let binding = store.book(b.id) {
                        #if DEBUG && targetEnvironment(simulator)
                            if UIDevice.current.userInterfaceIdiom == .pad
                                && ProcessInfo.processInfo.arguments.contains("-flowTest")
                            {
                                WideEditorFixture(book: binding)
                            } else {
                                Editor(book: binding)
                            }
                        #else
                            Editor(book: binding)
                        #endif
                    }
                }
        }
    }
    private func resume(_ id: UUID?) {
        guard store.tab == .desk, let id, let book = store.library.books.first(where: { $0.id == id }) else {
            return
        }
        store.resumeID = nil
        opened = book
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 146, maximum: 230), spacing: 20)], spacing: 26) {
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
                                )
                                .overlay(alignment: .topLeading) {
                                    Image(systemName: draft ? "doc" : "book.closed")
                                        .foregroundStyle(colors.accent.opacity(0.42)).padding(16)
                                }
                        }.buttonStyle(TaoButton(compact: true, radius: 18))
                    }
                    ForEach(books) { book in
                        VStack(alignment: .leading, spacing: 6) {
                            Button {
                                opened = book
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
                    opened = book
                } label: {
                    HStack(spacing: 15) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12).fill(colors.accent).frame(width: 54, height: 65)
                            if let school = book.pages[book.current].paper.school {
                                Image(school.code + "Seal").resizable().scaledToFit().frame(width: 37, height: 37)
                                    .padding(3).background(.white, in: Circle())
                            } else {
                                Image(systemName: "book.closed").font(.title2).foregroundStyle(colors.contrast)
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
                                minimumInterval: 1, paused: !session.running || store.tab != .desk || opened != nil
                            )
                        ) { tick in
                            Label(
                                clockText(session.effective(tick.date)),
                                systemImage: session.running ? "timer" : "pause"
                            )
                            .monospacedDigit().frame(maxWidth: .infinity)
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
                        ? [Color(white: 0.34), Color(white: 0.065)]
                        : [colors.accent, Color(white: 0.22)],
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
        )
        .task(id: book.cover) {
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
                    Button("选择纸张与尺寸", systemImage: "doc") { choosingPaper = true }
                        .sheet(isPresented: $choosingPaper) { PaperSheet(paper: $book.pages[0].paper) }
                }
                if book.archived { Button("移回书桌") { book.archived = false } }
                if store.book(book.id) != nil {
                    Button("删除", role: .destructive) { deleting = true }
                        .alert("删除《\(book.name)》？", isPresented: $deleting) {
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
    @State var notesOnly = false
    var openNote: ((PageAddress) -> Void)?
    @State private var pending: Leaf?
    private var entries: [PageAddress] {
        let value = book
        return value.pages.indices.compactMap { index in
            guard !notesOnly || value.pages[index].memo?.hasContent == true else { return nil }
            return PageAddress(value, at: index)
        }
    }
    var body: some View {
        NavigationStack {
            let rows = entries
            List {
                if openNote != nil {
                    Picker("筛选页面", selection: $notesOnly) {
                        Text("全部页面").tag(false)
                        Text("有笔记").tag(true)
                    }.pickerStyle(.segmented).listRowBackground(Color.clear)
                }
                if rows.isEmpty {
                    ContentUnavailableView(
                        "还没有本页笔记", systemImage: "note.text",
                        description: Text("阅读时点「本页笔记」，就能手写或打字。"))
                }
                ForEach(rows) { address in
                    if let i = address.resolve(in: book) {
                        row(book.pages[i], index: i, address: address)
                            .swipeActions {
                                if !notesOnly { Button("删除页面", role: .destructive) { pending = book.pages[i] } }
                            }.moveDisabled(notesOnly)
                    }
                }.onMove { from, to in
                    guard !notesOnly else { return }
                    var changed = book
                    let active = changed.pages[changed.current].id
                    changed.pages.move(fromOffsets: from, toOffset: to)
                    changed.current = changed.pages.firstIndex { $0.id == active } ?? 0
                    book = changed
                }
            }.sheet(item: $movePage) { source in
                NavigationStack {
                    if let i = source.resolve(in: book) {
                        List { destinations(book.pages[i]) }
                            .navigationTitle("移入笔记本")
                            .toolbar { Button("取消") { movePage = nil } }
                    }
                }
            }.navigationTitle("目录与书签").toolbar {
                if !notesOnly { EditButton() }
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
            Button(String(i + 1)) { go(address, showMemo: notesOnly) }
                .buttonStyle(TaoButton(selected: i == book.current))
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
                        Label(memo.summary, systemImage: "note.text")
                            .font(.callout).lineLimit(2).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("打开第 \(i+1) 页的笔记，\(memo.summary)")
                }
            }
            Button {
                if let j = address.resolve(in: book) { book.pages[j].star.toggle() }
            } label: {
                Image(systemName: p.star ? "bookmark.fill" : "bookmark")
            }
            .buttonStyle(TaoButton()).accessibilityLabel(p.star ? "取消书签" : "加书签")
            if book.draft && !notesOnly {
                if style == .simple {
                    Button {
                        movePage = address
                    } label: {
                        Image(systemName: "book.closed")
                    }
                    .buttonStyle(TaoButton()).accessibilityLabel("移入笔记本")
                } else {
                    Menu {
                        destinations(p)
                    } label: {
                        Image(systemName: "book.closed")
                    }
                    .accessibilityLabel("移入笔记本")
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
            store.library.books.append(
                Book(name: book.name, draft: false, subject: book.subject, pages: [p]))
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
        value.current = value.pages.firstIndex { $0.id == current } ?? min(value.current, value.pages.count - 1)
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
            let wide = space.size.width >= 648
            ScrollView {
                VStack(alignment: .leading, spacing: wide ? 20 : 13) {
                    HStack(spacing: 9) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("书桌").font(.largeTitle.bold()).lineLimit(1)
                            Text(Date.now, format: .dateTime.month().day().weekday(.wide))
                                .font(.subheadline).foregroundStyle(colors.ink.opacity(0.62))
                        }
                        Spacer()
                        BarButton("完整备份", "externaldrive.badge.plus") { store.export(nil) }
                        BarButton("外观", "paintpalette") { appearances = true }
                    }.padding(.top, wide ? 22 : 12)
                    if !archived {
                        if wide {
                            HStack(spacing: 14) {
                                continueWriting
                                deskShortcuts(wide: true).frame(width: min(space.size.width * 0.31, 284))
                            }
                        } else {
                            continueWriting
                            deskShortcuts(wide: false)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: wide ? 21 : 15) {
                            sectionTab("草稿纸", value: true)
                            sectionTab("笔记本", value: false)
                            Spacer(minLength: 0)
                            if !archived {
                                Button("新建", systemImage: "plus") { newBook() }
                                    .font(.subheadline.bold()).frame(minHeight: 44)
                                    .buttonStyle(TaoButton(selected: true))
                            }
                        }
                        if !store.library.books.isEmpty {
                            ChoiceStrip(
                                choices: [nil] + Subject.allCases.map(Optional.some),
                                selection: $subject, compact: !wide
                            ) { $0?.rawValue ?? (wide ? "全部学科" : "全部") }
                        }
                    }
                    if books.isEmpty {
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
                            ForEach(books) { book in
                                HStack(spacing: 3) {
                                    Button {
                                        opened = book
                                    } label: {
                                        HStack(spacing: 15) {
                                            NotebookMark(book: book)
                                            VStack(alignment: .leading, spacing: 7) {
                                                Text(book.name).font(.headline).lineLimit(2)
                                                    .multilineTextAlignment(.leading)
                                                Text(
                                                    (book.subject?.rawValue ?? (book.draft ? "草稿纸" : "笔记本"))
                                                        + "  ·  \(book.pages.count) 页"
                                                )
                                                .font(.subheadline).foregroundStyle(colors.ink.opacity(0.6))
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
                        Button(archived ? "返回书桌" : "旧版收藏", systemImage: archived ? "chevron.left" : "archivebox") {
                            archived.toggle()
                            subject = nil
                        }.font(.subheadline)
                    }
                }
                .frame(maxWidth: 1060).padding(.horizontal, wide ? 32 : 19).padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
        }
    }

    fileprivate func newBook() { editing = Book(name: "", draft: draft, subject: subject) }

    fileprivate func sectionTab(_ label: String, value: Bool) -> some View {
        Button {
            draft = value
        } label: {
            Text(label).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.82)
                .foregroundStyle(colors.ink.opacity(draft == value ? 1 : 0.50))
                .frame(minHeight: 44)
                .overlay(alignment: .bottomLeading) {
                    if draft == value { Capsule().fill(colors.accent).frame(width: 29, height: 3) }
                }
        }.buttonStyle(.plain).accessibilityAddTraits(draft == value ? .isSelected : [])
    }

    fileprivate var continueWriting: some View {
        let last = store.recent
        return Button {
            if let last { opened = last } else { newBook() }
        } label: {
            HStack(spacing: 18) {
                if let last {
                    NotebookMark(book: last, height: 94)
                        .rotationEffect(.degrees(-4))
                        .shadow(color: .black.opacity(0.07), radius: 5, y: 3)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(last == nil ? "开始书写" : "继续上次书写")
                        .font(.subheadline.weight(.medium)).foregroundStyle(colors.ink.opacity(0.62))
                    Text(last?.name.replacingOccurrences(of: " · 批注", with: "") ?? (draft ? "新建草稿纸" : "新建笔记本"))
                        .font(.title3.bold()).foregroundStyle(colors.ink).lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let last {
                        HStack(spacing: 7) {
                            Text("第 \(last.current+1) 页 / 共 \(last.pages.count) 页")
                            if last.pages[last.current].memo?.hasContent == true {
                                Image(systemName: "note.text").accessibilityLabel("有本页笔记")
                            }
                        }.font(.footnote.monospacedDigit()).foregroundStyle(colors.ink.opacity(0.65))
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: last == nil ? "plus" : "arrow.up.right")
                    .font(.system(size: 16, weight: .semibold)).frame(width: 38, height: 38)
                    .foregroundStyle(colors.contrast).background(colors.accent, in: Circle())
            }.padding(.horizontal, 21).frame(maxWidth: .infinity).frame(height: 144)
                .background(alignment: .bottomTrailing) {
                    Contours().stroke(colors.accent.opacity(0.105), lineWidth: 0.65)
                        .mask(
                            LinearGradient(
                                colors: [.clear, .clear, .black], startPoint: .leading, endPoint: .trailing)
                        )
                        .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
                .surfaceFinish(radius: 21, interactive: true).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    fileprivate func deskShortcuts(wide: Bool) -> some View {
        let layout = wide ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            shortcut("答题卡", "list.clipboard", wide) { making = true }
            Divider()
            shortcut(store.library.journal.active == nil ? "计时" : "计时中", "timer", wide) { timer = true }
            Divider()
            shortcut("资料库", "books.vertical", wide) { store.tab = .library }
        }.frame(height: wide ? 144 : 54).surfaceFinish(radius: 20)
    }

    fileprivate func shortcut(_ title: String, _ symbol: String, _ wide: Bool, perform: @escaping () -> Void)
        -> some View
    {
        Button(action: perform) {
            HStack(spacing: 6) {
                Image(systemName: symbol).frame(width: 23)
                if symbol == "timer", let session = store.library.journal.active {
                    TimelineView(
                        .animation(
                            minimumInterval: 1, paused: !session.running || store.tab != .desk || opened != nil)
                    ) { tick in
                        Text(clockText(session.effective(tick.date))).monospacedDigit()
                    }
                } else {
                    Text(title)
                }
                if wide {
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).opacity(0.45)
                }
            }.foregroundStyle(colors.icon)
                .font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.72)
                .padding(.horizontal, wide ? 18 : 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

// Static engraved curves, independent of scroll position and the display refresh rate.
private struct Contours: Shape {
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

private struct NotebookMark: View {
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
        }
        .frame(width: height * 0.735, height: height).clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.black.opacity(0.08), lineWidth: 0.7))
        .shadow(color: .black.opacity(0.11), radius: 3, y: 2).accessibilityHidden(true)
        .task(id: book.cover) {
            portrait = nil
            guard let name = book.cover else { return }
            let image = await CoverCache.shared.load(name)
            if !Task.isCancelled { portrait = image }
        }
    }
}
