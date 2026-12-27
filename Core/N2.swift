import Foundation

enum N2Kind: String, CaseIterable, Codable {
    case word = "w", grammar = "g"
    var label: String { self == .word ? "单词" : "语法" }
    var unit: String { self == .word ? "个" : "条" }
    /// 一次只学这么几个，学完就考
    var group: Int { self == .word ? 5 : 3 }
    var choices: [Int] { self == .word ? [5, 10, 20, 30, 50] : [3, 6, 9, 12] }
    var usual: Int { self == .word ? 20 : 3 }
}

/// 题目形式。单词：看词选意思、选读音、听（看）读音选意思、看意思选词；语法：句中意思、填空、看意思选语法
enum N2Form: String, Codable {
    case meaning = "词义", reading = "读音", sound = "看假名想意思", recall = "看意思想词"
    case context = "句中意思", fill = "填空", point = "看意思选语法"
}

struct N2Word: Hashable {
    let id: String // w|写法|假名
    let w: String, kana: String, accent: String, pos: String, zh: String
    let known: Bool // 在 MOJi 里已经标为掌握
    let exam: Int // 2＝错题本里考过或当过选项，1＝真题文章里出现过
    let ex: String?, exZh: String?

    var bare: String { w.replacingOccurrences(of: "～", with: "") }
    var kanji: [Character] { w.filter(N2.isKanji).map { $0 } }
    /// 全是汉字的词，看字就能猜到意思，所以考意思时只给假名
    var allKanji: Bool { bare.count > 1 && bare.allSatisfy { N2.isKanji($0) || $0 == "々" } }
    /// ⓪③ 这样的声调标记
    var accentMark: String { accent.compactMap { $0.wholeNumberValue }.map { ["⓪", "①", "②", "③", "④", "⑤", "⑥", "⑦"][min($0, 7)] }.joined() }
    var cls: String {
        w.contains("～") ? "affix" : pos.contains("一类") ? "v1" : pos.contains("二类") ? "v2" : pos.contains("い形") ? "adj"
            : pos.contains("副词") && !pos.contains("名词") ? "adv" : pos.contains("名词") || pos.contains("な形") || pos.contains("する") ? "n" : "etc"
    }
    /// 选项里用的短释义
    var short: String {
        let first = zh.parts("；").reduce("") { $0.isEmpty ? $1 : ($0 + $1).count <= 11 ? $0 + "；" + $1 : $0 }
        if first.count <= 18 { return first }
        let p = first.parts("，").reduce("") { $0.isEmpty ? $1 : ($0 + $1).count <= 16 ? $0 + "，" + $1 : $0 }
        return p.count <= 26 ? p : String(p.prefix(25)) + "…"
    }
}

struct N2Grammar: Hashable {
    let no: String, title: String, zh: String, cat: String, join: String
    let ex1: String, ex1Zh: String, ex2: String, ex2Zh: String
    let wrong: [String]
    let tip: String

    var id: String { "g|\(no)" }
    static func plain(_ s: String) -> String { s.replacingOccurrences(of: "【", with: "").replacingOccurrences(of: "】", with: "") }
    /// 例句 2 挖空后的句子和答案
    var blank: String { ex2.parts("【").enumerated().map { $0.offset == 0 ? $0.element : "（　　）" + $0.element.after("】") }.joined() }
    var answer: String { ex2.after("【").before("】") }
    /// 去掉〜的各种写法，用来查干扰项是什么语法
    var forms: [String] { title.parts("・").map { $0.replacingOccurrences(of: "〜", with: "").before("（") }.filter { $0.count > 1 } }
}

enum N2Item: Hashable {
    case word(N2Word), grammar(N2Grammar)
    var id: String { switch self { case .word(let w): return w.id; case .grammar(let g): return g.id } }
    var title: String { switch self { case .word(let w): return w.w; case .grammar(let g): return g.title } }
    var zh: String { switch self { case .word(let w): return w.zh; case .grammar(let g): return g.zh } }
    var kind: N2Kind { if case .word = self { return .word } else { return .grammar } }
}

struct N2Option: Equatable { let text: String, note: String? }

struct N2Question {
    let item: N2Item
    let form: N2Form
    let stem: String, body: String, sub: String?
    let options: [N2Option]
    let answer: Int
    /// 题目 id：n2|条目|题型
    var id: String { "n2|\(item.id)|\(form.rawValue)" }
}

