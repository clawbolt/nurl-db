#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE="$(cd "$PKG_DIR/.." && pwd)"

NURLC="$WORKSPACE/nurl-repo/build/nurlc"
RUNTIME="$WORKSPACE/nurl-repo/stdlib/runtime.o"
WORKDIR="$PKG_DIR/build/bench"
IMPORT_ROOT="$PKG_DIR/build/import-root"
CLANG="${CLANG:-clang}"
COUNT="${NURL_DB_BENCH_COUNT:-96}"
VALUE_BYTES="${NURL_DB_BENCH_VALUE_BYTES:-64}"
LARGE_COUNT="${NURL_DB_BENCH_LARGE_COUNT:-1000}"

if [[ ! -x "$NURLC" ]]; then
    echo "ERROR: nurlc not found at $NURLC" >&2
    exit 2
fi
if [[ ! -f "$RUNTIME" ]]; then
    echo "ERROR: runtime.o not found at $RUNTIME" >&2
    exit 2
fi

mkdir -p "$WORKDIR" "$IMPORT_ROOT"
rm -rf "$IMPORT_ROOT/stdlib" "$IMPORT_ROOT/nurl-db"
ln -sfn "$WORKSPACE/nurl-repo/stdlib" "$IMPORT_ROOT/stdlib"
ln -sfn "$PKG_DIR" "$IMPORT_ROOT/nurl-db"

ll="$WORKDIR/page_benchmark_worker.ll"
bin="$WORKDIR/page_benchmark_worker"
rm -f "$ll" "$bin"

( cd "$IMPORT_ROOT" && "$NURLC" "nurl-db/tests/page_benchmark_worker.nu" > "$ll" )
"$CLANG" -O2 -flto "$ll" "$RUNTIME" -lm -lpthread -o "$bin"

echo "benchmark-suite engine=page-v2 durability=sync production=true count=$COUNT value_bytes=$VALUE_BYTES"
( cd "$IMPORT_ROOT" && "$bin" "$COUNT" "$VALUE_BYTES" )

if [[ "$LARGE_COUNT" != "$COUNT" ]]; then
    echo "benchmark-suite engine=page-v2 durability=sync production=true count=$LARGE_COUNT value_bytes=$VALUE_BYTES"
    ( cd "$IMPORT_ROOT" && "$bin" "$LARGE_COUNT" "$VALUE_BYTES" )
fi
