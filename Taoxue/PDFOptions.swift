import SwiftUI

struct PDFRequest: Identifiable {
    let id = UUID()
    let book: Book
    let printNow: Bool
}
struct PDFDelivery {
    let url: URL
    let printNow: Bool
}

extension Editor {
    func choosePDF(_ target: Book, printNow: Bool = false) {
        tray.close()
        checkpoint()
        guard store.lastSaveOK, let saved = store.book(target.id)?.wrappedValue else { return }
        pdfRequest = PDFRequest(book: saved, printNow: printNow)
    }
    func deliverPDF() {
        guard let delivery = pdfDelivery else { return }
        pdfDelivery = nil
        if delivery.printNow {
            store.printDocument(delivery.url, temporary: true)
        } else {
            store.presentShare([delivery.url], temporary: true)
        }
    }
}

struct PDFOptions: View {
    @EnvironmentObject private var store: Store
    @Environment(\.palette) private var colors
    @Environment(\.dismiss) private var dismiss
    let request: PDFRequest
    let publish: (PDFDelivery) -> Void
    @State private var choice: OutputRange
    @State private var problem = ""
    @State private var tracker: Progress?
    @State private var work: Task<URL, Error>?
    @State private var cancelling = false
    @FocusState private var enteringRange: Bool

    init(request: PDFRequest, publish: @escaping (PDFDelivery) -> Void) {
        self.request = request
        self.publish = publish
        var initial = OutputRange(request.book)
        #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-switchTest") {
                initial.scope = .span
                initial.includeNotes = true
            }
        #endif
        self._choice = State(initialValue: initial)
    }
    private var book: Book { request.book }
    private var selected: ClosedRange<Int>? { choice.indices(in: book) }
    private var hasNotes: Bool {
        guard let range = selected else { return false }
        return book.pages[range].contains { $0.memo?.hasContent == true }
    }
    private var action: String { request.printNow ? "打印" : "导出 PDF" }
    private var description: String {
        guard let range = selected else { return "请填 1 到 \(book.pages.count) 之间的页码，结束页不能小于起始页。" }
        if range.count == 1 { return "第 \(range.lowerBound + 1) 页" }
        return "第 \(range.lowerBound + 1) – \(range.upperBound + 1) 页 · 共 \(range.count) 页"
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    preview
                    if let tracker {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(cancelling ? "正在取消…" : "正在生成 PDF…").font(.headline)
                            ProgressView(tracker)
                        }.padding(16).surfaceFinish()
                    } else {
                        if book.pages.count > 1 {
                            Picker("页码范围", selection: $choice.scope) {
                                ForEach(OutputScope.allCases, id: \.self) { scope in
                                    Text(scope.rawValue).tag(scope)
                                }
                            }.pickerStyle(.segmented)
                        }
                        if choice.scope == .span {
                            HStack(spacing: 12) {
                                pageField("起始页", text: $choice.first)
                                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                                pageField("结束页", text: $choice.last)
                            }.focused($enteringRange)
                        }
                        if hasNotes {
                            VStack(alignment: .leading, spacing: 9) {
                                Toggle("包含本页笔记", isOn: $choice.includeNotes).font(.headline).tint(
                                    colors.accent)
                                Text(
                                    choice.includeNotes
                                        ? "手写笔记接在原页旁边，收起的接纸也会包含。文字笔记紧跟对应页，按 A4 自动分页。"
                                        : "只保留正文和上面的批注。页边手写、文字笔记和独立草稿都不包含。"
                                ).font(.footnote).foregroundStyle(colors.ink.opacity(0.68))
                            }.padding(16).surfaceFinish(radius: 19)
                        }
                        if !problem.isEmpty { Text(problem).font(.subheadline).foregroundStyle(.red) }
                        Button {
                            enteringRange = false
                            start()
                        } label: {
                            Label(action, systemImage: request.printNow ? "printer" : "square.and.arrow.up")
                                .font(.headline).frame(maxWidth: .infinity, minHeight: 40)
                        }.buttonStyle(TaoButton(selected: true)).disabled(selected == nil)
                    }
                }.padding(20).frame(maxWidth: 540).frame(maxWidth: .infinity)
            }.scrollDismissesKeyboard(.interactively).background(colors.page.ignoresSafeArea())
                .navigationTitle(request.printNow ? "打印设置" : "批注 PDF").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") {
                            if let work {
                                cancelling = true
                                work.cancel()
                            } else {
                                dismiss()
                            }
                        }.disabled(cancelling)
                    }
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("完成") { enteringRange = false }
                    }
                }
        }.interactiveDismissDisabled(work != nil).onDisappear { work?.cancel() }
    }

    private func pageField(_ title: String, text: Binding<String>) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            TextField("", text: text).keyboardType(.numberPad).monospacedDigit().multilineTextAlignment(
                .center
            ).accessibilityLabel(title).frame(minHeight: 44)
        }.padding(.horizontal, 10).background(
            colors.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }

    private var preview: some View {
        let range = selected
        let index = range?.lowerBound ?? book.current
        let sheet = book.pages[index]
        let layout = PrintedSheet(sheet, includeNotes: choice.includeNotes)
        return VStack(spacing: 10) {
            GeometryReader { view in
                let ratio = layout.bounds.width / max(1, layout.bounds.height)
                let height = max(1, min(122, (view.size.width - 6) / max(0.01, ratio)))
                HStack(spacing: 2) {
                    if let note = layout.note, let margin = layout.margin, layout.page.minX > 0 {
                        SheetPreview(sheet: note, height: height, pageRatio: margin.width / margin.height)
                    }
                    SheetPreview(
                        sheet: sheet, height: height, pageRatio: layout.page.width / layout.page.height)
                    if let note = layout.note, let margin = layout.margin, layout.page.minX == 0 {
                        SheetPreview(sheet: note, height: height, pageRatio: margin.width / margin.height)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }.frame(height: 130).padding(.vertical, 4).accessibilityHidden(true)
            Text(book.displayTitle).font(.headline).lineLimit(1).truncationMode(.middle)
            Text(description).font(.subheadline.monospacedDigit()).foregroundStyle(
                range == nil ? Color.red : colors.ink.opacity(0.65))
            if layout.text != nil {
                Label("含文字附页", systemImage: "doc.text").font(.footnote).foregroundStyle(colors.accent)
            }
        }.frame(maxWidth: .infinity)
    }

    private func start() {
        guard work == nil, let range = selected else { return }
        store.flush()
        guard store.lastSaveOK, let saved = store.book(book.id)?.wrappedValue,
            saved.pages.count == book.pages.count,
            zip(saved.pages[range], book.pages[range]).allSatisfy({ $0.id == $1.id })
        else {
            problem = "页面已变动或尚未保存，请返回书写页确认保存后重试。"
            return
        }
        let plan = PDFPlan(indices: range, includeNotes: choice.includeNotes && hasNotes)
        let snapshot = store.library
        let progress = Progress(totalUnitCount: Int64(range.count))
        tracker = progress
        problem = ""
        cancelling = false
        store.exports += 1
        let job = Task.detached(priority: .userInitiated) {
            try StudyPDF.write(saved, in: snapshot, plan: plan) { count in
                let stride = max(1, range.count / 160)
                if count % stride == 0 || count == range.count { progress.completedUnitCount = Int64(count) }
            }
        }
        work = job
        Task { @MainActor in
            defer {
                store.exports -= 1
                work = nil
                tracker = nil
                cancelling = false
            }
            do {
                let url = try await job.value
                if job.isCancelled {
                    Disk.cleanupTemporary([url])
                    return
                }
                publish(PDFDelivery(url: url, printNow: request.printNow))
                dismiss()
            } catch is CancellationError {
                // Keep the chosen range for a smaller retry.
            } catch { problem = "无法生成 PDF。\(error.localizedDescription)" }
        }
    }
}
