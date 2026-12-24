import SwiftUI

/// 配色：暖白底、墨绿正文、深青主按钮、赭橙标变化部分；深色模式自动切换
enum C {
    private static func c(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light) })
    }
    static let bg = c(0xFBFAF5, 0x101A18)
    static let text = c(0x173C38, 0xDCE8E3)
    static let sub = c(0x60746E, 0x9DB3AC)
    static let primary = c(0x125E54, 0x7CC9B5)
    static let onPrimary = c(0xFFFFFF, 0x003A31)
    static let primaryBox = c(0xD9EAE0, 0x1F4A42)
    static let onPrimaryBox = c(0x0E3F38, 0xCDEDE3)
    static let accent = c(0xB54121, 0xF0916A)
    static let accentBox = c(0xFFEADB, 0x4A2414)
    static let onAccentBox = c(0x852F16, 0xFFD9C8)
    static let board = c(0xFFFFFF, 0x16221F)
    static let card = c(0xF2F3EC, 0x1A2724)
    static let outline = c(0xCAD7CE, 0x4A625B)
    static let line = c(0xDDE3DB, 0x2D3D39)
    static let good = c(0x1F7A62, 0x6CC7A9)
    static let bad = c(0xB54121, 0xF0916A)
    static let gold = c(0x8A6508, 0xE0B54A)
    static let hero = Color(UIColor(rgb: 0x10534B))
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

    /// 白板上的句子：«…» 标成橙色，＿／（　　）画成空格线；片假名词、汉字词、汉字＋送假名不拆行
    static func board(_ s: String, _ size: CGFloat) -> AttributedString {
        var out = AttributedString()
        var plain = "", prev: Character = " "
        func flush() { out += make(plain, size, .semibold, .ja); plain = "" }
        var mark: String?
        for c in s.replacingOccurrences(of: "（　　）", with: "＿") {
            if c == "«" { flush(); mark = ""; continue }
            if c == "»", let m = mark {
                var a = make(glue(m), size, .semibold, .ja)
                a.foregroundColor = C.accent
                a.backgroundColor = C.accentBox
                out += a
                mark = nil; prev = " "
                continue
            }
            if mark != nil { mark!.append(c); continue }
            if c == "＿" {
                flush()
                var a = make("\u{00A0}?\u{00A0}", size, .semibold, .ja)
                a.foregroundColor = C.accent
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

struct PrimaryButton: View {
    let text: String
    let action: () -> Void
    init(_ text: String, _ action: @escaping () -> Void) { self.text = text; self.action = action }
    var body: some View {
        Button(action: action) {
            T(text, 17, .bold, C.onPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(C.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(Press())
    }
}

struct SecondaryButton: View {
    let text: String
    let action: () -> Void
    init(_ text: String, _ action: @escaping () -> Void) { self.text = text; self.action = action }
    var body: some View {
        Button(action: action) {
            T(text, 16, .bold, C.primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 50)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(C.outline, lineWidth: 1.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }
}

struct TextButton: View {
    let text: String
    var icon: String?
    var color: Color
    let action: () -> Void
    init(_ text: String, icon: String? = nil, color: Color = C.primary, _ action: @escaping () -> Void) {
        self.text = text; self.icon = icon; self.color = color; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).foregroundColor(color) }
                T(text, 16, .medium, color)
            }
            .frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }
}

/// 按下时变淡，松开恢复
struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.55 : 1) }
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(C.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(C.onPrimary) }
                T(text, 15, .medium, on ? C.onPrimary : C.text, ja: ja)
            }
            .padding(.horizontal, 14).frame(minHeight: 40)
            .background(on ? C.primary : .clear, in: Capsule())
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

/// 圆角方块图标＋标题＋说明的一行
struct RowItem: View {
    let icon: String
    let title: String
    let sub: String
    var warm = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundColor(warm ? C.accent : C.primary)
                        .frame(width: 48, height: 48)
                        .background(warm ? C.accentBox : C.primaryBox, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        T(title, 16, .bold)
                        T(sub, 13, .regular, C.sub)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundColor(C.sub)
                }
                .padding(.vertical, 12).frame(minHeight: 72)
                Divide()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(sub)")
        .accessibilityAddTraits(.isButton)
    }
}

/// 可滚动的普通页面
struct Page<Content: View>: View {
    let title: String
    var large = false
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12, content: content)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
        }
        .background(C.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(large ? .large : .inline)
    }
}