extension N2Item {
    /// 朗读的文字和音频键
    var say: (text: String, key: String) {
        switch self {
        case .word(let w): return (w.kana.replacingOccurrences(of: "～", with: ""), w.id)
        case .grammar(let g): let s = N2Grammar.plain(g.ex1); return (s, s)
        }
    }
}

extension Question {
    /// N2 题也能用同一套练习、存档和界面
    init(_ q: N2Question) {
        let s: String
        switch q.item {
        case .word(let w): s = w.kana
        case .grammar(let g): s = N2Grammar.plain(q.form == .fill ? g.ex2 : g.ex1)
        }
        self.init(id: q.id, topic: q.item.kind == .word ? .WORD : .GRAMMAR, type: QType(rawValue: q.form.rawValue)!, stem: q.stem, body: q.body, bodySub: q.sub,
                  hint: nil, options: q.options.map { Option($0.text, nil, $0.note) }, answer: q.answer, explain: [], say: Conj(s, s))
    }

    /// N2 题对应的单词或语法
    var item: N2Item? {
        guard topic.n2 else { return nil }
        return N2.item(id.parts("|").dropFirst().dropLast().joined(separator: "|"))
    }
    var form: N2Form? { N2Form(rawValue: type.rawValue) }
    /// 朗读的文字和音频键
    var sound: (text: String, key: String) {
        if case .word? = item { return item!.say }
        return (say.reading, say.clip)
    }

    /// 答完先看的一条关键依据
    var reason: String {
        switch item {
        case .word(let w)?: return w.kanji.isEmpty ? "\(w.w)：\(w.zh)" : "\(w.w)（\(w.kana)）：\(w.zh)"
        case .grammar(let g)?: return "\(g.title)：\(g.zh)。\(g.tip)"
        case nil: break
        }
        if topic == .KEIGO, id.hasPrefix("k|S") || id.hasPrefix("k|K") || id.hasPrefix("k|w") { return explain.dropFirst().prefix(3).joined(separator: "\n") }
        if topic == .VERB, type != .CLASS, let r = explain.first(where: { $0.hasPrefix("②") }) { return r.cut(prefix: "② ") }
        return (explain.first { $0.hasPrefix("①") } ?? explain.at(1) ?? explain[0]).cut(prefix: "① ")
    }
}

extension N2Question {
    init?(_ q: Question) {
        guard let i = q.item, let f = q.form else { return nil }
        self.init(item: i, form: f, stem: q.stem, body: q.body, sub: q.bodySub, options: q.options.map { N2Option(text: $0.text, note: $0.note) }, answer: q.answer)
    }
}

enum N2 {
    static func isKanji(_ c: Character) -> Bool { ("\u{4E00}"..."\u{9FFF}").contains(c) }

    // —— 数据 ——

    private struct File { var source = "", words: [N2Word] = [] }

    private static let file: File = {
        let env = ProcessInfo.processInfo.environment["N2_JSON"].map { URL(fileURLWithPath: $0) }
        let data = (Bundle.main.url(forResource: "n2", withExtension: "json") ?? env).flatMap { try? Data(contentsOf: $0) }
        return data.flatMap(parse) ?? parse(Data(N2Sample.json.utf8))!
    }()

    private static func parse(_ d: Data) -> File? {
        guard let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let ws = o["words"] as? [[Any]] else { return nil }
        let list = ws.compactMap { a -> N2Word? in
            guard a.count >= 7, let w = a[0] as? String, let k = a[1] as? String, let ac = a[2] as? String, let p = a[3] as? String, let m = a[4] as? String,
                  let known = a[5] as? Int, let exam = a[6] as? Int else { return nil }
            return N2Word(id: "w|\(w)|\(k)", w: w, kana: k, accent: ac, pos: p, zh: m, known: known == 1, exam: exam, ex: a.at(7) as? String, exZh: a.at(8) as? String)
        }
        return list.isEmpty ? nil : File(source: o["source"] as? String ?? "", words: list)
    }

