# Sidebar metadata & notifications

cmux's sidebar is the agent's communication channel back to the human. Each workspace shows status pills, a progress bar, a log feed, and (when present) a notification badge. The CLI lets you write to all of it.

## Status pills

A pill is a small chip next to the workspace name. Keys are unique per tool — same key overwrites; new key adds a new pill.

```bash
cmux set-status build      "running"  --icon hammer            --color "#3498db"
cmux set-status tests      "12/14"    --icon test              --color "#ffaa00"
cmux set-status agent-1    "thinking" --icon "brain.head.profile" --color "#9b59b6"
cmux set-status deploy     "OK"       --icon "checkmark.seal"  --color "#27ae60"
cmux set-status error      "fatal"    --icon warning           --color "#e74c3c"

cmux list-status                                   # what's currently shown
cmux clear-status build                            # remove one pill
```

Icons accept SF Symbols names (cmux is a macOS-native app). When in doubt:

- `hammer`, `wrench.adjustable`, `gearshape`
- `magnifyingglass`, `book`, `doc.text`
- `play`, `pause`, `stop`
- `checkmark`, `xmark`, `exclamationmark.triangle`, `warning`
- `arrow.triangle.2.circlepath` (retry), `bolt`

Color is any hex with `#`.

## Progress bar

A single horizontal bar per workspace, 0.0 → 1.0.

```bash
cmux set-progress 0.0  --label "starting"
cmux set-progress 0.25 --label "1 of 4 done"
cmux set-progress 0.5  --label "2 of 4 done"
cmux set-progress 1.0  --label "all done"
cmux clear-progress
```

Common pattern — recompute fraction from a counter:

```bash
TOTAL=4
done=0
for s in $A1 $A2 $A3 $A4; do
  # … work …
  done=$((done+1))
  pct=$(awk "BEGIN{printf \"%.2f\", $done/$TOTAL}")
  cmux set-progress "$pct" --label "$done of $TOTAL done"
done
cmux clear-progress
```

## Log entries

A scrolling feed in the workspace sidebar. Five levels:

| Level | Use |
|---|---|
| `info` | Default; chatter, status |
| `progress` | Step boundaries — "Started X", "Finished X" |
| `success` | Positive outcomes (green) |
| `warning` | Soft failure, retried, deprecated |
| `error` | Hard failure |

```bash
cmux log "Starting test suite"                --level progress --source agent-1
cmux log "Auth tests passed (47/47)"          --level success --source agent-1
cmux log "Build flagged 1 deprecated API"     --level warning --source build
cmux log "Migration failed: missing column"   --level error   --source db

cmux list-log --limit 50
cmux clear-log
```

`--source` lets you filter visually when many agents are logging in parallel.

## Reading sidebar state

```bash
cmux sidebar-state --json
```

Returns the full snapshot: cwd, git branch, open ports, active status pills, current progress, recent log entries. Use it as the controller's situational read instead of polling each subcommand.

## Notifications — two channels

cmux has two distinct notification systems. Pick the right one based on **where the user is looking**.

| Need | Channel | Command |
|---|---|---|
| User is inside cmux | In-app | `cmux notify` |
| User may be in another app | macOS Notification Center | `osascript` |
| Tied to a workspace/pane context | In-app | `cmux notify --surface … --workspace …` |
| Must persist after cmux exits | macOS | `osascript` |
| Quiet, ambient updates | In-app log | `cmux log` (not a notification) |
| Urgent — sound + system banner | macOS | `osascript` with `sound name` |

### In-app: `cmux notify`

Shows a blue ring on the pane, badges the sidebar, and adds an entry to the notification panel.

```bash
cmux notify --title "Tests failed" --body "3 errors in src/auth.ts"
cmux notify --title "Build complete" --subtitle "deploy" --body "uploaded 1.2 MB"
cmux notify --title "Agent needs review" --workspace workspace:2

cmux list-notifications --json
cmux clear-notifications
```

Notification interaction:

