#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage:
  close-worker.sh --worker-dir DIR [options]

Gracefully shuts down a worker's cmux surface. Reads meta.json for the
surface_ref + agent + launch mode, then attempts an agent-aware quit sequence
before falling back to Ctrl+C and cmux close-surface.

Required:
  --worker-dir DIR        worker directory written by spawn-worker.sh

Options:
  --quit-delay SECONDS    wait between quit command and Ctrl+C fallback; default: 2
  --no-close              skip the final `cmux close-surface` step
  --keep                  alias of --no-close (also keeps status badge intact)
  --status STATUS         set sidebar status pill before closing (default: "closed")
  --status-icon ICON      SF Symbol for status pill; default: checkmark.circle
  --status-color HEX      hex colour for status pill (e.g. #27ae60)
  --dry-run               print actions but do not call cmux
  --quiet                 suppress progress logs

Returns 0 on best-effort completion; the surface is treated as "gone" either way.
USAGE
}

WORKER_DIR=""
QUIT_DELAY=2
DO_CLOSE=1
STATUS_TEXT="closed"
STATUS_ICON="checkmark.circle"
STATUS_COLOR=""
DRY_RUN=0
QUIET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --worker-dir) WORKER_DIR="$2"; shift 2 ;;
    --quit-delay) QUIT_DELAY="$2"; shift 2 ;;
    --no-close|--keep) DO_CLOSE=0; shift ;;
    --status) STATUS_TEXT="$2"; shift 2 ;;
    --status-icon) STATUS_ICON="$2"; shift 2 ;;
    --status-color) STATUS_COLOR="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "$WORKER_DIR" ]]; then usage; exit 1; fi
META="$WORKER_DIR/meta.json"
if [[ ! -s "$META" ]]; then
  echo "close-worker: missing meta.json at $META" >&2
  exit 1
fi

log() { [[ "$QUIET" == "1" ]] && return 0; printf '[close-worker] %s\n' "$*" >&2; }

read_meta() {
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2],""))' "$META" "$1"
}

WORKER_ID="$(read_meta worker_id)"
AGENT="$(read_meta agent)"
LAUNCH="$(read_meta launch)"
SURFACE_REF="$(read_meta surface_ref)"

run_cmux() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf 'DRY cmux %s\n' "$*"
    return 0
  fi
  command -v cmux >/dev/null 2>&1 || return 0
  cmux "$@" 2>/dev/null || true
}

if [[ -z "$SURFACE_REF" ]]; then
  log "no surface_ref recorded for $WORKER_ID; nothing to close"
  # Still try to clean the watcher if one was spawned despite the missing ref.
  if [[ -s "$WORKER_DIR/watcher.pid" ]]; then
    wpid="$(cat "$WORKER_DIR/watcher.pid")"
    [[ -n "$wpid" ]] && kill "$wpid" 2>/dev/null || true
    rm -f "$WORKER_DIR/watcher.pid"
  fi
  exit 0
fi

log "closing $WORKER_ID ($AGENT, launch=$LAUNCH, surface=$SURFACE_REF)"

# Kill the background watcher first so it does not race the shutdown sequence
# and report a "worker idle" while we are intentionally tearing the pane down.
if [[ -s "$WORKER_DIR/watcher.pid" ]]; then
  wpid="$(cat "$WORKER_DIR/watcher.pid")"
  if [[ -n "$wpid" ]]; then
    if [[ "$DRY_RUN" == "1" ]]; then
      printf 'DRY kill watcher pid=%s\n' "$wpid"
    else
      kill "$wpid" 2>/dev/null || true
    fi
  fi
  rm -f "$WORKER_DIR/watcher.pid"
fi

# Per-agent graceful quit sequence. All commands are best-effort.
case "$LAUNCH:$AGENT" in
  interactive:claude)
    run_cmux send-key --surface "$SURFACE_REF" escape
    sleep 0.3
    run_cmux send --surface "$SURFACE_REF" "/exit\n"
    ;;
  interactive:codex)
    run_cmux send-key --surface "$SURFACE_REF" escape
    sleep 0.3
    run_cmux send --surface "$SURFACE_REF" "/exit\n"
    ;;
  interactive:gemini)
    run_cmux send-key --surface "$SURFACE_REF" escape
    sleep 0.3
    run_cmux send --surface "$SURFACE_REF" "/quit\n"
    ;;
  interactive:qwen)
    run_cmux send-key --surface "$SURFACE_REF" escape
    sleep 0.3
    run_cmux send --surface "$SURFACE_REF" "/quit\n"
    ;;
  interactive:opencode)
    # OpenCode TUI exits on Ctrl+C; no reliable slash-command equivalent.
    run_cmux send-key --surface "$SURFACE_REF" ctrl+c
    ;;
  interactive:shell|*)
    # Shell worker — bash -lc inherits the surface, no TUI to quit.
    # For headless mode, runner.sh has already returned to the shell.
    :
    ;;
esac

sleep "$QUIT_DELAY"

# Hard fallback: SIGINT × 2 then EOF, then update status badge.
run_cmux send-key --surface "$SURFACE_REF" ctrl+c
sleep 0.5
run_cmux send-key --surface "$SURFACE_REF" ctrl+c
sleep 0.3
run_cmux send-key --surface "$SURFACE_REF" ctrl+d

if [[ -n "$WORKER_ID" ]]; then
  if [[ -n "$STATUS_COLOR" ]]; then
    run_cmux set-status "$WORKER_ID" "$STATUS_TEXT" --icon "$STATUS_ICON" --color "$STATUS_COLOR"
  else
    run_cmux set-status "$WORKER_ID" "$STATUS_TEXT" --icon "$STATUS_ICON"
  fi
fi

if [[ "$DO_CLOSE" == "1" ]]; then
  log "cmux close-surface --surface $SURFACE_REF"
  run_cmux close-surface --surface "$SURFACE_REF"
else
  log "skipping close-surface (--no-close)"
fi

exit 0
