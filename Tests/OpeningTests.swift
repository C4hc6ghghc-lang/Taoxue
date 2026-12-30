import XCTest

/// ci/smoke.sh leaves a restored library on this simulator. No test launch
/// routes are used here. Every transition must come from a user-facing tap.
final class OpeningTests: XCTestCase {
    @MainActor func testOpenAndReturnOnIPad() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-writing.floating", "YES"]
        app.launch()
        let back = app.buttons.matching(NSPredicate(
            format: "identifier == 'editor.back' OR label BEGINSWITH '保存并返回'"
        )).firstMatch

        func tap(_ button: XCUIElement, _ name: String) {
            print("Opening path: " + name)
            if !button.waitForExistence(timeout: 12) {
                print(app.debugDescription.suffix(9000))
                XCTFail("Missing " + name)
                return
            }
            if !button.isHittable {
                _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "hittable == YES"), object: button)], timeout: 3)
            }
            XCTAssertTrue(button.isHittable, "Obscured " + name)
            button.tap()
            XCTAssertEqual(app.state, .runningForeground)
        }

        func capture(_ phase: String) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("taoxue-" + phase + ".png")
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url, options: .atomic)
        }

        func openAndReturn(_ entry: XCUIElement, _ title: String) {
            tap(entry, title)
            XCTAssertTrue(back.waitForExistence(timeout: 12))
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == '撤销'")).firstMatch.waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["desk.settings"].exists)
            XCTAssertFalse(app.buttons["settings.done"].exists)
            if title == "书桌教材" {
                let writing = app.buttons.matching(NSPredicate(format: "label == '书写工具'")).firstMatch
                func control(_ label: String, _ id: String) -> XCUIElement {
                    app.descendants(matching: .any).matching(NSPredicate(
                        format: "label == %@ OR identifier == %@", label, id)).firstMatch
                }
                tap(app.buttons["memo.pin"].firstMatch, "图钉打开本页笔记")
                let close = app.buttons["memo.close"].firstMatch
                XCTAssertTrue(close.waitForExistence(timeout: 6))
                capture("pin")
                tap(close, "收起回到原页")
                XCTAssertTrue(back.waitForExistence(timeout: 6))
                print("Opening path: 首页偏好启用悬浮")
                let handle = control("移动工具栏", "writing.handle")
                XCTAssertTrue(handle.waitForExistence(timeout: 5))
                let point = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                let y = handle.frame.midY
                point.press(forDuration: 0.2, thenDragTo: point.withOffset(CGVector(dx: 55, dy: -100)))
                XCTAssertLessThan(handle.frame.midY, y - 20)
                tap(control("进入沉浸", "writing.immerse"), "进入沉浸")
                tap(control("退出沉浸", "writing.expand"), "退出沉浸")
                tap(handle, "轻点手柄固定")
                // Capture real OS compositing. The simulator host takes the
                // held frame while XCUI is blocked in the press call.
                XCTAssertTrue(writing.waitForExistence(timeout: 6))
                XCTAssertTrue(writing.isHittable)
                print("Opening path: 按住书写工具 " + String(describing: writing.frame))
                capture("touch-before")
                writing.press(forDuration: 3.5)
                capture("touch-after")
                let more = app.buttons.matching(NSPredicate(format: "label == '显示全部书写工具'")).firstMatch
                tap(more, "查看全部书写工具")
                let split = app.buttons.matching(NSPredicate(
                    format: "identifier == 'editor.split' OR label == '分栏'"
                )).firstMatch
                tap(split, "展开分栏")
                func scrub(_ side: String) {
                    let handle = app.descendants(matching: .any).matching(NSPredicate(
                        format: "identifier == %@ OR label == '快速翻页'", "rail." + side)).firstMatch
                    XCTAssertTrue(handle.waitForExistence(timeout: 6))
                    let y = handle.frame.midY
                    let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    let amount: CGFloat = y > app.frame.midY ? -108 : 108
                    start.press(forDuration: 0.25, thenDragTo: start.withOffset(CGVector(dx: 0, dy: amount)))
                    XCTAssertGreaterThan(abs(handle.frame.midY - y), 35)
                    print("Opening path: 翻页条 " + side + " " + String(describing: handle.value))
                }
                tap(app.buttons["左右互换"].firstMatch, "切换到右侧资料")
                scrub("right")
                tap(split, "再次展开分栏")
                tap(app.buttons["左右互换"].firstMatch, "还原左侧资料")
                scrub("left")
                let divider = app.descendants(matching: .any).matching(
                    NSPredicate(format: "identifier BEGINSWITH 'desk.divider.'")).firstMatch
                if divider.exists && divider.isHittable {
                    let start = divider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                    let x = divider.frame.midX
                    start.press(forDuration: 0.2, thenDragTo: start.withOffset(
                        CGVector(dx: x < app.frame.midX ? 62 : -62, dy: 0)))
                    XCTAssertGreaterThan(abs(divider.frame.midX - x), 15)
                    print("Opening path: 调整分隔线")
                    divider.doubleTap()
                }
                let toggle = app.buttons.matching(NSPredicate(
                    format: "identifier == 'editor.tray' OR label == '更多' OR label == '关闭'"
                )).firstMatch
                tap(toggle, "打开功能面板")
                let catalog = app.buttons.matching(NSPredicate(format: "label == '目录与书签'")).firstMatch
                XCTAssertTrue(catalog.waitForExistence(timeout: 6))
                let fit = app.buttons.matching(NSPredicate(format: "label == '恢复适宽'")).firstMatch
                XCTAssertTrue(fit.waitForExistence(timeout: 4))
                XCTAssertEqual(catalog.frame.midY, fit.frame.midY, accuracy: 3)
                XCTAssertLessThan(catalog.frame.height, 56)
                capture("commands")
                tap(toggle, "收起功能面板")
                XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
                    predicate: NSPredicate(format: "exists == NO"), object: catalog)], timeout: 6), .completed)
            }
            tap(back, "保存并返回")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == NO"), object: back)], timeout: 8), .completed)
        }

        let desk = app.buttons["home.0"].firstMatch
        let library = app.buttons["home.1"].firstMatch
        let wake = app.buttons["home.wake"].firstMatch
        if wake.exists { tap(wake, "启动后展开导航") }
        XCTAssertTrue(desk.waitForExistence(timeout: 15))
        XCTAssertTrue(library.exists)
        XCTAssertEqual(desk.frame.midX, library.frame.midX, accuracy: 3)
        XCTAssertLessThan(desk.frame.midY, library.frame.midY)
        XCTAssertGreaterThanOrEqual(library.frame.minY - desk.frame.maxY, 10)
        let search = app.buttons["desk.find"].firstMatch
        let more = app.buttons["desk.more"].firstMatch
        let settings = app.buttons["desk.settings"].firstMatch
        XCTAssertTrue(search.exists && more.exists && settings.exists)
        XCTAssertGreaterThanOrEqual(more.frame.minX - search.frame.maxX, 8)
        XCTAssertGreaterThanOrEqual(settings.frame.minX - more.frame.maxX, 8)
        print("Opening path: 书桌按钮 \(search.frame) \(more.frame) \(settings.frame)")
        tap(wake, "五秒收起后唤醒")
        capture("dock-before")
        desk.press(forDuration: 7.0)
        capture("dock-after")
        XCUIDevice.shared.orientation = .landscapeLeft
        tap(app.buttons["desk.settings"].firstMatch, "书桌设置")
        let done = app.buttons["settings.done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        XCTAssertLessThan(done.frame.maxX, max(app.frame.width * 0.27, 300))
        XCTAssertFalse(app.buttons["settings.all"].exists)
        print("Opening path: 侧栏 \(done.frame) 窗口 \(app.frame)")
        capture("sidebar")
        let display = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == 'settings.sun.max' OR label == '外观与显示'")).firstMatch
        tap(display, "侧栏内打开外观与显示")
        let glass = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == 'settings.glass' OR label == '清透'")).firstMatch
        if !glass.waitForExistence(timeout: 8) {
            capture("failure")
            print(app.debugDescription.prefix(6800))
            XCTFail("Missing the glass style in the sidebar")
            return
        }
        print("Opening path: 玻璃设置 \(glass.frame)")
        capture("display")
        tap(app.buttons["settings.back"].firstMatch, "侧栏返回分类")
        tap(display, "再次打开显示设置")
        XCTAssertTrue(glass.waitForExistence(timeout: 6))
        tap(done, "从二级页关闭设置")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertFalse(app.staticTexts["最近学习"].exists)
        openAndReturn(app.buttons["desk.material"].firstMatch, "书桌教材")
        openAndReturn(app.buttons["desk.draft"].firstMatch, "草稿")
        tap(app.buttons["笔记本"].firstMatch, "笔记本分段")
        openAndReturn(app.buttons["desk.notebook"].firstMatch, "笔记本")
        print("Opening path: 滑动四格导航到资料库")
        if !desk.exists { tap(wake, "恢复导航") }
        capture("slide-before")
        let start = desk.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = library.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.25, thenDragTo: end, withVelocity: XCUIGestureVelocity(rawValue: 36), thenHoldForDuration: 5.5)
        capture("slide-after")
        XCTAssertTrue(app.buttons["material.organize"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["desk.settings"].exists)
        tap(app.buttons["material.organize"].firstMatch, "整理")
        XCTAssertTrue(app.buttons["重建预览"].waitForExistence(timeout: 8))
        tap(app.buttons["material.read"].firstMatch, "阅读原件")
        tap(app.buttons["关闭"].firstMatch, "关闭原件")
        openAndReturn(app.buttons["material.resume"].firstMatch, "资料学习")
        if !desk.exists { tap(wake, "从资料库唤回导航") }
        tap(desk, "回到书桌")
        XCTAssertTrue(app.buttons["desk.create"].waitForExistence(timeout: 8))
    }
}
