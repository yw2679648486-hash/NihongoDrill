import Foundation

/// 卡片上的一个例子
struct Ex {
    let ja: String
    let reading: String?
    let zh: String?
    let speak: String?
    init(_ ja: String, _ reading: String? = nil, _ zh: String? = nil, _ speak: String? = nil) {
        self.ja = ja; self.reading = reading; self.zh = zh; self.speak = speak
    }
    init(_ ja: String, _ reading: String? = nil, _ z: String? = nil, speak: String?) { self.init(ja, reading, z, speak) }
    init(_ ja: String, zh: String?, speak: String? = nil) { self.init(ja, nil, zh, speak) }
}

/// 一张讲解卡片：一次只讲一个小点
struct LCard {
    let title: String
    let text: [String]
    let ex: [Ex]
    init(_ title: String, _ text: [String], _ ex: [Ex] = []) { self.title = title; self.text = text; self.ex = ex }
}

enum Track: String, CaseIterable {
    case VERB, ADJ, PARTICLE, KEIGO
    var label: String {
        switch self {
        case .VERB: return "动词变形"
        case .ADJ: return "形容词"
        case .PARTICLE: return "助词"
        case .KEIGO: return "敬语"
        }
    }
    var topic: Topic { Topic(rawValue: rawValue)! }
}

/// 学完一课后，自由练习里可以出的内容
struct Scope {
    var verbForms: OSet<VForm> = []
    var verbClass = false
    var verbTraps = false
    var adjForms: OSet<AForm> = []
    var usages: OSet<String> = []
    var keigoEntries: OSet<Int> = []
    var keigoP = false
    var keigoH = false
    /// 已学的て形分组（见 TeGroups），每节て形课只开放自己那一组
    var teGroups: Set<Int> = []

    static func + (a: Scope, b: Scope) -> Scope {
        Scope(verbForms: a.verbForms + b.verbForms, verbClass: a.verbClass || b.verbClass, verbTraps: a.verbTraps || b.verbTraps,
              adjForms: a.adjForms + b.adjForms, usages: a.usages + b.usages, keigoEntries: a.keigoEntries + b.keigoEntries,
              keigoP: a.keigoP || b.keigoP, keigoH: a.keigoH || b.keigoH, teGroups: a.teGroups.union(b.teGroups))
    }

    /// 自由练习里能出的动词变形（て形只要学过任一组就算）
    var practiceForms: OSet<VForm> { teGroups.isEmpty ? verbForms : verbForms + [.TE] }

    /// て形新题可以用的动词：只取已学分组
    func teVerbs() -> [Verb] { TeGroups.verbs(verbForms.contains(.TE) ? TeGroups.all : teGroups) }

    func has(_ t: Topic) -> Bool {
        switch t {
        case .VERB: return !practiceForms.isEmpty || verbClass
        case .ADJ: return !adjForms.isEmpty
        case .PARTICLE: return !usages.isEmpty
        case .KEIGO: return !keigoEntries.isEmpty || keigoP || keigoH
        case .WORD, .GRAMMAR: return false
        }
    }

    /// 这道题在不在学过的范围里
    func allows(_ id: String) -> Bool {
        let f = id.parts("|")
        switch f[0] {
        case "v":
            guard f.count == 4, let v = Verbs.byKanji(f[1]), let form = VForm(rawValue: f[2]) else { return false }
            if form == .DICT { return verbClass && (verbTraps || !Verbs.isTrap(v)) }
            if form == .TE { return verbForms.contains(.TE) || teGroups.contains(TeGroups.of(v)) }
            return verbForms.contains(form)
        case "a": return f.count == 4 && AForm(rawValue: f[2]).map(adjForms.contains) == true
        case "p": return f.count == 3 && usages.contains(f[1].before("#"))
        case "k":
            guard f.count == 4 else { return false }
            switch f[1] {
            case "P": return keigoP
            case "H": return keigoH
            case "w": return Keigo.roles(f[2]).contains { keigoEntries.contains($0.0) }
            default: return Int(f[2]).map(keigoEntries.contains) == true
            }
        default: return false
        }
    }
}

/// て形分组：1＝二类・三类，2＝う・つ・る→って，3＝む・ぶ・ぬ→んで，4＝く・ぐ・す（含行く）
enum TeGroups {
    static let all: Set<Int> = [1, 2, 3, 4]
    static func of(_ v: Verb) -> Int {
        if v.group != .G1 { return 1 }
        switch v.kana.last! {
        case "う", "つ", "る": return 2
        case "む", "ぶ", "ぬ": return 3
        default: return 4 // く・ぐ・す
        }
    }
    static func verbs(_ groups: Set<Int>) -> [Verb] { Verbs.all.filter { Conjugator.available($0, .TE) && groups.contains(of($0)) } }
}

