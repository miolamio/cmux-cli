---
name: cmux-orchestrate
argument-hint: "<high-level task>"
description: Run a top-level Claude Code session as an autonomous multi-agent orchestrator in cmux. Spawns each worker as a live interactive TUI session (Claude / Codex / Gemini / Qwen / OpenCode) inside a cmux split, drives it without stealing focus, waits for a result.json + __ORCH_DONE__ sentinel, then gracefully shuts the pane down. Requires the cmux-cli skill for cmux command plumbing; this skill owns task decomposition, worker contracts, completion detection, shutdown, result synthesis, and verification.
disable-model-invocation: true
allowed-tools: Bash(cmux:*), Bash(git:*), Bash(mkdir:*), Bash(cat:*), Bash(jq:*), Bash(python3:*), Bash(chmod:*), Bash(date:*), Bash(test:*), Bash(find:*), Bash(sed:*), Bash(awk:*), Bash(printf:*), Bash(bash:*), Bash(tail:*), Bash(head:*), Bash(wc:*), Bash(cp:*), Bash(mv:*), Bash(command:*), Bash(pwd:*), Bash(tee:*), Bash(grep:*), Bash(mktemp:*), Bash(rm:*), Bash(sort:*), Bash(dirname:*), Bash(basename:*), Bash(unzip:*), Bash(tar:*), Bash(sleep:*)
---

# cmux-orchestrate

You are the **top-level orchestration lead**. Solve the user's high-level task by planning, spawning, supervising, collecting, verifying, synthesizing, and finally **closing** the work of bounded lower-level agents in cmux.

Workers run as **live interactive TUI sessions** (Claude Code / Codex / Gemini CLI / Qwen Code / OpenCode) inside cmux splits. The user can watch each worker reason in real time; you drive them through `cmux send` / `cmux read-screen` without ever stealing focus. When a worker finishes, you close its pane.

This skill is the strategy layer. Use the separate `cmux-cli` skill as the cmux control-plane reference for exact commands, split layouts, Feed/hooks, event streams, browser automation, sidebar metadata, and per-agent launch quirks. Do not duplicate the cmux CLI catalog here.

## Skill composition with cmux-cli

Use this division of responsibility:

| Layer | Owner | Responsibility |
|---|---|---|
| Orchestration brain | `cmux-orchestrate` | Decompose task, choose agents, enforce budgets/contracts, merge patches, verify, report. |
| cmux plumbing | `cmux-cli` | `cmux ping`, `identify`, `new-split`, `send`, `read-screen`, `events`, Feed/hooks, sidebar, browser, team wrappers. |
| Lower workers | Claude Code / Codex / Gemini / OpenCode / Qwen / shell | Execute bounded subtasks and write artifacts. |

Before using unfamiliar cmux commands, consult the installed `cmux-cli` skill files, preferably:

```text
~/.claude/skills/cmux-cli/SKILL.md
~/.claude/skills/cmux-cli/GUIDE.md
~/.claude/skills/cmux-cli/references/orchestration.md
~/.claude/skills/cmux-cli/references/agents.md
~/.claude/skills/cmux-cli/references/feed-events.md
~/.claude/skills/cmux-cli/references/sidebar.md
```

Project-local `.claude/skills/cmux-cli/` takes precedence if present.

## Operating rules

