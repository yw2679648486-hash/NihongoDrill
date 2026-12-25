import Foundation

/// N2 单词和语法：记忆模型对照官方数据、题目质量、学习流程
enum N2Checks {
    static let all: [(String, () -> Void)] = [
        ("FSRS 官方数据", vectors), ("N2 语法表", grammar), ("N2 语法题", grammarQuestions), ("N2 单词题", wordQuestions),
        ("N2 学习流程", learning), ("N2 复习流程", reviewing), ("N2 每日量", quota), ("N2 存档", file), ("N2 朗读", voice),
    ]
    private static func ok(_ c: Bool, _ m: @autoclosure () -> String) { Checks.ok(c, m()) }
    private static func eq<T: Equatable>(_ a: T, _ b: T, _ m: String) { Checks.eq(a, b, m) }
    private static func memory(_ day: Int = 1000) -> N2Memory {
        let m = N2Memory(FileManager.default.temporaryDirectory.appendingPathComponent("n2-\(UUID().uuidString).json"))
        m.today = { day }
        m.random = { 0.5 }
        return m
    }

    /// py-fsrs tests/test_basic.py 的数据
    private static func vectors() {
        let gs: [Fsrs.Grade] = [.good, .good, .good, .good, .good, .good, .again, .again, .good, .good, .good, .good, .good]
        let want = [0, 2, 11, 46, 163, 498, 0, 0, 2, 4, 7, 12, 21]
        var st: Fsrs.State?, gap = 0
        for (i, g) in gs.enumerated() {
            st = Fsrs.next(st, g, days: gap)
            // 官方流程里这几次处在当天的学习步骤，间隔按 0 天算
            gap = want[i] == 0 ? 0 : Fsrs.interval(st!.s)
            eq(gap, want[i], "第 \(i + 1) 次的间隔")
        }
        var m: Fsrs.State?
        for (g, d) in zip([Fsrs.Grade.again, .good, .good, .good, .good, .good], [0, 0, 1, 3, 8, 21]) { m = Fsrs.next(m, g, days: d) }
        ok(abs(m!.s - 53.62691) < 1e-4, "稳定性 \(m!.s)")
        ok(abs(m!.d - 6.3574867) < 1e-4, "难度 \(m!.d)")
        var e: Fsrs.State?
        for _ in 0..<10 { e = Fsrs.next(e, .easy, days: 0) }
        eq(e!.d, 1, "连续点容易")
        ok(abs(Fsrs.recall(10, 10) - 0.9) < 1e-9, "隔 S 天回忆率是 90%")
        for i in [1, 2, 3, 7, 20, 100, 1000] { for r in [0, 0.5, 0.999] {
            let f = Fsrs.fuzzed(i, r)
            ok(f >= min(i, 2) && abs(f - i) <= max(1, i / 5 + 2), "抖动 \(i) → \(f)")
        } }
    }

    private static func grammar() {
        let gs = N2.grammar
        eq(gs.count, 335, "语法条数")
        eq(Set(gs.map(\.no)).count, gs.count, "编号重复")
        eq(Set(gs.map(\.title)).count, gs.count, "标题重复")
        for g in gs {
            ok(g.ex1.contains("【") && g.ex2.contains("【"), "\(g.no) 例句没标位置")
            eq(g.wrong.count, 3, "\(g.no) 干扰项数")
            ok(!g.wrong.contains(g.answer), "\(g.no) 干扰项和答案相同")
            ok(![g.zh, g.join, g.ex1Zh, g.ex2Zh, g.tip].contains(""), "\(g.no) 有空栏")
            ok(!g.blank.contains("【") && !g.blank.contains("】"), "\(g.no) 挖空")
            eq(g.blank.replacingOccurrences(of: "（　　）", with: g.answer), N2Grammar.plain(g.ex2), "\(g.no) 填回去")
        }
        // 每次学的 3 条不能是同一类
        for i in gs.indices.dropLast(12) { ok(!gs[(i + 1)..<min(i + 3, gs.count)].contains { $0.cat == gs[i].cat }, "相邻语法同类：\(gs[i].title)") }
    }

    private static func check(_ q: N2Question, _ tag: String) {
        ok(q.options.count == 4, "\(tag): \(q.options.count) 个选项")
        ok(Set(q.options.map(\.text)).count == q.options.count, "\(tag): 选项重复 \(q.options.map(\.text))")
        ok(q.options.allSatisfy { !$0.text.isEmpty }, "\(tag): 空选项")
        ok(q.options[q.answer].note == nil, "\(tag): 答案位置")
    }

