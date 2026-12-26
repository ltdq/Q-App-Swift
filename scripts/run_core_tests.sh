#!/usr/bin/env bash
# 在 Linux 上用 Swift 6 工具链运行 QAppCore 的 SPM 测试。
#
#   scripts/run_core_tests.sh                  # 全量测试
#   scripts/run_core_tests.sh --filter UUIDv7  # 传给 swift test 的额外参数
#
# 可用环境变量：
#   QAPP_SWIFT_BIN    Swift 工具链 bin 目录（默认 /home/cy/.cache/swift-toolchain/usr/bin，否则用 PATH 里的 swift）
#   QAPP_LIBXML2_DIR  含 libxml2.so.2 的目录（Swift 6.0.3 的 swift-build/FoundationXML 在部分新发行版上需要）

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [ -n "${QAPP_SWIFT_BIN:-}" ]; then
  SWIFT_BIN="$QAPP_SWIFT_BIN"
elif [ -x /home/cy/.cache/swift-toolchain/usr/bin/swift ]; then
  SWIFT_BIN=/home/cy/.cache/swift-toolchain/usr/bin
else
  SWIFT_BIN="$(dirname "$(command -v swift)")"
fi

if [ ! -x "$SWIFT_BIN/swift" ]; then
  echo "run_core_tests: 找不到 swift 工具链（$SWIFT_BIN/swift）" >&2
  exit 1
fi

export PATH="$SWIFT_BIN:$PATH"
TOOLCHAIN_LIB="$(cd "$SWIFT_BIN/.." && pwd)/lib/swift/linux"
if [ -d "$TOOLCHAIN_LIB" ]; then
  export LD_LIBRARY_PATH="$TOOLCHAIN_LIB${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

# 只影响 swift-build 工具本身：系统若只有 libxml2.so.16，可用 QAPP_LIBXML2_DIR 指定含 .so.2 的目录。
for candidate in "${QAPP_LIBXML2_DIR:-}" \
  "$HOME/Project/kernel-project/lineage-24.0/prebuilts/clang/host/linux-x86/clang-r547379/lib"; do
  if [ -n "$candidate" ] && [ -e "$candidate/libxml2.so.2" ]; then
    export LD_LIBRARY_PATH="$LD_LIBRARY_PATH${LD_LIBRARY_PATH:+:}$candidate"
    break
  fi
done

cd "$ROOT/QAppCore"
exec swift test "$@"
