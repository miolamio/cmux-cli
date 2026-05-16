---
name: cmux-cli
description: Drive the cmux macOS terminal from the command line to orchestrate parallel AI coding agents — Claude Code, Codex, OpenCode, Qwen Code, Gemini CLI — from one parent session. Use whenever the request involves cmux, cmux.app, or any `cmux ...` command — spawning agents in split panes, sending input to another tab, reading the screen of a tab without focusing it, installing per-agent Feed/permission hooks (`cmux hooks setup`), streaming the agent event log (`cmux events`), launching team-mode wrappers (`cmux claude-teams`, `cmux codex-teams`, `cmux omc/omx/omo`), automating an in-cmux browser, updating sidebar metadata, sending in-app or macOS notifications, or any workspace/window/pane/surface manipulation. Also triggers when the user asks to coordinate several agents from one controller, monitor multiple sessions, route Feed approvals, or script terminal automation on macOS.
allowed-tools: Bash(cmux:*), Bash(osascript:*), Bash(claude:*), Bash(codex:*), Bash(opencode:*), Bash(qwen:*), Bash(gemini:*)
---

# cmux CLI — orchestrate AI agents from one parent session

cmux is a native macOS terminal built for AI coding agents. The `cmux` binary controls it over a Unix socket. From one controller pane, this skill lets you:

- spawn fresh Claude Code / Codex / OpenCode / Qwen Code / Gemini CLI sessions in split panes
- send instructions and read each agent's screen without ever switching focus
- route every agent's permission requests through the right-sidebar **Feed** (one approval UI for all of them)
- subscribe to a single event stream that reports every hook, every notification, every selection change
- report progress and notifications back to the human

## Quick start

```bash
# 0. Verify
cmux ping                     # PONG
cmux identify --json          # shows the controller's own surface_ref + socket_path

# 1. One-time: install permission/lifecycle hooks for every supported agent
cmux hooks setup              # installs hooks for whichever of {codex, opencode, gemini, ...} are on PATH

# 2. From the controller pane: create one split per child agent
A1=$(cmux new-split right                | awk '{print $2}')
A2=$(cmux new-split down --surface $A1   | awk '{print $2}')

# 3. Launch agents (interactive — streams live, capturable via read-screen)
cmux send --surface $A1 "claude '<<-task-1->>'\n"
cmux send --surface $A2 "codex   '<<-task-2->>'\n"

# 4. Watch
cmux events --category feed --category agent --no-heartbeat &     # event stream
cmux read-screen --surface $A1 --lines 30                          # screen of any pane

# 5. Talk back / clean up
cmux send-key --surface $A1 ctrl+c
cmux close-surface --surface $A1
```

The rest of this file is the orientation a parent agent needs before issuing those commands. Detail for each surface lives under `references/`.

## Prerequisites — check first

```bash
cmux version                  # binary on PATH
cmux ping                     # → PONG (socket reachable, auth OK)
cmux identify --json          # caller context + active socket_path
```

The `cmux` binary auto-installs at `/usr/local/bin/cmux` when cmux.app first launches. On this machine it can also be reached at `/Applications/cmux.app/Contents/Resources/bin/cmux`. The CLI auto-discovers the socket; the default on modern cmux builds is `~/Library/Application Support/cmux/cmux.sock` (older builds used `/tmp/cmux.sock`). Override with `--socket <path>` or `CMUX_SOCKET_PATH`.

If `ping` fails with broken-pipe, open cmux.app → Settings → Automation → Socket Control and pick **Open Access** (no password; the socket is already user-only at perm 0600) or **Automation + password** (then set `CMUX_SOCKET_PASSWORD`).

## Environment auto-set inside a cmux terminal

| Var | Meaning | Used as default for |
|---|---|---|
| `CMUX_SOCKET_PATH` | Active socket | every CLI call |
| `CMUX_WORKSPACE_ID` | Current workspace UUID | `--workspace` |
| `CMUX_SURFACE_ID` | Current surface UUID | `--surface` |
| `CMUX_TAB_ID` | Current tab UUID | `--tab` for `tab-action`/`rename-tab` |
| `CMUX_SOCKET_PASSWORD` | If Automation mode + password | socket auth |

The controller's own `CMUX_SURFACE_ID` lets you read your own screen — useful when looping over child panes excluding yourself.

## Concepts

