import Charts
import SwiftUI
import UIKit

extension Store {
    func use(_ name: String, kind: Usage, count: Int = 1) {
        guard library.journal.active?.running == true else { return }
        library.journal.active?.events.append(ActivityLog(when: .now, name: name, kind: kind, count: count))
    }
    func time(_ change: (inout Journal) -> Void) {
        change(&library.journal)
        notify()
        flush()
    }
}
struct TimerPanel: View {
    @EnvironmentObject var store: Store
    @State private var subject = Subject.math
    @State private var name = ""
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                if let current = store.library.journal.active {
                    Section(current.subject.rawValue + " · " + current.task) {
                        TimelineView(.animation(minimumInterval: 1, paused: !current.running)) { tick in
                            Text(clockText(current.effective(tick.date))).monospacedDigit().font(
                                .largeTitle.bold())
                        }
                        Button(current.running ? "暂停" : "继续") { store.time { $0.toggle(.now) } }
                    }
                    if !current.task.isEmpty {
                        Button("完成任务并结束") { finish(true) }
                    }
                    Button("结束计时") { finish(false) }
                } else {
                    Picker("学科", selection: $subject) {
                        ForEach(Subject.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.formChoices()
                    TextField("本次学习任务", text: $name)
                    Button("开始学习", systemImage: "play.fill") {
                        store.time { $0.begin(subject, task: name, at: .now) }
                        dismiss()
                    }
                }
                Toggle("锁屏学习提醒", isOn: $store.library.preferences.remind)
                    .onChange(of: store.library.preferences.remind) { _, _ in store.notify() }
            }.navigationTitle("学习计时").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("关闭") { dismiss() } }
        }.presentationDetents([.medium, .large])
    }
    func finish(_ completed: Bool) {
        store.time { $0.stop(.now, completed: completed) }
        dismiss()
    }
}
struct LogForm: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var item: Study
    @State var start: Date
    @State var end: Date
    @State private var message = ""
    init(item: Study) {
        self._item = State(initialValue: item)
        self._start = State(initialValue: item.start)
        self._end = State(initialValue: item.end ?? .now)
    }
    var body: some View {
        NavigationStack {
            Form {
                Picker("学科", selection: $item.subject) {
                    ForEach(Subject.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.formChoices()
                TextField("任务", text: $item.task)
                Toggle("已完成", isOn: $item.completed)
                DatePicker("开始", selection: $start, in: ...Date.now)
                DatePicker("结束", selection: $end, in: ...Date.now)
                if item.spans.count > 1 { Text("修改起止时间将按比例调整原专注与暂停时段。").font(.footnote) }
                Text(message).foregroundStyle(.red)
            }.navigationTitle(item.end == nil ? "补录" : "修改学习记录")
                .toolbar {
                    Button("保存") {
                        do {
                            var result = item
                            if item.end == nil {
                                result.start = start
                                result.end = end
                                result.spans = [Span(start: start, end: end)]
                            } else if start != item.start || end != item.end {
                                try result.retime(start: start, end: end)
                            }
                            var journal = store.library.journal
                            try journal.record(result, now: .now)
                            store.library.journal = journal
                            store.flush()
                            dismiss()
                        } catch { message = error.localizedDescription }
                    }
                }
        }
    }
}
extension Subject {
    var color: Color {
        switch self {
        case .chinese: .orange
        case .math: .teal
        case .english: .indigo
        case .physics: .cyan
        case .chemistry: .pink
        case .biology: .green
        }
    }
}
struct DayPoint: Identifiable {
    var id: Date
    var seconds: Double
}
struct Statistics: View {
    @Environment(\.taoStyle) private var style
    @Environment(\.palette) private var colors
    @EnvironmentObject var store: Store
    @State private var period = 0
    @State private var editing: Study?
    @State private var report = ""
    @State private var summary = false
    @State private var timer = false
    private var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }
    var body: some View {
        NavigationStack {
            TimelineView(
                .animation(
                    minimumInterval: store.library.journal.active?.running == true ? 10 : 60,
                    paused: store.tab != .statistics)
            ) { tick in
                let now = tick.date
                let range = calendar.dateInterval(
                    of: [Calendar.Component.day, .weekOfYear, .month][period], for: now)!
                let stats = store.library.journal.report(range, now: now)
                let daily = days(now)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if style == .simple {
                            HStack(spacing: 8) {
                                Text("学习统计").font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.7)
                                Spacer()
                                BarButton("计时", "timer") { timer = true }
                                BarButton("补录", "square.and.pencil") { openRecord() }
                            }
                        }
                        Picker("统计范围", selection: $period) {
                            Text("今天").tag(0)
                            Text("本周").tag(1)
                            Text("本月").tag(2)
                        }.pickerStyle(.segmented)
                        VStack(alignment: .leading, spacing: 11) {
                            Text(duration(stats.total)).font(.title.bold()).monospacedDigit()
                            Text("\(stats.records.count) 次专注  ·  新增 \(stats.pages) 页")
                            ProgressView(value: min(1, (daily.last?.seconds ?? 0) / Report.goal)).tint(.white)
                            Text("今日目标  \(duration(daily.last?.seconds ?? 0)) / 6 小时").font(.caption)
                        }.padding(22).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.white)
                            .background(
                                LinearGradient(
                                    colors: [colors.accent, Color(white: 0.25)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 22))
                        Button {
                            report =
                                store.library.journal.report(
                                    calendar.dateInterval(of: .day, for: .now)!, now: .now
                                ).summary
                            summary = true
                        } label: {
                            Label("一键总结 · 今天", systemImage: "sparkles").frame(maxWidth: .infinity).padding(6)
                        }
                        .buttonStyle(TaoButton(selected: true))
                        charts(stats)
                        Text("近七日 · 小时").font(.headline)
                        Chart(daily) { d in
                            LineMark(x: .value("日期", d.id, unit: .day), y: .value("小时", d.seconds / 3600)).symbol(
                                .circle
                            ).foregroundStyle(colors.accent)
                            RuleMark(y: .value("目标", 6)).foregroundStyle(.orange.opacity(0.5))
                        }.frame(height: 160)
                        if !stats.files.isEmpty { Text("资料 · " + stats.files.sorted().joined(separator: "、")) }
                        if !stats.books.isEmpty { Text("笔记 · " + stats.books.sorted().joined(separator: "、")) }
                        Text("学习记录").font(.headline)
                        ForEach(stats.records.sorted { $0.start > $1.start }) { s in
                            Button {
                                if s.end == nil { timer = true } else { editing = s }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(s.subject.rawValue + " · " + s.task + (s.completed ? " ✓" : "")).bold()
                                    Text(
                                        s.start.formatted() + " — "
                                            + (s.end?.formatted() ?? (s.running ? "进行中" : "已暂停")))
                                    Text(
                                        "有效 " + duration(s.effective(now)) + " · 总计 "
                                            + duration((s.end ?? now).timeIntervalSince(s.start)))
                                }.font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding()

                            }.buttonStyle(TaoButton(compact: true, radius: 16))
                        }
                    }.padding(20).frame(maxWidth: 800)
                }
            }.background(colors.page.ignoresSafeArea()).navigationTitle("学习统计")
                .toolbar(style == .simple ? .hidden : .automatic, for: .navigationBar)
                .toolbar {
                    if style == .classic {
                        Button("计时", systemImage: "timer") { timer = true }
                        Button("补录") { openRecord() }
                    }
                }
                .sheet(item: $editing) { item in LogForm(item: item) }
                .sheet(isPresented: $timer) { TimerPanel() }
                .sheet(isPresented: $summary) {
                    NavigationStack {
                        ScrollView { Text(report).lineSpacing(9).padding().textSelection(.enabled) }
                            .navigationTitle("今日学习小结").toolbar {
                                Button("复制") { UIPasteboard.general.string = report }
                                Button("完成") { summary = false }
                            }
                    }
                }
        }
    }
    private func openRecord() {
        editing = Study(subject: .math, task: "", start: Date.now.addingTimeInterval(-1800))
    }
    func days(_ date: Date) -> [DayPoint] {
        (-6...0).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: date)!
            let interval = calendar.dateInterval(of: .day, for: day)!
            return DayPoint(id: interval.start, seconds: store.library.journal.elapsed(in: interval, now: date))
        }
    }
    @ViewBuilder func charts(_ stats: Report) -> some View {
        Text("学科分布").font(.headline)
        if stats.total > 0 {
            Chart(Subject.allCases, id: \.self) { s in
                SectorMark(angle: .value("时长", stats.subjects[s] ?? 0), innerRadius: .ratio(0.68), angularInset: 1)
                    .foregroundStyle(s.color)
            }.frame(height: 164)
        }
        ForEach(Subject.allCases, id: \.self) { s in
            let n = stats.subjects[s] ?? 0
            HStack {
                Circle().fill(s.color).frame(width: 9, height: 9)
                Text(s.rawValue)
                Spacer()
                Text(duration(n))
                Text(n / max(1, stats.total), format: .percent.precision(.fractionLength(1))).frame(
                    width: 70, alignment: .trailing)
            }.font(.subheadline.monospacedDigit())
        }
        Text("学科时长 · 分钟").font(.headline)
        Chart(Subject.allCases, id: \.self) { s in
            BarMark(x: .value("学科", s.rawValue), y: .value("分钟", (stats.subjects[s] ?? 0) / 60)).foregroundStyle(
                s.color
            ).cornerRadius(5)
        }.frame(height: 155)
    }
}
