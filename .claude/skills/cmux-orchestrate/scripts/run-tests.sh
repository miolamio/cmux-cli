#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP" "$ROOT/scripts/__pycache__"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }

bash -n "$ROOT"/scripts/*.sh || fail "shell syntax"
python3 -m py_compile "$ROOT/scripts/validate-contract.py" || fail "python syntax"
pass "syntax checks"

python3 "$ROOT/scripts/validate-contract.py" "$ROOT/tests/fixtures/valid-result.json" --quiet || fail "valid fixture contract"
pass "contract validation accepts valid fixture"

mkdir -p "$TMP/repo"
echo "repo fixture" > "$TMP/repo/README.md"
echo "List README.md and produce result.json" > "$TMP/prompt.md"

# build_interactive_line — exercise the helper directly to verify each agent's
# launch string starts with `cd "$WORKDIR" && `, references the prompt via
# $(cat ...), and crucially does NOT end with \n (Enter is now always sent
# separately via cmux send-key enter).
verify_line() {
  local agent="$1" want_command="$2" line="$3"
  [[ "$line" == cd\ * ]]                        || fail "$agent launch line should start with 'cd '; got: $line"
  [[ "$line" == *"$want_command"* ]]            || fail "$agent launch line should contain '$want_command'; got: $line"
  [[ "$line" == *"\$(cat"* ]]                   || fail "$agent launch line should reference \$(cat ...); got: $line"
  [[ "${line: -2}" != '\n' ]]                   || fail "$agent launch line must NOT end with literal \\n; got tail: ${line: -2}"
  [[ "${line: -1}" != $'\n' ]]                  || fail "$agent launch line must NOT end with a raw newline byte"
}
LINE_TMP="$TMP/line-probe"
mkdir -p "$LINE_TMP"
for agent in claude codex gemini qwen shell; do
  worker_dir="$($ROOT/scripts/spawn-worker.sh --dry-run --run-dir "$LINE_TMP/run" --agent "$agent" --id "L-$agent" --role lp --cwd "$TMP/repo" --prompt "$TMP/prompt.md")"
  line="$(WORKER_DIR="$worker_dir" WORKDIR="$TMP/repo" bash -c "
    source <(awk '/^build_interactive_line\\(\\) \\{/,/^}/' '$ROOT/scripts/spawn-worker.sh')
    shq(){ printf '%q' \"\$1\"; }
    build_interactive_line $agent
  ")"
  case "$agent" in
    claude)   verify_line claude   "claude "  "$line" ;;
    codex)
      verify_line codex    "codex "   "$line"
      [[ "$line" == *"sandbox_workspace_write.writable_roots="* ]] \
        || fail "codex launch line should auto-inject writable_roots covering WORKER_DIR; got: $line"
      # codex parses each -c value as TOML; the array element MUST be quoted
      # (writable_roots=["…"]). A bare [/path] loads as a scalar string and is
      # rejected ("expected a sequence"). Scope the quote check to the flag
      # token — the trailing "$(cat …)" prompt arg has its own quotes.
      codex_flags="${line%% \"\$(cat*}"
      [[ "$codex_flags" == *"writable_roots="*'"'* ]] \
        || fail "codex writable_roots must be a quoted TOML array element (writable_roots=[\"…\"]); got: $line"
      ;;
    gemini)   verify_line gemini   "gemini "  "$line" ;;
    qwen)     verify_line qwen     "qwen --prompt-interactive " "$line" ;;
    shell)    verify_line shell    "bash -lc " "$line" ;;
  esac
  pass "build_interactive_line cd+command+no-trailing-newline: $agent"
done
# opencode is special — no positional prompt, so the line is just `cd ... && opencode`.
opencode_line="$(WORKER_DIR="$LINE_TMP/run/workers/L-claude" WORKDIR="$TMP/repo" bash -c "
  source <(awk '/^build_interactive_line\\(\\) \\{/,/^}/' '$ROOT/scripts/spawn-worker.sh')
  shq(){ printf '%q' \"\$1\"; }
  build_interactive_line opencode
")"
[[ "$opencode_line" == cd\ *"&& opencode" ]] || fail "opencode launch line should end in '&& opencode' with no Enter; got: $opencode_line"
pass "build_interactive_line cd+command+no-trailing-newline: opencode"

# Default (interactive) launch — runner.sh is still generated for fallback.
for agent in claude codex gemini qwen opencode shell; do
  worker_dir="$($ROOT/scripts/spawn-worker.sh --dry-run --run-dir "$TMP/run-int" --agent "$agent" --id "w-$agent" --role "test-$agent" --cwd "$TMP/repo" --prompt "$TMP/prompt.md")"
  [[ -s "$worker_dir/effective-prompt.md" ]] || fail "$agent effective prompt missing"
  [[ -x "$worker_dir/runner.sh" ]] || fail "$agent runner missing (always emitted as fallback)"
  [[ -s "$worker_dir/meta.json" ]] || fail "$agent meta missing"
  grep -q "WORKER_ID: w-$agent" "$worker_dir/effective-prompt.md" || fail "$agent prompt contract missing worker id"
  grep -q "__ORCH_DONE__ w-$agent" "$worker_dir/effective-prompt.md" || fail "$agent prompt contract missing sentinel"
  grep -q '"launch": "interactive"' "$worker_dir/meta.json" || fail "$agent meta should default to interactive"
  grep -q '"sentinel": "__ORCH_DONE__ w-'"$agent"'"' "$worker_dir/meta.json" || fail "$agent meta missing sentinel"
  grep -q 'cmux set-status' "$worker_dir/runner.sh" || fail "$agent cmux status instrumentation missing"
  grep -q "__ORCH_DONE__" "$worker_dir/runner.sh" || fail "$agent runner should print sentinel at exit"
  case "$agent" in
    claude) grep -q "claude --bare -p" "$worker_dir/runner.sh" || fail "claude headless template" ;;
    codex) grep -q "codex exec" "$worker_dir/runner.sh" || fail "codex headless template" ;;
    gemini) grep -q "gemini -p" "$worker_dir/runner.sh" || fail "gemini headless template" ;;
    qwen) grep -q 'qwen "\$PROMPT"' "$worker_dir/runner.sh" || fail "qwen headless template" ;;
    opencode) grep -q "opencode run" "$worker_dir/runner.sh" || fail "opencode headless template" ;;
    shell) grep -q 'bash -lc "\$SHELL_PROMPT"' "$worker_dir/runner.sh" || fail "shell headless template" ;;
  esac
  pass "dry-run interactive worker generation: $agent"
done

# Explicit headless launch
for agent in claude codex gemini qwen opencode shell; do
  worker_dir="$($ROOT/scripts/spawn-worker.sh --dry-run --launch headless --run-dir "$TMP/run-head" --agent "$agent" --id "h-$agent" --role "test-$agent" --cwd "$TMP/repo" --prompt "$TMP/prompt.md")"
  grep -q '"launch": "headless"' "$worker_dir/meta.json" || fail "$agent headless meta should record launch=headless"
  pass "dry-run headless worker generation: $agent"
done

workspace_worker="$($ROOT/scripts/spawn-worker.sh --dry-run --launch headless --mode workspace --run-dir "$TMP/run2" --agent shell --id "w-workspace" --role "test-workspace" --cwd "$TMP/repo" --prompt "$TMP/prompt.md")"
grep -q '"mode": "workspace"' "$workspace_worker/meta.json" || fail "workspace mode meta"
grep -q '"launch": "headless"' "$workspace_worker/meta.json" || fail "workspace mode forces headless meta"
pass "workspace mode dry-run generation"

# Reject the invalid combination (interactive + workspace).
if "$ROOT/scripts/spawn-worker.sh" --dry-run --launch interactive --mode workspace --run-dir "$TMP/run-bad" --agent shell --id "b1" --role "t" --cwd "$TMP/repo" --prompt "$TMP/prompt.md" >/dev/null 2>&1; then
  fail "interactive+workspace should be rejected"
fi
pass "interactive+workspace combination is rejected"

sample_worker="$TMP/run-int/workers/w-shell"
cat > "$sample_worker/result.json" <<'JSON'
{
  "worker_id": "w-shell",
  "agent": "shell",
  "status": "success",
  "summary": "Collected deterministic facts from the fixture repository.",
  "changes": [],
  "evidence": [{"kind": "command", "value": "true", "note": "fixture"}],
  "risks": [],
  "next_steps": []
}
JSON

summary="$($ROOT/scripts/collect-results.sh "$TMP/run-int")"
echo "$summary" | grep -q '"workers": 1' || fail "collect-results worker count"
echo "$summary" | grep -q '"success": 1' || fail "collect-results status count"
pass "collect results"

# wait-worker.sh — picks up an existing result.json without consulting cmux.
out="$($ROOT/scripts/wait-worker.sh --worker-dir "$sample_worker" --timeout 3 --poll 1 --no-screen-check --quiet)"
echo "$out" | grep -q '"status": "success"' || fail "wait-worker should surface status=success from result.json"
echo "$out" | grep -q '"source": "result_file"' || fail "wait-worker should report source=result_file"
pass "wait-worker reads existing result.json"

# wait-worker.sh timeout path — fallback result is created.
no_result_worker="$TMP/run-int/workers/w-claude"
rm -f "$no_result_worker/result.json"
if "$ROOT/scripts/wait-worker.sh" --worker-dir "$no_result_worker" --timeout 1 --poll 1 --no-screen-check --quiet >"$TMP/wait.out"; then
  fail "wait-worker should exit non-zero on timeout"
fi
[[ -s "$no_result_worker/result.json" ]] || fail "wait-worker should create fallback result.json on timeout"
grep -q '"status": "failed"' "$TMP/wait.out" || fail "wait-worker should emit status=failed on timeout"
pass "wait-worker timeout writes fallback result.json"

# close-worker.sh — dry-run produces the expected per-agent quit sequence.
python3 -c '
import json,sys
p=sys.argv[1]
m=json.load(open(p)); m["surface_ref"]="surface:99"; open(p,"w").write(json.dumps(m,indent=2)+"\n")
' "$sample_worker/meta.json"
close_out="$($ROOT/scripts/close-worker.sh --worker-dir "$sample_worker" --dry-run --quiet)"
echo "$close_out" | grep -q 'DRY cmux close-surface --surface surface:99' || fail "close-worker should attempt close-surface"
pass "close-worker dry-run plumbing"

# Per-agent quit-line assertions in close-worker dry-run output.
for agent in claude codex gemini qwen opencode; do
  meta_path="$TMP/run-int/workers/w-$agent/meta.json"
  python3 -c '
import json,sys
p=sys.argv[1]
m=json.load(open(p)); m["surface_ref"]="surface:'$agent'"; open(p,"w").write(json.dumps(m,indent=2)+"\n")
' "$meta_path"
  out="$($ROOT/scripts/close-worker.sh --worker-dir "$TMP/run-int/workers/w-$agent" --dry-run --quiet)"
  case "$agent" in
    claude|codex)   echo "$out" | grep -q "/exit" || fail "close-worker $agent should send /exit" ;;
    gemini|qwen)    echo "$out" | grep -q "/quit" || fail "close-worker $agent should send /quit" ;;
    opencode)       echo "$out" | grep -q "ctrl+c" || fail "close-worker opencode should send ctrl+c" ;;
  esac
  pass "close-worker quit sequence: $agent"
done

# watch-worker.sh — sentinel and needs_help detection via --screen-source.
watch_dir="$TMP/watch/w"
mkdir -p "$watch_dir"
python3 - "$watch_dir/meta.json" <<'PY'
import json, sys
json.dump({
  "worker_id": "w",
  "agent": "claude",
  "surface_ref": "surface:test",
  "sentinel": "__ORCH_DONE__ w"
}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-done.txt" <<'EOF'
all tests green
__ORCH_DONE__ w success
EOF
cat > "$TMP/screen-help.txt" <<'EOF'
should I overwrite the existing file or merge with it?
__ORCH_NEED_HELP__ overwrite-or-merge for src/auth.ts
EOF

"$ROOT/scripts/watch-worker.sh" --worker-dir "$watch_dir" --screen-source "$TMP/screen-done.txt" --once --quiet
grep -q '"sentinel_seen": true'  "$watch_dir/state.json" || fail "watcher should record sentinel_seen=true"
grep -q '"sentinel_status": "success"' "$watch_dir/state.json" || fail "watcher should record sentinel_status=success"
pass "watch-worker detects __ORCH_DONE__"

rm -f "$watch_dir/state.json"
if "$ROOT/scripts/watch-worker.sh" --worker-dir "$watch_dir" --screen-source "$TMP/screen-help.txt" --once --quiet --no-notify; then
  fail "watcher with needs_help should exit non-zero in --once mode"
fi
grep -q '"needs_help": true' "$watch_dir/state.json" || fail "watcher should record needs_help=true"
grep -q '"needs_help_pending": true' "$watch_dir/state.json" || fail "watcher should mark needs_help_pending"
grep -q 'overwrite-or-merge' "$watch_dir/state.json" || fail "watcher should capture needs_help reason"
pass "watch-worker detects __ORCH_NEED_HELP__"

# wait-worker.sh — needs_help branch (exit 3) when state.json says so.
if "$ROOT/scripts/wait-worker.sh" --worker-dir "$watch_dir" --timeout 2 --poll 1 --no-screen-check --quiet >"$TMP/wait-help.out"; then
  fail "wait-worker should exit non-zero on needs_help"
fi
grep -q '"source": "needs_help"' "$TMP/wait-help.out" || fail "wait-worker should report source=needs_help"
grep -q 'overwrite-or-merge' "$TMP/wait-help.out" || fail "wait-worker should carry the help reason in JSON output"
pass "wait-worker exits 3 with source=needs_help"

# send-to-worker.sh — dry-run text + key, with interventions.jsonl log.
"$ROOT/scripts/send-to-worker.sh" --worker-dir "$watch_dir" --text "merge — keep existing" --reason "answer overwrite-or-merge" --dry-run --quiet >"$TMP/send-text.out"
grep -q 'DRY cmux send --surface surface:test merge'         "$TMP/send-text.out" || fail "send-to-worker should print send command"
grep -q 'DRY cmux send-key --surface surface:test enter'     "$TMP/send-text.out" || fail "send-to-worker should auto-append Enter"
"$ROOT/scripts/send-to-worker.sh" --worker-dir "$watch_dir" --key escape --reason "abort" --dry-run --quiet >"$TMP/send-key.out"
grep -q 'DRY cmux send-key --surface surface:test escape'    "$TMP/send-key.out"  || fail "send-to-worker --key should call send-key"
[[ -s "$watch_dir/interventions.jsonl" ]] || fail "send-to-worker should log interventions.jsonl"
grep -q '"payload_kind": "text"' "$watch_dir/interventions.jsonl" || fail "interventions.jsonl should record text payload"
grep -q '"payload_kind": "key"'  "$watch_dir/interventions.jsonl" || fail "interventions.jsonl should record key payload"
pass "send-to-worker dry-run + interventions log"

# send-to-worker.sh --no-enter must skip the auto-Enter.
"$ROOT/scripts/send-to-worker.sh" --worker-dir "$watch_dir" --text "partial" --no-enter --dry-run --quiet >"$TMP/send-noenter.out"
if grep -q 'send-key --surface surface:test enter' "$TMP/send-noenter.out"; then
  fail "send-to-worker --no-enter should NOT append Enter"
fi
pass "send-to-worker --no-enter suppresses the auto-Enter"

# spawn-worker.sh dry-run must NOT touch watcher.pid (only real launches do).
nw_worker="$($ROOT/scripts/spawn-worker.sh --dry-run --run-dir "$TMP/nw" --agent claude --id w --role r --cwd "$TMP/repo" --prompt "$TMP/prompt.md")"
[[ ! -e "$nw_worker/watcher.pid" ]] || fail "dry-run spawn-worker should not write watcher.pid"
pass "spawn-worker --dry-run does not spawn a watcher"

# close-worker.sh dry-run cleans up a stale watcher.pid entry.
echo "99999" > "$watch_dir/watcher.pid"
python3 -c '
import json, sys
m=json.load(open(sys.argv[1])); m["launch"]="interactive"; open(sys.argv[1],"w").write(json.dumps(m,indent=2)+"\n")
' "$watch_dir/meta.json"
"$ROOT/scripts/close-worker.sh" --worker-dir "$watch_dir" --dry-run --quiet >"$TMP/close-watch.out"
grep -q 'DRY kill watcher pid=99999' "$TMP/close-watch.out" || fail "close-worker should kill recorded watcher pid (dry-run)"
[[ ! -e "$watch_dir/watcher.pid" ]] || fail "close-worker should remove watcher.pid"
pass "close-worker kills the watcher before tearing down the pane"

# --- relaxed sentinel detection (tolerates leading whitespace and missing/
#     extra underscores around the marker word). Models sometimes emit
#     "ORCH_DONE id success" instead of the strict form.
typo_dir="$TMP/sentinel-typo"
mkdir -p "$typo_dir"
python3 - "$typo_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "tz", "agent": "claude", "surface_ref": "surface:typo",
           "sentinel": "__ORCH_DONE__ tz"}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-typo.txt" <<'EOF'
result.json written
  ORCH_DONE tz success
EOF
"$ROOT/scripts/watch-worker.sh" --worker-dir "$typo_dir" \
  --screen-source "$TMP/screen-typo.txt" --once --quiet --no-notify --no-auto-answer
grep -q '"sentinel_seen": true'  "$typo_dir/state.json" || fail "relaxed sentinel should match 'ORCH_DONE' typo + leading whitespace"
grep -q '"sentinel_status": "success"' "$typo_dir/state.json" || fail "relaxed sentinel should pull status"
pass "watch-worker tolerates ORCH_DONE typo and leading whitespace"

# Same relaxation for __ORCH_NEED_HELP__.
help_typo_dir="$TMP/help-typo"
mkdir -p "$help_typo_dir"
python3 - "$help_typo_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "ht", "agent": "claude", "surface_ref": "surface:ht",
           "sentinel": "__ORCH_DONE__ ht"}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-help-typo.txt" <<'EOF'
hmm stuck
  ORCH_NEED_HELP cannot decide between merge and overwrite
EOF
if "$ROOT/scripts/watch-worker.sh" --worker-dir "$help_typo_dir" \
     --screen-source "$TMP/screen-help-typo.txt" --once --quiet --no-notify --no-auto-answer; then
  fail "watcher in --once should exit 3 when needs_help observed"
fi
grep -q '"needs_help": true' "$help_typo_dir/state.json" || fail "relaxed needs_help should match typo"
grep -q 'cannot decide' "$help_typo_dir/state.json" || fail "relaxed needs_help should capture reason"
pass "watch-worker tolerates ORCH_NEED_HELP typo and leading whitespace"

# --- needs_help must NOT false-positive on the contract template's literal
# placeholder `__ORCH_NEED_HELP__ <short reason>` (echoed when an agent
# displays its contract on screen).
tmpl_dir="$TMP/needs-help-template"
mkdir -p "$tmpl_dir"
python3 - "$tmpl_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "th", "agent": "claude", "surface_ref": "surface:th",
           "sentinel": "__ORCH_DONE__ th"}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-help-template.txt" <<'EOF'
The orchestrator contract is:
__ORCH_NEED_HELP__ <short reason>
End of contract.
EOF
"$ROOT/scripts/watch-worker.sh" --worker-dir "$tmpl_dir" \
  --screen-source "$TMP/screen-help-template.txt" --once --quiet --no-notify --no-auto-answer
grep -q '"needs_help": false' "$tmpl_dir/state.json" || fail "needs_help should NOT trigger on contract template placeholder"
pass "watch-worker ignores contract template '<short reason>' placeholder"

# --- auto-answer: claude Bash permission dialog fires once (and respects cooldown).
aa_dir="$TMP/auto-answer/claude"
mkdir -p "$aa_dir"
python3 - "$aa_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "aac", "agent": "claude", "surface_ref": "surface:aa",
           "sentinel": "__ORCH_DONE__ aac"}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-claude-bash.txt" <<'EOF'
Bash command
ls
1. Yes
2. Yes, and don't ask again for ls commands
3. No, and tell Claude what to do differently
EOF
"$ROOT/scripts/watch-worker.sh" --worker-dir "$aa_dir" \
  --screen-source "$TMP/screen-claude-bash.txt" --once --quiet --no-notify \
  --auto-answer-dry-run
grep -q '"auto_answers_fired": 1' "$aa_dir/state.json" || fail "auto-answer should fire on Claude Bash dialog"
grep -q '"last_auto_answer": "bash-perm-always"' "$aa_dir/state.json" || fail "auto-answer should record rule name"
grep -q '"sender": "watcher"' "$aa_dir/interventions.jsonl" || fail "auto-answer should log watcher intervention"
grep -q '"payload_value": "2"' "$aa_dir/interventions.jsonl" || fail "auto-answer should send '2' to Claude bash perm"
[[ -s "$aa_dir/auto-answers.state" ]] || fail "auto-answer should write cooldown state"
pass "watch-worker auto-answers Claude Bash perm dialog"

# Second tick within cooldown: no new intervention recorded.
"$ROOT/scripts/watch-worker.sh" --worker-dir "$aa_dir" \
  --screen-source "$TMP/screen-claude-bash.txt" --once --quiet --no-notify \
  --auto-answer-dry-run
intervene_count=$(wc -l < "$aa_dir/interventions.jsonl" | tr -d ' ')
[[ "$intervene_count" -eq 1 ]] || fail "auto-answer cooldown should prevent re-firing within window (got $intervene_count entries)"
pass "watch-worker auto-answer respects cooldown"

# --- auto-answer: Claude Read-tool session-scoped variant ("Yes, allow reading … during this session")
rp_dir="$TMP/auto-answer/claude-read"
mkdir -p "$rp_dir"
python3 - "$rp_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "rp", "agent": "claude", "surface_ref": "surface:rp",
           "sentinel": "__ORCH_DONE__ rp"}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-claude-read.txt" <<'EOF'
Read(/some/file.md)
Do you want to proceed?
1. Yes
2. Yes, allow reading from .cmux-orchestrator/ during this session
3. No
EOF
"$ROOT/scripts/watch-worker.sh" --worker-dir "$rp_dir" \
  --screen-source "$TMP/screen-claude-read.txt" --once --quiet --no-notify \
  --auto-answer-dry-run
grep -q '"last_auto_answer": "read-perm-session"' "$rp_dir/state.json" || fail "auto-answer should match session-scoped Read perm dialog"
grep -q '"payload_value": "2"' "$rp_dir/interventions.jsonl" || fail "session-scoped Read perm rule should send '2'"
pass "watch-worker auto-answers Claude session-scoped Read perm dialog"

# --- auto-answer must match patterns that span wrapped terminal lines
# (narrow split panes split "Yes, and don't ask again" into "Yes, and don't"
# + "    ask again"). The watcher flattens whitespace before matching.
wrap_dir="$TMP/auto-answer/claude-wrapped"
mkdir -p "$wrap_dir"
python3 - "$wrap_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "ww", "agent": "claude", "surface_ref": "surface:ww",
           "sentinel": "__ORCH_DONE__ ww"}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-claude-wrap.txt" <<'EOF'
   Bash command: rtk ls
   Do you want to
   proceed?
   1. Yes
   2.Yes, and don't
     ask again for
     rtk ls commands
   3. No
EOF
"$ROOT/scripts/watch-worker.sh" --worker-dir "$wrap_dir" \
  --screen-source "$TMP/screen-claude-wrap.txt" --once --quiet --no-notify \
  --auto-answer-dry-run
grep -q '"auto_answers_fired": 1' "$wrap_dir/state.json" || fail "auto-answer must fire even when dialog text wraps across terminal lines"
grep -q '"last_auto_answer": "bash-perm-always"' "$wrap_dir/state.json" || fail "wrapped match should still resolve to bash-perm-always"
pass "watch-worker auto-answer matches across wrapped terminal lines"

# --- auto-answer: gemini trust-folder dialog
ga_dir="$TMP/auto-answer/gemini"
mkdir -p "$ga_dir"
python3 - "$ga_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "g", "agent": "gemini", "surface_ref": "surface:g",
           "sentinel": "__ORCH_DONE__ g"}, open(sys.argv[1], "w"), indent=2)
PY
cat > "$TMP/screen-gemini-trust.txt" <<'EOF'
Do you trust the files in this folder?
1. Yes (and trust this folder going forward)
2. No
EOF
"$ROOT/scripts/watch-worker.sh" --worker-dir "$ga_dir" \
  --screen-source "$TMP/screen-gemini-trust.txt" --once --quiet --no-notify \
  --auto-answer-dry-run
grep -q '"last_auto_answer": "trust-folder"' "$ga_dir/state.json" || fail "gemini auto-answer should match trust-folder rule"
grep -q '"payload_value": "1"' "$ga_dir/interventions.jsonl" || fail "gemini trust-folder rule should send '1'"
pass "watch-worker auto-answers Gemini trust-folder dialog"

# --- --no-auto-answer disables firing entirely.
na_dir="$TMP/no-auto-answer"
mkdir -p "$na_dir"
python3 - "$na_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "n", "agent": "claude", "surface_ref": "surface:n",
           "sentinel": "__ORCH_DONE__ n"}, open(sys.argv[1], "w"), indent=2)
PY
"$ROOT/scripts/watch-worker.sh" --worker-dir "$na_dir" \
  --screen-source "$TMP/screen-claude-bash.txt" --once --quiet --no-notify --no-auto-answer
[[ ! -s "$na_dir/interventions.jsonl" ]] || fail "--no-auto-answer should not log any intervention"
grep -q '"auto_answers_fired": 0' "$na_dir/state.json" || fail "--no-auto-answer should leave counter at 0"
pass "watch-worker --no-auto-answer suppresses firing"

# --- auto-answer hot-reload: mid-run TSV edits take effect without restart.
# Closes the loop on the "added a new rule, watcher kept hanging on the dialog"
# pain point from the 2026-05-17 e2e (run 20260517-072103-tic-tac-toe-v2).
hr_dir="$TMP/auto-answer/hot-reload"
mkdir -p "$hr_dir"
python3 - "$hr_dir/meta.json" <<'PY'
import json, sys
json.dump({"worker_id": "hr", "agent": "claude", "surface_ref": "surface:hr",
           "sentinel": "__ORCH_DONE__ hr"}, open(sys.argv[1], "w"), indent=2)
PY
hr_profile="$TMP/auto-answer/hot-reload.tsv"
: > "$hr_profile"  # start with zero rules
cat > "$TMP/screen-hot-reload.txt" <<'EOF'
Custom dialog: confirm reboot?
1. Yes, reboot now
2. No
EOF
"$ROOT/scripts/watch-worker.sh" --worker-dir "$hr_dir" \
  --screen-source "$TMP/screen-hot-reload.txt" --interval 1 --quiet --no-notify \
  --auto-answer-profile "$hr_profile" --auto-answer-dry-run &
hr_pid=$!
hr_cleanup() { kill -TERM "$hr_pid" 2>/dev/null || true; wait "$hr_pid" 2>/dev/null || true; }
sleep 2
if ! grep -q '"auto_answers_fired": 0' "$hr_dir/state.json"; then
  hr_cleanup; fail "empty profile should not fire on first ticks"
fi
# Live-edit the profile to add a matching rule. Tab-separated → printf with \t.
printf 'reboot-yes\tconfirm reboot\ttext\t1\t30\thot-reload-test\n' > "$hr_profile"
sleep 4
hr_cleanup
grep -q '"auto_answers_fired": 1' "$hr_dir/state.json" || fail "hot-reload should pick up new rule and fire it"
grep -q '"last_auto_answer": "reboot-yes"' "$hr_dir/state.json" || fail "hot-reload should record new rule name"
grep -q 'profile .* changed' "$hr_dir/watcher.log" || fail "watcher should log profile reload"
pass "watch-worker hot-reloads auto-answer profile when TSV changes mid-run"

# --- wait-worker idle-with-result fallback (sentinel-optional)
iwr_dir="$TMP/idle-with-result"
mkdir -p "$iwr_dir"
cat > "$iwr_dir/meta.json" <<'JSON'
{
  "worker_id": "iwr",
  "agent": "claude",
  "surface_ref": "surface:iwr",
  "sentinel": "__ORCH_DONE__ iwr"
}
JSON
cat > "$iwr_dir/state.json" <<'JSON'
{
  "worker_id": "iwr",
  "agent": "claude",
  "surface_ref": "surface:iwr",
  "iteration": 1,
  "last_screen_hash": "x",
  "last_change_at": "2026-05-17T00:00:00Z",
  "idle_seconds": 120,
  "idle_since": "2026-05-17T00:00:00Z",
  "sentinel_seen": false,
  "sentinel_status": null,
  "needs_help": false,
  "needs_help_reason": null,
  "needs_help_pending": false,
  "result_present": true,
  "auto_answers_fired": 0,
  "last_auto_answer": null,
  "last_auto_answer_at": null,
  "updated_at": "2026-05-17T00:02:00Z"
}
JSON
echo '{"some": "malformed result"}' > "$iwr_dir/result.json"
iwr_out="$("$ROOT/scripts/wait-worker.sh" --worker-dir "$iwr_dir" --timeout 3 --poll 1 --no-screen-check --quiet)"
echo "$iwr_out" | grep -q '"source": "idle_with_result"' || fail "wait-worker should fall through to idle_with_result when sentinel missing + result present"
echo "$iwr_out" | grep -q '"status": "partial"' || fail "wait-worker should default to partial when invalid result.json lacks a salvageable status"
pass "wait-worker accepts idle+result as terminal without sentinel"

# Salvage the status field from a partially-shaped (but unsalvable-by-validator) file.
echo '{"worker_id":"iwr","agent":"claude","status":"success"}' > "$iwr_dir/result.json"
iwr_out2="$("$ROOT/scripts/wait-worker.sh" --worker-dir "$iwr_dir" --timeout 3 --poll 1 --no-screen-check --quiet)"
echo "$iwr_out2" | grep -q '"status": "success"' || fail "wait-worker should salvage status from invalid-but-partial result.json"
echo "$iwr_out2" | grep -q '"source": "idle_with_result"' || fail "wait-worker should still report source=idle_with_result"
pass "wait-worker salvages status from partial result.json"

# --idle-terminal 0 disables the fallback (status quo behavior).
echo '{"some": "malformed result"}' > "$iwr_dir/result.json"
if "$ROOT/scripts/wait-worker.sh" --worker-dir "$iwr_dir" --timeout 2 --poll 1 --no-screen-check --quiet --idle-terminal 0 >"$TMP/iwr-off.out"; then
  fail "wait-worker with --idle-terminal 0 should not exit via idle_with_result; should reach timeout"
fi
grep -q '"source": "timeout"' "$TMP/iwr-off.out" || fail "wait-worker --idle-terminal 0 should hit timeout branch"
pass "wait-worker --idle-terminal 0 restores legacy require-sentinel-or-valid-result behavior"

# --- debug-session.sh shape: markdown header + worker section + jsonl line each event.
ds_run="$TMP/run-debug"
mkdir -p "$ds_run/workers/w1"
cat > "$ds_run/workers/w1/meta.json" <<'JSON'
{
  "worker_id": "w1",
  "agent": "claude",
  "role": "impl",
  "surface_ref": "surface:1",
  "launch": "interactive",
  "mode": "split",
  "sentinel": "__ORCH_DONE__ w1"
}
JSON
cat > "$ds_run/workers/w1/state.json" <<'JSON'
{
  "worker_id": "w1", "agent": "claude", "surface_ref": "surface:1",
  "iteration": 5, "last_screen_hash": "h", "last_change_at": "2026-05-17T00:00:10Z",
  "idle_seconds": 0, "idle_since": null,
  "sentinel_seen": true, "sentinel_status": "success",
  "needs_help": false, "needs_help_reason": null, "needs_help_pending": false,
  "result_present": true, "auto_answers_fired": 1,
  "last_auto_answer": "bash-perm-always", "last_auto_answer_at": "2026-05-17T00:00:05Z",
  "updated_at": "2026-05-17T00:00:10Z"
}
JSON
printf '%s\n' '{"worker_id":"w1","agent":"claude","status":"success","summary":"ok","changes":[],"evidence":[],"risks":[],"next_steps":[]}' > "$ds_run/workers/w1/result.json"
cat > "$ds_run/workers/w1/interventions.jsonl" <<'JSONL'
{"timestamp":"2026-05-17T00:00:05Z","worker_id":"w1","sender":"watcher","action":"send","payload_kind":"text","payload_value":"2","appended_enter":true,"dry_run":false,"reason":"auto-answer(bash-perm-always)"}
JSONL
cat > "$ds_run/workers/w1/watcher.log" <<'LOG'
2026-05-17T00:00:00Z auto-answer: loaded 3 rule(s) from claude.tsv
2026-05-17T00:00:05Z auto-answer fired: bash-perm-always (kind=text value=2)
2026-05-17T00:00:10Z sentinel seen with status=success; exiting
LOG

ds_md="$("$ROOT/scripts/debug-session.sh" --run-dir "$ds_run" --format markdown)"
echo "$ds_md" | grep -q "# debug-session: run-debug" || fail "debug-session markdown should include run header"
echo "$ds_md" | grep -q "## \`w1\` — claude / impl" || fail "debug-session markdown should include worker section"
echo "$ds_md" | grep -q "auto_answers_fired=1" || fail "debug-session should surface auto-answer count"
echo "$ds_md" | grep -q "auto-answer fired: bash-perm-always" || fail "debug-session should include watcher log line"
echo "$ds_md" | grep -q "watcher/send(text='2')" || fail "debug-session should render watcher intervention"
pass "debug-session.sh markdown timeline"

ds_jsonl="$("$ROOT/scripts/debug-session.sh" --run-dir "$ds_run" --format jsonl)"
ds_line_count=$(printf '%s\n' "$ds_jsonl" | wc -l | tr -d ' ')
[[ "$ds_line_count" -ge 3 ]] || fail "debug-session jsonl should emit one line per event (got $ds_line_count)"
printf '%s\n' "$ds_jsonl" | python3 -c '
import json,sys
for line in sys.stdin:
  line=line.strip()
  if not line: continue
  json.loads(line)
' || fail "debug-session jsonl output should parse as JSONL"
pass "debug-session.sh jsonl format parses cleanly"

# Worker filter limits to one section.
ds_filter="$("$ROOT/scripts/debug-session.sh" --run-dir "$ds_run" --worker w1 --format text)"
echo "$ds_filter" | grep -q "workers : 1 (w1)" || fail "debug-session --worker should limit to filtered worker"
pass "debug-session.sh --worker filter"

echo "All local package tests passed."
