# Feed approvals + event stream

Two complementary monitoring channels cmux exposes to a controller:

- **Feed** — interactive approval UI in the right sidebar (or a keyboard-first TUI). Agents pause on permission/plan/question requests; you (or a script) approve.
- **Event stream** — newline-delimited JSON of every cmux activity: window/workspace/surface lifecycle, notifications, every agent hook event, every Feed card received and resolved.

Together they replace ad-hoc `read-screen` polling.

## Supported agents and what each fires

`cmux hooks setup` walks the supported-agents list, installs hooks for whichever binaries are on `PATH`, and prints a summary of who got installed and who got skipped.

| Agent | Binary | Installed file | Session restore | Feed trigger |
|---|---|---|---|---|
| Claude Code | `claude` (via cmux wrapper) | wrapper-injected | `claude --resume <id>` | PermissionRequest |
| Codex | `codex` | `~/.codex/hooks.json`, `~/.codex/config.toml` | `codex resume <id>` | PreToolUse, PermissionRequest |
| OpenCode | `opencode` | `~/.config/opencode/plugins/cmux-{session,feed}.js` | `opencode --session <id>` | plugin event bus |
| Pi | `pi` | `~/.pi/agent/extensions/cmux-session.ts` | `pi --session <id>` | none (lifecycle only) |
| Amp | `amp` | `~/.config/amp/plugins/cmux-session.ts` | `amp threads continue <id>` | none |
| Cursor CLI | `cursor-agent` | `~/.cursor/hooks.json` | `cursor-agent --resume <id>` | beforeShellExecution |
| Gemini | `gemini` | `~/.gemini/settings.json` | `gemini --resume <id>` | PreToolUse |
| Rovo Dev | `acli` | `~/.rovodev/config.yml` | `acli rovodev run --restore <id>` | none |
| Copilot | `copilot` | `~/.copilot/config.json` | `copilot --resume <id>` | PreToolUse |
| CodeBuddy | `codebuddy` | `~/.codebuddy/settings.json` | `codebuddy --resume <id>` | PreToolUse |
| Factory | `droid` | `~/.factory/settings.json` | `droid --resume <id>` | PreToolUse |
| Qoder | `qodercli` | `~/.qoder/settings.json` | `qodercli --resume <id>` | PreToolUse |

**Qwen Code is not in this list** — drive it manually via `cmux send`/`read-screen` (see [agents.md](agents.md)).

Disable hooks for one process via env:

```bash
CMUX_CODEX_HOOKS_DISABLED=1   codex '<prompt>'
CMUX_OPENCODE_HOOKS_DISABLED=1 opencode run '<msg>'
CMUX_GEMINI_HOOKS_DISABLED=1  gemini '<prompt>'
# (also CMUX_CURSOR_*, CMUX_COPILOT_*, CMUX_AMP_*, CMUX_PI_*, CMUX_ROVODEV_*, CMUX_CODEBUDDY_*, CMUX_FACTORY_*, CMUX_QODER_*)
```

## Installing and removing hooks

```bash
cmux hooks setup                      # install for every agent on PATH
cmux hooks setup --agent codex        # install one
cmux hooks setup rovo                 # positional agent name (alias accepted)
cmux hooks uninstall                  # remove all
cmux hooks uninstall codex            # remove one
cmux hooks codex install --yes
cmux hooks opencode install --project # writes .opencode/plugins/cmux-feed.js in cwd
```

After install, every supported agent on `PATH` routes its permission events to cmux Feed. cmux also writes `~/.cmuxterm/<agent>-hook-sessions.json` mapping `(agent session id → cmux workspace + surface + cwd + sanitized launch command)` so workspace restore can resume the agent on cmux relaunch.

To restore panes without resuming sessions:

```jsonc
// ~/.config/cmux/cmux.json
{
  "terminal": { "autoResumeAgentSessions": false }
}
```

## Feed approval UI

Three card types:

| Card | What it asks | Reply options |
|---|---|---|
| **PermissionRequest** | "Agent wants to run this tool / edit this file / execute this shell command." | Once · Always · All tools · Bypass · Deny |
| **ExitPlanMode** | "Agent finished planning and is ready to edit." | Ultraplan · Manual · Auto · Deny (with feedback) |
| **AskUserQuestion** | "Multiple-choice question from the agent." | Pick one (or several) → Submit |

