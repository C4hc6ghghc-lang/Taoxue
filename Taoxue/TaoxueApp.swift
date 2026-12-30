import Combine
import SwiftUI
import UIKit
import UserNotifications

private let phrases = ["休息了吗？", "有没有好好学习呀？", "累不累呀？", "要不要休息一小会儿？", "喝口水吧，我等你回来。", "今天也在努力呢！"]
extension Store {
    func notify() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard library.journal.active?.running == true else {
            library.journal.nextReminder = nil
            return
        }
        let now = Date.now
        let first = now.addingTimeInterval(.random(in: 1800...4500))
        library.journal.nextReminder = first
        guard library.preferences.remind else { return }
        Task {
            do {
                let allowed = try await center.requestAuthorization(options: [.alert, .sound])
                guard allowed else {
                    library.preferences.remind = false
                    error = "请在系统设置中允许涛学发送通知。"
                    return
                }
                var due = first
                for n in 0..<36 {
                    guard library.journal.nextReminder == first && library.preferences.remind else { return }
                    let content = UNMutableNotificationContent()
                    content.title = "小橘"
                    content.body = phrases.randomElement()!
                    content.sound = .default
                    let trigger = UNTimeIntervalNotificationTrigger(
                        timeInterval: max(1, due.timeIntervalSinceNow), repeats: false)
                    try await center.add(
                        UNNotificationRequest(identifier: "taoxue-\(n)", content: content, trigger: trigger))
                    due.addTimeInterval(.random(in: 1800...4500))
                }
            } catch { self.error = error.localizedDescription }
        }
    }
    func tick() {
        guard loaded else { return }
        var journal = library.journal
        if journal.celebrate(.now, calendar: .current) {
            library.journal.celebrated = journal.celebrated
            flush()
            say("我好爱你呀！❤️❤️❤️", party: true)
        } else if journal.active?.running == true, let next = journal.nextReminder, next <= Date.now {
            say(phrases.randomElement()!, party: false)
            notify()
        }
    }
    func say(_ text: String, party: Bool) {
        hearts = party
        bubble = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { [weak self] in
            if self?.bubble == text {
                self?.bubble = ""
                self?.hearts = false
            }
        }
    }
}
@main struct TaoxueApp: App {
    @AppStorage(GlassAppearance.key) private var glassAppearance = GlassAppearance.clear
    @StateObject private var store = Store()
    @AppStorage(InterfaceStyle.key) private var style = InterfaceStyle.simple
    var body: some Scene {
        WindowGroup {
            Home().readingTint(.whole).environmentObject(store).environmentObject(store.intake).themed(
                store.library.preferences.look
            )
            .environment(\.taoStyle, style)
            .environment(\.glassAppearance, glassAppearance)
            .preferredColorScheme(.light)
            .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }
}
private struct StudyWake: Equatable {
    var schedule: StudySchedule?
    var generation: Int
}
struct Home: View {
    @EnvironmentObject var intake: Intake
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase
    @Environment(\.taoStyle) private var style
    @State private var clockReset = 0
    private var schedule: StudySchedule? {
        store.loaded && phase == .active ? StudySchedule(store.library.journal) : nil
    }

