#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSPACE="$(cd "$PKG_DIR/.." && pwd)"

NURLC="$WORKSPACE/nurl-repo/build/nurlc"
RUNTIME="$WORKSPACE/nurl-repo/stdlib/runtime.o"
WORKDIR="$PKG_DIR/build/tests"
IMPORT_ROOT="$PKG_DIR/build/import-root"
CLANG="${CLANG:-clang}"

if [[ ! -x "$NURLC" ]]; then
    echo "ERROR: nurlc not found at $NURLC" >&2
    exit 2
fi
if [[ ! -f "$RUNTIME" ]]; then
    echo "ERROR: runtime.o not found at $RUNTIME" >&2
    exit 2
fi

mkdir -p "$WORKDIR"
mkdir -p "$IMPORT_ROOT"
rm -rf "$IMPORT_ROOT/stdlib" "$IMPORT_ROOT/nurl-db"
ln -sfn "$WORKSPACE/nurl-repo/stdlib" "$IMPORT_ROOT/stdlib"
ln -sfn "$PKG_DIR" "$IMPORT_ROOT/nurl-db"

# crash_worker.nu is intentionally exercised by run_crash_safety.sh so the fast
# suite keeps deterministic *_test.nu programs only.
for src in "$SCRIPT_DIR"/*_test.nu; do
    name="$(basename "$src" .nu)"
    ll="$WORKDIR/$name.ll"
    bin="$WORKDIR/$name"
    out="$WORKDIR/$name.out"
    rm -f "$ll" "$bin" "$out"
    rel="nurl-db/tests/$(basename "$src")"
    ( cd "$IMPORT_ROOT" && "$NURLC" "$rel" > "$ll" )
    "$CLANG" -O2 -flto "$ll" "$RUNTIME" -lm -lpthread -o "$bin"
    ( cd "$IMPORT_ROOT" && "$bin" > "$out" )
    cat "$out"
done