    static var words: [N2Word] { file.words }
    static var source: String { file.source }
    /// 按学习顺序排好：相邻的条目类别、写法都不同，减少互相干扰
    static let grammar: [N2Grammar] = {
        let all = GrammarData.raw.split(whereSeparator: \.isNewline).map { line -> N2Grammar in
            let f = String(line).parts("|")
            return N2Grammar(no: f[0], title: f[1], zh: f[2], cat: f[3], join: f[4], ex1: f[5], ex1Zh: f[6], ex2: f[7], ex2Zh: f[8],
                             wrong: f[9].parts("/"), tip: f[10])
        }
        var rest = all.shuffled(KRandom(seed: 2)), out: [N2Grammar] = []
        while !rest.isEmpty {
            let near = out.suffix(3)
            let i = rest.firstIndex { g in !near.contains { $0.cat == g.cat || $0.title.dropFirst().prefix(2) == g.title.dropFirst().prefix(2) } } ?? 0
            out.append(rest.remove(at: i))
        }
        return out
    }()

    private static let wordById = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    private static let grammarById = Dictionary(uniqueKeysWithValues: grammar.map { ($0.id, $0) })
    static func item(_ id: String) -> N2Item? { wordById[id].map(N2Item.word) ?? grammarById[id].map(N2Item.grammar) }

    static func all(_ k: N2Kind) -> [N2Item] { k == .word ? words.map(N2Item.word) : grammar.map(N2Item.grammar) }

    private static let byClass = Dictionary(grouping: words, by: \.cls)
    private static let byKanji: [Character: [N2Word]] = {
        var d: [Character: [N2Word]] = [:]
        for w in words where w.cls != "affix" { for c in Set(w.kanji) { d[c, default: []].append(w) } }
        return d
    }()
    /// 同一个写法的全部读音，不能拿来当错误选项
    private static let readings = Dictionary(grouping: words, by: \.bare).mapValues { Set($0.map(\.kana)) }

    static func preload() { _ = byKanji; _ = byClass; _ = readings; _ = wordById; _ = grammarById }

    // —— 意思是否相近 ——

    static func senses(_ s: String) -> Set<String> {
        var plain = "", depth = 0
        for c in s { if c == "（" { depth += 1 } else if c == "）" { depth = max(0, depth - 1) } else if depth == 0 { plain.append(c) } }
        var out = Set<String>()
        for p in plain.split(whereSeparator: { "；，、…。/ ".contains($0) }) {
            let a = Array(p)
            out.insert(String(p))
            if a.count > 2 { for i in 0..<(a.count - 1) { out.insert(String(a[i...i + 1])) } }
        }
        return out
    }

    static func close(_ a: N2Word, _ b: N2Word) -> Bool {
        if a.w == b.w || a.kana == b.kana { return true }
        let x = senses(a.zh), y = senses(b.zh)
        if !x.isDisjoint(with: y) { return true }
        func single(_ p: Set<String>, _ q: Set<String>) -> Bool { p.contains { s in s.count == 1 && q.contains { $0.contains(s) } } }
        return single(x, y) || single(y, x)
    }

    // —— 每一轮考什么 ——

    static func learnForms(_ i: N2Item) -> [N2Form] {
        switch i {
        case .grammar: return [.context, .fill, .point]
        case .word(let w):
            if w.kanji.isEmpty { return [.meaning, .recall] }
            return w.allKanji ? [.reading, .sound, .recall] : [.meaning, .reading, .recall]
        }
    }

    /// 复习时换着形式考：从认得，到读得出，再到想得起来
    static func reviewForm(_ i: N2Item, _ reps: Int) -> N2Form {
        if case .grammar = i { return [N2Form.fill, .context, .point][max(reps - 1, 0) % 3] }
        let f = learnForms(i)
        return f[max(reps - 1, 0) % f.count]
    }

    // —— 出题 ——

    static func ask(_ i: N2Item, _ f: N2Form, _ rnd: KRandom) -> N2Question {
        switch i {
        case .word(let w): return ask(w, f, rnd)
        case .grammar(let g): return ask(g, f, rnd)
        }
    }

    private static func make(_ i: N2Item, _ f: N2Form, _ stem: String, _ body: String, _ sub: String?, _ right: String, _ wrong: [N2Option], _ rnd: KRandom) -> N2Question {
        let os = ([N2Option(text: right, note: nil)] + wrong).shuffled(rnd)
        return N2Question(item: i, form: f, stem: stem, body: body, sub: sub, options: os, answer: os.firstIndex { $0.text == right }!)
    }

    private static func full(_ w: N2Word) -> String { w.w == w.kana || w.kanji.isEmpty ? "\(w.w)：\(w.short)" : "\(w.w)（\(w.kana)）：\(w.short)" }