    var body: some View {
        Group {
            if store.loaded {
                StudyHome().overlay {
                    if store.hearts && store.tab != .focus {
                        Celebration().allowsHitTesting(false)
                    }
                }
            } else if store.starting {
                ProgressView("正在打开书桌…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label("本地资料读取失败", systemImage: "externaldrive.badge.exclamationmark")
                } description: {
                    Text("已保留原始文件。请检查可用存储空间或应用版本。")
                } actions: {
                    Button("重新打开") { Task { await store.retryOpen() } }
                }
            }
        }
        .modifier(TransferLayer(store: store))
        .fullScreenCover(isPresented: store.editorPresented) {
            WritingSession().environmentObject(store).environmentObject(store.intake)
        }
        .alert("涛学", isPresented: Binding(get: { store.writingID == nil && store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("知道了") { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
        .onOpenURL { url in store.openFromSystem(url) }
        .modifier(ReceiveAlert(store: store, writing: false))
        .onChange(of: phase) { _, new in
            if new == .active {
                store.tick()
                store.intake.inspect(store)
            } else {
                store.flush()
            }
        }
        .task {
            await store.start()
            guard store.loaded else { return }
            intake.inspect(store)
            #if DEBUG && targetEnvironment(simulator)
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-checkEditor") {
                    if args.contains("-verifyUpgrade") {
                        store.verifyLegacyNotebook()
                    } else if store.library.books.isEmpty {
                        store.openTestNotebook()
                    }
                }
                if args.contains("-flowTest") {
                    let input = store.studyFixture()
                    var book = try! await store.notebook(for: input, page: 0)
                    let pair = book.pages
                    book.pages = (0..<1216).map { n in
                        var sheet = pair[n % 2]
                        sheet.id = UUID()
                        sheet.title = "第\(n+1)页"
                        return sheet
                    }
                    store.book(book.id)!.wrappedValue = book
                    store.resume(book)
                }
                if args.contains("-switchTest") {
                    let volume = store.library.books.first(where: { $0.pages.count == 1216 })!
                    store.resume(volume)
                }
                if args.contains("-auditBackup") { try! await store.exerciseBackup() }
                if args.contains("-checkShare") { await store.checkShare() }
                if args.contains("-checkPicker") { await store.checkPicker() }
                if args.contains("-checkLibrary") { await store.verifyIntakeAndExport() }
                if args.contains("-showActions") { store.tab = .library }
                if args.contains("-waitForHome") {
                    // Screenshots must wait for storage and the selected tab on slow simulators.
                    let ready = FileManager.default.temporaryDirectory.appendingPathComponent("home-ready")
                    try! Data("OK".utf8).write(to: ready)
                }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) {
            _ in
            clockReset &+= 1
        }
        .task(id: StudyWake(schedule: schedule, generation: clockReset)) {
            guard schedule != nil, !Task.isCancelled else { return }
            while !Task.isCancelled {
                store.tick()
                let now = Date.now
                guard let next = store.library.journal.nextCheck(after: now, calendar: .current) else { return }
                do {
                    try await Task.sleep(for: .seconds(next.timeIntervalSince(now)), tolerance: .milliseconds(300))
                } catch { return }
            }
        }
    }
}
struct Celebration: View {
    @StateObject var pet = PetState()
    var body: some View {
        VStack {
            Text("我好爱你呀！❤️❤️❤️").padding().surfaceFinish(radius: 32)
            OrangeView(state: pet).frame(
                width: 150, height: 158)
        }.overlay { BurstView(point: CGPoint(x: 0.5, y: 0.5), kind: .hearts) }
            .onAppear { pet.react(party: true) }
    }
}


// The dock lives below the full-screen editor. Settings commands, including
// the edge swipe, are installed only while the desk is the frontmost tab.
private struct StudyHome: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var intake: Intake
    @Environment(\.taoStyle) private var style
    @Environment(\.palette) private var colors
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("home.dock") private var location = DockLocation.automatic
    @AppStorage("home.hide") private var autoHide = true
    @State private var settingsOpen = false
    @State private var trackingDock = false
    @State private var tucked = false
    @State private var activity = 0
    @GestureState private var touching = false
    private var tabVisibility: Visibility { style == .simple ? .hidden : .automatic }
    private var onDesk: Bool { store.tab == .desk && store.writingID == nil }
    private var animation: Animation? { still ? nil : .snappy(duration: 0.28) }

    private var pages: some View {
        TabView(selection: $store.tab) {
            BookShelf(openSettings: onDesk ? reveal : nil).toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.desk.title, systemImage: HomeArea.desk.symbol) }.tag(HomeArea.desk)
            LibraryView().toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.library.title, systemImage: HomeArea.library.symbol) }
                .badge(intake.available.count).tag(HomeArea.library)
            FocusView().toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.focus.title, systemImage: HomeArea.focus.symbol) }.tag(HomeArea.focus)
            Statistics().toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.statistics.title, systemImage: HomeArea.statistics.symbol) }
                .tag(HomeArea.statistics)
        }.toolbar(tabVisibility, for: .tabBar)
    }

    private func wake() {
        if tucked { withAnimation(animation) { tucked = false } }
        activity &+= 1
    }
    private func reveal() {
        guard onDesk && !settingsOpen else { return }
        withAnimation(animation) { settingsOpen = true }
    }
    private func close() {
        guard settingsOpen else { return }
        store.flush()
        withAnimation(animation) { settingsOpen = false }
        wake()
    }

    private func dock(vertical: Bool) -> some View {
        let edge: Edge = vertical ? .leading : .bottom
        return ZStack {
            if tucked {
                Button(action: wake) {
                    Capsule().fill(colors.ink.opacity(0.42))
                        .frame(width: vertical ? 3 : 24, height: vertical ? 24 : 3)
                        .frame(width: vertical ? 22 : 48, height: vertical ? 48 : 22)
                        .surfaceFinish(radius: 16, interactive: true)
                        .frame(width: 48, height: 48, alignment: vertical ? .leading : .bottom)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("展开导航").accessibilityIdentifier("home.wake")
                    .transition(.opacity)
            } else {
                HomeNavigation(selection: $store.tab, count: intake.available.count, vertical: vertical) { held in
                    trackingDock = held
                    if !held { wake() }
                }
                    .padding(.horizontal, vertical ? 10 : 16).padding(.bottom, vertical ? 0 : 8)
                    .transition(.move(edge: edge).combined(with: .opacity))
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: vertical ? .leading : .bottom)
    }

    @inline(never)
    private func drawer(_ size: CGSize) -> AnyView {
        let width = SettingsMetrics.width(for: size.width)
        return AnyView(StudySettings(close: close) {
            close()
            store.export(nil)
        }
        .frame(width: width, height: size.height)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea(.container, edges: .vertical))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color(uiColor: .separator)).frame(width: 0.5)
                .ignoresSafeArea(.container, edges: .vertical).allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.08), radius: 14, x: 4)
        .transition(.move(edge: .leading)))
    }
    private var allowHide: Bool {
        style == .simple && autoHide && !voiceOver && !trackingDock && store.writingID == nil && !settingsOpen
    }

    @inline(never)
    private func surface(_ size: CGSize) -> AnyView {
        let vertical = location.vertical(size)
        let simple = style == .simple
        return AnyView(ZStack(alignment: .leading) {
            pages
                .padding(.leading, simple && vertical ? 78 : 0)
                .padding(.bottom, simple && !vertical ? 72 : 0)
                .allowsHitTesting(!settingsOpen && store.writingID == nil)
                .accessibilityHidden(settingsOpen || store.writingID != nil)
            if onDesk && !settingsOpen {
                Color.clear.frame(width: 18).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 12).onEnded { value in
                        let d = value.translation
                        if d.width > 38 && d.width > abs(d.height) { reveal() }
                    }).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
            }
            if simple && !settingsOpen && store.writingID == nil { dock(vertical: vertical) }
        }.background(colors.page.ignoresSafeArea())
        .simultaneousGesture(DragGesture(minimumDistance: 8)
            .updating($touching) { _, held, _ in held = true }
            .onChanged { v in
                if tucked && abs(v.translation.height) > 7 && !settingsOpen { wake() }
            })
        .simultaneousGesture(TapGesture().onEnded { activity &+= 1 })
        .onChange(of: touching) { _, held in if !held { activity &+= 1 } }
        .onChange(of: vertical) { _, _ in wake() }
        .overlay(alignment: .leading) {
            if settingsOpen && onDesk {
                ZStack(alignment: .leading) {
                    Color.black.opacity(0.13).ignoresSafeArea().onTapGesture { close() }
                        .accessibilityHidden(true)
                    drawer(size)
                }.transition(.opacity)
            }
        })
    }

    var body: some View {
        GeometryReader { surface($0.size) }
            .onChange(of: store.tab) { _, _ in close(); wake() }
            .onChange(of: store.writingID) { _, _ in close(); wake() }
            .onChange(of: allowHide) { _, _ in wake() }
            .task(id: activity) {
                guard allowHide else { return }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                guard !Task.isCancelled, allowHide, !touching else { return }
                withAnimation(animation) { tucked = true }
            }
            #if DEBUG && targetEnvironment(simulator)
            .onAppear {
                let args = ProcessInfo.processInfo.arguments
                if args.contains("-showLayout") || args.contains("-quickSettings") { reveal() }
            }
            #endif
    }
}
