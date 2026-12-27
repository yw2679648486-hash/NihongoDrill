import Foundation

struct Conj: Codable {
    let surface: String
    let reading: String
    init(_ surface: String, _ reading: String) { self.surface = surface; self.reading = reading }
    /// 用读音判等：同一读音视为同一答案
    func same(_ o: Conj) -> Bool { reading == o.reading }
}

/// 错误变形 + 错在哪里
struct Wrong {
    let conj: Conj
    let note: String
    init(_ conj: Conj, _ note: String) { self.conj = conj; self.note = note }
}

enum VForm: String, CaseIterable {
    case DICT, MASU, NAI, NAKATTA, TE, TA, POT, VOL, IMP, PROHIB, BA, TARA, PASS, CAUS, CAUSPASS

    var label: String { Self.info[self]!.0 }
    /// 意思题模板，{v}=中文动词
    var meaningTpl: String? { Self.info[self]!.1 }
    /// 作用
    var usage: String { Self.info[self]!.2 }

    private static let info: [VForm: (String, String?, String)] = [
        .DICT: ("辞书形（原形）", nil, "原形，词典里查到的形式；可接〜ことができる、〜前に、〜つもり 等"),
        .MASU: ("ます形", "{v}（礼貌说法）", "礼貌体；去掉ます剩下的「连用形」可接〜たい（想）、〜ながら（一边）、〜に行く（去做）"),
        .NAI: ("ない形", "不{v}", "否定；可接〜ないでください（请不要）、〜なければならない（必须）、〜なくてもいい（不必）"),
        .NAKATTA: ("なかった形（否定过去）", "（当时）没{v}", "否定的过去式"),
        .TE: ("て形", nil, "连接动作（…然后…）、〜てください（请）、〜ている（正在／状态）、〜てもいい（可以）、〜てはいけない（不许）"),
        .TA: ("た形（过去）", "{v}了", "过去／完成；可接〜たことがある（做过）、〜たほうがいい（最好）、〜たり〜たりする"),
        .POT: ("可能形", "能{v}", "表示能力或可能性“能…”；对象一般改用「が」：日本語が話せる"),
        .VOL: ("意向形", "{v}吧／打算{v}", "劝诱“…吧”；〜(よ)うと思う（打算）、〜(よ)うとする（正要／试图）"),
        .IMP: ("命令形", "（命令）给我{v}！", "粗鲁的命令，多见于口号、运动场、紧急场合、间接引语"),
        .PROHIB: ("禁止形", "不许{v}！", "粗鲁的禁止“不许…”；辞书形＋な"),
        .BA: ("假定形（〜ば）", "如果{v}的话", "假定条件“如果…就…”；〜ばよかった（要是…就好了）、〜ば〜ほど（越…越…）"),
        .TARA: ("〜たら形", "{v}了之后／要是{v}了", "“…了以后／如果…”；也表示“一…就发现”（窓を開けたら雪だった）"),
        .PASS: ("被动形（受身）", "被（别人）{v}", "被动“被…”；也可表示受害（雨に降られた）和尊敬"),
        .CAUS: ("使役形", "让／叫（别人）{v}", "使役“让／叫某人做…”；〜させてください（请让我…）"),
        .CAUSPASS: ("使役被动形", "被迫{v}", "被迫做“被（某人）逼着做…”；使役＋被动"),
    ]
}

enum Conjugator {
    static let quizForms: [VForm] = VForm.allCases.filter { $0 != .DICT }
    private static let stativeOk: Set<VForm> = [.DICT, .MASU, .NAI, .NAKATTA, .TE, .TA, .BA, .TARA]

    static func available(_ v: Verb, _ f: VForm) -> Bool { !v.stative || stativeOk.contains(f) }

    // ———————————— 正确变形 ————————————

    private static func teSuffix(_ v: Verb) -> String {
        switch v.kana.last! {
        case "く": return v.kanji == "行く" ? "って" : "いて"
        case "ぐ": return "いで"
        case "す": return "して"
        case "う", "つ", "る": return "って"
        default: return "んで" // む ぶ ぬ
        }
    }

