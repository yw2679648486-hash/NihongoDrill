import SwiftUI

// ———————————————— 课程表 ————————————————

/// 课程：接着上次的课；四条线路按章折叠，每课可以直接小测；两本 N2 书
struct CourseView: View {
    var pushed = false
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var tracks: Set<Track> = []
    @State private var chapters: Set<String> = []
    @State private var ready = false

    var body: some View {
        let p = store.progress
        let resume = p.resume(p.lastTrack)
        let next = resume?.lesson ?? p.nextIn(p.lastTrack) ?? Track.allCases.lazy.compactMap { p.nextIn($0) }.first
        RootPage(title: "分步课程", pushed: pushed) { IconButton(icon: "magnifyingglass", label: "搜索", color: C.primary) { nav.go(.search) } } content: {
            if let l = next {
                Head(resume == nil ? "接下来" : "继续上次")
                LessonRow(l: l, at: resume?.step)
            }
            Head("基础课堂")
            T("每课一步一个动作：先观察、看示范，再自己试。最后做 \(Course.quizSize) 道小测，答对 \(Course.pass) 道过关。已经会的课可以点「小测」直接过关。", 13, .regular, C.sub)
            ForEach(Track.allCases, id: \.self) { track($0) }
            Head("N2 词书")
            Rows {
                ForEach(N2Kind.allCases, id: \.self) { k in
                    RowItem(k.topic, k.book, "学过 \(store.n2.learned(k)) / \(N2.all(k).count) \(k.unit) · 今天还可学 \(store.n2.leftToday(k)) \(k.unit)") { nav.go(.book(k)) }
                }
            }
        }
        .onAppear {
            // 第一次进来只展开正在学的那一章
            if !ready { ready = true; open(p.lastTrack) }
        }
    }

    private func now(_ t: Track) -> Lesson? { store.progress.resume(t)?.lesson ?? store.progress.nextIn(t) }

    private func open(_ t: Track) {
        tracks.insert(t)
        let l = now(t), cs = Chapter.of[t]!
        if let c = cs.first(where: { c in c.lessons.contains { $0 == l } }) ?? cs.first { chapters.insert(c.id) }
    }