final class Lesson: Equatable {
    let id: String, track: Track, title: String, sub: String
    let cards: [LCard]
    let unlock: Scope
    /// 生成一道小测题的 id（可能生成不出来，返回 nil 或建不成题时会重试）
    let gen: Gen

    init(_ id: String, _ track: Track, _ title: String, _ sub: String, _ cards: [LCard], _ unlock: Scope, _ gen: @escaping Gen) {
        self.id = id; self.track = track; self.title = title; self.sub = sub
        self.cards = cards; self.unlock = unlock; self.gen = gen
    }
    static func == (a: Lesson, b: Lesson) -> Bool { a.id == b.id }
    var number: Int { Course.byTrack[track]!.firstIndex(of: self)! + 1 }
}

enum Course {
    static let quizSize = 5
    static let pass = 3 // 首次作答答对 3/5 算过关

    // ———————————————— 动词 ————————————————

    static func v(_ k: String) -> Verb { Verbs.byKanji(k)! }

    static func vEx(_ verb: Verb, _ f: VForm, _ note: String? = nil) -> Ex {
        let c = Conjugator.conj(verb, f)
        let reading = c.reading != c.surface || verb.kana != verb.kanji ? "\(verb.kana) → \(c.reading)" : nil
        return Ex("\(verb.kanji) → \(c.surface)", reading, note, c.reading)
    }

    private static func g1Note(_ verb: Verb, _ f: VForm) -> String {
        "「\(verb.kana.last!)」→「\(Conjugator.changed(verb, Conjugator.conj(verb, f)))」"
    }

    private static func meaning(_ f: VForm, _ verb: Verb) -> String? { f.meaningTpl?.replacingOccurrences(of: "{v}", with: verb.zh) }

    private static func vType(_ f: VForm, _ rnd: KRandom) -> String {
        let n = rnd.nextInt(10)
        if f.meaningTpl != nil { return n < 6 ? "F" : n < 9 ? "M" : "I" }
        return n < 8 ? "F" : "I"
    }

    static func formGen(_ f: VForm, _ filter: @escaping (Verb) -> Bool = { _ in true }) -> Gen {
        { rnd in Verbs.all.filter { Conjugator.available($0, f) && filter($0) }.pick(rnd).map { "v|\($0.kanji)|\(f.rawValue)|\(vType(f, rnd))" } }
    }

    static func classGen(_ traps: Bool) -> Gen {
        { rnd in
            let pool = traps ? Verbs.all.filter { Verbs.isTrap($0) || ["着る", "変える", "いる", "寝る", "見る", "起きる"].contains($0.kanji) }
                : Verbs.all.filter { !Verbs.isTrap($0) }
            return "v|\(pool.pick(rnd)!.kanji)|DICT|C"
        }
    }

    /// 通用的变形课：作用 → 二类 → 一类 → 三类 → 口诀
    static func formLesson(_ f: VForm, _ title: String, _ g1: [String], _ extra: LCard? = nil) -> Lesson {
        let sample = v(g1[0]), taberu = v("食べる")
        var cards = [
            LCard("「\(f.label)」是干什么的", [f.usage], [vEx(sample, f, meaning(f, sample)), vEx(taberu, f, meaning(f, taberu))]),
            LCard("二类动词：最简单", [Conjugator.rule(taberu, f)], [vEx(taberu, f), vEx(v("見る"), f), vEx(v("起きる"), f)]),
            LCard("一类动词：看词尾那个假名", [Conjugator.rule(sample, f)], g1.map { vEx(v($0), f, g1Note(v($0), f)) }),
            LCard("三类动词：整体记住", [Conjugator.rule(v("する"), f), Conjugator.rule(v("来る"), f)],
                  [vEx(v("する"), f), vEx(v("勉強する"), f), vEx(v("来る"), f)]),
        ]
        if let e = extra { cards.append(e) }
        if f != .NAI, let m = Conjugator.mnemonic(f) { cards.append(LCard("记住这一句", [m])) }
        return Lesson("v.\(f.rawValue)", .VERB, title, f.usage.before("；").before("“"), cards, Scope(verbForms: [f]), formGen(f))
    }

    static let teRule = "一类て形要看词尾假名，分 3 组规律，再加一个例外「行く」。"

    /// 小测和自由练习用同一个分组条件（TeGroups.of）
    static func teLesson(_ id: String, _ title: String, _ sub: String, _ cards: [LCard], _ group: Int) -> Lesson {
        Lesson(id, .VERB, title, sub, cards, Scope(teGroups: [group]), formGen(.TE) { TeGroups.of($0) == group })
    }

