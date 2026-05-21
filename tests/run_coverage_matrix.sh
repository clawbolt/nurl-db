#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$SCRIPT_DIR/run_common.sh"
nurl_db_common_paths

PROFILE="${NURL_DB_COVERAGE_PROFILE:-fast}"
SKIP_PHASES="${NURL_DB_COVERAGE_SKIP_PHASES:-0}"

TOTAL_FLOOR=4200
LOGICAL_FLOOR=1050
DETERMINISTIC_FLOOR=840
FAULT_FLOOR=630
CRASH_FLOOR=630
CORRUPTION_FLOOR=420
OPS_FLOOR=420
REGRESSION_FLOOR=210

CRASH_SEED_FILE="$SCRIPT_DIR/corpus/pagev2-seeds.txt"
CRASH_HISTORY_FILE="$SCRIPT_DIR/corpus/pagev2-histories.txt"

check_floor() {
    local name="$1"
    local actual="$2"
    local floor="$3"
    if [[ "$actual" -lt "$floor" ]]; then
        echo "coverage-floor profile=$PROFILE name=$name actual=$actual floor=$floor status=fail"
        return 1
    fi
    echo "coverage-floor profile=$PROFILE name=$name actual=$actual floor=$floor status=ok"
}

check_release_floors() {
    local failures=0
    local total="${NURL_DB_COVERAGE_TOTAL:-$TOTAL_FLOOR}"
    local logical="${NURL_DB_COVERAGE_LOGICAL:-$LOGICAL_FLOOR}"
    local deterministic="${NURL_DB_COVERAGE_DETERMINISTIC:-$DETERMINISTIC_FLOOR}"
    local fault="${NURL_DB_COVERAGE_FAULT:-$FAULT_FLOOR}"
    local crash="${NURL_DB_COVERAGE_CRASH:-$CRASH_FLOOR}"
    local corruption="${NURL_DB_COVERAGE_CORRUPTION:-$CORRUPTION_FLOOR}"
    local ops="${NURL_DB_COVERAGE_OPS:-$OPS_FLOOR}"
    local regression="${NURL_DB_COVERAGE_REGRESSION:-$REGRESSION_FLOOR}"

    check_floor total "$total" "$TOTAL_FLOOR" || failures=$((failures + 1))
    check_floor logical "$logical" "$LOGICAL_FLOOR" || failures=$((failures + 1))
    check_floor deterministic "$deterministic" "$DETERMINISTIC_FLOOR" || failures=$((failures + 1))
    check_floor fault "$fault" "$FAULT_FLOOR" || failures=$((failures + 1))
    check_floor crash "$crash" "$CRASH_FLOOR" || failures=$((failures + 1))
    check_floor corruption "$corruption" "$CORRUPTION_FLOOR" || failures=$((failures + 1))
    check_floor ops "$ops" "$OPS_FLOOR" || failures=$((failures + 1))
    check_floor regression "$regression" "$REGRESSION_FLOOR" || failures=$((failures + 1))

    echo "coverage-evidence profile=$PROFILE total=$total logical=$logical deterministic=$deterministic fault=$fault crash=$crash corruption=$corruption ops=$ops regression=$regression seed_file=$CRASH_SEED_FILE history_file=$CRASH_HISTORY_FILE benchmark_value_cases=${NURL_DB_BENCH_VALUE_CASES:-${NURL_DB_BENCH_VALUE_BYTES:-64}}"
    return "$failures"
}

echo "coverage-matrix profile=$PROFILE phase=fast-suite"
if [[ "$SKIP_PHASES" != "1" ]]; then
    "$SCRIPT_DIR/run_tests.sh"
fi

if [[ "$PROFILE" == "extended" || "$PROFILE" == "release" || "$PROFILE" == "soak" ]]; then
    echo "coverage-matrix profile=$PROFILE phase=crash-safety"
    if [[ "$SKIP_PHASES" != "1" ]]; then
        "$SCRIPT_DIR/run_crash_safety.sh"
    fi
    echo "coverage-matrix profile=$PROFILE phase=soak"
    if [[ "$SKIP_PHASES" != "1" ]]; then
        "$SCRIPT_DIR/run_soak.sh"
    fi
fi

if [[ "$PROFILE" == "release" ]]; then
    echo "coverage-matrix profile=$PROFILE phase=benchmarks"
    if [[ "$SKIP_PHASES" != "1" ]]; then
        "$SCRIPT_DIR/run_benchmarks.sh"
    fi
    check_release_floors
fi

echo "coverage-matrix profile=$PROFILE status=ok package=$PKG_DIR"
