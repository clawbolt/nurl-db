#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/run_common.sh"

nurl_db_runner_setup soak
PROFILE="${NURL_DB_COVERAGE_PROFILE:-soak}"

case "$PROFILE" in
    fast)
        DEFAULT_ITERATIONS=1
        DEFAULT_SEEDS="17"
        DEFAULT_HISTORIES="0"
        ;;
    extended)
        DEFAULT_ITERATIONS=1
        DEFAULT_SEEDS="17 42 99 123 2026"
        DEFAULT_HISTORIES="0 1 2 3"
        ;;
    release)
        DEFAULT_ITERATIONS=3
        DEFAULT_SEEDS="$(grep -v '^#' "$SCRIPT_DIR/corpus/pagev2-seeds.txt" | tr '\n' ' ')"
        DEFAULT_HISTORIES="$(grep -v '^#' "$SCRIPT_DIR/corpus/pagev2-histories.txt" | awk '{print $1}' | tr '\n' ' ')"
        ;;
    soak)
        DEFAULT_ITERATIONS=3
        DEFAULT_SEEDS="17 42 99 123 2026"
        DEFAULT_HISTORIES="0 1 2 3"
        ;;
    *)
        echo "unknown coverage profile: $PROFILE" >&2
        exit 2
        ;;
esac

ITERATIONS="${NURL_DB_SOAK_ITERATIONS:-$DEFAULT_ITERATIONS}"
SEEDS="${NURL_DB_SOAK_SEEDS:-$DEFAULT_SEEDS}"
HISTORIES="${NURL_DB_SOAK_HISTORIES:-$DEFAULT_HISTORIES}"

nurl_db_prepare_import_root

random_bin="$(nurl_db_compile_rel "nurl-db/tests/page_randomized_ops_test.nu" "page_randomized_ops_test")"
crash_bin="$(nurl_db_compile_rel "nurl-db/tests/crash_worker.nu" "crash_worker")"
history_bin="$(nurl_db_compile_rel "nurl-db/tests/page_crash_history_worker.nu" "page_crash_history_worker")"

iter=0
while [[ "$iter" -lt "$ITERATIONS" ]]; do
    for seed in $SEEDS; do
        derived=$((seed + iter * 1009))
        echo "soak iteration=$iter seed=$derived randomized"
        ( cd "$IMPORT_ROOT" && "$random_bin" "$derived" )
        echo "soak iteration=$iter seed=$derived crash"
        ( cd "$IMPORT_ROOT" && "$crash_bin" "$derived" )
        for history in $HISTORIES; do
            history_seed=$((derived + history * 101))
            echo "soak iteration=$iter seed=$history_seed history=$history crash-history"
            ( cd "$IMPORT_ROOT" && "$history_bin" "$history_seed" "$history" )
        done
    done
    iter=$((iter + 1))
done