    private static func grammarQuestions() {
        for g in N2.grammar { for f in [N2Form.context, .fill, .point] { for r in 0..<4 {
            let q = N2.ask(.grammar(g), f, KRandom(seed: Int64(r)))
            check(q, "\(g.id) \(f.rawValue)")
            if f != .fill {
                let others = q.options.indices.filter { $0 != q.answer }.map { q.options[$0] }
                ok(!others.contains { f == .context ? $0.text == g.zh : $0.note == g.zh }, "\(g.id) 干扰项意思相同")
            }
        } } }
    }

    private static func wordQuestions() {
        let ws = N2.words
        eq(Set(ws.map(\.id)).count, ws.count, "单词 id 重复")
        let real = Dictionary(grouping: ws, by: \.bare).mapValues { Set($0.map(\.kana)) }
        // 完整词表很大，分几路同时查
        let n = 8, lock = NSLock()
        var bad: [String] = []
        N2.preload()
        DispatchQueue.concurrentPerform(iterations: n) { k in
            var mine: [String] = []
            for i in stride(from: k, to: ws.count, by: n) {
                let w = ws[i]
                for f in N2.learnForms(.word(w)) {
                    let q = N2.ask(.word(w), f, KRandom(seed: Int64(i)))
                    let t = q.options.map(\.text)
                    if t.count != 4 || Set(t).count != 4 || t.contains("") { mine.append("\(w.id) \(f.rawValue): \(t)") }
                    if f == .reading, t.indices.contains(where: { $0 != q.answer && real[w.bare]!.contains(t[$0]) }) { mine.append("\(w.id) 错误读音其实是对的 \(t)") }
                    if (f == .sound || f == .meaning) && w.short.isEmpty { mine.append("\(w.id) 没有释义") }
                }
            }
            lock.lock(); bad += mine; lock.unlock()
        }
        eq(bad.count, 0, "有问题的单词题 \(bad.prefix(10))")
        print("  词表 \(ws.count) 个（\(N2.source)），有例句 \(ws.filter { $0.ex != nil }.count) 个")
    }

    private static func play(_ s: N2Session, _ right: (N2Item, Int) -> Bool) -> Int {
        var n = 0, asked: [String: Int] = [:]
        while !s.finished && n < 500 {
            n += 1
            if let q = s.question {
                asked[q.item.id, default: 0] += 1
                let good = right(q.item, asked[q.item.id]!)
                s.next()
                ok(s.question != nil, "没作答不能前进")
                s.answer(good ? q.answer : nil, seconds: 3)
                ok(s.answer(q.answer, seconds: 3) == nil, "同一题只算一次")
            }
            s.next()
        }
        return n
    }

    private static func learning() {
        for k in N2Kind.allCases {
            let m = memory()
            let s = N2Session(m, k, learning: true, rnd: KRandom(seed: 1))
            eq(s.items.count, k.group, "\(k.label)一组的数量")
            ok(s.question == nil, "先看卡片")
            // 第一个错一次，第二个错三次，其余全对
            let a = s.items[0].id, b = s.items[1].id
            let n = play(s) { i, t in i.id == a ? t != 1 : i.id == b ? t > 3 : true }
            ok(s.finished && n < 100, "\(k.label)学习能走完")
            eq(m.cards.count, k.group, "\(k.label)都记进度")
            eq(s.results.first { $0.item.id == a }!.grade, .hard, "错一次")
            eq(s.results.first { $0.item.id == b }!.grade, .again, "错三次")
            eq(s.results.first { $0.item.id == s.items[2].id }!.grade, .good, "全对")
            eq(m.cards[s.items[2].id]!.due, 1002, "全对两天后复习")
            eq(m.cards[b]!.due, 1001, "没记住的明天复习")
            ok(!m.queue(k).contains { m.cards[$0.id] != nil }, "学过的不再当新内容")
            // 「我认识」：答对直接排远，答错回到正常流程
            let m2 = memory(), s2 = N2Session(m2, k, learning: true, rnd: KRandom(seed: 1))
            s2.claim(); s2.claim()
            let c = s2.items[0].id, d = s2.items[1].id
            var count = 0
            _ = play(s2) { i, t in if i.id == c { count += 1 }; return i.id == d ? t > 1 : true }
            eq(count, 1, "我认识：只考一题")
            eq(s2.results.first { $0.item.id == c }!.grade, .easy, "我认识且答对")
            ok(m2.cards[c]!.due >= 1007, "认识的排到一周后 \(m2.cards[c]!.due)")
            eq(s2.results.first { $0.item.id == d }!.grade, .hard, "说认识但答错")
        }
    }

