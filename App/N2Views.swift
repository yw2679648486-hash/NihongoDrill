import SwiftUI

/// N2 单词和语法：今天要复习的、今天要学的、整体进度
struct N2View: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        Page(title: "N2 单词和语法", large: true) {
            ForEach(N2Kind.allCases, id: \.self) { N2Panel(kind: $0) }
            VStack(spacing: 0) {
                RowItem(icon: "character.book.closed", title: "单词表", sub: "\(N2.words.count) 个，可按写法、读音、意思搜索") { nav.go(.n2List(.word)) }
                RowItem(icon: "list.bullet.rectangle", title: "语法表", sub: "\(N2.grammar.count) 条，含接续和例句") { nav.go(.n2List(.grammar)) }
                RowItem(icon: "slider.horizontal.3", title: "每天学多少", sub: "单词 \(store.n2.perDay(.word)) 个 · 语法 \(store.n2.perDay(.grammar)) 条") { nav.go(.n2Settings) }
                RowItem(icon: "brain", title: "记忆原理", sub: "复习时间怎么算，依据是什么") { nav.go(.memory) }
            }
        }
    }
}

private struct N2Panel: View {
    let kind: N2Kind
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let m = store.n2, due = m.dueCount(kind), queue = m.queue(kind).count, learned = m.learned(kind)
        let left = min(max(m.perDay(kind) - m.learnedToday(kind), 0), queue)
        let n = min(left > 0 ? min(left, kind.group) : kind.group, queue)
        Section(kind.label) {
            ProgressView(value: Double(learned), total: Double(max(learned + queue, 1))).tint(C.primary).accessibilityHidden(true)
            T("学过 \(learned) / \(learned + queue) · 记牢 \(m.solid(kind)) · 今天新学 \(m.learnedToday(kind)) / \(m.perDay(kind))", 13, .regular, C.sub)
            VStack(spacing: 10) {
                if due > 0 { PrimaryButton("复习到期的 \(min(due, N2Session.reviewMax)) \(kind.unit)\(kind.label)") { nav.go(.n2Session(kind, learning: false)) } }
                if n > 0 {
                    let text = left > 0 ? "学 \(n) \(kind.unit)新\(kind.label)" : "再多学 \(n) \(kind.unit)新\(kind.label)"
                    if due > 0 || left == 0 { SecondaryButton(text) { nav.go(.n2Session(kind, learning: true)) } }
                    else { PrimaryButton(text) { nav.go(.n2Session(kind, learning: true)) } }
                }
            }
            .padding(.top, 6)
            if due > store.n2.perDay(kind) * 5 { T("到期的比较多，先只复习、少学新的，会轻松一些。", 13, .regular, C.accent) }
            else if left == 0 && due == 0 && learned > 0 { T("今天的都完成了。", 13, .regular, C.good) }
        }
    }
}

struct N2SettingsView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let m = store.n2, known = N2.words.filter(\.known).count
        Page(title: "每天学多少") {
            ForEach(N2Kind.allCases, id: \.self) { k in
                Section("每天的新\(k.label)") {
                    Flow { ForEach(k.choices, id: \.self) { n in Chip(text: "\(n) \(k.unit)", on: m.perDay(k) == n) { m.setPerDay(k, n) } } }
                    let q = m.queue(k).count
                    T("还有 \(q) \(k.unit)没学，按这个速度约 \((q + m.perDay(k) - 1) / m.perDay(k)) 天学完。学得越多，之后每天要复习的也越多。", 13, .regular, C.sub).padding(.top, 4)
                }
            }
            if known > 0 {
                Section("已掌握的词") {
                    Toggle(isOn: Binding(get: { m.includeKnown }, set: { m.setIncludeKnown($0) })) { T("也学这 \(known) 个词", 15) }.tint(C.primary)
                    T("它们在你的 MOJi 记录里已标为掌握，默认不出。", 13, .regular, C.sub)
                }
            }
            T("新词的顺序：先学你错题本里考过的，再学真题里出现过的，最后是其余的。", 13, .regular, C.sub)
            T("单词例句来自 Tatoeba（tatoeba.org，CC BY 2.0 FR，译文转成了简体）、自编句子和真题原句。", 12, .regular, C.sub)
            if let v = VoicePack.shared { T("朗读音频 \(v.count) 条，由语音合成软件 VOICEVOX 生成。单词和变形 VOICEVOX:No.7，例句 VOICEVOX:玄野武宏。", 12, .regular, C.sub) }
        }
    }
}

