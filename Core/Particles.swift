import Foundation

struct PUsage { let key: String, label: String, explain: String }

struct Particle {
    let id: String, p: String, kind: String, core: String
    let usages: [PUsage]
    let compare: [String]
    let tip: String
    let confuse: [String]
}

/// 一道助词例句：可派生 填空 / 作用 / 意思 三种题
struct PItem {
    let id: String
    let usageKey: String
    let sentence: String // 用 [..] 标出目标助词
    let zh: String
    let distractors: [String]
    let alts: [String] // 错误的中文意思（意思题用）
    let explain: String?

    var target: String { sentence.after("[").before("]") }
    private func with(_ s: String) -> String { sentence.replacingOccurrences(of: "[\(target)]", with: s) }
    var blank: String { with("（　　）") }
    var marked: String { with("【\(target)】") }
    var plain: String { with(target) }
    var particleId: String { usageKey.before(".") }
}

enum Particles {
    static let all = ParticleData.all
    static let usageMap = Dictionary(uniqueKeysWithValues: all.flatMap { $0.usages }.map { ($0.key, $0) })
    static let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static let items: [PItem] = {
        var n: [String: Int] = [:]
        return [ParticleData.raw, ParticleData.rawTatoeba, ParticleData.rawExtra]
            .flatMap { $0.split(whereSeparator: \.isNewline) }
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .map { line in
                let f = String(line).parts("|")
                let key = f[0].trimmed
                n[key, default: 0] += 1
                return PItem(
                    id: "\(key)#\(n[key]!)", usageKey: key, sentence: f[1].trimmed, zh: f[2].trimmed,
                    distractors: f[3].parts(",").map(\.trimmed).filter { !$0.isEmpty },
                    alts: (f.at(4) ?? "").parts(";").map(\.trimmed).filter { !$0.isEmpty },
                    explain: f.at(5)?.trimmed.nonEmpty
                )
            }
    }()

    static let itemById = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    private static let byUsage = Dictionary(grouping: items, by: \.usageKey)
    static func itemsFor(_ key: String) -> [PItem] { byUsage[key] ?? [] }
}
