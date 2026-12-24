import Foundation

/// 假名行列工具：五段动词词尾在 あいうえお 段之间移动。
enum Kana {
    /// 一类动词词尾（う段）→ 该行的 あ い う え お 五段；う 行的あ段用「わ」
    static let godanRow: [Character: [Character]] = [
        "う": Array("わいうえお"), "く": Array("かきくけこ"), "ぐ": Array("がぎぐげご"), "す": Array("さしすせそ"),
        "つ": Array("たちつてと"), "ぬ": Array("なにぬねの"), "ぶ": Array("ばびぶべぼ"), "む": Array("まみむめも"),
        "る": Array("らりるれろ"),
    ]
    private static let rows: [[Character]] = [
        "あいうえお", "かきくけこ", "がぎぐげご", "さしすせそ", "ざじずぜぞ", "たちつてと", "だぢづでど",
        "なにぬねの", "はひふへほ", "ばびぶべぼ", "ぱぴぷぺぽ", "まみむめも", "や　ゆ　よ", "らりるれろ", "わ　　　を",
    ].map { Array($0) }
    static let vowelName = ["あ段", "い段", "う段", "え段", "お段"]

    /// 返回假名所在的段（0=あ…4=お），未知返回 -1
    static func vowelOf(_ c: Character) -> Int {
        if c == "　" { return -1 }
        for r in rows { if let i = r.firstIndex(of: c) { return i } }
        return -1
    }

    static func shift(_ ending: Character, _ vowel: Int) -> String { String(godanRow[ending]![vowel]) }
}

enum VGroup: String, CaseIterable {
    case G1, G2, SURU, KURU
    var label: String {
        switch self {
        case .G1: return "一类动词（五段）"
        case .G2: return "二类动词（一段）"
        case .SURU: return "三类动词（サ变・する）"
        case .KURU: return "三类动词（カ变・来る）"
        }
    }
}

struct Verb {
    let kanji: String
    let kana: String
    /// 中文核心意思（用于“被{v}”“能{v}”等模板）
    let zh: String
    let group: VGroup
    /// 是否他动词（自动词不出“被{v}”的意思题）
    let vt: Bool
    /// 状态动词：没有可能形/命令形/意向形/被动/使役
    let stative: Bool
    /// 容易混淆的同音/近形词提示
    let pair: String?

    init(_ kanji: String, _ kana: String, _ zh: String, _ group: VGroup, vt: Bool = true, st: Bool = false, pair: String? = nil) {
        self.kanji = kanji; self.kana = kana; self.zh = zh; self.group = group
        self.vt = vt; self.stative = st; self.pair = pair
    }

    /// 非意志动词：不出“…吧／给我…！／不许…”的意思题
    var volitional: Bool { !stative && !["減る", "散る", "終わる", "焦る", "死ぬ", "滑る"].contains(kanji) }
}

enum Verbs {
    private static func g1(_ k: String, _ r: String, _ zh: String, vt: Bool = true, st: Bool = false, pair: String? = nil) -> Verb {
        Verb(k, r, zh, .G1, vt: vt, st: st, pair: pair)
    }
    private static func g2(_ k: String, _ r: String, _ zh: String, vt: Bool = true, st: Bool = false, pair: String? = nil) -> Verb {
        Verb(k, r, zh, .G2, vt: vt, st: st, pair: pair)
    }

