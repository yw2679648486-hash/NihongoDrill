import Foundation

/// 2.0：会话存档、计分幂等、旧档升级、错题索引、收藏笔记、专项抽题、搜索
enum V2Checks {
    static let all: [(String, () -> Void)] = [
        ("专项题目", pools), ("整组交卷", exam), ("即时答题断点", resumeNow), ("重复提交", twice), ("N2 学习断点", n2Resume),
        ("N2 专项不动复习安排", n2Drill), ("错题纠正", misses), ("收藏和笔记", marks), ("新存档损坏", broken), ("旧档升级", upgrade),
        ("切书共享进度", books), ("搜索", search), ("练同类", like), ("章节", chapters), ("计时", clock), ("草稿", drafts), ("关键依据", reasons),
    ]
    private static func ok(_ c: Bool, _ m: @autoclosure () -> String) { Checks.ok(c, m()) }
    private static func eq<T: Equatable>(_ a: T, _ b: T, _ m: String) { Checks.eq(a, b, m) }
    private static func tmp(_ n: String) -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("\(n)-\(UUID().uuidString).json") }
    private static func rnd(_ s: Int) -> KRandom { KRandom(seed: Int64(s)) }
    private static func through<T: Codable>(_ t: T) -> T { try! JSONDecoder().decode(T.self, from: JSONEncoder().encode(t)) }
    private static func bad(_ q: Question) -> Int { q.options.indices.first { $0 != q.answer }! }
    private static func same(_ a: Question, _ b: Question) -> Bool { a.id == b.id && a.options == b.options && a.answer == b.answer && a.body == b.body && a.stem == b.stem }

    private static func pools() {
        for t in [Topic.VERB, .ADJ, .PARTICLE, .KEIGO, .WORD, .GRAMMAR] {
            let ids = Drill.all(t)
            ok(ids.count > 30, "\(t.label) 题目太少")
            eq(Set(ids).count, ids.count, "\(t.label) 清单重复")
            eq(Set(ids.compactMap(Drill.typeOf)), Set(t.types), "\(t.label) 题型")
            for id in Drill.pick(ids, 400, rnd(1)) {
                let q = QuestionFactory.build(id, rnd(2))
                ok(q != nil, "\(id) 出不成题")
                if let q {
                    eq(q.id, id, "重建后 id")
                    ok(q.topic == t && q.type == Drill.typeOf(id), "\(id) 分类不对")
                    ok(Session.topicOf(id) == t, "\(id) 来源")
                }
            }
            // 题不够时按实际数量出
            let few = Array(ids.prefix(4))
            eq(Drill.pick(few, 10, rnd(1)).count, 4, "不够时截断")
            eq(Drill.pick(ids, 20, rnd(3)).count, 20, "抽 20 道")
        }
        // 学过的范围
        let sc = Course.scopeOf(["v.TE3"])
        let te = Drill.pool(.VERB, types: [.FILL], learned: true, scope: sc, cards: [])
        ok(!te.isEmpty && te.allSatisfy { $0.contains("|TE|F") && "むぶぬ".contains(Verbs.byKanji($0.parts("|")[1])!.kana.last!) }, "て形范围 \(te.prefix(3))")
        ok(Drill.pool(.ADJ, types: Set(Topic.ADJ.types), learned: true, scope: sc, cards: []).isEmpty, "没学形容词")
        let w = N2.words[0]
        eq(Set(Drill.pool(.WORD, types: Set(Topic.WORD.types), learned: true, scope: sc, cards: [w.id])).count, N2.learnForms(.word(w)).count, "只考学过的词")
    }

    private static func exam() {
        let srs = Srs(tmp("srs")), rec = Records(tmp("rec"))
        let ids = Drill.pick(Drill.all(.VERB), 5, rnd(5))
        let s = Session(.fixed(ids, "动词", .end), srs, rec, scope: Scope(), rnd: rnd(5))
        eq(s.queue.count, 5, "题数")
        s.answer(s.current!.answer, 2)
        s.go(1, seconds: 2)
        s.answer(bad(s.current!), 3)
        s.mark()
        s.go(4, seconds: 3)
        s.answer(bad(s.current!), 1)
        s.answer(s.current!.answer, 2) // 交卷前可以改
        s.next()
        eq(s.index, 4, "整组模式不自动前进")
        eq(srs.today()[0], 0, "交卷前不计分")
        ok(srs.cards.isEmpty && !s.finished, "交卷前不进错题本")
        eq(s.queue.count, 5, "整组模式不插重考")
        // 存档再恢复
        let r = Session(through(s.saved(seconds: 2)), srs, rec)
        ok(zip(r.queue, s.queue).allSatisfy { same($0.q, $1.q) && $0.chosen == $1.chosen && $0.marked == $1.marked }, "恢复后题目、选项、标记不变")
        eq(r.index, 4, "恢复位置")
        eq(r.blank, 2, "未答数")
        eq(r.queue[1].seconds, 3, "用时")
        r.submit(); r.submit()
        eq(srs.today(), [3, 2], "交卷计分一次，未答不算")
        eq(srs.cards.count, 1, "只有答错的进错题本")
        r.answer(0, 1)
        eq(r.queue[4].chosen, s.queue[4].chosen, "交卷后不能改")
        ok(r.finished && r.current == nil, "交卷后结束")
        // 交卷前的存档再交一次
        let again = Session(through(s.saved(seconds: 2)), srs, rec)
        again.submit()
        eq(srs.today(), [3, 2], "重交不重复计分")
    }

    private static func resumeNow() {
        let srs = Srs(tmp("srs")), rec = Records(tmp("rec"))
        let s = Session(.fixed(Drill.pick(Drill.all(.PARTICLE), 6, rnd(4)), "助词"), srs, rec, scope: Scope(), rnd: rnd(4))
        let before = s.current!
        s.hint()
        let fresh = Session(through(s.saved(seconds: 7)), srs, rec)
        ok(same(fresh.current!, before) && fresh.slot!.hinted && fresh.slot!.seconds == 7, "没答时恢复")
        s.answer(bad(s.current!), 3)
        let a = Session(through(s.saved(seconds: 9)), srs, rec)
        ok(a.currentAnswered && a.slot!.chosen == s.slot!.chosen, "答完停在解析")
        eq(a.slot!.seconds, 3, "答后停留不算用时")
        eq(a.queue.count, 7, "重考还在")
        a.answer(a.slot!.q.answer, 1)
        eq(srs.today()[0], 1, "恢复后不能重答")
        a.next()
        while !a.finished { a.answer(a.current!.answer, 1); a.next() }
        eq(srs.today(), [7, 6], "全部答完")
        eq(a.first.count, 6, "首次作答数")
        eq(a.first.filter(\.ok).count, 5, "首次正确")
        // 中途退出时恰好没存上：旧存档里这题还没答，再答也不重复计分
        let old = Session(fresh.saved(seconds: 1), srs, rec)
        old.answer(old.current!.answer, 1)
        eq(srs.today()[0], 7, "同一题次只记一次")
    }

    private static func twice() {
        let url = tmp("rec")
        let rec = Records(url)
        ok(rec.claim("a", "0") && !rec.claim("a", "0") && rec.claim("b", "0"), "题次防重")
        ok(!Records(url).claim("a", "0"), "重启后仍防重")
        rec.release("a")
        ok(Records(url).claim("a", "0"), "结束后清掉")
    }

    private static func memory() -> N2Memory {
        let m = N2Memory(tmp("n2"))
        m.today = { 1000 }
        m.random = { 0.5 }
        return m
    }

    private static func n2Resume() {
        for k in N2Kind.allCases {
            let m = memory(), rec = Records(tmp("rec"))
            var n = 0
            var s = N2Session(m, k, learning: true, rec: rec, rnd: rnd(1))
            s.counted = { _ in n += 1 }
            let items = s.items.map(\.id)
            s.show()
            var steps = 0
            var wrongOnce = false
            // 每走一步都存档、恢复一次
            while !s.finished && steps < 200 {
                steps += 1
                let q = s.question
                let sv = through(s.saved(seconds: 1))
                s = N2Session(sv, m, rec)!
                s.counted = { _ in n += 1 }
                if let q { ok(s.question.map { $0.options == q.options && $0.answer == q.answer && $0.item == q.item } == true, "\(k.label) 恢复后题目变了") }
                if let q = s.question {
                    s.answer(wrongOnce ? q.answer : nil, seconds: 1)
                    wrongOnce = true
                    let old = N2Session(sv, m, rec)!
                    old.counted = { _ in n += 1 }
                    let c = m.cards
                    old.answer(q.answer, seconds: 1)
                    ok(m.cards == c, "旧存档再答不推进复习")
                    s = N2Session(through(s.saved(seconds: 1)), m, rec)!
                    s.counted = { _ in n += 1 }
                    ok(s.answered && s.answer(q.answer, seconds: 1) == nil, "恢复后不能重答")
                }
                s.next()
            }
            ok(s.finished, "\(k.label) 走到底")
            eq(s.items.map(\.id), items, "同一组")
            eq(m.cards.count, k.group, "每条只评一次")
            ok(m.cards.values.allSatisfy { $0.reps == 1 }, "只算一次复习")
            let all = s.items.map { N2.learnForms($0).count }.reduce(0, +)
            eq(n, all + 1, "作答次数")
            eq(s.firstAll, all, "首次作答数")
            eq(s.firstOk, all - 1, "首次正确数")
            eq(s.retries, 1, "重试数")
            eq(k == .word ? rec.day(Srs.key(Date())).word : rec.day(Srs.key(Date())).grammar, k.group, "新学条目")
            eq(rec.misses(fixed: false).count, 1, "错题索引")
            eq(rec.misses(fixed: false).first?.miss.choice, nil, "不认识没有选项")
        }
    }

    private static func n2Drill() {
        let srs = Srs(tmp("srs")), rec = Records(tmp("rec")), m = memory()
        m.grade(N2.words[0].id, .good)
        let cards = m.cards, left = m.leftToday(.word)
        let s = Session(.fixed(Drill.pick(Drill.all(.WORD), 6, rnd(2)) + Drill.pick(Drill.all(.GRAMMAR), 2, rnd(2)), "混合"), srs, rec, scope: Scope(), rnd: rnd(2))
        eq(s.queue.count, 8, "题数")
        let miss = s.current!.id
        s.answer(bad(s.current!), 1); s.next()
        while !s.finished { s.answer(s.current!.answer, 1); s.next() }
        ok(m.cards == cards && m.leftToday(.word) == left, "专项不改复习安排和新学量")
        ok(srs.cards.isEmpty, "不进基础错题本")
        eq(srs.today(), [9, 8], "计入做题数")
        eq(rec.misses(fixed: false).map(\.id), [miss], "进 N2 错题")
        eq(rec.miss(miss)?.from, .drill, "来源")
        eq(rec.total, DayLog(), "不算新学")
    }

    private static func misses() {
        let rec = Records(tmp("rec")), id = "n2|g|1|填空"
        rec.n2Answer(id, ok: true, choice: nil, from: .learn, retry: false)
        ok(rec.miss(id) == nil, "没错过不建记录")
        rec.n2Answer(id, ok: false, choice: "x", from: .review, retry: false, now: 5)
        rec.n2Answer(id, ok: true, choice: nil, from: .review, retry: true)
        ok(rec.miss(id)?.fixed == nil, "当场重考不算纠正")
        rec.n2Answer(id, ok: true, choice: nil, from: .drill, retry: false, now: 9)
        eq(rec.miss(id)?.fixed, 9, "以后独立答对算纠正")
        eq(rec.misses(fixed: true).count, 1, "纠正后仍可回查")
        rec.n2Answer(id, ok: false, choice: "y", from: .drill, retry: false, now: 10)
        ok(rec.miss(id)!.times == 2 && rec.miss(id)!.fixed == nil && rec.miss(id)!.choice == "y", "再错重新算")
        rec.removeMiss(id)
        ok(rec.miss(id) == nil, "移出")
    }

    private static func marks() {
        let url = tmp("rec"), rec = Records(url), k = "n2:\(N2.words[0].id)"
        rec.star(k, true, now: 1)
        rec.setNote(k, "  我的记法\n第二行 ", now: 2)
        rec.star(k, false)
        eq(rec.note(k), "我的记法\n第二行", "取消收藏不删笔记")
        rec.star("v:書く", true, now: 3); rec.star(k, true, now: 4)
        let r = Records(url)
        eq(r.stars, [k, "v:書く"], "重启后收藏还在")
        eq(r.notes, [k], "重启后笔记还在")
        r.setNote(k, " ")
        ok(Records(url).notes.isEmpty, "清空笔记")
        // 不同来源的同名内容互不影响
        ok(!r.starred("k:行く") && !r.starred("v:行く"), "命名空间")
        for key in [k, "v:書く", "a:高い", "p:de", "s:\(Particles.items[0].id)", "k:行く", "l:v.class/kaku", "q:v|書く|TE|F", "q:\(Drill.all(.WORD)[0])"] {
            ok(Entry.of(key)?.key == key, "找不到条目 \(key)")
        }
        for key in ["", "n2:w|没有|x", "v:无", "x:1", "q:坏"] { ok(Entry.of(key) == nil, "坏键 \(key)") }
    }

    private static func broken() {
        let url = tmp("rec")
        try! "{坏掉".write(to: url, atomically: true, encoding: .utf8)
        _ = Records(url)
        try! #"{"version":99,"data":{}}"#.write(to: url, atomically: true, encoding: .utf8)
        let r = Records(url)
        r.star("v:書く", true)
        let base = url.deletingPathExtension()
        eq(try? String(contentsOf: base.appendingPathExtension("bad.json"), encoding: .utf8), "{坏掉", "第一次损坏的原文件")
        ok((try? String(contentsOf: base.appendingPathExtension("bad2.json"), encoding: .utf8))?.contains("99") == true, "更新版本的存档也留着")
        ok(Records(url).starred("v:書く"), "之后正常保存")
    }

    /// 1.8 的两份存档在新版里原样可用，第二次启动也一样
    private static func upgrade() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("up-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let su = dir.appendingPathComponent("srs.json"), nu = dir.appendingPathComponent("n2memory.json")
        let w = N2.words[0].id
        try! #"{"cards":[{"id":"v|書く|TE|F","step":2,"ease":2.4,"iv":4320,"due":1700000000000,"lapses":1,"rev":2,"added":1,"lw":2,"m":false,"lc":"書いで"}],"days":{"2026-12-20":[10,8]}}"#.write(to: su, atomically: true, encoding: .utf8)
        try! #"{"cards":{"\#(w)":{"s":3.1,"d":5.2,"last":20800,"due":20803,"added":20800,"reps":1,"lapses":0}},"daily":{"w":30},"known":true}"#.write(to: nu, atomically: true, encoding: .utf8)
        let raw = [try! Data(contentsOf: su), try! Data(contentsOf: nu)]
        for time in 1...2 {
            let srs = Srs(su), m = N2Memory(nu), rec = Records(dir.appendingPathComponent("records.json"))
            let d = Drafts(dir.appendingPathComponent("drafts.json"), rec)
            eq(srs.cards["v|書く|TE|F"]?.intervalMin, 4320, "第 \(time) 次启动：错题")
            eq(srs.totalAnswered(), 10, "第 \(time) 次启动：做题数")
            eq(m.cards[w]?.due, 20803, "第 \(time) 次启动：N2 记忆")
            ok(m.perDay(.word) == 30 && m.includeKnown, "第 \(time) 次启动：计划")
            ok(rec.misses(fixed: false).isEmpty && rec.total == DayLog(), "不虚构历史")
            eq(rec.since, Srs.key(Date()), "从升级日统计")
            ok(d.all.isEmpty, "没有草稿")
        }
        eq([try! Data(contentsOf: su), try! Data(contentsOf: nu)], raw, "只打开不改动旧档")
        ok(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("srs.bad.json").path), "没有误判损坏")
    }

    private static func books() {
        let m = memory()
        let s = N2Session(m, .grammar, learning: true, rnd: rnd(1))
        while !s.finished { if let q = s.question { s.answer(q.answer, seconds: 1) }; s.next() }
        eq(m.learned(.grammar), 3, "语法进度")
        eq(m.learned(.word), 0, "单词不受影响")
        eq(m.learned(.grammar) + m.queue(.grammar).count, N2.grammar.count, "总数对得上")
        let known = N2.words.filter(\.known).count
        eq(m.queue(.word).count, N2.words.count - known, "排除已掌握")
        m.setIncludeKnown(true)
        eq(m.queue(.word).count, N2.words.count, "包含已掌握")
    }

    private static func search() {
        func top(_ q: String, _ g: Entry.Group) -> Search.Hit? { Search.find(q).first { $0.group == g }?.hits.first }
        eq(Search.norm(" ﾀﾍﾞﾙ　ＡＢ 〜カード"), "たべるabかーど", "规范化")
        eq(top("たべる", .verb)?.entry.title, "食べる", "假名")
        eq(top("タベル", .verb)?.entry.title, "食べる", "片假名")
        eq(top("書いて", .verb)?.entry.title, "書く", "变形")
        ok(top("書いて", .verb)?.match?.contains("て形") == true, "说明是哪种变形")
        eq(top("よくない", .adj)?.entry.title, "いい", "形容词变形")
        ok(Search.find("图书馆").contains { $0.group == .sentence }, "例句译文")
        ok(top("召し上がる", .keigo)?.entry.title.contains("食べる") == true, "敬语")
        ok(Search.find("わけではない").contains { $0.group == .grammar }, "语法")
        ok(Search.find("词尾").contains { $0.group == .step }, "课堂题干")
        ok(Search.find("書いて").first?.group == .verb, "变形完全对上的排最前")
        ok(Search.find("  ").isEmpty && Search.find("〜").isEmpty, "空搜索")
        ok(Search.find("zzz没有").isEmpty, "搜不到")
        let w = N2.words[0]
        eq(top(w.w, .word)?.entry.title, w.w, "单词写法")
        for f in Search.find("の") { ok(f.hits.count <= 20 && f.total >= f.hits.count, "每组上限") }
        // 每个结果都能打开
        for q in ["の", "分", "する", "て"] { for f in Search.find(q) { for h in f.hits { ok(Entry.of(h.entry.key) == h.entry, "打不开 \(h.entry.key)") } } }
    }

    private static func like() {
        for key in ["n2:\(N2.words[0].id)", "n2:g|\(N2.grammar[0].no)", "v:書く", "a:高い", "p:de", "s:\(Particles.items[0].id)", "k:行く", "q:v|書く|TE|F", "q:k|w|伺う|I", "q:p|\(Particles.items[0].id)|F", "l:v.class/kaku"] {
            let ids = Drill.like(key, rnd(1))
            ok(ids.count >= 3 && ids.count <= 10, "\(key) 同类题 \(ids.count)")
            eq(Set(ids).count, ids.count, "\(key) 重复")
            for i in ids { ok(QuestionFactory.build(i, rnd(1)) != nil, "\(i) 出不成题") }
        }
    }

    private static func chapters() {
        for t in Track.allCases {
            let cs = Chapter.of[t]!
            eq(cs.flatMap(\.lessons).map(\.id), Course.byTrack[t]!.map(\.id), "\(t.label) 顺序不变")
            eq(Set(cs.map(\.name)).count, cs.count, "\(t.label) 章名重复")
            ok(cs.count >= 2 && cs.allSatisfy { $0.lessons.count <= 12 }, "\(t.label) 章节大小 \(cs.map(\.lessons.count))")
        }
    }

    private static func clock() {
        var c = Clock(5)
        c.pause()
        let a = c.seconds
        Thread.sleep(forTimeInterval: 0.05)
        eq(c.seconds, a, "暂停时不走")
        c.resume(); c.resume()
        Thread.sleep(forTimeInterval: 0.05)
        ok(c.seconds > a && c.seconds < a + 1, "恢复后接着走")
    }

    private static func drafts() {
        let url = tmp("drafts"), rec = Records(tmp("rec")), srs = Srs(tmp("srs")), d = Drafts(url, rec)
        let l = Course.all[0]
        let s = Session(.lesson(l), srs, rec, scope: Scope(), rnd: rnd(1))
        s.answer(s.current!.answer, 1)
        d.put(s.saved(seconds: 1))
        let back = Drafts(url, rec).quiz(QuizSpec.lesson(l).slot)
        eq(back?.id, s.id, "小测按课恢复")
        eq(back?.answered, 1, "已答数")
        for _ in 0..<12 { d.put(Session(.fixed(["v|書く|TE|F"], "x"), srs, rec, scope: Scope()).saved(seconds: 0)) }
        eq(d.all.count, Drafts.limit, "草稿数上限")
        d.dropQuiz(d.all[0].spec.slot)
        eq(Drafts(url, rec).all.count, Drafts.limit - 1, "放弃一组")
        let m = memory(), n = N2Session(m, .word, learning: true, rec: rec)
        d.put(n.saved(seconds: 0))
        eq(Drafts(url, rec).n2(N2Session.slot(.word, true))?.id, n.id, "N2 学习恢复")
        d.dropN2(N2Session.slot(.word, true))
        ok(Drafts(url, rec).n2(N2Session.slot(.word, true)) == nil, "学完清掉")
    }

    private static func reasons() {
        for t in [Topic.VERB, .ADJ, .PARTICLE, .KEIGO, .WORD, .GRAMMAR] {
            for id in Drill.pick(Drill.all(t), 150, rnd(6)) {
                guard let q = QuestionFactory.build(id, rnd(1)) else { continue }
                ok(!q.reason.trimmed.isEmpty && !q.reason.hasPrefix("✔"), "\(id) 没有关键依据")
                if t.n2 { ok(q.item != nil && N2Question(q)?.options.map(\.text) == q.options.map(\.text), "\(id) 转换") }
            }
        }
    }
}
