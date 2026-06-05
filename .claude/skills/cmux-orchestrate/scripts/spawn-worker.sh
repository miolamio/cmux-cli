#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
Usage:
  spawn-worker.sh --run-dir DIR --agent AGENT --id ID --role ROLE --cwd DIR --prompt FILE|TEXT [options]

Agents:
  claude | codex | gemini | qwen | opencode | shell

Default behaviour:
  --launch interactive (live TUI agent visible in the split).
  Use --launch headless for non-interactive one-shot CLI runs (legacy).

Options:
  --launch interactive|headless default: interactive
  --mode split|workspace|none   default: split
  --direction DIR               split direction; default: right
  --target-surface SURFACE      split this surface instead of the focused surface
  --workspace WORKSPACE         target cmux workspace for split mode
  --title TITLE                 cmux tab title; default: ID-AGENT
  --watch                       force-start watch-worker.sh in background (default for interactive split)
  --no-watch                    do not start a watcher
  --watch-interval SECONDS      watcher poll interval; default: 3
  --watch-idle-after SECONDS    watcher idle threshold; default: 60
  --no-auto-answer              tell watcher to skip the per-agent dialog auto-answer profile
  --auto-answer-profile PATH    override the default profile path passed to watcher
  --dry-run                     write files but do not call cmux

Compatibility:
  --surface SURFACE             alias for --target-surface

Environment knobs:
  ORCH_MAX_TURNS          default: 8 for headless Claude workers
  ORCH_CODEX_SANDBOX      default: workspace-write (headless only)
  ORCH_QWEN_APPROVAL      optional Qwen approval mode (headless only)
  ORCH_OPENCODE_MODEL     optional OpenCode model (headless only)
  ORCH_CLAUDE_FLAGS       extra flags passed to interactive claude launch
  ORCH_CODEX_FLAGS        extra flags passed to interactive codex launch
  ORCH_GEMINI_FLAGS       extra flags passed to interactive gemini launch
  ORCH_QWEN_FLAGS         extra flags passed to interactive qwen launch
  ORCH_OPENCODE_TUI_DELAY seconds to wait after opencode TUI starts before sending the prompt (default 3)
  ORCH_CMUX_NEW_FLAGS     extra flags passed to cmux new-workspace
  CMUX_ORCH_DRY_RUN=1     write files but do not call cmux
USAGE
}

shq() {
  printf '%q' "$1"
}

RUN_DIR=""
AGENT=""
WORKER_ID=""
ROLE=""
WORKDIR=""
PROMPT_INPUT=""
LAUNCH="interactive"
MODE="split"
DIRECTION="right"
TARGET_SURFACE=""
WORKSPACE_REF=""
TITLE=""
WATCH="auto"
WATCH_INTERVAL=3
WATCH_IDLE_AFTER=60
AUTO_ANSWER=1
AUTO_ANSWER_PROFILE=""
DRY_RUN="${CMUX_ORCH_DRY_RUN:-0}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --agent) AGENT="$2"; shift 2 ;;
    --id) WORKER_ID="$2"; shift 2 ;;
    --role) ROLE="$2"; shift 2 ;;
    --cwd) WORKDIR="$2"; shift 2 ;;
    --prompt) PROMPT_INPUT="$2"; shift 2 ;;
    --launch) LAUNCH="$2"; shift 2 ;;
    --mode) MODE="$2"; shift 2 ;;
    --direction) DIRECTION="$2"; shift 2 ;;
    --target-surface|--surface) TARGET_SURFACE="$2"; shift 2 ;;
    --workspace) WORKSPACE_REF="$2"; shift 2 ;;
    --title) TITLE="$2"; shift 2 ;;
    --watch) WATCH=on; shift ;;
    --no-watch) WATCH=off; shift ;;
    --watch-interval) WATCH_INTERVAL="$2"; shift 2 ;;
    --watch-idle-after) WATCH_IDLE_AFTER="$2"; shift 2 ;;
    --no-auto-answer) AUTO_ANSWER=0; shift ;;
    --auto-answer-profile) AUTO_ANSWER_PROFILE="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

if [[ -z "$RUN_DIR" || -z "$AGENT" || -z "$WORKER_ID" || -z "$ROLE" || -z "$WORKDIR" || -z "$PROMPT_INPUT" ]]; then
  usage
  exit 2
fi

case "$AGENT" in
  claude|codex|gemini|qwen|opencode|shell) ;;
  *) echo "unsupported agent: $AGENT" >&2; exit 2 ;;
