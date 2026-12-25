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
    var body: some Scene {
        WindowGroup {
            Home().readingTint(.whole).environmentObject(store).environmentObject(store.intake).themed(
                store.library.preferences.look
            )
            .preferredColorScheme(.light)
            .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }
}
struct Home: View {
    @EnvironmentObject var intake: Intake
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var phase
    var body: some View {
        Group {
            if store.loaded {
                TabView(selection: $store.tab) {
                    BookShelf().tabItem { Label("书桌", systemImage: "book.closed") }.tag(0)
                    LibraryView().tabItem { Label("资料库", systemImage: "books.vertical") }.badge(
                        intake.available.count
                    ).tag(1)
                    FocusView().tabItem { Label("专注", systemImage: "sun.horizon") }.tag(2)
                    Statistics().tabItem { Label("统计", systemImage: "chart.bar") }.tag(3)
                }.overlay {
                    if store.hearts && store.tab != 2 {
                        Celebration().allowsHitTesting(false)
                    }
                }
            } else {
                ContentUnavailableView(
                    "本地资料读取失败", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("已保留原始文件。请检查可用存储空间或应用版本。"))
            }
        }
        .alert("涛学", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("知道了") { store.error = nil }
        } message: {
            Text(store.error ?? "")
        }
        .onOpenURL { url in store.importCopy(url) }
        .alert(item: $store.received) { receipt in
            if let book = receipt.book {
                return Alert(
                    title: Text("已收到笔记"), message: Text(receipt.message),
                    primaryButton: .default(Text("打开笔记")) { store.resume(book) },
                    secondaryButton: .cancel(Text("稍后")))
            }
            return Alert(
                title: Text("已收到资料"), message: Text(receipt.message),
                primaryButton: .default(Text("去资料库")) { store.tab = 1 }, secondaryButton: .cancel(Text("稍后")))
        }
        .onChange(of: phase) { _, new in
            if new == .active {
                store.tick()
                store.intake.inspect(store)
            } else {
                store.flush()
            }
        }
        .task {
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
                    let input = store.library.files.first { $0.name == "高等数学" }!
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
                if args.contains("-checkShare") { await store.checkShare() }
                if args.contains("-checkPicker") { await store.checkPicker() }
                if args.contains("-checkLibrary") { await store.verifyIntakeAndExport() }
            #endif
            while !Task.isCancelled {
                if phase == .active { store.tick() }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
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
