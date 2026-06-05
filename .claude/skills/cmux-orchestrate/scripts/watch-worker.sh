#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage:
  watch-worker.sh --worker-dir DIR [options]

Background screen watcher for a single worker pane. Every $INTERVAL seconds it
snapshots the cmux surface, hashes the content, and writes:

  $WORKER_DIR/screen.last.txt   # last screen snapshot
  $WORKER_DIR/state.json        # machine-readable summary for the orchestrator
  $WORKER_DIR/watcher.log       # append-only diagnostic log

state.json fields:
  worker_id, agent, surface_ref     # mirrored from meta.json
  iteration                         # tick counter
  last_screen_hash                  # SHA-256 of last snapshot
  last_change_at                    # ISO-8601 UTC of most recent screen diff
  idle_seconds                      # seconds since last_change_at
  idle_since                        # ISO-8601 UTC the idle stretch began (null if changing)
  sentinel_seen                     # true once __ORCH_DONE__ appears
  sentinel_status                   # success | partial | failed | blocked (if seen)
  needs_help                        # true once __ORCH_NEED_HELP__ appears
  needs_help_reason                 # tail of the help line
  needs_help_pending                # true between help emission and the next state-changing screen diff
  result_present                    # true once $WORKER_DIR/result.json exists and is non-empty
  auto_answers_fired                # cumulative count of auto-answer rules fired this run
  last_auto_answer                  # name of the most recently fired auto-answer rule (or null)
  last_auto_answer_at               # ISO-8601 UTC when last_auto_answer fired (or null)
  updated_at                        # ISO-8601 UTC of last write

Exits:
  0   sentinel observed (orchestrator should run wait-worker.sh + close-worker.sh).
  3   needs help observed (orchestrator must intervene via send-to-worker.sh).
  130 SIGTERM/SIGINT received.

Required:
  --worker-dir DIR

Options:
  --interval SECONDS             poll interval; default: 3
  --idle-after SECONDS           emit cmux log when screen unchanged this long; default: 60
  --idle-cooldown SECONDS        debounce repeated idle logs; default: 60
  --lines N                      cmux read-screen --lines value; default: 80
  --once                         do exactly one tick and exit (for tests)
  --screen-source PATH           read screen from PATH instead of cmux (for tests)
  --quiet                        suppress informational stderr output
  --no-notify                    do not call cmux notify on needs_help
  --auto-answer                  enable per-agent permission/trust dialog auto-answer (default on)
  --no-auto-answer               disable the auto-answer profile
  --auto-answer-profile PATH     override default profile path ($SCRIPT_DIR/auto-answer/<agent>.tsv)
  --auto-answer-dry-run          pass --dry-run to send-to-worker.sh (tests)
USAGE
}

WORKER_DIR=""
INTERVAL=3
IDLE_AFTER=60
IDLE_COOLDOWN=60
LINES=80
ONCE=0
SCREEN_SOURCE=""
QUIET=0
NO_NOTIFY=0
AUTO_ANSWER=1
AUTO_ANSWER_PROFILE=""
AA_DRY_RUN=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --worker-dir) WORKER_DIR="$2"; shift 2 ;;
    --interval) INTERVAL="$2"; shift 2 ;;
    --idle-after) IDLE_AFTER="$2"; shift 2 ;;
    --idle-cooldown) IDLE_COOLDOWN="$2"; shift 2 ;;
    --lines) LINES="$2"; shift 2 ;;
    --once) ONCE=1; shift ;;
    --screen-source) SCREEN_SOURCE="$2"; shift 2 ;;
    --quiet) QUIET=1; shift ;;
    --no-notify) NO_NOTIFY=1; shift ;;
    --auto-answer) AUTO_ANSWER=1; shift ;;
    --no-auto-answer) AUTO_ANSWER=0; shift ;;
    --auto-answer-profile) AUTO_ANSWER_PROFILE="$2"; shift 2 ;;
    --auto-answer-dry-run) AA_DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ -z "$WORKER_DIR" ]]; then usage; exit 1; fi
META="$WORKER_DIR/meta.json"
if [[ ! -s "$META" ]]; then
  echo "watch-worker: missing meta.json at $META" >&2
  exit 1
fi

SCREEN_PATH="$WORKER_DIR/screen.last.txt"
STATE_PATH="$WORKER_DIR/state.json"
LOG_PATH="$WORKER_DIR/watcher.log"