esac

case "$LAUNCH" in
  interactive|headless) ;;
  *) echo "unsupported launch mode: $LAUNCH (use interactive|headless)" >&2; exit 2 ;;
esac

case "$MODE" in
  split|workspace|none) ;;
  *) echo "unsupported mode: $MODE" >&2; exit 2 ;;
esac

case "$DIRECTION" in
  left|right|up|down) ;;
  *) echo "unsupported split direction: $DIRECTION" >&2; exit 2 ;;
esac

# Workspace mode currently only supports headless: cmux new-workspace launches a single --command,
# which is the runner.sh. Interactive launch needs an existing shell pane to send keys into.
if [[ "$MODE" == "workspace" && "$LAUNCH" == "interactive" ]]; then
  echo "interactive launch is not supported with --mode workspace; use --mode split or --launch headless" >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_DIR="$(mkdir -p "$RUN_DIR" && cd "$RUN_DIR" && pwd)"
WORKDIR="$(cd "$WORKDIR" && pwd)"
WORKER_DIR="$RUN_DIR/workers/$WORKER_ID"
mkdir -p "$WORKER_DIR"
TITLE="${TITLE:-$WORKER_ID-$AGENT}"

if [[ -f "$PROMPT_INPUT" ]]; then
  cp "$PROMPT_INPUT" "$WORKER_DIR/prompt.md"
else
  printf '%s\n' "$PROMPT_INPUT" > "$WORKER_DIR/prompt.md"
fi

SENTINEL="__ORCH_DONE__ $WORKER_ID"

cat > "$WORKER_DIR/contract.md" <<EOF_CONTRACT
You are a bounded worker in a cmux-orchestrated multi-agent run.

ROLE: $ROLE
WORKDIR: $WORKDIR
WORKER_ID: $WORKER_ID
AGENT: $AGENT
OUTPUT_JSON: $WORKER_DIR/result.json

Hard constraints:
- Solve only the assigned subtask.
- Do not ask the user questions.
- Prefer exact file paths, commands, and compact evidence.
- Keep exploratory output concise.
- If you cannot complete the task, write status "blocked", "partial", or "failed" and explain the smallest useful reason.

Required result.json schema (write this file BEFORE exiting):
{
  "worker_id": "$WORKER_ID",
  "agent": "$AGENT",
  "status": "success|partial|failed|blocked",
  "summary": "one compact paragraph",
  "changes": [{"path": "relative/path", "summary": "what changed"}],
  "evidence": [{"kind": "command|file|diff|log", "value": "...", "note": "..."}],
  "risks": ["..."],
  "next_steps": ["..."]
}

Completion sentinel (REQUIRED, last line of your reply):
After writing result.json, output exactly one line on its own:
$SENTINEL <status>

Replace <status> with success | partial | failed | blocked.
The parent orchestrator detects this sentinel via cmux read-screen and closes this pane.
Do not print anything after the sentinel.

Escalation marker (USE ONLY IF STUCK MID-TASK):
If you need an orchestrator decision before you can continue, print a single line:
__ORCH_NEED_HELP__ <short reason>
Then wait silently. The orchestrator watches this pane, sees the marker, and
replies through the same TUI. Do NOT write result.json when you emit this -
this is not a terminal state. Resume work after the orchestrator's answer.
EOF_CONTRACT

cat "$WORKER_DIR/contract.md" "$WORKER_DIR/prompt.md" > "$WORKER_DIR/effective-prompt.md"

write_meta() {
  local surface_ref="$1"
  local workspace_ref="$2"
  python3 - "$WORKER_DIR/meta.json" \
    "$WORKER_ID" "$AGENT" "$ROLE" "$WORKDIR" "$WORKER_DIR" "$LAUNCH" "$MODE" "$DIRECTION" "$TARGET_SURFACE" "$surface_ref" "$workspace_ref" "$TITLE" "$SENTINEL" <<'PY'
import json, sys
keys = [
    "worker_id", "agent", "role", "workdir", "worker_dir", "launch", "mode",
    "direction", "target_surface", "surface_ref", "workspace_ref", "title", "sentinel"
]
payload = dict(zip(keys, sys.argv[2:]))
with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump(payload, f, indent=2, ensure_ascii=False)
    f.write("\n")
PY
}

write_meta "" "$WORKSPACE_REF"

