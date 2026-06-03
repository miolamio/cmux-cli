#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage:
  send-to-worker.sh --worker-dir DIR (--text "..." | --key NAME | --prompt-file FILE) [options]

Inject text or a key into a worker's cmux surface. The orchestrator uses this
to answer __ORCH_NEED_HELP__, nudge a stalled agent, or reroute the work.
Reads surface_ref from $WORKER_DIR/meta.json. Logs every intervention to
$WORKER_DIR/interventions.jsonl.

Exactly one of:
  --text "TEXT"           text to type into the surface
  --key NAME              key name to send (enter, escape, ctrl+c, ctrl+d, up, down, tab, ...)
  --prompt-file PATH      file whose contents to send as text

Options:
  --no-enter              do not append Enter after --text/--prompt-file (default appends Enter)
  --reason "WHY"          short note recorded in interventions.jsonl
  --sender NAME           identity recorded in interventions.jsonl; default: orchestrator
  --dry-run               print actions but do not call cmux
  --quiet                 suppress informational stderr output
USAGE
}

WORKER_DIR=""
MODE=""
TEXT=""
KEY=""
PROMPT_FILE=""
APPEND_ENTER=1
REASON=""
SENDER="orchestrator"
DRY_RUN=0
QUIET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --worker-dir) WORKER_DIR="$2"; shift 2 ;;
    --text) MODE="text"; TEXT="$2"; shift 2 ;;
    --key)  MODE="key";  KEY="$2";  shift 2 ;;
    --prompt-file) MODE="prompt-file"; PROMPT_FILE="$2"; shift 2 ;;
    --no-enter) APPEND_ENTER=0; shift ;;
    --reason) REASON="$2"; shift 2 ;;
    --sender) SENDER="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --quiet) QUIET=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "$WORKER_DIR" || -z "$MODE" ]]; then usage; exit 1; fi
META="$WORKER_DIR/meta.json"
if [[ ! -s "$META" ]]; then
  echo "send-to-worker: missing meta.json at $META" >&2
  exit 1
fi

SURFACE_REF="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("surface_ref",""))' "$META")"
WORKER_ID="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("worker_id",""))' "$META")"
if [[ -z "$SURFACE_REF" ]]; then
  echo "send-to-worker: no surface_ref recorded for $WORKER_ID" >&2
  exit 1
fi

log() { [[ "$QUIET" == "1" ]] && return 0; printf '[send-to-worker] %s\n' "$*" >&2; }

run_cmux() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf 'DRY cmux %s\n' "$*"
    return 0
  fi
  command -v cmux >/dev/null 2>&1 || { echo "cmux not on PATH" >&2; return 127; }
  cmux "$@"
}

record_intervention() {
  local action="$1" payload_kind="$2" payload_value="$3"
  python3 - "$WORKER_DIR/interventions.jsonl" \
    "$WORKER_ID" "$SENDER" "$action" "$payload_kind" "$payload_value" \
    "$REASON" "$APPEND_ENTER" "$DRY_RUN" <<'PY'
import json, os, sys, datetime
(path, worker_id, sender, action, payload_kind, payload_value,
 reason, append_enter, dry_run) = sys.argv[1:10]
record = {
    "timestamp": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "worker_id": worker_id,
    "sender": sender,
    "action": action,
    "payload_kind": payload_kind,
    "payload_value": payload_value,
    "appended_enter": append_enter == "1",
    "dry_run": dry_run == "1",
    "reason": reason or None,
}
with open(path, "a", encoding="utf-8") as f:
    f.write(json.dumps(record, ensure_ascii=False) + "\n")
PY
}

case "$MODE" in
  text)
    log "send text to $SURFACE_REF: $(printf '%s' "$TEXT" | head -c 80)"
    run_cmux send --surface "$SURFACE_REF" "$TEXT"
    if [[ "$APPEND_ENTER" == "1" ]]; then
      run_cmux send-key --surface "$SURFACE_REF" enter
    fi
    record_intervention "send" "text" "$TEXT"
    ;;
  prompt-file)
    if [[ ! -f "$PROMPT_FILE" ]]; then
      echo "send-to-worker: prompt file not found: $PROMPT_FILE" >&2
      exit 1
    fi
    content="$(cat "$PROMPT_FILE")"
    log "send prompt-file to $SURFACE_REF: ${PROMPT_FILE}"
    run_cmux send --surface "$SURFACE_REF" "$content"
    if [[ "$APPEND_ENTER" == "1" ]]; then
      run_cmux send-key --surface "$SURFACE_REF" enter
    fi
    record_intervention "send" "prompt-file" "$PROMPT_FILE"
    ;;
  key)
    log "send-key $KEY to $SURFACE_REF"
    run_cmux send-key --surface "$SURFACE_REF" "$KEY"
    record_intervention "send-key" "key" "$KEY"
    ;;
esac
