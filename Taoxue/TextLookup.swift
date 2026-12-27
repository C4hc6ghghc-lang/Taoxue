import PDFKit
import SwiftUI

struct Passage: Identifiable {
    let place: TextLocation
    let excerpt: TextExcerpt
    var id: Int { place.id }
}

// Each query has one worker, a private PDFDocument and a small set of results.
// Text is scoped to a single page and never enters the library or a disk cache.
actor TextLookup {
    private let file: URL
    private let term: String
    private let plan: [TextLocation]
    private var current: PDFDocument?
    private var checked = 0
    private var reads = 0
    private var hasText = false
    private var unreadable = 0
    private var hits: [Int: TextExcerpt] = [:]
    private var absent = Set<Int>()
    struct Batch {
        let checked: Int
        let total: Int
        let hits: [Passage]
        let hasText: Bool
        let failed: Int
    }

    init(_ file: URL, term: String, in book: Book?, count: Int) {
        self.file = file
        self.term = term
        plan =
            book.map(TextLocation.locations(in:))
            ?? (0..<max(0, count)).map { TextLocation(source: $0, target: nil) }
    }

    func next() throws -> Batch {
        var results = [Passage]()
        let begin = ContinuousClock.now
        let batch = Performance.constrained ? 8 : 24
        for _ in 0..<batch {
            guard checked < plan.count else { break }
            try Task.checkCancellation()
            let place = plan[checked]
            checked += 1
            if !absent.contains(place.source) && hits[place.source] == nil {
                if current == nil {
                    guard let pdf = PDFDocument(url: file), !pdf.isLocked else { throw Failure.format }
                    current = pdf
                    reads = 0
                }
                autoreleasepool {
                    guard let pdf = current, place.source >= 0, place.source < pdf.pageCount,
                        let page = pdf.page(at: place.source)
                    else {
                        unreadable += 1
                        return
                    }
                    reads += 1
                    if let text = page.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        hasText = true
                        if let found = TextExcerpt(text: text, term: term) {
                            hits[place.source] = found
                            return
                        }
                    }
                    absent.insert(place.source)
                }
                if reads >= 128 { current = nil }
            }
            if let excerpt = hits[place.source] { results.append(Passage(place: place, excerpt: excerpt)) }
            if begin.duration(to: .now) > .milliseconds(130) { break }
        }
        return Batch(checked: checked, total: plan.count, hits: results, hasText: hasText, failed: unreadable)
    }
}

struct PassageResults: View {
    let file: URL
    let book: Book?
    let count: Int
    let term: String
    let open: (TextLocation) -> Void
    @Environment(\.palette) private var colors
    @State private var results = [Passage]()
    @State private var progress: TextLookup.Batch?
    @State private var finished = false
    @State private var stopped = false
    @State private var error = ""
    @State private var lastQuery = ""
    @State private var run = 0
    private var text: String { term.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Group {
            if text.isEmpty {
                ContentUnavailableView(
                    "查找正文", systemImage: "text.magnifyingglass",
                    description: Text("输入题目中的几个字。可搜索 PDF 文字，扫描图片和手写笔迹请用书签或页码定位。"))
            } else if !error.isEmpty {
                ContentUnavailableView("无法查找", systemImage: "doc.badge.ellipsis", description: Text(error))
            } else {
                VStack(spacing: 0) {
                    status
                    if results.isEmpty && (finished || stopped) {
                        if stopped {
                            ContentUnavailableView("已停止查找", systemImage: "pause.circle")
                        } else if progress?.total == 0 {
                            ContentUnavailableView("本册没有原文页", systemImage: "doc")
                        } else if progress?.hasText != true && progress?.failed == 0 {
                            ContentUnavailableView(
                                "没有可搜索的文字", systemImage: "doc.viewfinder",
                                description: Text("扫描图片可能没有文字层。试试页码或书签。"))
                        } else {
                            ContentUnavailableView.search(text: text)
                        }
                    } else {
                        List(results) { item in
                            Button {
                                open(item.place)
                            } label: {
                                hit(item)
                            }.buttonStyle(.plain)
                        }.listStyle(.plain).scrollDismissesKeyboard(.interactively)
                    }
                }
            }
        }.task(id: SearchKey(file: file, term: text, run: run)) { await search() }.onDisappear {
            stopped = true
        }
    }

    private struct SearchKey: Equatable {
        var file: URL
        var term: String
        var run: Int
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "text.magnifyingglass").foregroundStyle(colors.accent)
                Text("找到 \(results.count) 页").font(.subheadline.weight(.semibold))
                Spacer()
                if stopped {
                    Button("重新查找") { run += 1 }.frame(minHeight: 44)
                } else if !finished {
                    if let progress {
                        Text("\(progress.checked) / \(progress.total)").monospacedDigit().lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    Button("停止") { stopped = true }.frame(minHeight: 44)
                }
            }.font(.footnote).frame(minHeight: 44)
            if !finished && !stopped {
                if let progress, progress.total > 0 {
                    ProgressView(value: Double(progress.checked), total: Double(progress.total))
                } else {
                    ProgressView()
                }
            }
            if let failed = progress?.failed, failed > 0 {
                Text("\(failed) 页未能读取").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 18).padding(.bottom, 5)
    }

    private func hit(_ match: Passage) -> some View {
        let snippet = match.excerpt
        var word = AttributedString(snippet.word)
        word.backgroundColor = Color.yellow.opacity(0.38)
        word.font = Font.body.bold()
        let content = AttributedString(snippet.before) + word + AttributedString(snippet.after)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("第 \(String(match.id + 1)) 页").font(.subheadline.weight(.semibold)).foregroundStyle(
                        colors.accent)
                    if match.id != match.place.source {
                        Text("原文 \(String(match.place.source + 1))").font(.caption).foregroundStyle(
                            .secondary)
                    }
                }
                Text(content).font(.body).multilineTextAlignment(.leading).lineLimit(3)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.up.right").font(.subheadline).foregroundStyle(colors.accent)
        }.padding(.vertical, 7).contentShape(Rectangle())
    }

    @MainActor private func search() async {
        let requested = text
        lastQuery = requested
        stopped = false
        progress = nil
        error = ""
        finished = false
        results = []
        guard !requested.isEmpty else { return }
        do {
            try await Task.sleep(for: .milliseconds(380))
            guard !stopped else { return }
            let worker = TextLookup(file, term: requested, in: book, count: count)
            var pending = [Passage]()
            var last = ContinuousClock.now
            repeat {
                let batch = try await worker.next()
                try Task.checkCancellation()
                guard requested == lastQuery && !stopped else { return }
                pending += batch.hits
                let done = batch.checked >= batch.total
                if progress == nil || done || last.duration(to: .now) >= .milliseconds(150) {
                    results.append(contentsOf: pending)
                    pending.removeAll(keepingCapacity: true)
                    progress = batch
                    last = .now
                }
                if done {
                    finished = true
                    return
                }
                if Performance.constrained {
                    try await Task.sleep(for: .milliseconds(28))
                } else {
                    await Task.yield()
                }
            } while !stopped
        } catch is CancellationError {} catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
