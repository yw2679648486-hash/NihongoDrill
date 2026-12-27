import SwiftUI

/// 条目详情的共同部分：右上角收藏，下面是笔记和练同类
struct EntryPage<Content: View>: View {
    let key: String
    let title: String
    var like = true
    @ViewBuilder let content: () -> Content
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let note = store.rec.note(key)
        Page(title: title) {
            content()
            Section("笔记") {
                if !note.isEmpty { T(note, 16) } else { T("写下自己的记忆方法。", 14, .regular, C.sub) }
                NoteButton(key: key)
            }
            if like { PrimaryButton("练同类的题") {
                let ids = Drill.like(key)
                if !ids.isEmpty { nav.go(.quiz(.fixed(ids, "练同类"))) }
            } }
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { StarButton(key: key) } }
        .onDisappear { Tts.stop() }
    }
}

struct EntryView: View {
    let key: String
    @EnvironmentObject var nav: Nav
    var body: some View {
        let v = key.after(":")
        switch key.before(":") {
        case "n2": if let i = N2.item(v) { N2DetailView(item: i) } else { lost }
        case "v": if let w = Verbs.byKanji(v) { VerbDetailView(v: w) } else { lost }
        case "a": if let a = Adjectives.all.first(where: { $0.kanji == v }) { AdjDetailView(a: a) } else { lost }
        case "p": if let p = Particles.byId[v] { ParticleDetailView(p: p) } else { lost }
        case "s": if let i = Particles.itemById[v] { SentenceView(i: i) } else { lost }
        case "k": if let e = Keigo.entries.first(where: { $0.base == v }) { KeigoEntryView(e: e) } else { lost }
        case "l": if let s = Classroom.stepById(v) { StepEntryView(s: s) } else { lost }
        case "q": if let q = QuestionFactory.build(v, KRandom(seed: 0)) { EntryPage(key: key, title: "题目") { QuestionBody(q: q); ExplainCard(q: q, chosen: -1, letters: false) } } else { lost }
        default: lost
        }
    }
    private var lost: some View { Page(title: "条目") { T("找不到这一条，可能词表已经更换。") } }
}

struct N2DetailView: View {
    let item: N2Item
    @EnvironmentObject var store: Store

    var body: some View {
        let m = store.n2
        EntryPage(key: "n2:\(item.id)", title: item.kind.label) {
            N2InfoCard(item: item)
            if let c = m.cards[item.id] {
                Section("记忆情况") {
                    KV(k: "下次复习", v: dueText(c.due - m.today()))
                    KV(k: "已经考过", v: "\(c.reps) 次，忘过 \(c.lapses) 次")
                    KV(k: "能记住多久", v: "约 \(max(1, Int(c.s.rounded()))) 天")
                    TextButton("当成没学过，重新学", icon: "arrow.counterclockwise") { m.forget(item.id) }
                }
            } else {
                T("还没学。", 14, .regular, C.sub)
            }
        }
        .onAppear { Tts.auto(item.say) }
    }
}

private struct AdjDetailView: View {
    let a: Adj
    var body: some View {
        EntryPage(key: "a:\(a.kanji)", title: a.kanji) {
            Section {
                T(a.kanji, 34, .semibold, ja: true)
                T("\(a.kana) · \(a.zh)", 15)
                T(a.type.label, 16, .bold, C.primary)
                if let t = a.trap { T("⚠ \(t)", 14, .regular, C.gold) }
            }
            Section("全部变形") {
                ForEach(AForm.allCases, id: \.self) { f in
                    let c = Adjectives.conj(a, f)
                    HStack { KV(k: f.label, v: c.surface + (f == .ATTR ? "＋名词" : ""), ja: true); SpeakIcon(text: c.reading, key: c.clip, label: "朗读 \(c.surface)") }
                }
            }
        }
    }
}

private struct SentenceView: View {
    let i: PItem
    @EnvironmentObject var nav: Nav
    var body: some View {
        let u = Particles.usageMap[i.usageKey]!, p = Particles.byId[i.particleId]!
        EntryPage(key: "s:\(i.id)", title: "例句") {
            Section { ExampleLine(s: i.marked, zh: i.zh) }
            Section("「\(i.target)」在这里的用法") {
                T(u.label, 16, .bold, C.primary)
                T(u.explain, 15)
                if let e = i.explain { T(e, 15) }
            }
            Rows { RowItem(.PARTICLE, "「\(p.p)」的全部用法", p.core) { nav.go(.entry("p:\(p.id)")) } }
        }
    }
}