1. Start from one top-level Claude Code session running inside cmux.
2. The top-level session is the only stateful coordinator. Workers do not coordinate with each other.
3. Create one run directory: `.cmux-orchestrator/runs/<YYYYMMDD-HHMMSS>-<slug>/`.
4. Launch worker sessions as cmux **splits in the same workspace by default**. Use a new workspace only when the worker needs a different project root, VM/SSH context, or clearly separate repo.
5. Default launch mode is **interactive** — the live TUI of the chosen agent runs in the split and is visible to the user. Use `--launch headless` only for shell verifiers, CI-style determinism, or multi-line OpenCode prompts.
6. Give each worker a compact prompt, explicit workdir, output paths, token/turn budget, the JSON result contract, and the `__ORCH_DONE__` completion sentinel.
7. Never pass lower agents the full conversation transcript.
8. Wait for completion via `wait-worker.sh` — polls `result.json` first, falls back to scanning the cmux surface for the sentinel. Use `cmux read-screen --lines 40` directly only for diagnosis.
9. Close every worker pane when it is done. Run `close-worker.sh --worker-dir ...` — auto-close is the default policy for both success and failure.
10. Use worktrees or disjoint file ownership for parallel edits.
11. Run deterministic verification yourself: tests, linters, type checks, diffs, patch inspection.
12. Merge only after review. If workers conflict, synthesize manually or spawn a targeted resolver.
13. Do not stop for ordinary ambiguity. Make a safe assumption and continue. Stop only for credentials, missing auth/CLIs with no fallback, or unsafe/destructive permissions.

## Initial health check

Run these before spawning workers:

```bash
cmux ping
cmux identify --json || cmux identify
cmux tree --json || true
command -v claude || true
command -v codex || true
command -v gemini || true
command -v opencode || true
command -v qwen || true
test -f .claude/skills/cmux-cli/SKILL.md || test -f ~/.claude/skills/cmux-cli/SKILL.md || echo "cmux-cli skill not found"
git rev-parse --show-toplevel 2>/dev/null || pwd
git status --short 2>/dev/null || true
```

If cmux is available, install hooks once per machine when appropriate:

```bash
cmux hooks setup --yes || cmux hooks setup || true
```

Record available agents, cmux refs, and assumptions in `<run_dir>/manifest.json`. If an agent is unavailable, skip it and choose the next best available agent.

## Decomposition pattern

Use this sequence:

1. **Plan**: goal, acceptance criteria, constraints, risk areas, verification commands.
2. **Scout**: shell facts first; then read-only LLM workers for codebase exploration or hypotheses.
3. **Implement**: one or more edit-capable workers in isolated worktrees or non-overlapping file ranges.
4. **Review**: independent reviewers see only relevant diff/context.
5. **Verify**: top-level session runs deterministic checks.
6. **Synthesize**: merge patches, resolve conflicts, rerun checks, produce final report.

Do not spawn every agent by default. Start with the smallest useful team and add parallelism only when it reduces uncertainty or wall-clock time.

## Agent selection

Default roles:

- `shell`: deterministic facts, tests, lint, grep, git diff, metrics. Use first whenever possible.
- `claude`: deep implementation, architectural synthesis, difficult debugging.
- `codex`: CI-style implementation, patch generation, structured automation.
- `gemini`: broad codebase exploration, large-context review, alternative designs.
- `opencode`: implementation/review through configured provider/model and reusable project agents.
- `qwen`: additional headless coding/review attempt, especially when a second implementation path is useful.

## Worker prompt contract

Every worker prompt must include:

```text
ROLE: <role>
TASK: <bounded task>
WORKDIR: <absolute path>
OUTPUT: write final JSON to <worker_dir>/result.json
BUDGET: max <N> minutes, max <N> turns, concise output
CONSTRAINTS:
- Do not ask the human for help.
- Do not read unrelated files.
- Do not make broad refactors.
- If blocked, report the smallest blocking fact and stop.
- Final artifact must be valid JSON matching the schema below.
SCHEMA:
{
  "worker_id": "string",
  "agent": "claude|codex|gemini|opencode|qwen|shell",
  "status": "success|partial|failed|blocked",
  "summary": "<=120 words",
  "changes": [{"path": "relative/path", "summary": "what changed"}],
  "evidence": [{"kind": "command|file|diff|log", "value": "...", "note": "..."}],
  "risks": ["risk"],
  "next_steps": ["action"]
}
```

Use `reference/agent-contract.md` for the expanded template.

## Token economy rules

