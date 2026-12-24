import Foundation

enum AType: String, CaseIterable {
    case I, NA
    var label: String { self == .I ? "い形容词" : "な形容词" }
}

struct Adj {
    let kanji: String
    let kana: String
    let zh: String
    let type: AType
    let trap: String?
    init(_ kanji: String, _ kana: String, _ zh: String, _ type: AType, _ trap: String? = nil) {
        self.kanji = kanji; self.kana = kana; self.zh = zh; self.type = type; self.trap = trap
    }
}

enum AForm: String, CaseIterable {
    case NEG, PAST, NEGPAST, TE, BA, ADV, SOU, SUGI, NOUN, ATTR

    var label: String { Self.info[self]!.0 }
    var meaningTpl: String? { Self.info[self]!.1 }
    var usage: String { Self.info[self]!.2 }

    private static let info: [AForm: (String, String?, String)] = [
        .NEG: ("否定形", "不{a}", "否定“不…”"),
        .PAST: ("过去形", "（以前）很{a}", "过去“…（了）”"),
        .NEGPAST: ("否定过去形", "（以前）不{a}", "过去否定"),
        .TE: ("て形（中顿）", nil, "并列“…而且…”或原因“因为…”"),
        .BA: ("假定形", "如果{a}的话", "假定“如果…的话”"),
        .ADV: ("副词形", "{a}地（修饰动词）", "修饰动词：早く起きる／静かに話す；也接なる：高くなる"),
        .SOU: ("样态〜そう", "看起来很{a}", "样态：从外表推测“看起来…”（注意：普通形＋そうだ是“听说”）"),
        .SUGI: ("〜すぎる", "太{a}了", "过度“太…”"),
        .NOUN: ("名词化〜さ", "{a}的程度（名词）", "变名词，表示程度：高さ・静かさ"),
        .ATTR: ("连体形（修饰名词）", nil, "直接修饰名词：い形用原形，な形要加「な」"),
    ]
}

enum Adjectives {
    static let all: [Adj] = ([
        Adj("高い", "たかい", "贵", .I), Adj("安い", "やすい", "便宜", .I), Adj("大きい", "おおきい", "大", .I),
        Adj("新しい", "あたらしい", "新", .I), Adj("古い", "ふるい", "旧", .I), Adj("暑い", "あつい", "热", .I),
        Adj("寒い", "さむい", "冷", .I), Adj("忙しい", "いそがしい", "忙", .I), Adj("楽しい", "たのしい", "开心", .I),
        Adj("難しい", "むずかしい", "难", .I), Adj("易しい", "やさしい", "容易", .I), Adj("おいしい", "おいしい", "好吃", .I),
        Adj("早い", "はやい", "早", .I), Adj("長い", "ながい", "长", .I), Adj("強い", "つよい", "强", .I),
        Adj("痛い", "いたい", "疼", .I), Adj("若い", "わかい", "年轻", .I), Adj("嬉しい", "うれしい", "高兴", .I),
        Adj("いい", "いい", "好", .I, "「いい」变形时要用「よい」：よくない・よかった・よければ・よさそう"),
        Adj("かっこいい", "かっこいい", "帅", .I, "「かっこいい」=かっこ＋いい，变形同「いい」：かっこよくない・かっこよかった"),
        Adj("静か", "しずか", "安静", .NA), Adj("元気", "げんき", "有精神", .NA), Adj("便利", "べんり", "方便", .NA),
        Adj("有名", "ゆうめい", "有名", .NA), Adj("親切", "しんせつ", "热情", .NA), Adj("好き", "すき", "喜欢", .NA),
        Adj("上手", "じょうず", "擅长", .NA), Adj("簡単", "かんたん", "简单", .NA), Adj("大切", "たいせつ", "重要", .NA),
        Adj("暇", "ひま", "空闲", .NA), Adj("丁寧", "ていねい", "礼貌", .NA), Adj("大変", "たいへん", "辛苦", .NA),
        Adj("きれい", "きれい", "漂亮", .NA, "「きれい」虽以い结尾，却是な形容词（汉字「綺麗」的い不是词尾）"),
        Adj("嫌い", "きらい", "讨厌", .NA, "「嫌い」虽以い结尾，却是な形容词：嫌いじゃない・嫌いな人"),
        Adj("有名", "ゆうめい", "有名", .NA),
    ] as [Adj]).distinct { $0.kanji }

    /// 一般不说〜さ的词
    static let noNoun: Set<String> = ["好き", "嫌い", "有名", "上手", "暇"]

    static func named(_ k: String) -> Adj { all.first { $0.kanji == k }! }
    static func isIi(_ a: Adj) -> Bool { a.kanji == "いい" || a.kanji == "かっこいい" }

