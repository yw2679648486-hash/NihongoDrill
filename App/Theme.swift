import SwiftUI

/// 配色：浅灰底、白色卡片、红色主操作、绿色表示正确；深色模式自动切换
enum C {
    fileprivate static func c(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
    }
    static let bg = c(0xF5F6F8, 0x141417)
    static let card = c(0xFFFFFF, 0x222327)
    static let text = c(0x22242B, 0xF3F3F5)
    static let sub = c(0x686C77, 0xB3B5BF)
    /// 红色文字和图标
    static let primary = c(0xD6313D, 0xFF737B)
    /// 红底按钮，两种模式相同，上面放白字
    static let fill = c(0xD6313D, 0xD6313D)
    static let onFill = Color.white
    static let soft = c(0xFFECEF, 0x45262B)
    static let onSoft = c(0x9A1F2A, 0xFFD0D3)
    static let good = c(0x08745C, 0x62DBB0)
    static let okBox = c(0xDEF6F1, 0x173A33)
    static let onOkBox = c(0x064F3F, 0xC2F3E2)
    static let gold = c(0x9A5210, 0xF2B66A)
    static let outline = c(0xDCDEE5, 0x4B4C56)
    static let line = c(0xEDEEF2, 0x393941)
}

/// 分类图标的六组颜色
struct Tint {
    let fg: Color, bg: Color
    private init(_ f: UInt32, _ b: UInt32, _ fd: UInt32, _ bd: UInt32) { fg = C.c(f, fd); bg = C.c(b, bd) }
    static let red = Tint(0xBD3546, 0xFFECEE, 0xFF8A93, 0x45262B)
    static let purple = Tint(0x6056BC, 0xEFEDFF, 0xB3ABFF, 0x302C52)
    static let teal = Tint(0x117873, 0xDEF6F1, 0x6BD9CB, 0x173A37)
    static let amber = Tint(0x9A5210, 0xFFF2DB, 0xF2B66A, 0x43321B)
    static let blue = Tint(0x305BA8, 0xE7EFFF, 0x93B6FF, 0x23304F)
    static let pink = Tint(0x9D457D, 0xFFE6F9, 0xF09BD0, 0x452338)
}

extension Topic {
    var tint: Tint {
        switch self {
        case .WORD: return .red
        case .GRAMMAR: return .purple
        case .VERB: return .teal
        case .PARTICLE: return .amber
        case .KEIGO: return .blue
        case .ADJ: return .pink
        }
    }
    /// 图标里的字
    var mark: String {
        switch self {
        case .WORD: return "単"
        case .GRAMMAR: return "文"
        case .VERB: return "て"
        case .PARTICLE: return "に"
        case .KEIGO: return "敬"
        case .ADJ: return "い"
        }
    }
    var short: String {
        switch self {
        case .WORD: return "词汇"
        case .GRAMMAR: return "语法"
        case .VERB: return "动词"
        case .PARTICLE: return "助词"
        case .KEIGO: return "敬语"
        case .ADJ: return "形容词"
        }
    }
}

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}

/// 中日混排：日语用 Hiragino、中文用苹方，避免同一个汉字显示成另一种语言的字形。
enum Typeset {
    enum Mode { case ja, mixed }
    private enum Lang { case ja, zh, other }

    private static func isKana(_ c: Character) -> Bool { ("\u{3041}"..."\u{30FF}").contains(c) || c == "〜" }
    private static func isHan(_ c: Character) -> Bool { ("\u{4E00}"..."\u{9FFF}").contains(c) || c == "々" }

    private static var cache: [Character: Bool] = [:]
    /// 日语字库里没有的字（简体字）
    private static func onlyZh(_ c: Character) -> Bool {
        if let b = cache[c] { return b }
        let b = !String(c).canBeConverted(to: .shiftJIS)
        cache[c] = b
        return b
    }

    private static func langs(_ s: [Character], _ mode: Mode) -> [Lang] {
        var out: [Lang] = []
        var i = 0
        var quoted = false
        while i < s.count {
            let c = s[i]
            if isHan(c) || isKana(c) {
                var j = i
                while j < s.count, isHan(s[j]) || isKana(s[j]) { j += 1 }
                let run = s[i..<j]
                let ja = mode == .ja || (!run.contains { isHan($0) && onlyZh($0) } && (quoted || run.contains(where: isKana)))
                for x in run { out.append(isKana(x) || (ja && !onlyZh(x)) ? .ja : .zh) }
                i = j
                continue
            }
            if c == "「" { quoted = true } else if c == "」" { quoted = false }
            out.append(c.isASCII || c == "\u{2060}" || !("\u{2010}"..."\u{FFEF}").contains(c) || c.unicodeScalars.first!.properties.isEmoji ? .other
                : mode == .ja ? .ja : .zh)
            i += 1
        }
        return out
    }

