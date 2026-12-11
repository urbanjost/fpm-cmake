#!/usr/bin/env bash
# Usage:
#
# Run
#    bash scripts/cases.sh
# for the full suite, or
#    SKIP_SLOW=1 bash scripts/cases.sh
# to skip |stdlib| compilation during rapid iteration.
#
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="/tmp/fpm_cmake_scratch_$(date +%Y%m%d_%H%M%S)_$$"
LOG_FILE="/tmp/fpm-cmake.log"

mkdir -p "$SCRATCH"
trap 'rm -rf "$SCRATCH"' EXIT

# Copy cases excluding any leftover build directories or generated files
for case_dir in "$REPO_ROOT"/cases/*; do
    [ -d "$case_dir" ] || continue
    case_name="$(basename "$case_dir")"
    if [ "${SKIP_SLOW:-0}" = "1" ] && [ "$case_name" = "stress_test" ]; then
        echo "SKIP: $case_name (SKIP_SLOW=1)"
        continue
    fi
    mkdir -p "$SCRATCH/$case_name"
    tar -C "$case_dir" \
        --exclude='build' \
        --exclude='build-cmake' \
        --exclude='CMakeLists.txt' \
        --exclude='*.out' \
        -cf - . | tar -C "$SCRATCH/$case_name" -xf -
done

: > "$LOG_FILE"
PASSED=0
FAILED=0
FAILED_NAMES=()

cd "$SCRATCH"
for NAME in *; do
    [ -d "$NAME" ] || continue
    echo "============================================================" | tee -a "$LOG_FILE"
    echo "RUNNING CASE: $NAME" | tee -a "$LOG_FILE"
    echo "============================================================" | tee -a "$LOG_FILE"

    if (
        set -euo pipefail
        cd "$NAME"
        bash test.sh
    ) >> "$LOG_FILE" 2>&1; then
        echo "[PASS] $NAME"
        PASSED=$((PASSED + 1))
    else
        echo "[FAIL] $NAME (see $LOG_FILE)"
        FAILED=$((FAILED + 1))
        FAILED_NAMES+=("$NAME")
    fi
done

echo ""
echo "Summary: $PASSED passed, $FAILED failed (full log: $LOG_FILE)"
if [ "$FAILED" -gt 0 ]; then
    echo "Failed cases: ${FAILED_NAMES[*]}"
    exit 1
fi
