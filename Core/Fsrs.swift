import Foundation

/// FSRS-6 记忆模型。公式和默认参数来自 open-spaced-repetition/py-fsrs（MIT，© 2022 Open Spaced Repetition），
/// 检查里用它的官方测试数据核对。间隔按整天算，目标是复习时还有 90% 的把握想起来。
enum Fsrs {
    enum Grade: Int { case again = 1, hard, good, easy }

    /// 记忆状态：stability＝多少天后回忆率降到 90%；difficulty＝1（易）到 10（难）
    struct State: Equatable { var s: Double, d: Double }

    static let w = [0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796, 1.4835, 0.0614, 0.2629,
                    1.6483, 0.6014, 1.8729, 0.5425, 0.0912, 0.0658, 0.1542]
    static let target = 0.9
    private static let decay = -w[20]
    private static let factor = pow(0.9, 1 / decay) - 1

    /// 隔了 days 天之后还能想起来的概率
    static func recall(_ s: Double, _ days: Int) -> Double { pow(1 + factor * Double(max(days, 0)) / s, decay) }

    static func interval(_ s: Double) -> Int {
        min(max(Int((s / factor * (pow(target, 1 / decay) - 1)).rounded()), 1), 36500)
    }

    /// 官方的间隔抖动：避免一起学的内容永远在同一天到期
    static func fuzzed(_ days: Int, _ random: Double) -> Int {
        let i = Double(days)
        if i < 2.5 { return days }
        let delta = [(2.5, 7.0, 0.15), (7, 20, 0.1), (20, .infinity, 0.05)].reduce(1.0) { $0 + $1.2 * max(min(i, $1.1) - $1.0, 0) }
        let hi = Int((i + delta).rounded()), lo = min(max(2, Int((i - delta).rounded())), hi)
        return min(Int(random * Double(hi - lo + 1)) + lo, hi)
    }

    /// 答一次之后的新状态；old 为空＝第一次学
    static func next(_ old: State?, _ g: Grade, days: Int) -> State {
        guard let o = old else { return State(s: max(w[g.rawValue - 1], 0.001), d: clampD(initialD(g))) }
        let s = days < 1 ? sameDay(o, g) : g == .again ? forget(o, days) : remember(o, g, days)
        return State(s: max(s, 0.001), d: nextD(o.d, g))
    }

    private static func initialD(_ g: Grade) -> Double { w[4] - exp(w[5] * Double(g.rawValue - 1)) + 1 }
    private static func clampD(_ d: Double) -> Double { min(max(d, 1), 10) }

    private static func nextD(_ d: Double, _ g: Grade) -> Double {
        let damped = d + (10 - d) * (-w[6] * Double(g.rawValue - 3)) / 9
        return clampD(w[7] * initialD(.easy) + (1 - w[7]) * damped)
    }

    private static func sameDay(_ o: State, _ g: Grade) -> Double {
        let k = exp(w[17] * (Double(g.rawValue - 3) + w[18])) * pow(o.s, -w[19])
        return o.s * (g == .again ? k : max(k, 1))
    }

    private static func remember(_ o: State, _ g: Grade, _ days: Int) -> Double {
        let r = recall(o.s, days)
        return o.s * (1 + exp(w[8]) * (11 - o.d) * pow(o.s, -w[9]) * (exp((1 - r) * w[10]) - 1)
            * (g == .hard ? w[15] : 1) * (g == .easy ? w[16] : 1))
    }

    private static func forget(_ o: State, _ days: Int) -> Double {
        let r = recall(o.s, days)
        return min(w[11] * pow(o.d, -w[12]) * (pow(o.s + 1, w[13]) - 1) * exp((1 - r) * w[14]), o.s / exp(w[17] * w[18]))
    }
}