For Claude Code, the cmux wrapper launches with `--allow-dangerously-skip-permissions` so a later PermissionRequest can switch the session into `bypassPermissions` mode. Without that launch flag, "Bypass" would be ignored by Claude.

### How a card flows

```
Agent CLI ──hook──▶ cmux hooks feed --source <agent> ──socket──▶ cmux app
                                                                  │
                                                                  ▼
                                                     Right-sidebar Feed (& UNUserNotification)
                                                                  │
                                                 ┌────────────────┘
                                                 ▼
                                       feed.permission.reply (or .question.reply, .exit_plan.reply)
                                                 │
                                                 ▼
                                     Wake the parked hook with the decision JSON
```

Hook waits up to **120 s** on a semaphore. On timeout the bridge emits `{}` (no decision) and the agent falls through to its own TUI prompt — Feed is advisory, never blocking forever.

Per-event timeouts inside the generated hook configs are set to ~120–125 s for Feed entries, so a slow human approval doesn't trip default 5 s hook timeouts.

### Surfaces for the Feed

```bash
cmux right-sidebar feed               # show the Feed in the right sidebar
cmux right-sidebar toggle             # show/hide the sidebar
cmux right-sidebar mode               # JSON: {visible, mode}
cmux feed tui                         # keyboard-first OpenTUI Feed in this terminal
cmux feed tui --legacy                # older Swift TUI
cmux feed clear                       # interactive — wipe persisted Feed history
cmux feed clear --yes                 # no prompt
```

Storage:

| Path | Contents |
|---|---|
| `~/.cmuxterm/workstream.jsonl` | Append-only audit log of every Feed event |
| `~/.cmuxterm/<agent>-hook-sessions.json` | Session→workspace mapping (used by Feed "jump to terminal") |

Double-click a Feed row → cmux focuses the agent's pane via `workspace.select` + `surface.focus`.

## Event stream

The single most powerful monitoring primitive. One subscription, every notable event, replayable.

### Basics

```bash
cmux events                           # all events; ack frame + heartbeats + live events
cmux events --no-ack --no-heartbeat   # only events
cmux events --limit 5                 # exit after 5 frames
cmux events --reconnect               # reconnect forever, resume from last seq
```

### Filters

```bash
cmux events --name feed.item.received --name feed.item.completed   # specific names (repeatable)
cmux events --category feed --category agent                        # specific categories (repeatable)
cmux events --category notification
```

Known categories: `feed`, `agent`, `notification`, `workspace`, `surface`, `pane`, `window`.

### Resume

```bash
cmux events --after 42                                               # replay retained events after seq 42
cmux events --cursor-file ~/.cache/cmux/feed.seq --reconnect         # persist cursor; resume on reconnect
```

### Event frame shape

The first frame after subscribing is the ack (suppress with `--no-ack`):

```json
{
  "type": "ack",
  "protocol": "cmux-events",
  "version": 1,
  "boot_id": "54A7B45F-…",
  "subscription_id": "1CB39966-…",
  "heartbeat_interval_seconds": 15,
  "filters": {"names": [], "categories": []},
  "resume": {
    "after_seq": null, "gap": false,
    "oldest_seq": 1, "latest_seq": 59, "next_seq": 60,
    "requested_after_seq": 59
  }
}
```

Each event frame:

```json
{
  "type": "event",
  "protocol": "cmux-events",
  "version": 1,
  "seq": 74,
  "id": "54A7B45F-…-74",
  "boot_id": "54A7B45F-…",
  "category": "notification",
  "name": "notification.created",
  "occurred_at": "2026-05-16T12:56:28.564Z",
  "source": "notification.store",
  "workspace_id": "8A42A5C9-…",
  "surface_id": "7B7F4D5F-…",
  "window_id": null,
  "pane_id": null,
  "payload": { /* event-specific */ }
}
```

Heartbeats arrive every ~15 s by default (suppress with `--no-heartbeat`).

### Bounds + persistence

- In-memory ring: **4 096 events**
- Per-frame cap: **16 KiB**
- Slow subscribers dropped after 1 024 pending events
- Every event also appended to `~/.cmuxterm/events.jsonl`; rotated to `events.jsonl.1` at 16 MiB
- Persist `seq` after processing each event; reconnect with that value or `--cursor-file`

### Useful event names

