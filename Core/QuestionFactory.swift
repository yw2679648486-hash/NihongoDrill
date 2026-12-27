import Foundation

enum Topic: String, CaseIterable, Codable {
    case VERB, ADJ, PARTICLE, KEIGO, WORD, GRAMMAR
    /// 基础四类；N2 两类另有自己的学习和复习安排
    static let allCases: [Topic] = [.VERB, .ADJ, .PARTICLE, .KEIGO]
    var n2: Bool { self == .WORD || self == .GRAMMAR }
    var label: String {
        switch self {
        case .VERB: return "动词变形"
        case .ADJ: return "形容词变形"
        case .PARTICLE: return "助词"
        case .KEIGO: return "敬语"
        case .WORD: return "N2 词汇"
        case .GRAMMAR: return "N2 语法"
        }
    }
    /// 有哪些题型
    var types: [QType] {
        switch self {
        case .VERB: return [.FILL, .MEAN, .FUNC, .CLASS]
        case .ADJ, .PARTICLE: return [.FILL, .MEAN, .FUNC]
        case .KEIGO: return [.FILL, .FUNC]
        case .WORD: return [.WMEAN, .READ, .SOUND, .RECALL]
        case .GRAMMAR: return [.CONTEXT, .FILL, .POINT]
        }
    }
}

enum QType: String, Codable {
    case FILL = "填空", FUNC = "作用", MEAN = "意思", CLASS = "分类"
    // N2 的题型，名字和 N2Form 相同
    case WMEAN = "词义", READ = "读音", SOUND = "看假名想意思", RECALL = "看意思想词", CONTEXT = "句中意思", POINT = "看意思选语法"
    var label: String { rawValue }
}

struct Option: Equatable, Codable {
    let text: String
    var sub: String? = nil
    var note: String? = nil
    init(_ text: String, _ sub: String? = nil, _ note: String? = nil) { self.text = text; self.sub = sub; self.note = note }
}

struct Question: Codable {
    let id: String
    let topic: Topic
    let type: QType
    let stem: String // 题目要求（中文）
    let body: String // 日语主体（大字）
    let bodySub: String?
    let hint: String? // 可展开的中文提示
    let options: [Option]
    let answer: Int
    let explain: [String] // 解析（逐行）
    let say: Conj // 朗读的写法和假名
    var speak: String { say.reading }
    var correct: Option { options[answer] }
}

/// 题目 id 规则（错题本靠 id 重新生成题目，每次选项顺序重新打乱）：
///  v|动词|形|F/I/M   a|形容词|形|F/I/M   p|例句id|F/I/M   k|S/K|序号|F   k|w|词|I   k|P/H|序号|F
///  n2|条目 id|题型
enum QuestionFactory {
    static func build(_ id: String, _ rnd: KRandom = KRandom()) -> Question? {
        let f = id.parts("|")
        switch f[0] {
        case "v":
            guard f.count == 4, let v = Verbs.byKanji(f[1]), let form = VForm(rawValue: f[2]) else { return nil }
            return verbQ(v, form, f[3], rnd)
        case "a":
            guard f.count == 4, let a = Adjectives.all.first(where: { $0.kanji == f[1] }), let form = AForm(rawValue: f[2]) else { return nil }
            return adjQ(a, form, f[3], rnd)
        case "p":
            guard f.count == 3, let i = Particles.itemById[f[1]] else { return nil }
            return particleQ(i, f[2], rnd)
        case "k":
            guard f.count == 4 else { return nil }
            return keigoQ(id, f, rnd)
        case "n2":
            guard f.count >= 4, let i = N2.item(f[1..<(f.count - 1)].joined(separator: "|")), let form = N2Form(rawValue: f.last!) else { return nil }
            return Question(N2.ask(i, form, rnd))
        default: return nil
        }
    }

