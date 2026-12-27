import SwiftUI

extension N2Kind {
    var topic: Topic { self == .word ? .WORD : .GRAMMAR }
    var book: String { self == .word ? "N2 核心词汇" : "N2 重点语法" }
}

/// 学习：今天学什么、复习什么、接着上哪课
struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @AppStorage("book") private var book = N2Kind.word

    var body: some View {
        let p = store.progress
        let resume = p.resume(p.lastTrack)
        let lesson = resume?.lesson ?? p.nextIn(p.lastTrack) ?? Track.allCases.lazy.compactMap { p.nextIn($0) }.first
        RootPage(title: "今日学习", pushed: false) { Pill("调整计划") { nav.go(.plan) } } content: {
            SearchEntry()
            BookCard(kind: book, more: "换书") { nav.go(.shelf) }
            DueCard()
            Adaptive(gap: 4) {
                shortcut("doc.text", .red, "专项刷题", .bank)
                shortcut("xmark.circle", .purple, "错题本", .review(.wrong))
                shortcut("star", .teal, "我的收藏", .review(.star))
                shortcut("book", .amber, "速查表", .ref)
            }
            Head("继续上课", more: "全部课程") { nav.go(.courses) }
            if let l = lesson { LessonRow(l: l, at: resume?.step) }
            else { T("全部课程都学完了。可以去复习，或在课程里重温任意一课。", 15, .regular, C.sub).card() }
            T("已完成 \(p.done.count) / \(Course.all.count) 课", 13, .regular, C.sub)
            if !p.helped.isEmpty {
                Rows { RowItem(icon: "lightbulb", .amber, title: "课堂回练", sub: "\(p.helped.count) 个知识点看过提示，独立答对后移出") { nav.go(.rehearse) } }
            }
        }
    }

    private func shortcut(_ icon: String, _ tint: Tint, _ text: String, _ to: Screen) -> some View {
        Button { nav.go(to) } label: {
            VStack(spacing: 6) { Tile(mark: icon, icon: true, tint: tint); T(text, 13).multilineTextAlignment(.center) }
                .frame(maxWidth: .infinity).padding(.vertical, 6).contentShape(Rectangle())
        }
        .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityAddTraits(.isButton)
    }
}

/// 看起来像搜索框的入口
struct SearchEntry: View {
    @EnvironmentObject var nav: Nav
    var body: some View {
        Button { nav.go(.search) } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(C.sub)
                T("搜单词、语法、例句、变形", 14, .regular, C.sub)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 13).frame(minHeight: 44)
            .background(C.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel("搜索").accessibilityAddTraits(.isButton)
    }
}

/// 自绘封面
struct Cover: View {
    let kind: N2Kind
    var body: some View {
        let word = kind == .word
        ZStack(alignment: .topLeading) {
            Color(UIColor(rgb: word ? 0xFFF7EF : 0xF4F1FF))
            Canvas { g, z in
                func leaf(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ c: UInt32) {
                    var h = g
                    h.translateBy(x: z.width * x, y: z.height * y)
                    h.rotate(by: .degrees(26))
                    h.fill(Path(ellipseIn: CGRect(x: -r, y: -r * 0.72, width: r * 2, height: r * 1.44)), with: .color(Color(UIColor(rgb: c))))
                }
                leaf(0.86, 0.96, 36, word ? 0xEF4B45 : 0x655ADE)
                leaf(0.02, 1.04, 30, word ? 0xFFBA55 : 0x63CCBA)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("JLPT").font(.system(size: 8)).kerning(1)
                Text("N2").font(.system(size: 22, weight: .bold, design: .serif))
            }
            .foregroundColor(Color(UIColor(rgb: 0x272835))).padding(.leading, 13).padding(.top, 9)
            Rectangle().fill(Color(UIColor(rgb: word ? 0xEDD7C5 : 0xDAD5F4))).frame(width: 4)
        }
        .frame(width: 64, height: 83)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 4, y: 3)
        .accessibilityHidden(true)
    }
}

