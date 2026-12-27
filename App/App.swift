import AVFoundation
import SwiftUI

@main
struct NihongoApp: App {
    @StateObject private var store = Store()
    @StateObject private var nav = Nav()

    init() {
        let color: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor(C.text)]
        UINavigationBar.appearance().titleTextAttributes = color
        UINavigationBar.appearance().largeTitleTextAttributes = color
    }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store).environmentObject(nav).tint(C.primary)
                .preferredColorScheme(Store.testing && CommandLine.arguments.contains("-dark") ? .dark : nil)
        }
    }
}

/// 界面用的数据入口：错题本和课程进度变化时刷新界面
final class Store: ObservableObject {
    let srs: Srs
    let progress: Progress
    let n2: N2Memory
    let rec: Records
    let drafts: Drafts
    /// 自动化测试时才标出正确选项
    static let testing = CommandLine.arguments.contains("-uitest")

    init() {
        let dir = try! FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let file = dir.appendingPathComponent("srs.json"), n2file = dir.appendingPathComponent("n2memory.json")
        let recFile = dir.appendingPathComponent("records.json"), draftFile = dir.appendingPathComponent("drafts.json")
        if Store.testing && CommandLine.arguments.contains("-reset") {
            for f in [file, n2file, recFile, draftFile] { try? FileManager.default.removeItem(at: f) }
            UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        }
        srs = Srs(file)
        progress = Progress(PrefStore())
        n2 = N2Memory(n2file)
        rec = Records(recFile)
        drafts = Drafts(draftFile, rec)
        // 测试时把学过的都变成到期
        let args = CommandLine.arguments
        if Store.testing, let i = args.firstIndex(of: "-days"), let d = args.at(i + 1).flatMap({ Int($0) }) { n2.today = { N2Memory.day() + d } }
        srs.changed = { [weak self] in self?.objectWillChange.send() }
        progress.changed = { [weak self] in self?.objectWillChange.send() }
        n2.changed = { [weak self] in self?.objectWillChange.send() }
        rec.changed = { [weak self] in self?.objectWillChange.send() }
        // 提前在后台把题库解析好，打开第一课不用等
        DispatchQueue.global(qos: .userInitiated).async { _ = Course.byTrack; _ = Particles.itemById; N2.preload(); Search.preload(); Topic.allCases.forEach { _ = Drill.all($0) } }
    }
}

enum Screen: Hashable {
    // 上课和答题，隐藏底栏
    case quiz(QuizSpec)
    case lesson(String, fromStart: Bool = false)
    case lessonEnd(String)
    case stepReview(String)
    case n2Session(N2Kind, learning: Bool, key: UUID = UUID())
    // 别的栏目的首屏，从快捷入口进来，返回后还在原页
    case bank, courses, review(ReviewTab), ref
    case search, shelf, book(N2Kind), plan, notes, voice, about, rehearse, practice, memory, drill(Topic)
    case n2List(N2Kind), verbClass, formRules, verbList, adjRules, keigo, particleList
    /// 某个条目的详情，键见 Records
    case entry(String)

    var immersive: Bool {
        switch self {
        case .quiz, .lesson, .lessonEnd, .stepReview, .n2Session: return true
        default: return false
        }
    }
}

enum Tab: Int, CaseIterable {
    case home, bank, course, review, me
    var label: String { ["学习", "题库", "课程", "复习", "我的"][rawValue] }
    var icon: String { ["book", "doc.text", "graduationcap", "clock.arrow.circlepath", "person"][rawValue] }
}

final class Nav: ObservableObject {
    @Published var tab = Tab.home
    @Published var paths: [[Screen]] = Array(repeating: [], count: Tab.allCases.count)

    func go(_ s: Screen) { paths[tab.rawValue].append(s) }
    func back() { if !paths[tab.rawValue].isEmpty { paths[tab.rawValue].removeLast() } }
    func replace(_ s: Screen) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            let i = tab.rawValue
            paths[i] = paths[i].dropLast() + [s]
        }
    }
    /// 回到学习首页；其他栏目停在原来的位置
    func home() {
        paths[tab.rawValue] = []
        paths[Tab.home.rawValue] = []
        tab = .home
    }
}