# runner.sh is generated for headless mode and as a manual fallback even when
# launching interactively. It writes status, runs a headless CLI, and validates
# result.json. Top-level orchestrator never invokes it directly in interactive mode.

q_AGENT=$(shq "$AGENT")
q_WORKER_ID=$(shq "$WORKER_ID")
q_ROLE=$(shq "$ROLE")
q_WORKDIR=$(shq "$WORKDIR")
q_WORKER_DIR=$(shq "$WORKER_DIR")
q_VALIDATOR=$(shq "$SCRIPT_DIR/validate-contract.py")
q_SENTINEL=$(shq "$SENTINEL")

cat > "$WORKER_DIR/runner.sh" <<EOF_RUNNER
#!/usr/bin/env bash
set -euo pipefail
AGENT=$q_AGENT
WORKER_ID=$q_WORKER_ID
ROLE=$q_ROLE
WORKDIR=$q_WORKDIR
WORKER_DIR=$q_WORKER_DIR
VALIDATOR=$q_VALIDATOR
SENTINEL=$q_SENTINEL
PROMPT="\$(cat "\$WORKER_DIR/effective-prompt.md")"
SHELL_PROMPT="\$(cat "\$WORKER_DIR/prompt.md")"
mkdir -p "\$WORKER_DIR"
cd "\$WORKDIR"
started_at="\$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf '{"worker_id":"%s","agent":"%s","status":"running","started_at":"%s"}\n' "\$WORKER_ID" "\$AGENT" "\$started_at" > "\$WORKER_DIR/status.json"
cmux set-status "\$WORKER_ID" "running:\$AGENT" --icon play.fill 2>/dev/null || true
cmux log "worker \$WORKER_ID started (\$AGENT/\$ROLE, headless)" --level progress --source "\$WORKER_ID" 2>/dev/null || true

set +e
case "\$AGENT" in
  claude)
    claude --bare -p "\$PROMPT" --output-format json --max-turns "\${ORCH_MAX_TURNS:-8}" --no-session-persistence > "\$WORKER_DIR/result.raw.json" 2> "\$WORKER_DIR/stderr.log"
    ;;
  codex)
    codex exec --sandbox "\${ORCH_CODEX_SANDBOX:-workspace-write}" --json --output-last-message "\$WORKER_DIR/final.md" "\$PROMPT" > "\$WORKER_DIR/events.jsonl" 2> "\$WORKER_DIR/stderr.log"
    ;;
  gemini)
    gemini -p "\$PROMPT" --output-format json > "\$WORKER_DIR/result.raw.json" 2> "\$WORKER_DIR/stderr.log"
    ;;
  qwen)
    if [[ -n "\${ORCH_QWEN_APPROVAL:-}" ]]; then
      qwen --approval-mode "\$ORCH_QWEN_APPROVAL" "\$PROMPT" > "\$WORKER_DIR/result.raw.txt" 2> "\$WORKER_DIR/stderr.log"
    else
      qwen "\$PROMPT" > "\$WORKER_DIR/result.raw.txt" 2> "\$WORKER_DIR/stderr.log"
    fi
    ;;
  opencode)
    if [[ -n "\${ORCH_OPENCODE_MODEL:-}" ]]; then
      opencode run --format json --dir "\$WORKDIR" --model "\$ORCH_OPENCODE_MODEL" "\$PROMPT" > "\$WORKER_DIR/events.jsonl" 2> "\$WORKER_DIR/stderr.log"
    else
      opencode run --format json --dir "\$WORKDIR" "\$PROMPT" > "\$WORKER_DIR/events.jsonl" 2> "\$WORKER_DIR/stderr.log"
    fi
    ;;
  shell)
    bash -lc "\$SHELL_PROMPT" > "\$WORKER_DIR/stdout.log" 2> "\$WORKER_DIR/stderr.log"
    ;;
esac
exit_code=\$?
set -e

if [[ ! -s "\$WORKER_DIR/result.json" ]]; then
  fallback_status=partial
  if [[ "\$exit_code" -ne 0 ]]; then fallback_status=failed; fi
  python3 "\$VALIDATOR" "\$WORKER_DIR/result.json" --create-missing --worker-dir "\$WORKER_DIR" --worker-id "\$WORKER_ID" --agent "\$AGENT" --status "\$fallback_status" --quiet