```
Window  →  Workspace  →  Pane  →  Surface (terminal | browser)
(macOS)    (sidebar     (split    (tab inside the pane)
            tab)         region)
```

**Ref handles** come in three flavors, all interchangeable everywhere — prefer short refs:

- Short ref: `window:0`, `workspace:2`, `pane:1`, `surface:7`, `tab:4`
- UUID: opaque; surface in JSON output with `--id-format uuids` or `both`
- Index: bare integer `0`, `1`, `2` (resolved in current scope)

Scope flags `--window` / `--workspace` / `--pane` / `--surface` route a command to a different context. Omit them to act on the current scope (defined by env vars above).

## Output and exit conventions

- `--json` is supported on most read commands; the create commands print `OK <new-ref> <workspace-ref>` on stdout.
- Exit codes: `0` success, `1` error (message on stderr).
- Capture the new ref from every `new-split` / `new-workspace` / `browser open`:

  ```bash
  S=$(cmux new-split right | awk '{print $2}')              # → surface:N
  B=$(cmux browser open https://… --json | jq -r .surface_ref)
  W=$(cmux new-workspace --cwd ~/proj --json | jq -r .workspace_ref)
  ```

## Golden paths

### 1. Orient before doing anything

```bash
cmux identify --json          # my own surface_ref, the socket_path, focused tab
cmux tree --json              # full window→workspace→pane→surface topology
cmux top --json               # CPU/RSS per surface (find runaway agents)
cmux list-panes --json
cmux surface-health --json    # which surfaces are idle vs busy
```

### 2. Install agent hooks once per machine

```bash
cmux hooks setup              # installs whichever of {codex, opencode, gemini, cursor, copilot, …} are on PATH
cmux hooks setup --agent codex
cmux hooks <agent> install --yes
cmux hooks uninstall <agent> --yes
```

Effect: every agent's permission/plan/question pause is routed to cmux's right-sidebar Feed. The parent agent can also watch them via the event stream (golden path 6).

Claude Code is special — it auto-injects hooks when launched through the cmux wrapper, no `hooks setup` step needed.

### 3. Spawn a child agent in a split pane

```bash
# Plain split (does NOT steal focus from the controller)
A=$(cmux new-split right | awk '{print $2}')

# Launch the agent in interactive mode (streams output you can read-screen)
cmux send --surface $A "claude 'implement auth. Save summary to scratchpad/auth.md'\n"

# Codex example
cmux send --surface $A "codex 'refactor src/api/* for readability'\n"

# OpenCode (interactive TUI)
cmux send --surface $A "opencode\n"

# Qwen Code — defaults to ONE-SHOT mode when given a positional prompt
cmux send --surface $A "qwen --prompt-interactive 'plan an integration test for src/auth'\n"

# Gemini CLI — defaults to INTERACTIVE when given a positional prompt
cmux send --surface $A "gemini 'document the migration flow in docs/migration.md'\n"
```

For per-CLI quirks (one-shot vs interactive defaults, YOLO/auto-approve flags, prompt-file pattern, multi-line prompts) → [references/agents.md](references/agents.md).

For balanced layouts when running 2 / 3 / 4+ agents at once → [references/orchestration.md](references/orchestration.md).

### 4. Send input and read the screen of a child agent

```bash
cmux send     --surface $A "npm test\n"          # \n or \r = Enter; \t = Tab
cmux send-key --surface $A ctrl+c                # control keys: ctrl+c, ctrl+d, enter, escape, tab, up, down, …
cmux read-screen --surface $A --lines 30        # last 30 lines
cmux read-screen --surface $A --scrollback      # entire scrollback
cmux pipe-pane --surface $A --command "grep -c 'DONE'"
```

`cmux send` does **not** auto-press Enter — always include `\n` (or use `send-key enter`). Read-screen never moves focus.

### 5. Report progress and notify

```bash
cmux set-status agent-1 "running" --icon "play.fill" --color "#3498db"
cmux set-progress 0.5 --label "2 of 4 done"
cmux log "Agent 1 finished auth module" --level success --source agent-1

# In-app: blue ring on pane + sidebar badge + notification panel entry
cmux notify --title "Tests failed" --body "3 errors in src/auth.ts"

# macOS Notification Center (visible even when cmux is in the background)
osascript -e 'display notification "Build complete" with title "cmux" sound name "Submarine"'
```