    private static func font(_ l: Lang, _ size: CGFloat, _ w: Font.Weight) -> Font {
        let heavy = w == .bold || w == .semibold
        switch l {
        case .ja: return .custom(heavy ? "HiraginoSans-W6" : "HiraginoSans-W3", fixedSize: size)
        case .zh: return .custom(heavy ? "PingFangSC-Semibold" : w == .medium ? "PingFangSC-Medium" : "PingFangSC-Regular", fixedSize: size)
        case .other: return .system(size: size, weight: w)
        }
    }

    static func make(_ text: String, _ size: CGFloat, _ w: Font.Weight, _ mode: Mode) -> AttributedString {
        let s = Array(text), ls = langs(s, mode)
        var out = AttributedString()
        var i = 0
        while i < s.count {
            var j = i
            while j < s.count, ls[j] == ls[i] { j += 1 }
            var a = AttributedString(String(s[i..<j]))
            a.font = font(ls[i], size, w)
            out += a
            i = j
        }
        return out
    }

    /// 6 字以内的「…」、短假名词、汉字＋送假名不在中间断行（插入词连接符）
    static func keep(_ s: String, _ mode: Mode) -> String {
        let s = s.replacingOccurrences(of: "✔", with: "✓") // ✔ 会变成深灰色表情，深色模式下看不清
        let r = NSMutableString(string: s)
        for m in regex.matches(in: s, range: NSRange(location: 0, length: r.length)).reversed() {
            r.replaceCharacters(in: m.range, with: glue((s as NSString).substring(with: m.range)))
        }
        var out = "", prev: Character = " "
        for c in r as String {
            if (isHan(prev) && hira(c)) || (mode == .ja && ((isHan(prev) && isHan(c)) || (kata(prev) && kata(c)))) { out.append("\u{2060}") }
            out.append(c)
            prev = c
        }
        return out
    }
    private static let regex = try! NSRegularExpression(pattern: "「[^」]{1,6}」|[\\u3041-\\u30FF]{2,4}")
    static func glue(_ s: String) -> String { s.map(String.init).joined(separator: "\u{2060}") }

    private static func kata(_ c: Character) -> Bool { ("\u{30A0}"..."\u{30FF}").contains(c) }
    private static func hira(_ c: Character) -> Bool { ("\u{3041}"..."\u{309F}").contains(c) }

    /// 白板上的句子：«…» 标成红色，＿／（　　）画成空格线；片假名词、汉字词、汉字＋送假名不拆行
    static func board(_ s: String, _ size: CGFloat) -> AttributedString {
        var out = AttributedString()
        var plain = "", prev: Character = " "
        func flush() { out += make(plain, size, .semibold, .ja); plain = "" }
        var mark: String?
        for c in s.replacingOccurrences(of: "（　　）", with: "＿") {
            if c == "«" { flush(); mark = ""; continue }
            if c == "»", let m = mark {
                var a = make(glue(m), size, .semibold, .ja)
                a.foregroundColor = C.primary
                a.backgroundColor = C.soft
                out += a
                mark = nil; prev = " "
                continue
            }
            if mark != nil { mark!.append(c); continue }
            if c == "＿" {
                flush()
                var a = make("\u{00A0}?\u{00A0}", size, .semibold, .ja)
                a.foregroundColor = C.primary
                a.underlineStyle = .single
                out += a
                prev = " "
                continue
            }
            if (kata(prev) && kata(c)) || (isHan(prev) && (isHan(c) || hira(c))) { plain.append("\u{2060}") }
            plain.append(c)
            prev = c
        }
        flush()
        return out
    }
}

/// 全 App 的文字都用它：跟随系统字号，按中日文分别选字体
struct T: View {
    let s: String
    var size: CGFloat
    var weight: Font.Weight
    var color: Color
    var mode: Typeset.Mode
    @ScaledMetric(relativeTo: .body) private var k: CGFloat = 1

    init(_ s: String, _ size: CGFloat = 16, _ weight: Font.Weight = .regular, _ color: Color = C.text, ja: Bool = false) {
        self.s = s; self.size = size; self.weight = weight; self.color = color; mode = ja ? .ja : .mixed
    }