struct RootView: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var tts = Tts.shared
    var body: some View {
        TabView(selection: $nav.tab) {
            ForEach(Tab.allCases, id: \.self) { t in
                // 上课和答题时藏起底栏。同一栏里各层页面要给出同样的设置，否则从二级页面进答题时藏不掉
                let bar = nav.paths[t.rawValue].last?.immersive == true ? Visibility.hidden : .visible
                NavigationStack(path: $nav.paths[t.rawValue]) {
                    root(t).toolbar(bar, for: .tabBar).navigationDestination(for: Screen.self) { s in
                        ScreenView(screen: s).id(s).toolbar(bar, for: .tabBar)
                    }
                }
                .tabItem { Label(t.label, systemImage: t.icon) }
                .tag(t)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .alert("没有日语语音", isPresented: $tts.missing) { Button("好") {} } message: {
            Text("请在 设置 → 辅助功能 → 朗读内容 → 声音 里下载日语语音。")
        }
    }

    @ViewBuilder private func root(_ t: Tab) -> some View {
        switch t {
        case .home: HomeView()
        case .bank: BankView()
        case .course: CourseView()
        case .review: ReviewView()
        case .me: MeView()
        }
    }
}

struct ScreenView: View {
    let screen: Screen
    @EnvironmentObject var store: Store
    var body: some View {
        switch screen {
        case .quiz(let q): QuizView(spec: q, store: store)
        case .lesson(let id, let fromStart): LessonView(lesson: Course.byId[id]!, fromStart: fromStart, store: store)
        case .lessonEnd(let id): LessonEndView(l: Course.byId[id]!)
        case .stepReview(let id): StepReviewView(stepId: id)
        case .n2Session(let k, let learning, _): N2SessionView(kind: k, learning: learning, store: store)
        case .bank: BankView(pushed: true)
        case .courses: CourseView(pushed: true)
        case .review(let t): ReviewView(tab: t, pushed: true)
        case .ref: LearnView()
        case .search: SearchView()
        case .shelf: ShelfView()
        case .book(let k): BookView(kind: k)
        case .plan: PlanView()
        case .notes: NotesView()
        case .voice: VoiceView()
        case .about: AboutView()
        case .rehearse: RehearseView()
        case .practice: PracticeView()
        case .memory: MemoryView()
        case .drill(let t): DrillView(topic: t, store: store)
        case .n2List(let k): N2ListView(kind: k)
        case .verbClass: VerbClassView()
        case .formRules: FormRulesView()
        case .verbList: VerbListView()
        case .adjRules: AdjRulesView()
        case .keigo: KeigoView()
        case .particleList: ParticleListView()
        case .entry(let key): EntryView(key: key)
        }
    }
}

/// 朗读的个人设置；默认不自动读、只读一遍
enum VoicePrefs {
    static let auto = "voice.auto", times = "voice.times"
    static var isAuto: Bool { UserDefaults.standard.bool(forKey: auto) }
    static var repeats: Int { min(max(UserDefaults.standard.integer(forKey: times), 1), 3) }
}

/// 朗读日语：音频包里有的放录好的，没有的用系统语音。静音开关打开时也能听到，读的时候压低其他声音
final class Tts: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    enum Source: String { case clip = "正在播放", system = "系统朗读" }
    static let shared = Tts()
    @Published var missing = false
    /// 正在读哪一条
    @Published private(set) var now: (key: String, from: Source)?
    /// 上一条录音怎么结束的，供模拟器测试查看
    private(set) var done: (key: String, how: String)?
    private var player: AVAudioPlayer?
    private var utterance: AVSpeechUtterance?
    private var turn = 0
    /// 音频会话启动较慢，放到后台做，界面不停顿
    private let queue = DispatchQueue(label: "tts", qos: .userInitiated)
    private let synth = AVSpeechSynthesizer()
    private let voice = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "ja-JP" }
        .max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "ja-JP")

    override init() {
        super.init()
        synth.delegate = self
    }

    /// key：单词用 id（同样的假名声调可能不同），句子就是原文
    static func speak(_ text: String, key: String? = nil) { shared.say(text, key ?? text) }
    static func speak(_ c: Conj) { shared.say(c.reading, c.clip) }
    /// 打开了自动朗读才读
    static func auto(_ s: (text: String, key: String)) { if VoicePrefs.isAuto { shared.say(s.text, s.key) } }
    /// 换题或离开页面时停下
    static func stop() { shared.halt() }

    private func halt() {
        turn += 1
        guard now != nil || player != nil || utterance != nil else { return }
        player?.stop()
        synth.stopSpeaking(at: .immediate)
        finish()
    }

    private func say(_ text: String, _ key: String) {
        turn += 1
        let t = turn
        player?.stop()
        player = nil
        utterance = nil
        done = nil
        now = nil
        synth.stopSpeaking(at: .immediate)
        queue.async {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
            try? session.setActive(true)
            let p = VoicePack.shared?.clip(key).flatMap { try? AVAudioPlayer(data: $0, fileTypeHint: "public.aac-audio") }
            p?.prepareToPlay()
            // 准备期间又点了别的，就不放这一条
            DispatchQueue.main.async { if t == self.turn { self.start(p, text, key) } }
        }
    }

    private func start(_ p: AVAudioPlayer?, _ text: String, _ key: String) {
        if let p {
            p.delegate = self
            let n = VoicePrefs.repeats
            p.numberOfLoops = n - 1
            if p.play() {
                player = p
                now = (key, .clip)
                // 万一没有收到放完的通知，也要恢复按钮
                DispatchQueue.main.asyncAfter(deadline: .now() + p.duration * Double(n) + 5) { if p === self.player && !p.isPlaying { self.done = (key, "录音没有通知"); self.finish() } }
                return
            }
        }
        guard let voice else { finish(); missing = true; return }
        let u = AVSpeechUtterance(string: text.replacingOccurrences(of: "（　　）", with: "、"))
        u.voice = voice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        now = (key, .system)
        for i in 0..<VoicePrefs.repeats {
            let v = i == 0 ? u : u.copy() as! AVSpeechUtterance
            utterance = v
            synth.speak(v)
        }
    }

    private func finish() {
        player = nil
        utterance = nil
        now = nil
        queue.async { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async { if u === self.utterance { self.finish() } }
    }

    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) {
        DispatchQueue.main.async {
            guard p === self.player else { return }
            self.done = self.now.map { (key: $0.key, how: ok ? "录音放完" : "录音中断") }
            self.finish()
        }
    }
}

struct SpeakButton: View {
    let text: String
    var key: String?
    @ObservedObject private var tts = Tts.shared

    init(text: String, key: String? = nil) { self.text = text; self.key = key }
    init(_ c: Conj) { text = c.reading; key = c.clip }
    init(_ s: (text: String, key: String)) { text = s.text; key = s.key }

    var body: some View {
        let on = tts.now?.key == (key ?? text)
        TextButton("朗读", icon: on ? "speaker.wave.3.fill" : "speaker.wave.2") { Tts.speak(text, key: key) }
            .accessibilityValue(on ? tts.now?.from.rawValue ?? "" : Store.testing && tts.done?.key == (key ?? text) ? tts.done!.how : "")
    }
}