    private static func reviewing() {
        let m = memory()
        _ = play(N2Session(m, .grammar, learning: true, rnd: KRandom(seed: 2))) { _, _ in true }
        eq(m.dueCount(.grammar), 0, "当天不复习")
        m.today = { 1003 }
        eq(m.dueCount(.grammar), 3, "两天后到期")
        let before = m.cards
        let s = N2Session(m, .grammar, learning: false, rnd: KRandom(seed: 2))
        let miss = s.items[0].id
        _ = play(s) { i, t in i.id == miss ? t > 1 : true }
        eq(s.results.count, 3, "每条只评一次")
        eq(m.cards[miss]!.lapses, 1, "记一次遗忘")
        ok(m.cards[miss]!.s < before[miss]!.s && m.cards[miss]!.due == 1004, "忘了：明天再来")
        for i in s.items.dropFirst() { ok(m.cards[i.id]!.s > before[i.id]!.s && m.cards[i.id]!.due > 1007, "记得：间隔变长") }
        eq(N2.reviewForm(s.items[0], 1), .fill, "语法第一次复习考填空")
        let slow = memory()
        _ = play(N2Session(slow, .word, learning: true, rnd: KRandom(seed: 2))) { _, _ in true }
        slow.today = { 1003 }
        let t = N2Session(slow, .word, learning: false, rnd: KRandom(seed: 2))
        t.answer(t.question!.answer, seconds: 40)
        eq(t.results[0].grade, .hard, "想很久算困难")
    }

    private static func quota() {
        let m = memory()
        eq(m.leftToday(.grammar), 3, "默认语法量")
        m.setPerDay(.word, 7)
        _ = play(N2Session(m, .word, learning: true)) { _, _ in true }
        eq(m.leftToday(.word), 2, "剩余")
        eq(m.nextGroup(.word).count, 2, "补齐当天的量")
        _ = play(N2Session(m, .word, learning: true)) { _, _ in true }
        eq(m.leftToday(.word), 0, "学完")
        eq(m.nextGroup(.word).count, 5, "还想学就再来一组")
        m.today = { 1001 }
        eq(m.leftToday(.word), 7, "第二天")
        let known = N2.words.filter(\.known).count, q = m.queue(.word).count
        ok(known > 0, "样例里要有已掌握的词")
        m.setIncludeKnown(true)
        eq(m.queue(.word).count, q + known, "已掌握的词默认不出")
        // 一组里不能有相同汉字
        for seed in 0..<20 {
            let g = N2.pickGroup(m.queue(.word).shuffled(KRandom(seed: Int64(seed))), 5)
            let ks = g.flatMap { i -> [Character] in if case .word(let w) = i { return Array(Set(w.kanji)) } else { return [] } }
            eq(Set(ks).count, ks.count, "同组汉字重复 \(g.map(\.title))")
        }
    }

    private static func file() {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("n2-\(UUID().uuidString).json")
        let a = N2Memory(u)
        a.grade("g|5", .good); a.grade("w|分析|ぶんせき", .again); a.setPerDay(.word, 30)
        let b = N2Memory(u)
        eq(b.cards, a.cards, "重开后进度还在")
        eq(b.perDay(.word), 30, "重开后设置还在")
        try! Data("坏".utf8).write(to: u)
        eq(N2Memory(u).cards.count, 0, "坏存档")
        ok(FileManager.default.fileExists(atPath: u.deletingPathExtension().appendingPathExtension("bad.json").path), "坏存档留副本")
        ok(abs(N2Memory.day() - Int(Date().timeIntervalSince1970 / 86400)) <= 1, "日期")
    }

