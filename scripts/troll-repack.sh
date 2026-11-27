#!/usr/bin/env bash
# troll-repack.sh — 把已解密的 iOS .tipa/.ipa 重打包成 TrollStore 可装的 .tipa
#
# 用法: troll-repack.sh <input.tipa> <output.tipa>
#
# 原理:
#   TrollStore 走 CoreTrust 漏洞（kok3shid/CVE-2022-26766 等），完全绕过 Apple 签名链。
#   装它的条件不是"有证书"，而是:
#     1) .app 里每个 Mach-O 都带一份有效的 ad-hoc 签名（CodeDirectory 存在且哈希自洽）
#     2) 需要的私有 entitlement（platform-application / task_for_pid-allow /
#        no-sandbox / no-container ...）还在
#     3) Info.plist 完整
#   ldid -S 就是做 1) 和 2) 的工具，不碰证书链。
#
#   关键细节：直接 ldid -S 空 plist 会把 entitlement 全清掉，私有权限就没了。
#   所以先 ldid -e 把每个二进制原本的 entitlement 读出来，再原样写回。
set -euo pipefail

IN="${1:?usage: troll-repack.sh <input.tipa> <output.tipa>}"
OUT="${2:?usage: troll-repack.sh <input.tipa> <output.tipa>}"
LDID="${LDID:-/workspace/tools/ldid}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/trollrepack.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

command -v "$LDID" >/dev/null 2>&1 || { echo "找不到 ldid: $LDID" >&2; exit 1; }
command -v file   >/dev/null 2>&1 || { echo "缺少 file 命令" >&2; exit 1; }
command -v zip    >/dev/null 2>&1 || { echo "缺少 zip 命令" >&2; exit 1; }

echo "==> 解包 $IN"
cd "$WORK"
unzip -q "$IN"
APP="$(find . -maxdepth 2 -type d -name '*.app' | head -1)"
if [ -z "$APP" ]; then echo "找不到 .app 目录" >&2; exit 1; fi
echo "    app = $APP"

mkdir -p ents
find "$APP" -type f | while IFS= read -r f; do
  if file -b "$f" | grep -q Mach-O; then echo "$f"; fi
done > list.txt
TOTAL="$(wc -l < list.txt)"
echo "    Mach-O 数量: $TOTAL"
[ "$TOTAL" -gt 0 ] || { echo "没有 Mach-O" >&2; exit 1; }

echo "==> 提取每个 Mach-O 的原始 entitlement"
n=0
while IFS= read -r f; do
  n=$((n+1))
  "$LDID" -e "$f" > "ents/$n.plist" 2>/dev/null || true
  if ! grep -q '<plist' "ents/$n.plist" 2>/dev/null; then
    rm -f "ents/$n.plist"
  fi
done < list.txt
echo "    带 entitlement 的: $(ls ents | wc -l)"

echo "==> 清除旧签名 + ldid ad-hoc 重签"
find "$APP" -type d -name '_CodeSignature' -prune -exec rm -rf {} +
n=0
while IFS= read -r f; do
  n=$((n+1))
  if [ -f "ents/$n.plist" ]; then
    "$LDID" -S"ents/$n.plist" "$f"
  else
    "$LDID" -S "$f"
  fi
done < list.txt
echo "    重签完成"

echo "==> 校验签名"
fail=0
while IFS= read -r f; do
  "$LDID" -h "$f" > chk.txt 2>&1 || true
  if ! grep -q 'CodeDirectory' chk.txt; then
    echo "    !! 签名缺失: $f" >&2; fail=1
  fi
done < list.txt
if [ "$fail" -ne 0 ]; then echo "签名校验失败" >&2; exit 1; fi

echo "==> 打包 $OUT"
mkdir -p "$(dirname "$OUT")"
rm -f "$OUT"
zip -q -r -y -X "$OUT" Payload
ls -la "$OUT"
echo "==> 完成"
