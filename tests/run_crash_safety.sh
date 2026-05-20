#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE="$(cd "$PKG_DIR/.." && pwd)"

NURLC="$WORKSPACE/nurl-repo/build/nurlc"
RUNTIME="$WORKSPACE/nurl-repo/stdlib/runtime.o"
WORKDIR="$PKG_DIR/build/crash"
IMPORT_ROOT="$PKG_DIR/build/import-root"
CLANG="${CLANG:-clang}"
PROFILE="${NURL_DB_COVERAGE_PROFILE:-fast}"

case "$PROFILE" in
    fast)
        DEFAULT_SEEDS="17 42 99 123 2026"
        DEFAULT_HISTORIES="0"
        ;;
    extended|soak)
        DEFAULT_SEEDS="17 42 99 123 2026"
        DEFAULT_HISTORIES="0 1 2 3"
        ;;
    release)
        DEFAULT_SEEDS="$(grep -v '^#' "$SCRIPT_DIR/corpus/pagev2-seeds.txt" | tr '\n' ' ')"
        DEFAULT_HISTORIES="$(grep -v '^#' "$SCRIPT_DIR/corpus/pagev2-histories.txt" | awk '{print $1}' | tr '\n' ' ')"
        ;;
    *)
        echo "unknown coverage profile: $PROFILE" >&2
        exit 2
        ;;
esac

SEEDS="${NURL_DB_CRASH_SEEDS:-$DEFAULT_SEEDS}"
HISTORIES="${NURL_DB_CRASH_HISTORIES:-$DEFAULT_HISTORIES}"

mkdir -p "$WORKDIR" "$IMPORT_ROOT"
rm -rf "$IMPORT_ROOT/stdlib" "$IMPORT_ROOT/nurl-db"
ln -sfn "$WORKSPACE/nurl-repo/stdlib" "$IMPORT_ROOT/stdlib"
ln -sfn "$PKG_DIR" "$IMPORT_ROOT/nurl-db"

compile_worker() {
    local rel="$1"
    local name="$2"
    local ll="$WORKDIR/$name.ll"
    local bin="$WORKDIR/$name"
    rm -f "$ll" "$bin"
    ( cd "$IMPORT_ROOT" && "$NURLC" "$rel" > "$ll" )
    "$CLANG" -O2 -flto "$ll" "$RUNTIME" -lm -lpthread -o "$bin"
    printf '%s\n' "$bin"
}

crash_bin="$(compile_worker "nurl-db/tests/crash_worker.nu" "crash_worker")"
history_bin="$(compile_worker "nurl-db/tests/page_crash_history_worker.nu" "page_crash_history_worker")"

for seed in $SEEDS; do
    echo "crash-safety seed=$seed"
    ( cd "$IMPORT_ROOT" && "$crash_bin" "$seed" )
    for history in $HISTORIES; do
        echo "crash-history seed=$seed history=$history profile=$PROFILE"
        ( cd "$IMPORT_ROOT" && "$history_bin" "$seed" "$history" )
    done
done
