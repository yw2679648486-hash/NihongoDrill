import SwiftUI

final class QuizModel: ObservableObject {
    let session: Session
    @Published var chosen: Int?
    private var start = Date()

    init(_ s: Session) { session = s }

    func choose(_ i: Int) {
        guard chosen == nil, !session.finished else { return }
        session.answer(i, Date().timeIntervalSince(start))
        chosen = i
    }

    func next() {
        session.next()
        start = Date()
        chosen = nil
    }
}

struct QuizView: View {
    let spec: QuizSpec
    @StateObject private var m: QuizModel
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    init(spec: QuizSpec, store: Store) {
        self.spec = spec
        _m = StateObject(wrappedValue: QuizModel(Session(
            store.srs, topics: spec.topics, count: spec.count, mode: spec.mode, onlyParticle: spec.only,
            scope: spec.learnedOnly ? store.progress.scope() : nil, lesson: spec.lessonId.flatMap { Course.byId[$0] })))
    }

    private var s: Session { m.session }

    var body: some View {
        if s.queue.isEmpty {
            Page(title: "练习") {
                T(spec.mode == .REVIEW ? "现在没有到期的错题。"
                    : spec.learnedOnly ? "所选内容里还没有学过的课。先去「课程」学一课，或把出题范围改成「全部内容」。" : "没有可出的题目。")
                PrimaryButton("返回") { nav.back() }.padding(.top, 8)
            }
        } else if let q = s.current {
            question(q)
        } else {
            SummaryView(session: s, spec: spec)
        }
    }