    private static func ta(_ s: String) -> String { s.replacingOccurrences(of: "て", with: "た").replacingOccurrences(of: "で", with: "だ") }
    private static func taSuffix(_ v: Verb) -> String { ta(teSuffix(v)) }

    private static let suruTable: [VForm: String] = [
        .DICT: "する", .MASU: "します", .NAI: "しない", .NAKATTA: "しなかった", .TE: "して", .TA: "した", .POT: "できる", .VOL: "しよう", .IMP: "しろ", .PROHIB: "するな", .BA: "すれば", .TARA: "したら", .PASS: "される", .CAUS: "させる", .CAUSPASS: "させられる",
    ]
    private static let kuruTable: [VForm: String] = [
        .DICT: "くる", .MASU: "きます", .NAI: "こない", .NAKATTA: "こなかった", .TE: "きて", .TA: "きた", .POT: "こられる", .VOL: "こよう", .IMP: "こい", .PROHIB: "くるな", .BA: "くれば", .TARA: "きたら", .PASS: "こられる", .CAUS: "こさせる", .CAUSPASS: "こさせられる",
    ]

    private static func kuru(_ v: Verb, _ r: String) -> Conj { Conj(v.kanji == "来る" ? "来" + r.dropFirst() : r, r) }
    private static func suru(_ v: Verb, _ sfx: String) -> Conj { Conj(v.kanji.dropLast(2) + sfx, v.kana.dropLast(2) + sfx) }

    /// 去掉最后一个假名后接 sfx
    private static func stem(_ v: Verb, _ sfx: String) -> Conj { Conj(v.kanji.dropLast() + sfx, v.kana.dropLast() + sfx) }
    private static func row(_ v: Verb, _ vowel: Int, _ tail: String) -> Conj { stem(v, Kana.shift(v.kana.last!, vowel) + tail) }

    static func conj(_ v: Verb, _ f: VForm) -> Conj {
        switch v.group {
        case .SURU: return suru(v, suruTable[f]!)
        case .KURU: return kuru(v, kuruTable[f]!)
        case .G2:
            switch f {
            case .DICT: return Conj(v.kanji, v.kana)
            case .MASU: return stem(v, "ます"); case .NAI: return stem(v, "ない"); case .NAKATTA: return stem(v, "なかった")
            case .TE: return stem(v, "て"); case .TA: return stem(v, "た"); case .POT: return stem(v, "られる")
            case .VOL: return stem(v, "よう"); case .IMP: return stem(v, "ろ"); case .PROHIB: return Conj(v.kanji + "な", v.kana + "な")
            case .BA: return stem(v, "れば"); case .TARA: return stem(v, "たら"); case .PASS: return stem(v, "られる")
            case .CAUS: return stem(v, "させる"); case .CAUSPASS: return stem(v, "させられる")
            }
        case .G1:
            if v.kanji == "ある" && f == .NAI { return Conj("ない", "ない") }
            if v.kanji == "ある" && f == .NAKATTA { return Conj("なかった", "なかった") }
            switch f {
                case .DICT: return Conj(v.kanji, v.kana)
                case .MASU: return row(v, 1, "ます"); case .NAI: return row(v, 0, "ない"); case .NAKATTA: return row(v, 0, "なかった")
                case .TE: return stem(v, teSuffix(v)); case .TA: return stem(v, taSuffix(v))
                case .POT: return row(v, 3, "る"); case .VOL: return row(v, 4, "う"); case .IMP: return row(v, 3, "")
                case .PROHIB: return Conj(v.kanji + "な", v.kana + "な"); case .BA: return row(v, 3, "ば")
                case .TARA: return stem(v, taSuffix(v) + "ら"); case .PASS: return row(v, 0, "れる")
                case .CAUS: return row(v, 0, "せる")
                case .CAUSPASS: return row(v, 0, v.kana.last! == "す" ? "せられる" : "される")
            }
        }
    }

