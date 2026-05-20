#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

PROFILE="${NURL_DB_COVERAGE_PROFILE:-fast}"

echo "coverage-matrix profile=$PROFILE phase=fast-suite"
"$SCRIPT_DIR/run_tests.sh"

if [[ "$PROFILE" == "extended" || "$PROFILE" == "release" || "$PROFILE" == "soak" ]]; then
    echo "coverage-matrix profile=$PROFILE phase=crash-safety"
    "$SCRIPT_DIR/run_crash_safety.sh"
    echo "coverage-matrix profile=$PROFILE phase=soak"
    "$SCRIPT_DIR/run_soak.sh"
fi

if [[ "$PROFILE" == "release" ]]; then
    echo "coverage-matrix profile=$PROFILE phase=benchmarks"
    "$SCRIPT_DIR/run_benchmarks.sh"
fi

echo "coverage-matrix profile=$PROFILE status=ok package=$PKG_DIR"
