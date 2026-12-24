import Foundation

/// 某条学习线路上没学完的那一课停在哪一步
struct Bookmark: Equatable { let lessonId: String, stepId: String?, legacyCard: Int? }

/// 进度存储；App 里用 UserDefaults，测试里用内存
protocol KvStore: AnyObject {
    func getString(_ k: String) -> String?
    func putString(_ k: String, _ v: String?)
    func getSet(_ k: String) -> Set<String>
    func putSet(_ k: String, _ v: Set<String>)
}

final class MemStore: KvStore {
    var map: [String: Any] = [:]
    func getString(_ k: String) -> String? { map[k] as? String }
    func putString(_ k: String, _ v: String?) { map[k] = v }
    func getSet(_ k: String) -> Set<String> { map[k] as? Set<String> ?? [] }
    func putSet(_ k: String, _ v: Set<String>) { map[k] = v }
}

final class PrefStore: KvStore {
    private let d: UserDefaults
    init(_ d: UserDefaults = .standard) { self.d = d }
    private func key(_ k: String) -> String { "course.\(k)" }
    func getString(_ k: String) -> String? { d.string(forKey: key(k)) }
    func putString(_ k: String, _ v: String?) { v == nil ? d.removeObject(forKey: key(k)) : d.set(v, forKey: key(k)) }
    func getSet(_ k: String) -> Set<String> { Set(d.stringArray(forKey: key(k)) ?? []) }
    func putSet(_ k: String, _ v: Set<String>) { d.set(v.sorted(), forKey: key(k)) }
}

/// 课程进度：学完（小测过关）的课、每条线路的断点、看过提示还没独立答对的步骤
final class Progress {
    private let store: KvStore
    private(set) var done: Set<String>
    private(set) var lastTrack: Track
    private(set) var bookmarks: [Track: Bookmark] = [:]
    /// 课堂里看过提示或答错过的步骤 id（跨退出保留，换题独立答对后解除）
    private(set) var helped: Set<String>
    /// 数据变了就通知界面
    var changed: () -> Void = {}

    private func bmKey(_ t: Track) -> String { "bm_\(t.rawValue)" }

    init(_ s: KvStore) {
        store = s
        done = s.getSet("done")
        lastTrack = s.getString("track").flatMap(Track.init) ?? .VERB
        helped = s.getSet("helped")
        for t in Track.allCases { if let raw = s.getString(bmKey(t)) { bookmarks[t] = Progress.parse(raw) } }
    }

    /// "课程id|s:步骤id"（v1.4）或 "课程id|卡片序号"（v1.3）
    private static func parse(_ raw: String) -> Bookmark {
        let id = raw.before("|"), rest = raw.after("|")
        return rest.hasPrefix("s:") ? Bookmark(lessonId: id, stepId: rest.cut(prefix: "s:"), legacyCard: nil)
            : Bookmark(lessonId: id, stepId: nil, legacyCard: Int(rest) ?? 0)
    }

    /// 只能由小测结果页调用：课堂表现不算过关
    func complete(_ id: String) {
        done.insert(id)
        store.putSet("done", done)
        if let l = Course.byId[id] { store.putString("last_\(l.track.rawValue)", id) }
        // 过关只清除这一课的断点
        for (t, b) in bookmarks where b.lessonId == id {
            bookmarks[t] = nil
            store.putString(bmKey(t), nil)
        }
        changed()
    }

    func setTrack(_ t: Track) {
        if t == lastTrack { return }
        lastTrack = t
        store.putString("track", t.rawValue)
        changed()
    }

    /// 翻到某一步时记下断点；已学完的课回看时不覆盖
    func saveBookmark(_ l: Lesson, _ stepId: String) {
        if done.contains(l.id) { return }
        let b = Bookmark(lessonId: l.id, stepId: stepId, legacyCard: nil)
        if bookmarks[l.track] == b { return }
        bookmarks[l.track] = b
        store.putString(bmKey(l.track), "\(l.id)|s:\(stepId)")
        changed()
    }

    /// 这条线路上还有效的断点：课程存在、属于该线路、还没学完。
    /// 返回（课，步骤序号）；步骤 id 找不到时按旧卡片序号映射，再找不到就回到这一课开头。
    func resume(_ t: Track) -> (lesson: Lesson, step: Int)? {
        guard let b = bookmarks[t], let l = Course.byId[b.lessonId], l.track == t, !done.contains(l.id) else { return nil }
        let steps = Classroom.steps(l, done)
        if steps.isEmpty { return nil }
        if let s = b.stepId { return (l, steps.firstIndex { $0.id == s } ?? 0) }
        return (l, b.legacyCard.map { Classroom.mapLegacy(l, $0, done) } ?? 0)
    }

    /// 打开某课时从第几步开始
    func resumeIndex(_ l: Lesson) -> Int { resume(l.track).flatMap { $0.lesson == l ? $0.step : nil } ?? 0 }

    func markHelped(_ stepId: String) {
        guard helped.insert(stepId).inserted else { return }
        store.putSet("helped", helped)
        changed()
    }

    /// 换题独立答对后解除
    func clearHelped(_ stepId: String) {
        guard helped.remove(stepId) != nil else { return }
        store.putSet("helped", helped)
        changed()
    }

    /// 这条线路接下来学哪课：刚过关那课之后第一节没学的，没有就从头找
    func nextIn(_ t: Track) -> Lesson? {
        let ls = Course.byTrack[t]!
        let from = store.getString("last_\(t.rawValue)").flatMap { Course.byId[$0] }.flatMap { ls.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
        return ls.dropFirst(from).first { !done.contains($0.id) } ?? ls.first { !done.contains($0.id) }
    }

    func scope() -> Scope { Course.scopeOf(done) }
}