    // ———————————— 解析：分类 + 规则 + 推导 ————————————

    static func classify(_ v: Verb) -> String {
        let e = v.kana.last!
        switch v.group {
        case .SURU: return "「\(v.kanji)」以「する」结尾 → 三类（サ变）动词，变形不规则，要整体记。"
        case .KURU: return "「来る」→ 三类（カ变）动词，汉字不变但读音会变（く／き／こ），要整体记。"
        case .G2:
            let p = v.kana.dropLast().last!
            return "词尾是「る」，前一个假名「\(p)」在\(Kana.vowelName[Kana.vowelOf(p)]) → 二类（一段）动词。"
        case .G1:
            if e != "る" { return "词尾是「\(e)」不是「る」→ 一定是一类（五段）动词。" }
            let p = v.kana.dropLast().last!
            let vw = Kana.vowelOf(p)
            if vw == 1 || vw == 3 { return "词尾「る」前是「\(p)」（\(Kana.vowelName[vw])），按规律像二类，但「\(v.kanji)」是【例外一类】动词，必须单独记！" }
            return "词尾是「る」，前一个假名「\(p)」在\(Kana.vowelName[vw])（不是い段/え段）→ 一类（五段）动词。"
        }
    }

    /// 变形后去掉不变的词干，只留变化的部分
    static func changed(_ v: Verb, _ c: Conj) -> String {
        let head = String(v.kana.dropLast())
        return c.reading.hasPrefix(head) ? String(c.reading.dropFirst(head.count)) : c.reading
    }

    static func rule(_ v: Verb, _ f: VForm) -> String {
        switch v.group {
        case .SURU: return "三类「する」：する → \(suruTable[f]!)" + (f == .POT ? "（可能形是「できる」，不是しれる）" : "")
        case .KURU: return "三类「来る」：くる → \(kuruTable[f]!)（注意读音）"
        case .G2:
            switch f {
            case .DICT: return "原形"
            case .PROHIB: return "二类禁止形：辞书形＋な"
            case .POT: return "二类可能形：去る＋られる（口语常说〜れる，叫“ら抜き”，考试按〜られる）"
            case .PASS: return "二类被动形：去る＋られる（和可能形同形，看语境区分）"
            case .CAUSPASS: return "二类使役被动：去る＋させられる（二类不能缩约）"
            default: return "二类：去掉「る」＋「" + changed(v, conj(v, f)) + "」"
            }
        case .G1:
            switch f {
            case .DICT: return "原形"
            case .MASU: return "一类ます形：词尾う段 → い段，再加「ます」"
            case .NAI: return "一类ない形：词尾う段 → あ段，再加「ない」（词尾「う」→「わ」，不是「あ」）"
            case .NAKATTA: return "先变ない形（う段→あ段＋ない），再把「ない」变成「なかった」"
            case .TE: return "一类て形音便：う・つ・る→って｜む・ぶ・ぬ→んで｜く→いて｜ぐ→いで｜す→して（行く例外→行って）"
            case .TA: return "一类た形音便：和て形一样，把て/で换成た/だ"
            case .POT: return "一类可能形：词尾う段 → え段，再加「る」（变成二类动词，可以继续变形）"
            case .VOL: return "一类意向形：词尾う段 → お段，再加「う」"
            case .IMP: return "一类命令形：词尾う段 → え段，到此结束"
            case .PROHIB: return "禁止形：辞书形＋な（三类同样）"
            case .BA: return "一类假定形：词尾う段 → え段，再加「ば」"
            case .TARA: return "先变た形，再加「ら」"
            case .PASS: return "一类被动形：词尾う段 → あ段，再加「れる」（う→わ）"
            case .CAUS: return "一类使役形：词尾う段 → あ段，再加「せる」（う→わ）"
            case .CAUSPASS: return "一类使役被动：词尾う段 → あ段，再加「される」（缩约形；完整形〜せられる也对）；词尾是「す」的不能缩约，只能用〜させられる"
            }
        }
    }

