#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/run_common.sh"

nurl_db_runner_setup bench
COUNT="${NURL_DB_BENCH_COUNT:-96}"
VALUE_BYTES="${NURL_DB_BENCH_VALUE_BYTES:-64}"
VALUE_CASES="${NURL_DB_BENCH_VALUE_CASES:-$VALUE_BYTES}"
LARGE_COUNT="${NURL_DB_BENCH_LARGE_COUNT:-1000}"

nurl_db_prepare_import_root
bin="$(nurl_db_compile_rel "nurl-db/tests/page_benchmark_worker.nu" "page_benchmark_worker")"

for value_case in $VALUE_CASES; do
    echo "benchmark-suite engine=page-v2 durability=sync production=true count=$COUNT value_bytes=$value_case"
    rm -rf "$IMPORT_ROOT/nurl_db_page_benchmark_worker" "$IMPORT_ROOT/nurl_db_page_benchmark_backup" "$IMPORT_ROOT/nurl_db_page_benchmark_restore"
    ( cd "$IMPORT_ROOT" && "$bin" "$COUNT" "$value_case" )
    rm -rf "$IMPORT_ROOT/nurl_db_page_benchmark_worker" "$IMPORT_ROOT/nurl_db_page_benchmark_backup" "$IMPORT_ROOT/nurl_db_page_benchmark_restore"

    if [[ "$LARGE_COUNT" != "$COUNT" ]]; then
        echo "benchmark-suite engine=page-v2 durability=sync production=true count=$LARGE_COUNT value_bytes=$value_case"
        rm -rf "$IMPORT_ROOT/nurl_db_page_benchmark_worker" "$IMPORT_ROOT/nurl_db_page_benchmark_backup" "$IMPORT_ROOT/nurl_db_page_benchmark_restore"
        ( cd "$IMPORT_ROOT" && "$bin" "$LARGE_COUNT" "$value_case" )
        rm -rf "$IMPORT_ROOT/nurl_db_page_benchmark_worker" "$IMPORT_ROOT/nurl_db_page_benchmark_backup" "$IMPORT_ROOT/nurl_db_page_benchmark_restore"
    fi
done