    /// 随机出一道题（已出过的 id 跳过）
    static func random(_ topic: Topic, used: Set<String> = [], _ rnd: KRandom, only: String? = nil, scope: Scope? = nil) -> Question? {
        if let s = scope, !s.has(topic) { return nil }
        for _ in 0..<60 {
            let id: String?
            switch topic {
            case .VERB: id = scope.map { scopedVerbId(rnd, $0) } ?? randomVerbId(rnd)
            case .ADJ:
                let a = Adjectives.all.pick(rnd)!
                let f = (scope?.adjForms.list ?? AForm.allCases).pick(rnd)!
                id = "a|\(a.kanji)|\(f.rawValue)|\(adjType(rnd))"
            case .PARTICLE: id = randomParticleId(rnd, only, scope?.usages)
            case .KEIGO: id = scope.map { scopedKeigoId(rnd, $0) } ?? randomKeigoId(rnd)
            case .WORD, .GRAMMAR: id = nil // 走专项的题目清单
            }
            guard let id, !used.contains(id) else { continue }
            if let q = build(id, rnd) { return q }
        }
        return nil
    }

    // ———————————————— 动词 ————————————————

    private static let meaningForms: [VForm] = [.NAI, .NAKATTA, .TA, .POT, .VOL, .IMP, .PROHIB, .BA, .PASS, .CAUS, .CAUSPASS]
    private static let confusable: [[VForm]] = [
        [.POT, .PASS, .CAUS, .CAUSPASS], [.TE, .TA, .TARA], [.NAI, .NAKATTA, .MASU], [.VOL, .IMP, .PROHIB], [.BA, .TARA, .POT],
    ]

    private static func neighbors(_ f: VForm) -> [VForm] {
        confusable.filter { $0.contains(f) }.flatMap { $0 }.distinct { $0 }.filter { $0 != f }
    }

    /// 填空一半，意思三成，作用两成
    private static func verbType(_ rnd: KRandom) -> String {
        let n = rnd.nextInt(10)
        return n < 5 ? "F" : n < 8 ? "M" : "I"
    }

    private static func adjType(_ rnd: KRandom) -> String {
        let n = rnd.nextInt(10)
        return n < 6 ? "F" : n < 9 ? "M" : "I"
    }

    /// 只出学过的内容
    private static func scopedVerbId(_ rnd: KRandom, _ sc: Scope) -> String? {
        let forms = Conjugator.quizForms.filter { sc.practiceForms.contains($0) }
        if sc.verbClass && (forms.isEmpty || rnd.nextInt(8) == 0) {
            let pool = sc.verbTraps ? Verbs.all : Verbs.all.filter { !Verbs.isTrap($0) }
            return "v|\(pool.pick(rnd)!.kanji)|DICT|C"
        }
        guard let f = forms.pick(rnd) else { return nil }
        let pool = f == .TE ? sc.teVerbs() : Verbs.all.filter { Conjugator.available($0, f) }
        guard let v = pool.pick(rnd) else { return nil }
        return "v|\(v.kanji)|\(f.rawValue)|\(verbType(rnd))"
    }

    private static func scopedKeigoId(_ rnd: KRandom, _ sc: Scope) -> String? {
        var opts: [String] = sc.keigoEntries.isEmpty ? [] : ["E", "E"]
        if sc.keigoP { opts.append("P") }
        if sc.keigoH { opts.append("H") }
        switch opts.pick(rnd) {
        case "E":
            let i = sc.keigoEntries.list.pick(rnd)!
            let e = Keigo.entries[i]
            if rnd.nextInt(3) == 0 { return (e.sonkei + e.kenjo).pick(rnd).map { "k|w|\($0)|I" } }
            if e.sonkei.isEmpty { return "k|K|\(i)|F" }
            if e.kenjo.isEmpty { return "k|S|\(i)|F" }
            return "k|\(["S", "K"].pick(rnd)!)|\(i)|F"
        case "P": return "k|P|\(rnd.nextInt(Keigo.patterns.count))|F"
        case "H": return "k|H|\(Keigo.humbleIndices.pick(rnd)!)|F"
        default: return nil
        }
    }

    // 例外一类与二类多抽一些，专门练“看着像二类”的陷阱
    private static let verbPool = Verbs.all + Verbs.all.filter { Verbs.isTrap($0) || $0.group != .G1 }

