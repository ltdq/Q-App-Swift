#!/usr/bin/env bash
# 在 Linux 上真实编译 QApp/State/WorkspaceState.swift（配合 QAppCore 构建产物与最小 CoreGraphics shim），
# 运行搜索分页/搜索词状态/页面与浮层标志等纯逻辑检查。不涉及 SwiftUI。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWIFT_BIN="${QAPP_SWIFT_BIN:-/home/cy/.cache/swift-toolchain/usr/bin}"
if [ ! -x "$SWIFT_BIN/swift" ]; then
  SWIFT_BIN="$(dirname "$(command -v swift)")"
fi
if [ ! -x "$SWIFT_BIN/swift" ]; then
  echo "run_state_checks: 找不到 swift 工具链（可用 QAPP_SWIFT_BIN 指定）" >&2
  exit 1
fi
export PATH="$SWIFT_BIN:$PATH"
TOOLCHAIN_LIB="$(cd "$SWIFT_BIN/.." && pwd)/lib/swift/linux"
if [ -d "$TOOLCHAIN_LIB" ]; then
  export LD_LIBRARY_PATH="$TOOLCHAIN_LIB${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
# 与 run_core_tests.sh 相同：swift-build/FoundationXML 在新发行版上需要 libxml2.so.2。
for candidate in "${QAPP_LIBXML2_DIR:-}" \
  "$HOME/Project/kernel-project/lineage-24.0/prebuilts/clang/host/linux-x86/clang-r547379/lib"; do
  if [ -n "$candidate" ] && [ -e "$candidate/libxml2.so.2" ]; then
    export LD_LIBRARY_PATH="$LD_LIBRARY_PATH${LD_LIBRARY_PATH:+:}$candidate"
    break
  fi
done

(cd "$ROOT/QAppCore" && swift build >/dev/null 2>&1)
BIN_PATH="$(cd "$ROOT/QAppCore" && swift build --show-bin-path 2>/dev/null | tail -n 1)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

# Linux 的 Foundation 已包含 CGRect/CGSize/CGFloat；提供一个只 re-export Foundation 的 CoreGraphics 模块，
# 让 `import CoreGraphics` 的源文件可以在 Linux 上通过真实类型检查。
cat > "$OUT/CoreGraphicsShim.swift" <<'SHIM'
@_exported import Foundation
SHIM
"$SWIFT_BIN/swiftc" -emit-module -parse-as-library -module-name CoreGraphics \
  "$OUT/CoreGraphicsShim.swift" -emit-module-path "$OUT/CoreGraphics.swiftmodule"

OBJECTS=()
while IFS= read -r object; do OBJECTS+=("$object"); done < <(find "$BIN_PATH/QAppCore.build" -name '*.swift.o' | sort)
"$SWIFT_BIN/swiftc" \
  -I "$OUT" -I "$BIN_PATH/Modules" \
  -Xcc -fmodule-map-file="$ROOT/QAppCore/Sources/CSQLite/module.modulemap" \
  "$ROOT/QApp/Util/TextUtilities.swift" \
  "$ROOT/QApp/State/WorkspaceState.swift" \
  "$ROOT/scripts/state_checks/main.swift" \
  "${OBJECTS[@]}" \
  -lsqlite3 -o "$OUT/state_checks"
"$OUT/state_checks"
