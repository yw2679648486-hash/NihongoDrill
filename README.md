# 变形助词通（iOS）

日语动词／形容词变形、助词、敬语的学习与刷题 App。SwiftUI，iOS 16 以上，完全离线。

- `Core/` 题库、课程、复习算法（纯 Swift，不依赖界面）
- `Core/N2*.swift`、`Core/Fsrs.swift` N2 单词和语法记忆；词表 `n2.json` 不在仓库里，没有它时用自编的小样例
- `Core/VoicePack.swift` 读取朗读音频包 `n2voice.bin`；仓库里的是样例词的小包，包里没有的用系统语音
- `Core/Records.swift`、`Core/Session.swift`、`Core/Drill.swift`、`Core/Search.swift` 收藏笔记与错题索引、一组练习的存档、专项抽题、离线搜索
- `App/` 界面
- `Checks/` 逻辑检查，电脑上运行 `sh tools/check.sh`
- `UITests/` 模拟器流程与截图
- `VERSION` 版本号，安装包文件名会带上它

编译：GitHub Actions 的 `build`，产物是未签名 IPA，需自行签名安装。

复习间隔用 FSRS-6，公式和默认参数来自 [py-fsrs](https://github.com/open-spaced-repetition/py-fsrs)（MIT，© 2022 Open Spaced Repetition）。

部分例句改编自 [Tatoeba](https://tatoeba.org)，CC BY 2.0 FR。

朗读音频由 [VOICEVOX](https://voicevox.hiroshiba.jp/) 合成：单词和变形 VOICEVOX:No.7，例句 VOICEVOX:玄野武宏。再次使用这些音频须遵守 VOICEVOX 和各音声库的使用条款。