    /// 找三个意思不相近的词；alike＝优先找有相同汉字的，更像考试里的干扰项
    private static func others(_ w: N2Word, alike: Int, _ key: (N2Word) -> String, _ rnd: KRandom) -> [N2Word] {
        var out: [N2Word] = [], used: Set<String> = [key(w)]
        func add(_ xs: [N2Word], _ upTo: Int) {
            for x in xs where out.count < upTo && !close(w, x) && !used.contains(key(x)) && !out.contains(where: { close($0, x) }) {
                out.append(x)
                used.insert(key(x))
            }
        }
        let same = byClass[w.cls] ?? []
        if w.cls != "affix" { add(Set(w.kanji).sorted().flatMap { byKanji[$0] ?? [] }.filter { ($0.cls == w.cls) }.shuffled(rnd), alike) }
        // 随机起点往后取，避免每次把几千个词全打乱
        func from(_ xs: [N2Word]) -> [N2Word] {
            if xs.isEmpty { return [] }
            let s = rnd.nextInt(xs.count)
            return Array(xs[s...] + xs[..<s])
        }
        add(from(same), 3)
        add(from(words), 3)
        return out
    }

    private static func ask(_ w: N2Word, _ f: N2Form, _ rnd: KRandom) -> N2Question {
        let i = N2Item.word(w)
        switch f {
        case .reading:
            return make(i, f, "这个词怎么读？", w.w, nil, w.kana, misread(w, rnd).map { r in
                N2Option(text: r, note: words.first { $0.kana == r && !$0.kanji.isEmpty }.map { "\($0.w)：\($0.short)" })
            }, rnd)
        case .sound:
            return make(i, f, "这个读音是哪个意思？", w.kana, nil, w.short, others(w, alike: 2, \.short, rnd).map { N2Option(text: $0.short, note: "\($0.w)（\($0.kana)）") }, rnd)
        case .recall:
            // 全汉字的词给假名选项，否则看字就能选对
            let key: (N2Word) -> String = w.allKanji ? { $0.kana } : { $0.w }
            return make(i, f, "哪个词是这个意思？", w.short, w.pos, key(w), others(w, alike: 3, key, rnd).map { N2Option(text: key($0), note: full($0)) }, rnd)
        default:
            return make(i, .meaning, "这个词是什么意思？", w.w, nil, w.short, others(w, alike: 1, \.short, rnd).map { N2Option(text: $0.short, note: "\($0.w)（\($0.kana)）") }, rnd)
        }
    }

    private static func ask(_ g: N2Grammar, _ f: N2Form, _ rnd: KRandom) -> N2Question {
        let i = N2Item.grammar(g)
        func others(_ key: (N2Grammar) -> String, _ pool: [N2Grammar]) -> [N2Grammar] {
            var out: [N2Grammar] = [], used: Set<String> = [key(g)], cats: Set<String> = [g.cat]
            let mine = senses(g.zh)
            for x in pool where out.count < 3 && !cats.contains(x.cat) && !used.contains(key(x)) && senses(x.zh).isDisjoint(with: mine) {
                out.append(x)
                used.insert(key(x))
                cats.insert(x.cat)
            }
            return out
        }
        let mixed = grammar.shuffled(rnd)
        switch f {
        case .context:
            return make(i, f, "【】里的部分是什么意思？", g.ex1, nil, g.zh, others(\.zh, mixed).map { N2Option(text: $0.zh, note: $0.title) }, rnd)
        case .point:
            // 先找开头相同的（〜に…、〜を…），长得像才需要分辨
            let head = g.title.dropFirst().first
            let pool = mixed.filter { $0.title.dropFirst().first == head } + mixed
            return make(i, f, "哪个语法是这个意思？", g.zh, nil, g.title, others(\.title, pool).map { N2Option(text: $0.title, note: $0.zh) }, rnd)
        default:
            return make(i, .fill, "（　　）里填哪个？", g.blank, g.ex2Zh, g.answer, g.wrong.map { d in
                N2Option(text: d, note: grammar.first { $0.forms.contains(d) && $0.no != g.no }.map { "\($0.title)：\($0.zh)" })
            }, rnd)
        }
    }

    // —— 像真题那样的错误读音 ——

