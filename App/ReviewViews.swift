import SwiftUI

private func relTime(_ ms: Int64) -> String {
    let d = (ms - nowMs()) / 60_000
    return d <= 0 ? "现在" : d < 60 ? "\(d)分钟后" : d < 1440 ? "\(d / 60)小时后" : "\(d / 1440)天后"
}

private func interval(_ min: Int) -> String { min < 60 ? "\(min)分钟" : min < 1440 ? "\(min / 60)小时" : "\(min / 1440)天" }

private func dateText(_ ms: Int64) -> String { Srs.key(Date(timeIntervalSince1970: Double(ms) / 1000)) }

enum ReviewTab: Int, CaseIterable { case due, wrong, star }

/// 错题本里的一条：基础题来自复习安排，N2 来自错题索引
struct WrongItem: Identifiable {
    let id: String
    let times: Int
    let done: Bool
    let card: Card?
    let miss: N2Miss?
    var topic: Topic { Session.topicOf(id) }
}

extension Store {
    /// done＝已掌握（基础）或已纠正（N2）
    func wrong(_ done: Bool) -> [WrongItem] {
        (done ? srs.mastered() : srs.active()).map { WrongItem(id: $0.id, times: $0.lapses, done: done, card: $0, miss: nil) }
            + rec.misses(fixed: done).map { WrongItem(id: $0.id, times: $0.miss.times, done: done, card: nil, miss: $0.miss) }
    }
}

struct ReviewView: View {
    @State private var tab: ReviewTab
    let pushed: Bool
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    init(tab: ReviewTab = .due, pushed: Bool = false) { _tab = State(initialValue: tab); self.pushed = pushed }

    var body: some View {
        let due = store.srs.due().count + N2Kind.allCases.reduce(0) { $0 + store.n2.dueCount($1) }
        RootPage(title: "复习", pushed: pushed) { TextButton("记忆原理", size: 15) { nav.go(.memory) } } content: {
            Picker("分类", selection: $tab) {
                Text("到期 \(due)").tag(ReviewTab.due)
                Text("错题 \(store.wrong(false).count)").tag(ReviewTab.wrong)
                Text("收藏 \(store.rec.stars.count)").tag(ReviewTab.star)
            }
            .pickerStyle(.segmented)
            switch tab {
            case .due: DueList()
            case .wrong: WrongList()
            case .star: StarList()
            }
        }
    }
}

/// 到期：三类分批复习
private struct DueList: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        let basic = store.srs.due().count, n = N2Kind.allCases.map { store.n2.dueCount($0) }
        let drafts = [store.drafts.n2(N2Session.slot(.word, false)) != nil, store.drafts.n2(N2Session.slot(.grammar, false)) != nil, store.drafts.quiz("review") != nil]
        if basic + n[0] + n[1] == 0 && !drafts.contains(true) {
            VStack(alignment: .leading, spacing: 10) {
                T("没有到期的内容", 17, .bold)
                T("学过的内容会在快要忘记的时候出现在这里。", 14, .regular, C.sub)
                PrimaryButton("去做专项练习") { nav.go(.bank) }
            }
            .card()
        } else {
            batch("N2 单词", .WORD, n[0], N2Session.reviewMax, drafts[0]) { nav.go(.n2Session(.word, learning: false)) }
            batch("N2 语法", .GRAMMAR, n[1], N2Session.reviewMax, drafts[1]) { nav.go(.n2Session(.grammar, learning: false)) }
            batch("基础错题", .VERB, basic, 40, drafts[2]) { nav.go(.quiz(.review(basic))) }
        }
        if !store.progress.helped.isEmpty {
            Rows { RowItem(icon: "lightbulb", .amber, title: "课堂回练", sub: "\(store.progress.helped.count) 个知识点看过提示，去独立做一次") { nav.go(.rehearse) } }
        }
    }

    @ViewBuilder private func batch(_ name: String, _ t: Topic, _ n: Int, _ max: Int, _ going: Bool, _ go: @escaping () -> Void) -> some View {
        let now = min(n, max)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Tile(mark: t.mark, tint: t.tint)
                VStack(alignment: .leading, spacing: 3) {
                    T(name, 16, .bold)
                    T(going ? "上次没做完，接着来" : n == 0 ? "没有到期" : n > max ? "到期 \(n) · 这批 \(now)，之后还剩 \(n - now)" : "到期 \(n)", 13, .regular, C.sub)
                }
                Spacer(minLength: 0)
            }
            if going { PrimaryButton("继续复习 \(name)", go) } else if n > 0 { PrimaryButton("复习 \(now) \(t == .GRAMMAR ? "条" : t == .WORD ? "个" : "道") \(name)", go) }
        }
        .card()
    }
}

