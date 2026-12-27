import SwiftUI

/// 题库：六个专项，加上自由混练、单个助词和错题
struct BankView: View {
    var pushed = false
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var counts: [Topic: Int] = [:]
    @State private var drop: String?

    var body: some View {
        let drafts = store.drafts.all
        RootPage(title: "专项题库", pushed: pushed) { IconButton(icon: "magnifyingglass", label: "搜索", color: C.primary) { nav.go(.search) } } content: {
            if !drafts.isEmpty {
                Head("没做完的")
                VStack(spacing: 8) {
                    ForEach(drafts, id: \.id) { d in
                        HStack(spacing: 4) {
                            Button { nav.go(.quiz(d.spec)) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    T(d.spec.title, 16, .bold)
                                    T("做了 \(d.answered) / \(d.queue.count) 题 · 接着做", 13, .regular, C.sub)
                                }
                                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                            }
                            .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel("接着做，\(d.spec.title)，做了 \(d.answered) / \(d.queue.count) 题").accessibilityAddTraits(.isButton)
                            IconButton(icon: "trash", label: "放弃 \(d.spec.title)", color: C.sub) { drop = d.spec.slot }
                        }
                        .card(12)
                    }
                }
                Head("选一个方向")
            }
            Rows {
                ForEach([Topic.WORD, .GRAMMAR, .VERB, .ADJ, .PARTICLE, .KEIGO], id: \.self) { t in
                    RowItem(t, t.short, "\(t.types.map(\.label).joined(separator: "、"))\n\(line(t))") { nav.go(.drill(t)) }
                }
            }
            Rows {
                RowItem(icon: "shuffle", .purple, title: "自由练习", sub: "动词、形容词、助词、敬语混着练，可带上到期错题") { nav.go(.practice) }
                RowItem(icon: "link", .amber, title: "单个助词练习", sub: "选一个助词，只练它的用法") { nav.go(.particleList) }
                RowItem(icon: "xmark.circle", .red, title: "错题重练", sub: "\(store.wrong(false).count) 道待巩固") { nav.go(.review(.wrong)) }
                RowItem(icon: "book", .teal, title: "速查表", sub: "规则、单词表和语法表") { nav.go(.ref) }
            }
        }
        .task {
            // 第一次要逐题核对，放后台
            for t in [Topic.WORD, .GRAMMAR, .VERB, .ADJ, .PARTICLE, .KEIGO] where counts[t] == nil {
                counts[t] = await Task.detached(priority: .userInitiated) { Drill.all(t).count }.value
            }
        }
        .confirmationDialog("放弃这组没做完的题？已经计分的不受影响。", isPresented: Binding(get: { drop != nil }, set: { if !$0 { drop = nil } }), titleVisibility: .visible) {
            Button("放弃这一组", role: .destructive) { if let d = drop { store.drafts.dropQuiz(d); store.objectWillChange.send() } }
            Button("取消", role: .cancel) {}
        }
    }

    private func line(_ t: Topic) -> String {
        let n = counts[t].map { "\($0) 题 · " } ?? ""
        if t.n2 {
            let k = t == .WORD ? N2Kind.word : .grammar
            return n + "学过 \(store.n2.learned(k)) / \(N2.all(k).count) \(k.unit)"
        }
        let ls = Course.byTrack[Track(rawValue: t.rawValue)!]!
        return n + "学完 \(ls.filter { store.progress.done.contains($0.id) }.count) / \(ls.count) 课"
    }
}

/// 一个专项怎么练：题型、范围、题量、什么时候看解析
struct DrillView: View {
    let topic: Topic
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var types: Set<QType>
    @State private var learned: Bool
    @State private var count = 10
    @State private var feedback = Feedback.now
    @State private var pool: [String]?

    init(topic: Topic, store: Store) {
        self.topic = topic
        _types = State(initialValue: Set(topic.types))
        _learned = State(initialValue: DrillView.started(topic, store))
    }

    /// 这一类有没有学过的内容
    private static func started(_ t: Topic, _ s: Store) -> Bool { t.n2 ? s.n2.learned(t == .WORD ? .word : .grammar) > 0 : s.progress.scope().has(t) }

    private struct Want: Hashable { let types: Set<QType>, learned: Bool }

