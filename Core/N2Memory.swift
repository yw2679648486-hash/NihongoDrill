import Foundation

/// 一个单词或一条语法的记忆状态；日期都是本地日历的第几天
struct N2Card: Codable, Equatable {
    var s: Double, d: Double
    var last: Int, due: Int, added: Int
    var reps = 1, lapses = 0
    /// 能稳定记住三周以上，算记牢
    var solid: Bool { s >= 21 }
}

final class N2Memory {
    private struct File: Codable { var cards: [String: N2Card]; var daily: [String: Int]?; var known: Bool? }

    private(set) var cards: [String: N2Card] = [:]
    private var daily: [String: Int] = [:]
    /// 是否也学 MOJi 里已经标为掌握的词
    private(set) var includeKnown = false
    private let url: URL
    var changed: () -> Void = {}
    /// 测试时可以固定
    var today: () -> Int = N2Memory.day
    var random: () -> Double = { Double.random(in: 0..<1) }

    static func day() -> Int {
        let c = Calendar(identifier: .gregorian)
        let d = c.dateComponents([.year, .month, .day], from: Date())
        var utc = c
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        return Int((utc.date(from: d)!.timeIntervalSince1970 / 86400).rounded())
    }

    init(_ url: URL) {
        self.url = url
        guard let data = try? Data(contentsOf: url) else { return }
        do {
            let f = try JSONDecoder().decode(File.self, from: data)
            cards = f.cards; daily = f.daily ?? [:]; includeKnown = f.known ?? false
        } catch {
            let bad = url.deletingPathExtension().appendingPathExtension("bad.json")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.copyItem(at: url, to: bad)
        }
    }

    private func save() {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        if let data = try? e.encode(File(cards: cards, daily: daily, known: includeKnown)) { try? data.write(to: url, options: .atomic) }
        changed()
    }

    // —— 每日量 ——

    func perDay(_ k: N2Kind) -> Int { daily[k.rawValue] ?? k.usual }
    func setPerDay(_ k: N2Kind, _ n: Int) { daily[k.rawValue] = n; save() }
    func setIncludeKnown(_ b: Bool) { includeKnown = b; save() }

    private func mine(_ k: N2Kind) -> [(id: String, card: N2Card)] { cards.filter { $0.key.hasPrefix(k.rawValue + "|") }.map { ($0.key, $0.value) } }
    func learnedToday(_ k: N2Kind) -> Int { let t = today(); return mine(k).filter { $0.card.added == t }.count }
    func leftToday(_ k: N2Kind) -> Int { min(max(perDay(k) - learnedToday(k), 0), queue(k).count) }

    // —— 取内容 ——

    /// 还没学过的，按学习顺序
    func queue(_ k: N2Kind) -> [N2Item] {
        N2.all(k).filter { i in
            if cards[i.id] != nil { return false }
            if case .word(let w) = i { return includeKnown || !w.known }
            return true
        }
    }

    func nextGroup(_ k: N2Kind) -> [N2Item] {
        let left = leftToday(k)
        return N2.pickGroup(queue(k), left > 0 ? min(left, k.group) : k.group)
    }

    /// 到期的，最容易忘的在前
    func due(_ k: N2Kind) -> [N2Item] {
        let t = today()
        return mine(k).filter { $0.card.due <= t }
            .map { ($0.id, Fsrs.recall($0.card.s, t - $0.card.last)) }
            .sorted { ($0.1, $0.0) < ($1.1, $1.0) }
            .compactMap { N2.item($0.0) }
    }

    func dueCount(_ k: N2Kind) -> Int { let t = today(); return mine(k).filter { $0.card.due <= t }.count }
    func learned(_ k: N2Kind) -> Int { mine(k).count }
    func solid(_ k: N2Kind) -> Int { mine(k).filter(\.card.solid).count }

    // —— 评分 ——

    func grade(_ id: String, _ g: Fsrs.Grade) {
        let t = today(), old = cards[id]
        let st = Fsrs.next(old.map { Fsrs.State(s: $0.s, d: $0.d) }, g, days: t - (old?.last ?? t))
        var c = old ?? N2Card(s: 0, d: 0, last: t, due: t, added: t, reps: 0)
        c.s = st.s; c.d = st.d; c.last = t
        c.due = t + Fsrs.fuzzed(Fsrs.interval(st.s), random())
        c.reps += 1
        if g == .again && old != nil { c.lapses += 1 }
        cards[id] = c
        save()
    }