/// 错题：按来源和题型筛选，可以重练
private struct WrongList: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var done = false
    @State private var topic: Topic?
    @State private var type: QType?
    @State private var open: WrongItem?

    var body: some View {
        let lists = [store.wrong(false), store.wrong(true)], cur = lists[done ? 1 : 0]
        let topics = [Topic.WORD, .GRAMMAR, .VERB, .ADJ, .PARTICLE, .KEIGO].filter { t in cur.contains { $0.topic == t } }
        let mine = cur.filter { topic == nil || $0.topic == topic }
        let types = (topic?.types ?? []).filter { t in mine.contains { Drill.typeOf($0.id) == t } }
        let list = mine.filter { type == nil || Drill.typeOf($0.id) == type }
        Picker("状态", selection: $done) {
            Text("全部 \(lists[0].count)").tag(false)
            Text("已掌握 \(lists[1].count)").tag(true)
        }
        .pickerStyle(.segmented)
        .onChange(of: done) { _ in topic = nil; type = nil }
        if topics.count > 1 {
            Flow {
                Chip(text: "全部来源", on: topic == nil) { topic = nil; type = nil }
                ForEach(topics, id: \.self) { t in Chip(text: t.short, on: topic == t) { topic = t; type = nil } }
            }
        }
        if types.count > 1 { Flow {
            Chip(text: "全部题型", on: type == nil) { type = nil }
            ForEach(types, id: \.self) { t in Chip(text: t.label, on: type == t) { type = t } }
        } }
        if list.isEmpty {
            T(done ? "基础题间隔超过 30 天仍答对、N2 题后来独立答对，会移到这里。" : "还没有错题，去做几题吧！", 15, .regular, C.sub).card()
        } else {
            PrimaryButton("重练这 \(min(list.count, 30)) 题") { nav.go(.quiz(.fixed(list.prefix(30).map(\.id), "错题重练"))) }
            LazyVStack(spacing: 8) { ForEach(list) { w in WrongRow(w: w) { open = w } } }
        }
        Color.clear.frame(height: 0).sheet(item: $open) { w in WrongDetail(w: w).presentationDetents([.medium, .large]) }
    }
}

private struct WrongRow: View {
    let w: WrongItem
    let action: () -> Void
    var body: some View {
        let q = QuestionFactory.build(w.id, KRandom(seed: 0))
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Tag(w.topic.short, w.topic.tint.fg)
                        if let q { Tag(q.type.label, C.sub) }
                    }
                    T(q.map { $0.item?.title ?? N2Grammar.plain($0.body) } ?? w.id, 17, ja: true)
                    if let q { T(q.item?.zh ?? q.stem, 12, .regular, C.sub) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    T("错 \(w.times) 次", 12, .regular, C.primary)
                    T(w.card.map { $0.mastered ? "已掌握" : relTime($0.due) } ?? (w.done ? "已纠正" : "待巩固"), 12)
                }
            }
            .card(12)
        }
        .buttonStyle(Press())
    }
}

private struct WrongDetail: View {
    let w: WrongItem
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let q = QuestionFactory.build(w.id, KRandom(seed: 0))
        NavigationStack {
            Page(title: "错题") {
                if let q {
                    QuestionBody(q: q)
                    if let l = w.card?.lastChoice ?? w.miss?.choice { T("上次选了：\(l)", 16, .regular, C.primary) } else if w.miss != nil { T("上次点了「不认识」", 16, .regular, C.primary) }
                    ExplainCard(q: q, chosen: -1, letters: false, link: false)
                }
                if let c = w.card { T("错 \(c.lapses) 次 · 已复习 \(c.reviews) 次 · 当前间隔 \(interval(c.intervalMin)) · 下次 \(c.mastered ? "—" : relTime(c.due))", 12, .regular, C.sub) }
                if let x = w.miss { T("错 \(x.times) 次 · 来自\(x.from.rawValue) · 最近 \(dateText(x.last))" + (x.fixed.map { " · \(dateText($0)) 纠正" } ?? ""), 12, .regular, C.sub) }
                HStack {
                    TextButton("移出错题本", icon: "trash") {
                        dismiss()
                        if w.card != nil { store.srs.remove(w.id) } else { store.rec.removeMiss(w.id) }
                    }
                    Spacer()
                    if let q { NoteButton(key: q.markKey); StarButton(key: q.markKey) }
                }
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { dismiss() } } }
        }
    }
}

