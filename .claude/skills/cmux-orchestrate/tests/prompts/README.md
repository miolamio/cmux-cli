# Test prompts for `/cmux-orchestrate`

Five end-to-end test cases for the orchestration skill. Each spec is a small two-player browser game with **two play modes**: human-vs-human (same keyboard) and human-vs-AI. The shape mirrors `games/snake/` — pure ES-module engine, separate DOM/canvas UI, `node --test` suite, single `index.html`.

The prompts are written to exercise the orchestrator's natural decomposition: at least one explorer pass, parallel implementer + AI-opponent workers, a reviewer, and a shell verifier running the test suite.

## How to run one

From inside cmux, with Claude Code as the top-level session:

```text
/cmux-orchestrate <paste the "Invocation" block of one of the files below>
```

Or non-interactively from the controller pane:

```bash
.claude/skills/cmux-orchestrate/scripts/start-top-level.sh \
  "$(cat .claude/skills/cmux-orchestrate/tests/prompts/01-tic-tac-toe.md | awk '/^## Invocation/,/^## /{if($0 !~ /^## /) print}')"
```

## Contents

| # | File | What it stresses |
|---|---|---|
| 01 | [tic-tac-toe.md](01-tic-tac-toe.md) | Minimax-style perfect AI, smallest possible engine. |
| 02 | [connect-four.md](02-connect-four.md) | Gravity rules, win-detection in 4 directions, alpha-beta-ish AI with depth limit. |
| 03 | [pong.md](03-pong.md) | Game loop + canvas physics; AI tracks ball with reaction delay. |
| 04 | [battleship.md](04-battleship.md) | Hidden state per player, turn-based UI flow, probabilistic AI hunter. |
| 05 | [rock-paper-scissors.md](05-rock-paper-scissors.md) | Best-of-N round structure; AI that learns from history (Markov-1). |

## Acceptance pattern (common to all five)

Every prompt expects the run to end with:

1. A new directory under `games/<slug>/` containing `index.html`, `src/`, `test/`, `package.json` with `"test": "node --test"`.
2. `node --test` passing inside that directory.
3. `final-report.md` in the run dir listing changed files, AI strategy in 2–3 lines, and any known limitations.
4. Every worker pane closed by `close-worker.sh`.

## Expected worker topology

Most of these decompose into ~4–6 workers. A reasonable default:

- **explorer** (gemini or qwen, read-only): map `games/snake/` style conventions, propose file layout.
- **engine implementer** (claude): pure ES-module state machine + winner/legal-move helpers.
- **AI implementer** (codex): opponent module that consumes the engine API.
- **UI implementer** (claude or codex): canvas/DOM renderer + input + mode toggle.
- **tests + verifier** (shell): runs `node --test`, captures failing tails for the orchestrator.
- **reviewer** (gemini, read-only): final diff sanity check.

Workers should run in parallel where they touch disjoint files (engine vs AI vs UI vs tests), and serially where they don't (UI depends on engine + AI).