/// 当前词书：进度、今天的量、新学和复习
struct BookCard: View {
    let kind: N2Kind
    var more: String?
    var action: () -> Void = {}
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let m = store.n2, k = kind, queue = m.queue(k).count, learned = m.learned(k), due = m.dueCount(k)
        let today = m.learnedToday(k), left = min(max(m.perDay(k) - today, 0), queue)
        let n = min(left > 0 ? min(left, k.group) : k.group, queue)
        let going = store.drafts.n2(N2Session.slot(k, true)) != nil, back = store.drafts.n2(N2Session.slot(k, false)) != nil
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                Cover(kind: k)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        T(k.book, 17, .bold)
                        Spacer(minLength: 6)
                        if let more { TextButton(more, size: 14, action) }
                    }
                    Bar(value: Double(learned) / Double(max(learned + queue, 1)))
                    T("已学 \(learned) / \(learned + queue)", 13, .regular, C.sub)
                }
            }
            Adaptive(gap: 0) {
                stat("今日已学", today, C.text) { nav.go(.plan) }
                stat("还需新学", left, C.text) { nav.go(n > 0 ? .n2Session(k, learning: true) : .plan) }
                stat("到期复习", due, due > 0 ? C.primary : C.text) { nav.go(.review(.due)) }
            }
            Adaptive {
                // 先复习：有到期的时候，复习是主按钮
                if n > 0 || going {
                    let text = going ? "继续新学" : left > 0 ? "新学 \(n) \(k.unit)\(k.label)" : "额外加练 \(n) \(k.unit)"
                    if due > 0 || left == 0 { SecondaryButton(text) { nav.go(.n2Session(k, learning: true)) } } else { PrimaryButton(text) { nav.go(.n2Session(k, learning: true)) } }
                }
                if due > 0 || back { PrimaryButton(back ? "继续复习" : "复习 \(min(due, N2Session.reviewMax)) \(k.unit)\(k.label)") { nav.go(.n2Session(k, learning: false)) } }
                else { SecondaryButton("专项练习") { nav.go(.drill(k.topic)) } }
            }
            if due > m.perDay(k) * 5 { T("到期的比较多，先只复习、少学新的，会轻松一些。", 13, .regular, C.gold) }
            else if left == 0 && due == 0 && today > 0 { T("✓ 今天的\(k.label)任务完成了", 13, .medium, C.good) }
        }
        .card()
    }

    private func stat(_ label: String, _ n: Int, _ color: Color, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(spacing: 3) { T("\(n)", 25, .semibold, color); T(label, 13, .regular, C.sub) }.frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel("\(label) \(n)").accessibilityAddTraits(.isButton)
    }
}

/// 全站到期摘要
struct DueCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        let n = [store.n2.dueCount(.word), store.n2.dueCount(.grammar), store.srs.due().count]
        VStack(alignment: .leading, spacing: 4) {
            T(n.reduce(0, +) == 0 ? "全部到期 0，今天没有要复习的" : "全部到期 \(n.reduce(0, +))", 14, .medium)
            Adaptive(gap: 8) {
                ForEach(0..<3, id: \.self) { i in
                    Button { nav.go(.review(.due)) } label: {
                        T("\(["单词", "语法", "基础"][i]) \(n[i])", 14, .medium, n[i] > 0 ? C.primary : C.sub)
                            .frame(maxWidth: .infinity, minHeight: 44).background(n[i] > 0 ? C.soft : C.bg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel("到期 \(["N2 单词", "N2 语法", "基础错题"][i]) \(n[i])").accessibilityAddTraits(.isButton)
                }
            }
        }
        .card(13)
    }
}

/// 从断点继续的一课
struct LessonRow: View {
    let l: Lesson
    let at: Int?
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        let steps = Classroom.steps(l, store.progress.done)
        let sub = "\(l.track.label)第 \(l.number) 课 · " + (at.map { "第 \($0 + 1) / \(steps.count) 步 · \(steps[$0].kind.label)" } ?? "共 \(steps.count) 步")
        let word = at == nil ? "开始学习" : "继续学习"
        Rows { RowItem(l.track.topic, l.title, sub, tail: String(word.prefix(2))) { nav.go(.lesson(l.id)) } }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(word)，\(l.title)，\(sub)").accessibilityAddTraits(.isButton)
            .accessibilityAction { nav.go(.lesson(l.id)) }
    }
}

// ———————————————— 书架与计划 ————————————————

