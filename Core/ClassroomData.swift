import Foundation

/// 5 节专门编排的样课。新的样课加在这里，并登记到 Classroom.curated。
extension Classroom {
    static let vClass: [LStep] = [
        LStep("v.class/why", .LEARN, "为什么先分类", lines: [
            "日语动词变形时，不同类别的规则不一样。",
            "所以任何变形的第一步都是：先判断它是几类动词。",
            "一类（五段）、二类（一段）、三类（する・来る）。",
        ], legacyCard: 0),
        LStep(
            "v.class/kaku", .OBSERVE, "看最后一个假名", sub: "点一下「書く」的词尾。", reading: "かく · 写",
            pieces: ["書", "く"],
            choices: [Choice("書", "「書」是汉字词干，判断类别只看最后一个假名。"), Choice("く")], answer: 1,
            hint: "先看最右边的假名。",
            explain: "词尾是「く」，不是「る」。词尾不是「る」的动词，一定是一类。", speak: "かく",
            alt: classQ { g1($0) && $0.kana.last! != "る" }, legacyCard: 3),
        LStep(
            "v.class/yomu", .TRY, "「読む」是几类？", sub: "读作 よむ，意思是“读”。", reading: "よむ · 读", body: "読む",
            choices: [Choice("一类"), Choice("二类", "二类动词的词尾一定是「る」，「読む」的词尾是「む」。"), Choice("三类", "三类只有「する」和「来る」。")],
            answer: 0, hint: "看词尾：是「る」吗？", explain: "词尾「む」不是「る」→ 一类。", speak: "よむ", alt: classQ { g1($0) && $0.kana.last! != "る" }),
        LStep(
            "v.class/suru", .LEARN, "三类：只有两个",
            examples: [Ex("する", zh: "做"), Ex("勉強する", "べんきょうする", "学习"), Ex("来る", "くる", "来")],
            lines: ["「する」和「来る」，以及「名词＋する」（勉強する、結婚する）。", "它们变形不规则，要整体背。"], legacyCard: 1),
        LStep(
            "v.class/benkyo", .TRY, "「勉強する」是几类？", reading: "べんきょうする · 学习", body: "勉強する",
            choices: [Choice("一类", "「名词＋する」都跟「する」一样，属于三类。"), Choice("二类", "词尾虽然是「る」，但「する」是三类。"), Choice("三类")],
            answer: 2, hint: "它是“名词＋する”。", explain: "「勉強」＋「する」→ 三类。", speak: "べんきょうする", alt: classQ(g3)),
        LStep(
            "v.class/taberu", .OBSERVE, "る结尾时，看「る」前面", sub: "点出「る」前面那个假名。", reading: "たべる · 吃",
            pieces: ["食", "べ", "る"],
            choices: [Choice("食", "「食」是汉字，要看「る」紧前面的假名。"), Choice("べ"), Choice("る", "「る」是词尾，要看它前面那一个。")], answer: 1,
            hint: "「る」左边紧挨着的那个。", explain: "「べ」在え段 → 通常是二类。", speak: "たべる",
            alt: classQ { $0.group == .G2 }, legacyCard: 2),
        LStep(
            "v.class/ie", .DEMO, "い段／え段＋る → 通常二类", reading: "食べる · 見る", body: "た«べ»る　«み»る",
            explain: "「る」前是い段或え段，通常是二类。也有少数例外，下一课会学。"),
        LStep(
            "v.class/tsukuru", .TRY, "「作る」呢？", reading: "つくる · 做", body: "作る",
            choices: [Choice("一类"), Choice("二类", "「る」前是「く」，在う段，不是い／え段。"), Choice("三类", "三类只有「する」「来る」。")],
            answer: 0, hint: "「る」前面是「く」，它在哪一段？", explain: "「る」前是あ／う／お段 → 一类。", speak: "つくる",
            alt: classQ { g1($0) && $0.kana.last! == "る" && !Verbs.isTrap($0) }),
        LStep(
            "v.class/okiru", .TRANSFER, "换个词：「起きる」", reading: "おきる · 起床", body: "起きる",
            choices: [Choice("一类", "「る」前是「き」，在い段，通常是二类。"), Choice("二类"), Choice("三类", "三类只有「する」「来る」。")],
            answer: 1, hint: "「る」前面是「き」。", explain: "「き」在い段 → 二类。", speak: "おきる",
            alt: classQ { !Verbs.isTrap($0) }),
        LStep("v.class/flow", .LEARN, "判断流程（背下来）", lines: [
            "① 是する／来る吗？→ 三类",
            "② 词尾不是る？→ 一类",
            "③ る前是あ／う／お段？→ 一类",
            "④ る前是い／え段？→ 通常是二类（少数例外，下一课学）",
        ], legacyCard: 4),
    ]

