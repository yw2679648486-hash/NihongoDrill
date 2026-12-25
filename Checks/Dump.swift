import Foundation

/// 把题库、课程、步骤和抽题结果全部打印出来，用来和安卓版 v1.4 的输出逐行比对。
enum Dump {
    static func q(_ q: Question?) -> String {
        guard let q else { return "∅" }
        let o = q.options.map { "\($0.text)/\($0.sub ?? "∅")/\($0.note ?? "∅")" }.joined(separator: ";;")
        return [q.id, q.topic.rawValue, q.type.label, q.stem, q.body, q.bodySub ?? "∅", q.hint ?? "∅", o, "\(q.answer)",
                q.explain.joined(separator: "¶"), q.speak].joined(separator: " | ")
    }

    static func ex(_ e: Ex) -> String { "\(e.ja)/\(e.reading ?? "∅")/\(e.zh ?? "∅")/\(e.speak ?? "∅")" }

    /// 要合成的朗读内容：种类（s 句子、w 其余）、写法、假名、来自哪个词的哪种变形（用来推声调）
    static func speech() -> String {
        var from: [String: String] = [:]
        for v in Verbs.all { for f in VForm.allCases where Conjugator.available(v, f) { from[Conjugator.conj(v, f).clip, default: ""] += "\(v.kanji).\(f.rawValue).\(v.group.rawValue) " } }
        for a in Adjectives.all { for f in AForm.allCases { from[Adjectives.conj(a, f).clip, default: ""] += "\(a.kanji).\(f.rawValue).\(a.type.rawValue) " } }
        return Speech.all.map { "\($0.sentence ? "s" : "w")\t\($0.say.surface)\t\($0.say.reading)\t\((from[$0.say.clip] ?? "").trimmed)\n" }.joined()
    }

    static func all() -> String {
        var out: [String] = []
        func add(_ id: String, _ seeds: Int) {
            for r in 0..<seeds { out.append("\(id)@\(r) " + q(QuestionFactory.build(id, KRandom(seed: Int64(r))))) }
        }
        for v in Verbs.all {
            out.append("V \(v.kanji) \(v.kana) \(v.zh) \(v.group.label) \(v.vt) \(v.stative) \(v.pair ?? "∅") \(Verbs.isTrap(v)) \(v.volitional)")
            for f in VForm.allCases { for t in ["F", "I", "M", "C"] { add("v|\(v.kanji)|\(f.rawValue)|\(t)", 3) } }
        }
        for a in Adjectives.all { for f in AForm.allCases { for t in ["F", "I", "M"] { add("a|\(a.kanji)|\(f.rawValue)|\(t)", 3) } } }
        for p in Particles.all {
            out.append("P \(p.id) \(p.p) \(p.kind) \(p.core) \(p.compare) \(p.tip) \(p.confuse)".replacingOccurrences(of: "\"", with: ""))
            for u in p.usages { out.append("U \(u.key) \(u.label) \(u.explain)") }
        }
        for i in Particles.items { for t in ["F", "I", "M"] { add("p|\(i.id)|\(t)", 2) } }
        for i in Keigo.entries.indices { add("k|S|\(i)|F", 3); add("k|K|\(i)|F", 3) }
        for e in Keigo.entries { for w in e.sonkei + e.kenjo { add("k|w|\(w)|I", 3) } }
        for i in Keigo.patterns.indices { add("k|P|\(i)|F", 3); add("k|H|\(i)|F", 3) }
        out.append(Keigo.theory)
        let full = Course.scopeOf(Set(Course.all.map(\.id)))
        for t in Topic.allCases {
            for s in 0..<200 {
                out.append("R \(t.rawValue) \(s) " + q(QuestionFactory.random(t, KRandom(seed: Int64(s)))))
                out.append("S \(t.rawValue) \(s) " + q(QuestionFactory.random(t, KRandom(seed: Int64(s)), scope: full)))
            }
        }
        let te = Course.scopeOf(["v.TE1", "v.TE3"])
        for s in 0..<100 { out.append("T \(s) " + q(QuestionFactory.random(.VERB, KRandom(seed: Int64(s)), scope: te))) }
        let srs = Srs(FileManager.default.temporaryDirectory.appendingPathComponent("dump-\(UUID().uuidString).json"))
        for l in Course.all {
            out.append("L \(l.id) \(l.track.rawValue) \(l.track.label) \(l.number) \(l.title) | \(l.sub)")
            for c in l.cards { out.append("C \(c.title) | " + c.text.joined(separator: "¶") + " | " + c.ex.map(ex).joined(separator: ";;")) }
            for s in 0..<10 { out.append("G \(s) " + (l.gen(KRandom(seed: Int64(s))) ?? "∅")) }
            for s in 0..<3 {
                let ses = Session(srs, topics: [l.track.topic], count: 5, mode: .NEW, lesson: l, rnd: KRandom(seed: Int64(s)))
                out.append("Z \(s) " + ses.queue.map { "\($0.q.id):\($0.q.answer)" }.joined(separator: ","))
            }
            for s in Classroom.allSteps(l) {
                out.append(["E", s.id, s.kind.label, s.title, s.sub, s.reading ?? "∅", s.body ?? "∅", s.pieces.joined(separator: ","),
                            s.choices.map { "\($0.text)/\($0.why ?? "∅")" }.joined(separator: ";;"), "\(s.answer)", s.hint ?? "∅", s.explain,
                            s.more ?? "∅", s.speak ?? "∅", s.examples.map(ex).joined(separator: ";;"), s.lines.joined(separator: "¶"),
                            s.legacyCard.map(String.init) ?? "∅", s.requires ?? "∅"].joined(separator: " | "))
                for r in 0..<5 {
                    out.append("A \(r) " + (s.alt?(KRandom(seed: Int64(r))) ?? "∅") + " " + (s.bank?(KRandom(seed: Int64(r))) ?? "∅"))
                }
            }
        }
        return out.joined(separator: "\n") + "\n"
    }
}
