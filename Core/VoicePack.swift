import Foundation

/// 朗读音频包 n2voice.bin：事先用 VOICEVOX 合成好的单词、变形和例句。
/// 格式："N2V1" + 索引长度（UInt32 小端）+ 索引 JSON {键: [起点, 长度]} + 一段段 ADTS AAC。
/// 单词的键是 w|写法|假名，变形的键是 c|写法|假名（见 Speech.swift），句子的键是去掉【】的原文。
final class VoicePack {
    private let data: Data
    private let index: [String: [Int]]
    private let base: Int

    init?(_ url: URL) {
        // 映射文件而不是整个读进内存
        guard let d = try? Data(contentsOf: url, options: .mappedIfSafe), d.count > 8, d.prefix(4) == Data("N2V1".utf8) else { return nil }
        let n = (0..<4).reduce(0) { $0 | Int(d[4 + $1]) << (8 * $1) }
        guard d.count >= 8 + n, let o = (try? JSONSerialization.jsonObject(with: d.subdata(in: 8..<8 + n))) as? [String: [Int]] else { return nil }
        data = d; index = o; base = 8 + n
    }

    var count: Int { index.count }
    var keys: [String] { Array(index.keys) }

    func clip(_ key: String) -> Data? {
        guard let r = index[key], r.count == 2, r[0] >= 0, r[1] > 0, base + r[0] + r[1] <= data.count else { return nil }
        return data.subdata(in: base + r[0]..<base + r[0] + r[1])
    }

    static let shared: VoicePack? = {
        let env = ProcessInfo.processInfo.environment["N2_VOICE"].map { URL(fileURLWithPath: $0) }
        return (Bundle.main.url(forResource: "n2voice", withExtension: "bin") ?? env).flatMap(VoicePack.init)
    }()
}
