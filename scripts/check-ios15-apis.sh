#!/usr/bin/env bash
# check-ios15-apis.sh — 扫出源码里 iOS 16+ 才有的 API
#
# 为什么要单独扫：
#   之前复刻版用 NavigationStack / .topBarLeading / ContentUnavailableView 这些
#   iOS 16/17 API，编译时没限制部署目标，编译通过，但装到 iOS 15 上一点就崩。
#   现在编译目标已经锁在 iOS 15（swiftc -target arm64-apple-ios15.0），
#   编译器本身就会拦。这个脚本是第二道防线：即便有人把 target 改回去，
#   也能在 CI 里立刻看到。
#
# 用法: check-ios15-apis.sh [源码目录]
set -euo pipefail

SRC="${1:-$(cd "$(dirname "$0")/../app" && pwd)}"

# API -> 最低 iOS 版本
PATTERNS='NavigationStack|navigationDestination|topBarLeading|topBarTrailing|ContentUnavailableView|LabeledContent|presentationDetents|scrollContentBackground|toolbarBackground|visibleTaskView|phaseAnimator|keyframeAnimator|onChange(of:perform:|foregroundStyle(|.tint(|Table(of:|GridRow|ShareLink|Transferable|Copyable|Regex<'

echo "==> 扫描 $SRC 里的 iOS 16+ API"
HITS="$(grep -rInE "$PATTERNS" "$SRC" --include='*.swift' 2>/dev/null | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\\*)' || true)"

if [ -n "$HITS" ]; then
  echo "$HITS"
  echo
  echo "!! 上面这些是 iOS 16+ 才有的 API，装到 iOS 15 会闪退" >&2
  exit 1
fi
echo "    没有 iOS 16+ API"

echo
echo "==> 确认部署目标是 15.0"
if grep -q 'arm64-apple-ios15.0' "$(dirname "$0")/build-swiftui.sh"; then
  echo "    build-swiftui.sh: arm64-apple-ios15.0"
else
  echo "!! build-swiftui.sh 的 target 不是 ios15.0" >&2
  exit 1
fi
if grep -q '<key>MinimumOSVersion</key>' "$SRC/Info.plist"; then
  echo "    Info.plist 有 MinimumOSVersion"
else
  echo "!! Info.plist 缺 MinimumOSVersion" >&2
  exit 1
fi

echo
echo "检查通过"