Levels: `info` | `progress` | `success` | `warning` | `error`. Decision matrix and Claude-hook integration → [references/sidebar.md](references/sidebar.md).

### 6. Subscribe to the cmux event stream (primary monitoring channel)

Instead of polling `read-screen` in a loop, subscribe once:

```bash
cmux events --category feed --category agent \
            --cursor-file ~/.cache/cmux/feed-events.seq \
            --reconnect --no-heartbeat
```

Each line is JSON: `{seq, id, name, category, payload, occurred_at, workspace_id, surface_id, …}`. Filter by `--name <event>` (repeatable) or `--category <cat>` (repeatable). Resume from where you left off with `--after <seq>` or `--cursor-file`. Categories worth knowing: `feed`, `agent`, `notification`, `workspace`, `surface`, `pane`, `window`.

Full event protocol + Feed approval model → [references/feed-events.md](references/feed-events.md).

### 7. Route Feed approvals (permission/plan/question prompts)

With `cmux hooks setup` done, every supported agent's permission prompt parks in the right-sidebar Feed for up to 120 s. Three card types: `PermissionRequest` (Once / Always / All tools / Bypass / Deny), `ExitPlanMode` (Ultraplan / Manual / Auto), `AskUserQuestion` (multiple choice).

```bash
cmux right-sidebar feed       # show the Feed sidebar
cmux feed tui                 # open the keyboard-first OpenTUI feed in this terminal
cmux feed clear --yes         # reset audit history
```

The audit log lives at `~/.cmuxterm/workstream.jsonl`. Per-event details → [references/feed-events.md](references/feed-events.md).

### 8. Browser automation inside cmux

```bash
# Open and capture the browser surface ref
B=$(cmux browser open https://example.com --json | jq -r .surface_ref)
cmux browser --surface $B wait --load-state complete

# Snapshot the page (always --interactive: gives stable element refs e1, e2, …)
cmux browser --surface $B snapshot --interactive --compact

# Interact (refs OR CSS selectors both accepted; refs survive minor DOM changes better)
cmux browser --surface $B click  --selector "button[type=submit]"
cmux browser --surface $B fill   --selector "input[name=email]" --text user@example.com
cmux browser --surface $B wait --url-contains "/dashboard"
cmux browser --surface $B screenshot --out /tmp/dashboard.png
cmux browser --surface $B state save ~/.cache/cmux/login.state.json
```

Full browser surface (find by role/text/testid, cookies/storage, profiles, WKWebView limits) → [references/browser.md](references/browser.md).

### 9. Synchronize and share data between panes

```bash
# Agent A blocks until signal arrives
cmux wait-for auth-ready --timeout 600

# Anything (or anyone) elsewhere fires the signal
cmux wait-for --signal auth-ready

# Named buffers — type the content into a target surface
cmux set-buffer  --name api-key "$TOKEN"
cmux paste-buffer --name api-key --surface $A
```

### 10. Use the team-mode wrappers for managed multi-agent runs

cmux ships with three first-party wrappers that forward args to multi-agent orchestration tools while making child panes native cmux splits:

| Wrapper | Wraps | Use when |
|---|---|---|
| `cmux claude-teams …` | `claude` with agent-team integration | running Claude Code as the parent and want native cmux pane splits |
| `cmux codex-teams …` | `codex` with cmux-managed subagent panes | running Codex as the parent |
| `cmux omc …` | Oh My Claude Code (specialized agents, model routing, team pipelines) | multi-Claude pipelines |
| `cmux omx …` | Oh My Codex (multi-agent orchestration for Codex) | multi-Codex pipelines |
| `cmux omo …` | OpenCode + oh-my-openagent (multi-model agents) | parallel OpenCode agents |

`omc/omx/omo` require their underlying tool to be installed; `claude-teams`/`codex-teams` only require `claude`/`codex`. All forwards every flag through.

## Pitfalls — read before improvising

