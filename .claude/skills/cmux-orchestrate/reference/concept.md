# Concept: Claude Code as cmux orchestration lead

## Goal

A single top-level Claude Code session receives a high-level objective, launches lower-level agents through cmux as **live interactive TUI sessions** in side-by-side splits, and autonomously coordinates planning, implementation, review, verification, and pane cleanup.

The top-level agent is the only stateful coordinator. Lower agents are disposable workers. They receive small, bounded prompts and write structured artifacts. The user sees each worker's reasoning in real time inside its split; the orchestrator does not need to focus a pane to read from it.

## Relationship to cmux-cli

`cmux-orchestrate` is not a replacement for `cmux-cli`.

- `cmux-cli` is the command plumbing skill: exact cmux commands, split layouts, Feed hooks, event stream, browser automation, sidebar state, and per-agent launch notes.
- `cmux-orchestrate` is the orchestration skill: task decomposition, worker prompt contracts, completion detection, result collection, verification, patch synthesis, graceful shutdown, and final reporting.

When both skills are installed, the top-level Claude uses this skill for the workflow and uses `cmux-cli` whenever it needs concrete cmux command details.

## Why cmux

cmux provides a terminal control plane: create workspaces, panes, and surfaces; send keys/text without stealing focus; read terminal screens; set sidebar statuses; create notifications; watch events; and automate browser panes. This makes it suitable for supervising multiple independent interactive agent terminals from one top-level Claude Code session — the agents stay visible to the human while the orchestrator drives them programmatically.

## Control topology

```text
User / initial prompt
        |
        v
Top-level Claude Code in cmux controller pane
        |
        +-- split surface: live Claude Code TUI worker
        +-- split surface: live Codex TUI worker
        +-- split surface: live Gemini CLI TUI worker
        +-- split surface: live OpenCode TUI worker
        +-- split surface: live Qwen Code TUI worker
        +-- split surface: shell verifier (headless)
```

The lower agents do not coordinate with each other directly. They write results to disk and print a completion sentinel. The top-level Claude reads `result.json`, scans the sentinel via `cmux read-screen`, and synthesizes compact outputs.

## Split-first rule

Use cmux splits inside one workspace by default. This keeps one sidebar entry, visible panes, shared project root, and easy monitoring. Use a new workspace only when a worker needs a different `--cwd`, separate repository, SSH/VM context, or intentionally isolated environment. **Interactive launch requires `--mode split`** — `cmux new-workspace --command` only accepts one shell command and is therefore headless-only.

## Run directory

Each orchestration creates:

```text
.cmux-orchestrator/runs/<run-id>/
├── manifest.json
├── plan.md
├── prompts/
│   └── <worker-id>.md
├── workers/
│   └── <worker-id>/
│       ├── contract.md
│       ├── prompt.md
│       ├── effective-prompt.md   # contract + prompt, what the TUI agent sees
│       ├── runner.sh             # headless fallback / re-run handle
│       ├── meta.json             # surface_ref, launch, agent, sentinel
│       ├── result.json           # worker contract output
│       ├── status.json           # lifecycle status (headless only)
│       ├── result.raw.json       # CLI raw output (headless only)
│       ├── events.jsonl          # CLI events (headless codex/opencode)
│       ├── stdout.log
│       └── stderr.log
├── patches/
├── verification/
└── final-report.md
```

## Worker lifecycle (interactive, default)

1. Top-level Claude composes a bounded prompt and calls `spawn-worker.sh`.
2. The script writes `prompt.md`, `contract.md`, `effective-prompt.md`, `runner.sh`, and `meta.json`, then creates a cmux split.
3. Into that split it `cmux send`s the agent's interactive launch line, e.g. `claude "$(cat .../effective-prompt.md)"`. The TUI starts and processes the prompt — the user watches the live session.
4. The orchestrator runs `wait-worker.sh --worker-dir ...` which polls both `result.json` (primary) and the on-screen `__ORCH_DONE__ <worker_id> <status>` sentinel (fallback).
5. Once either signal fires, the orchestrator runs `close-worker.sh --worker-dir ...` to send the agent's graceful-quit sequence and then `cmux close-surface` to retire the pane. Sidebar status badge flips to `closed`/`done`.
6. The orchestrator reads only `result.json` to synthesize. Screen scrollback is consulted only for diagnosis.
7. Follow-up workers reuse the same protocol.

## Worker lifecycle (headless, opt-in)

1. `spawn-worker.sh --launch headless` generates the same `prompt.md` / `runner.sh` package and `cmux send`s `bash $WORKER_DIR/runner.sh` to the split.
2. `runner.sh` runs the agent in one-shot mode, records `status.json`, validates `result.json` (creating a fallback if the agent did not), then prints `__ORCH_DONE__ <worker_id> <status>`.
3. The orchestrator polls and closes exactly as above. Headless mode is preferred for shell verifiers, CI-style runs, and OpenCode workers whose prompt is multi-line (OpenCode TUI handles multi-line prompts poorly).

## Autonomy policy

The orchestrator should not stop for ordinary ambiguity. It should make explicit assumptions and continue. It should stop only when:

- required CLI/auth is unavailable and no fallback exists;
- the operation would require unsafe permissions outside an isolated workspace;
- the task objective is underspecified in a way that could cause destructive changes;
- deterministic verification proves the solution is invalid and no remaining safe path is available.

## Token economy

Lower-level token cost is controlled through:

- bounded, single-purpose prompts (`<= ~1000 words`);
- explicit `result.json` schema and `__ORCH_DONE__` sentinel that limits trailing commentary;
- no conversation transcript forwarding;
- worktree isolation instead of long explanatory context;
- result files instead of terminal scraping (read `result.json`, not scrollback);
- deterministic shell checks before asking an LLM;
- reviewers see only diffs, not the whole repo;
- per-worker max-turns / max-minutes budgets enforced in the prompt.

Interactive mode is not more expensive per token than headless: the prompt and context are identical. The difference is that the human sees the agent reason, and the orchestrator gains telemetry from the cmux event stream + Feed hooks during the run.