    static let impLesson: Lesson = {
        let l = formLesson(.IMP, "命令形（粗鲁）", ["書く", "飲む", "帰る", "急ぐ"])
        let prohibit = LCard("禁止形：辞书形＋な", [Conjugator.rule(v("書く"), .PROHIB)], [
            vEx(v("書く"), .PROHIB, "不许写！"), vEx(v("食べる"), .PROHIB, "不许吃！"), vEx(v("来る"), .PROHIB, "不许来！"),
        ])
        return Lesson(l.id, l.track, "命令形・禁止形", "粗鲁的“给我…／不许…”", l.cards + [prohibit], Scope(verbForms: [.IMP, .PROHIB])) { rnd in
            rnd.nextBool() ? formGen(.IMP)(rnd) : formGen(.PROHIB)(rnd)
        }
    }()

    // ———————————————— 形容词 ————————————————

    static func a(_ k: String) -> Adj { Adjectives.named(k) }

    private static func aEx(_ adj: Adj, _ f: AForm, _ note: String? = nil) -> Ex {
        let c = Adjectives.conj(adj, f)
        return Ex("\(adj.kanji) → \(c.surface)", adj.kana != adj.kanji ? "\(adj.kana) → \(c.reading)" : nil,
                  note ?? f.meaningTpl?.replacingOccurrences(of: "{a}", with: adj.zh), c.reading)
    }

    static func adjGen(_ f: AForm) -> Gen {
        { rnd in
            let k = Adjectives.all.pick(rnd)!.kanji
            let n = rnd.nextInt(10)
            return "a|\(k)|\(f.rawValue)|\(n < 6 ? "F" : n < 9 ? "M" : "I")"
        }
    }

    static func adjLesson(_ f: AForm, _ title: String, _ extra: LCard? = nil) -> Lesson {
        var cards = [
            LCard("「\(f.label)」是干什么的", [f.usage], [aEx(a("高い"), f), aEx(a("静か"), f)]),
            LCard("い形容词", [Adjectives.rule(a("高い"), f)], [aEx(a("高い"), f), aEx(a("新しい"), f), aEx(a("おいしい"), f)]),
            LCard("な形容词", [Adjectives.rule(a("静か"), f)], [aEx(a("静か"), f), aEx(a("便利"), f), aEx(a("きれい"), f, "きれい是な形容词！")]),
        ]
        if f != .ATTR { cards.append(LCard("陷阱：いい", ["「いい」变形时要先变成「よい」。"], [aEx(a("いい"), f), aEx(a("かっこいい"), f)])) }
        if let e = extra { cards.append(e) }
        return Lesson("a.\(f.rawValue)", .ADJ, title, f.usage.before("："), cards, Scope(adjForms: [f]), adjGen(f))
    }

    // ———————————————— 助词 ————————————————

    private static let particleOrder = [
        "wa", "ga", "o", "ni", "de", "e", "to", "mo", "no", "ka", "kara", "made", "yori", "ya", "dake", "shika",
        "ne", "yo", "node", "kedo", "noni", "nagara", "shi", "temo", "demo", "nara", "bakari", "hodo", "kurai",
        "sae", "koso", "nado",
    ]

    private static let particleLessons: [Lesson] = {
        let ordered = particleOrder.compactMap { Particles.byId[$0] } + Particles.all.filter { !particleOrder.contains($0.id) }
        return ordered.flatMap { p -> [Lesson] in
            let chunks = stride(from: 0, to: p.usages.count, by: 2).map { Array(p.usages[$0..<min($0 + 2, p.usages.count)]) }
            return chunks.enumerated().map { ci, us in
                var cards: [LCard] = []
                if ci == 0 { cards.append(LCard("「\(p.p)」的核心", [p.kind, p.core] + (p.tip.isEmpty ? [] : ["💡 \(p.tip)"]))) }
                for u in us {
                    cards.append(LCard("用法：\(u.label)", [u.explain], Particles.itemsFor(u.key).take(3).map { Ex($0.marked, zh: $0.zh, speak: $0.plain) }))
                }
                if ci == chunks.count - 1 && !p.compare.isEmpty { cards.append(LCard("对比・易混", p.compare)) }
                let keys = us.map(\.key)
                let suffix = chunks.count > 1 ? "（\(ci + 1)/\(chunks.count)）" : ""
                let pool = Particles.items.filter { keys.contains($0.usageKey) }
                return Lesson("p.\(p.id).\(ci + 1)", .PARTICLE, "「\(p.p)」\(suffix)", us.map { $0.label.before("（") }.joined(separator: "・"),
                              cards, Scope(usages: OSet(keys))) { rnd in
                    guard let it = pool.pick(rnd) else { return nil }
                    let n = rnd.nextInt(10)
                    return "p|\(it.id)|\(n < 5 ? "F" : n < 8 ? "I" : it.alts.count >= 3 ? "M" : "F")"
                }
            }
        }
    }()

