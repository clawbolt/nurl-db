#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/run_common.sh"

nurl_db_runner_setup tests
nurl_db_prepare_import_root

# crash_worker.nu is intentionally exercised by run_crash_safety.sh so the fast
# suite keeps deterministic *_test.nu programs only.
for src in "$SCRIPT_DIR"/*_test.nu; do
    name="$(basename "$src" .nu)"
    bin="$(nurl_db_compile_rel "nurl-db/tests/$(basename "$src")" "$name")"
    out="$WORKDIR/$name.out"
    rm -f "$out"
    ( cd "$IMPORT_ROOT" && "$bin" > "$out" )
    cat "$out"
done