    /// い形：去い后的词干；いい→よ
    private static func iStem(_ a: Adj) -> Conj {
        isIi(a) ? Conj(a.kanji.dropLast(2) + "よ", a.kana.dropLast(2) + "よ") : Conj(String(a.kanji.dropLast()), String(a.kana.dropLast()))
    }

    private static func cat(_ c: Conj, _ s: String) -> Conj { Conj(c.surface + s, c.reading + s) }

    static func conj(_ a: Adj, _ f: AForm) -> Conj {
        if a.type == .NA {
            let tail: [AForm: String] = [
                .NEG: "ではない", .PAST: "だった", .NEGPAST: "ではなかった", .TE: "で", .BA: "なら", .ADV: "に",
                .SOU: "そう", .SUGI: "すぎる", .NOUN: "さ", .ATTR: "な",
            ]
            return cat(Conj(a.kanji, a.kana), tail[f]!)
        }
        let s = iStem(a)
        switch f {
        case .NEG: return cat(s, "くない")
        case .PAST: return cat(s, "かった")
        case .NEGPAST: return cat(s, "くなかった")
        case .TE: return cat(s, "くて")
        case .BA: return cat(s, "ければ")
        case .ADV: return cat(s, "く")
        case .SOU: return cat(s, isIi(a) ? "さそう" : "そう")
        case .SUGI: return cat(s, "すぎる")
        case .NOUN: return cat(s, "さ")
        case .ATTR: return Conj(a.kanji, a.kana)
        }
    }

    static func rule(_ a: Adj, _ f: AForm) -> String {
        if a.type == .NA {
            switch f {
        case .NEG: return "な形：词干＋ではない（口语：じゃない）"
        case .PAST: return "な形：词干＋だった（礼貌：でした）"
        case .NEGPAST: return "な形：词干＋ではなかった（口语：じゃなかった）"
        case .TE: return "な形：词干＋で"
        case .BA: return "な形：词干＋なら（ば）"
        case .ADV: return "な形：词干＋に"
        case .SOU: return "な形：词干＋そう"
        case .SUGI: return "な形：词干＋すぎる"
        case .NOUN: return "な形：词干＋さ"
        case .ATTR: return "な形修饰名词：词干＋な＋名词（静かな部屋）"
            }
        }
        switch f {
        case .NEG: return "い形：去い＋くない"
        case .PAST: return "い形：去い＋かった"
        case .NEGPAST: return "い形：去い＋くなかった"
        case .TE: return "い形：去い＋くて"
        case .BA: return "い形：去い＋ければ"
        case .ADV: return "い形：去い＋く"
        case .SOU: return "い形：去い＋そう（いい→よさそう、ない→なさそう）"
        case .SUGI: return "い形：去い＋すぎる"
        case .NOUN: return "い形：去い＋さ"
        case .ATTR: return "い形修饰名词：原形直接接名词（高い本），不加な"
        }
    }

    static func steps(_ a: Adj, _ f: AForm) -> [String] {
        let c = conj(a, f)
        var out = [
            "① 判断类型：「\(a.kanji)」是\(a.type.label)" + (a.trap.map { "（⚠ \($0)）" } ?? ""),
            "② 规则：" + rule(a, f),
            "③ 推导：\(a.kanji) → \(c.surface)（\(c.reading)）",
            "④ 作用：" + f.usage,
        ]
        if f == .SOU { out.append("💡 样态「高そう」=看起来贵；传闻「高いそうだ」=听说贵（接原形）。") }
        return out
    }