| Pitfall | Fix |
|---|---|
| `cmux send "ls"` does nothing visible | `cmux send` does NOT auto-press Enter. Add `\n` (or `\r`) or follow with `send-key enter`. |
| Splits keep halving the same pane | Pass `--surface` to target a specific pane. Without it, cmux splits whichever pane has focus. |
| Created split is invisible | New splits default to `--focus false`. That's good for orchestration — the controller keeps focus. Pass `--focus true` only if you want to look at it. |
| Forgot which agent is in which pane | Capture `awk '{print $2}'` output from `new-split` into a shell variable. Re-derive with `cmux tree --json` if lost. |
| Spawned `claude -p '…'` and now see nothing | Use interactive `claude '…'` for live streaming. `-p` buffers everything until exit. |
| Multi-line prompt mangled with `quote>` continuation | Write to `scratchpad/agent-N.md`, send as `claude "$(cat scratchpad/agent-N.md)"\n`. |
| Browser refs (`e3`) stop working after click | Navigation/DOM rebuild invalidates refs. Re-run `snapshot --interactive`. |
| Notification missed when user was elsewhere | Use `osascript display notification` for system-level alerts; reserve `cmux notify` for in-app. |
| Polling `read-screen` in a tight loop | Subscribe with `cmux events --category feed --category agent --reconnect`. One stream instead of N pollers. |
| Permission prompts blocking each agent | Run `cmux hooks setup` once. After that, every agent's PermissionRequest surfaces in the Feed sidebar. |
| `cmux pane create` / `cmux split` not found | No such commands. Use `cmux new-pane`, `cmux new-split`, `cmux new-surface`, `cmux new-workspace`. |
| `cmux send` on a browser surface | Use `cmux browser <action>` for browser surfaces; `send` is terminal-only. |
| New workspace per parallel task | Use `new-split` for parallel agents in one project; `new-workspace` only for separate `--cwd` roots. |
| Forgot to install Codex/Gemini hooks → no Feed approvals | `cmux hooks setup` or `cmux hooks codex install`. |

## Quick command map

| Need | Command |
|---|---|
| Orient | `cmux identify --json` · `cmux tree --json` · `cmux top --json` |
| Hooks (one-time) | `cmux hooks setup` |
| New split (no focus) | `cmux new-split <left\|right\|up\|down> [--surface S]` |
| New workspace | `cmux new-workspace [--cwd P] [--command T]` |
| Switch workspace | `cmux select-workspace --workspace W` |
| Send text | `cmux send --surface S "cmd\n"` |
| Send key | `cmux send-key --surface S <ctrl+c\|enter\|escape\|…>` |
| Read screen | `cmux read-screen --surface S [--lines N\|--scrollback]` |
| Close surface | `cmux close-surface --surface S` |
| Status pill | `cmux set-status <key> <text> [--icon I] [--color #hex]` |
| Progress | `cmux set-progress <0–1> [--label T]` |
| Log entry | `cmux log <msg> [--level info\|progress\|success\|warning\|error]` |
| In-app notify | `cmux notify --title T [--subtitle S] [--body B]` |
| Macos notify | `osascript -e 'display notification "..." with title "cmux"'` |
| Browser open | `cmux browser open <url> --json` |
| Browser snapshot | `cmux browser --surface S snapshot --interactive --compact` |
| Browser act | `cmux browser --surface S <click\|fill\|type\|press\|wait\|get\|is\|find>` |
| Wait/send signal | `cmux wait-for <name>` · `cmux wait-for --signal <name>` |
| Buffer set/paste | `cmux set-buffer --name N <text>` · `cmux paste-buffer --name N --surface S` |
| Events stream | `cmux events --category feed --category agent --reconnect --no-heartbeat` |
| Feed UI | `cmux right-sidebar feed` · `cmux feed tui` |
| Health | `cmux surface-health --json` |
| Team wrappers | `cmux claude-teams …` · `cmux codex-teams …` · `cmux omc …` · `cmux omx …` · `cmux omo …` |

## Where to read next

- **[GUIDE.md](GUIDE.md)** — end-to-end walkthrough: from launching cmux to a five-agent orchestration with monitoring and cleanup.
- **[references/agents.md](references/agents.md)** — per-CLI integration: invocation, one-shot vs interactive, YOLO/auto-approve flags, resume.
- **[references/orchestration.md](references/orchestration.md)** — layout recipes for N agents, monitoring loops, sync, error recovery.
- **[references/feed-events.md](references/feed-events.md)** — Feed permission model + events stream protocol with event catalog.
- **[references/browser.md](references/browser.md)** — complete browser API.
- **[references/sidebar.md](references/sidebar.md)** — status/progress/log + notification decision matrix + Claude Code `claude-hook` lifecycle.
- **[references/commands.md](references/commands.md)** — full CLI catalog: every command, every flag.

---

*Skill by Anthony Vdovitchenko.*