    /// 重新当新内容学
    func forget(_ id: String) { cards[id] = nil; save() }
}

/// 一次学习或复习。
///  - 学新的：先逐个看卡片，再轮流用三种形式考；答错的隔几题再考，直到答对（连续再学习）
///  - 复习：每个考一次，第一次作答决定下次什么时候再来；答错的本次会再考
final class N2Session {
    enum Task { case teach(N2Item), ask(N2Item, N2Form, retry: Bool) }
    struct Result { let item: N2Item, grade: Fsrs.Grade }

    /// 存档：题目和选项顺序、选了什么、提示、用时都原样留着
    struct Saved: Codable {
        struct Step: Codable { var item: String, form: N2Form?, retry: Bool }
        struct Graded: Codable { var item: String, grade: Int }
        var id: String, kind: N2Kind, learning: Bool, items: [String], tasks: [Step], index: Int, question: Question?
        var results: [Graded], errors: [String: Int], claimed: Set<String>, answered: Bool, chosen: Int?, shown: Bool, hinted: Bool
        var firstOk: Int, firstAll: Int, retries: Int, seconds: Double, time: Int64
        var slot: String { N2Session.slot(kind, learning) }
    }
    static func slot(_ k: N2Kind, _ learning: Bool) -> String { "\(k.rawValue).\(learning ? "learn" : "review")" }

    private(set) var id = UUID().uuidString
    let kind: N2Kind
    let learning: Bool
    let items: [N2Item]
    private(set) var tasks: [Task] = []
    private(set) var index = 0
    private(set) var question: N2Question?
    private(set) var results: [Result] = []
    private let mem: N2Memory
    private let rnd: KRandom
    private var errors: [String: Int] = [:]
    private var claimed = Set<String>()
    private(set) var answered = false
    /// 选了哪个；作答后仍为空＝点了「不认识」
    private(set) var chosen: Int?
    /// 学习卡上是否已经揭开意思
    private(set) var shown = false
    private(set) var hinted = false
    /// 首次作答：答对几题、共几题；以及重考了几次
    private(set) var firstOk = 0, firstAll = 0, retries = 0
    private var rec: Records?
    /// 每次作答通知一次，用来算每天的做题数
    var counted: (Bool) -> Void = { _ in }

    static let reviewMax = 30

    init(_ mem: N2Memory, _ kind: N2Kind, learning: Bool, rec: Records? = nil, rnd: KRandom = KRandom()) {
        self.mem = mem; self.kind = kind; self.learning = learning; self.rnd = rnd; self.rec = rec
        items = learning ? mem.nextGroup(kind) : mem.due(kind).take(N2Session.reviewMax).shuffled(rnd)
        if learning {
            tasks = items.map(Task.teach)
            for r in 0..<3 { for i in items.shuffled(rnd) { if let f = N2.learnForms(i).at(r) { tasks.append(.ask(i, f, retry: false)) } } }
        } else {
            tasks = items.map { .ask($0, N2.reviewForm($0, mem.cards[$0.id]?.reps ?? 1), retry: false) }
        }
        load()
    }

    /// 词表换过、对不上时返回空，由调用方重新开始
    init?(_ s: Saved, _ mem: N2Memory, _ rec: Records) {
        let its = s.items.compactMap(N2.item)
        let ts = s.tasks.compactMap { t in N2.item(t.item).map { i in t.form.map { Task.ask(i, $0, retry: t.retry) } ?? .teach(i) } }
        let gs = s.results.compactMap { r in N2.item(r.item).flatMap { i in Fsrs.Grade(rawValue: r.grade).map { Result(item: i, grade: $0) } } }
        guard its.count == s.items.count, ts.count == s.tasks.count, gs.count == s.results.count, ts.indices.contains(s.index) else { return nil }
        self.mem = mem; self.rec = rec; rnd = KRandom()
        id = s.id; kind = s.kind; learning = s.learning; items = its; tasks = ts; index = s.index; results = gs
        errors = s.errors; claimed = s.claimed; firstOk = s.firstOk; firstAll = s.firstAll; retries = s.retries
        if case .ask = ts[s.index] {
            guard let q = s.question.flatMap(N2Question.init) else { return nil }
            question = q
        }
        answered = s.answered; chosen = s.chosen; shown = s.shown; hinted = s.hinted
    }

