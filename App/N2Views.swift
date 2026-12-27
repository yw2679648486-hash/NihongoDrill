import SwiftUI

final class N2Model: ObservableObject {
    let session: N2Session
    private let store: Store
    private var clock: Clock
    private var closed = false

    init(_ kind: N2Kind, _ learning: Bool, _ store: Store) {
        self.store = store
        let slot = N2Session.slot(kind, learning)
        if let d = store.drafts.n2(slot), let s = N2Session(d, store.n2, store.rec) {
            session = s
            clock = Clock(s.answered ? 0 : d.seconds)
        } else {
            store.drafts.dropN2(slot)
            session = N2Session(store.n2, kind, learning: learning, rec: store.rec)
            clock = Clock()
        }
        session.counted = { store.srs.count($0) }
    }

    private var slot: String { N2Session.slot(session.kind, session.learning) }
    var dirty: Bool { !session.finished && (session.index > 0 || session.answered || session.shown) }

    private func save() {
        objectWillChange.send()
        if closed { return }
        if session.finished { closed = true; store.drafts.dropN2(slot) }
        else if dirty { store.drafts.put(session.saved(seconds: clock.seconds)) }
    }

    /// 空＝点了「不认识」
    func answer(_ i: Int?) {
        guard session.answer(i, seconds: clock.seconds) != nil else { return }
        if let q = session.question { Tts.auto(Question(q).sound) }
        save()
    }

    func show() {
        session.show()
        if case .teach(let i)? = session.current { Tts.auto(i.say) }
        save()
    }
    func hint() { session.hint(); save() }
    func next() { move { session.next() } }
    func claim() { move { session.claim() } }
    private func move(_ f: () -> Void) {
        Tts.stop()
        f()
        clock = Clock()
        save()
    }
    func active(_ on: Bool) { if on { clock.resume() } else { clock.pause(); save() } }
    func leave() { Tts.stop(); clock.pause(); save(); store.objectWillChange.send() }
    func enter() { clock.resume() }
    func drop() { closed = true; store.drafts.dropN2(slot) }
}

/// 学新的：先回想，再揭开意思，最后换着形式考；复习：每个考一次
struct N2SessionView: View {
    let kind: N2Kind
    let learning: Bool
    @StateObject private var m: N2Model
    @EnvironmentObject var nav: Nav
    @Environment(\.scenePhase) private var phase

    init(kind: N2Kind, learning: Bool, store: Store) {
        self.kind = kind; self.learning = learning
        _m = StateObject(wrappedValue: N2Model(kind, learning, store))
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
                    Bar(value: Double(s.index) / Double(s.tasks.count)).column()
                    step(s)
                }
                .modifier(SessionFrame(title: learning ? "学新\(kind.label)" : "复习\(kind.label)", star: item(s).map { "n2:\($0.id)" }, dirty: m.dirty, onDrop: m.drop))
            }
        }
        .onChange(of: phase) { p in m.active(p == .active) }
        .onAppear { m.enter() }
        .onDisappear { m.leave() }
    }

    private func item(_ s: N2Session) -> N2Item? {
        switch s.current {
        case .teach(let i)?, .ask(let i, _, _)?: return i
        case nil: return nil
        }
    }

    @ViewBuilder private func step(_ s: N2Session) -> some View {
        if case .teach(let i)? = s.current { teach(s, i) }
        else if case .ask(let i, _, let retry)? = s.current, let q = s.question.map(Question.init) { ask(s, q, i, retry) }
    }

    /// 先只给词形和读音（语法给例句），想过以后再揭开
    private func teach(_ s: N2Session, _ i: N2Item) -> some View {
        // 先取出来：滚动区里只引用 s 的话，s 是同一个对象，界面不会跟着刷新
        let shown = s.shown
        return VStack(spacing: 0) {
            HStack {
                T("新学 · 第 \(s.index + 1) / \(s.items.count) \(kind.unit)，看完一起考", 13, .regular, C.sub)
                Spacer(minLength: 0)
                NoteButton(key: "n2:\(i.id)")
            }
            .column().frame(minHeight: 44)
            ScrollViewReader { sv in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        TeachFront(item: i)
                        if shown { TeachBack(item: i).id("back") }
                    }
                    .column().padding(.bottom, 16)
                }
                .onChange(of: shown) { o in if o { withAnimation { sv.scrollTo("back", anchor: .bottom) } } }
            }
            .id(s.index)
            VStack(spacing: 4) {
                if shown { PrimaryButton(s.index + 1 < s.items.count ? "记一记，看下一\(kind.unit)" : "开始考") { m.next() } }
                else {
                    PrimaryButton(kind == .word ? "查看释义与例句" : "查看意思和接法") { m.show() }
                    TextButton("我认识，直接考") { m.claim() }
                }
            }
            .column().padding(.vertical, 10)
        }
    }

    private func ask(_ s: N2Session, _ q: Question, _ i: N2Item, _ retry: Bool) -> some View {
        let open = s.answered, hinted = s.hinted, chosen = s.chosen
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                T("\(s.index + 1) / \(s.tasks.count)", 13, .medium, C.sub).accessibilityLabel("第 \(s.index + 1) 步，共 \(s.tasks.count) 步")
                Tag(q.type.label, C.sub)
                if retry { Tag("再考一次") }
                Spacer(minLength: 0)
                if open { NoteButton(key: "n2:\(i.id)") }
            }
            .column().frame(minHeight: 44)
            ScrollViewReader { sv in
                ScrollView {
                    VStack(spacing: 10) {
                        AskCard(q: q, open: open, hinted: hinted, givesSub: q.type != .FILL || learning) { m.hint() }.padding(.bottom, 4)
                        ForEach(q.options.indices, id: \.self) { k in OptionCard(i: k, q: q, chosen: chosen, open: open) { m.answer(k) } }
                        if open { ExplainCard(q: q, chosen: chosen, foot: chosen == q.answer ? nil : "没记住也没关系，过几题会再考。") }
                        else { TextButton("不认识，看答案", color: C.sub) { m.answer(nil) } }
                    }
                    .column().padding(.bottom, 16)
                }
                // 停在选项和说明之间，还看得到自己选了什么
                .onChange(of: open) { o in if o { withAnimation { sv.scrollTo("result", anchor: UnitPoint(x: 0.5, y: 0.75)) } } }
            }
            .id(s.index)
            if open { PrimaryButton(s.index + 1 >= s.tasks.count ? "查看结果" : "下一题") { m.next() }.column().padding(.vertical, 10) }
        }
    }
}

