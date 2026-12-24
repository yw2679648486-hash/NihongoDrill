import SwiftUI

private func relTime(_ ms: Int64) -> String {
    let d = (ms - nowMs()) / 60_000
    return d <= 0 ? "现在" : d < 60 ? "\(d)分钟后" : d < 1440 ? "\(d / 60)小时后" : "\(d / 1440)天后"
}

private func interval(_ min: Int) -> String { min < 60 ? "\(min)分钟" : min < 1440 ? "\(min / 60)小时" : "\(min / 1440)天" }

struct WrongBookView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var tab: Int?
    @State private var open: Card?

    var body: some View {
        let lists = [store.srs.due(), store.srs.active(), store.srs.mastered()]
        let cur = tab ?? (lists[0].isEmpty ? 1 : 0)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                Picker("分类", selection: Binding(get: { cur }, set: { tab = $0 })) {
                    ForEach(0..<3, id: \.self) { Text("\(["到期", "全部", "已掌握"][$0]) \(lists[$0].count)") }
                }
                .pickerStyle(.segmented).padding(.bottom, 4)
                if cur == 0 {
                    if !lists[0].isEmpty {
                        let n = min(lists[0].count, 40)
                        PrimaryButton("开始复习这 \(n) 题") { nav.go(.quiz(QuizSpec(topics: Topic.allCases, count: n, mode: .REVIEW))) }
                    }
                    if !store.progress.helped.isEmpty {
                        RowItem(icon: "lightbulb", title: "课堂回练", sub: "\(store.progress.helped.count) 个知识点看过提示，去独立做一次", warm: true) { nav.go(.rehearse) }
                    }
                }
                if lists[cur].isEmpty {
                    T(["没有到期的错题。错题会在“快要忘记”的时候出现在这里。", "还没有错题，去做几题吧！", "间隔超过 30 天仍答对的题会出现在这里。"][cur], 15, .regular, C.sub)
                        .padding(.vertical, 20)
                }
                ForEach(lists[cur]) { c in CardRow(c: c) { open = c } }
            }
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
        }
        .background(C.bg.ignoresSafeArea())
        .navigationTitle("复习")
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("记忆原理") { nav.go(.memory) } } }
        .sheet(item: $open) { c in CardDetail(c: c).presentationDetents([.medium, .large]) }
    }
}

private struct CardRow: View {
    let c: Card
    let action: () -> Void
    var body: some View {
        let q = QuestionFactory.build(c.id, KRandom(seed: 0))
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Tag(Session.topicOf(c.id).label)
                        if let q { Tag(q.type.label, C.accent) }
                    }
                    T(q?.body ?? c.id, 17, ja: true)
                    if let q { T(q.stem, 12, .regular, C.sub) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 4) {
                    T("错 \(c.lapses) 次", 12, .regular, C.bad)
                    T(c.mastered ? "已掌握" : relTime(c.due), 12)
                }
            }
            .padding(12)
            .background(C.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(Press())
    }
}

private struct CardDetail: View {
    let c: Card
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let q = QuestionFactory.build(c.id, KRandom(seed: 0))
        NavigationStack {
            Page(title: "错题") {
                T(q?.body ?? c.id, 24, .semibold, ja: true)
                if let q {
                    T(q.stem, 14, .regular, C.sub)
                    T("正确答案：\(q.correct.text)", 16, .bold, C.good)
                    if let l = c.lastChoice { T("上次选了：\(l)", 16, .regular, C.bad) }
                    T("错 \(c.lapses) 次 · 已复习 \(c.reviews) 次 · 当前间隔 \(interval(c.intervalMin)) · 下次 \(c.mastered ? "—" : relTime(c.due))", 12, .regular, C.sub)
                    if let s = q.speak { SpeakButton(text: s) }
                    ForEach(q.explain.indices, id: \.self) { T(q.explain[$0], 15) }
                }
                TextButton("移出错题本", icon: "trash", color: C.bad) { dismiss(); store.srs.remove(c.id) }.padding(.top, 8)
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("关闭") { dismiss() } } }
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
                T("· 每天先清空“到期错题”，再做新题。\n· 一次 15–20 题、每天几次，比一次做 100 题效果好。\n· 答错时一定看完解析里的“规则”和“口诀”，再继续。", 14)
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
