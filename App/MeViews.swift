import SwiftUI

/// 我的：日历、学习记录、计划、笔记和设置
struct MeView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @AppStorage("book") private var book = N2Kind.word

    var body: some View {
        let m = store.n2, srs = store.srs, today = srs.today(), all = store.rec.total, now = store.rec.day(Srs.key(Date()))
        RootPage(title: "我的学习", pushed: false) { IconButton(icon: "magnifyingglass", label: "搜索", color: C.primary) { nav.go(.search) } } content: {
            CalendarCard()
            Section("今天") {
                numbers([("新学单词", "\(m.learnedToday(.word))"), ("新学语法", "\(m.learnedToday(.grammar))"), ("过关课程", "\(now.lesson)")])
                numbers([("做题", "\(today[0])"), ("正确率", today[0] == 0 ? "—" : "\(today[1] * 100 / today[0])%"), ("连续天数", "\(srs.streak())")])
            }
            Section("累计") {
                numbers([("做题", "\(srs.totalAnswered())"), ("学过单词", "\(m.learned(.word))"), ("学过语法", "\(m.learned(.grammar))")])
                numbers([("过关课程", "\(store.progress.done.count)"), ("基础已掌握", "\(srs.mastered().count)"), ("N2 记牢", "\(m.solid(.word) + m.solid(.grammar))")])
                T("从 \(store.rec.since) 起另外按天记录新学：单词 \(all.word)、语法 \(all.grammar)、课程 \(all.lesson)。做题数是作答次数，包括重考。", 13, .regular, C.sub).padding(.top, 4)
            }
            Rows {
                RowItem(icon: "slider.horizontal.3", .red, title: "每日计划", sub: "单词 \(m.perDay(.word)) 个 · 语法 \(m.perDay(.grammar)) 条") { nav.go(.plan) }
                RowItem(icon: "star", .amber, title: "收藏", sub: "\(store.rec.stars.count) 条") { nav.go(.review(.star)) }
                RowItem(icon: "square.and.pencil", .purple, title: "笔记", sub: "\(store.rec.notes.count) 条") { nav.go(.notes) }
                RowItem(icon: "books.vertical", .teal, title: "我的词书", sub: "正在学 \(book.book)") { nav.go(.shelf) }
                RowItem(icon: "speaker.wave.2", .blue, title: "发音设置", sub: "自动朗读、重播次数") { nav.go(.voice) }
                RowItem(icon: "book", .teal, title: "速查", sub: "规则、单词表和语法表") { nav.go(.ref) }
                RowItem(icon: "brain", .pink, title: "记忆原理", sub: "复习时间怎么算，依据是什么") { nav.go(.memory) }
                RowItem(icon: "info.circle", .purple, title: "版本与授权", sub: "v\(AboutView.version)") { nav.go(.about) }
            }
        }
    }

    private func numbers(_ xs: [(String, String)]) -> some View {
        Adaptive(gap: 0) {
            ForEach(xs, id: \.0) { x in
                VStack(spacing: 3) { T(x.1, 21, .semibold); T(x.0, 13, .regular, C.sub) }.frame(maxWidth: .infinity, minHeight: 52)
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(x.0) \(x.1)")
            }
        }
    }
}

