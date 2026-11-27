#!/usr/bin/env bash
# check-no-license.sh — 确认复刻版里没有激活授权 / 购买这一层的实现
#
# 复刻版不做激活授权：没有 12/16 位授权码、没有设备绑定、没有解绑次数、
# 没有试用倒计时、没有 Buy License 入口。所有功能直接可用。
#
# 用法: check-no-license.sh [源码目录]
set -euo pipefail

SRC="${1:-$(dirname "$0")/../app}"
fail=0

echo "==> 扫描源码里的授权机制标识"
# 只查机制标识，不查 "license" 这个词本身 —— 注释里说明原版行为时允许出现。
PATTERN='purchasedProduct|SKProduct|productRequest|IAPHelper|IAPShare|XXPaymentViewController|XXTEMoreActivation|XXTEMoreLicense|purchaseButton|trialDays|remainingUnbind|isPurchasedProductsIdentifier'

# 去掉注释行再扫：注释里说明原版行为时允许提到这些名字。
if grep -rInE "$PATTERN" "$SRC" --include='*.swift' 2>/dev/null \
     | grep -vE '^[^:]+:[0-9]+:[[:space:]]*(//|///|\*|/*)' ; then
  echo "!! 发现授权机制标识（上面列出的行）" >&2
  fail=1
else
  echo "    没有授权机制标识"
fi

echo
echo "==> 扫描资源里的购买 / 授权路径"
if grep -rInE 'XXTOUCH_BUY_URL|LICENSE_LOG_PATH|xxtouch\.app/buy|bind_code\.log' "$SRC" 2>/dev/null; then
  echo "!! 资源里还有购买或授权路径" >&2
  fail=1
else
  echo "    资源里没有购买或授权路径"
fi

echo
echo "==> 确认功能全开"
if grep -q 'static let isUnlocked: Bool = true' "$SRC/Sources/Support/FeatureGate.swift"; then
  echo "    FeatureGate.isUnlocked = true"
else
  echo "!! FeatureGate.isUnlocked 不是 true" >&2
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "检查未通过" >&2
  exit 1
fi
echo "检查通过：无激活授权逻辑，功能全开"
