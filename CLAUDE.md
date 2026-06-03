# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

This repo is **a skills package**, not an application. It ships two Agent Skills that work together to orchestrate parallel AI coding agents through the cmux macOS terminal (https://cmux.app):

| Skill | Path | Role |
|---|---|---|
| `cmux-cli` | `.claude/skills/cmux-cli/` | **Control plane.** Dual-host (Claude Code + Codex) skill exposing the full `cmux` CLI surface: splits, send/read-screen, Feed/hooks, event stream, browser, sidebar, team wrappers. |
| `cmux-orchestrate` | `.claude/skills/cmux-orchestrate/` | **Strategy layer.** One top-level Claude Code session decomposes a high-level task, spawns bounded worker agents in cmux splits, collects JSON results, verifies, synthesizes. Depends on `cmux-cli` for plumbing — never duplicates it. |

The `games/` directory holds small self-contained browser games (`2048`, `fifteen-puzzle`, `snake`, `tic-tac-toe`) used as demo targets for orchestration runs; they are not part of either skill's source. Each is pure ESM (engine separate from DOM/canvas UI) with a `node --test` suite, so they double as fast, dependency-free fixtures.

`.cmux-orchestrator/runs/<timestamp>-<slug>/` is the runtime artifact directory the orchestrator creates per run (worker dirs, prompts, `result.json`, manifest). `.dev/` is the local scratch workspace and is gitignored.

## Skill layering — read this before editing either skill

Both skills are loaded together. The division of responsibility is strict and the README and SKILL.md files call it out explicitly:

- **`cmux-orchestrate` is the brain.** It plans, budgets, spawns, supervises, verifies, synthesizes. It must not contain cmux command details — it references `cmux-cli` for them.
- **`cmux-cli` is the plumbing.** It documents every `cmux …` command and per-agent CLI quirk. It must not contain orchestration policy.

When adding content, decide which side it belongs to and put it only there. Duplication is the main thing to avoid.

The orchestrator looks for `cmux-cli` at (in order): `.claude/skills/cmux-cli/SKILL.md` (project-local), then `~/.claude/skills/cmux-cli/SKILL.md` (global). Keep both paths working.

## How the orchestrator runs workers

Default worker launch mode is `split` (same workspace, new pane). Use `--mode workspace` only when the worker needs a different project root or VM/SSH context. Worker prompts must include `ROLE / TASK / WORKDIR / OUTPUT / BUDGET / CONSTRAINTS / SCHEMA` and the worker must write a `result.json` matching the schema in `cmux-orchestrate/SKILL.md`. The top-level session reads `result.json` first and only tails screen output via `cmux read-screen` for diagnosis. See `cmux-orchestrate/reference/agent-contract.md` for the expanded contract.

## Commands

### Verify everything is green (before committing)

```bash
scripts/verify.sh
```

Runs the orchestrator package tests **and** every demo game suite in one shot. Neither stage needs cmux or any AI CLI. Use `--quiet` to print only the summary and failures.

### Run the orchestrator skill's package tests

```bash
.claude/skills/cmux-orchestrate/scripts/run-tests.sh
```

Smoke tests for script syntax, worker runner generation, result-contract validation, split/workspace launch templates, and `collect-results.sh`. These tests do **not** require cmux or any AI CLI to be installed.

### Validate a worker `result.json` against the schema

```bash
python3 .claude/skills/cmux-orchestrate/scripts/validate-contract.py <path/to/result.json>
```

### Helper scripts (used by the orchestrator)

- `.claude/skills/cmux-orchestrate/scripts/start-top-level.sh "<task>"` — launches a cmux workspace and starts Claude Code with `/cmux-orchestrate …` as the initial prompt.
- `.claude/skills/cmux-orchestrate/scripts/spawn-worker.sh --run-dir <dir> --agent <claude|codex|gemini|opencode|qwen> --id <wid> --role <role> --cwd <path> --prompt <file>` — creates the worker dir, prompt, contract, runner, split/workspace, and metadata. Prefer this over hand-writing `cmux new-split` + `cmux send` calls.
- `.claude/skills/cmux-orchestrate/scripts/collect-results.sh <run_dir>` — summarizes worker `result.json` files.

### Demos (games/2048, games/fifteen-puzzle, games/snake, games/tic-tac-toe)

```bash
cd games/<name> && npm test                      # Node built-in test runner
cd games/<name> && python3 -m http.server 8000   # serve over HTTP (ES modules require http://, not file://)
```

Each game keeps the same shape: pure-ESM engine in `src/game.js` (no DOM), UI/canvas in `src/ui.js`, tests in `test/game.test.js`. `games/tic-tac-toe` additionally has an AI opponent in `src/ai.js` with `test/ai.test.js`. Run all four at once via `scripts/verify.sh`.

## Verifying cmux is reachable

Before touching anything that runs `cmux`, sanity-check the socket:

```bash
cmux ping                # → PONG
cmux identify --json     # caller's own surface_ref + socket_path
cmux version
```

If `ping` fails, the user's cmux.app needs Settings → Automation → Socket Control set to **Open Access** or **Automation + password** (with `CMUX_SOCKET_PASSWORD` exported). Don't try to fix this from code — it's a GUI setting on the user's machine.

## Editing conventions specific to this repo

- **SKILL.md frontmatter matters.** `name`, `description`, and `allowed-tools` drive when and how a host invokes the skill. The `cmux-cli` description is deliberately trigger-rich (both English and Russian intents) so the skill activates on any `cmux`-flavored request. Don't shorten it casually.
- `cmux-orchestrate/SKILL.md` has `disable-model-invocation: true` — it is only invoked explicitly via `/cmux-orchestrate <task>`, not auto-triggered. Keep it that way unless explicitly asked.
- The `cmux-cli` skill is **dual-host**: the same `SKILL.md` is symlinked into both `~/.claude/skills/cmux-cli` and `~/.codex/skills/cmux-cli`. Don't add Claude-only or Codex-only assumptions.
- Reference docs (`references/*.md` for cmux-cli, `reference/*.md` for cmux-orchestrate) are loaded on demand by the parent agent. Keep `SKILL.md` itself oriented around quick-start + golden paths, and push exhaustive catalogs into references.
- Use `cmux new-split`, `cmux new-surface`, `cmux new-workspace` — not `cmux pane create` or `cmux split` (no such commands; this is a recurring pitfall called out in `cmux-cli/SKILL.md`).
- `cmux send "cmd"` does NOT auto-press Enter. Always include `\n` (or follow with `send-key enter`).