    var body: some View {
        Page(title: "\(topic.short)专项") {
            Section("题型（可多选）") {
                Flow { ForEach(topic.types, id: \.self) { t in
                    Chip(text: t.label, on: types.contains(t)) {
                        if !types.contains(t) { types.insert(t) } else if types.count > 1 { types.remove(t) }
                    }
                } }
            }
            Section("范围") {
                Flow {
                    Chip(text: "学过的", on: learned) { learned = true }
                    Chip(text: "全部", on: !learned) { learned = false }
                }
                if let n = pool?.count { T("符合条件的有 \(n) 题", 13, .regular, C.sub) }
            }
            Section("题量") { Flow { ForEach([10, 20, 30, 50], id: \.self) { n in Chip(text: "\(n) 题", on: count == n) { count = n } } } }
            Section("什么时候看解析") {
                Flow { ForEach(Feedback.allCases, id: \.self) { f in Chip(text: f.label, on: feedback == f) { feedback = f } } }
                T(feedback == .now ? "答错的题隔几题会再考一次。" : "可以跳过、标记和改答案，交卷后一起看解析。", 13, .regular, C.sub)
            }
            if topic.n2 { T("专项只记做题数和错题，不改变每天的新学量和复习时间。", 13, .regular, C.sub) }
            if let pool {
                if pool.isEmpty {
                    T(learned ? "还没有学过这类内容。先去学一点，或把范围改成「全部」。" : "没有可出的题目。", 15)
                    if learned {
                        PrimaryButton(topic.n2 ? "去学新\(topic.short)" : "去上\(topic.short)课") {
                            if topic.n2 { nav.go(.n2Session(topic == .WORD ? .word : .grammar, learning: true)) }
                            else {
                                store.progress.setTrack(Track(rawValue: topic.rawValue)!)
                                nav.go(.courses)
                            }
                        }
                    }
                } else {
                    if pool.count < count { T("只有 \(pool.count) 题符合条件，这组就出 \(pool.count) 题。", 14, .medium, C.gold) }
                    PrimaryButton("开始做 \(min(count, pool.count)) 题") { nav.go(.quiz(.drill(Draw(topic: topic, types: types, learned: learned, count: count), feedback, store))) }
                }
            } else { ProgressView().frame(maxWidth: .infinity).padding() }
        }
        .task(id: Want(types: types, learned: learned)) {
            let d = Draw(topic: topic, types: types, learned: learned, count: count), scope = store.progress.scope(), cards = Set(store.n2.cards.keys)
            let p = await Task.detached(priority: .userInitiated) { d.pool(scope, cards) }.value
            if !Task.isCancelled { pool = p }
        }
    }
}

extension QuizSpec {
    /// 按条件抽一组；题目和顺序在这里定下来
    static func drill(_ d: Draw, _ f: Feedback, _ store: Store) -> QuizSpec {
        var s = QuizSpec.fixed(Drill.pick(d.pool(store.progress.scope(), Set(store.n2.cards.keys)), d.count), "\(d.topic.short)专项", f)
        s.draw = d
        return s
    }
}

/// 自由练习：进入后再选题量、范围和模式
struct PracticeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var topics: Set<Topic> = [.VERB, .PARTICLE]
    @State private var count = 15
    @State private var mode = Mode.MIXED
    @State private var scope: Bool? // 空＝自动：学过课就只出学过的
    @State private var feedback = Feedback.now

    var body: some View {
        let done = store.progress.done.count
        let learned = scope ?? (done > 0)
        Page(title: "自由练习") {
            Section("练习内容（可多选）") {
                Flow { ForEach(Topic.allCases, id: \.self) { t in
                    Chip(text: t.label, on: topics.contains(t)) {
                        if !topics.contains(t) { topics.insert(t) } else if topics.count > 1 { topics.remove(t) }
                    }
                } }
            }
            Section("出题范围") {
                Flow {
                    Chip(text: "只出学过的（\(done) 课）", on: learned) { scope = true }
                    Chip(text: "全部内容", on: !learned) { scope = false }
                }
                T("范围只限制新题，到期的错题照常复习。", 13, .regular, C.sub)
            }
            Section("题量") { Flow { ForEach([10, 15, 20, 30], id: \.self) { n in Chip(text: "\(n) 题", on: count == n) { count = n } } } }
            Section("出题方式") { Flow { ForEach(Mode.allCases, id: \.self) { m in Chip(text: m.label, on: mode == m) { mode = m } } } }
            Section("什么时候看解析") { Flow { ForEach(Feedback.allCases, id: \.self) { f in Chip(text: f.label, on: feedback == f) { feedback = f } } } }
            PrimaryButton("开始") {
                nav.go(.quiz(QuizSpec(topics: Topic.allCases.filter(topics.contains), count: count, mode: mode, learnedOnly: learned, feedback: feedback, name: "自由练习")))
            }
            .padding(.top, 8)
        }
    }
}