    static func derive(_ v: Verb, _ f: VForm) -> String {
        let c = conj(v, f)
        if v.kanji == "ある" && (f == .NAI || f == .NAKATTA) { return "ある 的否定是特殊的「\(c.surface)」（不是あらない）" }
        if v.group == .G1 && f != .DICT && f != .PROHIB {
            return "\(v.kanji)：「\(v.kana.last!)」→「\(changed(v, c))」 → \(c.surface)（\(c.reading)）"
        }
        return "\(v.kanji)（\(v.kana)） → \(c.surface)（\(c.reading)）"
    }

    static func mnemonic(_ f: VForm) -> String? {
        switch f {
        case .TE, .TA, .TARA: return "口诀：「う・つ・る 促音って，む・ぶ・ぬ 拨音んで，く→いて ぐ→いで，す→して，行く例外って」"
        case .POT, .PASS: return "对比：一类「え段＋る」=可能，「あ段＋れる」=被动；二类两者都是「〜られる」"
        case .CAUSPASS: return "公式：使役（せる）＋被动（られる）＝させられる；一类可缩成〜される（す结尾除外）"
        case .NAI: return "注意：词尾「う」的ない形是「わない」（買う→買わない），ある→ない"
        case .VOL: return "一类：お段＋う（行こう）；二类：去る＋よう（食べよう）；する→しよう；来る→こよう"
        case .BA: return "一类/二类都是「え段＋ば」：書けば・食べれば；する→すれば；来る→くれば"
        default: return nil
        }
    }

    static let trapList = "⚠ 例外一类常见：入る・帰る・知る・切る・走る・要る・減る・しゃべる・滑る・限る・焦る・蹴る・握る・散る"

    static func steps(_ v: Verb, _ f: VForm) -> [String] {
        var out = [
            "① 判断类别：" + classify(v),
            "② 规则：" + rule(v, f),
            "③ 推导：" + derive(v, f),
            "④ 作用：" + f.usage,
        ]
        if let m = mnemonic(f) { out.append("💡 \(m)") }
        if Verbs.isTrap(v) { out.append(trapList) }
        if let p = v.pair { out.append("⚠ 易混：\(v.kanji)（\(v.kana)）↔ \(p)") }
        return out
    }

    // ———————————— 典型错误（用作干扰项） ————————————

