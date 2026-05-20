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
SEEDS="${NURL_DB_CRASH_SEEDS:-17 42 99 123 2026}"

mkdir -p "$WORKDIR" "$IMPORT_ROOT"
rm -rf "$IMPORT_ROOT/stdlib" "$IMPORT_ROOT/nurl-db"
ln -sfn "$WORKSPACE/nurl-repo/stdlib" "$IMPORT_ROOT/stdlib"
ln -sfn "$PKG_DIR" "$IMPORT_ROOT/nurl-db"

ll="$WORKDIR/crash_worker.ll"
bin="$WORKDIR/crash_worker"
rm -f "$ll" "$bin"

( cd "$IMPORT_ROOT" && "$NURLC" "nurl-db/tests/crash_worker.nu" > "$ll" )
"$CLANG" -O2 -flto "$ll" "$RUNTIME" -lm -lpthread -o "$bin"

for seed in $SEEDS; do
    echo "crash-safety seed=$seed"
    ( cd "$IMPORT_ROOT" && "$bin" "$seed" )
done
