#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage:
  wait-worker.sh --worker-dir DIR [options]

Blocks until a worker reaches a terminal state. Detects four outcomes:
  - result.json is on disk and validates (primary, source=result_file)
  - result.json is on disk AND the worker pane has been idle ≥ --idle-terminal
    seconds (source=idle_with_result) — covers agents that finish but never
    emit __ORCH_DONE__, e.g. due to model hallucination of the sentinel
  - the __ORCH_DONE__ sentinel appears on the worker's cmux surface (source=sentinel)
  - the worker emitted __ORCH_NEED_HELP__ and is waiting for an answer (source=needs_help)

If watch-worker.sh is running for this worker, wait-worker reads the latest
$WORKER_DIR/state.json instead of probing cmux directly. Otherwise it falls back
to its own `cmux read-screen` polling.

Required:
  --worker-dir DIR        worker directory (contains meta.json)

Options:
  --timeout SECONDS         max wall time; default: 900 (15 min)
  --poll SECONDS            poll interval; default: 2
  --screen-lines N          screen tail size when probing directly; default: 80
  --idle-terminal SECONDS   accept result.json + this much screen idleness as
                            terminal even without the sentinel; default: 30.
                            Set to 0 to disable the idle-with-result path.
  --no-screen-check         only poll result.json; skip cmux read-screen probing
  --no-state-check          ignore $WORKER_DIR/state.json even if present
  --no-help-exit            treat needs_help like an idle screen (legacy mode); default exits 3
  --quiet                   do not print intermediate progress lines

Exit codes:
  0  worker reached terminal state (result.json valid OR sentinel observed
     OR result.json + sustained idle).
     stdout: {worker_id, agent, status, source, result_path, surface_ref}.
  1  invalid input / missing meta.json.
  2  timeout reached. stdout still contains a JSON summary with status=failed.
  3  __ORCH_NEED_HELP__ observed; orchestrator must intervene (use send-to-worker.sh).
     stdout: {worker_id, agent, status:"needs_help", source:"needs_help", reason, surface_ref}.
USAGE
}

WORKER_DIR=""
TIMEOUT=900
POLL=2
SCREEN_LINES=80
IDLE_TERMINAL=30
SCREEN_CHECK=1
STATE_CHECK=1
HELP_EXIT=1
QUIET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --worker-dir) WORKER_DIR="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    --poll) POLL="$2"; shift 2 ;;
    --screen-lines) SCREEN_LINES="$2"; shift 2 ;;
    --idle-terminal) IDLE_TERMINAL="$2"; shift 2 ;;
    --no-screen-check) SCREEN_CHECK=0; shift ;;
    --no-state-check) STATE_CHECK=0; shift ;;
    --no-help-exit) HELP_EXIT=0; shift ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "$WORKER_DIR" ]]; then usage; exit 1; fi
META="$WORKER_DIR/meta.json"
if [[ ! -s "$META" ]]; then
  echo "wait-worker: missing meta.json at $META" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VALIDATOR="$SCRIPT_DIR/validate-contract.py"

read_meta() {
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2],""))' "$META" "$1"
}

WORKER_ID="$(read_meta worker_id)"
AGENT="$(read_meta agent)"
SURFACE_REF="$(read_meta surface_ref)"
SENTINEL="$(read_meta sentinel)"
[[ -z "$SENTINEL" ]] && SENTINEL="__ORCH_DONE__ $WORKER_ID"

RESULT_PATH="$WORKER_DIR/result.json"
STATE_PATH="$WORKER_DIR/state.json"
START_TS=$(date +%s)

log_progress() {
  [[ "$QUIET" == "1" ]] && return 0
  printf '[wait-worker] %s\n' "$*" >&2
}

emit_done() {
  local status="$1" source="$2" reason="${3:-}"
  python3 -c '
import json, sys
payload = {
  "worker_id": sys.argv[1],
  "agent": sys.argv[2],
  "status": sys.argv[3],
  "source": sys.argv[4],
  "result_path": sys.argv[5],
  "surface_ref": sys.argv[6],
}
reason = sys.argv[7]
if reason:
    payload["reason"] = reason
print(json.dumps(payload))
' "$WORKER_ID" "$AGENT" "$status" "$source" "$RESULT_PATH" "$SURFACE_REF" "$reason"
}

read_state_field() {
  python3 -c 'import json,sys
try:
  data=json.load(open(sys.argv[1]))
  v=data.get(sys.argv[2])
  if v is None: print("")
  elif isinstance(v,bool): print("true" if v else "false")
  else: print(v)
except Exception:
  print("")
' "$STATE_PATH" "$1"
}

scan_sentinel_from_screen() {
  [[ "$SCREEN_CHECK" != "1" ]] && return 0
  [[ -z "$SURFACE_REF" ]] && return 0
  command -v cmux >/dev/null 2>&1 || return 0
  local screen
  screen="$(cmux read-screen --surface "$SURFACE_REF" --lines "$SCREEN_LINES" 2>/dev/null || true)"
  [[ -z "$screen" ]] && return 0
  # See watch-worker.sh:scan_sentinel for the rationale behind the relaxed regex.
  printf '%s\n' "$screen" \
    | { grep -E "^[[:space:]]*_*ORCH_DONE_*[[:space:]]+${WORKER_ID}[[:space:]]+(success|partial|failed|blocked)[[:space:]]*$" || true; } \
    | tail -n 1 \
    | awk '{print $NF}'
}