    static let all: [Verb] = [
        // —— 一类：く・ぐ・す・つ・ぬ・ぶ・む・う・る ——
        g1("書く", "かく", "写"), g1("聞く", "きく", "听"), g1("行く", "いく", "去", vt: false),
        g1("歩く", "あるく", "走路", vt: false), g1("働く", "はたらく", "工作", vt: false),
        g1("泳ぐ", "およぐ", "游泳", vt: false), g1("急ぐ", "いそぐ", "赶（时间）", vt: false),
        g1("脱ぐ", "ぬぐ", "脱"),
        g1("話す", "はなす", "说"), g1("出す", "だす", "交出"), g1("貸す", "かす", "借给（别人）"),
        g1("探す", "さがす", "找"),
        g1("待つ", "まつ", "等"), g1("持つ", "もつ", "拿"), g1("立つ", "たつ", "站", vt: false),
        g1("死ぬ", "しぬ", "死", vt: false),
        g1("遊ぶ", "あそぶ", "玩", vt: false), g1("呼ぶ", "よぶ", "叫"), g1("飛ぶ", "とぶ", "飞", vt: false),
        g1("選ぶ", "えらぶ", "选"),
        g1("読む", "よむ", "读"), g1("飲む", "のむ", "喝"), g1("休む", "やすむ", "休息", vt: false),
        g1("住む", "すむ", "住", vt: false), g1("頼む", "たのむ", "拜托"),
        g1("買う", "かう", "买"), g1("会う", "あう", "见面", vt: false), g1("言う", "いう", "说"),
        g1("使う", "つかう", "用"), g1("洗う", "あらう", "洗"), g1("手伝う", "てつだう", "帮忙"),
        g1("習う", "ならう", "学"), g1("笑う", "わらう", "笑"),
        g1("作る", "つくる", "做"), g1("取る", "とる", "拿"), g1("乗る", "のる", "乘坐", vt: false),
        g1("終わる", "おわる", "结束", vt: false), g1("送る", "おくる", "送"), g1("怒る", "おこる", "生气", vt: false),
        g1("分かる", "わかる", "懂", vt: false, st: true), g1("ある", "ある", "有", vt: false, st: true),
        // —— 例外一类：长得像二类（る前是い段/え段）——
        g1("入る", "はいる", "进入", vt: false), g1("帰る", "かえる", "回去", vt: false, pair: "変える（かえる・二类）"),
        g1("知る", "しる", "知道"), g1("切る", "きる", "切", pair: "着る（きる・二类）"),
        g1("走る", "はしる", "跑", vt: false), g1("要る", "いる", "需要", vt: false, st: true, pair: "いる（在・二类）"),
        g1("減る", "へる", "减少", vt: false), g1("しゃべる", "しゃべる", "聊天"),
        g1("滑る", "すべる", "滑", vt: false), g1("限る", "かぎる", "限定"), g1("焦る", "あせる", "着急", vt: false),
        g1("蹴る", "ける", "踢"), g1("握る", "にぎる", "握"), g1("散る", "ちる", "凋落", vt: false),
        // —— 二类 ——
        g2("食べる", "たべる", "吃"), g2("見る", "みる", "看"), g2("起きる", "おきる", "起床", vt: false),
        g2("寝る", "ねる", "睡觉", vt: false), g2("着る", "きる", "穿", pair: "切る（きる・一类）"),
        g2("出る", "でる", "出去", vt: false), g2("教える", "おしえる", "教"), g2("覚える", "おぼえる", "记住"),
        g2("忘れる", "わすれる", "忘记"), g2("開ける", "あける", "打开"), g2("閉める", "しめる", "关"),
        g2("借りる", "かりる", "借（进来）"), g2("降りる", "おりる", "下（车）", vt: false),
        g2("浴びる", "あびる", "淋（浴）"), g2("始める", "はじめる", "开始"), g2("答える", "こたえる", "回答", vt: false),
        g2("変える", "かえる", "改变", pair: "帰る（かえる・一类）"), g2("信じる", "しんじる", "相信"),
        g2("集める", "あつめる", "收集"), g2("捨てる", "すてる", "扔"),
        g2("いる", "いる", "在", vt: false, st: true, pair: "要る（いる・一类）"),
        g2("できる", "できる", "会/能", vt: false, st: true),
        // —— 三类 ——
        Verb("する", "する", "做", .SURU),
        Verb("勉強する", "べんきょうする", "学习", .SURU),
        Verb("説明する", "せつめいする", "说明", .SURU),
        Verb("運動する", "うんどうする", "运动", .SURU, vt: false),
        Verb("結婚する", "けっこんする", "结婚", .SURU, vt: false),
        Verb("来る", "くる", "来", .KURU, vt: false),
    ]

    private static let index = Dictionary(uniqueKeysWithValues: all.map { ($0.kanji, $0) })
    static func byKanji(_ k: String) -> Verb? { index[k] }

    /// 词尾是「る」且前一个假名在い段/え段，却是一类 —— 最常见的陷阱
    static func isTrap(_ v: Verb) -> Bool {
        guard v.group == .G1, v.kana.hasSuffix("る"), v.kana.count >= 2 else { return false }
        let vw = Kana.vowelOf(v.kana.dropLast().last!)
        return vw == 1 || vw == 3
    }
}
