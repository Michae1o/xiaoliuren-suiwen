import XCTest

/// 只在独立模拟器上运行，不填写密钥，不请求外部模型。
final class PortFlow: XCTestCase {
    private let sampleReading = "**有机会按时完成，但还要主动确认最后的安排**（小吉 · 吉而力薄）\n\n" +
        "前面的准备已经有了进展，事情正在慢慢往前走。明天即使有消息，多半也是先定一个大概的时间。" +
        "中间还有一段等待，尤其是需要几个人共同确认的部分。若只听到一句「应该没问题」，先别急着把后面的安排定死。" +
        "先把要交的材料理一遍，再问清楚由谁确认、什么时候答复。这样即使时间有变化，也有余地再作调整。"

    // 测试环境只覆盖这次启动。用真实抽屉的模型记录入口验证底栏，不注入密钥、不发送请求。
    @MainActor
    func testFollowField() throws {
        continueAfterFailure = false
        let question = "周五的汇报准备得怎么样了？"
        let sample = [
            "id": "local-preview", "q": question, "ans": "model", "cat": "通用",
            "t": "2026-12-26 21:21", "gua": "速喜 · 赤口 · 赤口　亥时",
            "duanci": sampleReading + "\n\n【提醒】" +
                String(repeating: "需要说明的部分可以提前列成清单，把结论放在前面，留一些时间给现场提问。\n\n", count: 10)
        ]
        let json = try XCTUnwrap(String(data: JSONSerialization.data(withJSONObject: [sample]), encoding: .utf8))
        for (skin, system) in [("dou", "Dark"), ("mg", "Light")] {
            let app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                                   "-AppleInterfaceStyle", system, "-xlr-k-llm.xlr-autotest", "1",
                                   "-xlr-k-llm.K_SKIN", skin]
            app.launchEnvironment["SUIWEN_UI_CASES"] = json
            app.launch()
            let records = app.descendants(matching: .any).matching(identifier: "top.records").firstMatch
            XCTAssertTrue(records.waitForExistence(timeout: 15))
            records.tap()
            XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 8))
            let row = app.staticTexts[question].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 8))
            row.tap()
            let field = app.descendants(matching: .any).matching(identifier: "record.follow.input").firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 8))
            XCTAssertTrue(field.isHittable)
            XCTAssertFalse(app.buttons["发送追问"].isEnabled)
            func capture(_ name: String) {
                let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                shot.name = name + "-" + skin
                shot.lifetime = .keepAlways
                add(shot)
            }
            capture("follow")
            let prompt = XCTAttachment(screenshot: field.screenshot())
            prompt.name = "prompt-" + skin
            prompt.lifetime = .keepAlways
            add(prompt)
            field.tap()
            field.typeText("Next week")
            XCTAssertTrue(app.buttons["发送追问"].isEnabled)
            XCTAssertEqual(field.value as? String, "Next week")
            capture("follow-typing")
            app.terminate()
        }
    }

    @MainActor
    func testModelDisclosure() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1"]
        app.launch()
        let records = app.descendants(matching: .any).matching(identifier: "top.records").firstMatch
        XCTAssertTrue(records.waitForExistence(timeout: 15))
        records.tap()
        let settings = app.buttons["设置"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        settings.tap()
        let summary = app.descendants(matching: .any).matching(identifier: "settings.modelConfig").firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 8))
        let providers = app.staticTexts["1　选一个服务商"]
        XCTAssertFalse(providers.exists)
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        capture("configuration-before")
        summary.tap()
        XCTAssertTrue(providers.waitForExistence(timeout: 8))
        XCTAssertTrue(providers.isHittable)
        capture("configuration-open")
        summary.tap()
        XCTAssertEqual(summary.value as? String, "已收起")
        capture("configuration-closed")
        XCTAssertFalse(providers.exists)

        // 点摘要卡片的空白位置也能重新展开。必须实际输入成功，不能只断言箭头或标签。
        summary.coordinate(withNormalizedOffset: CGVector(dx: 0.43, dy: 0.5)).tap()
        XCTAssertTrue(providers.waitForExistence(timeout: 8))
        let address = app.textFields["settings.modelBaseURL"]
        XCTAssertTrue(address.waitForExistence(timeout: 8))
        if !address.isHittable { providers.swipeUp() }
        XCTAssertTrue(address.isHittable)
        address.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        func assertUncovered(_ field: XCUIElement) {
            XCTAssertTrue(field.isHittable)
            let frame = field.frame
            let top = app.buttons["大模型"].frame.maxY
            let bottom = keyboard.frame.minY
            // XCTest 的键盘边界可能不含密码工具栏。焦点应移到可见空间中部，不能贴着按键区。
            XCTAssertGreaterThanOrEqual(frame.minY, top + 8)
            XCTAssertLessThanOrEqual(frame.maxY + 8, bottom)
            XCTAssertLessThanOrEqual(frame.midY, top + (bottom - top) * 2 / 3)
        }
        assertUncovered(address)
        address.typeText("qa")
        XCTAssertTrue((address.value as? String)?.lowercased().contains("qa") == true)
        assertUncovered(address)
        capture("configuration-edit")
        // 始终只切换焦点，绝不录入真实凭据、保存或联网。
        let key = app.secureTextFields["settings.modelAPIKey"]
        XCTAssertTrue(key.waitForExistence(timeout: 5))
        key.tap()
        assertUncovered(key)
        capture("configuration-key")
        address.tap()
        assertUncovered(address)
        XCTAssertTrue((address.value as? String)?.lowercased().contains("qa") == true)
        capture("configuration-return")
    }

    @MainActor
    func testRecallBackSwipe() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1"]
        app.launch()
        func tap(_ item: XCUIElement) {
            XCTAssertTrue(item.waitForExistence(timeout: 15))
            item.tap()
        }
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        tap(app.descendants(matching: .any).matching(identifier: "top.records").firstMatch)
        tap(app.buttons["设置"].firstMatch)
        tap(app.buttons["关于"].firstMatch)
        let start = app.buttons["settings.openRecall"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        capture("recall-about")
        XCTAssertTrue(start.isHittable)
        start.tap()
        let back = app.buttons["recall.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 20))
        XCTAssertTrue(back.isHittable)
        capture("recall-ready")
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.51))
        edge.press(forDuration: 0.12, thenDragTo: edge.withOffset(CGVector(dx: 24, dy: 0)))
        XCTAssertTrue(back.isHittable)
        capture("recall-cancel")
        edge.press(forDuration: 0.12, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.51)))
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertTrue(start.isHittable)
        XCTAssertFalse(back.exists)
        capture("recall-exit")

        // 返回按钮与手势都应回到原来的「关于」，不能把设置也关掉。
        start.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 15))
        back.tap()
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertTrue(start.isHittable)
        XCTAssertFalse(back.exists)
        capture("recall-button-exit")
    }

    @MainActor
    func testThemeCastButtons() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1", "-xlr-k-llm.K_SKIN", "bw"]
        app.launch()
        func control(_ key: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: key).firstMatch
        }
        func capture(_ name: String, _ image: XCUIScreenshot) {
            let shot = XCTAttachment(screenshot: image)
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        let cast = control("ask.cast")
        XCTAssertTrue(cast.waitForExistence(timeout: 15))
        XCTAssertFalse(cast.isEnabled)
        capture("cast-empty", cast.screenshot())
        let question = control("ask.question")
        question.tap()
        question.typeText("Ss")
        let menu = control("top.theme")
        for key in ["hei", "glass", "xuan", "qing", "dou", "dh", "mg", "bw"] {
            menu.tap()
            let theme = control("theme." + key)
            XCTAssertTrue(theme.waitForExistence(timeout: 12))
            // 键盘收起与菜单展开同时进行，等卡片的交互区域落位后再点。
            let deadline = Date().addingTimeInterval(12)
            while Date() < deadline && (!theme.isHittable || abs(theme.frame.height - 66) > 1) {
                Thread.sleep(forTimeInterval: 0.1)
            }
            XCTAssertTrue(theme.isHittable)
            if key == "hei" || key == "glass" {
                capture("theme-menu-" + (key == "hei" ? "light" : "dark"), XCUIScreen.main.screenshot())
            }
            theme.tap()
            XCTAssertTrue(cast.waitForExistence(timeout: 8))
            let ready = Date().addingTimeInterval(10)
            while Date() < ready && !cast.isHittable { Thread.sleep(forTimeInterval: 0.1) }
            XCTAssertTrue(cast.isEnabled && cast.isHittable)
            XCTAssertEqual(cast.frame.width, 32, accuracy: 1)
            if key == "hei" {
                question.tap()
                XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
                capture("cast-keyboard-hei", XCUIScreen.main.screenshot())
            }
            capture("cast-" + key, cast.screenshot())
        }
    }

    @MainActor
    func testNativeFlow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["SUIWEN_UI_READING"] = sampleReading
        app.launch()

        func control(_ key: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: key).firstMatch
        }
        func tap(_ key: String) {
            let element = control(key)
            XCTAssertTrue(element.waitForExistence(timeout: 10), "找不到 \(key)")
            element.tap()
        }
        func capture(_ name: String, settle: TimeInterval = 0.55) {
            Thread.sleep(forTimeInterval: settle)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }

        XCTAssertTrue(control("splash.enter").waitForExistence(timeout: 10))
        capture("01-splash", settle: 1.5)
        tap("splash.enter")
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 8))
        capture("02-guide")
        XCTAssertTrue(control("guide.body").isHittable)
        XCTAssertGreaterThan(control("guide.body").frame.height, 30)
        app.buttons["下一步"].tap()
        XCTAssertTrue(app.buttons["放大智谱开放平台截图"].waitForExistence(timeout: 3))
        capture("02b-guide-image")
        app.buttons["跳过"].tap()
        capture("03-home")
        // 首页无需先起一卦即可从空白处右滑打开记录，点右侧遮罩收回。
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.38))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.38))
        start.press(forDuration: 0.10, thenDragTo: end)
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["设置"].isHittable)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.38)).tap()
        XCTAssertTrue(control("top.theme").waitForExistence(timeout: 3))
        tap("top.theme")
        // 开场从 94% 缩放。等动画落位再截图，仍以实际可点击色卡的最终尺寸验收。
        let paper = control("theme.xuan")
        XCTAssertTrue(paper.waitForExistence(timeout: 5))
        let deadline = Date().addingTimeInterval(5)
        var height = paper.frame.height
        while abs(height - 66) > 1 && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
            height = paper.frame.height
        }
        XCTAssertEqual(height, 66, accuracy: 1)
        XCTAssertTrue(paper.isHittable)
        capture("03b-menu")
        tap("theme.xuan")
        capture("03c-paper")
        tap("top.daynight")
        capture("03d-night")
        tap("top.daynight")
        capture("03e-paper-restored")
        tap("top.theme")
        tap("theme.bw")
        let modes = control("ask.mode")
        XCTAssertTrue(modes.waitForExistence(timeout: 4))
        XCTAssertEqual(modes.frame.height, 32, accuracy: 1)
        for key in ["ask.detail", "ask.cast"] {
            let button = control(key)
            XCTAssertTrue(button.waitForExistence(timeout: 3))
            XCTAssertEqual(button.frame.width, modes.frame.height, accuracy: 1)
            XCTAssertEqual(button.frame.minY, modes.frame.minY, accuracy: 1)
            XCTAssertEqual(button.frame.maxY, modes.frame.maxY, accuracy: 1)
        }
        func slideMode(_ from: CGFloat, _ to: CGFloat) {
            let begin = modes.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.5))
            let end = modes.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.5))
            begin.press(forDuration: 0.12, thenDragTo: end)
        }
        slideMode(0.16, 0.84)
        XCTAssertTrue(modes.buttons["报数"].isSelected)
        XCTAssertFalse(app.buttons["设置"].exists)
        slideMode(0.84, 0.50)
        XCTAssertTrue(modes.buttons["月日时"].isSelected)
        slideMode(0.50, 0.16)
        XCTAssertTrue(modes.buttons["时间取数"].isSelected)
        tap("ask.detail")
        XCTAssertTrue(app.staticTexts["起卦时辰"].waitForExistence(timeout: 3))
        capture("04-details")
        tap("ask.detail")
        let question = control("ask.question")
        question.tap()
        question.typeText("Will it rain tomorrow?")
        capture("05-keyboard")
        tap("ask.cast")
        XCTAssertTrue(control("gua.next").waitForExistence(timeout: 10))
        capture("06-ring", settle: 2.0)
        let ring = control("gua.ring")
        XCTAssertTrue(ring.exists)
        XCTAssertTrue(control("gua.next").isHittable)
        XCTAssertGreaterThan(ring.frame.width, 0)
        XCTAssertGreaterThanOrEqual(ring.frame.minX, app.frame.minX)
        XCTAssertLessThanOrEqual(ring.frame.maxX, app.frame.maxX)
        XCTAssertFalse(control("ask.question").exists)
        // 离屏后不再枚举壹页输入框。滑回时保留问题，重新翻出时再次释放。
        start.press(forDuration: 0.10, thenDragTo: end)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        XCTAssertEqual(question.value as? String, "Will it rain tomorrow?")
        capture("06b-return")
        end.press(forDuration: 0.10, thenDragTo: start)
        XCTAssertTrue(control("gua.next").waitForExistence(timeout: 5))
        capture("06c-ring-restored")
        XCTAssertFalse(control("ask.question").exists)
        tap("gua.next")
        XCTAssertTrue(app.staticTexts["本机速断 · 未用模型"].waitForExistence(timeout: 6))
        capture("07-result", settle: 3.2)
        app.buttons["让模型解卦"].tap()
        XCTAssertTrue(app.staticTexts["本地排版示例"].waitForExistence(timeout: 6))
        capture("07b-model-reading")
        tap("reading.evidence")
        control("reading.evidence").swipeUp()
        capture("08-evidence")
        tap("top.records")
        XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 5))
        capture("09-records")
        app.buttons["设置"].tap()
        XCTAssertTrue(app.buttons["外观"].waitForExistence(timeout: 5))
        capture("10-model")
        tap("settings.modelConfig")
        XCTAssertEqual(control("settings.modelConfig").value as? String, "已展开")
        let providers = app.staticTexts["1　选一个服务商"]
        XCTAssertTrue(providers.waitForExistence(timeout: 5))
        XCTAssertTrue(providers.isHittable)
        capture("10b-model-open")
        tap("settings.modelConfig")
        XCTAssertEqual(control("settings.modelConfig").value as? String, "已收起")
        capture("10c-model-closed")
        XCTAssertFalse(providers.exists)
        for (label, name) in [("外观", "11-skins"), ("数据", "12-data"), ("常见问题", "13-faq"),
                              ("说明", "14-notes"), ("关于", "15-about")] {
            app.buttons[label].tap()
            capture(name)
            if label == "外观" {
                let fog = control("appearance.fog")
                XCTAssertTrue(fog.waitForExistence(timeout: 3))
                let start = fog.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.5))
                let middle = fog.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                start.press(forDuration: 0.10, thenDragTo: middle)
                XCTAssertTrue(app.staticTexts["雾气沿平滑路径缓缓游移。"].waitForExistence(timeout: 3))
                capture("11b-fog")
            }
        }
        app.buttons["settings.openRecall"].tap()
        XCTAssertTrue(app.buttons["recall.back"].waitForExistence(timeout: 15))
        capture("16-recall", settle: 1.5)
    }
}
