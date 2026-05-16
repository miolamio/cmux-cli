# cmux-cli skill

An Agent Skill for **Claude Code** and **Codex** that turns one terminal session into a controller for parallel AI coding agents — **Claude Code, Codex, OpenCode, Qwen Code, Gemini CLI** — orchestrated through [cmux](https://cmux.app), the native macOS AI-agent terminal built on Ghostty.

The skill provides the CLI plumbing only. The orchestration logic stays with the parent agent.

## What it gives the agent

- Spawn fresh sessions of Claude Code / Codex / OpenCode / Qwen Code / Gemini CLI in split panes from one controller pane.
- Send input and read the screen of any pane without ever stealing focus.
- Route every child agent's permission requests through cmux's right-sidebar **Feed** — one approval UI for all of them.
- Subscribe to a single event stream (`cmux events`) that reports every hook, every notification, every selection change.
- Drive an in-cmux browser, update sidebar status/progress/log, send in-app or macOS notifications.
- Launch team-mode wrappers: `cmux claude-teams`, `cmux codex-teams`, `cmux omc / omx / omo`.

## Requirements

- macOS with [cmux.app](https://cmux.app) installed and running.
- `cmux` binary on `PATH` (auto-installed at `/usr/local/bin/cmux` when cmux.app first launches).
- One or more agent CLIs on `PATH`: `claude`, `codex`, `opencode`, `qwen`, `gemini`.
- cmux.app → Settings → Automation → Socket Control set to **Open Access** or **Automation + password** (with `CMUX_SOCKET_PASSWORD` exported).

Verify:

```bash
cmux ping            # → PONG
cmux version
```

## Install

Clone, then symlink the skill folder into wherever your harness loads skills from.

### For Claude Code

```bash
git clone git@github.com:miolamio/cmux-cli.git
ln -s "$(pwd)/cmux-cli/.claude/skills/cmux-cli" ~/.claude/skills/cmux-cli
```

### For Codex

```bash
ln -s "$(pwd)/cmux-cli/.claude/skills/cmux-cli" ~/.codex/skills/cmux-cli
```

The same skill directory works for both hosts — the `SKILL.md` format is dual-host compatible.

## Layout

```
.claude/skills/cmux-cli/
├── SKILL.md                  # main entrypoint, trigger-rich frontmatter, golden paths
├── GUIDE.md                  # end-to-end 5-agent orchestration walkthrough
└── references/
    ├── commands.md           # full CLI catalog: every command, every flag
    ├── agents.md             # per-CLI: claude / codex / opencode / qwen / gemini
    ├── orchestration.md      # multi-agent layout recipes, monitoring, sync
    ├── feed-events.md        # Feed approval model + events stream protocol
    ├── browser.md            # full browser API
    └── sidebar.md            # status / progress / log + notify decision matrix
```

`SKILL.md` is the file the host loads first. Everything under `references/` is loaded on demand by the parent agent when the task calls for it.

## Quick taste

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

Full walkthrough in [`GUIDE.md`](.claude/skills/cmux-cli/GUIDE.md).

## Triggers

The skill activates on requests involving cmux, cmux.app, or any `cmux ...` command — spawning agents in splits, sending input to another tab, reading a tab's screen without focusing it, installing Feed/permission hooks, streaming the event log, launching team wrappers, automating the browser, updating the sidebar, sending notifications, or any workspace/window/pane/surface manipulation. Russian and English intents are both covered in the description.

## License

MIT.

## Credits

Skill, guide, and references by **Anthony Vdovitchenko**.