    static func buggy(_ a: Adj, _ f: AForm) -> [Wrong] {
        var out: [Wrong] = []
        let base = Conj(a.kanji, a.kana)
        func w(_ c: Conj, _ n: String) { out.append(Wrong(c, n)) }
        let cut = Conj(String(a.kanji.dropLast()), String(a.kana.dropLast()))
        if a.type == .I {
            let keepI = "要先去掉词尾「い」"
            let asNa = "当成了な形容词"
            let s = iStem(a)
            let raw = cut // いい→い（错误示范用）
            let ii = isIi(a)
            let iiNote = "「いい」变形要用「よい」"
            switch f {
                case .NEG: do { w(cat(base, "くない"), keepI); w(cat(s, "じゃない"), asNa); w(cat(s, "ない"), "漏了「く」"); if ii { w(cat(raw, "くない"), iiNote) } }
                case .PAST: do { w(cat(base, "かった"), keepI); w(cat(base, "だった"), "い形不能接「だった」"); w(cat(s, "だった"), asNa); if ii { w(cat(raw, "かった"), iiNote) } }
                case .NEGPAST: do { w(cat(s, "くないかった"), "「ない」的过去是「なかった」"); w(cat(base, "くなかった"), keepI); w(cat(s, "ではなかった"), asNa); if ii { w(cat(raw, "くなかった"), iiNote) } }
                case .TE: do { w(cat(base, "て"), "い形中顿是「くて」"); w(cat(s, "で"), asNa); w(cat(s, "くで"), "是「くて」，没有浊点"); if ii { w(cat(raw, "くて"), iiNote) } }
                case .BA: do { w(cat(base, "ければ"), keepI); w(cat(s, "けば"), "漏了「れ」"); w(cat(s, "くれば"), "是「ければ」"); if ii { w(cat(raw, "ければ"), iiNote) } }
                case .ADV: do { w(cat(s, "に"), asNa); w(cat(base, "に"), "い形副词是「去い＋く」"); w(cat(base, "く"), keepI) }
                case .SOU: do {
                    w(cat(base, "そう"), "「普通形＋そう」是传闻“听说…”，样态要去い")
                    w(cat(s, "くそう"), "去い直接加そう，不加く")
                    if ii { w(cat(s, "そう"), "「いい」的样态是特殊的「よさそう」") } else { w(cat(s, "さそう"), "只有いい/ない才用〜さそう") }
                }
                case .SUGI: do { w(cat(base, "すぎる"), keepI); w(cat(s, "くすぎる"), "去い直接加すぎる，不加く"); if ii { w(cat(raw, "すぎる"), iiNote) } }
                case .NOUN: do { w(cat(base, "さ"), keepI); w(cat(s, "くさ"), "去い直接加さ"); if ii { w(cat(raw, "さ"), iiNote) } }
                case .ATTR: do { w(cat(base, "な"), "い形修饰名词不加な"); w(cat(s, "くの"), "い形原形直接修饰名词"); w(cat(base, "の"), "い形原形直接修饰名词，不加の") }
            }
        } else {
            let trapStem = a.kana.hasSuffix("い") ? cut : nil
            let asI = "当成了い形容词" + (a.trap.map { "（\($0)）" } ?? "")
            func b(_ s: String) -> Conj { cat(base, s) }
            switch f {
                case .NEG: do { w(b("くない"), asI); w(b("ないだ"), "な形否定是「ではない／じゃない」"); if let ts = trapStem { w(cat(ts, "くない"), asI) } }
                case .PAST: do { w(b("かった"), asI); w(b("なだった"), "多了「な」"); if let ts = trapStem { w(cat(ts, "かった"), asI) } }
                case .NEGPAST: do { w(b("くなかった"), asI); w(b("ではないかった"), "「ない」的过去是「なかった」"); if let ts = trapStem { w(cat(ts, "くなかった"), asI) } }
                case .TE: do { w(b("くて"), asI); w(b("なで"), "多了「な」"); w(b("だて"), "な形中顿是词干＋で"); if let ts = trapStem { w(cat(ts, "くて"), asI) } }
                case .BA: do { w(b("ければ"), asI); w(b("なければ"), "な形假定是词干＋「なら」"); if let ts = trapStem { w(cat(ts, "ければ"), asI) } }
                case .ADV: do { w(b("く"), asI); w(b("な"), "「な」用于修饰名词，修饰动词要用「に」"); if let ts = trapStem { w(cat(ts, "く"), asI) } }
                case .SOU: do { w(b("なそう"), "样态直接接词干，不加な"); w(b("だそう"), "「だそう」是传闻“听说”"); if let ts = trapStem { w(cat(ts, "そう"), asI) } }
                case .SUGI: do { w(b("なすぎる"), "直接接词干，不加な"); w(b("くすぎる"), asI); if let ts = trapStem { w(cat(ts, "すぎる"), asI) } }
                case .NOUN: do { w(b("なさ"), "直接接词干，不加な"); w(b("く"), asI) }
                case .ATTR: do { w(base, "な形修饰名词必须加「な」"); w(b("の"), "な形修饰名词用「な」不用「の」"); w(b("い"), asI) }
            }
        }
        let right = conj(a, f)
        return out.filter { !$0.conj.same(right) }.distinct { $0.conj.reading }
    }

    static func otherForms(_ a: Adj, _ f: AForm) -> [Wrong] {
        let right = conj(a, f)
        return AForm.allCases.filter { $0 != f && !($0 == .NOUN && noNoun.contains(a.kanji)) }
            .map { Wrong(conj(a, $0), "这是「\($0.label)」，不是「\(f.label)」") }
            .filter { !$0.conj.same(right) }
    }
}
