import SwiftUI

/// 首屏只回答：上次学到哪，今天做什么
struct HomeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        let p = store.progress, srs = store.srs
        let resume = p.resume(p.lastTrack)
        let lesson = resume?.lesson ?? p.nextIn(p.lastTrack) ?? Track.allCases.lazy.compactMap { p.nextIn($0) }.first
        let due = srs.due().count, today = srs.today()
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 9) {
                    T("あ", 20, .bold, .white, ja: true).frame(width: 34, height: 34)
                        .background(Color(UIColor(rgb: 0xCE542D)), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityHidden(true)
                    T("变形助词通", 16, .bold)
                }
                T("今天，学会一个用法", 26, .bold).padding(.top, 22).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                T("已完成 \(p.done.count) / \(Course.all.count) 课", 14, .regular, C.sub)

                Hero(lesson: lesson, resume: resume?.step).padding(.top, 18)

                T("接下来", 18, .bold).padding(.top, 24).padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                if due > 0 {
                    RowItem(icon: "clock.arrow.circlepath", title: "错题到期复习", sub: "\(due) 道题到了复习时间，现在复习记得最牢", warm: true) {
                        nav.go(.quiz(QuizSpec(topics: Topic.allCases, count: min(due, 30), mode: .REVIEW)))
                    }
                }
                RowItem(icon: "graduationcap", title: "N2 单词和语法", sub: n2Line, warm: n2Due > 0) { nav.open(.n2) }
                if !p.helped.isEmpty {
                    RowItem(icon: "lightbulb", title: "课堂回练", sub: "\(p.helped.count) 个知识点看过提示，独立答对后移出", warm: true) { nav.go(.rehearse) }
                }
                RowItem(icon: "checkmark", title: "自由练习", sub: "选题量、范围和模式，做一组题") { nav.go(.practice) }

                HStack(alignment: .top, spacing: 10) {
                    stat("今日做题", "\(today[0])")
                    stat("今日正确率", today[0] == 0 ? "-" : "\(today[1] * 100 / today[0])%")
                    stat("连续天数", "\(srs.streak())")
                }
                .padding(.top, 18)
                T("v\(version) · 累计做题 \(srs.totalAnswered()) · 已掌握 \(srs.mastered().count) 题", 12, .regular, C.sub)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 14)
            }
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .background(C.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var n2Due: Int { N2Kind.allCases.reduce(0) { $0 + store.n2.dueCount($1) } }
    private var n2Line: String {
        let m = store.n2, new = "今天还可学 \(m.leftToday(.word)) 个词、\(m.leftToday(.grammar)) 条语法"
        return n2Due > 0 ? "到期 \(n2Due) 个 · \(new)" : new
    }

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            T(value, 18, .bold)
            T(label, 12, .regular, C.sub).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(10)
        .background(C.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel("\(label) \(value)")
    }
}

