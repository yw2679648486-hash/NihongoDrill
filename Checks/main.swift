import Foundation

// 用法：checks            跑全部检查
//      checks base／n2    各跑一半
//      checks samples    打印一些 N2 题目
//      checks dump 文件   打印全部内容，供和安卓版比对
let args = CommandLine.arguments
if args.count == 3 && args[1] == "dump" {
    try! Dump.all().write(toFile: args[2], atomically: true, encoding: .utf8)
    exit(0)
}
if args.last == "samples" { N2Checks.samples(); exit(0) }
exit(Checks.run(args.count == 2 ? args[1] : nil) ? 0 : 1)
