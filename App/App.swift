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
    /// 自动化测试时才标出正确选项
    static let testing = CommandLine.arguments.contains("-uitest")

    init() {
        let dir = try! FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let file = dir.appendingPathComponent("srs.json"), n2file = dir.appendingPathComponent("n2memory.json")
        if Store.testing && CommandLine.arguments.contains("-reset") {
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: n2file)
            UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
        }
        srs = Srs(file)
        progress = Progress(PrefStore())
        n2 = N2Memory(n2file)
        // 测试时把学过的都变成到期
        let args = CommandLine.arguments
        if Store.testing, let i = args.firstIndex(of: "-days"), let d = args.at(i + 1).flatMap({ Int($0) }) { n2.today = { N2Memory.day() + d } }
        srs.changed = { [weak self] in self?.objectWillChange.send() }
        progress.changed = { [weak self] in self?.objectWillChange.send() }
        n2.changed = { [weak self] in self?.objectWillChange.send() }
        // 提前在后台把题库解析好，打开第一课不用等
        DispatchQueue.global(qos: .userInitiated).async { _ = Course.byTrack; _ = Particles.itemById; N2.preload() }
    }
}

struct QuizSpec: Hashable {
    var topics: [Topic]
    var count: Int
    var mode: Mode
    var only: String?
    var lessonId: String?
    var learnedOnly = false
    var key = UUID()

    static func lesson(_ l: Lesson) -> QuizSpec { QuizSpec(topics: [l.track.topic], count: Course.quizSize, mode: .NEW, lessonId: l.id) }
}

enum Screen: Hashable {
    case quiz(QuizSpec)
    case lesson(String, fromStart: Bool = false)
    case lessonEnd(String)
    case stepReview(String)
    case rehearse, practice, memory
    case n2Session(N2Kind, learning: Bool, key: UUID = UUID()), n2List(N2Kind), n2Detail(String), n2Settings
    case verbClass, formRules, verbList, verbDetail(String), adjRules, keigo, particleList, particleDetail(String)
}

enum Tab: Int, CaseIterable {
    case home, course, n2, review, learn
    var label: String { ["学习", "课程", "N2", "复习", "速查"][rawValue] }
    var icon: String { ["house", "book", "graduationcap", "clock.arrow.circlepath", "magnifyingglass"][rawValue] }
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
    func open(_ t: Tab) {
        paths[tab.rawValue] = []
        paths[t.rawValue] = []
        tab = t
    }
}

struct RootView: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var tts = Tts.shared
    var body: some View {
        TabView(selection: $nav.tab) {
            ForEach(Tab.allCases, id: \.self) { t in
                NavigationStack(path: $nav.paths[t.rawValue]) {
                    root(t).navigationDestination(for: Screen.self) { s in
                        ScreenView(screen: s).id(s).toolbar(.hidden, for: .tabBar)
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
        case .course: CourseView()
        case .n2: N2View()
        case .review: WrongBookView()
        case .learn: LearnView()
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
        case .rehearse: RehearseView()
        case .practice: PracticeView()
        case .memory: MemoryView()
        case .n2Session(let k, let learning, _): N2SessionView(kind: k, learning: learning, store: store)
        case .n2List(let k): N2ListView(kind: k)
        case .n2Detail(let id): N2DetailView(item: N2.item(id)!)
        case .n2Settings: N2SettingsView()
        case .verbClass: VerbClassView()
        case .formRules: FormRulesView()
        case .verbList: VerbListView()
        case .verbDetail(let k): VerbDetailView(v: Verbs.byKanji(k)!)
        case .adjRules: AdjRulesView()
        case .keigo: KeigoView()
        case .particleList: ParticleListView()
        case .particleDetail(let id): ParticleDetailView(p: Particles.byId[id]!)
        }
    }
}

/// 朗读日语：音频包里有的放录好的，没有的用系统语音。静音开关打开时也能听到，读的时候压低其他声音
final class Tts: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    enum Source: String { case clip = "正在播放", system = "系统朗读" }
    static let shared = Tts()
    @Published var missing = false
    /// 正在读哪一条
    @Published private(set) var now: (key: String, from: Source)?
    /// 上一条录音是否完整放完，供模拟器测试查看
    private(set) var done: String?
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
            if p.play() {
                player = p
                now = (key, .clip)
                // 万一没有收到放完的通知，也要恢复按钮
                DispatchQueue.main.asyncAfter(deadline: .now() + p.duration + 2) { if p === self.player && !p.isPlaying { self.finish() } }
                return
            }
        }
        guard let voice else { finish(); missing = true; return }
        let u = AVSpeechUtterance(string: text.replacingOccurrences(of: "（　　）", with: "、"))
        u.voice = voice
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        utterance = u
        now = (key, .system)
        synth.speak(u)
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
            if ok { self.done = self.now?.key }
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

    var body: some View {
        let on = tts.now?.key == (key ?? text)
        TextButton("朗读", icon: on ? "speaker.wave.3.fill" : "speaker.wave.2") { Tts.speak(text, key: key) }
            .accessibilityValue(on ? tts.now?.from.rawValue ?? "" : Store.testing && tts.done == (key ?? text) ? "录音放完" : "")
    }
}
