import SwiftUI

/// 【】里的部分标成红色，（　　）画成空格
struct Sentence: View {
    let s: String
    var size: CGFloat = 19
    var weight = Font.Weight.semibold
    @ScaledMetric(relativeTo: .body) private var k: CGFloat = 1
    var body: some View {
        Text(Typeset.board(s.replacingOccurrences(of: "【", with: "«").replacingOccurrences(of: "】", with: "»"), size * k))
            .foregroundColor(C.text).lineSpacing(size * k * 0.28).fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(N2Grammar.plain(s).replacingOccurrences(of: "（　　）", with: "空格"))
    }
}

/// 题目：一句要求、一个主体
struct AskCard: View {
    let q: Question
    /// 解析已经公开
    let open: Bool
    let hinted: Bool
    /// 第一次学时填空直接给译文，复习和练习时先自己想
    var givesSub = true
    let onHint: () -> Void

    /// 读音和填空的朗读就是答案，意思题要靠看，公开后才给听
    private var mayHear: Bool { open || q.type == .SOUND || q.type == .CLASS || (q.type == .FUNC && q.topic != .KEIGO) }
    private var ja: Bool { ![.RECALL, .POINT].contains(q.type) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            T(q.stem, 18, .bold).accessibilityAddTraits(.isHeader)
            VStack(spacing: 10) {
                if q.body.contains("【") || q.body.contains("（　　）") { Sentence(s: q.body, size: 21).multilineTextAlignment(.center) }
                else { T(q.body, q.body.count > 14 ? 20 : q.body.count > 7 ? 26 : 34, .semibold, ja: ja).multilineTextAlignment(.center) }
                if let s = q.bodySub, givesSub || hinted || open { T(s, 15, .regular, C.sub).multilineTextAlignment(.center) }
                if let h = q.hint, hinted || open { T("提示：\(h)", 14, .regular, C.primary).multilineTextAlignment(.center) }
                HStack(spacing: 20) {
                    if mayHear { SpeakButton(q.sound) }
                    if !open && !hinted {
                        if !givesSub && q.bodySub != nil { TextButton("看译文", icon: "lightbulb", onHint) }
                        else if q.hint != nil { TextButton("提示", icon: "lightbulb", onHint) }
                    }
                }
            }
            .frame(maxWidth: .infinity).padding(.horizontal, 14).padding(.vertical, 22)
            .background(C.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// 选项留在原位，公开后标出选择和正解
struct OptionCard: View {
    let i: Int
    let q: Question
    let chosen: Int?
    let open: Bool
    /// 整组模式交卷前可以改
    var locked = true
    let action: () -> Void

    var body: some View {
        let o = q.options[i]
        let right = open && i == q.answer, wrong = open && i == chosen && !right, picked = !open && i == chosen
        let color = right ? C.good : wrong || picked ? C.primary : C.outline
        let ja = [.READ, .RECALL, .POINT].contains(q.type) || q.type == .FILL
        Button(action: action) {
            HStack(spacing: 14) {
                T(["A", "B", "C", "D"][i], 14, .bold, right || wrong || picked ? color : C.sub)
                VStack(alignment: .leading, spacing: 3) {
                    T(o.text, 17, right || wrong ? .medium : .regular, right || wrong ? color : C.text, ja: ja)
                    if let s = o.sub { T(s, 13, .regular, C.sub) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if right { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundColor(C.good) }
                if wrong { Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundColor(C.primary) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 55)
            .background(C.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(color, lineWidth: right || wrong || picked ? 1.6 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .allowsHitTesting(!open && !(locked && chosen != nil))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([o.text, o.sub, right ? "正确答案" : wrong ? "你选的，不对" : picked ? "已选" : nil].compactMap { $0 }.joined(separator: "，"))
        .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(Store.testing ? (i == q.answer ? "right" : "wrong\(i)") : "")
    }
}

/// 解析：先给结论和一条关键依据，其余点开看
struct ExplainCard: View {
    let q: Question
    /// -1＝没有作答
    let chosen: Int?
    /// 旁边有没有列出选项；没有就不提 A、B、C、D
    var letters = true
    /// 放在结论下面的一句说明
    var foot: String?
    /// 单词和语法可以跳到完整条目
    var link = true
    @EnvironmentObject var nav: Nav

    private var letter: String { ["A", "B", "C", "D"][q.answer] }
    private var ok: Bool { chosen == q.answer }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            T(!letters ? "解析" : ok ? "✓ 答对了 · 答案 \(letter)" : "已记入错题本 · 正确答案 \(letter)", 16, .bold, !letters ? C.text : ok ? C.good : C.primary).id("result")
            T(q.reason, 15)
            if let foot { T(foot, 13, .regular, C.sub) }
            SpeakButton(q.sound)
            // 读音题的其他选项没有可靠依据，不列
            let notes = q.options.indices.filter { $0 != q.answer && q.options[$0].note != nil }
            if q.type != .READ && !notes.isEmpty {
                Fold("其他选项") { ForEach(notes, id: \.self) { k in T("\(letters ? ["A", "B", "C", "D"][k] : "")「\(q.options[k].text)」\n\(q.options[k].note!)", 14) } }
            }
            switch q.item {
            case .word(let w)?:
                if let e = w.ex, let z = w.exZh { Fold("例句和译文") { ExampleLine(s: e, zh: z) } }
                Fold("词性和声调") { WordFacts(w: w) }
            case .grammar(let g)?:
                Fold("例句和译文") { ExampleLine(s: g.ex1, zh: g.ex1Zh); ExampleLine(s: g.ex2, zh: g.ex2Zh) }
                Fold("怎么接") { ForEach(g.join.parts("／"), id: \.self) { T("· \($0)", 15) } }
            case nil:
                let lines = Array(q.explain.dropFirst())
                let sent = lines.filter { $0.hasPrefix("📖") || $0.hasPrefix("　 ＝") }, rest = lines.filter { !sent.contains($0) }
                if !sent.isEmpty { Fold("整句和译文") { ForEach(sent, id: \.self) { T($0.replacingOccurrences(of: "📖 ", with: "").replacingOccurrences(of: "　 ＝ ", with: ""), 15) } } }
                Fold(q.topic == .PARTICLE || q.topic == .KEIGO ? "用法和辨析" : "变形推导") { ForEach(rest.indices, id: \.self) { T(rest[$0], 15) } }
            }
            if link, let i = q.item { TextButton("查看完整条目", icon: "book", size: 15) { nav.go(.entry("n2:\(i.id)")) } }
        }
        .card()
    }
}

struct ExampleLine: View {
    let s: String, zh: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) { Sentence(s: s, size: 18); T(zh, 14, .regular, C.sub) }
            Spacer(minLength: 0)
            SpeakIcon(text: N2Grammar.plain(s), label: "朗读例句")
        }
    }
}

struct WordFacts: View {
    let w: N2Word
    var body: some View {
        Flow(gap: 6) {
            Tag(w.pos)
            if !w.accentMark.isEmpty { Tag("声调 \(w.accentMark)", C.sub) }
            if w.exam == 2 { Tag("考过", C.gold) }
        }
    }
}

/// 只有图标的朗读按钮
struct SpeakIcon: View {
    let text: String
    var key: String?
    var label = "朗读"
    @ObservedObject private var tts = Tts.shared
    var body: some View {
        let on = tts.now?.key == (key ?? text)
        IconButton(icon: on ? "speaker.wave.3.fill" : "speaker.wave.2", label: label, color: C.primary) { Tts.speak(text, key: key) }
            .accessibilityValue(on ? tts.now?.from.rawValue ?? "" : "")
    }
}

/// 收藏按钮
struct StarButton: View {
    let key: String
    @EnvironmentObject var store: Store
    var body: some View {
        let on = store.rec.starred(key)
        IconButton(icon: on ? "star.fill" : "star", label: on ? "取消收藏" : "收藏", color: C.primary) { store.rec.star(key, !on) }
    }
}

/// 笔记按钮，点开原生编辑页
struct NoteButton: View {
    let key: String
    @EnvironmentObject var store: Store
    @State private var edit = false
    var body: some View {
        let has = !store.rec.note(key).isEmpty
        TextButton(has ? "看笔记" : "记笔记", icon: "square.and.pencil", size: 14) { edit = true }
            .sheet(isPresented: $edit) { NoteEditor(key: key, text: store.rec.note(key)) }
    }
}

struct NoteEditor: View {
    let key: String
    @State var text: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                if let e = Entry.of(key) { T(e.title, 17, .bold, ja: true).lineLimit(2) }
                // 键盘弹出时编辑区自动变矮，写到哪里都看得见
                TextEditor(text: $text).focused($focus).font(.system(size: 17)).scrollContentBackground(.hidden)
                    .padding(10).background(C.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("笔记内容")
            }
            .padding(17).background(C.bg.ignoresSafeArea())
            .navigationTitle("笔记").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") { store.rec.setNote(key, text); dismiss() } }
            }
            .onAppear { focus = true }
        }
    }
}

/// 答题页的顶栏和退出确认：返回、标题、收藏
struct SessionFrame: ViewModifier {
    let title: String
    let star: String?
    /// 有没有做过，没做过直接退出
    let dirty: Bool
    let onDrop: () -> Void
    @State private var ask = false
    @EnvironmentObject var nav: Nav

    func body(content: Content) -> some View {
        content
            .background(C.bg.ignoresSafeArea())
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline).navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { IconButton(icon: "chevron.left", label: "退出") { if dirty { ask = true } else { nav.back() } } }
                ToolbarItem(placement: .navigationBarTrailing) { if let star { StarButton(key: star) } }
            }
            .confirmationDialog("这组还没做完", isPresented: $ask, titleVisibility: .visible) {
                Button("保留进度，先退出") { nav.back() }
                Button("放弃这一组", role: .destructive) { onDrop(); nav.back() }
                Button("继续做", role: .cancel) {}
            } message: { Text("保留后下次从这一题接着做。") }
    }
}

/// 结果页上的几个数
struct Score: View {
    let ok: Int, all: Int, blank: Int, retries: Int
    var body: some View {
        VStack(spacing: 8) {
            T("\(ok) / \(all)", 36, .bold, C.primary)
            T("首次正确" + (all > 0 ? " \(ok * 100 / all)%" : ""), 14, .regular, C.sub)
            HStack(spacing: 24) {
                T("未答 \(blank)", 14, .medium, blank > 0 ? C.gold : C.sub)
                T("重试 \(retries)", 14, .medium, C.sub)
            }
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}
