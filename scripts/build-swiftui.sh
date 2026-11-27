#!/usr/bin/env bash
# build-swiftui.sh — 把复刻版 SwiftUI 源码编译成 TrollStore 可装的 .tipa
#
# 用法: build-swiftui.sh <app-source-dir> <out.tipa>
#
# 为什么不用 xcodebuild:
#   SwiftPM 的 target 在 iOS 上只出 .framework，不出 .app。直接用 swiftc 按 iOS
#   SDK 交叉编译，再手工拼 .app 目录（Info.plist + 可执行文件 + Resources），
#   最后 ldid 补 ad-hoc 签名、zip 成 Payload/ 结构的 .tipa。
#
# 依赖: macOS + Xcode（GitHub Actions macos-14 runner 自带）。不需要开发者证书。
set -euo pipefail

SRC="${1:?usage: build-swiftui.sh <app-source-dir> <out.tipa>}"
OUT="${2:?usage: build-swiftui.sh <app-source-dir> <out.tipa>}"
LDID="${LDID:-/workspace/tools/ldid}"
ENTITLEMENTS="${ENTITLEMENTS:-$(dirname "$0")/../entitlements/minimal.entitlements.plist}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/xxtswiftui.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

command -v xcrun >/dev/null 2>&1 || { echo "需要 macOS + Xcode" >&2; exit 1; }

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
TARGET=arm64-apple-ios16.0
BUNDLE_ID=com.xxtouch.XXTExplorer
APPNAME=XXTExplorer

echo "==> SDK: $SDK"
echo "==> 编译 SwiftUI 源码"
cd "$SRC"
mapfile -t SOURCES < <(find Sources -name '*.swift' | sort)
echo "    源文件: ${#SOURCES[@]}"
xcrun -sdk iphoneos swiftc \
  -target "$TARGET" \
  -sdk "$SDK" \
  -parse-as-library \
  -O \
  -framework SwiftUI \
  -framework UIKit \
  -framework Foundation \
  "${SOURCES[@]}" \
  -o "$WORK/$APPNAME"

echo "==> 组装 .app"
APPDIR="$WORK/$APPNAME.app"
mkdir -p "$APPDIR"
cp "$WORK/$APPNAME" "$APPDIR/$APPNAME"
cp Info.plist "$APPDIR/Info.plist"
mkdir -p "$APPDIR/Resources"
if [ -d Resources ]; then cp -a Resources/. "$APPDIR/Resources/"; fi

echo "==> ldid ad-hoc 重签（保留 entitlement）"
cd "$APPDIR"
"$LDID" -S"$ENTITLEMENTS" "$APPNAME"
find . -type d -name '_CodeSignature' -prune -exec rm -rf {} +

echo "==> 校验"
"$LDID" -h "$APPNAME" | head -5

echo "==> 打包 $OUT"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
mkdir -p "$WORK/pkg/Payload"
cp -a "$APPDIR" "$WORK/pkg/Payload/"
(cd "$WORK/pkg" && zip -q -r -y -X "$OUT" Payload)
ls -la "$OUT"
echo "==> 完成"