/// 主卡：从断点恢复课程、当前任务和步数
private struct Hero: View {
    let lesson: Lesson?
    let resume: Int?
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    private let soft = Color(UIColor(rgb: 0xCFEBE1))

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let l = lesson {
                let steps = Classroom.steps(l, store.progress.done)
                HStack {
                    T("\(l.track.label) · 第 \(l.number) 课", 14, .regular, soft)
                    Spacer(minLength: 8)
                    Button { nav.open(.course) } label: { T("换线路", 14, .medium, soft).lineLimit(1).frame(minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(Press())
                }
                // 标题不压到右上角的太阳
                T(l.title, 26, .bold, .white).padding(.trailing, 60)
                T(resume.map { "第 \($0 + 1) / \(steps.count) 步 · \(steps[$0].kind.label)" } ?? "共 \(steps.count) 步 · \(l.sub)", 14, .regular, soft)
                    .padding(.top, 6).padding(.trailing, 90)
                Button { nav.go(.lesson(l.id)) } label: {
                    HStack(spacing: 8) {
                        T(resume == nil ? "开始学习" : "继续学习", 16, .bold, Color(UIColor(rgb: 0x124C44)))
                        Image(systemName: "arrow.right").font(.system(size: 16, weight: .semibold)).foregroundColor(Color(UIColor(rgb: 0x124C44)))
                    }
                    .padding(.horizontal, 20).frame(minHeight: 50)
                    .background(Color(UIColor(rgb: 0xFFF9EC)), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(Press()).padding(.top, 38)
            } else {
                T("全部课程都学完了 🎉", 24, .bold, .white)
                T("可以去复习，或在课程里重温任意一课。", 14, .regular, soft).padding(.top, 6).padding(.bottom, 60)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 22)
        .background(MountainArt().accessibilityHidden(true))
        .background(C.hero)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// 首页主卡背景：原创矢量山景，按卡片宽度缩放、贴底
struct MountainArt: View {
    private static let shapes: [(Path, UInt32)] = [
        (svg("M95 234Q180 202 262 108L302 148 336 133 380 161V250Z"), 0x659C86),
        (svg("M229 144l33-36 35 36-23-11 2 9-15-12-15 13 1-9Z"), 0xF3E9D4),
        (svg("M94 234Q181 198 222 192T366 145V250Z"), 0x337768),
        (svg("M140 238Q254 211 360 166V240Z"), 0x0A443F),
    ]
    private static let tree = svg("M0-55L-11-29H-6L-16-11H-10L-20 5H20L10-11H16L6-29H11Z")
    private static let clouds = svg("M220 70h48m30 11h51m-87-20h23")

    var body: some View {
        Canvas { g, size in
            let s = size.width / 360
            g.translateBy(x: 0, y: size.height - 234 * s)
            g.scaleBy(x: s, y: s)
            func col(_ c: UInt32) -> GraphicsContext.Shading { .color(Color(UIColor(rgb: c))) }
            g.fill(Path(ellipseIn: CGRect(x: 266, y: 58, width: 68, height: 68)), with: col(0xFA9364))
            g.stroke(Self.clouds, with: .color(Color(UIColor(rgb: 0xFFE4BB)).opacity(0.55)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            for (p, c) in Self.shapes { g.fill(p, with: col(c)) }
            for (i, x) in [243.0, 267, 276, 326, 343, 356].enumerated() {
                let k = Double(i % 3 + 3) / 5
                g.fill(Self.tree.applying(CGAffineTransform(translationX: x, y: 212 - Double(i) * 6).scaledBy(x: k, y: k)), with: col(0x0A443F))
            }
        }
    }

    /// 只支持这张图用到的路径命令：M L H V Q T Z 和 m l h
    static func svg(_ d: String) -> Path {
        var toks: [String] = [], cur = ""
        for c in d {
            if c.isLetter { if !cur.isEmpty { toks.append(cur); cur = "" }; toks.append(String(c)); continue }
            if c == " " || c == "-" { if !cur.isEmpty { toks.append(cur); cur = "" }; if c == "-" { cur = "-" }; continue }
            cur.append(c)
        }
        if !cur.isEmpty { toks.append(cur) }
        var p = Path(), i = 0, cmd = "", at = CGPoint.zero, ctrl = CGPoint.zero
        func n() -> CGFloat { defer { i += 1 }; return CGFloat(Double(toks[i])!) }
        while i < toks.count {
            if Double(toks[i]) == nil { cmd = toks[i]; i += 1 }
            switch cmd {
            case "M": at = CGPoint(x: n(), y: n()); p.move(to: at); cmd = "L"
            case "m": at = CGPoint(x: at.x + n(), y: at.y + n()); p.move(to: at); cmd = "l"
            case "L": at = CGPoint(x: n(), y: n()); p.addLine(to: at)
            case "l": at = CGPoint(x: at.x + n(), y: at.y + n()); p.addLine(to: at)
            case "H": at.x = n(); p.addLine(to: at)
            case "h": at.x += n(); p.addLine(to: at)
            case "V": at.y = n(); p.addLine(to: at)
            case "Q": ctrl = CGPoint(x: n(), y: n()); at = CGPoint(x: n(), y: n()); p.addQuadCurve(to: at, control: ctrl)
            case "T": ctrl = CGPoint(x: 2 * at.x - ctrl.x, y: 2 * at.y - ctrl.y); at = CGPoint(x: n(), y: n()); p.addQuadCurve(to: at, control: ctrl)
            default: p.closeSubpath()
            }
        }
        return p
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

    var body: some View {
        let done = store.progress.done.count
        let learned = scope ?? (done > 0)
        Page(title: "自由练习") {
            T("练习内容（可多选）", 14, .bold)
            Flow { ForEach(Topic.allCases, id: \.self) { t in
                Chip(text: t.label, on: topics.contains(t)) {
                    if !topics.contains(t) { topics.insert(t) } else if topics.count > 1 { topics.remove(t) }
                }
            } }
            T("出题范围", 14, .bold).padding(.top, 8)
            Flow {
                Chip(text: "只出学过的（\(done) 课）", on: learned) { scope = true }
                Chip(text: "全部内容", on: !learned) { scope = false }
            }
            T("范围只限制新题，到期的错题照常复习。", 13, .regular, C.sub)
            T("题量", 14, .bold).padding(.top, 8)
            Flow { ForEach([10, 15, 20, 30], id: \.self) { n in Chip(text: "\(n) 题", on: count == n) { count = n } } }
            T("出题方式", 14, .bold).padding(.top, 8)
            Flow { ForEach(Mode.allCases, id: \.self) { m in Chip(text: m.label, on: mode == m) { mode = m } } }
            PrimaryButton("开始") {
                nav.replace(.quiz(QuizSpec(topics: Topic.allCases.filter(topics.contains), count: count, mode: mode, learnedOnly: learned)))
            }
            .padding(.top, 16)
        }
    }
}
