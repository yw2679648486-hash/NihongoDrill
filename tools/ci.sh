#!/bin/sh
# 同时排多台机器，留下最先开工的一台，等到结束并打印错误。用法：tools/ci.sh <标记>
cd "$(dirname "$0")/.." || exit 1
TAG="${1:-$(date +%H%M%S)}"
for r in macos-26 macos-latest macos-15; do
  for t in 1 2 3 4; do gh workflow run build.yml -f runner=$r -f ref_tag="$TAG" >/dev/null && break; sleep 5; done
done
W=""
for _ in $(seq 180); do
  sleep 10
  L=$(gh run list -w build.yml -L 10 --json databaseId,displayTitle,status -q ".[]|select(.displayTitle|endswith(\" $TAG\"))|\"\(.databaseId) \(.displayTitle)\"") || continue
  for id in $(echo "$L" | cut -d' ' -f1); do
    n=$(gh api "repos/{owner}/{repo}/actions/runs/$id/jobs" -q '[.jobs[]|select(.name=="ipa" and .status!="queued")]|length') || continue
    [ "$n" = 1 ] && W=$id && break
  done
  [ -n "$W" ] && break
done
[ -z "$W" ] && { echo "半小时内没有机器开工"; exit 1; }
for id in $(echo "$L" | cut -d' ' -f1); do [ "$id" != "$W" ] && gh run cancel "$id" >/dev/null 2>&1; done
echo "run $W"
for _ in 1 2 3; do
  while [ "$(gh run view "$W" --json status -q .status)" != completed ]; do sleep 15; done
  # 没排到机器的任务会显示“取消”，只重排这些
  C=$(gh run view "$W" --json jobs -q '.jobs[]|select(.conclusion=="cancelled")|.databaseId')
  [ -z "$C" ] && break
  for j in $C; do gh run rerun "$W" --job "$j" && echo "重排 $j"; sleep 20; done
done
gh run view "$W" --json jobs -q '.jobs[]|"\(.name) \(.conclusion)"'
gh run view "$W" --log 2>/dev/null | grep -E 'error|warning: |Test Case.*(passed|failed)|iOS-[0-9]+-[0-9]+ iPhone|Xcode [0-9]' | sed -E 's/^([^\t]*)\t[^\t]*\t[0-9TZ:.-]+ /\1 /' | sort -u | head -80