    private static let voiced: [Character: Character] = {
        let a = Array("かきくけこさしすせそたちつてとはひふへほ"), b = Array("がぎぐげござじずぜぞだぢづでどばびぶべぼ")
        return Dictionary(uniqueKeysWithValues: zip(a, b).filter { $0.0 != "ち" && $0.0 != "つ" })
    }()
    private static let unvoiced = Dictionary(uniqueKeysWithValues: voiced.map { ($1, $0) })
    private static let long = Set("おこそとのほもよろごぞどぼうくすつぬふむゆるぐずぶょゅ")
    private static let stops = Set("かきくけこさしすせそたちつてと")

    /// 送假名：词尾和读音相同的假名部分
    private static func tail(_ w: N2Word) -> Int {
        var n = 0
        for (a, b) in zip(w.w.reversed(), w.kana.reversed()) { if a == b && !isKanji(a) { n += 1 } else { break } }
        return n
    }

    static func misread(_ w: N2Word, _ rnd: KRandom) -> [String] {
        let all = Array(w.kana), n = all.count - tail(w)
        let head = Array(all.prefix(n)), end = String(all.suffix(all.count - n))
        var c = Set<String>()
        func put(_ a: [Character]) { c.insert(String(a) + end) }
        for i in head.indices {
            let x = head[i], nx = head.at(i + 1)
            var a = head
            if x == "う" && i > 0 && long.contains(head[i - 1]) {
                a.remove(at: i); put(a) // こう → こ
                a = head; a[i] = "ん"; put(a) // のう → のん
            } else if long.contains(x) && nx != "う" && nx != "ん" && nx != "っ" && nx != "ょ" && nx != "ゅ" && n > 1 && w.kanji.count > 1 {
                a.insert("う", at: i + 1); put(a) // しょ → しょう
            }
            a = head
            if x == "っ" { a.remove(at: i); put(a) }
            else if i > 0, x != "ん", let nx, stops.contains(nx), !"ゃゅょっ".contains(nx), w.kanji.count > 1, !(x == "う" && i > 0) { a.insert("っ", at: i + 1); put(a) }
            a = head
            if let v = voiced[x] { a[i] = v; put(a) } else if let v = unvoiced[x] { a[i] = v; put(a) }
            a = head
            if x == "ゅ" { a[i] = "ょ"; put(a) } else if x == "ょ" { a[i] = "ゅ"; put(a) }
        }
        let real = readings[w.bare] ?? [w.kana]
        func fine(_ s: String) -> Bool { !real.contains(s) && s != w.kana && !"んっゃゅょ".contains(s.first ?? "ん") }
        var out = c.filter(fine).sorted().shuffled(rnd).take(w.kanji.count > 1 ? 3 : 1)
        // 单个汉字的训读：用同样送假名的别的词的读音（詰まる → はさまる）
        if out.count < 3 {
            let t = tail(w), pool = byClass[w.cls] ?? []
            let suffix = String(w.w.suffix(t))
            let like = pool.filter { $0.kana.count >= all.count - 1 && $0.kana.count <= all.count + 1 && (t == 0 || $0.w.hasSuffix(suffix)) && $0.w != w.w && !$0.kanji.isEmpty }
            for x in like.shuffled(rnd).map(\.kana) + c.filter(fine).sorted() + pool.shuffled(rnd).map(\.kana) + words.map(\.kana)
            where out.count < 3 && fine(x) && !out.contains(x) { out.append(x) }
        }
        return out
    }

    // —— 分组 ——

    /// 从队列里挑 n 个互不相近的：没有相同汉字、读音开头不同、意思不重叠
    static func pickGroup(_ queue: [N2Item], _ n: Int) -> [N2Item] {
        var out: [N2Item] = []
        for x in queue.prefix(200) where out.count < n && !out.contains(where: { clash($0, x) }) { out.append(x) }
        for x in queue where out.count < n && !out.contains(x) { out.append(x) }
        return out
    }

    private static func clash(_ a: N2Item, _ b: N2Item) -> Bool {
        switch (a, b) {
        case (.word(let x), .word(let y)): return !Set(x.kanji).isDisjoint(with: y.kanji) || x.kana.prefix(2) == y.kana.prefix(2) || close(x, y)
        case (.grammar(let x), .grammar(let y)): return x.cat == y.cat || x.title.dropFirst().prefix(2) == y.title.dropFirst().prefix(2)
        default: return false
        }
    }
}