    private func track(_ t: Track) -> some View {
        let done = store.progress.done, ls = Course.byTrack[t]!, on = tracks.contains(t)
        return VStack(alignment: .leading, spacing: 0) {
            fold(on, label: "\(t.label) \(ls.filter { done.contains($0.id) }.count)/\(ls.count)") { if on { tracks.remove(t) } else { open(t) } } content: {
                Tile(mark: t.topic.mark, tint: t.topic.tint)
                T(t.label, 17, .bold)
            }
            if on { ForEach(Chapter.of[t]!) { c in
                let show = chapters.contains(c.id)
                Divide()
                fold(show, label: "\(c.name) \(c.lessons.filter { done.contains($0.id) }.count)/\(c.lessons.count)") { if show { chapters.remove(c.id) } else { chapters.insert(c.id) } } content: { T(c.name, 15, .medium) }
                if show { ForEach(c.lessons, id: \.id) { l in row(l, done: done.contains(l.id), next: l == now(t), at: store.progress.resume(t).flatMap { $0.lesson == l ? $0.step : nil }) } }
            } }
        }
        .padding(.horizontal, 15).padding(.vertical, 4)
        .background(C.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func fold(_ on: Bool, label: String, _ go: @escaping () -> Void, @ViewBuilder content: () -> some View) -> some View {
        Button(action: go) {
            HStack(spacing: 12) {
                content()
                Spacer(minLength: 0)
                T(label.components(separatedBy: " ").last!, 14, .medium, C.sub)
                Image(systemName: on ? "chevron.up" : "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundColor(C.sub)
            }
            .padding(.vertical, 6).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(on ? "已展开" : "已收起").accessibilityAddTraits(.isButton)
    }

    private func row(_ l: Lesson, done: Bool, next: Bool, at: Int?) -> some View {
        let n = Classroom.steps(l, store.progress.done).count
        let state = done ? "已学完" : at.map { "上次看到第 \($0 + 1) / \(n) 步" } ?? (next ? "下一课 · 共 \(n) 步" : "共 \(n) 步")
        return HStack(spacing: 8) {
            Button { nav.go(.lesson(l.id)) } label: {
                HStack(spacing: 12) {
                    Group {
                        if done { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundColor(C.good) }
                        else { T("\(l.number)", 15, .bold, next ? C.onFill : C.sub) }
                    }
                    .frame(width: 34, height: 34).background(done ? C.okBox : next ? C.fill : C.bg, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        T(l.title, 16, .medium)
                        T("\(state) · \(l.sub)", 13, .regular, C.sub)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("第 \(l.number) 课，\(l.title)，\(state)，\(l.sub)")
            .accessibilityAddTraits(.isButton)
            TextButton("小测", size: 14) {
                if !done { store.progress.setTrack(l.track) }
                nav.go(.quiz(.lesson(l)))
            }
            .accessibilityLabel("\(l.title)，直接小测")
        }
        .padding(.vertical, 8).frame(minHeight: 60)
    }
}

// ———————————————— 课堂里一道题的统一形态 ————————————————

/// 课堂里要用户作答的一道题：来自编排好的步骤，或来自题库
private struct Prompt {
    var title: String
    var sub: String
    let reading: String?
    let body: String?
    let pieces: [String]
    let options: [String]
    let whys: [String?]
    let answer: Int
    var hint: String?
    let explain: String
    let more: [String]
    let say: Conj?

    var interactive: Bool { !options.isEmpty }
    /// 答对后把空格填上
    var filled: String? {
        guard let b = body, interactive, pieces.isEmpty else { return body }
        let a = "«\(options[answer])»"
        return b.replacingOccurrences(of: "＿", with: a).replacingOccurrences(of: "（　　）", with: a)
    }

    init(_ s: LStep) {
        title = s.title; sub = s.sub; reading = s.reading; body = s.body; pieces = s.pieces
        options = s.choices.map(\.text); whys = s.choices.map(\.why); answer = s.answer
        hint = s.hint; explain = s.explain; more = s.more.map { [$0] } ?? []; say = s.say
    }

    init(_ q: Question) {
        title = q.stem; sub = q.stem; reading = q.bodySub; body = q.body; pieces = []
        options = q.options.map(\.text); whys = q.options.map(\.note); answer = q.answer
        hint = q.hint; explain = q.explain.first ?? ""; more = Array(q.explain.dropFirst()); say = q.say
    }
}

/// 一步的作答状态：答错原地重试，再错就演示推导并换一道同规则的题
private final class StepModel: ObservableObject {
    let step: LStep
    let review: Bool
    @Published private(set) var p: Prompt
    @Published private(set) var round = 0
    @Published private(set) var wrong: [Int] = []
    @Published private(set) var answered = false
    @Published private(set) var hinted = false
    @Published var showMore = false
    /// 讲解步骤：点了几次“揭晓”
    @Published private(set) var revealed = 0

    init(_ step: LStep, review: Bool) {
        self.step = step
        self.review = review
        p = StepModel.make(step, 0, review)
    }

    private static func make(_ step: LStep, _ round: Int, _ review: Bool) -> Prompt {
        guard let gen = round > 0 ? Classroom.altOf(step) : step.bank else { return Prompt(step) }
        let rnd = KRandom()
        for _ in 0..<30 {
            guard let id = gen(rnd), let q = QuestionFactory.build(id, rnd) else { continue }
            var p = Prompt(q)
            if p.hint == nil { p.hint = step.hint }
            if round > 0 { p.title = "换一道同规则的题" } else if !review { p.title = step.title }
            return p
        }
        return Prompt(step)
    }

    var kind: String { round > 0 ? "再练一道" : step.kind.label }
    /// 第二次仍错：演示推导
    var derive: Bool { !answered && wrong.count >= 2 }
    var needsAnswer: Bool { p.interactive && !answered }
    /// 例子逐个出：含 → 的先遮住再揭晓，其余的看完一句再出下一句
    var revealPending: Bool {
        guard !p.interactive, let last = step.examples.last else { return false }
        return revealed < step.examples.count - (last.ja.contains("→") ? 0 : 1)
    }
    /// 接下来要揭晓的是遮住的右半边，还是下一个例子
    var masked: Bool { step.examples.at(revealed)?.ja.contains("→") == true }

    func choose(_ k: Int, _ progress: Progress) {
        if answered || derive { return }
        if k == p.answer {
            answered = true
            // 换题后不看提示一次答对 → 解除“提示后完成”
            if wrong.isEmpty && !hinted && (round > 0 || review) { progress.clearHelped(step.id) }
        } else {
            if !wrong.contains(k) { wrong.append(k) }
            progress.markHelped(step.id)
        }
    }

    func hint(_ progress: Progress) { hinted = true; progress.markHelped(step.id) }
    func reveal() { revealed += 1 }

    func another() {
        round += 1
        p = StepModel.make(step, round, review)
        wrong = []; answered = false; hinted = false; showMore = false
    }

    /// 反馈：标题、正文、是否警示色
    var feedback: (String, String, Bool)? {
        if answered { return (wrong.isEmpty && !hinted ? "✓ 答对了" : "✓ 提示后完成，稍后独立再试一次", p.explain, false) }
        if derive { return ("看看怎么推出来", "正确答案是「\(p.options[p.answer])」。\n\(p.explain)", true) }
        if let w = wrong.last { return ("✗ 再试一下", p.whys[w] ?? "「\(p.options[w])」不对。", true) }
        if !p.interactive && !step.explain.isEmpty { return ("记住这一步", step.explain, false) }
        return nil
    }

    /// 有新内容出现时变化，用来滚到底部
    var tick: Int { wrong.count * 4 + (answered ? 2 : 0) + (hinted ? 1 : 0) + revealed * 100 }
}

// ———————————————— 课堂 ————————————————

/// 一课：一步一个动作
struct LessonView: View {
    let lesson: Lesson
    private let steps: [LStep]
    @State private var i: Int
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    init(lesson: Lesson, fromStart: Bool, store: Store) {
        self.lesson = lesson
        steps = Classroom.steps(lesson, store.progress.done)
        _i = State(initialValue: fromStart ? 0 : store.progress.resumeIndex(lesson))
    }

    var body: some View {
        let n = steps.count, step = steps[i]
        StepPage(
            header: "\(lesson.track.label) · 第 \(lesson.number) 课", counter: "\(i + 1) / \(n)", progress: (i, n),
            step: step, review: false,
            nextLabel: i == n - 1 ? "查看本课收获" : steps[i + 1].interactive && !step.interactive ? "我来试试" : "继续",
            onPrev: i > 0 ? { i -= 1; save() } : nil,
            onNext: { if i < n - 1 { i += 1; save() } else { nav.replace(.lessonEnd(lesson.id)) } }
        )
        .id(step.id)
        .onAppear {
            // 回看学完的课，不改变“继续上次”
            if !store.progress.done.contains(lesson.id) { store.progress.setTrack(lesson.track) }
            save()
        }
        .onDisappear { Tts.stop() }
    }

    private func save() { store.progress.saveBookmark(lesson, steps[i].id) }
}

/// 一步的完整页面：顶栏、分段进度、标签标题、白板、选项、反馈、底部当前行动
private struct StepPage: View {
    let header: String
    let counter: String
    let progress: (Int, Int)?
    let nextLabel: String
    let onPrev: (() -> Void)?
    let onNext: () -> Void
    @StateObject private var m: StepModel
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    init(header: String, counter: String, progress: (Int, Int)?, step: LStep, review: Bool, nextLabel: String,
         onPrev: (() -> Void)?, onNext: @escaping () -> Void) {
        self.header = header; self.counter = counter; self.progress = progress
        self.nextLabel = nextLabel; self.onPrev = onPrev; self.onNext = onNext
        _m = StateObject(wrappedValue: StepModel(step, review: review))
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: header, trailing: counter, star: "l:\(m.step.id)", closeLabel: "退出课堂") { nav.back() }
            if let (cur, total) = progress { SegTrack(cur: cur, total: total, done: !m.needsAnswer) }
            ScrollViewReader { sv in
                ScrollView {
                    content.column()
                    Color.clear.frame(height: 20).id("end")
                }
                .onChange(of: m.tick) { t in if t > 0 { withAnimation { sv.scrollTo("end", anchor: .bottom) } } }
                .onChange(of: m.round) { _ in sv.scrollTo("top", anchor: .top) }
            }
            bottom
        }
        .background(C.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var content: some View {
        let p = m.p, step = m.step
        return VStack(alignment: .leading, spacing: 0) {
            T(m.kind, 13, .bold, C.primary).padding(.top, 18).id("top")
            T(p.title, 22, .bold).padding(.top, 6).accessibilityAddTraits(.isHeader)
            if !p.sub.isEmpty && p.sub != p.title { T(p.sub, 14, .regular, C.sub).padding(.top, 6) }

            if p.body != nil || !p.pieces.isEmpty { Board(m: m) { m.choose($0, store.progress) }.padding(.top, 18) }
            if !p.interactive && !step.lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    // 先给两条，其余的想看再展开
                    ForEach(step.lines.indices.prefix(2), id: \.self) { T(step.lines[$0], 16) }
                    if step.lines.count > 2 { Fold("展开其余 \(step.lines.count - 2) 条") { ForEach(step.lines.indices.dropFirst(2), id: \.self) { T(step.lines[$0], 16) } } }
                }
                .padding(.top, 14)
            }
            if !p.interactive && !step.examples.isEmpty { Examples(ex: step.examples, revealed: m.revealed).padding(.top, 14) }

            if p.interactive && p.pieces.isEmpty && !m.answered && !m.derive {
                Options(p: p, wrong: m.wrong) { m.choose($0, store.progress) }.padding(.top, 14)
            }

            if let (t, b, warn) = m.feedback { Note(title: t, text: b, warn: warn).padding(.top, 14) }
            // 提示只给线索，和错因分开显示
            if m.hinted && !m.answered && !m.derive { Note(title: "给你一点提示", text: p.hint ?? "回想一下上一步的示范。").padding(.top, 14) }

            if (m.answered || m.derive) && (!p.more.isEmpty || p.whys.contains { $0 != nil }) {
                TextButton(m.showMore ? "收起完整解析" : "展开完整解析") { m.showMore.toggle() }
                if m.showMore {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(p.more.indices, id: \.self) { T(p.more[$0], 15) }
                        ForEach(p.options.indices, id: \.self) { k in
                            if k != p.answer, let w = p.whys[k] { T("「\(p.options[k])」：\(w)", 14, .regular, C.sub) }
                        }
                    }
                }
            }
            // 朗读：未作答的填空题不读（免得读出答案）
            if let sp = p.say, !m.needsAnswer || !p.pieces.isEmpty, !m.derive {
                TextButton("听发音", icon: "speaker.wave.2") { Tts.speak(sp) }.padding(.top, 4)
            }
        }
    }

    private var bottom: some View {
        HStack(spacing: 14) {
            if let onPrev { TextButton("上一步", onPrev) }
            if m.derive && Classroom.altOf(m.step) != nil { PrimaryButton("换一道同规则的题") { m.another() } }
            else if m.derive { PrimaryButton(nextLabel, onNext) }
            else if m.needsAnswer {
                TextButton("给我提示", icon: "lightbulb") { m.hint(store.progress) }
                    .opacity(m.hinted ? 0.4 : 1).disabled(m.hinted).frame(maxWidth: .infinity, minHeight: 48)
            } else if m.revealPending { PrimaryButton(!m.masked ? "揭晓下一句" : m.revealed == 0 ? "揭晓第一个" : "揭晓下一个") { m.reveal() } }
            else { PrimaryButton(nextLabel, onNext) }
        }
        .column().padding(.vertical, 10)
    }
}

private struct TopBar: View {
    let title: String
    var trailing = ""
    var star: String?
    let closeLabel: String
    let onClose: () -> Void
    var body: some View {
        ZStack {
            T(title, 15, .bold).multilineTextAlignment(.center).padding(.horizontal, 90)
            HStack {
                Button(action: onClose) {
                    Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).foregroundColor(C.text)
                        .frame(width: 48, height: 48).contentShape(Rectangle())
                }
                .accessibilityLabel(closeLabel)
                Spacer()
                T(trailing, 14, .medium, C.sub)
                if let star { StarButton(key: star) } else { Spacer().frame(width: 12) }
            }
        }
        .padding(.horizontal, 8)
        .dynamicTypeSize(...DynamicTypeSize.xLarge) // 和系统导航栏一样不跟着变大，免得标题压住步数
    }
}

/// 分段进度：已完成红色，当前浅红
private struct SegTrack: View {
    let cur: Int
    let total: Int
    let done: Bool
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { k in
                Capsule().fill(k < cur || (k == cur && done) ? C.fill : k == cur ? C.primary.opacity(0.45) : C.line).frame(height: 5)
            }
        }
        .padding(.horizontal, 17).padding(.vertical, 6)
        .accessibilityElement().accessibilityLabel("第 \(cur + 1) 步，共 \(total) 步")
    }
}

/// 白板：中央只放一句例子；观察题把词拆成可点的块
private struct Board: View {
    @ObservedObject var m: StepModel
    let onPick: (Int) -> Void
    @State private var width: CGFloat = UIScreen.main.bounds.width - 72
    @ScaledMetric(relativeTo: .body) private var k: CGFloat = 1

