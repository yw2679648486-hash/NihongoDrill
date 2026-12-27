import Foundation

/// 从安卓版单元测试移植的检查（BankTest、ClassroomTest）
enum Checks {
    private static var fails: [String] = []
    private static var count = 0

    static func ok(_ c: Bool, _ msg: @autoclosure () -> String) {
        count += 1
        if !c { fails.append(msg()) }
    }
    static func eq<T: Equatable>(_ a: T, _ b: T, _ msg: String) { ok(a == b, "\(msg): 应为 \(b)，实际 \(a)") }
    private static func rnd(_ s: Int) -> KRandom { KRandom(seed: Int64(s)) }
    private static func tmp() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("srs-\(UUID().uuidString).json") }

    /// part 为空跑全部；base／n2／v2 各跑一部分，可以同时跑
    static func run(_ part: String? = nil) -> Bool {
        let base: [(String, () -> Void)] = [
            ("全部题目", allQuestions), ("课程", courseLessons), ("て形分组", teFormScopes), ("复习间隔", srsFlow), ("存档兼容", srsFile),
            ("课堂步骤", lessonSteps), ("跨课对比", crossLesson), ("旧断点", legacyBookmarks), ("断点与回练", bookmarks),
            ("只写一次", submitOnce), ("过关入口", completeOnlyByQuiz), ("交错与重考", mixing),
        ]
        let all = part == "base" ? base : part == "n2" ? N2Checks.all : part == "v2" ? V2Checks.all : base + N2Checks.all + V2Checks.all
        for (name, f) in all {
            let before = fails.count
            f()
            print((fails.count == before ? "✓ " : "✗ ") + name)
        }
        fails.prefix(40).forEach { print("  " + $0) }
        print("检查 \(count) 项，失败 \(fails.count) 项")
        return fails.isEmpty
    }

    private static func check(_ q: Question?, _ id: String) {
        guard let q else { return }
        ok(q.options.count == 4, "\(id): \(q.options.count) 个选项")
        ok(Set(q.options.map(\.text)).count == 4, "\(id): 选项重复 \(q.options.map(\.text))")
        ok(q.id == id, "\(id): 重建后 id 变成 \(q.id)")
    }

    private static func allQuestions() {
        for v in Verbs.all { for f in VForm.allCases { for t in ["F", "I", "M", "C"] { for r in 0..<3 {
            if t == "C" && f != .DICT { continue }
            let id = "v|\(v.kanji)|\(f.rawValue)|\(t)"
            check(QuestionFactory.build(id, rnd(r)), id)
        } } } }
        for a in Adjectives.all { for f in AForm.allCases { for t in ["F", "I", "M"] { for r in 0..<3 {
            let id = "a|\(a.kanji)|\(f.rawValue)|\(t)"
            check(QuestionFactory.build(id, rnd(r)), id)
        } } } }
        eq(Particles.items.count, 637, "例句数")
        for i in Particles.items {
            ok(i.sentence.contains("[") && !i.distractors.contains(i.target) && i.distractors.count == 3, "\(i.id): 例句格式不对")
            for t in ["F", "I", "M"] { for r in 0..<2 {
                let id = "p|\(i.id)|\(t)", q = QuestionFactory.build(id, rnd(r))
                ok(t != "F" || q != nil, "\(id): 出不成题")
                check(q, id)
            } }
        }
        for u in Particles.usageMap.keys { ok(!Particles.itemsFor(u).isEmpty, "没有例句的用法 \(u)") }
        for r in 0..<400 { if let q = QuestionFactory.random(.KEIGO, rnd(r)) { check(q, q.id) } }
        for bad in ["", "v|无|TE|F", "p|x#1|F", "k|S|99|F", "k|", "a|高い|XX|F"] { ok(QuestionFactory.build(bad) == nil, "坏 id 应返回空：\(bad)") }
    }

    private static func courseLessons() {
        eq(Track.allCases.map { Course.byTrack[$0]!.count }, [18, 10, 55, 6], "各线路课数")
        let srs = Srs(tmp())
        for l in Course.all {
            ok(!l.cards.isEmpty && l.cards.allSatisfy { !$0.text.isEmpty || !$0.ex.isEmpty }, "\(l.id): 空卡片")
            for s in 0..<5 {
                let ses = Session(srs, topics: [l.track.topic], count: Course.quizSize, mode: .NEW, lesson: l, rnd: rnd(s))
                eq(ses.queue.count, Course.quizSize, "\(l.id) 小测题数")
                ses.queue.forEach { check($0.q, $0.q.id) }
            }
        }
        let full = Course.scopeOf(Set(Course.all.map(\.id)))
        for t in Topic.allCases { ok(QuestionFactory.random(t, rnd(1), scope: full) != nil, "学完后 \(t) 出不了题") }
        let one = Course.scopeOf(["v.class"])
        for r in 0..<30 { if let q = QuestionFactory.random(.VERB, rnd(r), scope: one) { ok(q.id.hasSuffix("|C"), "超出范围 \(q.id)") } }
        ok(QuestionFactory.random(.PARTICLE, rnd(1), scope: one) == nil, "没学助词却出了题")
    }

    private static func teFormScopes() {
        func sc(_ ids: String...) -> Scope { Course.scopeOf(Set(ids)) }
        func cand(_ s: Scope) -> Set<String> { Set(s.teVerbs().map(\.kanji)) }
        func test(_ s: Scope, _ must: [String], _ never: [String]) {
            let c = cand(s)
            must.forEach { ok(c.contains($0), "候选缺 \($0)") }
            never.forEach { ok(!c.contains($0), "候选不该有 \($0)") }
            var got = Set<String>()
            for r in 0..<200 {
                guard let q = QuestionFactory.random(.VERB, rnd(r), scope: s) else { continue }
                let f = q.id.parts("|")
                eq(f[2], "TE", "非て形新题 \(q.id)")
                got.insert(f[1])
            }
            ok(!got.isEmpty && got.isSubset(of: c), "新题超出候选 \(got.subtracting(c))")
        }
        test(sc("v.TE1"), ["食べる", "する", "来る"], ["買う", "読む"])
        test(sc("v.TE2"), ["買う", "待つ", "帰る"], ["食べる", "行く"])
        test(sc("v.TE3"), ["飲む", "遊ぶ", "死ぬ"], ["書く"])
        test(sc("v.TE4"), ["書く", "泳ぐ", "話す", "行く"], ["待つ", "食べる"])
        test(sc("v.TE2", "v.TE4"), ["買う", "書く"], ["飲む", "食べる"])
        test(sc("v.TE1", "v.TE2"), ["食べる", "買う"], ["飲む", "書く"])
        eq(cand(sc("v.TE1", "v.TE2", "v.TE3", "v.TE4")), Set(Verbs.all.map(\.kanji)), "四组合起来")
        for (i, id) in ["v.TE1", "v.TE2", "v.TE3", "v.TE4"].enumerated() {
            let l = Course.byId[id]!, c = cand(sc(id))
            for r in 0..<60 { if let q = l.gen(rnd(r)) { ok(c.contains(q.parts("|")[1]), "\(id) 小测抽到 \(q)") } }
            eq(l.unlock.teGroups, [i + 1], id)
        }
        ok(cand(sc("v.class", "v.MASU")).isEmpty, "没学て形却有候选")
        for r in 0..<50 { ok(QuestionFactory.random(.VERB, rnd(r), scope: sc("v.MASU"))?.id.contains("|TE|") != true, "没学て形却出了题") }
        ok(QuestionFactory.random(.VERB, rnd(1), scope: Scope()) == nil, "空范围出了题")
    }

    private static func srsFlow() {
        let url = tmp(), s = Srs(url), t0: Int64 = 1_000_000_000_000
        s.onWrong("x", "a", now: t0)
        eq(s.due(t0 + 9 * 60_000).count, 0, "10 分钟内")
        eq(s.due(t0 + 11 * 60_000).count, 1, "10 分钟后到期")
        s.onCorrect("x", 5, now: t0 + 60_000)
        eq(s.cards["x"]!.step, 1, "第一次答对")
        ok((1224...1656).contains(s.cards["x"]!.intervalMin), "第一次间隔约一天")
        ok(!s.onCorrect("x", 5, now: t0 + 120_000), "未到期答对不推进")
        var last = 0, guardN = 0
        while !s.cards["x"]!.mastered && guardN < 20 {
            s.onCorrect("x", 5, now: s.cards["x"]!.due)
            ok(s.cards["x"]!.intervalMin > last, "间隔应越来越长")
            last = s.cards["x"]!.intervalMin
            guardN += 1
        }
        ok(s.cards["x"]!.mastered, "最终掌握")
        ok(Srs(url).cards["x"]!.mastered, "重开后仍掌握")
        s.onWrong("x", "b", now: t0)
        ok(!s.cards["x"]!.mastered && s.cards["x"]!.step == 0 && s.cards["x"]!.intervalMin == 10, "再错退回 10 分钟")
        ok(s.cards["x"]!.ease >= 1.3, "难度系数下限")
        s.remove("x")
        ok(Srs(url).cards.isEmpty, "移出后不再出现")
        eq(s.streak(), 1, "连续天数")
    }

    /// 能读安卓版 srs.json；读不懂的存档会留副本
    private static func srsFile() {
        let url = tmp()
        let json = #"{"cards":[{"id":"v|書く|TE|F","step":2,"ease":2.4,"iv":4320,"due":1700000000000,"lapses":1,"rev":2,"added":1,"lw":2,"m":false,"lc":"書いで"},{"id":"a|高い|NEG|F","ease":2}],"days":{"2026-12-17":[10,7]}}"#
        try! json.write(to: url, atomically: true, encoding: .utf8)
        let s = Srs(url)
        eq(s.cards.count, 2, "安卓存档卡片数")
        eq(s.cards["v|書く|TE|F"]!.intervalMin, 4320, "间隔")
        eq(s.cards["v|書く|TE|F"]!.lastChoice, "書いで", "上次选择")
        eq(s.totalAnswered(), 10, "累计题数")
        try! "{坏掉".write(to: url, atomically: true, encoding: .utf8)
        eq(Srs(url).cards.count, 0, "坏存档从空开始")
        ok(FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("bad.json").path), "坏存档要留副本")
    }

    private static func inScope(_ id: String, _ s: Scope) -> Bool {
        let f = id.parts("|")
        switch f[0] {
        case "v":
            if f[2] == "DICT" { return s.verbClass && (!Verbs.isTrap(Verbs.byKanji(f[1])!) || s.verbTraps) }
            if f[2] == "TE" { return s.teVerbs().contains { $0.kanji == f[1] } }
            return s.practiceForms.contains(VForm(rawValue: f[2])!)
        case "a": return s.adjForms.contains(AForm(rawValue: f[2])!)
        case "p": return s.usages.contains(f[1].before("#"))
        default: return f[1] == "P" ? s.keigoP : f[1] == "H" ? s.keigoH : f[1] == "w" || s.keigoEntries.contains(Int(f[2])!)
        }
    }

    private static func lessonSteps() {
        var bank = 0
        for l in Course.all {
            let steps = Classroom.allSteps(l)
            ok(!steps.isEmpty && Set(steps.map(\.id)).count == steps.count, "\(l.id): 步骤为空或 id 重复")
            for s in steps {
                ok(s.id.hasPrefix(l.id + "/"), "\(s.id): 前缀不对")
                if !s.choices.isEmpty {
                    ok(s.choices.indices.contains(s.answer), "\(s.id): 答案越界")
                    ok(!s.pieces.isEmpty || s.body != nil, "\(s.id): 选择题没有正文")
                    ok(Set(s.choices.map(\.text)).count == s.choices.count, "\(s.id): 选项重复")
                    for (k, c) in s.choices.enumerated() where k != s.answer { ok(c.why != nil, "\(s.id): 「\(c.text)」没有解释") }
                }
                if !s.pieces.isEmpty { eq(s.pieces, s.choices.map(\.text), "\(s.id): 词块和选项要一致") }
                if s.interactive { ok(s.hint != nil || s.bank != nil, "\(s.id): 没有提示") }
                let ls = Course.byTrack[l.track]!
                let sc = Course.scopeOf(Set(ls.prefix(l.number).map(\.id) + [s.requires].compactMap { $0 }))
                if s.bank != nil { bank += 1 }
                for gen in [s.bank, s.alt].compactMap({ $0 }) {
                    var built = 0
                    for r in 0..<25 {
                        let x = rnd(r)
                        guard let id = gen(x) else { continue }
                        ok(inScope(id, sc), "\(s.id): 出了范围外的题 \(id)")
                        if QuestionFactory.build(id, x) != nil { built += 1 }
                    }
                    ok(built >= 20, "\(s.id): 只出成 \(built)/25 题")
                }
            }
        }
        eq(Classroom.curated.count, 5, "样课数")
        eq(bank, 179, "练一练步骤数")
    }

    private static func crossLesson() {
        let l = Course.byId["p.de.1"]!
        let a = Classroom.steps(l, []).map(\.id), b = Classroom.steps(l, ["p.ni.1"]).map(\.id)
        for x in ["p.de.1/compare", "p.de.1/tree"] { ok(!a.contains(x) && b.contains(x), "\(x) 只在学过「に」后出现") }
        for x in ["p.de.1/demo", "p.de.1/try", "p.de.1/read"] { ok(a.contains(x), "\(x) 应一直有") }
    }

    private static func legacyBookmarks() {
        let st = MemStore()
        st.putString("bm_VERB", "v.class|3")
        st.putString("bm_PARTICLE", "p.wa.1|1")
        st.putString("bm_ADJ", "a.NEG|9")
        st.putString("bm_KEIGO", "k.gone|2")
        st.putSet("done", ["v.MASU"])
        let p = Progress(st)
        func at(_ t: Track) -> String? { p.resume(t).map { Classroom.steps($0.lesson, p.done)[$0.step].id } }
        eq(at(.VERB), "v.class/kaku", "旧断点")
        eq(at(.PARTICLE), "p.wa.1/c1", "旧断点")
        eq(p.resume(.ADJ)?.step, 0, "找不到映射回到开头")
        ok(p.resume(.KEIGO) == nil, "失效课程忽略")
        eq(p.done, ["v.MASU"], "不清除已过关")
    }

    private static func bookmarks() {
        let st = MemStore()
        var p = Progress(st)
        let de = Course.byId["p.de.1"]!, cls = Course.byId["v.class"]!
        p.saveBookmark(de, "p.de.1/try")
        p.saveBookmark(cls, "v.class/yomu")
        p.markHelped("p.de.1/try")
        p = Progress(st)
        eq(Classroom.steps(de, [])[p.resume(.PARTICLE)!.step].id, "p.de.1/try", "重开后断点")
        eq(Classroom.steps(cls, [])[p.resume(.VERB)!.step].id, "v.class/yomu", "重开后断点")
        ok(p.helped.contains("p.de.1/try"), "回练保留")
        p.complete("v.class")
        ok(p.resume(.VERB) == nil, "过关清除断点")
        p.saveBookmark(cls, "v.class/flow")
        ok(p.resume(.VERB) == nil, "回看不写断点")
        eq(p.resume(.PARTICLE)?.lesson.id, "p.de.1", "别的线路断点还在")
        p.complete("p.de.1")
        eq(p.nextIn(.PARTICLE)?.id, "p.de.2", "接着学下一课")
        p = Progress(st)
        eq(p.nextIn(.PARTICLE)?.id, "p.de.2", "重开后接着学下一课")
        eq(p.nextIn(.VERB)?.id, "v.trap", "动词下一课")
        p.clearHelped("p.de.1/try")
        ok(Progress(st).helped.isEmpty, "独立答对后解除")
        st.putSet("done", [])
        st.putString("bm_PARTICLE", "p.de.1|s:p.de.1/nope")
        eq(Progress(st).resume(.PARTICLE)?.step, 0, "失效步骤回到开头")
    }

    private static func submitOnce() {
        let srs = Srs(tmp())
        let s = Session(srs, topics: [.VERB], count: 3, mode: .NEW, rnd: rnd(7))
        let q = s.current!
        let wrong = q.options.indices.first { $0 != q.answer }!
        s.next()
        eq(s.index, 0, "没作答不能前进")
        s.answer(wrong, 3); s.answer(wrong, 3); s.answer(q.answer, 3)
        eq(s.answers.count, 1, "只记一次")
        eq(srs.today()[0], 1, "今日题数")
        eq(srs.cards[q.id]!.lapses, 1, "只算错一次")
        s.next(); s.next()
        eq(s.index, 1, "只前进一题")
    }

    /// 只有小测结果能让一课过关
    private static func completeOnlyByQuiz() {
        let app = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("App")
        let files = ((try? FileManager.default.contentsOfDirectory(at: app, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "swift" }
        if files.isEmpty { return }
        let hits = files.flatMap { f in ((try? String(contentsOf: f, encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { $0.contains(".complete(") }.map { _ in f.lastPathComponent } }
        eq(hits, ["QuizViews.swift"], "complete 的调用处")
    }

    private static func mixing() {
        let srs = Srs(tmp())
        for i in 0..<10 { srs.onWrong("v|\(Verbs.all[i].kanji)|TE|F", nil, now: 1000) }
        let s = Session(srs, topics: [.VERB, .PARTICLE], count: 15, mode: .MIXED, rnd: rnd(3))
        eq(s.queue.count, 15, "混合题量")
        let due = s.queue.indices.filter { srs.cards[s.queue[$0].q.id] != nil }
        eq(due.count, 6, "到期错题占四成")
        ok(due.last! > 8, "错题要分散插入 \(due)")
        eq(Session(srs, topics: Topic.allCases, count: 30, mode: .REVIEW, rnd: rnd(3)).queue.count, 10, "只复习")
        eq(Session(srs, topics: [.PARTICLE], count: 5, mode: .NEW, onlyParticle: "ga", rnd: rnd(3)).queue.filter { !$0.q.id.hasPrefix("p|ga.") }.count, 0, "专项练习")
        // 答错后隔三题重考，最多两次
        let q = s.current!, wrong = q.options.indices.first { $0 != q.answer }!
        s.answer(wrong, 1)
        eq(s.queue.count, 16, "插入重考")
        ok(s.queue[4].retry && s.queue[4].q.id == q.id, "隔三题重考")
    }
}
