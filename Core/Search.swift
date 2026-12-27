import Foundation

/// 能搜到、能收藏、能写笔记的一条内容；键见 Records
struct Entry: Identifiable, Hashable {
    enum Group: String, CaseIterable { case word = "N2 单词", grammar = "N2 语法", verb = "动词", adj = "形容词", particle = "助词", sentence = "助词例句", keigo = "敬语", step = "课堂内容", question = "题目" }
    let key: String
    let group: Group
    let title: String
    let sub: String
    var reading: String?
    var id: String { key }

    static func of(_ key: String) -> Entry? {
        let v = key.after(":")
        switch key.before(":") {
        case "n2": return N2.item(v).map(of)
        case "v": return Verbs.byKanji(v).map(of)
        case "a": return Adjectives.all.first { $0.kanji == v }.map(of)
        case "p": return Particles.byId[v].map(of)
        case "s": return Particles.itemById[v].map(of)
        case "k": return Keigo.entries.first { $0.base == v }.map(of)
        case "l": return Classroom.stepById(v).map(of)
        case "q": return QuestionFactory.build(v, KRandom(seed: 0)).map { Entry(key: key, group: .question, title: N2Grammar.plain($0.body), sub: "\($0.topic.label) · \($0.stem)") }
        default: return nil
        }
    }

    static func of(_ i: N2Item) -> Entry {
        if case .word(let w) = i { return Entry(key: "n2:\(i.id)", group: .word, title: w.w, sub: w.zh, reading: w.kanji.isEmpty ? nil : w.kana) }
        return Entry(key: "n2:\(i.id)", group: .grammar, title: i.title, sub: i.zh)
    }
    static func of(_ v: Verb) -> Entry { Entry(key: "v:\(v.kanji)", group: .verb, title: v.kanji, sub: v.zh, reading: v.kana) }
    static func of(_ a: Adj) -> Entry { Entry(key: "a:\(a.kanji)", group: .adj, title: a.kanji, sub: a.zh, reading: a.kana) }
    static func of(_ p: Particle) -> Entry { Entry(key: "p:\(p.id)", group: .particle, title: p.p, sub: p.core) }
    static func of(_ i: PItem) -> Entry { Entry(key: "s:\(i.id)", group: .sentence, title: i.plain, sub: i.zh) }
    static func of(_ e: KeigoEntry) -> Entry { Entry(key: "k:\(e.base)", group: .keigo, title: e.base, sub: e.zh) }
    static func of(_ s: LStep) -> Entry {
        let l = Classroom.lessonOf(s.id)!
        return Entry(key: "l:\(s.id)", group: .step, title: s.title, sub: "\(l.track.label)第 \(l.number) 课 · \(l.title)")
    }
}

enum Search {
    struct Hit: Identifiable { let entry: Entry; let match: String?; var id: String { entry.key } }
    struct Found: Identifiable { let group: Entry.Group; let hits: [Hit]; let total: Int; var id: String { group.rawValue } }

    private struct Row {
        let entry: Entry
        /// 标题和读音，匹配时排在前面
        let head: [String]
        /// 其余可搜的文字；note 是命中时显示的说明（如「て形 書いて」）
        let more: [(text: String, note: String?)]
    }

    /// 统一全半角、大小写、片假名和空白，去掉〜、【】和点号
    static func norm(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for c in s.precomposedStringWithCompatibilityMapping.lowercased().unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(c) || "〜~～【】[]「」«»・".unicodeScalars.contains(c) { continue }
            out.append((0x30A1...0x30F6).contains(c.value) ? Unicode.Scalar(c.value - 0x60)! : c)
        }
        return String(out)
    }

    private static let rows: [Row] = {
        func row(_ e: Entry, _ more: [(String, String?)] = []) -> Row {
            Row(entry: e, head: [norm(e.title)] + (e.reading.map { [norm($0)] } ?? []), more: ([(e.sub, nil)] + more).map { (norm($0.0), $0.1) })
        }
        var out: [Row] = []
        for w in N2.words { out.append(row(.of(N2Item.word(w)), [(w.ex ?? "", w.ex), (w.exZh ?? "", w.exZh)])) }
        for g in N2.grammar {
            let a = N2Grammar.plain(g.ex1), b = N2Grammar.plain(g.ex2)
            out.append(row(.of(N2Item.grammar(g)), [(a, a), (g.ex1Zh, g.ex1Zh), (b, b), (g.ex2Zh, g.ex2Zh)]))
        }
        for v in Verbs.all {
            out.append(row(.of(v), Conjugator.quizForms.filter { Conjugator.available(v, $0) }.flatMap { f -> [(String, String?)] in
                let c = Conjugator.conj(v, f), n = "\(f.label) \(c.surface)"
                return [(c.surface, n), (c.reading, n)]
            }))
        }
        for a in Adjectives.all {
            out.append(row(.of(a), AForm.allCases.flatMap { f -> [(String, String?)] in
                let c = Adjectives.conj(a, f), n = "\(f.label) \(c.surface)"
                return [(c.surface, n), (c.reading, n)]
            }))
        }
        for p in Particles.all { out.append(row(.of(p), p.usages.map { ($0.label, "用法：\($0.label)") })) }
        for i in Particles.items { out.append(row(.of(i))) }
        for e in Keigo.entries { out.append(row(.of(e), e.sonkei.map { ($0, "尊敬语 \($0)") } + e.kenjo.map { ($0, "谦让语 \($0)") })) }
        for l in Course.all { for s in Classroom.allSteps(l) {
            // 选项和答案不进索引，免得搜题搜出答案
            out.append(row(.of(s), [(s.body?.replacingOccurrences(of: "＿", with: "") ?? "", nil)] + s.lines.map { ($0, nil) } + (s.interactive ? [] : s.examples.map { ($0.ja, $0.ja) })))
        } }
        return out
    }()

    static func preload() { _ = rows }

    /// 每组最多给 limit 条，total 是总数；完全相同的在前，其次开头相同，再次包含
    static func find(_ text: String, limit: Int = 20) -> [Found] {
        let k = norm(text)
        if k.isEmpty { return [] }
        var hits: [Entry.Group: [(rank: Int, len: Int, hit: Hit)]] = [:]
        for r in rows {
            var best: (Int, String?)?
            for h in r.head {
                let s = h == k ? 0 : h.hasPrefix(k) ? 1 : h.contains(k) ? 3 : 9
                if s < best?.0 ?? 9 { best = (s, nil) }
            }
            if best == nil, let m = r.more.first(where: { $0.text == k }) { best = (2, m.note) }
            if best == nil, let m = r.more.first(where: { $0.text.contains(k) }) { best = (4, m.note) }
            if let b = best { hits[r.entry.group, default: []].append((b.0, r.head[0].count, Hit(entry: r.entry, match: b.1))) }
        }
        // 有写法或变形完全对得上的那几类排在前面
        let exact = Entry.Group.allCases.filter { g in hits[g]?.contains { $0.rank <= 2 } == true }
        return (exact + Entry.Group.allCases.filter { !exact.contains($0) }).compactMap { g in
            guard let hs = hits[g] else { return nil }
            let sorted = hs.enumerated().sorted { ($0.element.rank, $0.element.len, $0.offset) < ($1.element.rank, $1.element.len, $1.offset) }
            return Found(group: g, hits: sorted.prefix(limit).map(\.element.hit), total: hs.count)
        }
    }
}
