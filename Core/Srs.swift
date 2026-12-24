import Foundation

/// 错题卡片。调度思路（详见“记忆原理”页）：
///  - 答错 → 进入错题本，当场间隔几题后再考一次（连续再学习 successive relearning）
///  - 学习阶段：10 分钟 → 1 天 → 3 天；之后按 SM-2 的难度系数 ease 逐级扩大间隔（扩展间隔提取）
///  - 答题速度决定记忆质量：快速答对 q=5，正常 q=4，犹豫（>20 秒）q=3
///  - 复习时再答错（遗忘）→ 回到 10 分钟，ease 下降（越容易忘的题间隔越短）
///  - 间隔达到 30 天后再次答对 → 已掌握，移出错题本
struct Card: Codable, Identifiable {
    var id: String
    var step = 0
    var ease = 2.5
    var intervalMin = 10
    var due: Int64 = 0
    var lapses = 1
    var reviews = 0
    var added: Int64 = 0
    var lastWrong: Int64 = 0
    var mastered = false
    var lastChoice: String?

    // 存档字段名与安卓版 srs.json 相同
    enum CodingKeys: String, CodingKey {
        case id, step, ease, due, lapses, added
        case intervalMin = "iv", reviews = "rev", lastWrong = "lw", mastered = "m", lastChoice = "lc"
    }

    init(id: String, lapses: Int, added: Int64) { self.id = id; self.lapses = lapses; self.added = added }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ def: T) throws -> T { try c.decodeIfPresent(T.self, forKey: k) ?? def }
        id = try c.decode(String.self, forKey: .id)
        step = try get(.step, 0); ease = try get(.ease, 2.5); intervalMin = try get(.intervalMin, 10)
        due = try get(.due, 0); lapses = try get(.lapses, 1); reviews = try get(.reviews, 0)
        added = try get(.added, 0); lastWrong = try get(.lastWrong, 0); mastered = try get(.mastered, false)
        lastChoice = try c.decodeIfPresent(String.self, forKey: .lastChoice)
    }
}

func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

final class Srs {
    static let min: Int64 = 60_000
    static let dayMin = 24 * 60
    static let masterDays = 30

    private struct File: Codable { var cards: [Card]; var days: [String: [Int]]? }

    private(set) var cards: [String: Card] = [:]
    /// 每天的（做题数，答对数）
    private(set) var days: [String: [Int]] = [:]
    private let url: URL
    /// 数据变了就通知界面
    var changed: () -> Void = {}

    init(_ url: URL) {
        self.url = url
        guard let data = try? Data(contentsOf: url) else { return }
        do {
            let f = try JSONDecoder().decode(File.self, from: data)
            cards = Dictionary(f.cards.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
            days = (f.days ?? [:]).filter { $0.value.count == 2 }
        } catch {
            // 读不懂的存档留一份副本，避免被新存档直接盖掉
            let bad = url.deletingPathExtension().appendingPathExtension("bad.json")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.copyItem(at: url, to: bad)
        }
    }

    // —— 调度 ——

    func onWrong(_ id: String, _ choice: String?, now: Int64 = nowMs()) {
        var c = cards[id] ?? Card(id: id, lapses: 0, added: now)
        if c.reviews > 0 || c.lapses > 0 { c.ease = max(1.3, c.ease - 0.2) }
        c.lapses += 1
        c.step = 0
        c.intervalMin = 10
        c.due = now + 10 * Srs.min
        c.lastWrong = now
        c.mastered = false
        c.lastChoice = choice
        cards[id] = c
        log(false)
        save()
    }

    /// 返回是否改动了卡片（未到期的复习题答对不提前推进）
    @discardableResult
    func onCorrect(_ id: String, _ seconds: Double, now: Int64 = nowMs()) -> Bool {
        log(true)
        defer { save() }
        guard var c = cards[id], !c.mastered else { return false }
        if c.step >= 1 && now < c.due - 60 * Srs.min { return false }
        let q = seconds <= 8 ? 5.0 : seconds <= 20 ? 4.0 : 3.0
        c.ease = max(1.3, c.ease + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)))
        var next: Double
        switch c.step {
        case 0: next = Double(Srs.dayMin)
        case 1: next = 3 * Double(Srs.dayMin)
        default: next = Double(c.intervalMin) * c.ease * (q == 3 ? 0.8 : 1)
        }
        // 屡次遗忘的“顽固题”缩短间隔
        if c.lapses > 2 { next /= 1 + 0.15 * Double(c.lapses - 2) }
        next = max(next, c.step == 0 ? Double(Srs.dayMin) * 0.9 : Double(c.intervalMin))
        let wasLong = c.intervalMin >= Srs.masterDays * Srs.dayMin
        c.intervalMin = Int((next * Double.random(in: 0.9...1.1)).rounded())
        c.step += 1
        c.reviews += 1
        c.due = now + Int64(c.intervalMin) * Srs.min
        if wasLong { c.mastered = true }
        cards[id] = c
        return true
    }

    func remove(_ id: String) { cards[id] = nil; save() }

    func due(_ now: Int64 = nowMs()) -> [Card] { active().filter { $0.due <= now } }
    /// 按到期时间排序
    func active() -> [Card] { cards.values.filter { !$0.mastered }.sorted { ($0.due, $0.id) < ($1.due, $1.id) } }
    func mastered() -> [Card] { cards.values.filter(\.mastered).sorted { ($0.lastWrong, $0.id) > ($1.lastWrong, $1.id) } }

    // —— 统计 ——

    private static let calendar = Calendar(identifier: .gregorian)
    private static func key(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private func log(_ ok: Bool) {
        var d = today()
        d[0] += 1
        if ok { d[1] += 1 }
        days[Srs.key(Date())] = d
    }

    /// N2 的作答也算进每天的做题数和连续天数
    func count(_ ok: Bool) { log(ok); save() }

    func today() -> [Int] { days[Srs.key(Date())] ?? [0, 0] }

    func streak() -> Int {
        var n = 0
        var d = Date()
        func did(_ d: Date) -> Bool { (days[Srs.key(d)]?[0] ?? 0) > 0 }
        func prev(_ d: Date) -> Date { Srs.calendar.date(byAdding: .day, value: -1, to: d)! }
        if !did(d) { d = prev(d) }
        while did(d) { n += 1; d = prev(d) }
        return n
    }

    func totalAnswered() -> Int { days.values.reduce(0) { $0 + $1[0] } }

    // —— 存储 ——

    private func save() {
        let f = File(cards: cards.values.sorted { ($0.added, $0.id) < ($1.added, $1.id) }, days: days)
        if let data = try? JSONEncoder().encode(f) { try? data.write(to: url, options: .atomic) }
        changed()
    }
}