```bash
cmux list-notifications --json                                  # incl. created_at, tab_title
cmux dismiss-notification --id <uuid>                           # remove one
cmux dismiss-notification --all-read                            # remove already-read
cmux mark-notification-read --id <uuid>
cmux mark-notification-read --workspace W [--surface S]         # mark a scope read
cmux mark-notification-read --all
cmux open-notification --id <uuid>                              # focus the source pane + mark read
cmux jump-to-unread                                              # focus the latest unread
```

The blue-ring + sidebar-badge combo is what makes cmux a "many parallel agents" terminal — the human can ignore everything until a ring lights up.

### System: `osascript`

For cases where the user is in their browser, IDE, or away from cmux entirely:

```bash
osascript -e 'display notification "Migration done" with title "cmux" subtitle "db" sound name "Submarine"'
osascript -e 'display notification "Tests failed" with title "agent-1" sound name "Basso"'
```

Available sounds: `Basso`, `Blow`, `Bottle`, `Frog`, `Funk`, `Glass`, `Hero`, `Morse`, `Ping`, `Pop`, `Purr`, `Sosumi`, `Submarine`, `Tink`. Pick by severity (`Basso` for failures, `Glass`/`Hero` for successes).

If you need the alert to *block* the user (modal dialog), `display alert` instead of `display notification`. Reserve that for truly critical confirmation prompts.

### Pattern: dual notify on completion

```bash
cmux notify --title "Build complete" --body "$summary"
osascript -e "display notification \"$summary\" with title \"cmux build\" sound name \"Hero\""
```

## Claude Code session-lifecycle hook

cmux exposes a single CLI command that handles Claude Code's hook events. Wire it into Claude Code's hooks config and cmux updates the sidebar automatically:

```bash
cmux claude-hook session-start    # alias: active   — marks workspace active, records PID
cmux claude-hook stop             # alias: idle     — marks workspace idle when agent stops
cmux claude-hook notification     # alias: notify   — forwards Claude notification → cmux notify
cmux claude-hook prompt-submit                       # records user prompt boundary
```

The command reads the hook event JSON from stdin (Claude Code passes it on the hook fd). Example hooks block in `~/.claude/settings.json`:

```json
{
  "hooks": {
    "SessionStart": [{ "matcher": "*", "hooks": [{ "type": "command", "command": "cmux claude-hook session-start" }] }],
    "Stop":         [{ "matcher": "*", "hooks": [{ "type": "command", "command": "cmux claude-hook stop" }] }],
    "Notification": [{ "matcher": "*", "hooks": [{ "type": "command", "command": "cmux claude-hook notification" }] }]
  }
}
```

Result: every Claude Code session running inside cmux gets a colored "active/idle" status pill, agent notifications surface as cmux in-app notifications, and the workspace shows the right PID. No per-agent boilerplate.

For Codex, OpenCode, Gemini, Cursor, Copilot, CodeBuddy, Factory, and Qoder — use `cmux hooks setup` (or `cmux hooks <agent> install`) to get equivalent lifecycle + permission integration. The cmux installer writes the right config into each agent's home dir (`~/.codex/hooks.json`, `~/.gemini/settings.json`, `~/.cursor/hooks.json`, etc.). See [feed-events.md](feed-events.md) for the full agent matrix.

## Right sidebar modes

The right sidebar of cmux has multiple modes — Feed (approvals), files, vault, sessions, dock. Switch from the CLI:

```bash
cmux right-sidebar toggle           # show/hide
cmux right-sidebar show
cmux right-sidebar hide
cmux right-sidebar feed             # switch to Feed mode (also focuses unless --no-focus)
cmux right-sidebar files
cmux right-sidebar sessions
cmux right-sidebar dock
cmux right-sidebar mode             # {"visible": true|false, "mode": "feed|files|…"}
```

`cmux feed tui` opens the keyboard-first OpenTUI Feed inside the current terminal pane.

## Cleanup checklist

When a task or batch of agents finishes, wipe the sidebar:

```bash
cmux clear-status agent-1
cmux clear-status agent-2
cmux clear-progress
cmux clear-log                # optional — keep if you want a post-mortem trail
cmux clear-notifications
```

Leaving stale pills around makes it hard to see when a new run actually starts.
