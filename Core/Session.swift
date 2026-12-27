import Foundation

enum Mode: String, CaseIterable, Codable {
    case MIXED = "新题＋到期错题", REVIEW = "只复习错题", NEW = "只做新题"
    var label: String { rawValue }
}

/// 什么时候看解析
enum Feedback: String, CaseIterable, Codable {
    case now = "做一题看一题", end = "整组做完再看"
    var label: String { rawValue }
}

/// 一组题怎么出
struct QuizSpec: Hashable, Codable {
    var topics: [Topic]
    var count: Int
    var mode = Mode.NEW
    var only: String?
    var lessonId: String?
    var learnedOnly = false
    var feedback = Feedback.now
    /// 指定题目（专项、错题重练、练同类），按这里的顺序出
    var ids: [String]?
    var name: String?
    /// 专项的抽题条件，「再来一组」时重新抽
    var draw: Draw?
    var key = UUID()

    static func lesson(_ l: Lesson) -> QuizSpec { QuizSpec(topics: [l.track.topic], count: Course.quizSize, lessonId: l.id) }
    static func review(_ n: Int) -> QuizSpec { QuizSpec(topics: Topic.allCases, count: min(n, 40), mode: .REVIEW) }
    static func fixed(_ ids: [String], _ name: String, _ feedback: Feedback = .now) -> QuizSpec {
        QuizSpec(topics: [], count: ids.count, feedback: feedback, ids: ids, name: name)
    }

    /// 没做完时存在哪一格：小测按课、到期复习固定一格，其余每组单独存
    var slot: String { lessonId.map { "lesson:\($0)" } ?? (mode == .REVIEW && name == nil ? "review" : key.uuidString) }
    var title: String { lessonId.flatMap { Course.byId[$0] }.map { "小测：\($0.title)" } ?? name ?? (mode == .REVIEW ? "到期错题复习" : "自由练习") }
}

struct Answer {
    let q: Question
    let chosen: Int
    let seconds: Double
    let retry: Bool
    var ok: Bool { chosen == q.answer }
}

/// 一组练习：
///  - 到期错题与新题交错排列（interleaving），而不是集中在开头
///  - 本组内答错的题，隔 3 题后换选项顺序再考一次，直到答对（最多重考 2 次）
///  - 整组做完再看的，交卷前可以跳过、标记、改答案，交卷时才计分
final class Session {
    /// 题目和选项顺序在开始时就定下来；作答状态一起存，退出后能原样恢复
    struct Slot: Codable {
        var q: Question
        var retry = false
        var chosen: Int?
        var seconds = 0.0
        var marked = false
        var hinted = false
        var ok: Bool { chosen == q.answer }
    }
    struct Saved: Codable {
        var id: String, spec: QuizSpec, queue: [Slot], index: Int, submitted: Bool, retries: [String: Int], time: Int64
        var answered: Int { queue.filter { $0.chosen != nil }.count }
    }

    let id: String
    let spec: QuizSpec
    private let srs: Srs
    private let rec: Records?
    private let rnd: KRandom
    private(set) var queue: [Slot] = []
    private(set) var index = 0
    private(set) var submitted = false
    private var retryCount: [String: Int] = [:]
    private var written = Set<Int>()

    /// lesson 不为空＝课后小测：只出这一课的题，不混错题
    init(_ srs: Srs, topics: [Topic], count: Int, mode: Mode, onlyParticle: String? = nil, scope: Scope? = nil,
         lesson: Lesson? = nil, rnd: KRandom = KRandom()) {
        self.srs = srs
        self.rnd = rnd
        rec = nil
        id = UUID().uuidString
        spec = QuizSpec(topics: topics, count: count, mode: mode, only: onlyParticle, lessonId: lesson?.id, learnedOnly: scope != nil)
        let qs = lesson.map { Session.lessonQuiz($0, count, rnd) }
            ?? Session.practice(srs, topics, count, mode, onlyParticle, scope, rnd)
        queue = qs.map { Slot(q: $0) }
    }

    init(_ spec: QuizSpec, _ srs: Srs, _ rec: Records, scope: Scope, rnd: KRandom = KRandom()) {
        self.srs = srs; self.rec = rec; self.rnd = rnd; self.spec = spec
        id = UUID().uuidString
        let qs: [Question]
        if let ids = spec.ids { qs = Array(ids.lazy.compactMap { QuestionFactory.build($0, rnd) }.prefix(spec.count)) }
        else if let l = spec.lessonId.flatMap({ Course.byId[$0] }) { qs = Session.lessonQuiz(l, spec.count, rnd) }
        else { qs = Session.practice(srs, spec.topics, spec.count, spec.mode, spec.only, spec.learnedOnly ? scope : nil, rnd) }
        queue = qs.map { Slot(q: $0) }
    }

    init(_ s: Saved, _ srs: Srs, _ rec: Records) {
        self.srs = srs; self.rec = rec
        rnd = KRandom()
        id = s.id; spec = s.spec; queue = s.queue; index = s.index; submitted = s.submitted; retryCount = s.retries
    }

