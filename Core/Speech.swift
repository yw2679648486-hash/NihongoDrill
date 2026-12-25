import Foundation

/// 朗读一条内容要用的键。写法不同、假名相同的词声调可能不同（買って／勝って），所以键里两样都有。
extension Conj {
    var clip: String { surface == reading ? surface : "c|\(surface)|\(reading)" }
}

extension Verb { var word: Conj { Conj(kanji, kana) } }

extension Ex {
    /// 例子里要读的部分：有箭头的只读右边
    var say: Conj {
        func last(_ s: String) -> String { s.components(separatedBy: "→ ").last! }
        let s = last(ja).replacingOccurrences(of: "[【】]", with: "", options: .regularExpression)
        return Conj(s, speak ?? reading.map(last) ?? s)
    }
}

extension LStep {
    /// 课堂步骤要读的内容；没有写假名时读正文，题目则不读（免得读出答案）
    var say: Conj? {
        let text = (body ?? pieces.joined()).replacingOccurrences(of: "[«»]", with: "", options: .regularExpression)
        guard let speak else { return interactive || body == nil ? nil : Conj(text, text) }
        let s = text.replacingOccurrences(of: "＿", with: choices.at(answer)?.text ?? "").components(separatedBy: "→").last!
        return Conj(s.trimmed.replacingOccurrences(of: "。", with: ""), speak)
    }
}

/// 变形、助词、敬语部分会朗读的全部内容，用来合成音频和检查有没有漏
enum Speech {
    struct Item { let say: Conj, sentence: Bool }

    static let all: [Item] = {
        var out: [Item] = [], seen: Set<String> = []
        func add(_ c: Conj, _ sentence: Bool = false) { if seen.insert(c.clip).inserted { out.append(Item(say: c, sentence: sentence)) } }
        for v in Verbs.all { for f in VForm.allCases where Conjugator.available(v, f) { add(Conjugator.conj(v, f)) } }
        for a in Adjectives.all { for f in AForm.allCases { add(Adjectives.conj(a, f)) } }
        for i in Particles.items { add(Conj(i.plain, i.plain), true) }
        for e in Keigo.entries { for w in e.sonkei + e.kenjo { add(Conj(w, w)) } }
        for i in Keigo.patterns.indices { for k in Keigo.patterns[i].humbleOk ? ["P", "H"] : ["P"] {
            if let s = QuestionFactory.build("k|\(k)|\(i)|F")?.say { add(s, true) }
        } }
        for l in Course.all {
            for c in l.cards { for e in c.ex { add(e.say) } }
            for s in Classroom.allSteps(l) {
                if let c = s.say { add(c, s.body?.contains("。") == true) }
                for e in s.examples { add(e.say) }
            }
        }
        return out
    }()
}