    private static let te3 = verbF(.TE) { TeGroups.of($0) == 3 }

    static let vTe3: [LStep] = [
        LStep(
            "v.TE3/nomu", .OBSERVE, "哪个假名要变？", sub: "点一下「飲む」的词尾。", reading: "のむ · 喝",
            pieces: ["飲", "む"],
            choices: [Choice("飲", "「飲」表示喝，先保留它。要换的是右边的假名。"), Choice("む")], answer: 1,
            hint: "先看最右边的假名。", explain: "「飲」保留，动的是最后的「む」。", speak: "のむ", alt: te3, legacyCard: 0),
        LStep(
            "v.TE3/demo", .DEMO, "把「む」换成「んで」", sub: "看橙色的部分，前面的「飲」不动。",
            reading: "のむ → のんで", body: "飲«む» → 飲«んで»", explain: "一类动词以「む」结尾时，て形用「んで」。", speak: "のんで"),
        LStep(
            "v.TE3/yomu", .TRY, "试着拼出「読む」的て形", sub: "读作 よむ，意思是“读”。", reading: "読む →", body: "読＿",
            choices: [Choice("って", "一类动词的「う・つ・る」才变「って」。这里的词尾是「む」。"), Choice("んで"), Choice("いて", "「く」结尾才变「いて」。这里是「む」。")],
            answer: 1, hint: "「読む」和「飲む」的最后一个假名一样。", explain: "読む → 読んで。两个词都以「む」结尾。", speak: "よんで", alt: te3),
        LStep(
            "v.TE3/friends", .EXPAND, "再认识两个同伴", sub: "看到这三个词尾，都用同一种变法。",
            reading: "一类动词", body: "«む・ぶ・ぬ» → んで", explain: "遊ぶ → 遊んで（玩）\n死ぬ → 死んで（死）\n「ぬ」结尾的动词只有「死ぬ」。", legacyCard: 1),
        LStep(
            "v.TE3/yobu", .SOLO, "请叫一下老师", sub: "把「呼ぶ」变成て形，接在ください前。", reading: "呼ぶ（よぶ）· 叫", body: "先生を呼＿ください。",
            choices: [Choice("んで"), Choice("んて", "注意浊点。这一组的最后一个假名是「で」。"), Choice("って", "「ぶ」和「む」是一组，想想刚才的「読んで」。")],
            answer: 0, hint: "「ぶ」和「む」是一组，结尾有浊点。", explain: "先生を呼んでください。「ぶ」换成「んで」，就能接「ください」。",
            speak: "せんせいをよんでください", alt: te3),
        LStep(
            "v.TE3/erabu", .TRANSFER, "换个没见过的词", sub: "「選ぶ」的て形怎么说？", reading: "えらぶ · 选择", body: "選＿",
            choices: [Choice("って", "「ぶ」和「む」同组，回想「呼んで」。"), Choice("いて", "「いて」是「く」结尾的变法。"), Choice("んで")],
            answer: 2, hint: "先找到「ぶ」，想想「呼ぶ」怎么变。", explain: "選ぶ → 選んで。你已经用同一个规则变了不同的词。", speak: "えらんで", alt: te3),
    ]

    private static let dePlace = particleF("de.place")
    private static let niPlace = particleF("ni.place")
    private static let deMeans = particleF("de.means")

