import Foundation

enum Mode: String, CaseIterable {
    case MIXED = "新题＋到期错题", REVIEW = "只复习错题", NEW = "只做新题"
    var label: String { rawValue }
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
final class Session {
    private let srs: Srs
    private let rnd: KRandom
    /// (题, 是否为重考)
    private(set) var queue: [(q: Question, retry: Bool)] = []
    private(set) var answers: [Answer] = []
    private(set) var index = 0
    private var retryCount: [String: Int] = [:]

    /// lesson 不为空＝课后小测：只出这一课的题，不混错题
    init(_ srs: Srs, topics: [Topic], count: Int, mode: Mode, onlyParticle: String? = nil, scope: Scope? = nil,
         lesson: Lesson? = nil, rnd: KRandom = KRandom()) {
        self.srs = srs
        self.rnd = rnd
        let qs = lesson.map { Session.lessonQuiz($0, count, rnd) }
            ?? Session.practice(srs, topics, count, mode, onlyParticle, scope, rnd)
        queue = qs.map { ($0, false) }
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

    var current: Question? { queue.at(index)?.q }
    var isRetry: Bool { queue.at(index)?.retry ?? false }
    var finished: Bool { index >= queue.count }
    /// 当前题位是否已经提交过
    var currentAnswered: Bool { answers.count > index }

    /// 每个题位只在第一次提交时写入错题本；刷新、回看、重复点击都不会再写
    func answer(_ chosen: Int, _ seconds: Double) {
        if finished || currentAnswered { return }
        let (q, retry) = queue[index]
        let a = Answer(q: q, chosen: chosen, seconds: seconds, retry: retry)
        answers.append(a)
        if a.ok { srs.onCorrect(q.id, seconds); return }
        srs.onWrong(q.id, q.options[chosen].text)
        retryCount[q.id, default: 0] += 1
        if retryCount[q.id]! <= 2 {
            queue.insert((QuestionFactory.build(q.id, rnd) ?? q, true), at: min(queue.count, index + 4))
        }
    }

    func next() { if currentAnswered { index += 1 } }

    static func topicOf(_ id: String) -> Topic {
        switch id.before("|") {
        case "v": return .VERB
        case "a": return .ADJ
        case "p": return .PARTICLE
        default: return .KEIGO
        }
    }
}
