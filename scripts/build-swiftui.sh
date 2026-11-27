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
#
# 注意: macOS 默认 bash 是 3.2，不能用 mapfile/readarray，这里用 for + 数组。
set -euo pipefail

SRC="${1:?usage: build-swiftui.sh <app-source-dir> <out.tipa>}"
OUT="${2:?usage: build-swiftui.sh <app-source-dir> <out.tipa>}"
LDID="${LDID:-/workspace/tools/ldid}"
ENTITLEMENTS="${ENTITLEMENTS:-$(cd "$(dirname "$0")/.." && pwd)/entitlements/minimal.entitlements.plist}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/xxtswiftui.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

command -v xcrun >/dev/null 2>&1 || { echo "需要 macOS + Xcode" >&2; exit 1; }

# 在 cd 之前把 OUT 变成绝对路径，否则后面 cd "$SRC" 会让相对路径指向 app/ 里面
case "$OUT" in
  /*) OUT_ABS="$OUT" ;;
  *)  OUT_ABS="$PWD/$OUT" ;;
esac
[ -f "$ENTITLEMENTS" ] || { echo "找不到 entitlements: $ENTITLEMENTS" >&2; exit 1; }

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
TARGET=arm64-apple-ios15.0
# 编译目标锁在 iOS 15：任何 iOS 16+ 的 API 会在编译期直接报错，
# 不会等到设备上才闪退。这条是之前 iOS 15 闪退的根本防线。
DEPLOYMENT_TARGET=15.0
APPNAME=XXTouchReplica

echo "==> SDK: $SDK"
echo "==> 收集 Swift 源文件"
# 在 cd 之前把 SRC 解析成绝对路径，否则后面的 CLUA_DIR 会在 cd 之后指向错误位置
case "$SRC" in
  /*) SRC_ABS="$SRC" ;;
  *)  SRC_ABS="$PWD/$SRC" ;;
esac
cd "$SRC_ABS"
COUNT=0
for f in $(find Sources -name '*.swift' | sort); do
  SOURCES="$SOURCES $f"
  COUNT=$((COUNT+1))
done
echo "    源文件: $COUNT"
[ "$COUNT" -gt 0 ] || { echo "没有源文件" >&2; exit 1; }

echo "==> 编译 SwiftUI 源码"
# shellcheck disable=SC2086
LOGDIR="$(dirname "$OUT_ABS")"
mkdir -p "$LOGDIR"

# Lua 5.3.6 的 C 源码要一起编进去（Sources/CLua）
CLUA_DIR="$SRC_ABS/Sources/CLua"
LUA_OBJS=""
if [ -d "$CLUA_DIR" ]; then
  echo "==> 编译 Lua 5.3.6 运行时"
  LUA_BUILD="$WORK/lua"
  mkdir -p "$LUA_BUILD"
  for c in "$CLUA_DIR"/*.c; do
    base="$(basename "$c" .c)"
    case "$base" in
      lua|luac) continue ;;
    esac
    xcrun -sdk iphoneos clang -c "$c" -o "$LUA_BUILD/$base.o" \
      -target "$TARGET" -isysroot "$SDK" -O2 -w \
      -DLUA_COMPAT_5_2 -DLUA_USE_MACOSX -I"$CLUA_DIR"
    LUA_OBJS="$LUA_OBJS $LUA_BUILD/$base.o"
  done
  echo "    Lua 对象: $(echo $LUA_OBJS | wc -w) 个"
fi
if xcrun -sdk iphoneos swiftc \
  -target "$TARGET" \
  -sdk "$SDK" \
  -parse-as-library \
  -O \
  -framework SwiftUI \
  -framework UIKit \
  -framework Foundation \
  -import-objc-header "$CLUA_DIR/XXTouchReplica-Bridging-Header.h" \
  -Xcc -I"$CLUA_DIR" \
  $SOURCES \
  $LUA_OBJS \
  -o "$WORK/$APPNAME" > "$WORK/swiftc.log" 2>&1
then
  rc=0
else
  rc=$?
fi
if [ -s "$WORK/swiftc.log" ]; then
  cp "$WORK/swiftc.log" "$LOGDIR/swiftc.log" || true
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### swiftc 编译日志"
    echo
    echo '\`\`\`'
    cat "$WORK/swiftc.log"
    echo '\`\`\`'
  } >> "$GITHUB_STEP_SUMMARY" || true
fi
if [ "$rc" -ne 0 ]; then
  echo "编译失败，错误输出：" >&2
  cat "$WORK/swiftc.log" >&2
  # 把首条错误变成 annotation，公开页面上直接能看见
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    while IFS= read -r line; do
      case "$line" in
        *": error:"*) echo "::error::${line#*: }" ;;
      esac
    done < "$WORK/swiftc.log"
  fi
  exit "$rc"
fi
cat "$WORK/swiftc.log"

echo "==> 组装 .app"
APPDIR="$WORK/$APPNAME.app"
mkdir -p "$APPDIR"
cp "$WORK/$APPNAME" "$APPDIR/$APPNAME"
cp "$SRC_ABS/Info.plist" "$APPDIR/Info.plist"
if [ -d "$SRC_ABS/Resources" ]; then
  cp -a "$SRC_ABS/Resources/." "$APPDIR/"
  # .lproj 要在 .app 根目录，NSLocalizedString 才认得出语言包
  for lproj in "$APPDIR"/*.lproj; do
    [ -d "$lproj" ] || continue
    echo "    资源: $(basename "$lproj")"
  done
fi

echo "==> ldid ad-hoc 重签（保留 entitlement）"
cd "$APPDIR"
"$LDID" -S"$ENTITLEMENTS" "$APPNAME"
find . -type d -name '_CodeSignature' -prune -exec rm -rf {} +

echo "==> 校验"
"$LDID" -h "$APPNAME" | head -5

echo "==> 打包 $OUT"
mkdir -p "$(dirname "$OUT_ABS")"
rm -f "$OUT_ABS"
mkdir -p "$WORK/pkg/Payload"
cp -a "$APPDIR" "$WORK/pkg/Payload/"
(cd "$WORK/pkg" && zip -q -r -y -X "$OUT_ABS" Payload)
ls -la "$OUT_ABS"
echo "==> 完成"