    static let pDe1: [LStep] = [
        LStep("p.de.1/core", .LEARN, "「で」的核心", lines: [
            "格助词。", "动作发生的“舞台”，以及“用什么”“因为什么”“在什么范围”。",
        ], legacyCard: 0),
        LStep(
            "p.de.1/observe", .OBSERVE, "这句话在说什么？", sub: "先看句尾，暂时不用选助词。", reading: "我在图书馆学习。",
            body: "図書館で«勉強します»。",
            choices: [Choice("人在哪里", "句尾「勉強します」是“学习”这个动作，不只是说人在哪里。"), Choice("人在哪里做事")],
            answer: 1, hint: "「勉強します」是“学习”。", explain: "句尾是动作「勉強します」。", speak: "としょかんでべんきょうします", alt: dePlace),
        LStep(
            "p.de.1/demo", .DEMO, "在哪里做事，用「で」", sub: "把做事的地点放在「で」前面。", reading: "我在图书馆学习。",
            body: "図書館«で»勉強します。", explain: "「図書館」是地点，「勉強します」是动作。动作发生的场所用「で」。",
            speak: "としょかんでべんきょうします", legacyCard: 1),
        LStep(
            "p.de.1/try", .TRY, "孩子们在公园里玩", sub: "句尾是「遊んでいます」（在玩）。", reading: "公園（こうえん）· 公园",
            body: "公園＿子供たちが遊んでいます。",
            choices: [Choice("に", "「遊んでいます」是动作，不是单纯的“在”。动作的场所用「で」。"), Choice("で")],
            answer: 1, hint: "这里说的是孩子们在做什么。", explain: "公園で子供たちが遊んでいます。公园是玩的场所。",
            speak: "こうえんでこどもたちがあそんでいます", alt: dePlace),
        LStep(
            "p.de.1/compare", .COMPARE, "同一个地点，换成“在”", sub: "这次句尾是「います」，只说明人在哪里。", reading: "我在图书馆。",
            body: "図書館«に»います。", explain: "「います」表示存在。存在的地点用「に」——这是「に」那一课学过的用法。",
            speak: "としょかんにいます", requires: "p.ni.1"),
        LStep(
            "p.de.1/tree", .SOLO, "公园里有一棵树", sub: "地点没变，句尾变了。", reading: "木（き）· 树",
            body: "公園＿木があります。",
            choices: [Choice("に"), Choice("で", "「あります」表示存在，这里没有人在做动作。")],
            answer: 0, hint: "「あります」表示有某物。", explain: "公園に木があります。这里说树在哪里。",
            speak: "こうえんにきがあります", alt: niPlace, requires: "p.ni.1"),
        LStep(
            "p.de.1/read", .SOLO, "在公园看书", sub: "先看句尾，再选助词。", reading: "公園（こうえん）· 公园",
            body: "公園＿本を読みます。",
            choices: [Choice("に", "「読みます」是在做一件事，要标出动作发生的场所。"), Choice("で")],
            answer: 1, hint: "「読みます」表示读书这个动作。", explain: "公園で本を読みます。公园是读书的场所。",
            speak: "こうえんでほんをよみます", alt: dePlace),
        LStep(
            "p.de.1/means", .DEMO, "「で」还能表示“用什么”", reading: "我坐公交车去公司。",
            body: "バス«で»会社へ行きます。", explain: "交通工具、工具、语言等“用什么”也用「で」。",
            speak: "バスでかいしゃへいきます", legacyCard: 2),
        LStep(
            "p.de.1/hashi", .TRY, "用筷子吃饭", reading: "箸（はし）· 筷子", body: "箸＿ご飯を食べます。",
            choices: [Choice("を", "一句里已经有「ご飯を」，工具不能再用を。"), Choice("で"), Choice("に", "筷子是工具，不是到达点。")],
            answer: 1, hint: "筷子是吃饭用的工具。", explain: "箸でご飯を食べます。工具用「で」。", speak: "はしでごはんをたべます", alt: deMeans),
        LStep(
            "p.de.1/nihongo", .TRANSFER, "用日语写信", reading: "日本語（にほんご）· 日语", body: "日本語＿手紙を書きます。",
            choices: [Choice("で"), Choice("を", "「手紙を」已经是宾语了。"), Choice("が", "日语不是主语，是写信的手段。")],
            answer: 0, hint: "语言也是“用什么”。", explain: "日本語で手紙を書きます。语言也算手段，用「で」。",
            speak: "にほんごでてがみをかきます", alt: deMeans),
    ]

