#!/usr/bin/env bash
#
# verify.sh — single "is everything green?" entrypoint for the cmux skills package.
#
# Runs:
#   1. cmux-orchestrate package tests (script syntax, runner generation,
#      result-contract validation, launch templates, result collection).
#   2. Every demo game's test suite (node --test) under games/.
#
# Neither stage requires cmux.app or any AI CLI to be installed.
#
# Usage:
#   scripts/verify.sh            # run everything
#   scripts/verify.sh --quiet    # only print the summary + failures
#
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

PASS=0
FAIL=0
declare -a FAILED=()

log()  { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }
head() { [ "$QUIET" -eq 1 ] || printf '\n\033[1m==> %s\033[0m\n' "$*"; }

run() {
  # run <label> <cmd...>
  local label="$1"; shift
  if [ "$QUIET" -eq 1 ]; then
    # Capture child output; surface it only when the stage fails.
    local out
    if out="$("$@" 2>&1)"; then
      PASS=$((PASS + 1))
    else
      FAIL=$((FAIL + 1))
      FAILED+=("$label")
      printf '\n\033[1m==> %s (FAILED)\033[0m\n' "$label"
      printf '%s\n' "$out"
    fi
  else
    head "$label"
    if "$@"; then
      PASS=$((PASS + 1))
      log "  ✓ $label"
    else
      FAIL=$((FAIL + 1))
      FAILED+=("$label")
      log "  ✗ $label"
    fi
  fi
}

# 1. Orchestrator package tests
ORCH_TESTS=".claude/skills/cmux-orchestrate/scripts/run-tests.sh"
if [ -x "$ORCH_TESTS" ]; then
  run "cmux-orchestrate package tests" "$ORCH_TESTS"
elif [ -f "$ORCH_TESTS" ]; then
  run "cmux-orchestrate package tests" bash "$ORCH_TESTS"
else
  log "  (skipped: $ORCH_TESTS not found)"
fi

# 2. Demo game suites
if command -v npm >/dev/null 2>&1; then
  for pkg in games/*/package.json; do
    [ -e "$pkg" ] || continue
    dir="$(dirname "$pkg")"
    name="$(basename "$dir")"
    run "demo: $name (npm test)" bash -c "cd '$dir' && npm test --silent"
  done
else
  log "  (skipped demo suites: npm not on PATH)"
fi

# Summary
printf '\n\033[1m=== verify summary ===\033[0m\n'
printf '  passed: %d\n' "$PASS"
printf '  failed: %d\n' "$FAIL"
if [ "$FAIL" -gt 0 ]; then
  printf '  failed stages:\n'
  for f in "${FAILED[@]}"; do printf '    - %s\n' "$f"; done
  exit 1
fi
printf '  \033[32mall green\033[0m\n'