/// 题目和正确答案，不能作答
struct QuestionBody: View {
    let q: Question
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            T(q.stem, 14, .regular, C.sub)
            if q.body.contains("【") || q.body.contains("（　　）") { Sentence(s: q.body, size: 22) } else { T(q.body, 24, .semibold, ja: ![.RECALL, .POINT].contains(q.type)) }
            if let s = q.bodySub { T(s, 14, .regular, C.sub) }
            T("正确答案：\(q.correct.text)", 16, .bold, C.good)
        }
        .card()
    }
}

/// 收藏的内容
private struct StarList: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        let keys = store.rec.stars
        if keys.isEmpty { T("还没有收藏。答题或看条目时点右上角的星标，就会出现在这里。", 15, .regular, C.sub).card() }
        else { MarkRows(keys: keys) }
        Rows { RowItem(icon: "square.and.pencil", .purple, title: "全部笔记", sub: "\(store.rec.notes.count) 条，取消收藏后笔记仍在") { nav.go(.notes) } }
    }
}

struct NotesView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Page(title: "笔记") {
            let keys = store.rec.notes
            if keys.isEmpty { T("还没有笔记。答题或看条目时点「记笔记」。", 15, .regular, C.sub).card() } else { MarkRows(keys: keys) }
        }
    }
}

struct MarkRows: View {
    let keys: [String]
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        LazyVStack(spacing: 8) {
            ForEach(keys, id: \.self) { k in
                // 词表换过、找不到的条目也显示，避免笔记看起来丢了
                let e = Entry.of(k), note = store.rec.note(k)
                Button { if e != nil { nav.go(.entry(k)) } } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Tag(e?.group.rawValue ?? "找不到原条目", C.sub)
                            T(e?.title ?? k.after(":"), 17, .medium, ja: true)
                            if let e { T(e.sub, 13, .regular, C.sub) }
                            if !note.isEmpty { T("笔记：\(note)", 14, .regular, C.gold) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(C.sub)
                    }
                    .card(12)
                }
                .buttonStyle(Press())
            }
        }
    }
}

