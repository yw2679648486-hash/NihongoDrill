import Foundation

/// 专项的抽题条件
struct Draw: Hashable, Codable {
    var topic: Topic, types: Set<QType>, learned: Bool, count: Int
    /// cards：学过的 N2 条目
    func pool(_ scope: Scope, _ cards: Set<String>) -> [String] { Drill.pool(topic, types: types, learned: learned, scope: scope, cards: cards) }
}

/// 专项练习：列出某一类里能出的全部题目，再从里面抽
enum Drill {
    /// 用上次算好的结果；第一次要逐题试出，几百毫秒，放后台做
    private static var cache: [Topic: [String]] = [:]
    private static let lock = NSLock()

    /// 这一类能出的全部题目 id
    static func all(_ t: Topic) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        if let c = cache[t] { return c }
        let out = make(t)
        cache[t] = out
        return out
    }

    private static func make(_ t: Topic) -> [String] {
        // 分步拼，写成一长串时 Xcode 推断类型会超时
        let fim = ["F", "I", "M"]
        var ids: [String] = []
        switch t {
        case .WORD, .GRAMMAR:
            // 题型沿用学习时的规则：全汉字的词不直接考词义，免得看字猜出来
            return N2.all(t == .WORD ? .word : .grammar).flatMap { i in N2.learnForms(i).map { "n2|\(i.id)|\($0.rawValue)" } }
        case .VERB:
            for v in Verbs.all {
                ids.append("v|\(v.kanji)|DICT|C")
                for f in Conjugator.quizForms { for k in fim { ids.append("v|\(v.kanji)|\(f.rawValue)|\(k)") } }
            }
        case .ADJ:
            for a in Adjectives.all { for f in AForm.allCases { for k in fim { ids.append("a|\(a.kanji)|\(f.rawValue)|\(k)") } } }
        case .PARTICLE:
            for i in Particles.items { for k in fim { ids.append("p|\(i.id)|\(k)") } }
        case .KEIGO:
            for i in Keigo.entries.indices { ids += ["k|S|\(i)|F", "k|K|\(i)|F"] }
            let words = Keigo.entries.flatMap { $0.sonkei + $0.kenjo }.distinct { $0 }
            for w in words { ids.append("k|w|\(w)|I") }
            for i in Keigo.patterns.indices {
                ids.append("k|P|\(i)|F")
                if Keigo.patterns[i].humbleOk { ids.append("k|H|\(i)|F") }
            }
        }
        return ids.filter { QuestionFactory.build($0, KRandom(seed: 0)) != nil }
    }

    static func typeOf(_ id: String) -> QType? {
        let last = id.parts("|").last!
        if let t = ["F": QType.FILL, "I": .FUNC, "M": .MEAN, "C": .CLASS][last] { return t }
        return QType(rawValue: last)
    }

    /// 同一个词或同一句的题归在一起，抽题时先避开重复
    private static func root(_ id: String) -> String { id.hasPrefix("n2|") ? id.parts("|").dropLast().joined(separator: "|") : id.parts("|").prefix(2).joined(separator: "|") }

    static func pool(_ t: Topic, types: Set<QType>, learned: Bool, scope: Scope, cards: Set<String>) -> [String] {
        all(t).filter { id in
            guard let k = typeOf(id), types.contains(k) else { return false }
            if !learned { return true }
            return t.n2 ? cards.contains(id.parts("|").dropFirst().dropLast().joined(separator: "|")) : scope.allows(id)
        }
    }

    /// 从题目清单里抽 n 道：先保证每道考不同的词，不够再用同一个词的别的题型
    static func pick(_ pool: [String], _ n: Int, _ rnd: KRandom = KRandom()) -> [String] {
        let ids = pool.shuffled(rnd)
        var seen = Set<String>(), out: [String] = [], rest: [String] = []
        for id in ids where out.count < n { if seen.insert(root(id)).inserted { out.append(id) } else { rest.append(id) } }
        return out + rest.prefix(n - out.count)
    }

    /// 某个条目的同类题（键见 Records）
    static func like(_ key: String, _ rnd: KRandom = KRandom()) -> [String] {
        let kind = key.before(":"), v = key.after(":")
        func some(_ ids: [String], _ more: [String]) -> [String] { Array((ids.shuffled(rnd).take(6) + pick(more.filter { !ids.contains($0) }, 10, rnd)).distinct { $0 }.prefix(10)) }
        switch kind {
        case "n2":
            guard let i = N2.item(v) else { return [] }
            let mine = N2.learnForms(i).map { "n2|\(v)|\($0.rawValue)" }
            switch i {
            case .word(let w): return some(mine, N2.words.filter { $0.cls == w.cls }.shuffled(rnd).take(20).flatMap { x in N2.learnForms(.word(x)).map { "n2|\(x.id)|\($0.rawValue)" } })
            case .grammar(let g): return some(mine, N2.grammar.filter { $0.cat == g.cat }.flatMap { x in N2.learnForms(.grammar(x)).map { "n2|\(x.id)|\($0.rawValue)" } })
            }
        case "v":
            guard let w = Verbs.byKanji(v) else { return [] }
            let same = Set(Verbs.all.filter { $0.group == w.group }.map(\.kanji))
            return some(all(.VERB).filter { $0.hasPrefix("v|\(v)|") }, all(.VERB).filter { same.contains($0.parts("|")[1]) })
        case "a":
            guard let a = Adjectives.all.first(where: { $0.kanji == v }) else { return [] }
            let same = Set(Adjectives.all.filter { $0.type == a.type }.map(\.kanji))
            return some(all(.ADJ).filter { $0.hasPrefix("a|\(v)|") }, all(.ADJ).filter { same.contains($0.parts("|")[1]) })
        case "p": return pick(all(.PARTICLE).filter { $0.hasPrefix("p|\(v).") }, 10, rnd)
        case "s": return some(["F", "I", "M"].map { "p|\(v)|\($0)" }.filter(Set(all(.PARTICLE)).contains), all(.PARTICLE).filter { $0.hasPrefix("p|\(v.before("#"))#") })
        case "k":
            guard let n = Keigo.entries.firstIndex(where: { $0.base == v }) else { return [] }
            let e = Keigo.entries[n]
            let mine = ["k|S|\(n)|F", "k|K|\(n)|F"].filter(Set(all(.KEIGO)).contains) + (e.sonkei + e.kenjo).map { "k|w|\($0)|I" }
            return some(mine, all(.KEIGO))
        case "q":
            // 同一个词的别的题，加上同一种变形或用法的题
            let f = v.parts("|")
            let t = Session.topicOf(v)
            if t.n2 { return like("n2:" + f.dropFirst().dropLast().joined(separator: "|"), rnd) }
            if t == .PARTICLE { return like("s:" + f[1], rnd) }
            if t == .KEIGO { return some([v], all(.KEIGO)) }
            return some([v], all(t).filter { $0.parts("|")[2] == f[2] })
        case "l":
            guard let s = Classroom.stepById(v), let g = Classroom.altOf(s) else { return [] }
            return (0..<40).compactMap { _ in g(rnd) }.distinct { $0 }.filter { QuestionFactory.build($0, KRandom(seed: 0)) != nil }.take(5)
        default: return []
        }
    }
}
