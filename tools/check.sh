#!/bin/sh
# 在电脑上编译并运行逻辑检查（不需要 Mac）。用法：tools/check.sh [dump 文件]
cd "$(dirname "$0")/.." || exit 1
mkdir -p build
swiftc -O -swift-version 5 -o build/checks Core/*.swift Checks/*.swift && ./build/checks "$@"