struct MemoryView: View {
    private static let steps = [
        ("答错", "进错题本，当场隔几题重考"), ("第 1 次答对", "1 天后再考"), ("第 2 次答对", "3 天后再考"),
        ("之后每次答对", "间隔 × 容易度（约 2.5 倍）"), ("答得快（≤8 秒）", "容易度 +0.1，间隔更长"), ("犹豫（>20 秒）", "容易度下降，间隔缩短"),
        ("复习时又错", "回到 10 分钟，容易度 −0.2"), ("间隔满 30 天后仍答对", "已掌握，移出错题本"),
    ]
    private static let n2steps = [
        ("第一次学", "先看卡片，再用三种形式考"), ("答错", "隔几题再考，直到答对"), ("一次都没错", "约 2 天后复习"),
        ("错过一两次", "明天复习"), ("复习时记得", "间隔拉长，越熟越长"), ("想了很久才对", "间隔只拉长一点"), ("复习时忘了", "明天再来，难度上调"),
    ]
    private static let n2principles = [
        ("复习时间：FSRS-6", "Ye, Su & Cao (KDD 2022)；open-spaced-repetition 开源项目", "FSRS 是开源的记忆模型，这一系列研究最早用了墨墨背单词 2.2 亿条复习记录。它给每个词单独估计“难度”和“能记多久”，在回忆把握降到约 90% 时安排复习。\n→ 这里用的是官方公式和默认参数，还没有按你的个人记录调整。"),
        ("用考代替反复看", "Karpicke & Roediger (2008) Science", "已经想得起来的单词，继续考能记得更久，继续重看几乎没有帮助。\n→ 卡片只看一遍，之后都是考；不认识就点「不认识」，不要猜。"),
        ("隔多久复习", "Cepeda 等 (2008)", "要记得越久，两次复习就该隔得越开：一周后考，最好隔考期的 20–40%；一年后考，约 5–10%。\n→ 间隔从几天慢慢拉到几个月。"),
        ("避开相近的词", "Nakata & Suzuki (2019)", "意思相近的词放在一起学，更容易互相记混，不过最后的测验成绩没有显著差别。\n→ 同一组里不放相同汉字、相近意思的词，也不放同类语法。"),
        ("为什么一次只学几个", "Nakata & Webb (2016)", "间隔相同时，分成小组学和整批学的效果差别不大，重要的是间隔。\n→ 一组 5 个词或 3 条语法只是为了好坚持，不是越少记得越牢。"),
    ]
    private static let principles = [
        ("遗忘曲线", "Ebbinghaus (1885)", "不复习的话，学过的东西一天后就忘掉一大半；但每复习一次，遗忘就变慢一点。\n→ 错题不是“改完就算”，要在快忘的时候再考。"),
        ("间隔效应", "Cepeda 等 (2006) 元分析", "同样的练习量，分散在几天里做，比一次集中做完记得久得多。\n→ 错题会分散到 1 天、3 天、一周、两周…后再出现。"),
        ("扩展间隔提取", "Landauer & Bjork (1978)；Pimsleur (1967)", "每次成功回忆后，把下次间隔拉长，记忆会越来越稳。\n→ 间隔依次大约是：10 分钟 → 1 天 → 3 天 → 7 天 → 18 天 → 45 天。"),
        ("测试效应（提取练习）", "Roediger & Karpicke (2006)", "主动回忆（做题）比反复看笔记记得牢得多。\n→ 复习一律以做题形式出现，而且每次选项顺序重新打乱，防止靠位置记答案。"),
        ("即时反馈", "Butler & Roediger (2008)", "做题后马上看到正确答案和原因，能纠正错误记忆，测试效应更强。\n→ 每题作答后立即给出解析，并说明每个错误选项错在哪。"),
        ("连续再学习", "Rawson & Dunlosky (2011, 2013)", "答错后当场再练到答对，之后再隔天复习，效果最好。\n→ 本组里答错的题，隔几题后会换顺序再考一次，直到答对。"),
        ("交错练习", "Rohrer & Taylor (2007)", "把不同类型的题混在一起练，比一种题连着练更能学会“分辨该用哪个”。\n→ 复习题会均匀插在新题之间；变形、助词、敬语可以混合出题。"),
        ("难度自适应（SM-2）", "Wozniak (1990) SuperMemo；Leitner 盒子法 (1972)", "每道题有自己的“容易度”：答得又快又对，间隔拉得更长；犹豫（超过 20 秒）或答错，间隔变短。答错的题像 Leitner 盒子一样退回第一格。\n→ 屡错的“顽固题”会更频繁地出现。"),
    ]

    var body: some View {
        Page(title: "记忆原理") {
            Section("N2 单词和语法怎么安排") {
                ForEach(Self.n2steps.indices, id: \.self) { KV(k: Self.n2steps[$0].0, v: Self.n2steps[$0].1) }
            }
            ForEach(Self.n2principles.indices, id: \.self) { i in
                Section(Self.n2principles[i].0) {
                    T(Self.n2principles[i].1, 12, .regular, C.primary)
                    T(Self.n2principles[i].2, 14)
                }
            }
            Section("错题本是怎么安排复习的") {
                ForEach(Self.steps.indices, id: \.self) { KV(k: Self.steps[$0].0, v: Self.steps[$0].1) }
                T("间隔会加 ±10% 随机，避免同一天堆太多题。", 12, .regular, C.sub)
            }
            ForEach(Self.principles.indices, id: \.self) { i in
                Section(Self.principles[i].0) {
                    T(Self.principles[i].1, 12, .regular, C.primary)
                    T(Self.principles[i].2, 14)
                }
            }
            Section("使用建议") {
                T("· 每天先清空到期内容，再学新的。\n· 一次 15–20 题、每天几次，比一次做 100 题效果好。\n· 答错时一定看完解析里的“规则”和“口诀”，再继续。", 14)
            }
        }
    }
}

struct KV: View {
    let k: String
    let v: String
    var ja = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            T(k, 14, .regular, C.sub).frame(maxWidth: .infinity, alignment: .leading)
            T(v, 15, ja: ja).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