    var body: some View {
        Text(Typeset.make(Typeset.keep(s, mode), size * k, weight, mode))
            .foregroundColor(color)
            .lineSpacing(size * k * 0.22)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(s)
    }
}

/// 主要操作：红底白字
struct PrimaryButton: View {
    let text: String
    let action: () -> Void
    init(_ text: String, _ action: @escaping () -> Void) { self.text = text; self.action = action }
    var body: some View { Button(action: action) { ButtonFace(text: text, fg: C.onFill, bg: C.fill) }.buttonStyle(Press()) }
}

/// 次要操作：浅红底红字
struct SecondaryButton: View {
    let text: String
    let action: () -> Void
    init(_ text: String, _ action: @escaping () -> Void) { self.text = text; self.action = action }
    var body: some View { Button(action: action) { ButtonFace(text: text, fg: C.primary, bg: C.soft) }.buttonStyle(Press()) }
}

private struct ButtonFace: View {
    let text: String
    let fg: Color, bg: Color
    var body: some View {
        T(text, 16, .bold, fg).multilineTextAlignment(.center)
            .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 48)
            .background(bg, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .contentShape(Rectangle())
    }
}

struct TextButton: View {
    let text: String
    var icon: String?
    var color: Color
    var size: CGFloat
    let action: () -> Void
    init(_ text: String, icon: String? = nil, color: Color = C.primary, size: CGFloat = 16, _ action: @escaping () -> Void) {
        self.text = text; self.icon = icon; self.color = color; self.size = size; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).foregroundColor(color) }
                T(text, size, .medium, color)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }
}

/// 右上角的小按钮
struct Pill: View {
    let text: String
    let action: () -> Void
    init(_ text: String, _ action: @escaping () -> Void) { self.text = text; self.action = action }
    var body: some View {
        Button(action: action) {
            T(text, 13, .medium, C.primary).padding(.horizontal, 12).frame(minHeight: 34).background(C.soft, in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }
}

/// 只有图标的按钮
struct IconButton: View {
    let icon: String
    let label: String
    var color = C.text
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundColor(color).frame(width: 44, height: 44).contentShape(Rectangle()) }
            .buttonStyle(Press()).accessibilityLabel(label)
    }
}

/// 按下时变淡，松开恢复
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.55 : 1) }
}

