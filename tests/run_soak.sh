#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE="$(cd "$PKG_DIR/.." && pwd)"

NURLC="$WORKSPACE/nurl-repo/build/nurlc"
RUNTIME="$WORKSPACE/nurl-repo/stdlib/runtime.o"
WORKDIR="$PKG_DIR/build/soak"
IMPORT_ROOT="$PKG_DIR/build/import-root"
CLANG="${CLANG:-clang}"
ITERATIONS="${NURL_DB_SOAK_ITERATIONS:-3}"
SEEDS="${NURL_DB_SOAK_SEEDS:-17 42 99 123 2026}"

mkdir -p "$WORKDIR" "$IMPORT_ROOT"
rm -rf "$IMPORT_ROOT/stdlib" "$IMPORT_ROOT/nurl-db"
ln -sfn "$WORKSPACE/nurl-repo/stdlib" "$IMPORT_ROOT/stdlib"
ln -sfn "$PKG_DIR" "$IMPORT_ROOT/nurl-db"

compile_test() {
    local rel="$1"
    local name="$2"
    local ll="$WORKDIR/$name.ll"
    local bin="$WORKDIR/$name"
    rm -f "$ll" "$bin"
    ( cd "$IMPORT_ROOT" && "$NURLC" "$rel" > "$ll" )
    "$CLANG" -O2 -flto "$ll" "$RUNTIME" -lm -lpthread -o "$bin"
    printf '%s\n' "$bin"
}

random_bin="$(compile_test "nurl-db/tests/page_randomized_ops_test.nu" "page_randomized_ops_test")"
crash_bin="$(compile_test "nurl-db/tests/crash_worker.nu" "crash_worker")"

iter=0
while [[ "$iter" -lt "$ITERATIONS" ]]; do
    for seed in $SEEDS; do
        derived=$((seed + iter * 1009))
        echo "soak iteration=$iter seed=$derived randomized"
        ( cd "$IMPORT_ROOT" && "$random_bin" "$derived" )
        echo "soak iteration=$iter seed=$derived crash"
        ( cd "$IMPORT_ROOT" && "$crash_bin" "$derived" )
    done
    iter=$((iter + 1))
done