/// 学习卡正面：不给意思，先自己想
private struct TeachFront: View {
    let item: N2Item
    var body: some View {
        VStack(spacing: 12) {
            switch item {
            case .word(let w):
                T("先想想它的意思", 14, .regular, C.sub)
                T(w.w, w.w.count > 6 ? 28 : 36, .bold, ja: true).multilineTextAlignment(.center)
                if !w.kanji.isEmpty { T(w.kana, 20, .regular, ja: true) }
                TextButton("听发音", icon: "speaker.wave.2") { Tts.speak(item.say.text, key: item.say.key) }
            case .grammar(let g):
                T("先看句子，猜猜红色部分的意思", 14, .regular, C.sub)
                Sentence(s: g.ex1, size: 24).multilineTextAlignment(.center)
                TextButton("听例句", icon: "speaker.wave.2") { Tts.speak(item.say.text, key: item.say.key) }
            }
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 14).padding(.vertical, 28)
        .background(C.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 揭开后：意思和一条例句，其余点开看。语法的第二个例句留着考，不给看
private struct TeachBack: View {
    let item: N2Item
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch item {
            case .word(let w):
                Tag("词汇")
                T(w.zh, 19, .bold)
                if let e = w.ex, let z = w.exZh { ExampleLine(s: e, zh: z) }
                Fold("词性和声调") { WordFacts(w: w) }
            case .grammar(let g):
                T(g.title, 22, .bold, ja: true)
                T(g.zh, 18, .bold, C.primary)
                T(g.ex1Zh, 15, .regular, C.sub)
                T("怎么接", 13, .bold, C.sub).padding(.top, 4)
                ForEach(g.join.parts("／"), id: \.self) { T("· \($0)", 15) }
                Fold("用法与辨析") { T(g.tip, 15) }
            }
        }
        .card()
    }
}

/// 一个单词或一条语法的完整说明
struct N2InfoCard: View {
    let item: N2Item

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
            if w.exam == 2 { Tag("考过", C.gold) }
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
        example(g.ex2, g.ex2Zh)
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

func dueText(_ days: Int) -> String { days <= 0 ? "今天" : days == 1 ? "明天" : days < 60 ? "\(days) 天后" : "约 \(days / 30) 个月后" }

private struct N2Summary: View {
    let session: N2Session
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let k = session.kind, m = store.n2, rs = session.results
        let bad = rs.filter { $0.grade == .again }.count
        let left = m.leftToday(k), due = m.dueCount(k), more = min(left, k.group)
        Page(title: "本组结果") {
            Score(ok: session.firstOk, all: session.firstAll, blank: 0, retries: session.retries).card()
            Section(session.learning ? "学了 \(rs.count) \(k.unit)新\(k.label)" : "复习了 \(rs.count) \(k.unit)，记得 \(rs.count - bad) \(k.unit)") {
                ForEach(rs, id: \.item) { r in
                    Button { nav.go(.entry("n2:\(r.item.id)")) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                T(r.item.title, 17, .medium, ja: true)
                                T(r.item.zh, 13, .regular, C.sub)
                            }
                            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                            T(dueText((m.cards[r.item.id]?.due ?? 0) - m.today()) + "复习", 13, .regular, r.grade == .again ? C.primary : C.good)
                        }
                        .padding(.vertical, 5).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(Press()).accessibilityElement(children: .combine)
                }
            }
            VStack(spacing: 10) {
                if session.learning {
                    if left > 0 { PrimaryButton("继续学 \(more) \(k.unit)（今天还剩 \(left)）") { again(true) } }
                    else { T("今天的新\(k.label)学完了，到日子会提醒你复习。", 14, .regular, C.good) }
                } else if due > 0 { PrimaryButton("继续复习，还有 \(due) \(k.unit)") { again(false) } }
                Adaptive {
                    if session.firstOk < session.firstAll { SecondaryButton("去错题本") { nav.replace(.review(.wrong)) } }
                    SecondaryButton("返回") { nav.back() }
                }
            }
            .padding(.top, 4)
        }
    }

    private func again(_ learning: Bool) { nav.replace(.n2Session(session.kind, learning: learning, key: UUID())) }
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
                    Button { nav.go(.entry("n2:\(i.id)")) } label: {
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
            .frame(maxWidth: 640).frame(maxWidth: .infinity).padding(.horizontal, 17).padding(.bottom, 28)
        }
        .background(C.bg.ignoresSafeArea())
        .navigationTitle("N2 \(kind.label)表")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: kind == .word ? "写法、假名或中文" : "语法或中文")
    }
}
