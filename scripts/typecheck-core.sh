#!/usr/bin/env bash
# typecheck-core.sh — 在不依赖 iOS SDK 的机器上做类型检查
#
# 用途: 快速抓 Swift 层的类型错误（tuple 推断、闭包签名、泛型），
# 不用等 CI 的 macOS runner 跑一轮才发现。
#
# macOS 上用系统自带的 CommonCrypto；Linux 上造最小 stub。
# 只 typecheck 不依赖 SwiftUI/Combine 的那部分源码
# （网络层、Lua 层、设置模型、文件模型）。
# SwiftUI 视图只能靠 CI 的真 SDK 编译验证。
#
# 用法: typecheck-core.sh [repo-root]
set -uo pipefail

ROOT="${1:-$(cd "$(dirname "$0")/.." && pwd)}"
APP="$ROOT/app"
SW="${SW:-swiftc}"
STUBS="$ROOT/.typecheck-stubs"

# Combine stub（Linux 没有，SwiftUI 依赖它但我们要 typecheck 用了 Combine 的模型）
mkdir -p "$STUBS/combine"
cat > "$STUBS/combine/Combine.swift" <<'EOF'
// stub: 最小 Combine 声明，只为本地类型检查
import Foundation
open class ObservableObject {
    public init() {}
    public func objectWillChange() {}
}
@propertyWrapper public struct Published<Value> {
    public var wrappedValue: Value
    public var projectedValue: Published<Value> { self }
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public init(initialValue: Value) { self.wrappedValue = initialValue }
}
EOF
(cd "$STUBS/combine" && "$SW" -emit-module -module-name Combine \
  -emit-module-path Combine.swiftmodule Combine.swift) >/dev/null 2>&1 \
  || { echo "Combine stub 编译失败" >&2; exit 1; }

command -v "$SW" >/dev/null 2>&1 || { echo "需要 swiftc" >&2; exit 1; }

EXTRA_ARGS=""
if [ "$(uname -s)" != "Darwin" ]; then
  echo "==> 准备 CommonCrypto stub（Linux）"
  rm -rf "$STUBS/CommonCrypto.h" "$STUBS/module.modulemap"
  mkdir -p "$STUBS"
  cat > "$STUBS/CommonCrypto.h" <<'EOF'
#ifndef STUB_COMMONCRYPTO_H
#define STUB_COMMONCRYPTO_H
#include <stddef.h>
typedef unsigned int CC_LONG;
#define CC_SHA256_DIGEST_LENGTH 32
#define CC_MD5_DIGEST_LENGTH 16
#define CC_SHA1_DIGEST_LENGTH 20
typedef int CCHmacAlgorithm;
static const CCHmacAlgorithm kCCHmacAlgSHA256 = 0;
extern void CCHmac(CCHmacAlgorithm, const void*, size_t, const void*, size_t, unsigned char*);
extern unsigned char CC_SHA1(const void*, CC_LONG, unsigned char*);
extern unsigned char CC_MD5(const void*, CC_LONG, unsigned char*);
#endif
EOF
  cat > "$STUBS/module.modulemap" <<'EOF'
module CommonCrypto {
    header "CommonCrypto.h"
    export *
}
EOF
  EXTRA_ARGS="-Xcc -I$STUBS -Xcc -fmodule-map-file=$STUBS/module.modulemap -Xcc -fmodules"
else
  echo "==> 用系统 CommonCrypto"
fi

echo "==> typecheck（网络层 / Lua 层 / 设置模型 / 文件模型）"
cd "$APP" || exit 1

"$SW" -typecheck \
  -I "$STUBS/combine" \
  $EXTRA_ARGS \
  -Xcc -ISources/CLua \
  -Xcc -DLUA_COMPAT_5_2 -Xcc -DLUA_USE_IOS \
  -import-objc-header Sources/CLua/XXTouchReplica-Bridging-Header.h \
  Sources/Network/CloudApiSigner.swift \
  Sources/Network/CloudApiClient.swift \
  Sources/Network/DaemonClient.swift \
  Sources/Network/DeviceIdentity.swift \
  Sources/Lua/LuaRuntime.swift \
  Sources/Support/ObservedSettings.swift \
  Sources/Support/FeatureGate.swift \
  Sources/Support/BundleResources.swift \
  Sources/Scripts/ScriptRunner.swift \
  Sources/Support/L10n.swift \
  Sources/Explorer/FileEntry.swift

rc=$?
rm -rf "$STUBS"
if [ "$rc" -ne 0 ]; then
  echo "typecheck 失败" >&2
  exit "$rc"
fi
echo "typecheck 通过"
