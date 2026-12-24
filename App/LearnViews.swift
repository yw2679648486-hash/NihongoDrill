import SwiftUI

struct LearnView: View {
    @EnvironmentObject var nav: Nav
    var body: some View {
        Page(title: "速查", large: true) {
            VStack(spacing: 0) {
                RowItem(icon: "square.grid.2x2", title: "动词分类（最重要）", sub: "一类／二类／三类怎么判断，例外一类清单") { nav.go(.verbClass) }
                RowItem(icon: "arrow.triangle.branch", title: "动词各种变形规则", sub: "ます・ない・て・た・可能・意向・命令・ば・被动・使役，带口诀") { nav.go(.formRules) }
                RowItem(icon: "magnifyingglass", title: "动词查询", sub: "选任意动词，看全部变形和推导过程") { nav.go(.verbList) }
                RowItem(icon: "slider.horizontal.3", title: "形容词变形", sub: "い形／な形规则对照，陷阱词") { nav.go(.adjRules) }
                RowItem(icon: "person.2", title: "敬语", sub: "尊敬语／谦让语特殊动词表和公式") { nav.go(.keigo) }
                RowItem(icon: "link", title: "助词", sub: "\(Particles.all.count) 个助词、\(Particles.usageMap.count) 种用法、\(Particles.items.count) 个例句") { nav.go(.particleList) }
            }
        }
    }
}

struct VerbClassView: View {
    @EnvironmentObject var nav: Nav
    var body: some View {
        Page(title: "动词分类") {
            Section("判断流程（按顺序问自己）") {
                T("1. 是「する」「〜する」或「来る」吗？ → 三类", 15, .bold)
                T("2. 词尾不是「る」（く・ぐ・す・つ・ぬ・ぶ・む・う）？ → 一类", 15)
                T("例：書く・泳ぐ・話す・待つ・死ぬ・遊ぶ・読む・買う", 14, .regular, C.sub)
                T("3. 词尾是「る」，前一个假名在 あ・う・お 段？ → 一类", 15)
                T("例：ある（あ段）・作る（う段）・乗る（お段）", 14, .regular, C.sub)
                T("4. 词尾是「る」，前一个假名在 い・え 段？ → 大多是二类", 15, .bold)
                T("例：見る（み）・起きる（き）・食べる（べ）・寝る（ね）", 14, .regular, C.sub)
                T("⚠ 但有一批【例外一类】长得像二类，必须背！", 15)
            }
            Section("例外一类（像二类的一类动词）") {
                ForEach(Verbs.all.filter(Verbs.isTrap), id: \.kanji) { v in
                    Button { nav.go(.verbDetail(v.kanji)) } label: {
                        HStack {
                            T("\(v.kanji)（\(v.kana)）", 16, ja: true)
                            Spacer(minLength: 8)
                            T("\(v.zh) → \(Conjugator.conj(v, .NAI).surface)", 14)
                        }
                        .frame(minHeight: 40).contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                }
                T("💡 口诀：「入る帰る知る切る走る、要る減る喋る滑る限る、焦る蹴る握る散る」", 14, .regular, C.primary)
                T("区分技巧：变ない形看看——入らない（一类）／見ない（二类）。", 13)
            }
            Section("同音不同类（高频陷阱）") {
                ForEach([
                    "帰る（かえる・回去・一类）→ 帰らない／帰って", "変える（かえる・改变・二类）→ 変えない／変えて",
                    "切る（きる・切・一类）→ 切らない／切って", "着る（きる・穿・二类）→ 着ない／着て",
                    "要る（いる・需要・一类）→ 要らない／要って", "いる（居る・在・二类）→ いない／いて",
                ], id: \.self) { T($0, 15) }
            }
            Section("为什么分类这么重要") {
                T("几乎所有变形规则都按类别分开：一类改词尾的“段”，二类直接去「る」，三类整体记。类别判断错，后面全错。", 14)
            }
            PrimaryButton("去做动词变形题") { nav.go(.quiz(QuizSpec(topics: [.VERB], count: 15, mode: .NEW))) }
        }
    }
}

struct FormRulesView: View {
    private let samples = ["書く", "食べる", "する", "来る"].map(Course.v)
    private let onbin = ["書く", "泳ぐ", "話す", "待つ", "死ぬ", "遊ぶ", "読む", "買う", "帰る", "行く"].map(Course.v)

