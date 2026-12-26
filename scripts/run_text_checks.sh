#!/usr/bin/env bash
# 在 Linux 工具链上真实编译并运行纯 Swift 的文本工具（LaTeX → Unicode、段落切分、字母编号）。
# 不依赖 Xcode / SwiftUI。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWIFT_BIN="${QAPP_SWIFT_BIN:-/home/cy/.cache/swift-toolchain/usr/bin}"
if [ ! -x "$SWIFT_BIN/swiftc" ]; then
  SWIFT_BIN="$(dirname "$(command -v swiftc)")"
fi
if [ ! -x "$SWIFT_BIN/swiftc" ]; then
  echo "run_text_checks: 找不到 swiftc（可用 QAPP_SWIFT_BIN 指定工具链 bin 目录）" >&2
  exit 1
fi
TOOLCHAIN_LIB="$(cd "$SWIFT_BIN/.." && pwd)/lib/swift/linux"
if [ -d "$TOOLCHAIN_LIB" ]; then
  export LD_LIBRARY_PATH="$TOOLCHAIN_LIB${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
"$SWIFT_BIN/swiftc" -O "$ROOT/QApp/Util/TextUtilities.swift" "$ROOT/scripts/text_checks/main.swift" -o "$OUT/text_checks"
"$OUT/text_checks"