final class N2Model: ObservableObject {
    enum Reply: Equatable { case none, unknown, option(Int) }
    let session: N2Session
    private let srs: Srs
    @Published var reply = Reply.none
    @Published private var tick = 0
    private var start = Date()

    init(_ s: N2Session, _ srs: Srs) { session = s; self.srs = srs }

    func answer(_ r: Reply) {
        guard reply == .none else { return }
        var i: Int?
        if case .option(let k) = r { i = k }
        guard let ok = session.answer(i, seconds: Date().timeIntervalSince(start)) else { return }
        srs.count(ok)
        reply = r
    }

    func next() { move { session.next() } }
    func claim() { move { session.claim() } }
    private func move(_ f: () -> Void) {
        f()
        start = Date()
        reply = .none
        tick += 1
    }
}

struct N2SessionView: View {
    let kind: N2Kind
    let learning: Bool
    @StateObject private var m: N2Model
    @EnvironmentObject var nav: Nav

    init(kind: N2Kind, learning: Bool, store: Store) {
        self.kind = kind; self.learning = learning
        _m = StateObject(wrappedValue: N2Model(N2Session(store.n2, kind, learning: learning), store.srs))
    }

    var body: some View {
        let s = m.session
        Group {
            if s.items.isEmpty {
                Page(title: kind.label) {
                    T(learning ? "没有新的\(kind.label)了。" : "现在没有到期的\(kind.label)。")
                    PrimaryButton("返回") { nav.back() }
                }
            } else if s.finished {
                N2Summary(session: s)
            } else {
                VStack(spacing: 0) {
                    ProgressView(value: Double(s.index), total: Double(s.tasks.count)).tint(C.primary).accessibilityHidden(true)
                    step(s)
                }
                .background(C.bg.ignoresSafeArea())
                .navigationTitle(learning ? "学新\(kind.label)" : "复习\(kind.label)")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    @ViewBuilder private func step(_ s: N2Session) -> some View {
        if case .teach(let i)? = s.current {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    T("第 \(s.index + 1) / \(s.items.count) \(kind.unit)，看完一起考", 13, .regular, C.sub)
                    N2InfoCard(item: i, teaching: true)
                }
                .frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity).padding(16)
            }
            .id(s.index)
            VStack(spacing: 10) {
                PrimaryButton(s.index + 1 < s.items.count ? "记一记，看下一\(kind.unit)" : "开始考") { m.next() }
                SecondaryButton("我认识，直接考") { m.claim() }
            }
            .frame(maxWidth: 640).padding(.horizontal, 16).padding(.vertical, 10)
        } else if case .ask(_, _, let retry)? = s.current, let q = s.question {
            ScrollViewReader { sv in
                ScrollView {
                    VStack(spacing: 12) {
                        N2QuestionCard(q: q, retry: retry, learning: learning, done: m.reply != .none)
                        ForEach(q.options.indices, id: \.self) { i in N2OptionCard(i: i, q: q, reply: m.reply) { m.answer(.option(i)) } }
                        if m.reply == .none {
                            TextButton("不认识，看答案", color: C.sub) { m.answer(.unknown) }
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                let ok = m.reply == .option(q.answer)
                                T(ok ? "✅ 答对了" : "❌ 没记住，过几题会再考", 16, .bold, ok ? C.good : C.bad).id("result")
                                N2InfoCard(item: q.item, teaching: false)
                            }
                        }
                    }
                    .frame(maxWidth: 640).frame(maxWidth: .infinity).padding(16)
                }
                // 停在选项和说明之间，还看得到自己选了什么
                .onChange(of: m.reply) { r in if r != .none { withAnimation { sv.scrollTo("result", anchor: UnitPoint(x: 0.5, y: 0.5)) } } }
            }
            .id(s.index)
            if m.reply != .none {
                PrimaryButton(s.index + 1 >= s.tasks.count ? "查看结果" : "下一题") { m.next() }
                    .frame(maxWidth: 640).padding(.horizontal, 16).padding(.vertical, 10)
            }
        }
    }
}

/// 【】里的部分标成橙色
private struct Sentence: View {
    let s: String
    var size: CGFloat = 19
    @ScaledMetric(relativeTo: .body) private var k: CGFloat = 1
    var body: some View {
        Text(Typeset.board(s.replacingOccurrences(of: "【", with: "«").replacingOccurrences(of: "】", with: "»"), size * k))
            .foregroundColor(C.text).lineSpacing(size * k * 0.28).fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(N2Grammar.plain(s).replacingOccurrences(of: "（　　）", with: "空格"))
    }
}