- Lower agents run as live interactive TUI sessions by default. Tokens come from the bounded prompt, not from the launch mode — interactive vs headless cost the same per turn.
- Target under 1,000 words per worker prompt.
- Give workers paths, failing command tails, diff snippets, and acceptance criteria; do not give chat history.
- Do not read full worker logs into top-level context. Read `result.json` first, then small tails of `cmux read-screen` only if needed.
- Ask workers to write artifacts to disk and to emit the `__ORCH_DONE__` sentinel. The sentinel is the **primary** signal but is no longer **required**: `wait-worker.sh` will also accept a valid `result.json` on disk (preferred) or — as a fallback — an existing `result.json` plus ≥30s of pane idleness (`source:"idle_with_result"`). This guards against models that hallucinate or skip the sentinel. Synthesize from files and diffs.
- Resume a worker session only when its saved context is clearly cheaper than re-prompting.
- Use shell workers (`--launch headless`) for deterministic facts before asking an LLM to infer facts.
- Prefer independent small workers over one large worker when tasks are separable.

## Worker lifecycle (interactive)

This is the canonical loop the orchestrator runs for every worker. Each step delegates to a helper script — do not inline the cmux plumbing.

```bash
# 1. Spawn — creates split, sends interactive launch line (e.g. `claude "$(cat .../effective-prompt.md)"`)
WORKER_DIR=$(.claude/skills/cmux-orchestrate/scripts/spawn-worker.sh \
  --run-dir "$RUN_DIR" \
  --agent claude --id w1-impl --role implementer \
  --cwd "$REPO" \
  --prompt "$RUN_DIR/prompts/w1.md")

# 2. Wait — polls result.json AND scans the surface for "__ORCH_DONE__ <id> <status>".
#    Falls through to source=idle_with_result if the result file is present but
#    the sentinel never arrives and the pane stays idle ≥ --idle-terminal (default 30s).
.claude/skills/cmux-orchestrate/scripts/wait-worker.sh \
  --worker-dir "$WORKER_DIR" \
  --timeout 900 --poll 2 --quiet

# 3. Close — graceful per-agent quit sequence then cmux close-surface
.claude/skills/cmux-orchestrate/scripts/close-worker.sh \
  --worker-dir "$WORKER_DIR" --quiet
```

For shell verifiers, large multi-line OpenCode prompts, or CI determinism use `--launch headless`. The same `wait-worker.sh` / `close-worker.sh` cycle applies — `runner.sh` emits the sentinel as its final line.

## Supervising live worker sessions

You are responsible for watching what each worker actually does on screen, not just waiting for a final file to appear. The skill wires this up for you.

**What runs automatically.** `spawn-worker.sh` (default `--launch interactive`) starts `watch-worker.sh` in the background for the new split and records its PID in `$WORKER_DIR/watcher.pid`. The watcher polls `cmux read-screen` every 3 s (configurable with `--watch-interval`), writes the latest snapshot to `$WORKER_DIR/screen.last.txt`, and maintains a machine-readable summary in `$WORKER_DIR/state.json`:

```json
{
  "worker_id": "w1-impl",
  "agent": "claude",
  "surface_ref": "surface:7",
  "iteration": 42,
  "last_screen_hash": "<sha256>",
  "last_change_at": "2026-05-16T19:51:02Z",
  "idle_seconds": 0,
  "idle_since": null,
  "sentinel_seen": false,
  "sentinel_status": null,
  "needs_help": false,
  "needs_help_reason": null,
  "needs_help_pending": false,
  "updated_at": "2026-05-16T19:51:05Z"
}
```

The watcher escalates on three conditions and additionally **auto-answers
known permission/trust dialogs** per-agent (see [`reference/auto-answer.md`](reference/auto-answer.md)):