fi
python3 "\$VALIDATOR" "\$WORKER_DIR/result.json" --quiet
finished_at="\$(date -u +%Y-%m-%dT%H:%M:%SZ)"
printf '{"worker_id":"%s","agent":"%s","status":"done","exit_code":%s,"finished_at":"%s"}\n' "\$WORKER_ID" "\$AGENT" "\$exit_code" "\$finished_at" > "\$WORKER_DIR/status.json"
if [[ "\$exit_code" -eq 0 ]]; then
  cmux set-status "\$WORKER_ID" "done" --icon checkmark.circle 2>/dev/null || true
  cmux log "worker \$WORKER_ID done" --level success --source "\$WORKER_ID" 2>/dev/null || true
else
  cmux set-status "\$WORKER_ID" "failed:\$exit_code" --icon exclamationmark.triangle 2>/dev/null || true
  cmux log "worker \$WORKER_ID failed exit=\$exit_code" --level error --source "\$WORKER_ID" 2>/dev/null || true
fi
final_status=\$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status","unknown"))' "\$WORKER_DIR/result.json" 2>/dev/null || echo unknown)
printf '%s %s\n' "\$SENTINEL" "\$final_status"
exit "\$exit_code"
EOF_RUNNER
chmod +x "$WORKER_DIR/runner.sh"

if [[ "$DRY_RUN" == "1" || "$MODE" == "none" ]]; then
  printf '%s\n' "$WORKER_DIR"
  exit 0
fi

if ! command -v cmux >/dev/null 2>&1; then
  echo "cmux is not available; run with --dry-run or --mode none to generate worker files only" >&2
  exit 127
fi

# Build the interactive launch line for a given agent. The line is sent to a
# shell-owning split via `cmux send` and is FOLLOWED by an explicit
# `cmux send-key enter` — never relying on a trailing escape sequence inside
# the sent text. Empirically, on at least one cmux build `cmux send "...\\n"`
# only types the literal characters; the explicit send-key is the only
# guaranteed way to submit the line.
#
# Every line is prefixed with `cd <workdir> && ` because a fresh `cmux new-split`
# opens a shell in the orchestrator's CWD, not the worker's --cwd. The agent
# must start inside its assigned project root.
build_interactive_line() {
  local agent="$1"
  local prompt_path
  prompt_path=$(shq "$WORKER_DIR/effective-prompt.md")
  local shell_prompt_path
  shell_prompt_path=$(shq "$WORKER_DIR/prompt.md")
  local cwd_prefix
  cwd_prefix="cd $(shq "$WORKDIR") && "
  case "$agent" in
    claude)   printf '%sclaude %s "$(cat %s)"'   "$cwd_prefix" "${ORCH_CLAUDE_FLAGS:-}"   "$prompt_path" ;;
    codex)
      # codex sandbox_mode=workspace-write only allows writing inside cwd; the
      # worker contract requires writing result.json into $WORKER_DIR which
      # often sits outside that root. Auto-extend writable_roots to cover
      # WORKER_DIR. User-supplied ORCH_CODEX_FLAGS still wins if they pass
      # their own --writable-roots/sandbox config.
      #
      # codex parses each `-c key=value` as TOML, so the array element MUST be
      # a quoted string: writable_roots=["/path"]. A bare writable_roots=[/path]
      # is read as a scalar string and rejected at config-load time
      # (`invalid type: string "[/path]", expected a sequence`). shq() then
      # shell-quotes the whole key=value so those inner quotes and brackets
      # reach codex verbatim instead of being mangled by the shell.
      local codex_cfg="sandbox_workspace_write.writable_roots=[\"$WORKER_DIR\"]"
      local codex_extra="-c $(shq "$codex_cfg")"
      printf '%scodex %s %s "$(cat %s)"' "$cwd_prefix" "${ORCH_CODEX_FLAGS:-}" "$codex_extra" "$prompt_path"
      ;;
    gemini)   printf '%sgemini %s "$(cat %s)"'   "$cwd_prefix" "${ORCH_GEMINI_FLAGS:-}"   "$prompt_path" ;;
    qwen)     printf '%sqwen --prompt-interactive %s "$(cat %s)"' "$cwd_prefix" "${ORCH_QWEN_FLAGS:-}" "$prompt_path" ;;
    opencode) printf '%sopencode' "$cwd_prefix" ;;
    shell)    printf '%sbash -lc "$(cat %s)"' "$cwd_prefix" "$shell_prompt_path" ;;
  esac
}