    private static let iNeg = adjF(.NEG) { $0.type == .I && !isIi($0) }
    private static let naNeg = adjF(.NEG) { $0.type == .NA }

    static let aNeg: [LStep] = [
        LStep(
            "a.NEG/observe", .OBSERVE, "先找词尾", sub: "点出「高い」的词尾。", reading: "たかい · 贵",
            pieces: ["高", "い"],
            choices: [Choice("高", "「高」是词干，要变的是后面的「い」。"), Choice("い")], answer: 1,
            hint: "い形容词的词尾是什么？", explain: "い形容词变形，都是先去掉词尾「い」。", speak: "たかい", alt: iNeg, legacyCard: 0),
        LStep(
            "a.NEG/demo", .DEMO, "去い＋くない", sub: "「高」不动，只换词尾。", reading: "たかい → たかくない",
            body: "高«い» → 高«くない»", explain: "高くない＝不贵。", speak: "たかくない", legacyCard: 1),
        LStep(
            "a.NEG/yasui", .TRY, "「安い」的否定", reading: "やすい · 便宜", body: "安＿",
            choices: [Choice("くない"), Choice("いない", "「いない」是动词「いる」的否定，形容词要去掉い再加くない。"), Choice("じゃない", "「じゃない」是な形容词的说法。")],
            answer: 0, hint: "和「高い」一样变。", explain: "安い → 安くない（不便宜）。", speak: "やすくない", alt: iNeg),
        LStep(
            "a.NEG/na", .DEMO, "な形容词：＋ではない", reading: "しずか → しずかではない",
            body: "静か → 静か«ではない»", explain: "な形容词直接加「ではない」，口语说「じゃない」：静かじゃない。",
            speak: "しずかではない", legacyCard: 2),
        LStep(
            "a.NEG/benri", .TRY, "「便利」的否定", reading: "べんり · 方便", body: "便利＿",
            choices: [Choice("ではない"), Choice("くない", "「くない」是い形容词的变法，「便利」是な形容词。")],
            answer: 0, hint: "「便利な道具」——它修饰名词时加な。", explain: "便利 → 便利ではない（不方便）。", speak: "べんりではない", alt: naNeg),
        LStep(
            "a.NEG/kirei", .TRY, "陷阱：「きれい」", sub: "它也以い结尾，但……", reading: "きれい · 漂亮", body: "きれい →＿",
            choices: [Choice("きれくない", "「きれい」是な形容词，最后的い不是词尾，不能去掉。"), Choice("きれいではない")],
            answer: 1, hint: "说“漂亮的花”时是「きれいな花」。", explain: "きれい是な形容词：きれいではない（不漂亮）。",
            speak: "きれいではない", alt: adjF(.NEG) { $0.kanji == "きれい" || $0.kanji == "嫌い" }),
        LStep(
            "a.NEG/ii", .TRY, "陷阱：「いい」", reading: "いい · 好", body: "いい →＿",
            choices: [Choice("いくない", "「いい」变形时要先变成「よい」。"), Choice("よくない")],
            answer: 1, hint: "「いい」变形时先换成「よい」。", explain: "いい → よくない（不好）。", speak: "よくない",
            alt: adjF(.NEG) { isIi($0) }, legacyCard: 3),
        LStep(
            "a.NEG/atarashii", .TRANSFER, "换个词：「新しい」", reading: "あたらしい · 新", body: "新しい →＿",
            choices: [Choice("新しくない"), Choice("新しいじゃない", "「じゃない」接在な形容词后，い形容词要去い加くない。"), Choice("新しではない", "去掉い以后要接「くない」，不是「ではない」。")],
            answer: 0, hint: "去掉「い」，加「くない」。", explain: "新しい → 新しくない（不新）。", speak: "あたらしくない", alt: iNeg),
    ]

