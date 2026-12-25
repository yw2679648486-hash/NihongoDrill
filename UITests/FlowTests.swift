import XCTest

/// 在模拟器里走一遍主要流程并截图
final class FlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() { continueAfterFailure = false }

    private func launch(reset: Bool = true, _ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-uitest"] + (reset ? ["-reset"] : []) + extra
        app.launch()
        XCTAssert(app.staticTexts["今天，学会一个用法"].waitForExistence(timeout: 20))
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func button(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    private func tap(_ prefix: String) {
        let b = button(prefix)
        XCTAssert(b.waitForExistence(timeout: 8), "找不到按钮：\(prefix)")
        for _ in 0..<6 where !b.isHittable { app.swipeUp() }
        b.tap()
    }

    /// 等课堂页真正出现，再判断有哪些按钮
    private func openLesson(_ entry: String) {
        tap(entry)
        XCTAssert(app.buttons["退出课堂"].waitForExistence(timeout: 10), "课堂没有打开")
    }

    private func tab(_ name: String) { app.tabBars.buttons[name].firstMatch.tap() }

    private func pick(right: Bool) {
        let b = right ? app.buttons["right"].firstMatch
            : app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'wrong'")).firstMatch
        XCTAssert(b.waitForExistence(timeout: 8), "没有选项")
        for _ in 0..<6 where !b.isHittable { app.swipeUp() }
        b.tap()
    }

    /// 从当前步走到课末；misses：前几道互动题故意先错一次
    private func walkLesson(_ name: String, misses: Int = 0) {
        var left = misses
        for n in 0..<60 {
            if button("做 5 道小测").exists { return }
            if button("揭晓").exists { shot("\(name)-\(n)-揭晓前"); while button("揭晓").exists { button("揭晓").tap() }; shot("\(name)-\(n)-揭晓后") }
            if button("给我提示").exists {
                if left > 0 {
                    left -= 1
                    pick(right: false)
                    shot("\(name)-\(n)-选错")
                    tap("给我提示")
                    shot("\(name)-\(n)-提示")
                }
                pick(right: true)
            }
            shot("\(name)-\(n)")
            let next = ["继续", "我来试试", "查看本课收获"].map(button).first { $0.exists }
            XCTAssertNotNil(next, "第 \(n) 步没有前进按钮")
            next!.tap()
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTFail("课堂走不到课末")
    }

    private func quiz(rights: Int, of n: Int) {
        for i in 0..<n {
            pick(right: i < rights)
            XCTAssert(button("下一题").waitForExistence(timeout: 5) || button("查看结果").exists)
            if i == 0 || i == rights { shot("小测-第\(i + 1)题答后") }
            (button("下一题").exists ? button("下一题") : button("查看结果")).tap()
        }
    }

    func test1LessonFlow() {
        launch()
        shot("首页-全新")
        openLesson("开始学习")
        walkLesson("第1课", misses: 1)
        shot("课末")
        // 课末回练后仍回到课末
        if app.buttons.matching(NSPredicate(format: "label CONTAINS '换一道同类新题'")).firstMatch.exists {
            app.buttons.matching(NSPredicate(format: "label CONTAINS '换一道同类新题'")).firstMatch.tap()
            pick(right: true)
            shot("回练-答对")
            tap("返回")
            XCTAssert(button("做 5 道小测").waitForExistence(timeout: 5), "回练后没有回到课末")
        }
        tap("做 5 道小测")
        shot("小测-第1题")
        quiz(rights: 5, of: 5)
        XCTAssert(app.staticTexts["🎉 第 1 课过关！"].waitForExistence(timeout: 5))
        shot("小测结果-过关")
        tap("下一课")
        XCTAssert(app.buttons["退出课堂"].waitForExistence(timeout: 5))
        while button("揭晓").exists { button("揭晓").tap() }
        if button("给我提示").exists { pick(right: true) }
        tap(["继续", "我来试试"].first { button($0).exists } ?? "继续")
        shot("第2课-第2步")
        app.buttons["退出课堂"].tap()
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '已完成 1 /'")).firstMatch.waitForExistence(timeout: 5))
        shot("首页-有断点")
        // 重启后断点和进度都在
        app.terminate()
        launch(reset: false)
        XCTAssert(button("继续学习").exists, "重启后没有断点")
        openLesson("继续学习")
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '2 /'")).firstMatch.waitForExistence(timeout: 5), "没有回到第 2 步")
    }

    func test2FailedQuizAndWrongBook() {
        launch()
        tab("课程")
        shot("课程表")
        app.buttons.matching(NSPredicate(format: "label ENDSWITH '直接小测'")).firstMatch.tap()
        // 前 2 题对，后 3 题错；错题会当场重考
        for i in 0..<20 {
            if app.staticTexts["还差一点"].exists { break }
            let retry = app.staticTexts["当场重考"].exists
            pick(right: i < 2 || retry)
            if i == 2 { shot("小测-答错解析") }
            if retry { shot("小测-重考-\(i)") }
            (button("下一题").exists ? button("下一题") : button("查看结果")).tap()
        }
        XCTAssert(app.staticTexts["还差一点"].waitForExistence(timeout: 5))
        shot("小测结果-未过")
        app.navigationBars.buttons.firstMatch.tap()
        tab("复习")
        app.segmentedControls.buttons["全部 3"].tap()
        shot("错题本")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '错 1 次'")).firstMatch.tap()
        XCTAssert(button("移出错题本").waitForExistence(timeout: 5) || app.navigationBars["错题"].exists)
        shot("错题详情")
        app.buttons["关闭"].tap()
        tap("记忆原理")
        shot("记忆原理")
    }

    func test3PracticeAndReference() {
        launch()
        tap("自由练习")
        shot("自由练习")
        tap("开始")
        for i in 0..<3 {
            pick(right: i != 1)
            shot("练习-\(i)")
            tap("下一题")
        }
        app.navigationBars.buttons.firstMatch.tap()
        tab("速查")
        shot("速查")
        for (row, name) in [("动词分类", "动词分类"), ("动词各种", "变形规则"), ("形容词", "形容词"), ("敬语", "敬语")] {
            tap(row); shot("速查-\(name)")
            app.swipeUp(); shot("速查-\(name)-2")
            app.navigationBars.buttons.firstMatch.tap()
        }
        tap("动词查询")
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("たべ")
        shot("动词查询-搜索")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '食べる'")).firstMatch.tap()
        shot("动词详情")
        // 变形部分也有录音
        button("朗读").tap()
        XCTAssert(value("录音放完"), "动词录音没有放完")
        app.navigationBars.buttons.firstMatch.tap()
        if button("取消").exists { button("取消").tap() } else if button("关闭").exists { button("关闭").tap() }
        app.navigationBars.buttons.firstMatch.tap()
        tap("助词")
        shot("助词列表")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '种用法'")).element(boundBy: 2).tap()
        shot("助词详情")
    }

    /// 助词、敬语、形容词各走一课；深色
    func test4OtherTracksDark() {
        launch(reset: true, ["-dark"])
        shot("深色-首页")
        tab("课程")
        for t in ["助词", "形容词", "敬语"] {
            button(t + " ").tap()
            shot("深色-课程-\(t)")
            openLesson("第 1 课")
            walkLesson("深色-\(t)1", misses: 1)
            shot("深色-\(t)-课末")
            tap("回首页")
            tab("课程")
        }
        button("形容词 ").tap()
        app.buttons.matching(NSPredicate(format: "label ENDSWITH '直接小测'")).firstMatch.tap()
        pick(right: false)
        shot("深色-小测答错")
        app.navigationBars.buttons.firstMatch.tap()
        tab("复习")
        shot("深色-复习")
        tab("速查")
        tap("形容词变形")
        shot("深色-形容词")
    }

    func test5LargeText() {
        launch(reset: true, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        shot("大字-首页")
        openLesson("开始学习")
        shot("大字-课堂1")
        for i in 0..<3 {
            while button("揭晓").exists { button("揭晓").tap() }
            if button("给我提示").exists { pick(right: true) }
            tap(["继续", "我来试试", "查看本课收获"].first { button($0).exists } ?? "继续")
            shot("大字-课堂\(i + 2)")
        }
        app.buttons["退出课堂"].tap()
        tab("课程"); shot("大字-课程")
        app.buttons.matching(NSPredicate(format: "label ENDSWITH '直接小测'")).firstMatch.tap()
        shot("大字-小测")
    }

    /// N2：学一组单词和一组语法，再把日期推后复习
    private func n2Answer(_ name: String, wrongFirst: Bool) {
        var first = wrongFirst
        for n in 0..<60 {
            if app.navigationBars["本组结果"].exists { return }
            if app.buttons["right"].firstMatch.exists {
                if first { first = false; tap("不认识，看答案"); shot("\(name)-不认识") } else { pick(right: true) }
                if n < 14 { shot("\(name)-\(n)-答后") }
                (button("下一题").waitForExistence(timeout: 5) ? button("下一题") : button("查看结果")).tap()
            } else {
                if n < 6 { shot("\(name)-\(n)-卡片") }
                tap(["记一记", "开始考"].first { button($0).exists } ?? "开始考")
            }
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTFail("N2 走不到结果页")
    }

    func test7N2() {
        launch()
        tab("N2")
        shot("N2")
        tap("学 5 个新单词")
        n2Answer("N2单词", wrongFirst: true)
        XCTAssert(app.staticTexts["学了 5 个新单词"].exists)
        shot("N2单词-结果")
        tap("返回")
        tap("学 3 条新语法")
        tap("我认识，直接考")
        n2Answer("N2语法", wrongFirst: false)
        shot("N2语法-结果")
        tap("返回")
        shot("N2-学过")
        // 三天后
        app.terminate()
        launch(reset: false, ["-days", "3"])
        shot("首页-N2到期")
        tap("N2 单词和语法")
        shot("N2-到期")
        tap("复习到期的 5 个单词")
        shot("N2复习-第1题")
        pick(right: false)
        shot("N2复习-答错")
        tap("下一题")
        n2Answer("N2复习", wrongFirst: false)
        XCTAssert(app.staticTexts["复习了 5 个，记得 4 个"].exists)
        shot("N2复习-结果")
    }

    func test8N2Lists() {
        launch(reset: true, ["-dark"])
        tab("N2")
        shot("深色-N2")
        tap("单词表")
        app.searchFields.firstMatch.tap()
        app.searchFields.firstMatch.typeText("かい")
        shot("深色-单词表")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '分解'")).firstMatch.tap()
        shot("深色-单词详情")
        // 单词有音频包里的录音
        button("朗读").tap()
        shot("深色-正在朗读")
        XCTAssert(value("录音放完"), "录音没有放完")
        app.navigationBars.buttons.firstMatch.tap()
        if button("取消").exists { button("取消").tap() } else if button("关闭").exists { button("关闭").tap() }
        app.navigationBars.buttons.firstMatch.tap()
        tap("语法表")
        shot("深色-语法表")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '〜'")).firstMatch.tap()
        shot("深色-语法详情")
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        tap("每天学多少")
        tap("10 个")
        shot("深色-每天学多少")
        app.navigationBars.buttons.firstMatch.tap()
        tap("学 3 条新语法")
        shot("深色-语法卡片")
        for _ in 0..<3 { tap(["记一记", "开始考"].first { button($0).exists } ?? "开始考") }
        pick(right: false)
        shot("深色-语法答错")
    }

    /// 等第一个朗读按钮变成这个状态
    private func value(_ s: String) -> Bool {
        XCTWaiter.wait(for: [expectation(for: NSPredicate(format: "value == %@", s), evaluatedWith: button("朗读"))], timeout: 30) == .completed
    }

    /// 故意连错两次：看推导、换同规则的题
    func test6Derive() {
        launch()
        openLesson("开始学习")
        let wrongs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'wrong'"))
        for _ in 0..<20 where wrongs.count < 2 {
            while button("揭晓").exists { button("揭晓").tap() }
            if button("给我提示").exists { pick(right: true) }
            tap(["继续", "我来试试"].first { button($0).exists } ?? "继续")
            Thread.sleep(forTimeInterval: 0.5)
        }
        wrongs.element(boundBy: 0).tap()
        Thread.sleep(forTimeInterval: 0.6)
        wrongs.element(boundBy: 1).tap()
        XCTAssert(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '看看怎么推出来'")).firstMatch.waitForExistence(timeout: 5)
            || button("换一道同规则的题").exists)
        shot("看推导")
        tap("换一道同规则的题")
        XCTAssert(app.staticTexts["再练一道"].waitForExistence(timeout: 5))
        shot("换题")
        pick(right: false)
        app.buttons["退出课堂"].tap()
        shot("首页-有回练")
        tap("课堂回练")
        shot("回练列表")
    }
}