    private static func randomVerbId(_ rnd: KRandom) -> String {
        let v = verbPool.pick(rnd)!
        if rnd.nextInt(8) == 0 { return "v|\(v.kanji)|DICT|C" }
        let f = Conjugator.quizForms.filter { Conjugator.available(v, $0) }.pick(rnd)!
        return "v|\(v.kanji)|\(f.rawValue)|\(verbType(rnd))"
    }

    private static func disp(_ v: Verb, _ c: Conj, _ note: String? = nil) -> Option {
        v.group == .KURU ? Option(c.reading, c.surface, note) : adisp(c, note)
    }

    private static func adisp(_ c: Conj, _ note: String? = nil) -> Option { Option(c.surface, c.surface != c.reading ? c.reading : nil, note) }

    private static func relabel(_ v: Verb, _ f: VForm, _ w: Wrong) -> Wrong {
        guard let real = Conjugator.formsOf(v, w.conj).first(where: { $0 != f }) else { return w }
        return Wrong(w.conj, "这是「\(real.label)」，不是题目要的「\(f.label)」")
    }

    /// 典型错误取两个，其余用别的形补足三个，读音不重复
    private static func threeWrongs(_ right: Conj, _ bug: [Wrong], _ other: [Wrong]) -> [Wrong]? {
        var picked: [Wrong] = []
        for w in bug.take(2) + other + bug where picked.count < 3 && !w.conj.same(right) && !picked.contains(where: { $0.conj.same(w.conj) }) {
            picked.append(w)
        }
        return picked.count == 3 ? picked : nil
    }

    private static func verbQ(_ v: Verb, _ f: VForm, _ t: String, _ rnd: KRandom) -> Question? {
        guard Conjugator.available(v, f), f != .DICT || t == "C" else { return nil }
        let c = Conjugator.conj(v, f)
        let head = "\(v.kanji)（\(v.kana)）"
        let sub = c.reading != c.surface ? c.reading : nil
        switch t {
        case "C":
            var ex = ["✔ 正确：\(v.group.label)", "① " + Conjugator.classify(v),
                      "判断流程：する/来る→三类；词尾不是る→一类；る前是あ/う/お段→一类；る前是い/え段→大多二类（例外一类要背）"]
            if Verbs.isTrap(v) { ex.append(Conjugator.trapList) }
            if let p = v.pair { ex.append("⚠ 易混：\(head)↔ \(p)") }
            return assemble(
                "v|\(v.kanji)|DICT|C", .VERB, .CLASS, stem: "「\(head)」是几类动词？", body: v.kanji, bodySub: "\(v.kana) · \(v.zh)", hint: nil,
                correct: Option(v.group.label),
                wrongs: VGroup.allCases.filter { $0 != v.group }.map {
                    Option($0.label, nil, $0 == .G2 && Verbs.isTrap(v) ? "陷阱！「る」前是い/え段，但它是例外一类" : nil)
                },
                explain: ex, say: v.word, rnd)
        case "F":
            let bug = Conjugator.buggy(v, f).map { relabel(v, f, $0) }.shuffled(rnd)
            let other = Conjugator.otherForms(v, f).shuffled(rnd).filter { $0.conj.reading.count >= 2 }
            guard let picked = threeWrongs(c, bug, other) else { return nil }
            return assemble(
                "v|\(v.kanji)|\(f.rawValue)|F", .VERB, .FILL, stem: "把下面的动词变成【\(f.label)】",
                body: v.kanji, bodySub: "\(v.kana) · \(v.zh)", hint: "先判断：它是几类动词？",
                correct: disp(v, c), wrongs: picked.map { disp(v, $0.conj, $0.note) },
                explain: ["✔ 正确：\(c.surface)（\(c.reading)）"] + Conjugator.steps(v, f), say: c, rnd)
        case "I":
            if Conjugator.formsOf(v, c).count > 1 { return nil } // 同形（如二类的可能/被动）不出识别题
            let cand = neighbors(f).shuffled(rnd) + Conjugator.quizForms.shuffled(rnd)
            let pool = cand.filter { $0 != f && Conjugator.available(v, $0) && !Conjugator.conj(v, $0).same(c) }.distinct { $0 }.take(3)
            if pool.count < 3 { return nil }
            return assemble(
                "v|\(v.kanji)|\(f.rawValue)|I", .VERB, .FUNC, stem: "「\(c.surface)」是「\(head)」的哪种形式？起什么作用？",
                body: c.surface, bodySub: sub, hint: nil,
                correct: Option(f.label, f.usage.before("；")),
                wrongs: pool.map { Option($0.label, $0.usage.before("；"), "「\($0.label)」应该是：\(Conjugator.conj(v, $0).surface)") },
                explain: ["✔ 正确：\(f.label)"] + Conjugator.steps(v, f), say: c, rnd)
        case "M":
            func ok(_ x: VForm) -> Bool {
                meaningForms.contains(x) && (x != .PASS || v.vt) && (v.volitional || ![.VOL, .IMP, .PROHIB].contains(x))
            }
            guard ok(f) else { return nil }
            func mean(_ x: VForm) -> String { x.meaningTpl!.replacingOccurrences(of: "{v}", with: v.zh) }
            let cand = neighbors(f).shuffled(rnd) + meaningForms.shuffled(rnd)
            let pool = cand.filter { $0 != f && ok($0) && Conjugator.available(v, $0) }.distinct { $0 }.take(3)
            if pool.count < 3 { return nil }
            return assemble(
                "v|\(v.kanji)|\(f.rawValue)|M", .VERB, .MEAN, stem: "「\(c.surface)」是什么意思？（\(v.kanji)＝\(v.zh)）",
                body: c.surface, bodySub: sub, hint: nil,
                correct: Option(mean(f), f.label),
                wrongs: pool.map { Option(mean($0), $0.label, "这是「\($0.label)」的意思，对应：\(Conjugator.conj(v, $0).surface)") },
                explain: ["✔ 正确：\(mean(f))（\(f.label)）"] + Conjugator.steps(v, f), say: c, rnd)
        default: return nil
        }
    }

