#!/bin/sh
# 在电脑上编译并运行逻辑检查（不需要 Mac）。用法：tools/check.sh [dump 文件 | samples]
# 完整词表不在仓库里；设置 N2_JSON 指向它就连同完整词表一起检查
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
swiftc -O -wmo -num-threads 6 -swift-version 5 -o build/checks Core/*.swift Checks/*.swift || exit 1
[ $# -gt 0 ] && exec ./build/checks "$@"
# 几部分互不相关，同时跑
./build/checks base > build/base.txt & A=$!
./build/checks v2 > build/v2.txt & B=$!
./build/checks n2 > build/n2.txt; R=$?
wait $A || R=1
wait $B || R=1
cat build/base.txt build/n2.txt build/v2.txt
exit $R
