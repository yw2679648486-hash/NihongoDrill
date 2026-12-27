import SwiftUI

final class QuizModel: ObservableObject {
    let session: Session
    private let store: Store
    private var clock: Clock
    private var closed = false

    init(_ spec: QuizSpec, _ store: Store) {
        self.store = store
        if let d = store.drafts.quiz(spec.slot), !d.queue.isEmpty {
            session = Session(d, store.srs, store.rec)
            clock = Clock(session.slot?.seconds ?? 0)
        } else {
            session = Session(spec, store.srs, store.rec, scope: store.progress.scope())
            clock = Clock()
        }
    }

    var dirty: Bool { !session.finished && session.queue.contains { $0.chosen != nil || $0.marked } }

    private func save() {
        objectWillChange.send()
        if closed { return }
        if session.finished { closed = true; store.drafts.dropQuiz(session.spec.slot) }
        else if dirty { store.drafts.put(session.saved(seconds: clock.seconds)) }
    }

    func choose(_ i: Int) {
        guard !session.finished, session.spec.feedback == .end || !session.currentAnswered else { return }
        session.answer(i, clock.seconds)
        if session.spec.feedback == .now, let q = session.slot?.q { Tts.auto(q.sound) }
        save()
    }

    func next() { turn { session.next() } }
    func go(_ i: Int) { turn { session.go(i, seconds: clock.seconds) } }
    func submit() { turn { session.submit() } }
    private func turn(_ f: () -> Void) {
        Tts.stop()
        f()
        clock = Clock(session.spec.feedback == .end ? session.slot?.seconds ?? 0 : 0)
        save()
    }

    func hint() { session.hint(); save() }
    func mark() { session.mark(); save() }
    /// 切到后台的时间不算进用时
    func active(_ on: Bool) { if on { clock.resume() } else { clock.pause(); save() } }
    func leave() { Tts.stop(); clock.pause(); save(); store.objectWillChange.send() }
    func enter() { clock.resume() }
    func drop() { closed = true; store.drafts.dropQuiz(session.spec.slot) }
}

struct QuizView: View {
    let spec: QuizSpec
    @StateObject private var m: QuizModel
    @State private var sheet = false
    @State private var confirm = false
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @Environment(\.scenePhase) private var phase

    init(spec: QuizSpec, store: Store) {
        self.spec = spec
        _m = StateObject(wrappedValue: QuizModel(spec, store))
    }

    private var s: Session { m.session }
    private var exam: Bool { s.spec.feedback == .end }

    var body: some View {
        Group {
            if s.queue.isEmpty {
                Page(title: "练习") {
                    T(spec.mode == .REVIEW ? "现在没有到期的错题。"
                        : spec.learnedOnly ? "所选内容里还没有学过的课。先去「课程」学一课，或把出题范围改成「全部内容」。" : "没有可出的题目。")
                    PrimaryButton("返回") { nav.back() }.padding(.top, 8)
                }
            } else if let slot = s.slot, !s.finished {
                question(slot).modifier(SessionFrame(title: s.spec.lessonId != nil ? "小测" : s.spec.name ?? "复习错题", star: slot.q.markKey, dirty: m.dirty, onDrop: m.drop))
            } else {
                SummaryView(session: s, spec: s.spec)
            }
        }
        .onChange(of: phase) { p in m.active(p == .active) }
        .onAppear { m.enter() }
        .onDisappear { m.leave() }
    }