/// 切书只换首页显示哪一本，两本的进度各自保留
struct ShelfView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @AppStorage("book") private var book = N2Kind.word

    var body: some View {
        let m = store.n2
        Page(title: "我的词书") {
            ForEach(N2Kind.allCases, id: \.self) { k in
                let all = N2.all(k).count, learned = m.learned(k), queue = m.queue(k).count, out = all - learned - queue
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 16) {
                        Cover(kind: k)
                        VStack(alignment: .leading, spacing: 6) {
                            T(k.book, 17, .bold)
                            T("共 \(all) \(k.unit)" + (out > 0 ? "，其中 \(out) \(k.unit)已掌握、不出新题" : ""), 13, .regular, C.sub)
                            Bar(value: Double(learned) / Double(max(learned + queue, 1)))
                            T("已学 \(learned) · 记牢 \(m.solid(k)) · 还没学 \(queue)", 13, .regular, C.sub)
                        }
                    }
                    Adaptive {
                        if book == k { SecondaryButton("正在学这本") { nav.back() } } else { PrimaryButton("换成这本") { book = k; nav.back() } }
                        SecondaryButton("看全部\(k.label)") { nav.go(.n2List(k)) }
                    }
                }
                .card()
            }
            T("换书只改变首页显示哪一本，学习记录和复习安排都不受影响。", 13, .regular, C.sub)
            Rows { RowItem(icon: "slider.horizontal.3", .purple, title: "每日计划", sub: "单词 \(m.perDay(.word)) 个 · 语法 \(m.perDay(.grammar)) 条") { nav.go(.plan) } }
        }
    }
}

/// 一本 N2 书：学习、复习、词表
struct BookView: View {
    let kind: N2Kind
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        Page(title: kind.book) {
            BookCard(kind: kind)
            Rows {
                RowItem(icon: "list.bullet.rectangle", .red, title: "\(kind.label)表", sub: "\(N2.all(kind).count) \(kind.unit)，" + (kind == .word ? "可按写法、读音、意思搜索" : "含接续和例句")) { nav.go(.n2List(kind)) }
                RowItem(icon: "doc.text", .teal, title: "专项练习", sub: "选题型和题量，不影响复习安排") { nav.go(.drill(kind.topic)) }
                RowItem(icon: "slider.horizontal.3", .purple, title: "每日计划", sub: "每天新学 \(store.n2.perDay(kind)) \(kind.unit)") { nav.go(.plan) }
                RowItem(icon: "brain", .amber, title: "记忆原理", sub: "复习时间怎么算，依据是什么") { nav.go(.memory) }
            }
        }
    }
}

struct PlanView: View {
    @EnvironmentObject var store: Store
    private static let date: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.setLocalizedDateFormatFromTemplate("yMMMd")
        return f
    }()

    var body: some View {
        let m = store.n2, known = N2.words.filter(\.known).count
        // 先算好再给循环用，改了数量才会刷新
        let per = N2Kind.allCases.map { m.perDay($0) }, left = N2Kind.allCases.map { m.queue($0).count }
        Page(title: "每日计划") {
            ForEach(N2Kind.allCases, id: \.self) { k in
                let i = N2Kind.allCases.firstIndex(of: k)!, now = per[i], q = left[i], days = (q + now - 1) / now
                Section("每天新学多少\(k.label)") {
                    Flow { ForEach(k.choices, id: \.self) { n in Chip(text: "\(n) \(k.unit)", on: now == n) { m.setPerDay(k, n) } } }
                    T(q == 0 ? "已经全部学过了。" : "还有 \(q) \(k.unit)没学，按这个量约 \(days) 天，\(PlanView.date.string(from: Date().addingTimeInterval(Double(days) * 86400))) 学完。", 13, .regular, C.sub).padding(.top, 4)
                }
            }
            T("新学按小组进行，每组 5 个单词或 3 条语法。学得越多，之后每天要复习的也越多。调整计划不会删除学习记录。", 13, .regular, C.sub)
            if known > 0 {
                Section("已掌握的词") {
                    Toggle(isOn: Binding(get: { m.includeKnown }, set: { m.setIncludeKnown($0) })) { T("也学这 \(known) 个词", 15) }.tint(C.fill)
                    T("它们在你的 MOJi 记录里已标为掌握，默认不出。", 13, .regular, C.sub)
                }
            }
            T("新词的顺序：先学你错题本里考过的，再学真题里出现过的，最后是其余的。", 13, .regular, C.sub)
        }
    }
}