| Name | When it fires |
|---|---|
| `feed.item.received` | A new Feed card arrived (agent wants approval) |
| `feed.item.completed` | A Feed card was resolved (approved/denied/timed out) |
| `agent.hook.PreToolUse` | Codex/Cursor/Gemini/Copilot/CodeBuddy/Factory/Qoder fired their PreToolUse hook |
| `agent.hook.PermissionRequest` | Native permission request |
| `notification.created` | An in-app `cmux notify` was created |
| `notification.requested` | `cmux notify` call seen on the socket |
| `workspace.selected` / `surface.focused` / `surface.created` / `surface.closed` | Topology changes |
| `window.created` / `window.closed` / `window.focused` | Window lifecycle |

### Patterns

**Run forever, resume on reconnect, only Feed activity:**

```bash
cmux events --category feed \
            --cursor-file ~/.cache/cmux/feed.seq \
            --reconnect --no-heartbeat --no-ack \
    | jq -c '{seq, name, surface_id, payload: (.payload | {request_id, request_type})}'
```

**Block until a specific agent finishes:**

```bash
# Surface ID for the agent (UUID; not the short ref)
TARGET=$(cmux identify --surface $A1 --json | jq -r .focused.surface_id 2>/dev/null \
        || cmux tree --json | jq -r --arg r "$A1" '.windows[].workspaces[].panes[].surfaces[] | select(.ref==$r) | .uuid' )

cmux events --reconnect --no-ack --no-heartbeat \
            --name surface.closed --name surface.focused \
  | while read -r line; do
      sid=$(echo "$line" | jq -r .surface_id)
      [ "$sid" = "$TARGET" ] && echo "agent surface event"
    done
```

**Count Feed cards in the last run:**

```bash
cat ~/.cmuxterm/workstream.jsonl | jq -c 'select(.type=="permission")' | wc -l
```

**Get the request_id of the most recent unresolved Feed card:**

```bash
cmux events --category feed --name feed.item.received --limit 1 --no-heartbeat --no-ack \
  | jq -r .payload.request_id
```

## Replying to Feed from a script (advanced)

The cmux app receives `feed.permission.reply` / `feed.question.reply` / `feed.exit_plan.reply` V2 socket verbs from the UI. From a CLI you can route these via `cmux rpc <method> <json-params>`:

```bash
# Approve a Feed card (request_id from feed.item.received)
cmux rpc feed.permission.reply '{"request_id":"…","decision":"once"}'
cmux rpc feed.permission.reply '{"request_id":"…","decision":"deny","feedback":"too risky"}'
cmux rpc feed.exit_plan.reply  '{"request_id":"…","decision":"auto"}'
```

Decisions:

| Decision | Effect |
|---|---|
| `once` | Allow once through the agent's native permission hook |
| `always` | Allow + apply the agent's suggested persistent rule when present |
| `all_tools` | Allow + apply the agent's suggested persistent rule |
| `bypass` | Allow + request session-level bypass mode (only honored if launched with `--allow-dangerously-skip-permissions` for Claude) |
| `deny` | Deny through the agent's native permission hook |

Plan-mode decisions: `ultraplan`, `manual`, `auto`, `deny`.

## Troubleshooting

| Symptom | Cause / Fix |
|---|---|
| Feed shows nothing even though the agent is running | Hook not installed or socket mismatch. `cat ~/.codex/hooks.json` should contain `cmux hooks feed --source codex`. Re-run `cmux hooks setup`. |
| Codex plan question stuck in TUI | Codex's `request_user_input` is not a hook event in the stock TUI path. Feed only sees permission hooks for Codex today. |
| Agent hangs on a permission request for > 120 s | Hook never reached the socket. Check `$CMUX_SOCKET_PATH` and `cmux ping`. |
| Notifications without inline buttons | macOS denied notification authorization. Feed cards still appear in sidebar. |
| OpenCode plugin not firing | Verify `~/.config/opencode/plugins/cmux-feed.js` contains `// cmux-feed-plugin-marker v1`. For project-local: `cmux hooks opencode install --project`. |
| Event stream silent for hours | Cursor file is stale and you're past the 4 096-event ring. Drop the cursor and resubscribe — older events live in `~/.cmuxterm/events.jsonl`. |
| `cmux rpc` returns error | `cmux capabilities --json` lists available v2 methods; check the method exists for your build. |