/// 一个单词或一条语法的完整说明。teaching＝第一次学：语法的第二个例句留着考，不给看
struct N2InfoCard: View {
    let item: N2Item
    let teaching: Bool

    var body: some View {
        Section {
            switch item {
            case .word(let w): word(w)
            case .grammar(let g): grammar(g)
            }
        }
    }

    @ViewBuilder private func word(_ w: N2Word) -> some View {
        T(w.w, 32, .bold, ja: true)
        if !w.kanji.isEmpty { T(w.kana, 20, .medium, C.primary, ja: true) }
        HStack(spacing: 6) {
            Tag(w.pos)
            if !w.accentMark.isEmpty { Tag("声调 \(w.accentMark)", C.sub) }
            if w.exam == 2 { Tag("考过", C.accent) }
        }
        T(w.zh, 18, .medium).padding(.top, 4)
        SpeakButton(text: w.kana.replacingOccurrences(of: "～", with: ""), key: w.id)
        if let e = w.ex, let z = w.exZh { example(e, z) }
    }

    @ViewBuilder private func grammar(_ g: N2Grammar) -> some View {
        T(g.title, 24, .bold, ja: true)
        T(g.zh, 18, .medium, C.primary)
        label("怎么接")
        ForEach(g.join.parts("／"), id: \.self) { T("· \($0)", 15) }
        example(g.ex1, g.ex1Zh)
        if !teaching { example(g.ex2, g.ex2Zh) }
        label("记住")
        T(g.tip, 15)
    }

    private func label(_ s: String) -> some View { T(s, 13, .bold, C.sub).padding(.top, 8) }

    @ViewBuilder private func example(_ s: String, _ zh: String) -> some View {
        Divide().padding(.vertical, 6)
        Sentence(s: s)
        T(zh, 14, .regular, C.sub)
        SpeakButton(text: N2Grammar.plain(s))
    }
}

private struct N2QuestionCard: View {
    let q: N2Question
    let retry: Bool
    let learning: Bool
    let done: Bool
    @State private var hint = false

    var body: some View {
        Section {
            HStack(spacing: 6) {
                Tag(q.form.rawValue, C.accent)
                if retry { Tag("再考一次", C.bad) }
            }
            T(q.stem, 15, .regular, C.sub).padding(.top, 4)
            if q.item.kind == .grammar && q.form != .point { Sentence(s: q.body, size: 21).padding(.top, 4) }
            else { T(q.body, q.body.count > 12 ? 21 : 30, .semibold, ja: q.form == .meaning || q.form == .reading || q.form == .sound).padding(.top, 4) }
            if let s = q.sub {
                // 填空：第一次学时给译文，复习时先自己想
                if q.form != .fill || learning || hint || done { T(s, 15, .regular, C.sub) }
                else { TextButton("看译文", icon: "lightbulb") { hint = true } }
            }
            if q.form == .sound { SpeakButton(text: q.body.replacingOccurrences(of: "～", with: ""), key: q.item.id) }
        }
    }
}

private struct N2OptionCard: View {
    let i: Int
    let q: N2Question
    let reply: N2Model.Reply
    let action: () -> Void