    private func question(_ q: Question) -> some View {
        VStack(spacing: 0) {
            ProgressView(value: Double(s.index), total: Double(s.queue.count)).tint(C.primary).accessibilityHidden(true)
            ScrollViewReader { sv in
                ScrollView {
                    VStack(spacing: 12) {
                        QuestionCard(q: q, chosen: m.chosen, card: store.srs.cards[q.id], retry: s.isRetry)
                        ForEach(q.options.indices, id: \.self) { i in OptionCard(i: i, q: q, chosen: m.chosen) { m.choose(i) } }
                        if let c = m.chosen { ExplainCard(q: q, ok: c == q.answer).id("explain") }
                    }
                    .frame(maxWidth: 640).frame(maxWidth: .infinity)
                    .padding(16)
                }
                .onChange(of: m.chosen) { c in
                    if c != nil { withAnimation { sv.scrollTo("explain", anchor: .bottom) } }
                }
            }
            .id(s.index) // 换题时滚动回到顶部，提示也收起
            if m.chosen != nil {
                PrimaryButton(s.index + 1 >= s.queue.count ? "查看结果" : "下一题") { m.next() }
                    .frame(maxWidth: 640).padding(.horizontal, 16).padding(.vertical, 10)
            }
        }
        .background(C.bg.ignoresSafeArea())
        .navigationTitle((spec.lessonId != nil ? "小测 " : "练习 ") + "\(s.index + 1) / \(s.queue.count)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct QuestionCard: View {
    let q: Question
    let chosen: Int?
    let card: Card?
    let retry: Bool
    @State private var showHint = false

    var body: some View {
        Section {
            HStack(spacing: 6) {
                Tag(q.topic.label)
                Tag(q.type.label, C.accent)
                if retry { Tag("当场重考", C.bad) }
                else if let c = card, !c.mastered, chosen == nil { Tag("错题复习·第\(c.step + 1)轮", C.gold) }
            }
            T(q.stem, 15, .regular, C.sub).padding(.top, 4)
            T(q.body, q.body.count > 14 ? 21 : 30, .semibold, ja: true).padding(.top, 4)
            if let b = q.bodySub { T(b, 15, .regular, C.sub) }
            HStack(spacing: 18) {
                // 填空题的朗读就是答案，意思题要靠看，作答后才给听
                if chosen != nil || (q.type != .FILL && q.type != .MEAN), let sp = q.speak { SpeakButton(text: sp) }
                if q.hint != nil && chosen == nil { TextButton(showHint ? "收起提示" : "提示", icon: "lightbulb") { showHint.toggle() } }
            }
            if let h = q.hint, showHint || chosen != nil { T("提示：\(h)", 14, .regular, C.primary) }
        }
    }
}

private struct OptionCard: View {
    let i: Int
    let q: Question
    let chosen: Int?
    let action: () -> Void

    var body: some View {
        let o = q.options[i], done = chosen != nil
        let right = done && i == q.answer, wrong = done && i == chosen && !right
        let color = right ? C.good : wrong ? C.bad : C.outline
        Button(action: action) {
            HStack(spacing: 12) {
                T(["A", "B", "C", "D"][i], 16, .bold, right || wrong ? color : C.sub)
                VStack(alignment: .leading, spacing: 3) {
                    T(o.text, 18)
                    if let s = o.sub { T(s, 13, .regular, C.sub) }
                    if done && !right, let n = o.note { T("✗ \(n)", 13, .regular, C.bad) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if right { Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).foregroundColor(C.good) }
                if wrong { Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundColor(C.bad) }
            }
            .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 54)
            .background(right ? C.good.opacity(0.12) : wrong ? C.bad.opacity(0.12) : C.board, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color, lineWidth: right || wrong ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .allowsHitTesting(!done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([o.text, o.sub, right ? "正确答案" : wrong ? "你选的，不对" : nil, done && !right ? o.note : nil].compactMap { $0 }.joined(separator: "，"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(Store.testing ? (i == q.answer ? "right" : "wrong\(i)") : "")
    }
}

private struct ExplainCard: View {
    let q: Question
    let ok: Bool
    var body: some View {
        Section(ok ? "✅ 答对了！解析" : "❌ 答错了，已加入错题本") {
            if !ok { T("本组里隔几题会再考你一次，答对后按记忆曲线安排复习。", 13, .regular, C.sub) }
            ForEach(q.explain.indices, id: \.self) { i in T(q.explain[i], 15, q.explain[i].hasPrefix("✔") ? .bold : .regular) }
        }
    }
}

private struct SummaryView: View {
    let session: Session
    let spec: QuizSpec
    @EnvironmentObject var nav: Nav

    var body: some View {
        let first = session.answers.filter { !$0.retry }
        let ok = first.filter(\.ok).count
        let wrong = Set(session.answers.filter { !$0.ok }.map(\.q.id)).count
        Page(title: spec.lessonId != nil ? "小测结果" : "本组结果") {
            if let l = spec.lessonId.flatMap({ Course.byId[$0] }) {
                LessonResult(l: l, firstOk: ok, total: first.count)
            } else {
                Section {
                    T("\(ok) / \(first.count)", 40, .bold, C.primary)
                    T("首次作答正确率 \(first.isEmpty ? 0 : ok * 100 / first.count)%", 15)
                    if wrong > 0 { T("\(wrong) 道错题已进入错题本：明天、3 天后、约一周后…会再出现，直到连续答对。", 13, .regular, C.sub) }
                    PrimaryButton("再来一组") { var s = spec; s.key = UUID(); nav.replace(.quiz(s)) }.padding(.top, 8)
                    SecondaryButton("返回") { nav.back() }
                }
            }
            T("逐题回顾（点开看解析）", 16, .bold).padding(.top, 6)
            ForEach(session.answers.indices, id: \.self) { i in ReviewRow(i: i, a: session.answers[i]) }
        }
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
                SecondaryButton("再测一次") { nav.replace(.quiz(.lesson(l))) }
            }
            .padding(.top, 8)
        }
        .onAppear { if pass { store.progress.complete(l.id) } }
    }
}

private struct ReviewRow: View {
    let i: Int
    let a: Answer
    @State private var open = false
    var body: some View {
        Button { open.toggle() } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: a.ok ? "checkmark" : "xmark").font(.system(size: 16, weight: .bold)).foregroundColor(a.ok ? C.good : C.bad)
                    VStack(alignment: .leading, spacing: 3) {
                        T("\(i + 1). \(a.q.topic.label)·\(a.q.type.label)\(a.retry ? "（重考）" : "")", 12, .regular, C.sub)
                        T(a.q.body, 16, ja: true)
                        T("答案：\(a.q.correct.text)" + (a.ok ? "" : "　你选：\(a.q.options[a.chosen].text)"), 13)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundColor(C.sub)
                }
                if open { ForEach(a.q.explain.indices, id: \.self) { k in T(a.q.explain[k], 14) } }
            }
            .multilineTextAlignment(.leading)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(C.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(Press())
        .accessibilityHint(open ? "收起解析" : "展开解析")
    }
}
