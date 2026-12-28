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
    @StateObject private var store = Store()
    @AppStorage(InterfaceStyle.key) private var style = InterfaceStyle.simple
    var body: some Scene {
        WindowGroup {
            Home().readingTint(.whole).environmentObject(store).environmentObject(store.intake).themed(
                store.library.preferences.look
            )
            .environment(\.taoStyle, style)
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
    // Native tab bars handle safe areas, size-class transitions and VoiceOver.
    // Keep the flat navigation alternative when app glass has been turned off.
    private var customNavigation: Bool { style == .simple && !store.library.preferences.look.glass }
    private var tabVisibility: Visibility { customNavigation ? .hidden : .automatic }
    @State private var clockReset = 0
    private var schedule: StudySchedule? {
        store.loaded && phase == .active ? StudySchedule(store.library.journal) : nil
    }

    private var pages: some View {
        TabView(selection: $store.tab) {
            BookShelf().toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.desk.title, systemImage: HomeArea.desk.symbol) }.tag(HomeArea.desk)
            LibraryView().toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.library.title, systemImage: HomeArea.library.symbol) }
                .badge(intake.available.count).tag(HomeArea.library)
            FocusView().toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.focus.title, systemImage: HomeArea.focus.symbol) }.tag(HomeArea.focus)
            Statistics().toolbar(tabVisibility, for: .tabBar)
                .tabItem { Label(HomeArea.statistics.title, systemImage: HomeArea.statistics.symbol) }
                .tag(HomeArea.statistics)
        }
        .toolbar(tabVisibility, for: .tabBar)
    }

    @ViewBuilder private var adaptivePages: some View {
        if #available(iOS 18, *) {
            pages.tabViewStyle(.sidebarAdaptable)
        } else {
            pages
        }
    }

    private func navigation(_ vertical: Bool) -> some View {
        HomeNavigation(selection: $store.tab, count: intake.available.count, vertical: vertical)
    }

    var body: some View {
        Group {
            if store.loaded {
                GeometryReader { geo in
                    let rail = LayoutRules.useRail(width: geo.size.width, height: geo.size.height)
                    HStack(spacing: 0) {
                        if customNavigation && rail {
                            navigation(true).padding(.leading, 12).padding(.trailing, 6)
                        }
                        VStack(spacing: 0) {
                            adaptivePages
                            if customNavigation && !rail {
                                navigation(false).padding(.horizontal, 14).padding(.vertical, 4)
                            }
                        }
                    }.background(store.library.preferences.look.presented.page.ignoresSafeArea())
                }.overlay {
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
            WritingSession()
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
                if args.contains("-deskSea") { store.library.preferences.look.tone = .sea }
                if args.contains("-deskPine") { store.library.preferences.look.tone = .pine }
                if args.contains("-deskIris") { store.library.preferences.look.tone = .iris }
                if args.contains("-auditBackup") { try! await store.exerciseBackup() }
                if args.contains("-checkShare") { await store.checkShare() }
                if args.contains("-checkPicker") { await store.checkPicker() }
                if args.contains("-checkLibrary") { await store.verifyIntakeAndExport() }
                if args.contains("-showActions") { store.tab = .library }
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
            Text("我好爱你呀！❤️❤️❤️").padding().background(.regularMaterial, in: Capsule())
            OrangeView(state: pet).frame(
                width: 150, height: 158)
        }.overlay { BurstView(point: CGPoint(x: 0.5, y: 0.5), kind: .hearts) }
            .onAppear { pet.react(party: true) }
    }
}
