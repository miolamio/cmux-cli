# cmux-orchestrate skill

A Claude Code orchestration skill for running one top-level Claude Code session as the autonomous lead over several lower-level agents in cmux.

Workers run as **live interactive TUI sessions** of Claude Code / Codex / Gemini / Qwen / OpenCode inside cmux splits. The user watches each agent reason in real time; the top-level Claude drives them via `cmux send` / `cmux read-screen` without stealing focus. When a worker finishes (signalled by `result.json` + a `__ORCH_DONE__` sentinel line), its pane is gracefully closed.

This package is intentionally a **strategy layer**. It should be installed together with your `cmux-cli` skill, which owns the cmux command plumbing: split panes, sending input, reading screens, Feed/hooks, event streams, sidebar metadata, browser surfaces, and per-agent launch quirks.

## Layering

| Layer | Skill/tool | Purpose |
|---|---|---|
| Top-level orchestration | `cmux-orchestrate` | Plan, decompose, budget, spawn workers, collect JSON results, verify, synthesize. |
| cmux control plane | `cmux-cli` | Exact cmux CLI usage and terminal automation. |
| Worker agents | `claude`, `codex`, `gemini`, `opencode`, `qwen`, `shell` | Execute bounded subtasks and write artifacts. |

## Install

Both skills live inside this repo under `.claude/skills/`. Clone once, then symlink each
into wherever your harness loads skills from. Symlinking (rather than copying) means a
`git pull` updates the installed skills in place.

```bash
git clone git@github.com:miolamio/cmux-cli.git
cd cmux-cli
```

### cmux-cli first (required — it owns the cmux command plumbing)

```bash
mkdir -p ~/.claude/skills
ln -s "$(pwd)/.claude/skills/cmux-cli" ~/.claude/skills/cmux-cli
```

### cmux-orchestrate

```bash
ln -s "$(pwd)/.claude/skills/cmux-orchestrate" ~/.claude/skills/cmux-orchestrate
```

For a **project-local** install instead, symlink into a repo's own `.claude/skills/`
(create it first). The orchestrator resolves `cmux-cli` project-local first, then global:

```bash
mkdir -p /path/to/your/repo/.claude/skills
ln -s "$(pwd)/.claude/skills/cmux-cli"         /path/to/your/repo/.claude/skills/cmux-cli
ln -s "$(pwd)/.claude/skills/cmux-orchestrate" /path/to/your/repo/.claude/skills/cmux-orchestrate
```

Verify:

```bash
test -f ~/.claude/skills/cmux-cli/SKILL.md || test -f .claude/skills/cmux-cli/SKILL.md
cmux ping
cmux identify --json
```

Restart Claude Code only if the top-level `.claude/skills` directory did not exist before the session. Existing skill directories are normally watched for changes.

## Use manually

Start cmux and Claude Code in the repo:

```bash
cmux .
claude
```

Then invoke:

```text
/cmux-orchestrate implement <your high-level task>
```

The orchestration skill will use `cmux-cli` as the command reference and will launch workers as cmux splits by default.

Ready-to-adapt task prompts live in [`examples/`](examples/).

## Launch top-level orchestrator directly

```bash
.claude/skills/cmux-orchestrate/scripts/start-top-level.sh \
  "Implement the feature, run tests, and prepare a concise final report"
```

This creates a cmux workspace and starts Claude Code with `/cmux-orchestrate ...` as the initial prompt.

## Spawn → wait → close a worker manually

```bash
RUN_DIR=.cmux-orchestrator/runs/demo
mkdir -p "$RUN_DIR"

WORKER_DIR=$(.claude/skills/cmux-orchestrate/scripts/spawn-worker.sh \
  --run-dir "$RUN_DIR" \
  --agent claude \
  --id w1-impl \
  --role implementer \
  --cwd "$PWD" \
  --prompt prompts/w1.md)

# Block until result.json appears or __ORCH_DONE__ shows on the surface
.claude/skills/cmux-orchestrate/scripts/wait-worker.sh \
  --worker-dir "$WORKER_DIR" --timeout 900 --poll 2

# Graceful per-agent quit + cmux close-surface
.claude/skills/cmux-orchestrate/scripts/close-worker.sh \
  --worker-dir "$WORKER_DIR"
```

Defaults: `--launch interactive` (a live `claude "$(cat .../effective-prompt.md)"` TUI in a `--mode split` pane). Use `--launch headless` for shell verifiers, CI determinism, or multi-line OpenCode prompts (OpenCode's TUI handles those poorly). Use `--mode workspace` only for separate project roots or VM/SSH isolation — workspace mode forces headless because `cmux new-workspace --command` only accepts one shell command.

## Inspect a past run

```bash
# Most recent run, markdown, all workers
.claude/skills/cmux-orchestrate/scripts/debug-session.sh

# One worker, plain text, last 40 screen lines included
.claude/skills/cmux-orchestrate/scripts/debug-session.sh \
  --run-dir .cmux-orchestrator/runs/<stamp>-<slug> \
  --worker w2-engine --format text --screen-tail 40
```

The script merges per-worker `interventions.jsonl`, `watcher.log`, auto-answer fires, and final `state.json`/`result.json` into one chronological view. Use it for post-mortems, to find out why a worker stalled, or to verify that an auto-answer rule fired as expected.

## Auto-answering permission dialogs

The watcher (`watch-worker.sh`) auto-responds to known per-agent dialogs (Claude "Yes, and don't ask again", Gemini trust-folder, etc.) via TSV profiles under `scripts/auto-answer/`. Each fire is logged to `interventions.jsonl` with `sender:"watcher"`. See [`reference/auto-answer.md`](reference/auto-answer.md) for the profile format, the bundled defaults, and how to add new rules.

## Run package tests

```bash
.claude/skills/cmux-orchestrate/scripts/run-tests.sh
```

These tests do not require cmux or external AI CLIs. They verify script syntax, worker runner generation, result-contract validation, split/workspace launch templates, and result collection.

## Core idea

The upper Claude Code session keeps the global plan and context. Lower agents receive bounded, disposable subtasks with strict JSON result contracts. They run as live TUI sessions so the human can see what each agent is doing, but the orchestrator never reads more than `result.json` and the completion sentinel — context stays bounded.

Lifecycle per worker: `spawn-worker.sh` → `wait-worker.sh` → `close-worker.sh`. Auto-close is the default policy for both success and failure; override with `--no-close` on `close-worker.sh` when keeping a pane open helps a human diagnose.