    // ———————————————— 敬语 ————————————————

    private static func entryCard(_ i: Int) -> LCard {
        let e = Keigo.entries[i]
        return LCard("「\(e.base)」（\(e.zh)）", [
            "尊敬语（对方做）：" + (e.sonkei.joined(separator: "・").nonEmpty ?? "无特殊词，用お〜になる"),
            "谦让语（我做）：" + (e.kenjo.joined(separator: "・").nonEmpty ?? "无特殊词"),
        ], e.sonkei.take(1).map { Ex($0, zh: "尊敬语", speak: $0) } + e.kenjo.take(1).map { Ex($0, zh: "谦让语", speak: $0) })
    }

    private static func entryGen(_ range: ClosedRange<Int>) -> Gen {
        { rnd in
            let i = rnd.nextInt(in: range)
            let e = Keigo.entries[i]
            let words = e.sonkei + e.kenjo
            if rnd.nextInt(3) == 0 && !words.isEmpty { return "k|w|\(words.pick(rnd)!)|I" }
            if e.sonkei.isEmpty { return "k|K|\(i)|F" }
            if e.kenjo.isEmpty { return "k|S|\(i)|F" }
            return "k|\(["S", "K"].pick(rnd)!)|\(i)|F"
        }
    }

    static func keigoLesson(_ n: Int, _ range: ClosedRange<Int>, _ pre: [LCard] = []) -> Lesson {
        Lesson("k.e\(n)", .KEIGO, "特殊敬语（\(n)）", range.map { Keigo.entries[$0].base }.joined(separator: "・"),
               pre + range.map(entryCard), Scope(keigoEntries: OSet(Array(range))), entryGen(range))
    }

    // ———————————————— 汇总 ————————————————

    static let all: [Lesson] = verbLessons + adjLessons + particleLessons + keigoLessons
    static let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    static let byTrack = Dictionary(grouping: all, by: \.track)

    static func scopeOf(_ done: Set<String>) -> Scope { all.filter { done.contains($0.id) }.reduce(Scope()) { $0 + $1.unlock } }

    static func after(_ l: Lesson) -> Lesson? { byTrack[l.track]!.at(l.number) }
}

/// 课程按章折叠
struct Chapter: Identifiable {
    let name: String, lessons: [Lesson]
    var id: String { lessons[0].id }

    private static func nameOf(_ l: Lesson) -> String {
        let k = l.id.parts(".")[1]
        switch l.track {
        case .VERB:
            switch k {
            case "class", "trap": return "先分类"
            case "MASU", "NAI": return "ます形和ない形"
            case "TA", "NAKATTA": return "过去"
            case "POT", "VOL", "BA", "TARA", "IMP": return "能、想、如果、命令"
            case "PASS", "CAUS", "CAUSPASS": return "被动和使役"
            default: return "て形"
            }
        case .ADJ: return ["ATTR", "NEG", "PAST", "NEGPAST"].contains(k) ? "分类、否定、过去" : ["TE", "ADV", "BA"].contains(k) ? "连接和条件" : "样子和程度"
        case .PARTICLE:
            if ["wa", "ga", "o"].contains(k) { return "は・が・を" }
            if ["ni", "de", "e"].contains(k) { return "に・で・へ" }
            if ["to", "mo", "no", "ka"].contains(k) { return "と・も・の・か" }
            if ["kara", "made", "yori", "ya"].contains(k) { return "から・まで・より・や" }
            if ["dake", "shika", "ne", "yo"].contains(k) { return "だけ・しか・ね・よ" }
            if ["node", "kedo", "noni", "nagara", "shi", "temo", "demo", "nara"].contains(k) { return "连接句子" }
            return "程度和强调"
        case .KEIGO: return k.hasPrefix("e") ? "特殊敬语" : "敬语公式"
        }
    }

    /// 相邻的同名课归成一章，课号不变
    static let of: [Track: [Chapter]] = Course.byTrack.mapValues { ls in
        var out: [(String, [Lesson])] = []
        for l in ls {
            let n = nameOf(l)
            if out.last?.0 == n { out[out.count - 1].1.append(l) } else { out.append((n, [l])) }
        }
        return out.map { Chapter(name: $0.0, lessons: $0.1) }
    }
}