SURFACE_REF=""
WORKSPACE_CREATED=""
case "$MODE" in
  split)
    args=(new-split "$DIRECTION")
    if [[ -n "$TARGET_SURFACE" ]]; then args+=(--surface "$TARGET_SURFACE"); fi
    if [[ -n "$WORKSPACE_REF" ]]; then args+=(--workspace "$WORKSPACE_REF"); fi
    split_output="$(cmux "${args[@]}")"
    SURFACE_REF="$(printf '%s\n' "$split_output" | awk '{print $2}' | head -n 1)"
    if [[ -z "$SURFACE_REF" ]]; then
      echo "failed to parse surface ref from: $split_output" >&2
      exit 1
    fi
    # All subsequent cmux side-effect output (rename, set-status, log, send,
    # send-key) is informational only — redirect to stderr so stdout stays
    # clean for the final printf "$WORKER_DIR". Callers rely on
    # `WORKER_DIR=$(spawn-worker.sh ...)` capturing exactly one line.
    # Best-effort commands swallow errors; send/send-key must surface failures.
    cmux rename-tab --surface "$SURFACE_REF" "$TITLE" >/dev/null 2>&1 || true
    write_meta "$SURFACE_REF" "$WORKSPACE_REF"

    case "$LAUNCH" in
      interactive)
        cmux set-status "$WORKER_ID" "running:$AGENT" --icon play.fill >/dev/null 2>&1 || true
        cmux log "worker $WORKER_ID started ($AGENT/$ROLE, interactive)" --level progress --source "$WORKER_ID" >/dev/null 2>&1 || true
        line="$(build_interactive_line "$AGENT")"
        # send the launch-line, then submit it with an explicit Enter.
        # Never rely on a trailing \n inside the cmux send argument.
        cmux send --surface "$SURFACE_REF" "$line" 1>&2
        cmux send-key --surface "$SURFACE_REF" enter 1>&2
        if [[ "$AGENT" == "opencode" ]]; then
          # opencode TUI has no positional initial-prompt: launch the TUI,
          # wait for it to be ready, then send the prompt + explicit Enter.
          # Multi-line prompts in the opencode TUI are fragile because each
          # internal newline submits a message - use --launch headless for those.
          sleep "${ORCH_OPENCODE_TUI_DELAY:-3}"
          cmux send --surface "$SURFACE_REF" "$(cat "$WORKER_DIR/effective-prompt.md")" 1>&2
          cmux send-key --surface "$SURFACE_REF" enter 1>&2
        fi
        ;;
      headless)
        # runner.sh does its own `cd "$WORKDIR"` internally, so we don't need
        # the cwd prefix here. Still split send+send-key so the Enter is
        # delivered by the documented path.
        cmux send --surface "$SURFACE_REF" "bash $(shq "$WORKER_DIR/runner.sh")" 1>&2
        cmux send-key --surface "$SURFACE_REF" enter 1>&2
        ;;
    esac

    # Spawn the background watcher. Default policy: on for interactive splits,
    # off for headless (runner.sh already emits the sentinel + status.json).
    case "$WATCH" in
      auto) start_watcher=$([[ "$LAUNCH" == "interactive" ]] && echo 1 || echo 0) ;;
      on)   start_watcher=1 ;;
      off)  start_watcher=0 ;;
    esac
    if [[ "$start_watcher" == "1" ]]; then
      watcher_args=(
        --worker-dir "$WORKER_DIR"
        --interval "$WATCH_INTERVAL"
        --idle-after "$WATCH_IDLE_AFTER"
        --quiet
      )
      if [[ "$AUTO_ANSWER" == "0" ]]; then
        watcher_args+=(--no-auto-answer)
      fi
      if [[ -n "$AUTO_ANSWER_PROFILE" ]]; then
        watcher_args+=(--auto-answer-profile "$AUTO_ANSWER_PROFILE")
      fi
      nohup "$SCRIPT_DIR/watch-worker.sh" "${watcher_args[@]}" \
        >/dev/null 2>&1 &
      printf '%s\n' "$!" > "$WORKER_DIR/watcher.pid"
    fi
    ;;
  workspace)
    workspace_output="$(cmux new-workspace --cwd "$WORKDIR" ${ORCH_CMUX_NEW_FLAGS:-} --command "bash $(shq "$WORKER_DIR/runner.sh")")"
    WORKSPACE_CREATED="$(printf '%s\n' "$workspace_output" | awk '{print $2}' | head -n 1)"
    write_meta "" "$WORKSPACE_CREATED"
    ;;
esac

printf '%s\n' "$WORKER_DIR"