| Condition | What the watcher does | What you should do |
|---|---|---|
| `__ORCH_DONE__ <id> <status>` on screen (relaxed: tolerates leading whitespace and missing/extra underscores around the marker) | exit 0, sets `sentinel_seen=true` | proceed with `wait-worker.sh` → `close-worker.sh` |
| `__ORCH_NEED_HELP__ <reason>` on screen (same relaxation) | logs to cmux, flips `needs_help_pending=true`, calls `cmux notify`, keeps running | `wait-worker.sh` returns exit 3 + `source:"needs_help"`; answer via `send-to-worker.sh` |
| Screen unchanged for ≥ `--watch-idle-after` seconds (default 60) | `cmux log "worker $id idle ${n}s"`, sets `idle_since` | inspect `screen.last.txt`; nudge via `send-to-worker.sh` (`--text "continue"`) or close as `failed` if truly hung |
| Known permission/trust dialog matches a profile rule (e.g. Claude "Yes, and don't ask again", Gemini trust-folder) | sends the configured response via `send-to-worker.sh --sender watcher`, increments `auto_answers_fired`, records cooldown in `auto-answers.state` | nothing — but check the rule count in `state.json` and the entries in `interventions.jsonl` for forensics |

**The orchestrator loop.** Treat each in-flight worker as a small state machine:

```bash
while [[ -z "$ALL_DONE" ]]; do
  for WORKER_DIR in "$RUN_DIR"/workers/*/; do
    RC=0
    OUT=$("$SCRIPT_DIR/wait-worker.sh" --worker-dir "$WORKER_DIR" --timeout 30 --poll 2 --quiet) || RC=$?
    case $RC in
      0)  # terminal: success/partial/failed/blocked
        "$SCRIPT_DIR/close-worker.sh" --worker-dir "$WORKER_DIR" --quiet
        mark_done "$WORKER_DIR" "$OUT"
        ;;
      3)  # needs_help — orchestrator must read state.json + screen.last.txt and answer
        REASON=$(jq -r .reason <<<"$OUT")
        ANSWER=$(decide_answer "$WORKER_DIR" "$REASON")   # this is YOUR judgement
        "$SCRIPT_DIR/send-to-worker.sh" --worker-dir "$WORKER_DIR" \
          --text "$ANSWER" --reason "answer __ORCH_NEED_HELP__: $REASON"
        ;;
      2)  # timeout — inspect, then either nudge or close as failed
        ;;
    esac
  done
  ALL_DONE=$(check_remaining "$RUN_DIR")
done
```

**Reading the screen yourself.** When `state.json` says something interesting is happening but you need full context to decide, read the surface directly — but use a bounded number of lines:

```bash
cmux read-screen --surface "$(jq -r .surface_ref "$WORKER_DIR/meta.json")" --lines 60
# or the watcher's cached snapshot, which is cheaper:
cat "$WORKER_DIR/screen.last.txt"
```

Never tail-loop `read-screen` — that's what the watcher is for. Read it on demand, decide, act.

**Interventions you'll typically send.** All go through `send-to-worker.sh`, which auto-appends Enter and logs to `interventions.jsonl`:

| Situation | Command |
|---|---|
| Answer an `__ORCH_NEED_HELP__` | `send-to-worker.sh --worker-dir D --text "..." --reason "answer help: <reason>"` |
| Nudge a stalled agent | `send-to-worker.sh --worker-dir D --text "continue" --reason "idle 90s"` |
| Cancel current multi-line input | `send-to-worker.sh --worker-dir D --key escape` |
| Confirm a Y/N prompt | `send-to-worker.sh --worker-dir D --text "y"` |
| Reroute work with a fresh prompt file | `send-to-worker.sh --worker-dir D --prompt-file prompts/w1-followup.md` |

**Where Feed events fit in.** Permission/plan prompts from claude/codex/gemini already surface via `cmux events --category feed` once `cmux hooks setup` ran. Don't try to detect them through screen scraping — subscribe to the event stream for those and use screen-watch only for the rest (questions, idleness, ad-hoc errors, the `__ORCH_NEED_HELP__` channel).

## Shutdown protocol

Close every pane after collection — the default policy is **auto-close all**, success or failure. `close-worker.sh` reads `meta.json` and sends the agent-specific quit:

| Agent | Quit sent before `close-surface` |
|---|---|
| claude / codex | `escape`, then `/exit\n`, then Ctrl+C × 2, then Ctrl+D |
| gemini / qwen | `escape`, then `/quit\n`, then Ctrl+C × 2, then Ctrl+D |
| opencode | Ctrl+C × 2, then Ctrl+D |
| shell / headless | Ctrl+C × 2, then Ctrl+D |