log() {
  local now; now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  printf '%s %s\n' "$now" "$*" >> "$LOG_PATH"
  [[ "$QUIET" == "1" ]] && return 0
  printf '[watch-worker] %s\n' "$*" >&2
}

read_meta() {
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2],""))' "$META" "$1"
}

WORKER_ID="$(read_meta worker_id)"
AGENT="$(read_meta agent)"
SURFACE_REF="$(read_meta surface_ref)"
SENTINEL="$(read_meta sentinel)"
[[ -z "$SENTINEL" ]] && SENTINEL="__ORCH_DONE__ $WORKER_ID"

if [[ -z "$SURFACE_REF" && -z "$SCREEN_SOURCE" ]]; then
  log "no surface_ref recorded; nothing to watch"
  exit 0
fi

trap 'log "received signal; shutting down"; exit 130' INT TERM

iteration=0
prev_hash=""
last_change_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
last_idle_log_at=0
sentinel_status=""
needs_help_pending=0
needs_help_reason=""
result_present=0
auto_answers_fired=0
last_auto_answer=""
last_auto_answer_at=""

# --- auto-answer profile loading --------------------------------------------

PROFILE_NAMES=()
PROFILE_PATTERNS=()
PROFILE_KINDS=()
PROFILE_VALUES=()
PROFILE_COOLDOWNS=()
PROFILE_REASONS=()
PROFILE_PATH=""
PROFILE_MTIME=0
PROFILE_MISSING_LOGGED=0

resolve_profile_path() {
  if [[ -n "$AUTO_ANSWER_PROFILE" ]]; then
    printf '%s\n' "$AUTO_ANSWER_PROFILE"
    return 0
  fi
  if [[ -n "$AGENT" ]]; then
    printf '%s\n' "$SCRIPT_DIR/auto-answer/$AGENT.tsv"
    return 0
  fi
  printf '\n'
}

# Microsecond-precision so two writes in the same wall-clock second still
# register as distinct mtimes (the hot-reload test races a file edit against
# the watcher's 1s poll, which on second-precision filesystems could collide).
file_mtime() {
  python3 - "$1" <<'PY' 2>/dev/null || printf '0\n'
import os, sys
try:
    print(int(os.stat(sys.argv[1]).st_mtime * 1_000_000))
except Exception:
    print(0)
PY
}