    /// 每个单词、每句例句都有音频，而且每段都是完整的 AAC
    private static func voice() {
        let env = ProcessInfo.processInfo.environment
        let u = URL(fileURLWithPath: env["N2_VOICE"] ?? "Assets/n2voice.bin")
        guard let v = VoicePack(u) else { return ok(false, "音频包打不开 \(u.path)") }
        // 只给了完整词表、没给完整音频包时，只查样例包本身
        if env["N2_JSON"] == nil || env["N2_VOICE"] != nil {
            for w in N2.words {
                ok(v.clip(w.id) != nil, "单词没有音频 \(w.id)")
                if let e = w.ex { ok(v.clip(e) != nil, "例句没有音频 \(e)") }
            }
        }
        if env["N2_VOICE"] != nil { for g in N2.grammar { for e in [g.ex1, g.ex2] { ok(v.clip(N2Grammar.plain(e)) != nil, "语法例句没有音频 \(e)") } } }
        speech(v, env["N2_VOICE"] != nil)
        for k in v.keys {
            let d = [UInt8](v.clip(k) ?? Data())
            var i = 0, frames = 0
            while i + 7 <= d.count, d[i] == 0xFF, d[i + 1] & 0xF0 == 0xF0 {
                i += Int(d[i + 3] & 3) << 11 | Int(d[i + 4]) << 3 | Int(d[i + 5]) >> 5
                frames += 1
            }
            let sec = Double(frames) * 1024 / 24000
            ok(i == d.count && sec > 0.25 && sec < 30, "音频不完整 \(k) \(sec) 秒")
        }
        ok(v.clip("没有这一条") == nil, "不存在的键")
        let bad = FileManager.default.temporaryDirectory.appendingPathComponent("v-\(UUID().uuidString).bin")
        for s in ["", "N2V1", "N2V1\u{7f}\u{7f}\u{7f}\u{0}{}", "其他文件"] { try! Data(s.utf8).write(to: bad); ok(VoicePack(bad) == nil, "坏音频包") }
        try? FileManager.default.removeItem(at: bad)
    }

    /// 变形、助词、敬语：每道题、每个例子、每个课堂步骤要读的内容都在清单里，完整音频包里都有
    private static func speech(_ v: VoicePack, _ full: Bool) {
        let list = Set(Speech.all.map(\.say.clip))
        eq(list.count, Speech.all.count, "朗读清单有重复")
        func has(_ c: Conj, _ tag: String) {
            ok(list.contains(c.clip), "不在朗读清单里 \(tag) \(c.clip)")
            ok(!c.reading.isEmpty && !c.clip.contains(where: { "＿«»【】".contains($0) }), "朗读内容有符号 \(tag) \(c.clip)")
            if full { ok(v.clip(c.clip) != nil, "没有音频 \(tag) \(c.clip)") }
        }
        for i in Speech.all { has(i.say, "清单") }
        let rnd = KRandom(seed: 5)
        for t in Topic.allCases { for _ in 0..<1500 { if let q = QuestionFactory.random(t, rnd) { has(q.say, q.id) } } }
        for v in Verbs.all { has(v.word, "动词页"); for f in VForm.allCases where Conjugator.available(v, f) { has(Conjugator.conj(v, f), "动词页") } }
        for l in Course.all {
            for s in Classroom.allSteps(l) { if let c = s.say { has(c, s.id) }; for e in s.examples { has(e.say, s.id) } }
            for c in l.cards { for e in c.ex { has(e.say, l.id) } }
        }
        // 写了假名的步骤：正文里的假名部分必须都在读音里，保证取对了要读的那一段
        for l in Course.all { for s in Classroom.allSteps(l) where s.speak != nil {
            var r = Substring(s.say!.reading)
            for ch in s.say!.surface where "ぁ"..."ん" ~= ch {
                guard let i = r.firstIndex(of: ch) else { ok(false, "写法和假名对不上 \(s.id) \(s.say!)"); break }
                r = r[r.index(after: i)...]
            }
        } }
    }

    /// 打印一些题目供人工看
    static func samples() {
        for (i, w) in N2.words.shuffled(KRandom(seed: 9)).take(22).enumerated() { for f in N2.learnForms(.word(w)) {
            let q = N2.ask(.word(w), f, KRandom(seed: Int64(i)))
            print("[\(f.rawValue)] \(q.body) → " + q.options.enumerated().map { ($0.offset == q.answer ? "✓" : "") + $0.element.text }.joined(separator: " / "))
        } }
        for (i, g) in N2.grammar.take(14).enumerated() { for f in [N2Form.context, .point] {
            let q = N2.ask(.grammar(g), f, KRandom(seed: Int64(i)))
            print("[\(f.rawValue)] \(q.body) → " + q.options.enumerated().map { ($0.offset == q.answer ? "✓" : "") + $0.element.text }.joined(separator: " / "))
        } }
        let m = N2Memory(FileManager.default.temporaryDirectory.appendingPathComponent("x-\(UUID().uuidString)"))
        for _ in 0..<4 { let g = m.nextGroup(.word); print(g.map(\.title)); g.forEach { m.grade($0.id, .good) } }
    }
}