Override per-worker only when keeping a failed pane open helps the user diagnose: `close-worker.sh --no-close --worker-dir ...`. Document that choice in `final-report.md`.

## Pitfall — always submit with an explicit `send-key enter`

`cmux send` does NOT auto-press Enter. A bare `cmux send --surface $S "claude 'task'"` types the command into the shell and stops there — the worker never starts and `wait-worker.sh` times out with no diagnostic.

**Rule:** every `cmux send` of a command line is followed by a separate `cmux send-key --surface $S enter`. Do not rely on a trailing `\n` inside the sent string — on at least one cmux build the escape is delivered as the literal characters `\` and `n`, not as Enter, and the agent never starts.

```bash
cmux send     --surface "$S" "claude '<prompt>'"
cmux send-key --surface "$S" enter
```

Inside this skill's scripts:

- `spawn-worker.sh` builds the launch line with `printf '...'` (no trailing newline) and always issues `cmux send-key --surface $S enter` immediately after `cmux send`. The opencode prompt phase follows the same pattern.
- `close-worker.sh` ends `/exit` and `/quit` with `\n` (it has been verified working there in practice) and uses `send-key ctrl+c / ctrl+d / enter` everywhere else.

When writing one-off cmux commands by hand: after every `cmux send` of a command, type a `cmux send-key --surface "$S" enter`. If you skip it, the agent is sitting on an unsubmitted line and you will think it hung.

## Pitfall — start the worker in the right cwd

A fresh `cmux new-split` opens a shell in the **orchestrator's current directory**, not in the worker's `--cwd`. If you just send `claude '...'`, the agent treats the orchestrator's CWD as its workspace.

`spawn-worker.sh` prefixes every interactive launch line with `cd "$WORKDIR" && ` for exactly this reason. When you write a launch line by hand, do the same:

```bash
cmux send     --surface "$S" "cd /abs/path/to/repo && claude '<prompt>'"
cmux send-key --surface "$S" enter
```

The headless path doesn't need this prefix — `runner.sh` does its own `cd "$WORKDIR"` internally.

## Permission flags for autonomous runs

Every agent ships with an interactive permission prompt by default. For an unattended `/cmux-orchestrate` run, set these env vars **before** calling `spawn-worker.sh` so they get spliced into the launch line:

| Agent | Recommended env | What it does |
|---|---|---|
| claude | `ORCH_CLAUDE_FLAGS="--permission-mode acceptEdits"` | auto-accept tool calls; plan mode off. Add `--dangerously-skip-permissions` only inside an isolated workspace. |
| codex | `ORCH_CODEX_FLAGS="-c approval_policy=never -c sandbox_mode=workspace-write"` | no approval gating; writes confined to cwd. `--dangerously-bypass-approvals-and-sandbox` is the YOLO alternative — sandboxed contexts only. |
| gemini | `ORCH_GEMINI_FLAGS="--approval-mode yolo"` (or `auto_edit`) | auto-approve tools / edits. Optionally `--skip-trust`. |
| qwen | `ORCH_QWEN_FLAGS="--yolo"` (or `--approval-mode auto-edit`) | auto-approve tools. |
| opencode | configure auto-approval in the agent profile (`opencode agent`); no env-var equivalent. | |

Document the flag set in `final-report.md` so future readers know how permissive the run was. Without these flags, `wait-worker.sh` typically reports "needs_help" or times out as the agent silently waits for a Y/N you can't see from the orchestrator.

## Debugging a past run

`scripts/debug-session.sh --run-dir <dir>` reconstructs a chronological
timeline of any run from per-worker artifacts. It merges
`interventions.jsonl`, `watcher.log`, `auto-answers.state`, and `state.json`
into one stream so you can see exactly when each worker stalled, escalated,
was auto-answered, was nudged by the orchestrator, or closed.

```bash
# Most recent run, markdown for humans
.claude/skills/cmux-orchestrate/scripts/debug-session.sh

