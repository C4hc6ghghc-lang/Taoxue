import PhotosUI
import SwiftUI
import UIKit

struct ExamBuilder: View {
    @Environment(\.taoStyle) private var style
    private enum Source { case examples, templates }
    @State private var source: Source?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var colors
    @State private var subject: Subject = .math
    @State private var name = "数学答题卡"
    @State private var rules = ExamPlan.example(.math)
    @State private var selected = 0
    @State private var landscape = true
    @State private var showPreview = false
    @State private var magnification: Double = 1.0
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
                subject: subject, pictures: pictures, wide: landscape)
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
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }.buttonStyle(.plain).accessibilityLabel("取消")
                }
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
        .fullScreenCover(isPresented: $showPreview) {
            if case .success(let b) = draft {
                let i = min(selected, b.pages.count - 1)
                let page = b.pages[i]
                NavigationStack {
                    ScrollView([.horizontal, .vertical]) {
                        ExamPreview(page: page, files: store.library.files)
                            .frame(
                                width: page.paper.width * magnification, height: page.paper.height * magnification
                            )
                            .padding(16)
                    }.background(Color.gray.opacity(0.12))
                        .navigationTitle("第 \(i+1) 面 / 共 \(b.pages.count) 面").navigationBarTitleDisplayMode(
                            .inline
                        )
                        .toolbar { Button("完成") { showPreview = false } }
                        .safeAreaInset(edge: .bottom) {
                            HStack {
                                Button("上一面") { selected = i - 1 }.disabled(i == 0)
                                Slider(value: $magnification, in: 0.35...1.8).accessibilityLabel("放大预览")
                                Button("下一面") { selected = i + 1 }.disabled(i + 1 >= b.pages.count)
                            }.padding().background(.regularMaterial)
                        }
                }
            }
        }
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
    @ViewBuilder private var examples: some View {
        ForEach(ExamPlan.subjects, id: \.self) { s in
            Button(s.rawValue + "示例") {
                source = nil
                subject = s
                name = s.rawValue + "答题卡"
                rules = ExamPlan.example(s)
                pictures = [:]
            }
        }
    }
    @ViewBuilder private var templates: some View {
        let templates = store.library.books.filter { $0.examDirections != nil }
        if templates.isEmpty { Text("生成后自动保留模板") }
        ForEach(templates) { b in
            Button(b.name) {
                source = nil
                subject = b.subject ?? .math
                landscape = b.pages.first?.paper.exam?.red?.wide ?? false
                name = b.name
                rules = b.examDirections ?? ""
                pictures = [:]
                for page in b.pages {
                    for e in page.objects where e.isImage {
                        if let n = e.questionNumber {
                            var copy = e
                            copy.id = UUID()
                            pictures[n] = copy
                        }
                    }
                }
            }
        }
    }
    private var templateControls: some View {
        VStack(spacing: 6) {
            if style == .simple {
                HStack {
                    Button(subject.rawValue + "示例", systemImage: "doc.text") {
                        source = source == .examples ? nil : .examples
                    }.buttonStyle(TaoButton(selected: source == .examples))
                    Spacer()
                    Button("我的模板", systemImage: "square.stack") {
                        source = source == .templates ? nil : .templates
                    }.buttonStyle(TaoButton(selected: source == .templates))
                }
                if source == .examples { InlineGrid(minimum: 96) { examples } }
                if source == .templates { InlineGrid { templates } }
            } else {
                HStack {
                    Menu {
                        examples
                    } label: {
                        Label(subject.rawValue + "示例", systemImage: "doc.text")
                    }
                    Spacer()
                    Menu("我的模板") { templates }
                }
            }
        }.font(.subheadline)
    }
    private var inputsBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("山东高考 · 红版", systemImage: "rectangle.split.2x1").font(.headline)
                    .foregroundStyle(Color(red: 0.78, green: 0.13, blue: 0.14))
                Spacer()
                Text("模拟练习").font(.caption).foregroundStyle(.secondary)
            }
            Picker("印刷规格", selection: $landscape) {
                Text(subject == .chinese ? "A3 横版三栏" : "A3 横版双栏").tag(true)
                Text("A4 单栏").tag(false)
            }.pickerStyle(.segmented).onChange(of: landscape) { _, _ in selected = 0 }
            TextField("试卷标题", text: $name).font(.title3.bold()).focused($typing)
            templateControls
            Text("题目分布").font(.headline)
            TextEditor(text: $rules).focused($typing).frame(height: 114).padding(9)
                .scrollContentBackground(.hidden).background(colors.bar, in: RoundedRectangle(cornerRadius: 15))
            Text("每段用逗号分开。横版的「一页」占一栏，「作文一页」生成 1200 格。").font(.footnote).foregroundStyle(.secondary)
            DisclosureGroup("逐项添加题型") {
                VStack(spacing: 12) {
                    if style == .simple {
                        HStack {
                            TextField("题号，如 9-12", text: $rangeText).focused($typing)
                            TextField("每题分值", text: $score).keyboardType(.numberPad).focused($typing)
                        }.textFieldStyle(.roundedBorder)
                        ChoiceStrip(choices: ResponseKind.allCases, selection: $kind) { $0.rawValue }
                            .accessibilityLabel("题型")
                        ChoiceStrip(choices: ["", "四分之一页", "三分之一页", "半页", "一页"], selection: $area) {
                            $0.isEmpty ? "自动留白" : $0
                        }.accessibilityLabel("区域")
                    } else {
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
            Text(
                style == .simple
                    ? "生成后点「功能」里的「导出」，就能打印或存为 PDF。模板保留在笔记里。"
                    : "生成后从「更多」打印、导出 PDF。模板会保留在这本笔记里。"
            ).font(.footnote).foregroundStyle(.secondary)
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
                    Text((landscape ? "A3" : "A4") + " · \(i+1) / \(b.pages.count)").font(
                        .subheadline.monospacedDigit())
                    Spacer()
                    Button("下一页") { selected = i + 1 }.disabled(i + 1 >= b.pages.count)
                }
                ExamPreview(page: page, files: store.library.files).aspectRatio(
                    landscape ? 420.0 / 297 : 210.0 / 297, contentMode: .fit
                )
                .shadow(color: .black.opacity(0.09), radius: 9, y: 5)
                .onTapGesture { showPreview = true }
                Button("放大预览", systemImage: "arrow.up.left.and.arrow.down.right") { showPreview = true }.font(
                    .subheadline)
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