    // ———————————————— 形容词 ————————————————

    private static let adjMeaning: [AForm] = [.NEG, .PAST, .NEGPAST, .BA, .ADV, .SOU, .SUGI, .NOUN]

    private static func adjQ(_ a: Adj, _ f: AForm, _ t: String, _ rnd: KRandom) -> Question? {
        func noun(_ x: AForm) -> Bool { x == .NOUN && Adjectives.noNoun.contains(a.kanji) }
        if noun(f) { return nil }
        let c = Adjectives.conj(a, f)
        let steps = Adjectives.steps(a, f)
        let sub = c.reading != c.surface ? c.reading : nil
        switch t {
        case "F":
            let bug = Adjectives.buggy(a, f).shuffled(rnd)
            let other = Adjectives.otherForms(a, f).shuffled(rnd)
            guard let picked = threeWrongs(c, bug, other) else { return nil }
            return assemble(
                "a|\(a.kanji)|\(f.rawValue)|F", .ADJ, .FILL, stem: "把下面的形容词变成【\(f.label)】",
                body: a.kanji, bodySub: "\(a.kana) · \(a.zh)", hint: nil,
                correct: adisp(c), wrongs: picked.map { adisp($0.conj, $0.note) },
                explain: ["✔ 正确：\(c.surface)"] + steps, say: c, rnd)
        case "I":
            if f == .ATTR { return nil }
            let pool = AForm.allCases.filter { $0 != f && $0 != .ATTR && !noun($0) && !Adjectives.conj(a, $0).same(c) }.shuffled(rnd).take(3)
            return assemble(
                "a|\(a.kanji)|\(f.rawValue)|I", .ADJ, .FUNC, stem: "「\(c.surface)」是「\(a.kanji)」的哪种形式？",
                body: c.surface, bodySub: sub, hint: nil,
                correct: Option(f.label, f.usage),
                wrongs: pool.map { Option($0.label, $0.usage, "「\($0.label)」应该是：\(Adjectives.conj(a, $0).surface)") },
                explain: ["✔ 正确：\(f.label)"] + steps, say: c, rnd)
        case "M":
            guard adjMeaning.contains(f) else { return nil }
            func mean(_ x: AForm) -> String { x.meaningTpl!.replacingOccurrences(of: "{a}", with: a.zh) }
            let pool = adjMeaning.filter { $0 != f && !noun($0) }.shuffled(rnd).take(3)
            return assemble(
                "a|\(a.kanji)|\(f.rawValue)|M", .ADJ, .MEAN, stem: "「\(c.surface)」是什么意思？（\(a.kanji)＝\(a.zh)）",
                body: c.surface, bodySub: sub, hint: nil,
                correct: Option(mean(f), f.label),
                wrongs: pool.map { Option(mean($0), $0.label, "这是「\($0.label)」：\(Adjectives.conj(a, $0).surface)") },
                explain: ["✔ 正确：\(mean(f))"] + steps, say: c, rnd)
        default: return nil
        }
    }