    private func question(_ slot: Session.Slot) -> some View {
        let q = slot.q, open = !exam && slot.chosen != nil
        return VStack(spacing: 0) {
            VStack(spacing: 2) {
                Bar(value: Double(exam ? s.queue.count - s.blank : s.index + (open ? 1 : 0)) / Double(s.queue.count))
                HStack(spacing: 8) {
                    T("\(s.index + 1) / \(s.queue.count)", 13, .medium, C.sub).accessibilityLabel("第 \(s.index + 1) 题，共 \(s.queue.count) 题")
                    Tag(q.topic.short, q.topic.tint.fg)
                    Tag(q.type.label, C.sub)
                    if slot.retry { Tag("当场重考") } else if !open, let c = store.srs.cards[q.id], !c.mastered { Tag("错题复习·第\(c.step + 1)轮", C.gold) }
                    Spacer(minLength: 0)
                    if exam { TextButton(slot.marked ? "已标记" : "标记", icon: slot.marked ? "flag.fill" : "flag", size: 14) { m.mark() } } else { NoteButton(key: q.markKey) }
                }
                .frame(minHeight: 44)
            }
            .column()
            ScrollViewReader { sv in
                ScrollView {
                    VStack(spacing: 10) {
                        AskCard(q: q, open: open, hinted: slot.hinted, givesSub: !(q.topic == .GRAMMAR && q.type == .FILL)) { m.hint() }.padding(.bottom, 4)
                        ForEach(q.options.indices, id: \.self) { i in OptionCard(i: i, q: q, chosen: slot.chosen, open: open, locked: !exam) { m.choose(i) } }
                        if open { ExplainCard(q: q, chosen: slot.chosen, foot: slot.ok ? nil : "本组里隔几题会再考你一次。").id("explain") }
                    }
                    .column().padding(.bottom, 16)
                }
                .onChange(of: open) { o in if o { withAnimation { sv.scrollTo("result", anchor: UnitPoint(x: 0.5, y: 0.75)) } } }
            }
            .id(s.index) // 换题时滚动回到顶部，折叠的内容也收起
            if exam { examBar } else if open {
                PrimaryButton(s.index + 1 >= s.queue.count ? "查看结果" : "下一题") { m.next() }.column().padding(.vertical, 10)
            }
        }
    }

    /// 整组模式：上一题、答题卡、下一题（可跳过）
    private var examBar: some View {
        let last = s.index + 1 >= s.queue.count
        return HStack(spacing: 10) {
            SecondaryButton("上一题") { m.go(s.index - 1) }.opacity(s.index == 0 ? 0.4 : 1).disabled(s.index == 0)
            SecondaryButton("答题卡") { sheet = true }
            PrimaryButton(last ? "交卷" : s.currentAnswered ? "下一题" : "跳过") { if last { confirm = true } else { m.go(s.index + 1) } }
        }
        .column().padding(.vertical, 10)
        .sheet(isPresented: $sheet) {
            AnswerSheet(s: s, go: { m.go($0); sheet = false }, submit: { sheet = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { confirm = true } })
                .presentationDetents([.medium, .large])
        }
        .alert("交卷？", isPresented: $confirm) {
            Button("交卷") { m.submit() }
            Button("再看看", role: .cancel) {}
        } message: {
            let marked = s.queue.filter(\.marked).count
            Text((s.blank > 0 ? "还有 \(s.blank) 题没答，没答的不计分。" : "全部答完了。") + (marked > 0 ? "有 \(marked) 题标记过。" : "") + "交卷后不能再改，会一起显示解析。")
        }
    }
}

extension Question {
    /// 收藏和笔记的键：单词和语法记在条目上，其余记在这道题上
    var markKey: String { item.map { "n2:\($0.id)" } ?? "q:\(id)" }
}

private struct AnswerSheet: View {
    let s: Session
    let go: (Int) -> Void
    let submit: () -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                T("答题卡", 18, .bold).accessibilityAddTraits(.isHeader)
                T("已答 \(s.queue.count - s.blank) · 未答 \(s.blank) · 标记 \(s.queue.filter(\.marked).count)", 14, .regular, C.sub)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 10)], spacing: 10) {
                    ForEach(s.queue.indices, id: \.self) { i in
                        let x = s.queue[i], done = x.chosen != nil
                        Button { go(i) } label: {
                            T("\(i + 1)", 16, .bold, done ? C.onFill : C.text).frame(maxWidth: .infinity, minHeight: 48)
                                .background(done ? C.fill : C.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(i == s.index ? C.text : done ? .clear : C.outline, lineWidth: i == s.index ? 2 : 1))
                                .overlay(alignment: .topTrailing) { if x.marked { Image(systemName: "flag.fill").font(.system(size: 11)).foregroundColor(done ? .white : C.gold).padding(5) } }
                        }
                        .buttonStyle(Press()).accessibilityElement(children: .ignore)
                        .accessibilityLabel("第 \(i + 1) 题，\(done ? "已答" : "未答")\(x.marked ? "，已标记" : "")").accessibilityAddTraits(.isButton)
                    }
                }
                PrimaryButton("交卷", submit)
            }
            .padding(20)
        }
        .background(C.bg.ignoresSafeArea())
    }
}

