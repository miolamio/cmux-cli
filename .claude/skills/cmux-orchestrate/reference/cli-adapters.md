# CLI adapter reference

> **Always submit the line with `send-key enter`.** Every launch in this file is `cmux send "<text>"` followed by `cmux send-key --surface "$S" enter`. Do not rely on a trailing `\n` inside the sent string — on at least one cmux build the escape sequence is delivered as the literal characters `\` and `n` and the agent never starts. The `send-key enter` form is the only one verified across the cmux builds we've tested.
>
> **Always `cd` into the worker's cwd before launching.** `cmux new-split` opens a shell in the **orchestrator's** current directory, not the worker's. The launch line must start with `cd "<WORKDIR>" && ` (the `spawn-worker.sh` helper does this automatically).

Two launch modes are supported per worker:

- **interactive** (default) — a live TUI session of the agent (claude/codex/gemini/qwen/opencode) runs inside the cmux split, visible in real time. The orchestrator detects completion via `result.json` + the `__ORCH_DONE__` sentinel, then calls `close-worker.sh` to retire the pane.
- **headless** — a one-shot CLI run via `runner.sh`. Output is JSON / log files only. Useful for shell workers, CI, and the cases below.

For exact per-CLI quirks (Feed hooks, YOLO flags, resume, multi-line prompt rules) defer to the installed `cmux-cli` skill, especially `references/agents.md`.

## When to pick interactive vs headless

| Pick | Why |
|---|---|
| **interactive** (default) | You want to see the agent reason. The user is watching the cmux window. You want sidebar telemetry from Feed hooks. The prompt is large or multi-step. |
| **headless** | The worker is a shell verifier (`shell`). You need strict CI-style determinism. You need structured `events.jsonl` output. The host has no display. |

## Interactive launch — sent via `cmux send` to a shell-owning split

`spawn-worker.sh` builds an agent-specific line and sends it to the new split. Each line uses `$(cat <effective-prompt.md>)` so the prompt content is read inside the split's shell — this avoids `cmux send`'s `\n=Enter` problem with multi-line text.

All examples assume `WORKDIR` is the worker's `--cwd`.

### Claude Code

```bash
cmux send     --surface "$S" "cd $WORKDIR && claude \"\$(cat $WORKER_DIR/effective-prompt.md)\""
cmux send-key --surface "$S" enter
```

Extra flags: set `ORCH_CLAUDE_FLAGS="--permission-mode acceptEdits"` (or `--dangerously-skip-permissions` for fully sandboxed runs) before calling `spawn-worker.sh` so the run doesn't stall on the default plan-mode + per-edit prompts.

### Codex

```bash
cmux send     --surface "$S" "cd $WORKDIR && codex \"\$(cat $WORKER_DIR/effective-prompt.md)\""
cmux send-key --surface "$S" enter
```

Codex stays interactive when given a positional prompt. Override sandbox/model with `ORCH_CODEX_FLAGS="-c sandbox_mode=workspace-write -c approval_policy=never"`.

### Gemini CLI

```bash
cmux send     --surface "$S" "cd $WORKDIR && gemini \"\$(cat $WORKER_DIR/effective-prompt.md)\""
cmux send-key --surface "$S" enter
```

Gemini's default with a positional prompt is interactive. Use `ORCH_GEMINI_FLAGS="--approval-mode yolo --skip-trust"` for sandboxed runs.

### Qwen Code

```bash
cmux send     --surface "$S" "cd $WORKDIR && qwen --prompt-interactive \"\$(cat $WORKER_DIR/effective-prompt.md)\""
cmux send-key --surface "$S" enter
```

Qwen with a plain positional prompt is one-shot; `--prompt-interactive` runs the prompt then keeps the TUI open. Add `ORCH_QWEN_FLAGS="--yolo"` only inside throwaway repos.

### OpenCode

OpenCode TUI has no positional initial-prompt; `spawn-worker.sh` runs `cd $WORKDIR && opencode`, sleeps `ORCH_OPENCODE_TUI_DELAY` seconds (default 3), then sends the prompt and an explicit Enter into the live TUI.

```bash
cmux send     --surface "$S" "cd $WORKDIR && opencode"
cmux send-key --surface "$S" enter
sleep 3
cmux send     --surface "$S" "$(cat "$WORKER_DIR/effective-prompt.md")"
cmux send-key --surface "$S" enter
```

OpenCode interactive is **fragile for multi-line prompts** — every raw newline inside the prompt is Enter in the TUI, so the message is sent piecewise. Prefer `--launch headless` for OpenCode workers with multi-line prompts, or keep the prompt single-line.

### Shell (no TUI)

```bash
cmux send     --surface "$S" "cd $WORKDIR && bash -lc \"\$(cat $WORKER_DIR/prompt.md)\""
cmux send-key --surface "$S" enter
```

Shell workers always run "visibly" — there is no TUI to enter and no `__ORCH_DONE__` sentinel emitted automatically (the contract still asks the script to print it as the last line).

## Graceful shutdown — what `close-worker.sh` sends

| Agent | Quit sequence (best-effort) |
|---|---|
| claude | `send-key escape` → `send /exit\n` → Ctrl+C × 2 → Ctrl+D → `close-surface` |
| codex | `send-key escape` → `send /exit\n` → Ctrl+C × 2 → Ctrl+D → `close-surface` |
| gemini | `send-key escape` → `send /quit\n` → Ctrl+C × 2 → Ctrl+D → `close-surface` |
| qwen | `send-key escape` → `send /quit\n` → Ctrl+C × 2 → Ctrl+D → `close-surface` |
| opencode | Ctrl+C → Ctrl+C × 2 → Ctrl+D → `close-surface` |
| shell | Ctrl+C × 2 → Ctrl+D → `close-surface` |

Override with `--no-close` to keep the pane open for inspection (e.g. for `failed` workers if you choose a non-default close policy).

## Headless launch — generated `runner.sh`

The runner is always written to `$WORKER_DIR/runner.sh` so a worker can be re-run manually after a failed interactive session. In headless mode the runner is what the split executes.

### Claude Code

```bash
claude --bare -p "$PROMPT" \
  --output-format json \
  --max-turns "${ORCH_MAX_TURNS:-8}" \
  --no-session-persistence
```

### Codex

```bash
codex exec \
  --sandbox "${ORCH_CODEX_SANDBOX:-workspace-write}" \
  --json \
  --output-last-message "$WORKER_DIR/final.md" \
  "$PROMPT"
```

### Gemini CLI

```bash
gemini -p "$PROMPT" --output-format json
```

### Qwen Code

```bash
qwen "$PROMPT"
# or
qwen --approval-mode "$ORCH_QWEN_APPROVAL" "$PROMPT"
```

### OpenCode

```bash
opencode run --format json --dir "$WORKDIR" "$PROMPT"
# or
opencode run --format json --dir "$WORKDIR" --model "$ORCH_OPENCODE_MODEL" "$PROMPT"
```

### Shell verifier

```bash
bash -lc "$SHELL_PROMPT"
# common patterns
bash -lc 'npm test -- --runInBand'
bash -lc 'pytest -q'
bash -lc 'git diff --check'
bash -lc 'git status --short'
```

Headless runners write `result.json` themselves (via `validate-contract.py --create-missing` as fallback) and echo `__ORCH_DONE__ <worker_id> <status>` as the final line so `wait-worker.sh` and the parent see the same sentinel as interactive workers.
