#!/usr/bin/env bash
set -euo pipefail

NURL_DB_COMMON_CALLER="${BASH_SOURCE[1]}"

nurl_db_common_paths() {
    SCRIPT_DIR="$(cd "$(dirname "$NURL_DB_COMMON_CALLER")" && pwd)"
    PKG_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
    WORKSPACE="$(cd "$PKG_DIR/.." && pwd)"
}

nurl_db_runner_setup() {
    local build_name="$1"
    nurl_db_common_paths
    NURLC="$WORKSPACE/nurl-repo/build/nurlc"
    RUNTIME="$WORKSPACE/nurl-repo/stdlib/runtime.o"
    WORKDIR="$PKG_DIR/build/$build_name"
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
}

nurl_db_prepare_import_root() {
    mkdir -p "$WORKDIR" "$IMPORT_ROOT"
    rm -rf "$IMPORT_ROOT/stdlib" "$IMPORT_ROOT/nurl-db"
    ln -sfn "$WORKSPACE/nurl-repo/stdlib" "$IMPORT_ROOT/stdlib"
    ln -sfn "$PKG_DIR" "$IMPORT_ROOT/nurl-db"
}

nurl_db_compile_rel() {
    local rel="$1"
    local name="$2"
    local ll="$WORKDIR/$name.ll"
    local bin="$WORKDIR/$name"
    rm -f "$ll" "$bin"
    ( cd "$IMPORT_ROOT" && "$NURLC" "$rel" > "$ll" )
    "$CLANG" -O2 -flto "$ll" "$RUNTIME" -lm -lpthread -o "$bin"
    printf '%s\n' "$bin"
}
