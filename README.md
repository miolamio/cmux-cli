# cmux skills

A skills package for **Claude Code** and **Codex** that turns one terminal session into a controller for parallel AI coding agents — **Claude Code, Codex, OpenCode, Qwen Code, Gemini CLI** — orchestrated through [cmux](https://cmux.app), the native macOS AI-agent terminal built on Ghostty.

It ships **two Agent Skills** that work together:

| Skill | Path | Role |
|---|---|---|
| **`cmux-cli`** | `.claude/skills/cmux-cli/` | **Control plane.** Dual-host (Claude Code + Codex) skill exposing the full `cmux` CLI surface: splits, send/read-screen, Feed/hooks, event stream, browser, sidebar, team wrappers. The plumbing only — no orchestration policy. |
| **`cmux-orchestrate`** | `.claude/skills/cmux-orchestrate/` | **Strategy layer.** One top-level Claude Code session decomposes a high-level task, spawns bounded worker agents in cmux splits, collects JSON results, verifies, and synthesizes. The brain — it leans on `cmux-cli` for every cmux command and never duplicates it. |

The layering is strict: `cmux-orchestrate` decides *what* to do; `cmux-cli` knows *how* to talk to cmux. You can install `cmux-cli` on its own (manual multi-agent driving), or both together (autonomous orchestration).

## Requirements

- macOS with [cmux.app](https://cmux.app) installed and running.
- `cmux` binary on `PATH` (auto-installed at `/usr/local/bin/cmux` when cmux.app first launches).
- One or more agent CLIs on `PATH`: `claude`, `codex`, `opencode`, `qwen`, `gemini`.
- cmux.app → Settings → Automation → Socket Control set to **Open Access** or **Automation + password** (with `CMUX_SOCKET_PASSWORD` exported).
- `python3` and `node` (for the orchestrator's contract validator and the demo test suites).

Verify cmux is reachable:

```bash
cmux ping            # → PONG
cmux version
```

## Install

Clone once, then symlink each skill into wherever your harness loads skills from. `cmux-cli` is **dual-host** — the same directory works for both Claude Code (`~/.claude/skills`) and Codex (`~/.codex/skills`). `cmux-orchestrate` is a **Claude Code** skill driven by the `/cmux-orchestrate` slash command, so it installs under `~/.claude/skills` only.

```bash
git clone git@github.com:miolamio/cmux-cli.git
cd cmux-cli
```

### cmux-cli (control plane)

```bash
mkdir -p ~/.claude/skills ~/.codex/skills
# Claude Code
ln -s "$(pwd)/.claude/skills/cmux-cli" ~/.claude/skills/cmux-cli
# Codex
ln -s "$(pwd)/.claude/skills/cmux-cli" ~/.codex/skills/cmux-cli
```

### cmux-orchestrate (strategy layer, Claude Code)

```bash
mkdir -p ~/.claude/skills
ln -s "$(pwd)/.claude/skills/cmux-orchestrate" ~/.claude/skills/cmux-orchestrate
```

For a **project-local** install instead of global, symlink into a repo's `.claude/skills/` (create it first). The orchestrator looks for `cmux-cli` project-local first, then global — so either layout works.

Full orchestrator install/usage notes: [`.claude/skills/cmux-orchestrate/README.md`](.claude/skills/cmux-orchestrate/README.md).

## Quick taste — `cmux-cli` (drive agents by hand)

From the controller pane:

```bash
cmux hooks setup                                        # one-time
A1=$(cmux new-split right                | awk '{print $2}')
A2=$(cmux new-split down --surface $A1   | awk '{print $2}')
cmux send --surface $A1 "claude 'implement auth'\n"
cmux send --surface $A2 "codex  'add integration tests for src/api'\n"
cmux events --category feed --category agent --no-heartbeat &
cmux read-screen --surface $A1 --lines 30
```

Full walkthrough: [`.claude/skills/cmux-cli/GUIDE.md`](.claude/skills/cmux-cli/GUIDE.md).

## Quick taste — `cmux-orchestrate` (autonomous lead)

Start cmux + Claude Code in your repo, then hand it a high-level task:

```bash
cmux .
claude
```

```text
/cmux-orchestrate implement <your high-level task>
```

The top-level session plans, spawns workers as live cmux splits, reads each worker's `result.json`, verifies, and synthesizes a final report — using `cmux-cli` for all the terminal plumbing.

## Repository layout

```
.
├── README.md
├── CLAUDE.md                          # guidance for agents working in this repo
├── scripts/
│   └── verify.sh                      # one-shot: orchestrate tests + all demo suites
├── .claude/skills/
│   ├── cmux-cli/                      # control-plane skill
│   │   ├── SKILL.md                   # trigger-rich entrypoint + golden paths
│   │   ├── GUIDE.md                   # 5-agent orchestration walkthrough
│   │   └── references/                # full CLI catalog, per-agent quirks, browser, sidebar…
│   └── cmux-orchestrate/              # strategy-layer skill
│       ├── SKILL.md                   # orchestration policy + result-contract schema
│       ├── scripts/                   # spawn/wait/close/collect/debug + run-tests.sh
│       ├── reference/                 # agent-contract, auto-answer, cli-adapters, concept
│       ├── examples/                  # ready-to-run task prompts
│       └── tests/                     # manual e2e test notes
└── games/                             # demo targets for orchestration runs (not skill source)
    ├── 2048/  fifteen-puzzle/  snake/  tic-tac-toe/
```

`SKILL.md` is what a host loads first for each skill; everything under `references/`/`reference/` is loaded on demand by the parent agent.

`.cmux-orchestrator/runs/<timestamp>-<slug>/` is the **runtime** artifact directory the orchestrator creates per run (worker dirs, prompts, `result.json`, manifest). It is gitignored — it is run output, not source.

## Tests

One command runs the orchestrator's package tests **and** every demo game suite — none of it requires cmux or an AI CLI:

```bash
scripts/verify.sh
```

Run a stage on its own:

```bash
# Orchestrator package tests (script syntax, runner generation, contract validation, launch templates)
.claude/skills/cmux-orchestrate/scripts/run-tests.sh

# A single demo
cd games/snake && npm test

# Validate a worker result.json against the schema
python3 .claude/skills/cmux-orchestrate/scripts/validate-contract.py path/to/result.json
```

## Demos (`games/`)

Small, self-contained browser games used as orchestration targets. Each is pure ESM (engine separated from DOM/canvas UI) with a `node --test` suite, so they double as fast, dependency-free fixtures:

| Game | Test command | Serve locally |
|---|---|---|
| `2048` | `cd games/2048 && npm test` | `python3 -m http.server 8000` |
| `fifteen-puzzle` | `cd games/fifteen-puzzle && npm test` | `python3 -m http.server 8000` |
| `snake` | `cd games/snake && npm test` | `python3 -m http.server 8000` |
| `tic-tac-toe` | `cd games/tic-tac-toe && npm test` | `python3 -m http.server 8000` |

ES modules require an `http://` origin — open `http://localhost:8000`, not `file://`.

## Triggers

`cmux-cli` activates on any request involving cmux, cmux.app, or a `cmux ...` command — spawning agents in splits, sending input to another tab, reading a tab's screen without focusing it, installing Feed/permission hooks, streaming the event log, launching team wrappers, automating the browser, updating the sidebar, sending notifications, or any workspace/window/pane/surface manipulation. Russian and English intents are both covered in its description.

`cmux-orchestrate` is invoked explicitly via `/cmux-orchestrate <task>` (it does not auto-trigger).

## License

MIT.

## Credits

Skills, guide, and references by **Anthony Vdovitchenko**.
