#!/usr/bin/env bash
# build-from-source.sh — 用上游 MIT 授权的 XXTouchApp 源码编一个 TrollStore 可装的 .tipa
#
# 用法: build-from-source.sh <src-dir> <out.tipa>
# 依赖: macOS + Xcode。GitHub Actions 的 macos-14 runner 自带。
#
# 上游源码是 2018 年的 iOS 7.0 工程，现代 Xcode 会拒绝，所以先改三处：
#   1) IPHONEOS_DEPLOYMENT_TARGET 7.0 -> 13.0   (Xcode 15 最低支持 12.0)
#   2) VALID_ARCHS "armv7 arm64 ..." -> arm64   (armv7 已废弃)
#   3) CODE_SIGN_IDENTITY="" / CODE_SIGNING_REQUIRED=NO（不签名，后面用 ldid 补）
#
# 注意: macOS 默认 bash 是 3.2，不能用 mapfile/readarray。
set -euo pipefail

SRC="${1:?usage: build-from-source.sh <src-dir> <out.tipa>}"
OUT="${2:?usage: build-from-source.sh <src-dir> <out.tipa>}"
LDID="${LDID:-/workspace/tools/ldid}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/xxtbuild.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

command -v xcodebuild >/dev/null 2>&1 || { echo "需要 macOS + Xcode" >&2; exit 1; }

cd "$SRC"
echo "==> 调整工程设置以适配现代 Xcode"
for pbx in XXTouchApp.xcodeproj/project.pbxproj Pods/Pods.xcodeproj/project.pbxproj; do
  [ -f "$pbx" ] || continue
  sed -i.bak -E 's/IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;/IPHONEOS_DEPLOYMENT_TARGET = 13.0;/g' "$pbx"
  sed -i.bak -E 's/VALID_ARCHS = "[^"]*";/VALID_ARCHS = "arm64";/g' "$pbx"
  sed -i.bak -E 's/ARCHS = "[^"]*";/ARCHS = "arm64";/g' "$pbx"
  rm -f "$pbx.bak"
done

echo "==> xcodebuild (Release, iphoneos, 不签名)"
xcodebuild \
  -workspace XXTouchApp.xcworkspace \
  -scheme XXTouchApp \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$WORK/DD" \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  ONLY_ACTIVE_ARCH=NO \
  ARCHS=arm64 \
  build | tee "$WORK/build.log"

APP="$(find "$WORK/DD/Build/Products" -maxdepth 2 -type d -name '*.app' | head -1)"
[ -n "$APP" ] || { echo "构建产物里没有 .app" >&2; exit 1; }
echo "    app = $APP"

echo "==> ldid ad-hoc 重签"
cd "$APP"
find . -type f | while IFS= read -r f; do
  if file -b "$f" | grep -q Mach-O; then echo "$f"; fi
done > "$WORK/machos.txt"
n=0
while IFS= read -r f; do
  n=$((n+1))
  "$LDID" -e "$f" > "$WORK/e$n.plist" 2>/dev/null || true
  if grep -q '<plist' "$WORK/e$n.plist" 2>/dev/null; then
    "$LDID" -S"$WORK/e$n.plist" "$f"
  else
    "$LDID" -S "$f"
  fi
done < "$WORK/machos.txt"
find . -type d -name '_CodeSignature' -prune -exec rm -rf {} +

echo "==> 打包 $OUT"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
mkdir -p "$WORK/pkg/Payload"
cp -a "$APP" "$WORK/pkg/Payload/"
(cd "$WORK/pkg" && zip -q -r -y -X "$OUT" Payload)
ls -la "$OUT"
echo "==> 完成"
