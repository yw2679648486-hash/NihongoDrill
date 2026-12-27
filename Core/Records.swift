import Foundation

/// 带版本号的存档文件：原子写入；读不懂或来自更新版本时先留一份副本，不直接盖掉
struct JsonFile<T: Codable> {
    let url: URL
    let version: Int
    private struct Box: Codable { var version: Int, data: T }
    private struct Head: Codable { var version: Int }

    func load() -> T? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        if let h = try? JSONDecoder().decode(Head.self, from: raw), h.version <= version, let b = try? JSONDecoder().decode(Box.self, from: raw) { return b.data }
        var bad = url.deletingPathExtension().appendingPathExtension("bad.json"), n = 1
        // 每次损坏各留一份，前一份也不盖掉
        while FileManager.default.fileExists(atPath: bad.path) { n += 1; bad = url.deletingPathExtension().appendingPathExtension("bad\(n).json") }
        try? FileManager.default.copyItem(at: url, to: bad)
        return nil
    }

    func save(_ t: T) {
        let e = JSONEncoder()
        e.outputFormatting = .sortedKeys
        if let d = try? e.encode(Box(version: version, data: t)) { try? d.write(to: url, options: .atomic) }
    }
}

/// N2 错题：只是索引，和 FSRS 的复习安排互不影响；答对后仍留着可以回查
struct N2Miss: Codable, Equatable {
    enum From: String, Codable, CaseIterable { case learn = "新学", review = "复习", drill = "专项" }
    var times = 0
    var last: Int64 = 0
    var choice: String?
    var from = From.learn
    var fixed: Int64?
}

struct NoteText: Codable, Equatable { var text: String, time: Int64 }

/// 每天新学了多少；做题数在 Srs 里
struct DayLog: Codable, Equatable { var word = 0, grammar = 0, lesson = 0 }

/// 2.0 新增的记录：收藏、笔记、N2 错题索引、每天新学的条目
///
/// 收藏和笔记的键带命名空间：n2:条目 id、v:动词、a:形容词、p:助词、s:助词例句、k:敬语原词、l:课堂步骤、q:题目 id
final class Records {
    private struct File: Codable {
        var since: String
        var stars: [String: Int64] = [:]
        var notes: [String: NoteText] = [:]
        var misses: [String: N2Miss] = [:]
        var days: [String: DayLog] = [:]
        /// 还没结束的会话里已经记过分的题次
        var claims: [String: Set<String>] = [:]
    }

    private var f: File
    private let file: JsonFile<File>
    var changed: () -> Void = {}

    init(_ url: URL) {
        file = JsonFile(url: url, version: 1)
        if let old = file.load() { f = old } else {
            f = File(since: Srs.key(Date()))
            file.save(f)
        }
    }

    private func save() { file.save(f); changed() }

    /// 从哪天开始统计新学条目
    var since: String { f.since }

    // —— 防重：同一会话同一题次只记一次 ——

    /// 第一次返回 true；先落盘再计分，中途退出最多少记一次，不会重复记
    func claim(_ session: String, _ what: String) -> Bool {
        guard f.claims[session, default: []].insert(what).inserted else { return false }
        file.save(f)
        return true
    }

    /// 会话结束或放弃后不再需要
    func release(_ session: String) { if f.claims.removeValue(forKey: session) != nil { file.save(f) } }

    // —— 收藏和笔记 ——

    func starred(_ key: String) -> Bool { f.stars[key] != nil }
    func star(_ key: String, _ on: Bool, now: Int64 = nowMs()) { f.stars[key] = on ? f.stars[key] ?? now : nil; save() }
    func note(_ key: String) -> String { f.notes[key]?.text ?? "" }
    func setNote(_ key: String, _ text: String, now: Int64 = nowMs()) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t == note(key) { return }
        f.notes[key] = t.isEmpty ? nil : NoteText(text: t, time: now)
        save()
    }
    /// 最近的在前
    var stars: [String] { f.stars.sorted { ($0.value, $0.key) > ($1.value, $1.key) }.map(\.key) }
    var notes: [String] { f.notes.sorted { ($0.value.time, $0.key) > ($1.value.time, $1.key) }.map(\.key) }

    // —— N2 错题索引 ——

    /// id 是题目 id（n2|条目|题型）。本组里的重考不算新的一次错，也不算纠正
    func n2Answer(_ id: String, ok: Bool, choice: String?, from: N2Miss.From, retry: Bool, now: Int64 = nowMs()) {
        if retry { return }
        if ok {
            guard f.misses[id] != nil, f.misses[id]!.fixed == nil else { return }
            f.misses[id]!.fixed = now
        } else {
            var m = f.misses[id] ?? N2Miss()
            m.times += 1; m.last = now; m.choice = choice; m.from = from; m.fixed = nil
            f.misses[id] = m
        }
        save()
    }

    func removeMiss(_ id: String) { f.misses[id] = nil; save() }
    func miss(_ id: String) -> N2Miss? { f.misses[id] }
    /// fixed 为真＝已经纠正的；最近错的在前
    func misses(fixed: Bool) -> [(id: String, miss: N2Miss)] {
        f.misses.filter { ($0.value.fixed != nil) == fixed }.sorted { ($0.value.last, $0.key) > ($1.value.last, $1.key) }.map { ($0.key, $0.value) }
    }

    // —— 新学条目 ——

    func learned(_ edit: (inout DayLog) -> Void, day: String = Srs.key(Date())) { edit(&f.days[day, default: DayLog()]); save() }
    func day(_ key: String) -> DayLog { f.days[key] ?? DayLog() }
    var total: DayLog { f.days.values.reduce(into: DayLog()) { $0.word += $1.word; $0.grammar += $1.grammar; $0.lesson += $1.lesson } }
}

/// 没做完的练习和 N2 学习，退出或重启后接着来
final class Drafts {
    private struct File: Codable { var quiz: [String: Session.Saved] = [:], n2: [String: N2Session.Saved] = [:] }
    private var f: File
    private let file: JsonFile<File>
    private let rec: Records
    static let limit = 8

    init(_ url: URL, _ rec: Records) {
        file = JsonFile(url: url, version: 1)
        self.rec = rec
        f = file.load() ?? File()
    }

    func quiz(_ slot: String) -> Session.Saved? { f.quiz[slot] }
    func n2(_ slot: String) -> N2Session.Saved? { f.n2[slot] }
    /// 最近的在前
    var all: [Session.Saved] { f.quiz.values.sorted { ($0.time, $0.id) > ($1.time, $1.id) } }

    func put(_ s: Session.Saved) {
        f.quiz[s.spec.slot] = s
        // 太多时放弃最早的
        for old in all.dropFirst(Drafts.limit) { rec.release(old.id); f.quiz[old.spec.slot] = nil }
        file.save(f)
    }
    func put(_ s: N2Session.Saved) { f.n2[s.slot] = s; file.save(f) }

    func dropQuiz(_ slot: String) {
        guard let s = f.quiz.removeValue(forKey: slot) else { return }
        file.save(f)
        rec.release(s.id)
    }
    func dropN2(_ slot: String) {
        guard let s = f.n2.removeValue(forKey: slot) else { return }
        file.save(f)
        rec.release(s.id)
    }
}

/// 作答用时：切到后台的时间不算
struct Clock {
    private var kept: Double
    private var since: Date?
    init(_ kept: Double = 0) { self.kept = kept; since = Date() }
    var seconds: Double { kept + (since.map { Date().timeIntervalSince($0) } ?? 0) }
    mutating func pause() { kept = seconds; since = nil }
    mutating func resume() { if since == nil { since = Date() } }
}
