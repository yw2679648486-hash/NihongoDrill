import Foundation

/// 可重现的随机数。算法与 Kotlin 的 Random(seed) 相同（XorWow），
/// 这样同一个种子在两边会出完全一样的题，移植时可以逐题比对。
final class KRandom {
    private var x: Int32, y: Int32, z: Int32 = 0, w: Int32 = 0, v: Int32, addend: Int32

    init(seed: Int64) {
        let s1 = Int32(truncatingIfNeeded: seed), s2 = Int32(truncatingIfNeeded: seed >> 32)
        x = s1; y = s2; v = ~s1
        addend = (s1 << 10) ^ Int32(bitPattern: UInt32(bitPattern: s2) >> 4)
        for _ in 0..<64 { _ = next() }
    }

    convenience init() { self.init(seed: Int64.random(in: .min ... .max)) }

    private func next() -> Int32 {
        var t = x
        t ^= Int32(bitPattern: UInt32(bitPattern: t) >> 2)
        x = y; y = z; z = w
        let v0 = v
        w = v0
        t = (t ^ (t << 1)) ^ v0 ^ (v0 << 4)
        v = t
        addend = addend &+ 362437
        return t &+ addend
    }

    private func bits(_ n: Int) -> Int {
        let r = UInt32(bitPattern: next()) // n 为 0 时也要消耗一次，与 Kotlin 一致
        return n == 0 ? 0 : Int(r >> UInt32(32 - n))
    }

    /// 0 ..< n
    func nextInt(_ n: Int) -> Int {
        if n & -n == n { return bits(n.trailingZeroBitCount) }
        let m = Int32(n)
        while true {
            let b = Int32(bitPattern: UInt32(bitPattern: next()) >> 1)
            let r = b % m
            if (b - r) &+ (m - 1) >= 0 { return Int(r) }
        }
    }

    func nextInt(in r: ClosedRange<Int>) -> Int { r.lowerBound + nextInt(r.count) }
    func nextBool() -> Bool { bits(1) != 0 }
}

/// 生成一道题的 id；可能生成不出来（返回 nil），由调用方重试
typealias Gen = (KRandom) -> String?

extension Array {
    func pick(_ rnd: KRandom) -> Element? { isEmpty ? nil : self[rnd.nextInt(count)] }

    func shuffled(_ rnd: KRandom) -> [Element] {
        var a = self
        for i in stride(from: a.count - 1, through: 1, by: -1) { a.swapAt(i, rnd.nextInt(i + 1)) }
        return a
    }

    func distinct<K: Hashable>(_ key: (Element) -> K) -> [Element] {
        var seen = Set<K>()
        return filter { seen.insert(key($0)).inserted }
    }

    func take(_ n: Int) -> [Element] { Array(prefix(n)) }
    func at(_ i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

/// 保留加入顺序的集合
struct OSet<T: Hashable>: ExpressibleByArrayLiteral, Equatable {
    private(set) var list: [T] = []
    private var set: Set<T> = []
    init(_ xs: [T] = []) { xs.forEach { add($0) } }
    init(arrayLiteral xs: T...) { self.init(xs) }
    mutating func add(_ x: T) { if set.insert(x).inserted { list.append(x) } }
    func contains(_ x: T) -> Bool { set.contains(x) }
    var isEmpty: Bool { list.isEmpty }
    static func + (a: OSet, b: OSet) -> OSet { OSet(a.list + b.list) }
    static func == (a: OSet, b: OSet) -> Bool { a.set == b.set }
}

extension String {
    /// 第一个分隔符之前的部分；没有分隔符就是整串
    func before(_ c: Character) -> String { firstIndex(of: c).map { String(self[..<$0]) } ?? self }
    /// 第一个分隔符之后的部分；没有分隔符就是空串
    func after(_ c: Character) -> String { firstIndex(of: c).map { String(self[index(after: $0)...]) } ?? "" }
    func cut(prefix p: String) -> String { hasPrefix(p) ? String(dropFirst(p.count)) : self }
    func parts(_ c: Character) -> [String] { split(separator: c, omittingEmptySubsequences: false).map(String.init) }
    var trimmed: String { trimmingCharacters(in: .whitespaces) }
    var nonEmpty: String? { isEmpty ? nil : self }
}
