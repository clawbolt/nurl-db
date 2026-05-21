#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/run_common.sh"

nurl_db_runner_setup crash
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

nurl_db_prepare_import_root

crash_bin="$(nurl_db_compile_rel "nurl-db/tests/crash_worker.nu" "crash_worker")"
history_bin="$(nurl_db_compile_rel "nurl-db/tests/page_crash_history_worker.nu" "page_crash_history_worker")"

for seed in $SEEDS; do
    echo "crash-safety seed=$seed"
    ( cd "$IMPORT_ROOT" && "$crash_bin" "$seed" )
    for history in $HISTORIES; do
        echo "crash-history seed=$seed history=$history profile=$PROFILE"
        ( cd "$IMPORT_ROOT" && "$history_bin" "$seed" "$history" )
    done
done
