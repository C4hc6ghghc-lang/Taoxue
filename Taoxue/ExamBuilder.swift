import PhotosUI
import SwiftUI
import UIKit

struct ExamBuilder: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var colors
    @State private var subject: Subject = .math
    @State private var name = "数学答题卡"
    @State private var rules = ExamPlan.example(.math)
    @State private var selected = 0
    @State private var question = "16"
    @State private var photo: PhotosPickerItem?
    @State private var picking = false
    @State private var pictures: [Int: Element] = [:]
    @State private var error = ""
    @State private var loading = false
    @State private var kind: ResponseKind = .single
    @State private var rangeText = ""
    @State private var area = ""
    @State private var score = ""
    @FocusState private var typing: Bool
    var create: (Book) -> Void
    private var result: Result<Book, Error> {
        Result {
            try ExamPlan.make(
                rules, title: name.isEmpty ? subject.rawValue + "答题卡" : name,
                subject: subject, pictures: pictures)
        }
    }
    var body: some View {
        let draft = result
        return NavigationStack {
            GeometryReader { geo in
                if geo.size.width > 730 {
                    HStack(spacing: 0) {
                        inputs.frame(width: geo.size.width * 0.5)
                        preview(draft).padding(18)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 16) {
                            inputsBody
                            preview(draft).frame(minHeight: 415)
                        }.padding(16)
                    }
                }
            }
            .background(colors.page.ignoresSafeArea())
            .navigationTitle("制作答题卡").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("生成并书写") {
                        if case .success(let book) = draft {
                            create(book)
                            dismiss()
                        }
                    }.disabled((try? draft.get()) == nil || loading)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("收起键盘") { typing = false }
                }
            }
        }
        .interactiveDismissDisabled(loading)
        .sheet(isPresented: $picking) {
            LibraryView(insert: { citation in
                if case let .element(e) = citation, e.isImage, let key = number {
                    pictures[key] = e
                    error = ""
                } else {
                    error = "请选择「框选局部」或「当前页」。"
                }
                picking = false
            })
        }
        .onChange(of: photo) { _, item in
            guard let item, let key = number else { return }
            loading = true
            Task {
                defer {
                    loading = false
                    photo = nil
                }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self) else { throw Failure.format }
                    pictures[key] = try await Task.detached {
                        let file = try Disk.put(data, "img")
                        guard let image = PagePreview.image(Disk.url(file), limit: 600) else {
                            throw Failure.format
                        }
                        return Element(
                            kind: .photo, value: file, width: image.size.width, height: image.size.height)
                    }.value
                    error = ""
                } catch { self.error = error.localizedDescription }
            }
        }.onChange(of: rules) { _, _ in selected = 0 }
    }
    private var number: Int? {
        guard let n = Int(question), (1...300).contains(n) else { return nil }
        return n
    }
    private var inputs: some View {
        ScrollView { inputsBody.padding(16) }
    }
    private var inputsBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("试卷标题", text: $name).font(.title3.bold()).focused($typing)
            HStack {
                Menu {
                    ForEach(ExamPlan.subjects, id: \.self) { s in
                        Button(s.rawValue + "示例") {
                            subject = s
                            name = s.rawValue + "答题卡"
                            rules = ExamPlan.example(s)
                            pictures = [:]
                        }
                    }
                } label: {
                    Label(subject.rawValue + "示例", systemImage: "doc.text")
                }
                Spacer()
                Menu("我的模板") {
                    let templates = store.library.books.filter { $0.examDirections != nil }
                    if templates.isEmpty { Text("生成后自动保留模板") }
                    ForEach(templates) { b in
                        Button(b.name) {
                            subject = b.subject ?? .math
                            name = b.name
                            rules = b.examDirections ?? ""
                            pictures = [:]
                            for page in b.pages {
                                let blocks = page.paper.exam?.blocks.filter { $0.picture } ?? []
                                for e in page.objects where e.isImage {
                                    if let n = blocks.first(where: { e.y >= $0.top && e.y < $0.top + $0.height })?
                                        .first
                                    {
                                        var copy = e
                                        copy.id = UUID()
                                        pictures[n] = copy
                                    }
                                }
                            }
                        }
                    }
                }
            }.font(.subheadline)
            Text("题目分布").font(.headline)
            TextEditor(text: $rules).focused($typing).frame(height: 114).padding(9)
                .scrollContentBackground(.hidden).background(colors.bar, in: RoundedRectangle(cornerRadius: 15))
            Text("每段用逗号或换行隔开。例如「1-8 单选 5分，9 填空，10 解答半页」。").font(.footnote).foregroundStyle(.secondary)
            DisclosureGroup("逐项添加题型") {
                VStack(spacing: 12) {
                    HStack {
                        TextField("题号，如 9-12", text: $rangeText).focused($typing)
                        Picker("题型", selection: $kind) {
                            ForEach(ResponseKind.allCases, id: \.self) { k in Text(k.rawValue).tag(k) }
                        }.labelsHidden()
                    }
                    HStack {
                        TextField("每题分值", text: $score).keyboardType(.numberPad).focused($typing)
                        Picker("区域", selection: $area) {
                            ForEach(["", "四分之一页", "三分之一页", "半页", "一页"], id: \.self) { s in
                                Text(s.isEmpty ? "自动留白" : s).tag(s)
                            }
                        }.labelsHidden()
                    }
                    Button("追加", systemImage: "plus") {
                        rules +=
                            (rules.isEmpty ? "" : "，") + rangeText + " " + kind.rawValue + area
                            + (score.isEmpty ? "" : " " + score + "分")
                        rangeText = ""
                        typing = false
                    }.disabled(rangeText.isEmpty)
                }.padding(.vertical, 10)
            }
            Divider()
            HStack {
                Text("为第").font(.subheadline)
                TextField("题号", text: $question).keyboardType(.numberPad).focused($typing).textFieldStyle(
                    .roundedBorder
                ).frame(width: 62)
                Text("题配图").font(.subheadline)
                if loading { ProgressView() }
            }
            HStack {
                PhotosPicker(selection: $photo, matching: .images) { Label("相册", systemImage: "photo") }
                Button("从资料截题", systemImage: "crop") { picking = true }
            }.font(.subheadline).disabled(number == nil || loading)
            ForEach(pictures.keys.sorted(), id: \.self) { key in
                HStack {
                    Text("第 \(key) 题已配图")
                    Spacer()
                    Button("移除") { pictures[key] = nil }
                }
            }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Text("生成后从「更多」打印、导出 PDF。模板会保留在这本笔记里。").font(.footnote).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private func preview(_ draft: Result<Book, Error>) -> some View {
        switch draft {
        case .failure(let problem):
            ContentUnavailableView(
                "请调整题目分布", systemImage: "pencil", description: Text(problem.localizedDescription))
        case .success(let b):
            let i = min(selected, b.pages.count - 1)
            let page = b.pages[i]
            VStack(spacing: 12) {
                HStack {
                    Button("上一页") { selected = i - 1 }.disabled(i == 0)
                    Spacer()
                    Text("A4 · \(i+1) / \(b.pages.count)").font(.subheadline.monospacedDigit())
                    Spacer()
                    Button("下一页") { selected = i + 1 }.disabled(i + 1 >= b.pages.count)
                }
                ExamPreview(page: page, files: store.library.files).aspectRatio(210.0 / 297, contentMode: .fit)
                    .shadow(color: .black.opacity(0.09), radius: 9, y: 5)
            }
        }
    }
}
private struct ExamPreview: UIViewRepresentable {
    let page: Leaf
    let files: [Material]
    func makeUIView(context: Context) -> Backing { Backing() }
    func updateUIView(_ view: Backing, context: Context) {
        view.isPreview = true
        view.contentMode = .redraw
        view.refresh(page, files, nil)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Backing, context: Context) -> CGSize? {
        let scale = min((proposal.width ?? 300) / page.paper.width, (proposal.height ?? 1000) / page.paper.height)
        return CGSize(width: page.paper.width * scale, height: page.paper.height * scale)
    }
}
