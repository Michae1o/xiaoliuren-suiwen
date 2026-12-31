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
    private func settingsLink(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "settings.to." + title).firstMatch
    }

    @MainActor
    func testSettingsOverview() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1"]
        app.launch()
        func tap(_ item: XCUIElement) {
            XCTAssertTrue(item.waitForExistence(timeout: 15))
            if !item.isHittable { app.swipeUp() }
            item.tap()
        }
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        tap(app.descendants(matching: .any).matching(identifier: "top.records").firstMatch)
        let recall = app.buttons["drawer.recall"]
        XCTAssertTrue(recall.waitForExistence(timeout: 8))
        capture("settings-drawer")
        // 记住抽屉按钮的屏幕位置，随后直接点这里检查设置层有没有穿透。
        let recallPosition = app.coordinate(withNormalizedOffset: CGVector(
            dx: recall.frame.midX / app.frame.width, dy: recall.frame.midY / app.frame.height
        ))
        tap(app.buttons["设置"])
        let theme = settingsLink(app, "主题与外观")
        XCTAssertTrue(theme.waitForExistence(timeout: 8))
        XCTAssertTrue(app.switches["settings.recallNotifications"].exists)
        capture("settings-overview")
        let back = app.navigationBars.buttons.firstMatch
        let originalX = theme.frame.midX
        tap(theme)
        let firstSkin = app.buttons["settings.skin.bw"]
        XCTAssertTrue(firstSkin.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["当前主题"].exists)
        capture("settings-theme")
        func swipeFromEdge(to x: CGFloat) {
            // 停稳后松手，用距离测试返回与取消，避免系统把短拖识别成快速轻扫。
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
                .press(forDuration: 0.12,
                       thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)),
                       withVelocity: .slow, thenHoldForDuration: 0.35)
        }
        swipeFromEdge(to: 0.13)
        XCTAssertTrue(firstSkin.isHittable)
        swipeFromEdge(to: 0.63)
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        XCTAssertTrue(theme.isHittable)
        XCTAssertEqual(theme.frame.midX, originalX, accuracy: 1)
        capture("settings-after-swipe")
        tap(settingsLink(app, "大模型配置"))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "settings.providers").firstMatch.waitForExistence(timeout: 5))
        swipeFromEdge(to: 0.68)
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        XCTAssertTrue(theme.isHittable)
        XCTAssertEqual(theme.frame.midX, originalX, accuracy: 1)
        capture("settings-after-model")
        tap(settingsLink(app, "备份与恢复"))
        XCTAssertTrue(app.buttons["导入"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["清空"].firstMatch.exists)
        tap(back)
        tap(settingsLink(app, "存储与清理"))
        XCTAssertTrue(app.buttons["重置"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["导出"].firstMatch.exists)
        tap(back)
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        // 抽屉为保留原位置一直挂载。验证点按的实际结果，不依赖底层元素的 isHittable。
        recallPosition.tap()
        XCTAssertFalse(app.buttons["recall.back"].exists)
        XCTAssertTrue(theme.isHittable)
        tap(app.buttons["settings.back"])
        XCTAssertTrue(recall.waitForExistence(timeout: 5))
        XCTAssertTrue(recall.isHittable)

        // 「完成」所在的设置首页也能从左缘滑回抽屉。短拖取消时列表应落回原位。
        tap(app.buttons["设置"])
        XCTAssertTrue(theme.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.back"].isHittable)
        swipeFromEdge(to: 0.13)
        XCTAssertTrue(theme.isHittable)
        XCTAssertEqual(theme.frame.midX, originalX, accuracy: 1)
        swipeFromEdge(to: 0.68)
        XCTAssertFalse(theme.exists)
        XCTAssertTrue(recall.isHittable)
        capture("settings-swiped-to-drawer")
        recallPosition.tap()
        XCTAssertTrue(app.buttons["recall.back"].waitForExistence(timeout: 15))
    }

    /// 在隔离的模拟器里检查八套皮肤及八个设置子页，不执行导出、清理和外部请求。
    @MainActor
    func testSettingsDetailLayouts() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1", "-xlr-k-llm.K_SKIN", "bw"]
        app.launch()
        func tap(_ item: XCUIElement) {
            XCTAssertTrue(item.waitForExistence(timeout: 15))
            if !item.isHittable { app.swipeUp() }
            XCTAssertTrue(item.isHittable)
            item.tap()
        }
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }

        tap(app.descendants(matching: .any).matching(identifier: "top.records").firstMatch)
        tap(app.buttons["设置"])
        let back = app.navigationBars.buttons.firstMatch
        let theme = settingsLink(app, "主题与外观")
        tap(theme)
        for key in ["bw", "hei", "glass", "xuan", "qing", "dou", "dh", "mg"] {
            let option = app.buttons["settings.skin." + key]
            tap(option)
            XCTAssertTrue(option.isSelected)
            capture("skin-" + key)
        }
        tap(back)
        for skin in ["mg", "qing"] {
            if skin == "qing" {
                tap(theme)
                tap(app.buttons["settings.skin.qing"])
                tap(back)
            }
            XCTAssertTrue(theme.waitForExistence(timeout: 5))
            capture("detail-" + skin + "-home")
            for (name, tag) in [("动效与触感", "motion"), ("大模型配置", "model"),
                                ("备份与恢复", "backup"), ("存储与清理", "cleanup"),
                                ("常见问题", "faq"), ("联系与反馈", "contact"), ("关于遂问", "about")] {
                tap(settingsLink(app, name))
                XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 6))
                capture("detail-" + skin + "-" + tag)
                tap(back)
            }
        }
    }

    @MainActor
    func testSettingsSearch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1"]
        app.launch()
        func tap(_ target: XCUIElement) {
            XCTAssertTrue(target.waitForExistence(timeout: 12))
            if !target.isHittable { app.swipeUp() }
            target.tap()
        }
        tap(app.descendants(matching: .any).matching(identifier: "top.records").firstMatch)
        tap(app.buttons["设置"])
        tap(settingsLink(app, "常见问题"))
        let field = app.searchFields.firstMatch
        tap(field)
        field.typeText("401")
        tap(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'HTTP 401'")).firstMatch)
        let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '账号没余额'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 6))
    }

    @MainActor
    func testFogPreview() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1", "-xlr-k-llm.K_SKIN", "mg"]
        app.launch()
        func tap(_ element: XCUIElement) {
            XCTAssertTrue(element.waitForExistence(timeout: 12))
            element.tap()
        }
        tap(app.descendants(matching: .any).matching(identifier: "top.records").firstMatch)
        tap(app.buttons["设置"])
        tap(settingsLink(app, "动效与触感"))
        let fog = app.segmentedControls["appearance.fog"]
        XCTAssertTrue(fog.waitForExistence(timeout: 5))
        tap(fog.buttons["轻柔流动"])
        let freeze = app.switches["appearance.freeze"].firstMatch
        XCTAssertTrue(freeze.waitForExistence(timeout: 5))
        freeze.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["已停在当前画面，关闭冻结后继续流动。"].waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "motion-frozen"
        shot.lifetime = .keepAlways
        add(shot)
        freeze.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.5)).tap()
        tap(fog.buttons["实时流雾"])
        XCTAssertTrue(fog.buttons["实时流雾"].isSelected)
        XCTAssertTrue(freeze.isHittable)
        tap(fog.buttons["静态雾景"])
        XCTAssertTrue(app.staticTexts["淡雾静置，减少动态消耗。"].waitForExistence(timeout: 5))
        XCTAssertFalse(freeze.exists)
    }

    @MainActor
    func testHapticsPreference() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN",
                               "-xlr-k-llm.xlr-autotest", "1"]
        let toggle = app.switches["appearance.haptics"].firstMatch
        func openPreferences() {
            app.launch()
            let records = app.descendants(matching: .any).matching(identifier: "top.records").firstMatch
            XCTAssertTrue(records.waitForExistence(timeout: 15))
            records.tap()
            XCTAssertTrue(app.buttons["设置"].waitForExistence(timeout: 8))
            app.buttons["设置"].tap()
            let motion = settingsLink(app, "动效与触感")
            XCTAssertTrue(motion.waitForExistence(timeout: 8))
            motion.tap()
            XCTAssertTrue(toggle.waitForExistence(timeout: 5))
            XCTAssertTrue(toggle.isHittable)
        }
        func setFeedback(_ expected: String) {
            // 系统 Form 将整行暴露为 Switch；点右端的原生开关。
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.5)).tap()
            let changed = expectation(for: NSPredicate(format: "value == %@", expected), evaluatedWith: toggle)
            wait(for: [changed], timeout: 5)
            XCTAssertEqual(toggle.value as? String, expected)
        }
        openPreferences()
        XCTAssertEqual(toggle.value as? String, "1")
        setFeedback("0")
        app.terminate()
        openPreferences()
        XCTAssertEqual(toggle.value as? String, "0")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "appearance-haptics-off"
        shot.lifetime = .keepAlways
        add(shot)
        setFeedback("1")
    }

    @MainActor
    func testModelForm() throws {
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
        XCTAssertTrue(settingsLink(app, "大模型配置").waitForExistence(timeout: 8))
        settingsLink(app, "大模型配置").tap()
        let providers = app.descendants(matching: .any).matching(identifier: "settings.providers").firstMatch
        XCTAssertTrue(providers.waitForExistence(timeout: 8))
        XCTAssertTrue(providers.isHittable)
        XCTAssertFalse(app.buttons["settings.modelConfig"].exists)
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        capture("configuration-form")
        XCTAssertTrue(app.buttons["settings.modelTest"].isHittable)
        XCTAssertTrue(app.buttons["settings.modelSave"].isHittable)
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
            let top = app.navigationBars.firstMatch.frame.maxY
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
        let start = app.buttons["drawer.recall"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 12))
        capture("recall-drawer")
        XCTAssertTrue(start.isHittable)
        start.tap()
        let back = app.buttons["recall.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 20))
        XCTAssertTrue(back.isHittable)
        capture("recall-ready")

        // 先点两段文字正中，再点两侧外沿。选中项和实际报告日期都要随之切换。
        let period = app.segmentedControls["recall.period"].firstMatch
        let range = app.staticTexts["recall.range"].firstMatch
        XCTAssertTrue(period.waitForExistence(timeout: 3))
        XCTAssertTrue(range.waitForExistence(timeout: 3))
        let weekRange = range.label
        func switchPeriod(_ label: String, at x: CGFloat) {
            let previous = range.label
            period.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap()
            let changed = expectation(for: NSPredicate(format: "label != %@", previous), evaluatedWith: range)
            wait(for: [changed], timeout: 3)
            XCTAssertTrue(period.buttons[label].isSelected)
        }
        switchPeriod("本月", at: 0.75)
        let monthRange = range.label
        capture("recall-month")
        switchPeriod("本周", at: 0.25)
        XCTAssertEqual(range.label, weekRange)
        switchPeriod("本月", at: 0.92)
        XCTAssertEqual(range.label, monthRange)
        switchPeriod("本周", at: 0.08)
        XCTAssertEqual(range.label, weekRange)

        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.51))
        edge.press(forDuration: 0.12, thenDragTo: edge.withOffset(CGVector(dx: 24, dy: 0)))
        XCTAssertTrue(back.isHittable)
        capture("recall-cancel")
        edge.press(forDuration: 0.12, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.51)))
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertTrue(start.isHittable)
        XCTAssertFalse(back.exists)
        capture("recall-exit")

        // 返回按钮与手势都应回到原来的卦例抽屉。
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
        let questionText = "Will it rain tomorrow?"
        question.tap()
        question.typeText(questionText)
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
        XCTAssertEqual(question.value as? String, questionText)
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
        // 删除本次测试刚创建的卦例，提示应和抽屉底栏共用一条中线。
        let drawerCenter = (app.buttons["drawer.recall"].frame.midX + app.buttons["设置"].frame.midX) / 2
        let record = app.staticTexts[questionText].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 3))
        record.tap()
        let remove = app.buttons["删除卦例"]
        XCTAssertTrue(remove.waitForExistence(timeout: 3))
        remove.tap()
        let notice = control("toast.message")
        XCTAssertTrue(notice.waitForExistence(timeout: 2))
        XCTAssertEqual(notice.label, "已移入回收站")
        XCTAssertEqual(notice.frame.midX, drawerCenter, accuracy: 1)
        capture("09b-drawer-toast", settle: 0)
        let hidden = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: notice)
        wait(for: [hidden], timeout: 4)
        app.buttons["设置"].tap()
        XCTAssertTrue(settingsLink(app, "大模型配置").waitForExistence(timeout: 5))
        capture("10-settings")
        settingsLink(app, "大模型配置").tap()
        let providers = app.descendants(matching: .any).matching(identifier: "settings.providers").firstMatch
        XCTAssertTrue(providers.waitForExistence(timeout: 5))
        XCTAssertTrue(providers.isHittable)
        capture("10-model")
        for (label, name) in [("主题与外观", "11-skins"), ("动效与触感", "11a-motion"),
                              ("备份与恢复", "12-data"), ("存储与清理", "12b-cleanup"),
                              ("常见问题", "13-faq"), ("联系与反馈", "14-contact"), ("关于遂问", "15-about")] {
            app.navigationBars.buttons.firstMatch.tap()
            let link = settingsLink(app, label)
            XCTAssertTrue(link.waitForExistence(timeout: 5))
            if !link.isHittable { app.swipeUp() }
            link.tap()
            capture(name)
            if label == "动效与触感" {
                let fog = app.segmentedControls["appearance.fog"]
                XCTAssertTrue(fog.waitForExistence(timeout: 3))
                if !fog.isHittable { app.swipeUp() }
                fog.buttons["轻柔流动"].tap()
                XCTAssertTrue(app.staticTexts["雾气沿平滑路径缓缓游移。"].waitForExistence(timeout: 3))
                capture("11b-fog")
            }
        }
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(settingsLink(app, "主题与外观").waitForExistence(timeout: 5))
        tap("settings.back")
        tap("drawer.recall")
        XCTAssertTrue(app.buttons["recall.back"].waitForExistence(timeout: 15))
        capture("16-recall", settle: 1.5)
    }
}
