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
# 依赖: macOS + Xcode（GitHub Actions macos-15 runner 自带）。不需要开发者证书。
#
# 注意: macOS 默认 bash 是 3.2，不能用 mapfile/readarray/PIPESTATUS。
set -uo pipefail

SRC="${1:?usage: build-swiftui.sh <app-source-dir> <out.tipa>}"
OUT="${2:?usage: build-swiftui.sh <app-source-dir> <out.tipa>}"
LDID="${LDID:-/workspace/tools/ldid}"
ENTITLEMENTS="${ENTITLEMENTS:-$(cd "$(dirname "$0")/.." && pwd)/entitlements/minimal.entitlements.plist}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/xxtswiftui.XXXXXX")"
LOGDIR=""

# 所有输出先落到 $WORK/build.log，失败时把日志复制出去，
# 避免 set -e 在中途退出导致日志丢失（之前就是这么查不到原因的）。
BUILD_LOG="$WORK/build.log"
: > "$BUILD_LOG"

log() { echo "$*" | tee -a "$BUILD_LOG"; }

cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

fail() {
  echo "" | tee -a "$BUILD_LOG"
  echo "构建失败: $1" | tee -a "$BUILD_LOG" >&2
  if [ -n "$LOGDIR" ]; then
    mkdir -p "$LOGDIR"
    cp "$BUILD_LOG" "$LOGDIR/build.log" 2>/dev/null || true
  fi
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
      echo "### 构建失败"
      echo
      echo '````'
      cat "$BUILD_LOG"
      echo '````'
    } >> "$GITHUB_STEP_SUMMARY" || true
  fi
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    while IFS= read -r line; do
      case "$line" in
        *": error:"*) echo "::error::${line#*: }" ;;
      esac
    done < "$BUILD_LOG"
  fi
  exit "${2:-1}"
}

command -v xcrun >/dev/null 2>&1 || fail "需要 macOS + Xcode"

# 全部路径在 cd 之前就解析成绝对路径，否则 cd 之后相对路径会指到 app/ 里面去。
case "$OUT" in
  /*) OUT_ABS="$OUT" ;;
  *)  OUT_ABS="$PWD/$OUT" ;;
esac
case "$SRC" in
  /*) SRC_ABS="$SRC" ;;
  *)  SRC_ABS="$PWD/$SRC" ;;
esac
LOGDIR="$(dirname "$OUT_ABS")"
mkdir -p "$LOGDIR"

[ -f "$ENTITLEMENTS" ] || fail "找不到 entitlements: $ENTITLEMENTS"
[ -d "$SRC_ABS" ] || fail "找不到源码目录: $SRC_ABS"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)" || fail "拿不到 iphoneos SDK"
TARGET=arm64-apple-ios15.0
# 编译目标锁在 iOS 15：任何 iOS 16+ 的 API 会在编译期直接报错，
# 不会等到设备上才闪退。这条是之前 iOS 15 闪退的根本防线。
APPNAME=XXTouchReplica
CLUA_DIR="$SRC_ABS/Sources/CLua"

log "==> SDK: $SDK"
log "==> 目标: $TARGET"

log "==> 收集 Swift 源文件"
cd "$SRC_ABS" || fail "进不去 $SRC_ABS"
SOURCES=""
COUNT=0
for f in $(find Sources -name '*.swift' | sort); do
  SOURCES="$SOURCES $f"
  COUNT=$((COUNT+1))
done
log "    源文件: $COUNT"
[ "$COUNT" -gt 0 ] || fail "没有源文件"

log "==> 编译 Lua 5.3.6 运行时"
LUA_OBJS=""
if [ -d "$CLUA_DIR" ]; then
  LUA_BUILD="$WORK/lua"
  mkdir -p "$LUA_BUILD"
  for c in "$CLUA_DIR"/*.c; do
    base="$(basename "$c" .c)"
    case "$base" in
      lua|luac) continue ;;
    esac
    if ! xcrun -sdk iphoneos clang -c "$c" -o "$LUA_BUILD/$base.o" \
      -target "$TARGET" -isysroot "$SDK" -O2 -w \
      -DLUA_COMPAT_5_2 -DLUA_USE_MACOSX -I"$CLUA_DIR" >> "$BUILD_LOG" 2>&1; then
      fail "Lua 编译失败: $base.c"
    fi
    LUA_OBJS="$LUA_OBJS $LUA_BUILD/$base.o"
  done
  log "    Lua 对象: $(echo $LUA_OBJS | wc -w) 个"
else
  fail "找不到 Lua 源码目录: $CLUA_DIR"
fi

log "==> 编译 SwiftUI 源码"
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
  -o "$WORK/$APPNAME" >> "$BUILD_LOG" 2>&1; then
  rc=0
else
  rc=$?
fi
if [ "$rc" -ne 0 ]; then
  fail "swiftc 编译失败 (exit $rc)"
fi
log "    编译成功"

log "==> 组装 .app"
APPDIR="$WORK/$APPNAME.app"
mkdir -p "$APPDIR"
cp "$WORK/$APPNAME" "$APPDIR/$APPNAME" || fail "复制可执行文件失败"
cp "$SRC_ABS/Info.plist" "$APPDIR/Info.plist" || fail "复制 Info.plist 失败"
if [ -d "$SRC_ABS/Resources" ]; then
  cp -a "$SRC_ABS/Resources/." "$APPDIR/" || fail "复制资源失败"
  for lproj in "$APPDIR"/*.lproj; do
    [ -d "$lproj" ] || continue
    log "    资源: $(basename "$lproj")"
  done
fi

log "==> ldid ad-hoc 重签（保留 entitlement）"
cd "$APPDIR" || fail "进不去 $APPDIR"
"$LDID" -S"$ENTITLEMENTS" "$APPNAME" >> "$BUILD_LOG" 2>&1 || fail "ldid 签名失败"
find . -type d -name '_CodeSignature' -prune -exec rm -rf {} +

log "==> 校验"
"$LDID" -h "$APPNAME" 2>&1 | head -5 | tee -a "$BUILD_LOG"

log "==> 打包 $OUT_ABS"
rm -f "$OUT_ABS"
mkdir -p "$WORK/pkg/Payload"
cp -a "$APPDIR" "$WORK/pkg/Payload/" || fail "组装 Payload 失败"
(cd "$WORK/pkg" && zip -q -r -y -X "$OUT_ABS" Payload) || fail "zip 失败"
cp "$BUILD_LOG" "$LOGDIR/build.log" 2>/dev/null || true
ls -la "$OUT_ABS" | tee -a "$BUILD_LOG"
log "==> 完成"