private struct KeigoEntryView: View {
    let e: KeigoEntry
    @EnvironmentObject var nav: Nav
    var body: some View {
        EntryPage(key: "k:\(e.base)", title: e.base) {
            Section {
                T(e.base, 30, .semibold, ja: true)
                T(e.zh, 15)
            }
            words("尊敬语（对方的动作）", e.sonkei)
            words("谦让语（自己的动作）", e.kenjo)
            Rows { RowItem(.KEIGO, "敬语总表", "全部特殊敬语动词和公式") { nav.go(.keigo) } }
        }
    }
    @ViewBuilder private func words(_ title: String, _ ws: [String]) -> some View {
        Section(title) {
            if ws.isEmpty { T("没有特殊说法，用公式。", 14, .regular, C.sub) }
            ForEach(ws, id: \.self) { w in HStack { T(w, 18, .medium, ja: true); Spacer(minLength: 0); SpeakIcon(text: w, label: "朗读 \(w)") } }
        }
    }
}

/// 搜到的课堂内容：不显示答案，去课堂里做
private struct StepEntryView: View {
    let s: LStep
    @EnvironmentObject var nav: Nav
    var body: some View {
        let l = Classroom.lessonOf(s.id)!
        EntryPage(key: "l:\(s.id)", title: "课堂内容", like: Classroom.altOf(s) != nil) {
            Section {
                T("\(l.track.label)第 \(l.number) 课 · \(l.title)", 13, .regular, C.sub)
                T(s.title, 20, .bold)
                if let b = s.body { Sentence(s: s.interactive ? b.replacingOccurrences(of: "«", with: "").replacingOccurrences(of: "»", with: "") : b, size: 22) }
                ForEach(s.lines.indices, id: \.self) { T(s.lines[$0], 15) }
                if !s.interactive { ForEach(s.examples.indices, id: \.self) { i in T(s.examples[i].ja, 18, .medium, ja: true) } }
            }
            SecondaryButton("在课堂里看这一步") { nav.go(.stepReview(s.id)) }
            SecondaryButton("打开这一课") { nav.go(.lesson(l.id)) }
        }
    }
}

// ———————————————— 搜索 ————————————————

struct SearchView: View {
    @EnvironmentObject var nav: Nav
    @State private var text = ""
    @State private var found: [Search.Found]?
    @State private var more: Set<String> = []

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if let found {
                    if found.isEmpty { T("没有找到「\(text.trimmed)」。可以换成假名、原形或中文再试。", 15, .regular, C.sub).card() }
                    ForEach(found) { f in
                        let open = more.contains(f.id)
                        Head("\(f.group.rawValue) \(f.total)")
                        Rows { ForEach(open ? f.hits : f.hits.take(4)) { h in
                            RowItem(tile: tile(h.entry), title: h.entry.title + (h.entry.reading.map { "　\($0)" } ?? ""), sub: h.match.map { "\(h.entry.sub)\n\($0)" } ?? h.entry.sub, ja: h.entry.group != .step) { nav.go(.entry(h.entry.key)) }
                        } }
                        if f.hits.count > 4 && !open { TextButton("再显示 \(f.hits.count - 4) 条", size: 15) { more.insert(f.id) } }
                        if open && f.total > f.hits.count { T("还有 \(f.total - f.hits.count) 条，多输入几个字会更准。", 13, .regular, C.sub) }
                    }
                } else {
                    T("可以搜写法、假名、中文意思、语法、例句，也可以直接搜变形后的样子，比如「書いて」。", 15, .regular, C.sub).card()
                }
            }
            .column().padding(.top, 8).padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(C.bg.ignoresSafeArea())
        .navigationTitle("搜索").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "日语、假名或中文")
        .autocorrectionDisabled().textInputAutocapitalization(.never)
        .task(id: text) {
            let q = text
            if Search.norm(q).isEmpty { found = nil; return }
            // 连续输入时等一下再搜
            try? await Task.sleep(nanoseconds: 180_000_000)
            if Task.isCancelled { return }
            let r = await Task.detached(priority: .userInitiated) { Search.find(q) }.value
            if !Task.isCancelled { found = r; more = [] }
        }
    }

    private func tile(_ e: Entry) -> Tile {
        switch e.group {
        case .word: return Tile(mark: "単", tint: .red)
        case .grammar: return Tile(mark: "文", tint: .purple)
        case .verb: return Tile(mark: "動", tint: .teal)
        case .adj: return Tile(mark: "い", tint: .pink)
        case .particle, .sentence: return Tile(mark: "に", tint: .amber)
        case .keigo: return Tile(mark: "敬", tint: .blue)
        case .step, .question: return Tile(mark: "graduationcap", icon: true, tint: .teal)
        }
    }
}
