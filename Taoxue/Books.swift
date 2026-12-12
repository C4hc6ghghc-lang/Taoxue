import PhotosUI
import SwiftUI
import UIKit

struct BookShelf: View {
    @EnvironmentObject var store: Store
    @State private var archived = false
    @State private var editing: Book?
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
            ScrollView {
                VStack(spacing: 20) {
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
                        Button(archived ? "返回书桌" : "归档", systemImage: "archivebox") { archived.toggle() }
                    }.font(.subheadline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 146, maximum: 230), spacing: 20)], spacing: 26)
                    {
                        if !archived {
                            Button {
                                editing = Book(name: "", draft: draft, subject: subject)
                            } label: {
                                VStack(spacing: 12) {
                                    Image(systemName: "plus").font(.largeTitle.weight(.thin))
                                    Text(draft ? "新建草稿纸" : "新建笔记本").font(.subheadline)
                                }.frame(maxWidth: .infinity).frame(height: 193)
                                    .background(Color.sea.opacity(0.045))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 15).stroke(
                                            Color.sea.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                                    )
                            }
                        }
                        ForEach(books) { book in
                            VStack(alignment: .leading, spacing: 6) {
                                Button {
                                    opened = book
                                } label: {
                                    Cover(book: book)
                                }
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
                }.padding(22)
            }.navigationTitle("涛学")
                .toolbar {
                    Button("完整备份", systemImage: "externaldrive.badge.plus") { store.export(nil) }
                }
                .sheet(item: $editing) { book in
                    BookForm(book: book) { result in
                        if let b = store.book(result.id) {
                            b.wrappedValue = result
                        } else {
                            store.library.books.insert(result, at: 0)
                            store.use(result.name, kind: .newPage)
                        }
                        draft = result.draft
                        archived = result.archived
                        subject = nil
                    }
                }
                .fullScreenCover(item: $opened) { b in
                    if let binding = store.book(b.id) { Editor(book: binding) }
                }
        }
    }
}
struct Cover: View {
    let book: Book
    var body: some View {
        ZStack {
            if let name = book.cover, let image = UIImage(contentsOfFile: Disk.url(name).path) {
                GeometryReader { g in
                    Image(uiImage: image).resizable().scaledToFill().frame(
                        width: g.size.width, height: g.size.height)
                }
            } else {
                LinearGradient(
                    colors: book.draft
                        ? [Color.sea, Color(uiColor: UIColor(rgb: 0x0C454D))]
                        : [Color(uiColor: UIColor(rgb: 0x536FAD)), Color(uiColor: UIColor(rgb: 0x182F58))],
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
        }.frame(height: 193).clipShape(RoundedRectangle(cornerRadius: 12)).shadow(
            color: .black.opacity(0.12), radius: 7, y: 5)
    }
}
struct BookForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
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
                }
                Toggle("归档", isOn: $book.archived)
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
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @Binding var book: Book
    @State private var pending: Leaf?
    var body: some View {
        NavigationStack {
            List {
                ForEach(book.pages) { p in
                    if let i = book.pages.firstIndex(where: { $0.id == p.id }) {
                        HStack {
                            Button("\(i+1)") {
                                book.current = i
                                dismiss()
                            }
                            .buttonStyle(.bordered).tint(i == book.current ? Color.sea : .gray)
                            TextField(
                                "第 \(i+1) 页", text: Binding(get: { p.title }, set: { book.pages[i].title = $0 }))
                            Button {
                                book.pages[i].star.toggle()
                            } label: {
                                Image(systemName: p.star ? "bookmark.fill" : "bookmark")
                            }.buttonStyle(.borderless)
                            if book.draft {
                                Menu {
                                    ForEach(store.library.books.filter { !$0.draft }) { target in
                                        Button(target.name) {
                                            if let dest = store.book(target.id) {
                                                dest.wrappedValue.pages.append(p)
                                                remove(p)
                                            }
                                        }
                                    }
                                    Button("转入新笔记本") {
                                        store.library.books.append(
                                            Book(name: book.name, draft: false, subject: book.subject, pages: [p]))
                                        remove(p)
                                    }
                                } label: {
                                    Image(systemName: "book.closed")
                                }
                            }
                        }.swipeActions { Button("删除", role: .destructive) { pending = p } }
                    }
                }.onMove { from, to in
                    let active = book.pages[book.current].id
                    book.pages.move(fromOffsets: from, toOffset: to)
                    book.current = book.pages.firstIndex { $0.id == active } ?? 0
                }
            }.navigationTitle("目录与书签").toolbar {
                EditButton()
                Button("完成") { dismiss() }
            }.alert(
                "删除此页？", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                presenting: pending
            ) { p in
                Button("删除", role: .destructive) { remove(p) }
                Button("取消", role: .cancel) {}
            }
        }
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