private struct SummaryView: View {
    let session: Session
    let spec: QuizSpec
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let first = session.first, ok = first.filter(\.ok).count, blank = first.filter { $0.chosen == nil }.count
        let wrong = first.filter { $0.chosen != nil && !$0.ok }.map(\.q.id)
        Page(title: spec.lessonId != nil ? "小测结果" : "本组结果") {
            Score(ok: ok, all: first.count, blank: blank, retries: session.queue.count - first.count).card()
            if let l = spec.lessonId.flatMap({ Course.byId[$0] }) { LessonResult(l: l, firstOk: ok, total: first.count) }
            if !wrong.isEmpty {
                T("\(wrong.count) 道错题已进入错题本。" + (wrong.contains { !$0.hasPrefix("n2|") } ? "基础题会在明天、3 天后、约一周后再出现，直到连续答对。" : ""), 13, .regular, C.sub)
                Adaptive {
                    SecondaryButton("重练这 \(wrong.count) 题") { nav.replace(.quiz(.fixed(wrong, "错题重练"))) }
                    SecondaryButton("去错题本") { nav.replace(.review(.wrong)) }
                }
            }
            if spec.lessonId == nil {
                Adaptive {
                    SecondaryButton("返回") { nav.back() }
                    if spec.draw != nil || (spec.ids == nil && (spec.mode != .REVIEW || !store.srs.due().isEmpty)) { PrimaryButton("再来一组") { again() } }
                }
            }
            Head("逐题回顾")
            VStack(spacing: 8) { ForEach(session.queue.indices, id: \.self) { i in ReviewRow(i: i, a: session.queue[i]) } }
        }
    }

    private func again() {
        if let d = spec.draw { nav.replace(.quiz(.drill(d, spec.feedback, store))); return }
        var s = spec
        s.key = UUID()
        nav.replace(.quiz(s))
    }
}

/// 课后小测的结果：过关就记进度，并给出下一课（只有通过小测才算学完）
private struct LessonResult: View {
    let l: Lesson
    let firstOk: Int
    let total: Int
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let pass = firstOk >= Course.pass
        Section(pass ? "🎉 第 \(l.number) 课过关！" : "还差一点") {
            T(pass ? "这一课的内容已加入自由练习的出题范围，答错的题会按记忆曲线再出现。"
                : "首次答对 \(firstOk) / \(total)，过关需要 \(Course.pass) 道。建议回去再看一遍。", 14)
            VStack(spacing: 10) {
                if pass, let n = Course.after(l) { PrimaryButton("下一课：\(n.title)") { nav.replace(.lesson(n.id)) } }
                if !pass { PrimaryButton("回到课堂从头看") { nav.replace(.lesson(l.id, fromStart: true)) } }
                Adaptive {
                    SecondaryButton("再测一次") { nav.replace(.quiz(.lesson(l))) }
                    SecondaryButton("返回") { nav.back() }
                }
            }
            .padding(.top, 8)
        }
        .onAppear {
            if pass && !store.progress.done.contains(l.id) {
                store.progress.complete(l.id)
                store.rec.learned { $0.lesson += 1 }
            }
        }
    }
}

private struct ReviewRow: View {
    let i: Int
    let a: Session.Slot
    @State private var open = false
    var body: some View {
        let blank = a.chosen == nil
        VStack(alignment: .leading, spacing: 8) {
            Button { open.toggle() } label: {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: blank ? "minus" : a.ok ? "checkmark" : "xmark").font(.system(size: 16, weight: .bold)).foregroundColor(blank ? C.gold : a.ok ? C.good : C.primary).frame(width: 18)
                    VStack(alignment: .leading, spacing: 3) {
                        T("\(i + 1). \(a.q.topic.short)·\(a.q.type.label)\(a.retry ? "（重考）" : "")", 12, .regular, C.sub)
                        T(N2Grammar.plain(a.q.body), 16, ja: ![.RECALL, .POINT].contains(a.q.type))
                        T("答案：\(a.q.correct.text)" + (blank ? "　未答" : a.ok ? "" : "　你选：\(a.q.options[a.chosen!].text)"), 13)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundColor(C.sub)
                }
                .multilineTextAlignment(.leading).contentShape(Rectangle())
            }
            .buttonStyle(Press()).accessibilityHint(open ? "收起解析" : "展开解析")
            if open {
                Divide()
                ExplainCard(q: a.q, chosen: a.chosen ?? -1, letters: false).padding(-12)
                HStack { NoteButton(key: a.q.markKey); Spacer(); StarButton(key: a.q.markKey) }
            }
        }
        .card(12)
    }
}