    var body: some View {
        let p = m.p
        VStack(spacing: 10) {
            if let r = p.reading { T(r, 15, .regular, C.sub).multilineTextAlignment(.center) }
            if p.pieces.isEmpty { sentence } else { pieces }
        }
        .frame(maxWidth: .infinity)
        .background(GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { width = $0 } })
        .padding(.horizontal, 14).padding(.vertical, 22)
        .background(C.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var sentence: some View {
        let text = (m.answered ? m.p.filled : m.p.body) ?? ""
        let len = text.filter { $0 != "«" && $0 != "»" }.count + 1
        // 一行放得下就放一行（最大 40），放不下用 28 换行
        let size = max(28 * k, min(40, (width / (CGFloat(len) * 1.05)).rounded(.down)))
        return Text(Typeset.board(text, size))
            .foregroundColor(C.text)
            .multilineTextAlignment(.center)
            .lineSpacing(size * 0.3)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text.replacingOccurrences(of: "[«»]", with: "", options: .regularExpression).replacingOccurrences(of: "＿", with: "，空格，"))
    }

    private var pieces: some View {
        let p = m.p
        return HStack(alignment: .top, spacing: 8) {
            ForEach(p.pieces.indices, id: \.self) { i in
                let right = m.answered && i == p.answer, wrong = m.wrong.contains(i)
                VStack(spacing: 5) {
                    Button { onPick(i) } label: {
                        T(p.pieces[i], 38, .semibold, right ? C.good : C.text, ja: true)
                            .padding(.horizontal, 12).frame(minWidth: 74, minHeight: 74)
                            .background(right ? C.okBox : wrong ? C.soft : C.bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(wrong ? C.primary : right ? C.good : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(Press()).allowsHitTesting(!m.answered)
                    .accessibilityLabel("词块 \(p.pieces[i])" + (right ? "，正确" : wrong ? "，不对" : ""))
                    .accessibilityIdentifier(Store.testing ? (i == p.answer ? "right" : "wrong\(i)") : "")
                    if right { T("✓ 正确", 12, .regular, C.good) } else if wrong { T("✗ 不对", 12, .regular, C.primary) }
                }
            }
        }
    }
}

/// 选项：短的并排，长的整行；错选同时有颜色和文字标识
private struct Options: View {
    let p: Prompt
    let wrong: [Int]
    let onPick: (Int) -> Void

    var body: some View {
        let wide = p.options.count > 3 || p.options.contains { $0.count > 5 }
        let layout = wide ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            ForEach(p.options.indices, id: \.self) { k in
                let bad = wrong.contains(k)
                Button { onPick(k) } label: {
                    VStack(spacing: 3) {
                        T(p.options[k], wide ? 18 : 21, .bold, bad ? C.onSoft : C.text).multilineTextAlignment(.center)
                        if bad { T("✗ 不对", 12, .regular, C.onSoft) }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 62)
                    .background(bad ? C.soft : C.card, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(bad ? C.primary : C.outline, lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(Press())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(bad ? "\(p.options[k])，选错了" : p.options[k])
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(Store.testing ? (k == p.answer ? "right" : "wrong\(k)") : "")
            }
        }
    }
}

struct Note: View {
    let title: String
    let text: String
    var warn = false
    var body: some View {
        let fg = warn ? C.onSoft : C.onOkBox
        VStack(alignment: .leading, spacing: 6) {
            T(title, 16, .bold, fg)
            T(text, 16, .regular, fg)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(17)
        .background(warn ? C.soft : C.okBox, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .onAppear { UIAccessibility.post(notification: .announcement, argument: "\(title)。\(text)") }
        .onChange(of: text) { UIAccessibility.post(notification: .announcement, argument: "\(title)。\($0)") }
    }
}

/// 讲解步骤的例子：一次一个，含 → 的先遮住右边，点“揭晓”再显示
private struct Examples: View {
    let ex: [Ex]
    let revealed: Int

    var body: some View {
        VStack(spacing: 8) {
            ForEach(ex.indices, id: \.self) { i in
                if i <= revealed { row(ex[i], hidden: ex[i].ja.contains("→") && i == revealed) } // 还没轮到的先不出现
            }
        }
    }

    private func row(_ e: Ex, hidden: Bool) -> some View {
        let parts = e.ja.parts("→")
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                if hidden {
                    T(parts[0] + "→ ？", 22, .semibold, ja: true)
                    T("先在心里变一下，再点下面的按钮揭晓", 13, .regular, C.sub)
                } else {
                    if parts.count == 2 {
                        Flow(gap: 0) {
                            T(parts[0] + "→", 22, .semibold, ja: true)
                            T(parts[1], 22, .semibold, C.primary, ja: true)
                        }
                        .accessibilityElement(children: .ignore).accessibilityLabel(e.ja)
                    } else if e.ja.contains("【") { Sentence(s: e.ja, size: 22) } else { T(e.ja, 22, .semibold, ja: true) }
                    if let r = e.reading { T(r, 13, .regular, C.sub, ja: true) }
                    if let z = e.zh { T(z, 14, .regular, C.sub) }
                }
            }
            Spacer(minLength: 0)
            if !hidden {
                Button { Tts.speak(e.say) } label: {
                    Image(systemName: "speaker.wave.2").foregroundColor(C.primary).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("朗读 \(e.ja)")
            }
        }
        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 10)
        .background(C.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// ———————————————— 课末总结 ————————————————

/// 课末：课堂表现＋需要再练的点（回练回来仍停在这里）＋进入正式小测
struct LessonEndView: View {
    let l: Lesson
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let inter = Classroom.steps(l, store.progress.done).filter(\.interactive)
        let flagged = inter.filter { store.progress.helped.contains($0.id) }
        VStack(spacing: 0) {
            TopBar(title: "\(l.track.label) · 第 \(l.number) 课", closeLabel: "回到课堂") { nav.replace(.lesson(l.id)) }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(spacing: 4) {
                        T("\(inter.count - flagged.count) / \(inter.count)", 40, .bold, C.primary)
                        T("课堂里独立答对的互动题（只描述课堂表现，不影响过关）", 14, .regular, C.sub).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity).padding(.top, 20)
                    T("这一课：\(l.title)", 22, .bold).padding(.top, 24)
                    Note(title: "学到的规则", text: l.sub).padding(.top, 14)
                    T(flagged.isEmpty ? "每一次判断都是自己做到的" : "再试一次，不看提示", 18, .bold).padding(.top, 22).padding(.bottom, 4)
                    if !flagged.isEmpty { Rows { ForEach(flagged, id: \.id) { s in
                        RowItem(icon: "clock.arrow.circlepath", .amber, title: s.title, sub: "换一道同类新题") { nav.go(.stepReview(s.id)) }
                    } } }
                    T("接下来做 \(Course.quizSize) 道小测，首次答对 \(Course.pass) 道过关；过关后这一课的内容会进入自由练习。", 14, .regular, C.sub)
                        .padding(.top, 14).padding(.bottom, 20)
                }
                .column()
            }
            HStack(spacing: 14) {
                TextButton("回首页") { nav.home() }
                PrimaryButton("做 \(Course.quizSize) 道小测") {
                    if !store.progress.done.contains(l.id) { store.progress.setTrack(l.track) }
                    nav.replace(.quiz(.lesson(l)))
                }
            }
            .column().padding(.vertical, 10)
        }
        .background(C.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// ———————————————— 回练 ————————————————

/// 看过提示、还没独立答对的课堂步骤
struct RehearseView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        let list = store.progress.helped.sorted().compactMap(Classroom.stepById)
        Page(title: "课堂回练") {
            T("含看过提示或答错过的知识点。换一道新题独立答对后移出。", 14, .regular, C.sub)
            if list.isEmpty { Note(title: "目前没有待回练的知识点", text: "去上一课试试吧。") }
            if !list.isEmpty { Rows {
                ForEach(list, id: \.id) { s in
                    let l = Classroom.lessonOf(s.id)!
                    RowItem(icon: "clock.arrow.circlepath", .amber, title: s.title, sub: "\(l.track.label) · \(l.title)") { nav.go(.stepReview(s.id)) }
                }
            } }
        }
    }
}

/// 回练一个步骤：换一道同规则的新题，不看提示答对就解除
struct StepReviewView: View {
    let stepId: String
    @State private var round = 0
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        if let s = step {
            let again = store.progress.helped.contains(stepId)
            StepPage(header: "回练", counter: "单题", progress: nil, step: s, review: true, nextLabel: again ? "再来一道" : "返回",
                     onPrev: nil, onNext: { if again { round += 1 } else { nav.back() } })
                .id(round)
        }
    }

    private var step: LStep? {
        guard var s = Classroom.stepById(stepId) else { return nil }
        if let g = Classroom.altOf(s) { s.bank = g; s.kind = .SOLO }
        return s
    }
}