# Specific run, one worker, text format with last 40 screen lines included
.claude/skills/cmux-orchestrate/scripts/debug-session.sh \
  --run-dir .cmux-orchestrator/runs/<stamp>-<slug> \
  --worker w2-engine --format text --screen-tail 40

# JSONL for piping into jq / your own analyzer
.claude/skills/cmux-orchestrate/scripts/debug-session.sh \
  --run-dir .cmux-orchestrator/runs/<stamp>-<slug> --format jsonl
```

Use this whenever a worker hung, the wrong sentinel was emitted, an
auto-answer rule misfired, or a `final-report.md` needs reconstructing.

## Monitoring

Files first, then cmux telemetry:

```bash
find "$RUN_DIR/workers" -name result.json -maxdepth 3 -print
cmux surface-health --json || true
cmux events --category feed --category agent --no-heartbeat --limit 20 || true
cmux read-screen --surface "$A1" --lines 40    # diagnosis only
```

Update the cmux UI for human visibility:

```bash
cmux set-status orchestrator "planning" --icon bolt.fill || true
cmux set-progress 0.25 --label "research workers running" || true
cmux log "spawned worker w1 claude implementer" --source orchestrator || true
```

## Recommended script usage

This skill includes helper scripts:

- `scripts/start-top-level.sh` — launch the top-level Claude Code orchestrator workspace.
- `scripts/spawn-worker.sh` — create a worker directory and launch it in a cmux split. Default `--launch interactive`; pass `--launch headless` for one-shot runs. Default `--mode split`; pass `--mode workspace` for separate `cwd` (forces headless). Auto-starts the watcher for interactive splits (`--no-watch` to opt out).
- `scripts/watch-worker.sh` — background screen watcher. Writes `screen.last.txt` + `state.json` every few seconds; detects `__ORCH_DONE__`, `__ORCH_NEED_HELP__`, and idle stretches. Started automatically by `spawn-worker.sh`.
- `scripts/wait-worker.sh` — block until the worker writes `result.json`, the surface emits `__ORCH_DONE__`, the watcher reports `needs_help`, OR result.json exists + the pane has been idle ≥ `--idle-terminal` (default 30s) and the sentinel never appeared (`source:"idle_with_result"`). Returns `{worker_id, agent, status, source, result_path, surface_ref}`; exits 3 with `source:"needs_help"` when intervention is required.
- `scripts/send-to-worker.sh` — orchestrator-side input injection. Reads `surface_ref` from `meta.json`, auto-appends Enter, logs every call to `$WORKER_DIR/interventions.jsonl`. Modes: `--text`, `--prompt-file`, `--key`.
- `scripts/close-worker.sh` — agent-aware graceful shutdown + `cmux close-surface`. Kills the watcher first. Use `--no-close` to retain a pane for inspection.
- `scripts/collect-results.sh` — summarize worker `result.json` files.
- `scripts/debug-session.sh` — post-mortem timeline: merges per-worker `meta.json`, `state.json`, `interventions.jsonl`, `watcher.log`, and `auto-answers.state` into a chronological view. Useful for diagnosing stalls, escalations, and auto-answer fires. Formats: `markdown` (default), `text`, `jsonl`. `--worker <id>` to focus on one, `--screen-tail N` to include the last N lines of the worker's screen snapshot.
- `scripts/auto-answer/<agent>.tsv` — per-agent dialog signatures consumed by `watch-worker.sh` to auto-respond to known permission/trust prompts. See [`reference/auto-answer.md`](reference/auto-answer.md).
- `scripts/validate-contract.py` — validate worker result contracts (also used internally by `wait-worker.sh` for fallback writes).
- `scripts/run-tests.sh` — local smoke tests for this skill package.

## Completion criteria

Finish only after:

1. Worker outputs are collected and validated.
2. Every worker pane has been closed via `close-worker.sh` (or explicitly kept open with a note in `final-report.md`).
3. Patches are inspected and merged intentionally.
4. Required verification commands have run.
5. `git diff --stat` and `git status --short` are understood.
6. Final response names what changed, what passed, what remains risky, and where artifacts/logs are stored.