    func saved(seconds: Double) -> Saved {
        Saved(id: id, kind: kind, learning: learning, items: items.map(\.id), tasks: tasks.map {
            switch $0 {
            case .teach(let i): return .init(item: i.id, form: nil, retry: false)
            case .ask(let i, let f, let r): return .init(item: i.id, form: f, retry: r)
            }
        }, index: index, question: question.map(Question.init), results: results.map { .init(item: $0.item.id, grade: $0.grade.rawValue) },
              errors: errors, claimed: claimed, answered: answered, chosen: chosen, shown: shown, hinted: hinted,
              firstOk: firstOk, firstAll: firstAll, retries: retries, seconds: seconds, time: nowMs())
    }

    func show() { shown = true }
    func hint() { hinted = true }

    var current: Task? { tasks.at(index) }
    var finished: Bool { index >= tasks.count }

    private func load() {
        answered = false
        chosen = nil
        shown = false
        hinted = false
        if case .ask(let i, let f, _)? = current { question = N2.ask(i, f, rnd) } else { question = nil }
    }

    private func pending(_ id: String) -> Bool {
        tasks.dropFirst(index + 1).contains { if case .ask(let i, _, _) = $0 { return i.id == id } else { return false } }
    }

    private func finish(_ i: N2Item, _ g: Fsrs.Grade) {
        if results.contains(where: { $0.item == i }) { return }
        results.append(Result(item: i, grade: g))
        // 中途退出再回来，同一条也只推进一次
        guard rec?.claim(id, "g:\(i.id)") ?? true else { return }
        mem.grade(i.id, g)
        if learning { rec?.learned { if kind == .word { $0.word += 1 } else { $0.grammar += 1 } } }
    }

    /// 学习卡上点「我认识」：只留最难的一题验证，答对就直接排到较远的日期
    func claim() {
        guard case .teach(let i)? = current else { return }
        claimed.insert(i.id)
        var kept = false
        tasks = tasks.enumerated().reversed().filter { _, t in
            guard case .ask(let x, _, _) = t, x == i else { return true }
            defer { kept = true }
            return !kept
        }.reversed().map(\.element)
        next()
    }

    /// choice 为空＝点了「不认识」。返回是否答对；同一题只算一次
    @discardableResult
    func answer(_ choice: Int?, seconds: Double) -> Bool? {
        guard !answered, let q = question, case .ask(let i, let f, let retry)? = current else { return nil }
        answered = true
        chosen = choice
        let ok = choice == q.answer
        if rec?.claim(id, "\(index)") ?? true {
            counted(ok)
            rec?.n2Answer(q.id, ok: ok, choice: choice.map { q.options[$0].text }, from: learning ? .learn : .review, retry: retry)
        }
        if retry { retries += 1 } else { firstAll += 1; if ok { firstOk += 1 } }
        if !learning && !retry { finish(i, !ok ? .again : seconds > (kind == .word ? 15 : 30) ? .hard : .good) }
        if !ok {
            errors[i.id, default: 0] += 1
            if claimed.remove(i.id) != nil {
                // 其实不认识：三种形式都补上
                tasks.append(contentsOf: N2.learnForms(i).filter { $0 != f }.map { .ask(i, $0, retry: true) })
            }
            tasks.insert(.ask(i, f, retry: true), at: min(index + 4, tasks.count))
        }
        if learning && !pending(i.id) {
            let n = errors[i.id] ?? 0
            finish(i, claimed.contains(i.id) ? .easy : n == 0 ? .good : n < 3 ? .hard : .again)
        }
        return ok
    }

    func next() {
        if question != nil && !answered { return }
        if finished { return }
        index += 1
        load()
    }
}