    var body: some View {
        let o = q.options[i], done = reply != .none
        let right = done && i == q.answer, wrong = reply == .option(i) && !right
        let color = right ? C.good : wrong ? C.bad : C.outline
        let ja = [N2Form.reading, .recall, .fill, .point].contains(q.form)
        Button(action: action) {
            HStack(spacing: 12) {
                T(["A", "B", "C", "D"][i], 16, .bold, right || wrong ? color : C.sub)
                VStack(alignment: .leading, spacing: 3) {
                    T(o.text, 18, ja: ja)
                    if done && !right, let n = o.note { T(n, 13, .regular, wrong ? C.bad : C.sub) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if right { Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundColor(C.good) }
                if wrong { Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundColor(C.bad) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, minHeight: 52)
            .background(right ? C.good.opacity(0.12) : wrong ? C.bad.opacity(0.12) : C.board, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color, lineWidth: right || wrong ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .allowsHitTesting(!done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([o.text, right ? "正确答案" : wrong ? "你选的，不对" : nil, done && !right ? o.note : nil].compactMap { $0 }.joined(separator: "，"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Store.testing ? (i == q.answer ? "right" : "wrong\(i)") : "")
    }
}

private func dueText(_ days: Int) -> String { days <= 0 ? "今天" : days == 1 ? "明天" : days < 60 ? "\(days) 天后" : "约 \(days / 30) 个月后" }

private struct N2Summary: View {
    let session: N2Session
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let k = session.kind, m = store.n2, rs = session.results
        let bad = rs.filter { $0.grade == .again }.count
        let left = m.leftToday(k), due = m.dueCount(k), more = min(left, k.group)
        Page(title: "本组结果") {
            Section(session.learning ? "学了 \(rs.count) \(k.unit)新\(k.label)" : "复习了 \(rs.count) \(k.unit)，记得 \(rs.count - bad) \(k.unit)") {
                ForEach(rs, id: \.item) { r in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            T(r.item.title, 17, .medium, ja: true)
                            T(r.item.zh, 13, .regular, C.sub)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        T(dueText((m.cards[r.item.id]?.due ?? 0) - m.today()) + "复习", 13, .regular, r.grade == .again ? C.bad : C.good)
                    }
                    .padding(.vertical, 5)
                    .accessibilityElement(children: .combine)
                }
            }
            VStack(spacing: 10) {
                if session.learning {
                    if left > 0 { PrimaryButton("继续学 \(more) \(k.unit)（今天还剩 \(left)）") { again(true) } }
                    else { T("今天的新\(k.label)学完了，到日子会提醒你复习。", 14, .regular, C.sub) }
                } else if due > 0 { PrimaryButton("继续复习，还有 \(due) \(k.unit)") { again(false) } }
                SecondaryButton("返回") { nav.back() }
            }
            .padding(.top, 4)
        }
    }

    private func again(_ learning: Bool) { nav.replace(.n2Session(k, learning: learning, key: UUID())) }
    private var k: N2Kind { session.kind }
}

struct N2ListView: View {
    let kind: N2Kind
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var text = ""
    @State private var filter = 0

    var body: some View {
        let m = store.n2, t = text.trimmed
        let list = N2.all(kind).filter { i in
            if filter == 1 && m.cards[i.id] == nil || filter == 2 && m.cards[i.id] != nil { return false }
            if t.isEmpty { return true }
            if case .word(let w) = i, w.kana.contains(t) { return true }
            return i.title.contains(t) || i.zh.contains(t)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Picker("范围", selection: $filter) { ForEach(0..<3, id: \.self) { Text(["全部", "学过", "没学"][$0]) } }
                    .pickerStyle(.segmented).padding(.bottom, 8)
                T("\(list.count) \(kind.unit)", 13, .regular, C.sub)
                ForEach(list, id: \.self) { i in
                    Button { nav.go(.n2Detail(i.id)) } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        T(i.title, 18, .medium, ja: true)
                                        if case .word(let w) = i, !w.kanji.isEmpty { T(w.kana, 14, .regular, C.primary, ja: true) }
                                    }
                                    T(i.zh, 14, .regular, C.sub)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                                if let c = m.cards[i.id] { T(c.solid ? "记牢" : dueText(c.due - m.today()), 12, .regular, c.solid ? C.good : C.sub) }
                            }
                            .padding(.vertical, 10)
                            Divide()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                }
            }
            .frame(maxWidth: 640).frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.bottom, 28)
        }
        .background(C.bg.ignoresSafeArea())
        .navigationTitle("N2 \(kind.label)表")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: kind == .word ? "写法、假名或中文" : "语法或中文")
    }
}

struct N2DetailView: View {
    let item: N2Item
    @EnvironmentObject var store: Store

    var body: some View {
        let m = store.n2
        Page(title: item.kind.label) {
            N2InfoCard(item: item, teaching: false)
            if let c = m.cards[item.id] {
                Section("记忆情况") {
                    KV(k: "下次复习", v: dueText(c.due - m.today()))
                    KV(k: "已经考过", v: "\(c.reps) 次，忘过 \(c.lapses) 次")
                    KV(k: "能记住多久", v: "约 \(max(1, Int(c.s.rounded()))) 天")
                    TextButton("当成没学过，重新学", icon: "arrow.counterclockwise", color: C.bad) { m.forget(item.id) }
                }
            } else {
                T("还没学。", 14, .regular, C.sub)
            }
        }
    }
}
