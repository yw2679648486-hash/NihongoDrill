import Foundation

/// 课堂里的一步要用户做什么
enum StepKind: String {
    case OBSERVE = "观察", DEMO = "示范", TRY = "跟练", EXPAND = "拓展", COMPARE = "对比"
    case SOLO = "独立试答", TRANSFER = "换词检验", LEARN = "讲解", PRACTICE = "练一练"
    var label: String { rawValue }
}

/// 一个选项；why＝选错时的解释
struct Choice {
    let text: String
    let why: String?
    init(_ text: String, _ why: String? = nil) { self.text = text; self.why = why }
}

/// 课堂的一步。正文 body 的写法：«…» 标出变化部分（橙色），＿ 是待填的空。
///  - pieces 不为空：正文换成可点的词块，点对 answer 那一块；
///  - choices 不为空：从选项里选 answer；
///  - 两者都空：示范／讲解，不计分；
///  - bank 不为空：用题库同范围出一道题（自动步骤），不写错题本。
struct LStep {
    let id: String
    var kind: StepKind
    let title: String
    let sub: String
    let reading: String?
    let body: String?
    let pieces: [String]
    let choices: [Choice]
    let answer: Int
    let hint: String?
    let explain: String
    let more: String?
    let speak: String?
    /// 第二次答错后换的同规则新题，也用于课末回练和复习页回练
    let alt: Gen?
    /// 自动步骤：这一步本身就是题库题
    var bank: Gen?
    /// 讲解步骤里的例子（逐个揭示；含 → 的先遮住右边让用户先猜）
    let examples: [Ex]
    let lines: [String]
    /// v1.3 卡片序号，用于把旧断点映射到新步骤
    let legacyCard: Int?
    /// 只有这些课已过关时才出现（跨课对比）
    let requires: String?

    init(_ id: String, _ kind: StepKind, _ title: String, sub: String = "", reading: String? = nil, body: String? = nil,
         pieces: [String] = [], choices: [Choice] = [], answer: Int = -1, hint: String? = nil, explain: String = "",
         more: String? = nil, speak: String? = nil, alt: Gen? = nil, bank: Gen? = nil, examples: [Ex] = [],
         lines: [String] = [], legacyCard: Int? = nil, requires: String? = nil) {
        self.id = id; self.kind = kind; self.title = title; self.sub = sub; self.reading = reading; self.body = body
        self.pieces = pieces; self.choices = choices; self.answer = answer; self.hint = hint; self.explain = explain
        self.more = more; self.speak = speak; self.alt = alt; self.bank = bank; self.examples = examples
        self.lines = lines; self.legacyCard = legacyCard; self.requires = requires
    }

    var interactive: Bool { !pieces.isEmpty || !choices.isEmpty || bank != nil }
}

/// 课堂：把每一课变成“一步一个动作”的步骤。
///  - 5 节样课专门编排（动词分类、て形 む・ぶ・ぬ、で 的场所与手段、形容词否定、敬语入门），见 ClassroomData.swift；
///  - 其余课由卡片自动生成：逐例揭示（含 → 的例子先遮住让用户猜），有同范围题库时紧跟一道练一练。
enum Classroom {
    // ———————————————— 题库生成器（只出该步骤范围内的题） ————————————————

    static func verbF(_ f: VForm, _ filter: @escaping (Verb) -> Bool) -> Gen {
        { rnd in Verbs.all.filter { Conjugator.available($0, f) && filter($0) }.pick(rnd).map { "v|\($0.kanji)|\(f.rawValue)|F" } }
    }

    static func classQ(_ filter: @escaping (Verb) -> Bool) -> Gen {
        { rnd in Verbs.all.filter(filter).pick(rnd).map { "v|\($0.kanji)|DICT|C" } }
    }

    private static func classOf(_ kanji: String...) -> Gen { classQ { kanji.contains($0.kanji) } }

    static func adjF(_ f: AForm, _ filter: @escaping (Adj) -> Bool) -> Gen {
        { rnd in
            Adjectives.all.filter { filter($0) && !(f == .NOUN && Adjectives.noNoun.contains($0.kanji)) }.pick(rnd).map { "a|\($0.kanji)|\(f.rawValue)|F" }
        }
    }

    static func isIi(_ a: Adj) -> Bool { Adjectives.isIi(a) }

    static func particleF(_ usageKey: String) -> Gen { { rnd in Particles.itemsFor(usageKey).pick(rnd).map { "p|\($0.id)|F" } } }

    static func keigoEntry(_ range: ClosedRange<Int>) -> Gen {
        { rnd in
            let i = rnd.nextInt(in: range)
            let e = Keigo.entries[i]
            if e.sonkei.isEmpty { return "k|K|\(i)|F" }
            if e.kenjo.isEmpty { return "k|S|\(i)|F" }
            return "k|\(["S", "K"].pick(rnd)!)|\(i)|F"
        }
    }

    static func g1(_ v: Verb) -> Bool { v.group == .G1 }
    static func g3(_ v: Verb) -> Bool { v.group == .SURU || v.group == .KURU }

    // ———————————————— 对外接口 ————————————————

    static let curated: [String: [LStep]] = ["v.class": vClass, "v.TE3": vTe3, "p.de.1": pDe1, "a.NEG": aNeg, "k.e1": kE1]

