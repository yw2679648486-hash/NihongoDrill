import Foundation

// 用法：checks            跑全部检查
//      checks dump 文件   打印全部内容，供和安卓版比对
let args = CommandLine.arguments
if args.count == 3 && args[1] == "dump" {
    try! Dump.all().write(toFile: args[2], atomically: true, encoding: .utf8)
    exit(0)
}
exit(Checks.run() ? 0 : 1)
