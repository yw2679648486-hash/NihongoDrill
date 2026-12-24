import Foundation

/// 特殊敬语动词：尊敬语（抬高对方的动作）/ 谦让语（压低自己的动作）
struct KeigoEntry {
    let base: String, zh: String, sonkei: [String], kenjo: [String]
    init(_ base: String, _ zh: String, _ sonkei: [String], _ kenjo: [String]) {
        self.base = base; self.zh = zh; self.sonkei = sonkei; self.kenjo = kenjo
    }
}

/// お〜になる / お〜する 句型用
struct KeigoPattern {
    let dict: String, masuStem: String, obj: String, zh: String, humbleOk: Bool
    init(_ dict: String, _ masuStem: String, _ obj: String, _ zh: String, _ humbleOk: Bool) {
        self.dict = dict; self.masuStem = masuStem; self.obj = obj; self.zh = zh; self.humbleOk = humbleOk
    }
}

enum Keigo {
    static let entries: [KeigoEntry] = [
        KeigoEntry("行く", "去", ["いらっしゃる", "おいでになる"], ["参る", "伺う"]),
        KeigoEntry("来る", "来", ["いらっしゃる", "お見えになる", "お越しになる"], ["参る"]),
        KeigoEntry("いる", "在", ["いらっしゃる"], ["おる"]),
        KeigoEntry("言う", "说", ["おっしゃる"], ["申す", "申し上げる"]),
        KeigoEntry("見る", "看", ["ご覧になる"], ["拝見する"]),
        KeigoEntry("食べる・飲む", "吃・喝", ["召し上がる"], ["いただく"]),
        KeigoEntry("する", "做", ["なさる"], ["いたす"]),
        KeigoEntry("知っている", "知道", ["ご存じだ"], ["存じている", "存じ上げている"]),
        KeigoEntry("会う", "见", ["お会いになる"], ["お目にかかる"]),
        KeigoEntry("聞く", "听／问", ["お聞きになる"], ["伺う", "拝聴する"]),
        KeigoEntry("くれる", "（别人）给我", ["くださる"], []),
        KeigoEntry("もらう", "得到", [], ["いただく"]),
        KeigoEntry("あげる", "（我）给别人", [], ["さしあげる"]),
        KeigoEntry("思う", "想", ["お思いになる"], ["存じる"]),
        KeigoEntry("寝る", "睡", ["お休みになる"], []),
        KeigoEntry("着る", "穿", ["お召しになる"], []),
        KeigoEntry("見せる", "给…看", ["お見せになる"], ["お目にかける", "ご覧に入れる"]),
        KeigoEntry("借りる", "借", ["お借りになる"], ["拝借する"]),
        KeigoEntry("ある", "有", [], ["ござる"]),
    ]

    static let patterns: [KeigoPattern] = [
        KeigoPattern("読む", "読み", "この本を", "读", false),
        KeigoPattern("書く", "書き", "お手紙を", "写", true),
        KeigoPattern("待つ", "待ち", "こちらで", "等", true),
        KeigoPattern("使う", "使い", "このパソコンを", "用", false),
        KeigoPattern("持つ", "持ち", "お荷物を", "拿", true),
        KeigoPattern("送る", "送り", "資料を", "寄送", true),
        KeigoPattern("帰る", "帰り", "もう", "回去", false),
        KeigoPattern("調べる", "調べ", "その件を", "查", true),
        KeigoPattern("伝える", "伝え", "そのことを", "转告", true),
        KeigoPattern("貸す", "貸し", "傘を", "借给", true),
    ]

    static let humbleIndices: [Int] = patterns.indices.filter { patterns[$0].humbleOk }

    /// 某词在哪些（原词，是否尊敬语）里是正确答案
    static func roles(_ word: String) -> [(Int, Bool)] {
        entries.indices.flatMap { i -> [(Int, Bool)] in
            (entries[i].sonkei.contains(word) ? [(i, true)] : []) + (entries[i].kenjo.contains(word) ? [(i, false)] : [])
        }
    }

    static let theory = "尊敬语：抬高对方（主语是老师、客人、上司）。\n谦让语：压低自己或己方的动作，间接抬高对方（主语是“我/我们公司”）。\n" +
        "通用公式：尊敬 = お＋ます形去ます＋になる（汉语词用ご〜になる），或〜（ら）れる；\n" +
        "谦让 = お＋ます形去ます＋する／いたす（汉语词用ご〜する）。\n" +
        "注意：有特殊敬语的词优先用特殊词（見る→ご覧になる，不说お見になる）；「お〜になられる」是双重敬语，属于错误。"
}
