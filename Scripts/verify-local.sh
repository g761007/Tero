#!/bin/bash
# 本機跑完 CI 的每一項檢查。
#
# 執行的是與 .github/workflows/ci.yml 相同的檢查，順序也相同；合併前先在本機
# 跑過，不必等 CI 才知道結果。CI 分不到機器時，最後印出的那段摘要就是合併的依據
# （規則在 README 的「開發」一節）。
#
# 用法：./Scripts/verify-local.sh [destination]
#   不給就由 Scripts/resolve-simulator.sh 挑一台——它一律解析成 UDID，
#   而且只接受 iOS 26+（理由見那支腳本）。要指定機型用 TERO_DEVICE。
set -uo pipefail
cd "$(dirname "$0")/.."

if [ $# -gt 0 ]; then
  DEST="$1"
elif [ -n "${TERO_DESTINATION:-}" ]; then
  DEST="$TERO_DESTINATION"
else
  DEST=$(./Scripts/resolve-simulator.sh) || exit 1
fi
export TERO_DESTINATION="$DEST"
LOGS=$(mktemp -d)
status=0

step() { printf '\n=== %s ===\n' "$1"; }
report() {
  if [ "$1" -eq 0 ]; then echo "✓ $2"; else echo "✗ $2（完整輸出：$3）"; status=1; fi
}

# 準備：與 CI 的準備步驟相同，缺了就直接停，不讓後面每一項都報出誤導的錯。
# CI 固定在 Xcode 26；本機的 Xcode 可能更新，這裡接受 26 以上。
sdk=$(xcrun --sdk iphonesimulator --show-sdk-version 2>/dev/null)
if [ "${sdk%%.*}" -lt 26 ] 2>/dev/null || [ -z "$sdk" ]; then
  echo "✗ 需要 iOS 26 以上的 Simulator SDK，目前是「${sdk:-沒有}」。"
  exit 1
fi
for tool in xcodegen pod; do
  command -v "$tool" > /dev/null 2>&1 || { echo "✗ 找不到 ${tool}。安裝：brew install xcodegen cocoapods"; exit 1; }
done

# 摘要要對得上同一個 commit：開始與結束各記一次，中途變過就不算數。
HEAD_SHA=$(git rev-parse HEAD)
clean() { [ "$(git rev-parse HEAD)" = "$HEAD_SHA" ] && [ -z "$(git status --porcelain)" ]; }
clean && started_clean=1 || started_clean=0

echo "HEAD:        $HEAD_SHA"
echo "destination: $DEST"

step "1/5 守門"
./Scripts/check-no-resources.sh > "$LOGS/guards.log" 2>&1
report $? "資源守門" "$LOGS/guards.log"
./Scripts/check-no-private-api.sh >> "$LOGS/guards.log" 2>&1
report $? "私有 API 守門" "$LOGS/guards.log"
./Scripts/check-appearance-update-pairing.sh >> "$LOGS/guards.log" 2>&1
report $? "外觀更新請求成對守門" "$LOGS/guards.log"
./Scripts/check-drag-gesture-wiring.sh >> "$LOGS/guards.log" 2>&1
report $? "拖曳手勢接線守門" "$LOGS/guards.log"
./Scripts/check-shell-locale-safety.sh >> "$LOGS/guards.log" 2>&1
report $? "shell 變數展開的 locale 安全" "$LOGS/guards.log"
./Scripts/check-public-api.sh > "$LOGS/api.log" 2>&1
code=$?
grep -E "^✓|^✗" "$LOGS/api.log"
[ $code -ne 0 ] && sed -n '/^✗/,/^$/p' "$LOGS/api.log" | head -30
report $code "公開 API 守門" "$LOGS/api.log"
# TOOLCHAINS 的理由見 ci.yml 的同一步；Xcode 裝了 Metal Toolchain 元件的機器都需要。
TOOLCHAINS=com.apple.dt.toolchain.XcodeDefault ./Scripts/check-podspec.sh >> "$LOGS/guards.log" 2>&1
report $? "podspec 與 Objective-C 整合" "$LOGS/guards.log"

step "2/5 Objective-C Demo（source drop）"
( cd Demo/ObjCDemo && xcodegen generate && \
  xcodebuild build -project ObjCDemo.xcodeproj -scheme ObjCDemo -destination "$DEST" ) \
  > "$LOGS/objc-demo.log" 2>&1
report $? "Objective-C Demo" "$LOGS/objc-demo.log"

step "3/5 Swift Demo（SPM）"
( cd Demo/SwiftDemo && xcodegen generate && \
  xcodebuild build -project SwiftDemo.xcodeproj -scheme SwiftDemo -destination "$DEST" ) \
  > "$LOGS/swift-demo.log" 2>&1
report $? "Swift Demo" "$LOGS/swift-demo.log"

step "4/5 Swift 測試"
xcodebuild test -scheme Tero -destination "$DEST" > "$LOGS/tests.log" 2>&1
code=$?
test_summary=$(grep -E "Executed [0-9]+ tests, with" "$LOGS/tests.log" | tail -1 | sed 's/^[[:space:]]*//')
echo "$test_summary"
# 跳過數要看得見：71 個測試用 XCTSkipUnless(isFloatingAvailable) 守著 iOS 26，
# 在舊 runtime 上會整批跳過而仍然回報 0 failures。
skipped=$(grep -c "was skipped" "$LOGS/tests.log" 2>/dev/null) || skipped=0
[ "$skipped" -gt 0 ] && echo "  （跳過 $skipped 個；FloatingGlass 的測試需要 iOS 26+）"
[ $code -ne 0 ] && grep -E "error:.*\.swift" "$LOGS/tests.log" | head -10
report $code "Swift 測試" "$LOGS/tests.log"

step "5/5 Demo 啟動"
./Scripts/check-demos-launch.sh > "$LOGS/launch.log" 2>&1
code=$?
grep -E "^✓|^✗" "$LOGS/launch.log"
report $code "Demo 啟動" "$LOGS/launch.log"

printf '\n'
[ $status -ne 0 ] && echo "有項目未通過，log 在 $LOGS"

echo "--- 摘要 ---"
echo "commit：   $HEAD_SHA"
if [ "$started_clean" -eq 1 ] && clean; then
  echo "工作目錄： 乾淨"
else
  echo "工作目錄： 有未提交的修改，或執行中途變過——這次結果不能當合併的依據"
fi
echo "Xcode：    $(xcodebuild -version | paste -sd ' ' -)"
echo "測試：     ${test_summary:-沒有結果}（跳過 $skipped 個）"
echo "總時間：   $((SECONDS / 60)) 分 $((SECONDS % 60)) 秒"
if [ $status -eq 0 ]; then echo "結果：     全部通過"; else echo "結果：     有項目未通過"; fi
exit $status