    /// 不考虑进度的全部步骤
    static func allSteps(_ l: Lesson) -> [LStep] { curated[l.id] ?? auto(l) }

    /// 这一课在当前进度下要走的步骤（跨课对比步骤只在前置课已过关时出现）
    static func steps(_ l: Lesson, _ done: Set<String>) -> [LStep] { allSteps(l).filter { $0.requires == nil || done.contains($0.requires!) } }

    /// 某个步骤 id 属于哪一课
    static func lessonOf(_ stepId: String) -> Lesson? { Course.byId[stepId.before("/")] }

    static func stepById(_ stepId: String) -> LStep? { lessonOf(stepId).flatMap { allSteps($0).first { $0.id == stepId } } }

    /// 回练用：这一步换一道同规则的新题
    static func altOf(_ s: LStep) -> Gen? { s.alt ?? s.bank }

    /// v1.3 断点（卡片序号）→ 新步骤序号；找不到映射就回到开头
    static func mapLegacy(_ l: Lesson, _ card: Int, _ done: Set<String>) -> Int { steps(l, done).firstIndex { $0.legacyCard == card } ?? 0 }

    // ———————————————— 自动生成（逐例揭示＋同范围练习） ————————————————

    private static var autoCache: [String: [LStep]] = [:]

    private static func auto(_ l: Lesson) -> [LStep] {
        if let c = autoCache[l.id] { return c }
        let out = l.cards.enumerated().flatMap { i, c -> [LStep] in
            let sid = "\(l.id)/c\(i)"
            let learn = LStep(sid, .LEARN, c.title, examples: c.ex, lines: c.text, legacyCard: i)
            guard let gen = practiceFor(l, i, c) else { return [learn] }
            return [learn, LStep("\(sid)/p", .PRACTICE, "练一练：\(c.title)", sub: "用刚学的规则做一道题。", hint: c.text.first, bank: gen)]
        }
        autoCache[l.id] = out
        return out
    }

    /// 卡片对应的同范围题库；没有就返回 nil（只做逐例揭示）
    private static func practiceFor(_ l: Lesson, _ i: Int, _ c: LCard) -> Gen? {
        let id = l.id, t = c.title
        // 助词：每条用法配该用法的例句填空
        if id.hasPrefix("p.") && t.hasPrefix("用法：") {
            let label = t.cut(prefix: "用法：")
            guard let key = Particles.byId[id.parts(".")[1]]?.usages.first(where: { $0.label == label })?.key else { return nil }
            return Particles.itemsFor(key).isEmpty ? nil : particleF(key)
        }
        // 敬语
        if id.hasPrefix("k.") {
            if let e = Keigo.entries.firstIndex(where: { t == "「\($0.base)」（\($0.zh)）" }) { return keigoEntry(e...e) }
            if id == "k.P" && t == "公式" { return { rnd in "k|P|\(rnd.nextInt(Keigo.patterns.count))|F" } }
            if id == "k.H" && t == "公式" { return { rnd in "k|H|\(Keigo.humbleIndices.pick(rnd)!)|F" } }
            return nil
        }
        // 形容词
        if id.hasPrefix("a.") {
            let f = AForm(rawValue: id.cut(prefix: "a."))!
            if t == "い形容词" { return adjF(f) { $0.type == .I && !isIi($0) } }
            if t == "な形容词" { return adjF(f) { $0.type == .NA } }
            if t == "陷阱：いい" { return adjF(f, isIi) }
            if id == "a.ATTR" && t == "修饰名词" { return adjF(f) { $0.trap == nil } }
            if id == "a.ATTR" && t.hasPrefix("陷阱") { return adjF(f) { $0.kanji == "きれい" || $0.kanji == "嫌い" } }
            return nil
        }
        // 动词
        switch id {
        case "v.trap":
            switch i {
            case 0: return classOf("入る", "帰る")
            case 1: return classOf("入る", "帰る", "知る", "切る", "走る", "要る", "減る")
            case 2: return classOf("しゃべる", "滑る", "限る", "焦る", "蹴る", "握る", "散る")
            case 3: return classOf("着る", "切る", "変える", "帰る", "いる", "要る")
            default: return nil
            }
        case "v.TE1":
            if t == "二类：去る＋て" { return verbF(.TE) { $0.group == .G2 } }
            if t == "三类：して・来て" { return verbF(.TE, g3) }
            return nil
        case "v.TE2": return verbF(.TE) { TeGroups.of($0) == 2 }
        case "v.TE4":
            switch i {
            case 0: return verbF(.TE) { g1($0) && "くぐ".contains($0.kana.last!) && $0.kanji != "行く" }
            case 1: return verbF(.TE) { g1($0) && $0.kana.last! == "す" }
            case 2: return verbF(.TE) { $0.kanji == "行く" }
            default: return nil
            }
        default:
            guard let f = VForm(rawValue: id.cut(prefix: "v.")) else { return nil }
            switch t {
            case "二类动词：最简单": return verbF(f) { $0.group == .G2 }
            case "一类动词：看词尾那个假名": return verbF(f, g1)
            case "三类动词：整体记住": return verbF(f, g3)
            case "禁止形：辞书形＋な": return verbF(.PROHIB) { _ in true }
            default: return nil
            }
        }
    }
}