scan_needs_help_from_screen() {
  [[ "$SCREEN_CHECK" != "1" ]] && return 0
  [[ -z "$SURFACE_REF" ]] && return 0
  command -v cmux >/dev/null 2>&1 || return 0
  local screen
  screen="$(cmux read-screen --surface "$SURFACE_REF" --lines "$SCREEN_LINES" 2>/dev/null || true)"
  [[ -z "$screen" ]] && return 0
  printf '%s\n' "$screen" \
    | { grep -E "^[[:space:]]*_*ORCH_NEED_HELP_*[[:space:]]+[^<[:space:]]" || true; } \
    | tail -n 1 \
    | sed -E 's/^[[:space:]]*_*ORCH_NEED_HELP_*[[:space:]]*//'
}

log_progress "watching worker $WORKER_ID ($AGENT), surface=${SURFACE_REF:-<none>}, timeout=${TIMEOUT}s"

while :; do
  # (1) Primary: result.json on disk.
  if [[ -s "$RESULT_PATH" ]]; then
    if python3 "$VALIDATOR" "$RESULT_PATH" --quiet 2>/dev/null; then
      STATUS="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["status"])' "$RESULT_PATH")"
      log_progress "result.json valid, status=$STATUS"
      emit_done "$STATUS" result_file
      exit 0
    fi
  fi

  # (2) Watcher's state.json — preferred screen-side signal source.
  sentinel_status=""
  needs_help_now=""
  needs_help_reason=""
  state_idle_seconds=""
  if [[ "$STATE_CHECK" == "1" && -s "$STATE_PATH" ]]; then
    if [[ "$(read_state_field sentinel_seen)" == "true" ]]; then
      sentinel_status="$(read_state_field sentinel_status)"
    fi
    if [[ "$(read_state_field needs_help_pending)" == "true" ]]; then
      needs_help_now=1
      needs_help_reason="$(read_state_field needs_help_reason)"
    fi
    state_idle_seconds="$(read_state_field idle_seconds)"
  fi

  # (2a) Sentinel-optional terminal path: result.json is on disk (but did not
  # validate above) AND the pane has been idle for IDLE_TERMINAL seconds.
  # Covers the case where an agent wrote a partial/malformed result.json and
  # never emitted (or hallucinated) the sentinel. We salvage the status field
  # if readable, default to "partial", and report source=idle_with_result.
  # The original (possibly invalid) result.json is left untouched for
  # forensics; collect-results.sh tolerates it via the `errors` array.
  if (( IDLE_TERMINAL > 0 )) && [[ -s "$RESULT_PATH" && -n "$state_idle_seconds" ]]; then
    if (( state_idle_seconds >= IDLE_TERMINAL )); then
      salvaged_status="$(python3 -c '
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    s = d.get("status")
    if s in ("success", "partial", "failed", "blocked"):
        print(s)
    else:
        print("partial")
except Exception:
    print("partial")
' "$RESULT_PATH" 2>/dev/null || echo partial)"
      log_progress "result.json present but invalid + idle ${state_idle_seconds}s ≥ ${IDLE_TERMINAL}s, salvaged status=$salvaged_status"
      emit_done "$salvaged_status" idle_with_result
      exit 0
    fi
  fi

  # (3) Direct screen probe (only if no watcher state, or it was inconclusive).
  if [[ -z "$sentinel_status" && -z "$needs_help_now" ]]; then
    sentinel_status="$(scan_sentinel_from_screen || true)"
    if [[ -z "$sentinel_status" ]]; then
      reason_probe="$(scan_needs_help_from_screen || true)"
      if [[ -n "$reason_probe" ]]; then
        needs_help_now=1
        needs_help_reason="$reason_probe"
      fi
    fi
  fi

  # Sentinel branch: give result.json one extra cycle, then fall back to a synth record.
  if [[ -n "$sentinel_status" ]]; then
    log_progress "sentinel observed, status=$sentinel_status"
    sleep "$POLL"
    if [[ -s "$RESULT_PATH" ]] && python3 "$VALIDATOR" "$RESULT_PATH" --quiet 2>/dev/null; then
      STATUS="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["status"])' "$RESULT_PATH")"
      emit_done "$STATUS" result_file
      exit 0
    fi
    python3 "$VALIDATOR" "$RESULT_PATH" \
      --create-missing \
      --worker-dir "$WORKER_DIR" \
      --worker-id "$WORKER_ID" \
      --agent "$AGENT" \
      --status "$sentinel_status" \
      --quiet 2>/dev/null || true
    emit_done "$sentinel_status" sentinel
    exit 0
  fi

  # Needs-help branch: do NOT auto-resolve. Hand control back so the
  # orchestrator can answer via send-to-worker.sh.
  if [[ -n "$needs_help_now" && "$HELP_EXIT" == "1" ]]; then
    log_progress "needs_help observed: $needs_help_reason"
    emit_done "needs_help" needs_help "$needs_help_reason"
    exit 3
  fi

  # (4) Timeout.
  NOW=$(date +%s)
  if (( NOW - START_TS >= TIMEOUT )); then
    log_progress "timeout after ${TIMEOUT}s"
    python3 "$VALIDATOR" "$RESULT_PATH" \
      --create-missing \
      --worker-dir "$WORKER_DIR" \
      --worker-id "$WORKER_ID" \
      --agent "$AGENT" \
      --status failed \
      --quiet 2>/dev/null || true
    emit_done "failed" timeout
    exit 2
  fi

  sleep "$POLL"
done