load_auto_answer_profile() {
  PROFILE_NAMES=()
  PROFILE_PATTERNS=()
  PROFILE_KINDS=()
  PROFILE_VALUES=()
  PROFILE_COOLDOWNS=()
  PROFILE_REASONS=()
  [[ -z "$PROFILE_PATH" ]] && { PROFILE_MTIME=0; return 0; }
  if [[ ! -f "$PROFILE_PATH" ]]; then
    PROFILE_MTIME=0
    if [[ "$PROFILE_MISSING_LOGGED" != "1" ]]; then
      log "auto-answer: profile not found at $PROFILE_PATH (continuing without)"
      PROFILE_MISSING_LOGGED=1
    fi
    return 0
  fi
  PROFILE_MISSING_LOGGED=0
  PROFILE_MTIME="$(file_mtime "$PROFILE_PATH")"
  local line name pattern kind value cooldown reason
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" ]] && continue
    [[ "$line" == \#* ]] && continue
    IFS=$'\t' read -r name pattern kind value cooldown reason <<<"$line"
    [[ -z "$name" || -z "$pattern" || -z "$kind" || -z "$value" ]] && continue
    PROFILE_NAMES+=("$name")
    PROFILE_PATTERNS+=("$pattern")
    PROFILE_KINDS+=("$kind")
    PROFILE_VALUES+=("$value")
    PROFILE_COOLDOWNS+=("${cooldown:-30}")
    PROFILE_REASONS+=("${reason:-auto-answer}")
  done < "$PROFILE_PATH"
  local n=${#PROFILE_NAMES[@]}
  if (( n > 0 )); then
    log "auto-answer: loaded $n rule(s) from $PROFILE_PATH"
  fi
}

# Cheap per-tick check so mid-run edits to the TSV take effect without
# restarting the watcher. Handles three transitions:
#   missing -> present : reload (file just appeared)
#   present -> present : reload if mtime advanced
#   present -> missing : clear rules in place
maybe_reload_auto_answer_profile() {
  [[ "$AUTO_ANSWER" != "1" ]] && return 0
  [[ -z "$PROFILE_PATH" ]] && return 0
  local cur_mtime; cur_mtime="$(file_mtime "$PROFILE_PATH")"
  [[ "$cur_mtime" == "$PROFILE_MTIME" ]] && return 0
  if [[ "$cur_mtime" == "0" ]]; then
    if (( ${#PROFILE_NAMES[@]} > 0 )); then
      log "auto-answer: profile $PROFILE_PATH disappeared; clearing rules"
      PROFILE_NAMES=(); PROFILE_PATTERNS=(); PROFILE_KINDS=()
      PROFILE_VALUES=(); PROFILE_COOLDOWNS=(); PROFILE_REASONS=()
    fi
    PROFILE_MTIME=0
    return 0
  fi
  log "auto-answer: profile $PROFILE_PATH changed (mtime $PROFILE_MTIME -> $cur_mtime); reloading"
  load_auto_answer_profile
}

STATE_AA="$WORKER_DIR/auto-answers.state"

aa_last_fired_epoch() {
  local name="$1"
  if [[ -s "$STATE_AA" ]]; then
    awk -v n="$name" -F'\t' '$1==n {print $2; found=1; exit} END{if(!found) print 0}' "$STATE_AA"
  else
    printf '0\n'
  fi
}

aa_record_fired() {
  local name="$1" now_epoch="$2" now_iso="$3"
  local tmp; tmp="$(mktemp)"
  if [[ -s "$STATE_AA" ]]; then
    awk -v n="$name" -v t="$now_epoch" -F'\t' 'BEGIN{OFS="\t"} $1==n {next} {print}' "$STATE_AA" > "$tmp"
  fi
  printf '%s\t%s\t%s\n' "$name" "$now_epoch" "$now_iso" >> "$tmp"
  mv "$tmp" "$STATE_AA"
}

scan_auto_answers() {
  [[ "$AUTO_ANSWER" != "1" ]] && return 0
  maybe_reload_auto_answer_profile
  [[ ${#PROFILE_NAMES[@]} -eq 0 ]] && return 0
  [[ ! -s "$SCREEN_PATH" ]] && return 0
  local i now_epoch now_iso flattened
  now_epoch=$(date +%s)
  now_iso="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  # Narrow split panes wrap dialog text across multiple visual lines
  # (e.g. "Yes, and don't\n    ask again for ..."). Line-by-line grep
  # misses these. Flatten all whitespace runs (including newlines) to a
  # single space so the patterns can match across wraps. The original
  # screen.last.txt is preserved for diagnostics.
  flattened="$(tr '[:space:]' ' ' < "$SCREEN_PATH" | tr -s ' ')"
  for i in "${!PROFILE_NAMES[@]}"; do
    local name="${PROFILE_NAMES[$i]}"
    local pattern="${PROFILE_PATTERNS[$i]}"
    if printf '%s' "$flattened" | grep -E -q -- "$pattern" 2>/dev/null; then
      local last_fired cooldown
      last_fired="$(aa_last_fired_epoch "$name")"
      cooldown="${PROFILE_COOLDOWNS[$i]}"
      if (( now_epoch - last_fired < cooldown )); then
        continue
      fi
      local kind value reason
      kind="${PROFILE_KINDS[$i]}"
      value="${PROFILE_VALUES[$i]}"
      reason="${PROFILE_REASONS[$i]}"
      local send_args=(--worker-dir "$WORKER_DIR" --sender watcher \
        --reason "auto-answer($name): $reason" --quiet)
      [[ "$AA_DRY_RUN" == "1" ]] && send_args+=(--dry-run)
      case "$kind" in
        text) send_args+=(--text "$value") ;;
        key)  send_args+=(--key  "$value") ;;
        *) log "auto-answer $name: unsupported kind=$kind; skipping"; continue ;;
      esac
      log "auto-answer fired: $name (kind=$kind value=$value)"
      if "$SCRIPT_DIR/send-to-worker.sh" "${send_args[@]}" >/dev/null 2>&1; then
        aa_record_fired "$name" "$now_epoch" "$now_iso"
        auto_answers_fired=$((auto_answers_fired + 1))
        last_auto_answer="$name"
        last_auto_answer_at="$now_iso"
        run_cmux_safe log "worker $WORKER_ID auto-answer $name fired" \
          --level info --source "$WORKER_ID"
      else
        log "auto-answer send failed for $name"
      fi
    fi
  done
}

PROFILE_PATH="$(resolve_profile_path)"
load_auto_answer_profile

write_state() {
  # All values are passed via argv as strings; Python decides true/false/null
  # locally so we don't have to splice Python literals from bash.
  python3 - "$STATE_PATH" \
    "$WORKER_ID" "$AGENT" "$SURFACE_REF" \
    "$iteration" "$prev_hash" "$last_change_at" \
    "$idle_seconds" "$idle_since_iso" \
    "$sentinel_seen" "$sentinel_status" \
    "$needs_help" "$needs_help_reason" "$needs_help_pending" \
    "$result_present" \
    "$auto_answers_fired" "$last_auto_answer" "$last_auto_answer_at" \
    "$now_iso" <<'PY'
import json, os, sys
(path,
 worker_id, agent, surface_ref,
 iteration, last_screen_hash, last_change_at,
 idle_seconds, idle_since_iso,
 sentinel_seen, sentinel_status,
 needs_help, needs_help_reason, needs_help_pending,
 result_present,
 auto_answers_fired, last_auto_answer, last_auto_answer_at,
 updated_at) = sys.argv[1:20]

def as_bool(v):
    return v == "1" or v.lower() == "true"

def or_none(v):
    return v if v else None

payload = {
    "worker_id": worker_id,
    "agent": agent,
    "surface_ref": surface_ref,
    "iteration": int(iteration),
    "last_screen_hash": last_screen_hash,
    "last_change_at": last_change_at,
    "idle_seconds": int(idle_seconds),
    "idle_since": or_none(idle_since_iso),
    "sentinel_seen": as_bool(sentinel_seen),
    "sentinel_status": or_none(sentinel_status),
    "needs_help": as_bool(needs_help),
    "needs_help_reason": or_none(needs_help_reason),
    "needs_help_pending": as_bool(needs_help_pending),
    "result_present": as_bool(result_present),
    "auto_answers_fired": int(auto_answers_fired or 0),
    "last_auto_answer": or_none(last_auto_answer),
    "last_auto_answer_at": or_none(last_auto_answer_at),
    "updated_at": updated_at,
}
tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(payload, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(tmp, path)
PY
}

snapshot_screen() {
  if [[ -n "$SCREEN_SOURCE" ]]; then
    if [[ ! -f "$SCREEN_SOURCE" ]]; then
      log "screen-source $SCREEN_SOURCE does not exist"
      return 1
    fi
    cp "$SCREEN_SOURCE" "$SCREEN_PATH"
    return 0
  fi
  command -v cmux >/dev/null 2>&1 || { log "cmux not on PATH"; return 1; }
  if ! cmux read-screen --surface "$SURFACE_REF" --lines "$LINES" > "$SCREEN_PATH.tmp" 2>/dev/null; then
    log "cmux read-screen failed for $SURFACE_REF"
    rm -f "$SCREEN_PATH.tmp"
    return 1
  fi
  mv "$SCREEN_PATH.tmp" "$SCREEN_PATH"
}

shasum_file() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    sha256sum "$1" | awk '{print $1}'
  fi
}

scan_sentinel() {
  # Forgiving regex: tolerate leading whitespace and any number of leading/
  # trailing underscores around the marker words (models sometimes emit
  # `ORCH_DONE` or `_ORCH_DONE_` instead of the strict `__ORCH_DONE__`).
  # We still require the literal worker_id and one of the four valid statuses
  # so this cannot fire on the contract template (which uses literal "<status>").
  # grep returns 1 on no match; swallow it so set -e does not kill the watcher.
  { grep -E "^[[:space:]]*_*ORCH_DONE_*[[:space:]]+${WORKER_ID}[[:space:]]+(success|partial|failed|blocked)[[:space:]]*$" \
      "$SCREEN_PATH" 2>/dev/null || true; } \
    | tail -n 1 | awk '{print $NF}'
}

scan_needs_help() {
  # Skip matches where the reason starts with `<` — that's the contract
  # template's literal placeholder (`__ORCH_NEED_HELP__ <short reason>`)
  # which the agent often echoes back when displaying the contract on screen.
  # Real escalations have a real reason after the marker.
  { grep -E "^[[:space:]]*_*ORCH_NEED_HELP_*[[:space:]]+[^<[:space:]]" "$SCREEN_PATH" 2>/dev/null || true; } \
    | tail -n 1 | sed -E 's/^[[:space:]]*_*ORCH_NEED_HELP_*[[:space:]]*//'
}

run_cmux_safe() {
  command -v cmux >/dev/null 2>&1 || return 0
  cmux "$@" 2>/dev/null || true
}

while :; do
  iteration=$((iteration + 1))
  now_iso="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  if ! snapshot_screen; then
    sleep "$INTERVAL"
    [[ "$ONCE" == "1" ]] && break
    continue
  fi

  cur_hash="$(shasum_file "$SCREEN_PATH" 2>/dev/null || true)"
  cur_hash="${cur_hash:-empty}"

  if [[ -z "$prev_hash" || "$cur_hash" != "$prev_hash" ]]; then
    last_change_at="$now_iso"
    prev_hash="$cur_hash"
    # A new diff resolves any prior needs_help_pending: the orchestrator either
    # answered or the agent moved on by itself.
    if [[ "$needs_help_pending" == "1" ]]; then
      log "screen advanced after needs_help; clearing pending flag"
      needs_help_pending=0
    fi
  fi

  # Use python for epoch parsing so we don't depend on BSD/GNU date differences.
  last_change_epoch=$(python3 -c '
import sys, datetime
try:
    dt = datetime.datetime.strptime(sys.argv[1], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc)
    print(int(dt.timestamp()))
except Exception:
    print(sys.argv[2])
' "$last_change_at" "$(date +%s)")
  now_epoch=$(date +%s)
  idle_seconds=$(( now_epoch - last_change_epoch ))
  (( idle_seconds < 0 )) && idle_seconds=0
  if (( idle_seconds <= 0 )); then
    idle_since_iso=""
  else
    idle_since_iso="$last_change_at"
  fi

  sentinel_observed="$(scan_sentinel)"
  if [[ -n "$sentinel_observed" ]]; then
    sentinel_status="$sentinel_observed"
    sentinel_seen=1
  else
    sentinel_seen=0
    sentinel_status=""
  fi

  need_reason_observed="$(scan_needs_help)"
  if [[ -n "$need_reason_observed" && -z "$sentinel_observed" ]]; then
    if [[ "$needs_help_pending" != "1" ]]; then
      needs_help_pending=1
      needs_help_reason="$need_reason_observed"
      log "needs_help: $needs_help_reason"
      run_cmux_safe log "worker $WORKER_ID needs help: $needs_help_reason" \
        --level warning --source "$WORKER_ID"
      [[ "$NO_NOTIFY" == "1" ]] || run_cmux_safe notify \
        --title "Worker $WORKER_ID needs help" \
        --body "$needs_help_reason"
    fi
    needs_help=1
  else
    needs_help=0
    # Keep needs_help_pending sticky between needs_help screens — cleared by
    # the diff branch above when the screen advances.
    [[ "$needs_help_pending" != "1" ]] && needs_help_reason=""
  fi

  if (( idle_seconds >= IDLE_AFTER )); then
    if (( now_epoch - last_idle_log_at >= IDLE_COOLDOWN )); then
      log "idle ${idle_seconds}s on surface $SURFACE_REF"
      run_cmux_safe log "worker $WORKER_ID idle ${idle_seconds}s" \
        --level info --source "$WORKER_ID"
      last_idle_log_at=$now_epoch
    fi
  fi

  if [[ -s "$WORKER_DIR/result.json" ]]; then
    result_present=1
  else
    result_present=0
  fi

  # Auto-answer permission/trust dialogs. Runs every tick (cheap; greps the
  # snapshot file). Cooldowns per-rule are tracked in $WORKER_DIR/auto-answers.state
  # so repeated screen snapshots showing the same dialog do not storm-type.
  scan_auto_answers || true

  write_state

  if [[ -n "$sentinel_observed" ]]; then
    log "sentinel seen with status=$sentinel_status; exiting"
    exit 0
  fi

  if [[ -n "$need_reason_observed" && "$needs_help_pending" == "1" && "$ONCE" != "1" ]]; then
    # We do NOT auto-exit on needs_help. The orchestrator may want to keep the
    # watcher running while it answers. wait-worker.sh sees needs_help_pending
    # via state.json and returns its own exit code 3. The watcher only exits 3
    # in --once mode for tests.
    :
  fi

  if [[ "$ONCE" == "1" ]]; then
    if [[ -n "$need_reason_observed" && -z "$sentinel_observed" ]]; then
      exit 3
    fi
    exit 0
  fi

  sleep "$INTERVAL"
done