    static func buggy(_ v: Verb, _ f: VForm) -> [Wrong] {
        var out: [Wrong] = []
        func w(_ c: Conj, _ note: String) { out.append(Wrong(c, note)) }
        func sw(_ tail: String) -> Conj { stem(v, tail) } // 去词尾直接接
        switch v.group {
        case .G1:
            let e = v.kana.last!
            let asG2Note = Verbs.isTrap(v) ? "「\(v.kanji)」是例外一类，不能按二类“去る直接加”" : "误当二类：去掉词尾直接加"
            switch f {
                    case .MASU: do { w(row(v, 0, "ます"), "用了あ段，ます形应为い段"); w(sw("ます"), asG2Note); w(row(v, 3, "ます"), "用了え段，ます形应为い段") }
                    case .NAI: do {
                        w(row(v, 1, "ない"), "用了い段（い段是ます形的变法）"); w(sw("ない"), asG2Note)
                        if e == "う" { w(sw("あない"), "词尾「う」要变成「わ」，不是「あ」") }
                        w(row(v, 3, "ない"), "用了え段，ない形应为あ段")
                    }
                    case .NAKATTA: do {
                        w(row(v, 1, "なかった"), "用了い段"); w(sw("なかった"), asG2Note)
                        w(row(v, 0, "ないかった"), "「ない」的过去是「なかった」，不是ないかった")
                        if e == "う" { w(sw("あなかった"), "词尾「う」要变成「わ」") }
                    }
                    case .TE, .TA, .TARA: do {
                        let ok = teSuffix(v)
                        func conv(_ s: String) -> String {
                            switch f {
                            case .TE: return s
                            case .TA: return ta(s)
                            default: return ta(s) + "ら"
                            }
                        }
                        if v.kanji == "行く" { w(sw(conv("いて")), "「行く」是例外：不是行いて，而是行って") }
                        let note = "音便错了：「\(e)」结尾应变成「\(conv(ok))」"
                        for s in ["って", "んで", "いて", "いで", "して"] where s != ok { w(sw(conv(s)), note) }
                        if ok == "んで" { w(sw(conv("んて")), "漏了浊点：应为「\(conv("んで"))」") }
                        if ok == "いで" { w(sw(conv("いて")), "「ぐ」变「\(conv("いで"))」，要有浊点") }
                        w(sw(conv("て")), asG2Note)
                    }
                    case .POT: do { w(row(v, 3, "られる"), "可能形是「え段＋る」，后面不再加られる"); w(sw("られる"), asG2Note); w(row(v, 1, "れる"), "用了い段") }
                    case .VOL: do { w(row(v, 4, "よう"), "一类意向形是「お段＋う」，不加よう"); w(sw("よう"), asG2Note); w(row(v, 0, "う"), "用了あ段，应为お段") }
                    case .IMP: do { w(sw("ろ"), asG2Note + "（去る＋ろ是二类的命令形）"); w(row(v, 1, ""), "用了い段，命令形应为え段"); w(row(v, 4, ""), "用了お段，命令形应为え段") }
                    case .PROHIB: do { w(row(v, 3, "な"), "禁止形是「辞书形＋な」，不是命令形＋な"); w(row(v, 0, "な"), "禁止形是「辞书形＋な」") }
                    case .BA: do { w(sw("れば"), asG2Note); w(row(v, 0, "ば"), "「あ段＋ば」是古语，现代用「え段＋ば」"); w(row(v, 1, "ば"), "用了い段，应为え段") }
                    case .PASS: do { w(row(v, 1, "れる"), "用了い段，被动是あ段＋れる"); w(row(v, 0, "られる"), "一类是「あ段＋れる」，不是られる"); w(sw("られる"), asG2Note) }
                    case .CAUS: do {
                        w(row(v, 0, "させる"), "一类是「あ段＋せる」，多了「さ」（“さ入れ”错误）")
                        w(sw("させる"), asG2Note); w(row(v, 3, "させる"), "用了え段")
                    }
                    case .CAUSPASS: do {
                        if e == "す" { w(row(v, 0, "される"), "词尾是「す」的不能缩约成〜される，要用〜させられる") }
                        else { w(row(v, 0, "させられる"), "多了「さ」：一类是あ段＋せられる／される") }
                        w(row(v, 0, "れさせる"), "顺序反了：先使役（せ）后被动（られ）")
                        w(sw("させられる"), asG2Note)
                    }
                    case .DICT: break
            }
        case .G2:
            let asG1 = "误当一类：把「る」当作词尾变形"
            let keepRu = "要先去掉「る」"
            func full(_ tail: String) -> Conj { Conj(v.kanji + tail, v.kana + tail) }
            switch f {
                    case .MASU: do { w(sw("ります"), asG1); w(full("ます"), keepRu) }
                    case .NAI: do { w(sw("らない"), asG1); w(full("ない"), keepRu) }
                    case .NAKATTA: do { w(sw("らなかった"), asG1); w(sw("ないかった"), "「ない」的过去是「なかった」"); w(full("なかった"), keepRu) }
                    case .TE: do { w(sw("って"), asG1); w(full("て"), keepRu); w(sw("んで"), "二类て形就是去る＋て，没有音便") }
                    case .TA: do { w(sw("った"), asG1); w(full("た"), keepRu); w(sw("んだ"), "二类た形就是去る＋た，没有音便") }
                    case .TARA: do { w(sw("ったら"), asG1); w(full("たら"), keepRu) }
                    case .POT: do { w(full("られる"), keepRu); w(sw("らせる"), "这不是可能形") }
                    case .VOL: do { w(sw("ろう"), asG1 + "（る→ろ＋う）"); w(full("よう"), keepRu) }
                    case .IMP: do { w(sw("れ"), asG1 + "（る→れ）"); w(full("ろ"), keepRu) }
                    case .PROHIB: do { w(sw("ろな"), "禁止形是「辞书形＋な」"); w(sw("らな"), "禁止形是「辞书形＋な」") }
                    case .BA: do { w(full("ば"), "要把「る」变成「れ」再加ば"); w(sw("らば"), asG1) }
                    case .PASS: do { w(full("れる"), keepRu); w(sw("らせる"), "这不是被动形") }
                    case .CAUS: do { w(sw("らせる"), asG1 + "（る→ら＋せる）"); w(sw("せる"), "二类是去る＋させる，漏了「さ」") }
                    case .CAUSPASS: do { w(sw("さされる"), "二类不能缩约成〜さされる"); w(sw("られさせる"), "顺序反了：先使役后被动") }
                    case .DICT: break
            }
        case .SURU:
            let bad: [VForm: [String]] = [
                    .MASU: ["すります", "さます"],
                    .NAI: ["さない", "すない", "せない"],
                    .NAKATTA: ["さなかった", "すなかった"],
                    .TE: ["しって", "すって"],
                    .TA: ["しった", "すった"],
                    .POT: ["しれる", "すれる", "しられる"],
                    .VOL: ["すよう", "そう", "しろう"],
                    .IMP: ["すれ", "すろ"],
                    .PROHIB: ["しな", "しろな"],
                    .BA: ["しれば", "せば"],
                    .TARA: ["すったら", "しったら"],
                    .PASS: ["しられる", "すられる"],
                    .CAUS: ["しさせる", "すらせる"],
                    .CAUSPASS: ["しさせられる", "さされる"],
            ]
            for r in bad[f] ?? [] { w(suru(v, r), "「する」不规则，正确是「\(suruTable[f]!)」") }
        case .KURU:
            let bad: [VForm: [String]] = [
                    .MASU: ["こます", "くります"],
                    .NAI: ["きない", "くない", "こらない"],
                    .NAKATTA: ["きなかった", "くなかった"],
                    .TE: ["こて", "くって"],
                    .TA: ["こた", "くった"],
                    .POT: ["きられる", "くられる"],
                    .VOL: ["きよう", "くよう", "こう"],
                    .IMP: ["きろ", "くれ"],
                    .PROHIB: ["こな", "こるな"],
                    .BA: ["これば", "きれば"],
                    .TARA: ["こたら", "くったら"],
                    .PASS: ["きられる", "くられる"],
                    .CAUS: ["きさせる", "くさせる", "こらせる"],
                    .CAUSPASS: ["きさせられる", "こさされる"],
            ]
            for r in bad[f] ?? [] { w(kuru(v, r), "「来る」读音不规则，正确读「\(kuruTable[f]!)」") }
        }
        let right = conj(v, f)
        return out.filter { !$0.conj.same(right) }.distinct { $0.conj.reading }
    }

    /// 题目用：所有其他形式（作为“混淆的另一种形”干扰项）
    static func otherForms(_ v: Verb, _ f: VForm) -> [Wrong] {
        let right = conj(v, f)
        return quizForms.filter { $0 != f && available(v, $0) }
            .map { Wrong(conj(v, $0), "这是「\($0.label)」，不是题目要的「\(f.label)」") }
            .filter { !$0.conj.same(right) }
    }

    /// 某个变形结果对应哪些形式（同形时可能多个）
    static func formsOf(_ v: Verb, _ c: Conj) -> [VForm] { quizForms.filter { available(v, $0) && conj(v, $0).same(c) } }
}