    /// seconds：当前这题已经看了多久
    func saved(seconds: Double) -> Saved {
        var q = queue
        if q.indices.contains(index), spec.feedback == .end || q[index].chosen == nil { q[index].seconds = seconds }
        return Saved(id: id, spec: spec, queue: q, index: index, submitted: submitted, retries: retryCount, time: nowMs())
    }

    private static func lessonQuiz(_ l: Lesson, _ count: Int, _ rnd: KRandom) -> [Question] {
        var qs: [Question] = [], used = Set<String>(), tries = 0
        while qs.count < count && tries < 200 {
            tries += 1
            guard let id = l.gen(rnd), !used.contains(id), let q = QuestionFactory.build(id, rnd) else { continue }
            qs.append(q)
            used.insert(id)
        }
        return qs
    }

    private static func practice(_ srs: Srs, _ topics: [Topic], _ count: Int, _ mode: Mode, _ only: String?, _ scope: Scope?, _ rnd: KRandom) -> [Question] {
        let due = srs.due().filter { topics.contains(topicOf($0.id)) && (only == nil || $0.id.hasPrefix("p|\(only!).")) }
        let n: Int
        switch mode {
        case .REVIEW: n = min(due.count, count)
        case .NEW: n = 0
        case .MIXED: n = min(due.count, Int((Double(count) * 0.4).rounded(.up)))
        }
        let reviews = due.take(n).compactMap { QuestionFactory.build($0.id, rnd) }
        var used = Set(reviews.map(\.id))
        var fresh: [Question] = []
        if mode != .REVIEW {
            var i = 0
            while fresh.count < count - reviews.count && i < count * 4 {
                if let q = QuestionFactory.random(topics[i % topics.count], used: used, rnd, only: only, scope: scope) {
                    fresh.append(q)
                    used.insert(q.id)
                }
                i += 1
            }
            fresh = fresh.shuffled(rnd)
        }
        // 交错：把复习题均匀插进新题里
        if !reviews.isEmpty {
            let step = Double(fresh.count + reviews.count) / Double(reviews.count)
            for (k, q) in reviews.enumerated() { fresh.insert(q, at: min(fresh.count, Int(Double(k) * step))) }
        }
        return fresh
    }

    var slot: Slot? { queue.at(index) }
    var current: Question? { finished ? nil : slot?.q }
    var isRetry: Bool { slot?.retry ?? false }
    var finished: Bool { spec.feedback == .end ? submitted : index >= queue.count }
    /// 当前题位是否已经提交过
    var currentAnswered: Bool { slot?.chosen != nil }
    var answers: [Answer] { queue.compactMap { s in s.chosen.map { Answer(q: s.q, chosen: $0, seconds: s.seconds, retry: s.retry) } } }
    /// 首次作答（不含当场重考）
    var first: [Slot] { queue.filter { !$0.retry } }

    /// 每个题位只在第一次提交时写入错题本；刷新、回看、重复点击都不会再写
    func answer(_ chosen: Int, _ seconds: Double) {
        guard !finished, queue.indices.contains(index), queue[index].q.options.indices.contains(chosen) else { return }
        if spec.feedback == .end {
            queue[index].chosen = chosen
            queue[index].seconds = seconds
            return
        }
        if currentAnswered { return }
        queue[index].chosen = chosen
        queue[index].seconds = seconds
        write(index)
        let s = queue[index]
        if s.ok { return }
        retryCount[s.q.id, default: 0] += 1
        if retryCount[s.q.id]! <= 2 {
            queue.insert(Slot(q: QuestionFactory.build(s.q.id, rnd) ?? s.q, retry: true), at: min(queue.count, index + 4))
        }
    }

    /// 计分：基础题写错题本，N2 题只写练习数和错题索引
    private func write(_ i: Int) {
        let s = queue[i]
        guard let c = s.chosen, written.insert(i).inserted, rec?.claim(id, "\(i)") ?? true else { return }
        if s.q.topic.n2 {
            srs.count(s.ok)
            rec?.n2Answer(s.q.id, ok: s.ok, choice: s.q.options[c].text, from: .drill, retry: s.retry)
        } else if s.ok { srs.onCorrect(s.q.id, s.seconds) } else { srs.onWrong(s.q.id, s.q.options[c].text) }
    }

    func hint() { if queue.indices.contains(index) { queue[index].hinted = true } }

    func next() { if spec.feedback == .now && currentAnswered { index += 1 } }

    // —— 整组做完再看 ——

    /// 跳到某一题；seconds 是离开的这题累计看了多久
    func go(_ i: Int, seconds: Double) {
        guard spec.feedback == .end, !submitted, queue.indices.contains(i) else { return }
        queue[index].seconds = seconds
        index = i
    }

    func mark() { if queue.indices.contains(index) { queue[index].marked.toggle() } }
    var blank: Int { queue.filter { $0.chosen == nil }.count }

    /// 交卷；没答的不计分，也不进错题本
    func submit() {
        guard spec.feedback == .end, !submitted else { return }
        submitted = true
        for i in queue.indices { write(i) }
    }

    static func topicOf(_ id: String) -> Topic {
        switch id.before("|") {
        case "v": return .VERB
        case "a": return .ADJ
        case "p": return .PARTICLE
        case "n2": return id.hasPrefix("n2|w|") ? .WORD : .GRAMMAR
        default: return .KEIGO
        }
    }
}