    // ———————————————— 助词 ————————————————

    private static let particleByText: [String: Particle] = {
        var m = Dictionary(Particles.all.map { ($0.p, $0) }, uniquingKeysWith: { $1 })
        for (k, id) in [("までに", "made"), ("かどうか", "ka"), ("ぐらい", "kurai"), ("くらい", "kurai"),
                        ("けど", "kedo"), ("けれど", "kedo"), ("てから", "kara"), ("でさえ", "sae")] { m[k] = Particles.byId[id]! }
        return m
    }()

    private static func randomParticleId(_ rnd: KRandom, _ only: String?, _ usages: OSet<String>?) -> String? {
        let pool = Particles.items.filter { (only == nil || $0.particleId == only) && (usages == nil || usages!.contains($0.usageKey)) }
        guard let it = pool.pick(rnd) else { return nil }
        let types = Array("FFFFFIII" + (it.alts.count >= 3 ? "MMM" : ""))
        return "p|\(it.id)|\(types.pick(rnd)!)"
    }

    private static func particleExplain(_ item: PItem, _ head: String) -> [String] {
        let u = Particles.usageMap[item.usageKey]!, p = Particles.byId[item.particleId]!
        var out = [head, "📖 \(item.plain)", "　 ＝ \(item.zh)", "① 用法：「\(item.target)」—— \(u.label)", "② 说明：\(u.explain)"]
        if let e = item.explain { out.append("③ 本题：\(e)") }
        out += p.compare.take(2).map { "⚖ \($0)" }
        if !p.tip.isEmpty { out.append("💡 \(p.tip)") }
        return out
    }

    private static func noteFor(_ s: String) -> String { particleByText[s].map { "「\(s)」：\($0.core)" } ?? "这里不能用「\(s)」" }

    private static func particleQ(_ item: PItem, _ t: String, _ rnd: KRandom) -> Question? {
        let u = Particles.usageMap[item.usageKey]!, p = Particles.byId[item.particleId]!
        switch t {
        case "F":
            return assemble(
                "p|\(item.id)|F", .PARTICLE, .FILL, stem: "在（　　）中填入最合适的助词", body: item.blank, bodySub: nil, hint: item.zh,
                correct: Option(item.target), wrongs: item.distractors.map { Option($0, nil, noteFor($0)) },
                explain: particleExplain(item, "✔ 正确：「\(item.target)」"), say: whole(item.plain), rnd)
        case "I":
            let own = p.usages.filter { $0.key != u.key }.shuffled(rnd)
            let others = p.confuse.compactMap { Particles.byId[$0] }.flatMap(\.usages).shuffled(rnd)
            let labels = (own + others).filter { $0.label != u.label }.distinct(\.label).take(3)
            if labels.count < 3 { return nil }
            return assemble(
                "p|\(item.id)|I", .PARTICLE, .FUNC, stem: "句中的「\(item.target)」起什么作用？", body: item.marked, bodySub: nil, hint: item.zh,
                correct: Option(u.label),
                wrongs: labels.map { Option($0.label, nil, "这是「\(Particles.byId[$0.key.before(".")]!.p)」的用法：\($0.explain)") },
                explain: particleExplain(item, "✔ 正确：\(u.label)"), say: whole(item.plain), rnd)
        case "M":
            if item.alts.count < 3 { return nil }
            return assemble(
                "p|\(item.id)|M", .PARTICLE, .MEAN, stem: "这句话是什么意思？（注意「\(item.target)」）", body: item.marked, bodySub: nil, hint: nil,
                correct: Option(item.zh),
                wrongs: item.alts.take(3).map { Option($0, nil, "意思不对：注意「\(item.target)」＝\(u.label)") },
                explain: particleExplain(item, "✔ 正确：\(item.zh)"), say: whole(item.plain), rnd)
        default: return nil
        }
    }

