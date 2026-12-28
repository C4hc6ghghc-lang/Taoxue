import SwiftUI
import UIKit

/// One presentation for every entry point. Changing the identity tears down
/// the old PencilKit views and their undo stacks before the new book is edited.
struct WritingSession: View {
    @EnvironmentObject private var store: Store
    var body: some View {
        Group {
            if let id = store.writingID, let binding = store.book(id) {
                #if DEBUG && targetEnvironment(simulator)
                    if UIDevice.current.userInterfaceIdiom == .pad
                        && ProcessInfo.processInfo.arguments.contains("-flowTest")
                    {
                        WideEditorFixture(book: binding).id(id)
                    } else {
                        Editor(book: binding).id(id)
                    }
                #else
                    Editor(book: binding).id(id)
                #endif
            } else {
                ProgressView()
            }
        }.modifier(TransferLayer(store: store)).modifier(ReceiveAlert(store: store, writing: true))
            .interactiveDismissDisabled().alert(
                "涛学", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })
            ) {
                Button("知道了") { store.error = nil }
            } message: {
                Text(store.error ?? "")
            }
    }
}

extension Editor {
    var backToShelf: some View {
        let origin: HomeArea = store.tab == .library ? .library : .desk
        return action(origin == .library ? "返回" : "书桌", "chevron.backward") { leave(origin) }
            .accessibilityIdentifier("editor.back")
            .accessibilityLabel(origin == .library ? "保存并返回资料库" : "保存并返回书桌")
    }

    func openSwitcher() {
        tray.close()
        checkpoint()
        if store.lastSaveOK { switching = true }
    }

    func finishSwitch() {
        guard let next = nextDocument else { return }
        nextDocument = nil
        guard next != book.id, let target = store.book(next)?.wrappedValue else { return }
        checkpoint()
        if store.lastSaveOK { store.resume(target) }
    }
}

struct BookSwitcher: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var colors
    let current: UUID
    let choose: (UUID) -> Void
    @State private var search = ""

    var body: some View {
        let sections = BookSelection(store.library, excluding: current, query: search)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    group("最近书写", books: sections.recent)
                    group(sections.searching ? "搜索结果" : "书桌上的其他本子", books: sections.others)
                }.padding(.horizontal, 20)
                if sections.others.isEmpty && sections.recent.isEmpty {
                    if sections.searching {
                        ContentUnavailableView.search(text: search)
                    } else {
                        ContentUnavailableView(
                            "暂时只有这一本", systemImage: "books.vertical",
                            description: Text("从书桌新建草稿或笔记，或从资料库开始批注，就能在这里切换。"))
                    }
                }
            }.background(colors.page.ignoresSafeArea()).scrollDismissesKeyboard(.immediately).searchable(
                text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "书名、学科或学校"
            ).navigationTitle("切换本子").navigationBarTitleDisplayMode(.inline).toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    @ViewBuilder private func group(_ heading: String, books: [Book]) -> some View {
        if !books.isEmpty {
            Text(heading).font(.subheadline.bold()).foregroundStyle(colors.ink.opacity(0.6)).padding(.top, 15)
                .padding(.bottom, 3)
            ForEach(books) { item in
                Button {
                    choose(item.id)
                    dismiss()
                } label: {
                    HStack(spacing: 15) {
                        NotebookMark(book: item, height: 54)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.displayTitle).font(.headline).lineLimit(2)
                            Text(item.positionLabel).font(.subheadline.monospacedDigit()).foregroundStyle(
                                colors.ink.opacity(0.64))
                        }.multilineTextAlignment(.leading)
                        Spacer(minLength: 2)
                        Image(systemName: "arrow.up.right").foregroundStyle(colors.accent)
                    }.padding(.vertical, 12).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Divider()
            }
        }
    }
}

// Present on the visible surface, including when a share wakes the editor.
struct ReceiveAlert: ViewModifier {
    @ObservedObject var store: Store
    let writing: Bool
    func body(content: Content) -> some View {
        let activeReceipt = Binding<TransferReceipt?>(
            get: { (store.writingID != nil) == writing ? store.received : nil },
            set: { replacement in if (store.writingID != nil) == writing { store.received = replacement } })
        return content.alert(item: activeReceipt) { receipt in
            if let book = receipt.book {
                return Alert(
                    title: Text("已收到笔记"), message: Text(receipt.message),
                    primaryButton: .default(Text("打开笔记")) { store.resume(book) },
                    secondaryButton: .cancel(Text("稍后")))
            }
            return Alert(
                title: Text("已收到资料"), message: Text(receipt.message),
                primaryButton: .default(Text("去资料库")) {
                    if writing { store.editorPresented.wrappedValue = false }
                    if store.writingID == nil { store.tab = .library }
                }, secondaryButton: .cancel(Text("稍后")))
        }
    }
}