    var body: some View {
        Page(title: "动词变形规则") {
            T("每张卡片：作用 → 各类规则 → 例子 → 口诀。点例子可以朗读。", 13, .regular, C.sub)
            ForEach(Conjugator.quizForms, id: \.self) { f in
                Section(f.label) {
                    T("作用：\(f.usage)", 14)
                    Divide().padding(.vertical, 4)
                    ForEach(samples, id: \.kanji) { v in
                        let c = Conjugator.conj(v, f)
                        T(Conjugator.rule(v, f), 13, .regular, C.sub)
                        Button { Tts.speak(c.reading) } label: {
                            HStack(spacing: 8) {
                                T("\(v.kanji) → \(c.surface)（\(c.reading)）", 16, .medium, ja: true).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                Image(systemName: "speaker.wave.2").font(.system(size: 13)).foregroundColor(C.primary)
                            }
                            .frame(minHeight: 36).contentShape(Rectangle())
                        }
                        .buttonStyle(Press())
                    }
                    if f == .TE || f == .TA {
                        Divide().padding(.vertical, 4)
                        T("一类音便全例：", 14, .bold)
                        ForEach(onbin, id: \.kanji) { v in T("\(v.kanji) → \(Conjugator.conj(v, f).surface)", 15, ja: true) }
                    }
                    if let m = Conjugator.mnemonic(f) { T("💡 \(m)", 14, .regular, C.primary).padding(.top, 4) }
                }
            }
        }
    }
}

struct VerbListView: View {
    @EnvironmentObject var nav: Nav
    @State private var q = ""
    var body: some View {
        let k = q.trimmed
        let list = Verbs.all.filter { k.isEmpty || $0.kanji.contains(k) || $0.kana.contains(k) || $0.zh.contains(k) }
        Page(title: "动词查询") {
            if list.isEmpty { T("没有找到「\(k)」。", 15, .regular, C.sub) }
            ForEach(VGroup.allCases, id: \.self) { g in
                let sub = list.filter { $0.group == g }
                if !sub.isEmpty {
                    T(g.label, 16, .bold, C.primary).padding(.top, 6)
                    ForEach(sub, id: \.kanji) { v in
                        Button { nav.go(.verbDetail(v.kanji)) } label: {
                            HStack(spacing: 8) {
                                T(v.kanji, 18, ja: true).frame(maxWidth: .infinity, alignment: .leading)
                                T(v.kana, 14, ja: true).frame(maxWidth: .infinity, alignment: .leading)
                                HStack(spacing: 6) {
                                    T(v.zh, 14)
                                    if Verbs.isTrap(v) { Tag("例外", C.bad) }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .multilineTextAlignment(.leading)
                            .padding(12).frame(minHeight: 48)
                            .background(C.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(Press())
                    }
                }
            }
        }
        .searchable(text: $q, placement: .navigationBarDrawer(displayMode: .always), prompt: "汉字、假名或中文")
    }
}

struct VerbDetailView: View {
    let v: Verb
    @State private var open: VForm?
    var body: some View {
        Page(title: "\(v.kanji)（\(v.kana)）") {
            Section {
                T(v.kanji, 32, .semibold, ja: true)
                T("\(v.kana) · \(v.zh)", 15)
                T(v.group.label, 16, .bold, C.primary)
                T(Conjugator.classify(v), 14)
                if let p = v.pair { T("⚠ 易混：\(p)", 14, .regular, C.bad) }
                SpeakButton(text: v.kana)
            }
            T("点任意一行听读音、看推导过程", 13, .regular, C.sub)
            Section {
                ForEach(Conjugator.quizForms, id: \.self) { f in
                    if Conjugator.available(v, f) { row(f) } else { KV(k: f.label, v: "（状态动词，一般不用）") }
                    Divide()
                }
            }
        }
    }

    private func row(_ f: VForm) -> some View {
        let c = Conjugator.conj(v, f)
        return Button {
            open = open == f ? nil : f
            if open == f { Tts.speak(c.reading) }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    T(f.label, 14, .regular, C.sub).frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        T(c.surface, 17, ja: true)
                        if c.surface != c.reading { T(c.reading, 12, .regular, C.sub, ja: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if open == f { ForEach(Conjugator.steps(v, f), id: \.self) { T($0, 13) } }
            }
            .multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }
}

struct AdjRulesView: View {
    @EnvironmentObject var nav: Nav
    @State private var pick = "高い"

    var body: some View {
        let i = Course.a("高い"), n = Course.a("静か"), ii = Course.a("いい"), p = Course.a(pick)
        Page(title: "形容词变形") {
            Section("先分清：い形 还是 な形") {
                T("い形：词尾是「い」且「い」是活用词尾：高い・おいしい", 15)
                T("な形：修饰名词要加「な」：静かな部屋・便利な店", 15)
                T("⚠ 陷阱：きれい・嫌い 以い结尾，却是な形容词！", 15, .bold)
                T("⚠ いい 的变形全用「よい」：よくない・よかった・よさそう", 15)
            }
            Section("规则对照") {
                ForEach(AForm.allCases, id: \.self) { f in
                    T(f.label, 14, .bold).padding(.top, 6)
                    T("い：\(Adjectives.rule(i, f).cut(prefix: "い形："))　高い→\(Adjectives.conj(i, f).surface)　いい→\(Adjectives.conj(ii, f).surface)", 14)
                    T("な：\(Adjectives.rule(n, f).cut(prefix: "な形："))　静か→\(Adjectives.conj(n, f).surface)", 14)
                }
            }
            Section("查某个形容词") {
                Flow { ForEach(Adjectives.all, id: \.kanji) { a in Chip(text: a.kanji, on: pick == a.kanji, ja: true) { pick = a.kanji } } }
                T("\(p.kanji)（\(p.kana)）· \(p.zh) · \(p.type.label)", 16, .bold).padding(.top, 8)
                if let t = p.trap { T("⚠ \(t)", 13, .regular, C.bad) }
                ForEach(AForm.allCases, id: \.self) { f in KV(k: f.label, v: Adjectives.conj(p, f).surface + (f == .ATTR ? "＋名词" : ""), ja: true) }
            }
            PrimaryButton("去做形容词题") { nav.go(.quiz(QuizSpec(topics: [.ADJ], count: 15, mode: .NEW))) }
        }
    }
}

struct KeigoView: View {
    @EnvironmentObject var nav: Nav
    var body: some View {
        Page(title: "敬语") {
            Section("核心思路") { ForEach(Keigo.theory.parts("\n"), id: \.self) { T($0, 14) } }
            Section("特殊敬语动词表") {
                line { T("原词", 14, .bold) } _: { T("尊敬语（对方）", 14, .bold) } _: { T("谦让语（自己）", 14, .bold) }
                ForEach(Keigo.entries, id: \.base) { e in
                    Divide()
                    line {
                        VStack(alignment: .leading, spacing: 2) { T(e.base, 15, ja: true); T(e.zh, 12, .regular, C.sub) }
                    } _: { T(e.sonkei.joined(separator: "\n").nonEmpty ?? "—", 14, ja: true) } _: { T(e.kenjo.joined(separator: "\n").nonEmpty ?? "—", 14, ja: true) }
                }
            }
            Section("记忆口诀") {
                ForEach([
                    "「伺う」一个顶三个：行く・聞く・訪ねる 的谦让", "「いらっしゃる」一个顶三个：行く・来る・いる 的尊敬",
                    "「いただく」：食べる・飲む・もらう 的谦让", "「拝」字开头都是谦让：拝見する・拝借する・拝聴する",
                ], id: \.self) { T($0, 14) }
            }
            PrimaryButton("去做敬语题") { nav.go(.quiz(QuizSpec(topics: [.KEIGO], count: 15, mode: .NEW))) }
        }
    }

    private func line(@ViewBuilder _ a: () -> some View, @ViewBuilder _ b: () -> some View, @ViewBuilder _ c: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 8) {
            a().frame(width: 76, alignment: .leading)
            b().frame(maxWidth: .infinity, alignment: .leading)
            c().frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
    }
}

struct ParticleListView: View {
    @EnvironmentObject var nav: Nav
    var body: some View {
        Page(title: "助词") {
            ForEach(Particles.all, id: \.id) { p in
                Button { nav.go(.particleDetail(p.id)) } label: {
                    HStack(spacing: 12) {
                        T(p.p, 24, .bold, C.primary, ja: true).frame(width: 84, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            T(p.core, 14)
                            T("\(p.kind) · \(p.usages.count) 种用法", 12, .regular, C.sub)
                        }
                        Spacer(minLength: 0)
                    }
                    .multilineTextAlignment(.leading).padding(14)
                    .background(C.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(Press())
            }
            T("题库共 \(Particles.items.count) 句。部分例句改编自 Tatoeba（tatoeba.org），CC BY 2.0 FR。", 12, .regular, C.sub).padding(.top, 6)
        }
    }
}

struct ParticleDetailView: View {
    let p: Particle
    @EnvironmentObject var nav: Nav
    var body: some View {
        Page(title: "「\(p.p)」") {
            Section {
                T(p.p, 40, .bold, C.primary, ja: true)
                T(p.kind, 13, .regular, C.sub)
                T("核心：\(p.core)", 16, .bold)
                if !p.tip.isEmpty { T("💡 \(p.tip)", 14, .regular, C.primary) }
            }
            ForEach(p.usages.indices, id: \.self) { i in
                let u = p.usages[i]
                Section("用法\(i + 1)：\(u.label)") {
                    T(u.explain, 14)
                    ForEach(Particles.itemsFor(u.key), id: \.id) { it in
                        Button { Tts.speak(it.plain) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                T(it.marked, 16, ja: true)
                                T(it.zh, 13, .regular, C.sub)
                            }
                            .multilineTextAlignment(.leading).padding(.vertical, 5)
                            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(Press()).accessibilityHint("朗读")
                    }
                }
            }
            if !p.compare.isEmpty { Section("易混辨析") { ForEach(p.compare, id: \.self) { T("⚖ \($0)", 14) } } }
            PrimaryButton("专项练习「\(p.p)」") { nav.go(.quiz(QuizSpec(topics: [.PARTICLE], count: 10, mode: .MIXED, only: p.id))) }
        }
    }
}