extension View {
    /// 白色卡片
    func card(_ pad: CGFloat = 16) -> some View {
        frame(maxWidth: .infinity, alignment: .leading).padding(pad).background(C.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    /// 内容最宽 640，两边留 17
    func column() -> some View { frame(maxWidth: 640, alignment: .leading).frame(maxWidth: .infinity).padding(.horizontal, 17) }
}

/// 一块内容
struct Section<Content: View>: View {
    var title: String?
    @ViewBuilder let content: () -> Content
    init(_ title: String? = nil, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title { T(title, 17, .bold).padding(.bottom, 4).accessibilityAddTraits(.isHeader) }
            content()
        }
        .card()
    }
}

/// 分区标题；右边可放一个入口
struct Head: View {
    let text: String
    var more: String?
    var action: () -> Void = {}
    init(_ text: String, more: String? = nil, _ action: @escaping () -> Void = {}) { self.text = text; self.more = more; self.action = action }
    var body: some View {
        HStack {
            T(text, 18, .bold).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let more {
                Button(action: action) {
                    HStack(spacing: 4) { T(more, 14, .regular, C.sub); Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(C.sub) }
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(more).accessibilityAddTraits(.isButton)
            }
        }
        .frame(minHeight: 44)
    }
}

struct Tag: View {
    let text: String
    var color: Color
    init(_ text: String, _ color: Color = C.primary) { self.text = text; self.color = color }
    var body: some View {
        T(text, 12, .medium, color).padding(.horizontal, 7).padding(.vertical, 3)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct Chip: View {
    let text: String
    let on: Bool
    var ja = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(C.onFill) }
                T(text, 15, .medium, on ? C.onFill : C.text, ja: ja)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(on ? C.fill : C.card, in: Capsule())
            .overlay(Capsule().stroke(on ? .clear : C.outline, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(Press())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 从左到右排，放不下换行
struct Flow: Layout {
    var gap: CGFloat = 8
    private func rows(_ width: CGFloat, _ subs: Subviews) -> (frames: [CGRect], size: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, w: CGFloat = 0
        var out: [CGRect] = []
        for s in subs {
            let ideal = s.sizeThatFits(.unspecified)
            let z = ideal.width > width ? s.sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
            if x > 0 && x + z.width > width { x = 0; y += h + gap; h = 0 }
            out.append(CGRect(x: x, y: y, width: z.width, height: z.height))
            x += z.width + gap
            h = max(h, z.height)
            w = max(w, x - gap)
        }
        return (out, CGSize(width: w, height: y + h))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { rows(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, f) in zip(subviews, rows(b.width, subviews).frames) {
            s.place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: ProposedViewSize(f.size))
        }
    }
}

struct Divide: View { var body: some View { Rectangle().fill(C.line).frame(height: 1) } }

/// 细进度条
struct Bar: View {
    let value: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(C.line)
                if value > 0 { Capsule().fill(C.fill).frame(width: max(5, g.size.width * min(value, 1))) }
            }
        }
        .frame(height: 5).accessibilityHidden(true)
    }
}

/// 圆角方块里的图标或一个字
struct Tile: View {
    let mark: String
    var icon = false
    var tint = Tint.red
    var body: some View {
        Group {
            if icon { Image(systemName: mark).font(.system(size: 18, weight: .medium)).foregroundColor(tint.fg) }
            else { Text(mark).font(.custom("HiraginoSans-W6", fixedSize: 19)).foregroundColor(tint.fg) }
        }
        .frame(width: 40, height: 40).background(tint.bg, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// 白色卡片里的若干行，行与行之间有细线
struct Rows<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        // 每行自带上边线，第一行的裁掉
        LazyVStack(spacing: 0, content: content).padding(.top, -1).clipped()
            .padding(.horizontal, 15).padding(.vertical, 3)
            .background(C.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 图标＋标题＋说明的一行，放在 Rows 里
struct RowItem: View {
    let tile: Tile
    let title: String
    let sub: String
    var tail: String?
    var ja = false
    let action: () -> Void

    init(_ topic: Topic, _ title: String, _ sub: String, tail: String? = nil, ja: Bool = false, _ action: @escaping () -> Void) {
        self.init(tile: Tile(mark: topic.mark, tint: topic.tint), title: title, sub: sub, tail: tail, ja: ja, action: action)
    }
    init(icon: String, _ tint: Tint = .red, title: String, sub: String, tail: String? = nil, action: @escaping () -> Void) {
        self.init(tile: Tile(mark: icon, icon: true, tint: tint), title: title, sub: sub, tail: tail, action: action)
    }
    init(tile: Tile, title: String, sub: String, tail: String? = nil, ja: Bool = false, action: @escaping () -> Void) {
        self.tile = tile; self.title = title; self.sub = sub; self.tail = tail; self.ja = ja; self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Divide()
                HStack(spacing: 12) {
                    tile
                    VStack(alignment: .leading, spacing: 3) {
                        T(title, 16, .bold, ja: ja)
                        if !sub.isEmpty { T(sub, 13, .regular, C.sub) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let tail { T(tail, 13, .medium, C.primary) }
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(C.sub)
                }
                .padding(.vertical, 11).frame(minHeight: 66)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, sub.nonEmpty, tail].compactMap { $0 }.joined(separator: "，"))
        .accessibilityAddTraits(.isButton)
    }
}

/// 点开才显示的一段
struct Fold<Content: View>: View {
    let title: String
    @State private var open: Bool
    @ViewBuilder let content: () -> Content
    init(_ title: String, open: Bool = false, @ViewBuilder content: @escaping () -> Content) { self.title = title; _open = State(initialValue: open); self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { open.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: open ? "chevron.down" : "chevron.right").font(.system(size: 12, weight: .bold)).foregroundColor(C.primary).frame(width: 14)
                    T(title, 15, .medium, C.primary)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(open ? "已展开" : "已收起").accessibilityAddTraits(.isButton)
            if open { content() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 大字号时把并排改成上下排
struct Adaptive<Content: View>: View {
    var gap: CGFloat = 10
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let l = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
        l { content() }
    }
}

/// 可滚动的普通页面
struct Page<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12, content: content).column().padding(.top, 8).padding(.bottom, 28) }
            .background(C.bg.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// 五个栏目的首屏：大标题＋右上角入口。从别的栏目点进来时改用普通标题，能返回原页
struct RootPage<Trailing: View, Content: View>: View {
    let title: String
    let pushed: Bool
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content
    var body: some View {
        if pushed {
            Page(title: title, content: content).toolbar { ToolbarItem(placement: .primaryAction, content: trailing) }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        T(title, 25, .bold).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        trailing()
                    }
                    .frame(minHeight: 48)
                    content()
                }
                .column().padding(.top, 8).padding(.bottom, 28)
            }
            .background(C.bg.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