    private static let k01234 = keigoEntry(0...4)

    static let kE1: [LStep] = [
        LStep("k.e1/three", .LEARN, "敬语分三种", lines: [
            "丁宁语：です・ます，对谁都礼貌。",
            "尊敬语：抬高对方的动作。",
            "谦让语：压低自己的动作，间接抬高对方。",
        ], legacyCard: 0),
        LStep(
            "k.e1/who1", .OBSERVE, "这个动作是谁做的？", sub: "先找动作的主体。", reading: "老师来。",
            body: "先生が«来ます»。",
            choices: [Choice("老师（对方）"), Choice("我", "「先生が」——做“来”这个动作的是老师。")],
            answer: 0, hint: "看「が」前面是谁。", explain: "主体是老师 → 用尊敬语抬高老师。", speak: "せんせいがきます", alt: k01234, legacyCard: 1),
        LStep(
            "k.e1/sonkei", .DEMO, "尊敬语：抬高老师", reading: "老师来。（尊敬）",
            body: "先生が«いらっしゃいます»。", explain: "「来る」的尊敬语是「いらっしゃる」。", speak: "せんせいがいらっしゃいます"),
        LStep(
            "k.e1/who2", .OBSERVE, "这次是谁去？", reading: "明天我去。", body: "明日、私が«行きます»。",
            choices: [Choice("老师", "「私が」——去的是我自己。"), Choice("我")],
            answer: 1, hint: "看「が」前面是谁。", explain: "主体是我 → 用谦让语压低自己。", speak: "あした、わたしがいきます", alt: k01234),
        LStep(
            "k.e1/kenjo", .DEMO, "谦让语：压低自己", reading: "明天我去。（谦让）",
            body: "明日、私が«参ります»。", explain: "「行く」的谦让语是「参る」，用在自己的动作上。", speak: "あした、わたしがまいります"),
        LStep(
            "k.e1/ossharu", .TRY, "老师说了", sub: "说话的是老师。", reading: "老师说了。", body: "先生が＿。",
            choices: [Choice("おっしゃいました"), Choice("申しました", "「申す」是谦让语，只用于自己的动作。")],
            answer: 0, hint: "动作的主体是老师。", explain: "先生がおっしゃいました。「言う」的尊敬语是「おっしゃる」。",
            speak: "せんせいがおっしゃいました", alt: k01234),
        LStep(
            "k.e1/mousu", .TRY, "自我介绍", sub: "同一个场合，这次说话的是我。", reading: "我叫田中。", body: "田中と＿。",
            choices: [Choice("申します"), Choice("おっしゃいます", "自己的动作不能用尊敬语。")],
            answer: 0, hint: "介绍自己的名字，是我在说。", explain: "田中と申します。自己说话用谦让语「申す」。",
            speak: "たなかともうします", alt: k01234),
        LStep(
            "k.e1/irassharu", .SOLO, "老师在研究室吗？", reading: "老师在研究室吗？", body: "先生は研究室に＿か。",
            choices: [Choice("いらっしゃいます"), Choice("おります", "「おる」是谦让语，用于自己。")],
            answer: 0, hint: "问的是老师在不在。", explain: "「いる」的尊敬语是「いらっしゃる」。",
            speak: "せんせいはけんきゅうしつにいらっしゃいますか", alt: k01234),
        LStep(
            "k.e1/haiken", .TRANSFER, "我看了老师的作品", reading: "我拜读了老师的作品。", body: "先生の作品を＿。",
            choices: [Choice("拝見しました"), Choice("ご覧になりました", "「ご覧になる」是尊敬语，主语是我时不能用。")],
            answer: 0, hint: "看的人是我。", explain: "「見る」的谦让语是「拝見する」。", speak: "せんせいのさくひんをはいけんしました", alt: k01234),
        LStep("k.e1/table", .LEARN, "这一课的五个词", lines: (0...4).map { i -> String in
            let e = Keigo.entries[i]
            return "「\(e.base)」：尊敬 \(e.sonkei.joined(separator: "・"))／谦让 \(e.kenjo.joined(separator: "・"))"
        }, legacyCard: 2),
    ]
}