/// 一个月的学习日历，点某天看当天做了什么
private struct CalendarCard: View {
    @EnvironmentObject var store: Store
    @State private var back = 0
    @State private var picked = Srs.key(Date())
    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; return c }()

    var body: some View {
        let month = cal.date(byAdding: .month, value: -back, to: cal.date(from: cal.dateComponents([.year, .month], from: Date()))!)!
        let c = cal.dateComponents([.year, .month], from: month), n = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) + 5) % 7, today = Srs.key(Date())
        VStack(spacing: 6) {
            HStack {
                IconButton(icon: "chevron.left", label: "上个月", color: C.sub) { back += 1 }
                Spacer()
                T("\(String(c.year!)) 年 \(c.month!) 月", 16, .bold)
                Spacer()
                IconButton(icon: "chevron.right", label: "下个月", color: back == 0 ? C.line : C.sub) { back -= 1 }.disabled(back == 0)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { Text($0).font(.system(size: 12)).foregroundColor(C.sub).accessibilityHidden(true) }
                ForEach(0..<lead, id: \.self) { i in Color.clear.frame(height: 1).id("x\(i)") }
                ForEach(1...n, id: \.self) { d in
                    let key = String(format: "%04d-%02d-%02d", c.year!, c.month!, d), did = store.srs.days[key]?[0] ?? 0
                    Button { picked = key } label: {
                        Text("\(d)").font(.system(size: 15, weight: did > 0 || key == today ? .semibold : .regular))
                            .foregroundColor(key == today ? .white : did > 0 ? C.primary : C.text)
                            .frame(width: 34, height: 34)
                            .background(key == today ? C.fill : did > 0 ? C.soft : .clear, in: Circle())
                            .overlay(Circle().stroke(key == picked ? C.text : .clear, lineWidth: 1.5))
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(Press()).accessibilityLabel("\(c.month!) 月 \(d) 日，" + (did > 0 ? "做题 \(did)" : "没有记录")).accessibilityAddTraits(key == picked ? .isSelected : [])
                }
            }
            T(summary, 13, .regular, C.sub).frame(maxWidth: .infinity, alignment: .leading)
        }
        .card(12)
    }

    /// 选中那天做了什么
    private var summary: String {
        let d = store.srs.days[picked] ?? [0, 0], x = store.rec.day(picked)
        let name = picked == Srs.key(Date()) ? "今天" : picked
        let quiz = d[0] == 0 ? "没有做题" : "做题 \(d[0])，答对 \(d[1])"
        let new = x == DayLog() ? "" : "；新学单词 \(x.word)、语法 \(x.grammar)、过关 \(x.lesson) 课"
        return "\(name)：\(quiz)\(new)"
    }
}

struct VoiceView: View {
    @AppStorage(VoicePrefs.auto) private var auto = false
    @AppStorage(VoicePrefs.times) private var times = 1
    var body: some View {
        Page(title: "发音设置") {
            Section("自动朗读") {
                Toggle(isOn: $auto) { T("揭开意思或答完题后自动读", 16) }.tint(C.fill)
                T("关闭时要自己点朗读。读音题和填空题在作答前都不会读出来。", 13, .regular, C.sub)
            }
            Section("每次读几遍") { Flow { ForEach(1...3, id: \.self) { n in Chip(text: "\(n) 遍", on: max(times, 1) == n) { times = n } } } }
            Section("试听") {
                let i = Particles.items[0]
                ExampleLine(s: i.marked, zh: i.zh)
                T("单词和变形用 VOICEVOX:No.7，例句用 VOICEVOX:玄野武宏。没有录音的内容用系统日语语音。", 13, .regular, C.sub)
            }
        }
        .onDisappear { Tts.stop() }
    }
}

struct AboutView: View {
    static var version: String { info("CFBundleShortVersionString") }
    private static func info(_ k: String) -> String { Bundle.main.infoDictionary?[k] as? String ?? "" }
    var body: some View {
        Page(title: "版本与授权") {
            Section("变形助词通") {
                KV(k: "版本", v: "\(Self.version)（\(Self.info("CFBundleVersion"))）")
                KV(k: "词表", v: "\(N2.words.count) 个单词 · \(N2.grammar.count) 条语法")
                if let v = VoicePack.shared { KV(k: "录音", v: "\(v.count) 条") }
                T("全部内容离线可用，学习记录只存在这台设备上。", 13, .regular, C.sub)
            }
            Section("内容来源") {
                T("部分例句来自或改编自 Tatoeba（tatoeba.org），CC BY 2.0 FR，译文转成了简体；其余是自编句子和真题原句。", 14)
                T("朗读音频由语音合成软件 VOICEVOX 生成。单词和变形 VOICEVOX:No.7，例句 VOICEVOX:玄野武宏。", 14)
                T("N2 复习间隔用 FSRS-6，公式和默认参数来自 py-fsrs（MIT，© 2022 Open Spaced Repetition）。", 14)
            }
        }
    }
}