    // ———————————————— 敬语 ————————————————

    private static let allKeigoWords = Keigo.entries.flatMap { $0.sonkei + $0.kenjo }.distinct { $0 }

    private static func randomKeigoId(_ rnd: KRandom) -> String {
        let n = rnd.nextInt(10)
        if n < 4 {
            let i = rnd.nextInt(Keigo.entries.count)
            let e = Keigo.entries[i]
            let s = e.sonkei.isEmpty ? "K" : e.kenjo.isEmpty ? "S" : ["S", "K"].pick(rnd)!
            return "k|\(s)|\(i)|F"
        }
        if n < 7 { return "k|w|\(allKeigoWords.pick(rnd)!)|I" }
        let i = rnd.nextInt(Keigo.patterns.count)
        return "k|\(Keigo.patterns[i].humbleOk ? ["P", "H"].pick(rnd)! : "P")|\(i)|F"
    }

    private static func keigoQ(_ id: String, _ f: [String], _ rnd: KRandom) -> Question? {
        func kind(_ son: Bool) -> String { son ? "尊敬语" : "谦让语" }
        switch f[1] {
        case "S", "K":
            guard let n = Int(f[2]), let e = Keigo.entries.at(n) else { return nil }
            let son = f[1] == "S"
            let same = son ? e.sonkei : e.kenjo
            guard let right = same.first else { return nil }
            let opp = (son ? e.kenjo : e.sonkei).map { Option($0, nil, "这是「\(e.base)」的\(kind(!son))") }
            let others = Keigo.entries.indices.filter { $0 != n }.flatMap { i -> [Option] in
                let o = Keigo.entries[i]
                return o.sonkei.map { Option($0, nil, "这是「\(o.base)」的尊敬语") } + o.kenjo.map { Option($0, nil, "这是「\(o.base)」的谦让语") }
            }.shuffled(rnd)
            let wrongs = (opp.shuffled(rnd).take(1) + others).filter { !same.contains($0.text) }.distinct(\.text).take(3)
            return assemble(
                id, .KEIGO, .FILL, stem: "「\(e.base)」（\(e.zh)）的【\(kind(son))】是？", body: e.base, bodySub: e.zh, hint: nil,
                correct: Option(right), wrongs: wrongs, explain: keigoExplain(e, "✔ 正确：\(right)"), say: whole(right), rnd)
        case "w":
            let word = f[2]
            let roles = Keigo.roles(word)
            guard let (ri, rs) = roles.first else { return nil }
            let re = Keigo.entries[ri]
            func lab(_ base: String, _ son: Bool) -> String { "「\(base)」的\(kind(son))" }
            let rights = roles.map { lab(Keigo.entries[$0.0].base, $0.1) }.distinct { $0 }
            let cand = ([lab(re.base, !rs)] + Keigo.entries.shuffled(rnd).flatMap { [lab($0.base, true), lab($0.base, false)] })
                .filter { !rights.contains($0) }.distinct { $0 }.take(3)
            let extra = roles.count > 1 ? "（「\(word)」还可以是：\(rights.dropFirst().joined(separator: "、"))）" : ""
            return assemble(
                id, .KEIGO, .FUNC, stem: "「\(word)」是哪个词的什么敬语？", body: word, bodySub: nil, hint: nil,
                correct: Option(lab(re.base, rs)), wrongs: cand.map { Option($0) },
                explain: keigoExplain(re, "✔ 正确：\(lab(re.base, rs))\(extra)"), say: whole(word), rnd)
        case "P":
            guard let n = Int(f[2]), let p = Keigo.patterns.at(n) else { return nil }
            let s = p.masuStem
            return assemble(
                id, .KEIGO, .FILL, stem: "选择正确的敬语说法（主语是老师）", body: "先生は\(p.obj)（　　）。", bodySub: nil,
                hint: "老师\(p.zh)了。（尊敬对方的动作）", correct: Option("お\(s)になりました"),
                wrongs: [
                    Option("お\(s)しました", nil, "お〜する是谦让语，只能用于自己的动作"),
                    Option("お\(s)いたしました", nil, "お〜いたす是谦让语"),
                    Option("お\(s)になられました", nil, "「お〜になられる」是双重敬语，错误"),
                ],
                explain: [
                    "✔ 正确：先生は\(p.obj)お\(s)になりました。",
                    "① 主语是「先生」→ 抬高对方 → 尊敬语。",
                    "② 公式：お＋ます形去ます（\(s)）＋になる。",
                    "③ 也可以说「\(p.dict)」的被动形式表示尊敬（〜（ら）れる）。",
                    "⚠ お〜する／お〜いたす 是谦让语；お〜になられる 是双重敬语。",
                ],
                say: whole("先生は\(p.obj)お\(s)になりました"), rnd)
        case "H":
            guard let n = Int(f[2]), let p = Keigo.patterns.at(n) else { return nil }
            let s = p.masuStem
            return assemble(
                id, .KEIGO, .FILL, stem: "选择正确的敬语说法（主语是“我”）", body: "私が\(p.obj)（　　）。", bodySub: nil,
                hint: "我来为您\(p.zh)。（压低自己的动作）", correct: Option("お\(s)します"),
                wrongs: [
                    Option("お\(s)になります", nil, "お〜になる是尊敬语，不能用于自己"),
                    Option("お\(s)になられます", nil, "双重敬语，而且是尊敬语"),
                    Option("お\(s)くださいます", nil, "お〜くださる是“对方为我做”，主语不是我"),
                ],
                explain: [
                    "✔ 正确：私が\(p.obj)お\(s)します。",
                    "① 主语是「私」→ 压低自己 → 谦让语。",
                    "② 公式：お＋ます形去ます（\(s)）＋する（更礼貌：いたす）。",
                    "⚠ 自己的动作绝不能用尊敬语（お〜になる）。",
                ],
                say: whole("私が\(p.obj)お\(s)します"), rnd)
        default: return nil
        }
    }

    private static func keigoExplain(_ e: KeigoEntry, _ head: String) -> [String] {
        [
            head,
            "「\(e.base)」（\(e.zh)）",
            "・尊敬语（对方的动作）：" + (e.sonkei.joined(separator: "・").nonEmpty ?? "（无特殊形，用お〜になる）"),
            "・谦让语（自己的动作）：" + (e.kenjo.joined(separator: "・").nonEmpty ?? "（无特殊形）"),
            "💡 主语是老师/客人→尊敬语；主语是我/我方→谦让语。",
        ]
    }

    // ———————————————— 组装 ————————————————

    private static func whole(_ s: String) -> Conj { Conj(s, s) }

    private static func assemble(
        _ id: String, _ topic: Topic, _ type: QType, stem: String, body: String, bodySub: String?, hint: String?,
        correct: Option, wrongs: [Option], explain: [String], say: Conj, _ rnd: KRandom
    ) -> Question {
        let opts = (wrongs.take(3) + [correct]).shuffled(rnd)
        return Question(id: id, topic: topic, type: type, stem: stem, body: body, bodySub: bodySub, hint: hint,
                        options: opts, answer: opts.firstIndex(of: correct)!, explain: explain, say: say)
    }
}
