# cmux-cli — end-to-end usage guide

This guide walks the entire path: from a fresh machine to a five-agent orchestration where one parent session manages Claude Code, Codex, OpenCode, Qwen Code, and Gemini CLI in parallel splits.

The skill itself is the reference. This guide is the "do it once and you understand the whole thing" walkthrough.

---

## Stage 0 — One-time setup

### Install cmux.app

cmux is a macOS-only native app. Get the build from cmux.com and drag it to `/Applications`. Launch it once so it primes its sockets and writes config.

### Put `cmux` on PATH

cmux.app self-installs `/usr/local/bin/cmux` when it first launches. If that didn't happen (sandbox, /usr/local/bin not writable, etc.), symlink the bundled binary:

```bash
ln -sfn /Applications/cmux.app/Contents/Resources/bin/cmux ~/.local/bin/cmux
cmux version    # → cmux 0.64.x (…)
```

### Enable socket control

```bash
cmux ping
```

If you see `Error: Failed to write to socket`, open **cmux.app → Settings → Automation → Socket Control** and pick:

- **Open Access** — no password. Safe on a personal machine; the socket is permission `0600` so only your user can connect anyway.
- **Automation + password** — token-gated. Set `CMUX_SOCKET_PASSWORD` in your shell rc.

Re-run `cmux ping`. You want `PONG`.

### Install agent hooks

```bash
cmux hooks setup
```

This installs `codex`, `opencode`, `gemini`, `cursor`, `copilot`, etc. integration for whichever agents have their binary on `PATH`. Result: every agent's permission prompts surface in the cmux Feed instead of blocking each agent's TUI. Claude Code is handled automatically by the cmux Claude wrapper — no hooks-setup step.

Confirm:

```bash
cat ~/.codex/hooks.json   2>/dev/null | grep -q cmux && echo "codex ✓"
cat ~/.gemini/settings.json 2>/dev/null | grep -q cmux && echo "gemini ✓"
ls   ~/.config/opencode/plugins/cmux-* 2>/dev/null
```

### Install the agent CLIs you need

```bash
# Quick check — what's already on PATH:
for c in claude codex opencode qwen gemini; do printf "%-10s -> %s\n" "$c" "$(which $c 2>/dev/null || echo MISSING)"; done
```

Install the missing ones via npm / brew / the agent's own installer. Then re-run `cmux hooks setup` so cmux picks up the newly available binaries.

---

## Stage 1 — Orient inside cmux

Open a cmux workspace in your project root (`cmux ~/my-project`), launch a terminal pane (this becomes your **controller**), and verify orientation:

```bash
cmux identify --json
# {
#   "focused": {
#     "surface_ref": "surface:4",
#     "pane_ref": "pane:1",
#     "workspace_ref": "workspace:1",
#     "window_ref": "window:1",
#     ...
#   },
#   "socket_path": "/Users/you/Library/Application Support/cmux/cmux.sock"
# }
```

Save your own surface ref — useful later for "split next to me, not on top of me":

```bash
ORIG=$(cmux identify --json | jq -r .focused.surface_ref)
echo "I am $ORIG"
```

Look at the topology:

```bash
cmux tree --json
cmux list-panes --json
```

---

## Stage 2 — Spawn a single agent and drive it

A minimum-viable orchestration: one controller, one child. Use this to verify the wire before going to N agents.

```bash
# 1. Split right (no focus change — controller stays put)
A=$(cmux new-split right | awk '{print $2}')
echo "Child surface: $A"

# 2. Launch Claude Code in interactive mode
cmux send --surface $A "claude 'list the top-level files in this project'\n"

# 3. Watch (poll once or twice — for real monitoring, use the event stream below)
sleep 5
cmux read-screen --surface $A --lines 30

# 4. Send a follow-up
cmux send --surface $A "list tests/\n"
sleep 3
cmux read-screen --surface $A --lines 20

# 5. Stop the agent and close the pane
cmux send-key --surface $A ctrl+c
cmux close-surface --surface $A
```

Three things to internalize:

1. **`cmux send` does NOT auto-press Enter.** You must include `\n` (or `\r`) at the end of every command you "type".
2. **`new-split` does NOT steal focus** unless you pass `--focus true`. Controller stays in control.
3. **`read-screen` never moves focus.** Controller can read every child's screen without disturbing it.

---

## Stage 3 — Five agents in parallel

The real use case. We'll spawn one Claude Code, one Codex, one OpenCode, one Qwen, one Gemini — each with its own task — and monitor them from the controller.

### 3.1 Write the prompts

Multi-line prompts can't go inline through `cmux send`, so write each to `scratchpad/`:

```bash
mkdir -p scratchpad

# scratchpad/claude.md
# scratchpad/codex.md
# scratchpad/opencode.md
# scratchpad/qwen.md
# scratchpad/gemini.md
```

Use the Write tool (or just `$EDITOR`) — each prompt should end with the line:

> When you finish, write a one-paragraph summary to `scratchpad/<agent>-summary.md`.

This guarantees you can collect results even after the panes close.

### 3.2 Lay out five panes

Using the 2×2-grid + one-extension recipe from [orchestration.md](references/orchestration.md):

```bash
ORIG=$(cmux identify --json | jq -r .focused.surface_ref)
A1=$(cmux new-split right                | awk '{print $2}')    # right column top
A2=$(cmux new-split down  --surface $A1  | awk '{print $2}')    # right column bottom
A3=$(cmux new-split down  --surface $ORIG | awk '{print $2}')   # left column bottom
A4=$(cmux new-split right --surface $A2  | awk '{print $2}')    # extend right column
A5=$(cmux new-split right --surface $A3  | awk '{print $2}')    # extend left column

cmux tree --json | jq '.windows[].workspaces[].panes[] | {ref, surface_count}'
```

### 3.3 Label the panes for the human

```bash
cmux rename-tab --surface $A1 claude
cmux rename-tab --surface $A2 codex
cmux rename-tab --surface $A3 opencode
cmux rename-tab --surface $A4 qwen
cmux rename-tab --surface $A5 gemini

cmux set-status agent-claude   starting --color "#5B7CFA" --icon "play.fill"
cmux set-status agent-codex    starting --color "#10A37F" --icon "play.fill"
cmux set-status agent-opencode starting --color "#FF8800" --icon "play.fill"
cmux set-status agent-qwen     starting --color "#9C27B0" --icon "play.fill"
cmux set-status agent-gemini   starting --color "#4285F4" --icon "play.fill"

cmux set-progress 0.0 --label "0 of 5 agents complete"
```

### 3.4 Launch each agent

Each CLI has its own quirks (one-shot vs interactive, YOLO flags) — see [agents.md](references/agents.md). The launch lines below use interactive mode for all five so the controller can stream and react.

```bash
cmux send --surface $A1 "claude \"\$(cat scratchpad/claude.md)\"\n"
cmux send --surface $A2 "codex  \"\$(cat scratchpad/codex.md)\"\n"
cmux send --surface $A3 "opencode\n"                                         # opencode TUI
cmux send --surface $A4 "qwen --prompt-interactive \"\$(cat scratchpad/qwen.md)\"\n"
cmux send --surface $A5 "gemini \"\$(cat scratchpad/gemini.md)\"\n"
```

If you want **completely autonomous** execution (no permission prompts at all), substitute YOLO/bypass flags:

```bash
# Claude — pre-approve all tools
cmux send --surface $A1 "claude --permission-mode bypassPermissions \"\$(cat scratchpad/claude.md)\"\n"

# Codex — skip approvals + sandbox
cmux send --surface $A2 "codex --dangerously-bypass-approvals-and-sandbox \"\$(cat scratchpad/codex.md)\"\n"

# Qwen / Gemini — YOLO
cmux send --surface $A4 "qwen --yolo \"\$(cat scratchpad/qwen.md)\"\n"
cmux send --surface $A5 "gemini --yolo \"\$(cat scratchpad/gemini.md)\"\n"
```

Otherwise leave them with default approval gating and let the Feed surface each prompt.

### 3.5 Show the Feed sidebar (for the human)

```bash
cmux right-sidebar feed
```

Every permission/plan/question prompt from any of the five agents will appear here for the human to click through. With YOLO/bypass launch flags above, you won't see any cards — agents act unilaterally.

### 3.6 Monitor — preferred channel: event stream

Open a side pane for the event stream so the controller can react to lifecycle events without polling:

```bash
EVPANE=$(cmux new-split down --surface $ORIG | awk '{print $2}')
cmux rename-tab --surface $EVPANE events

cmux send --surface $EVPANE "cmux events \
  --category feed --category agent --category notification \
  --cursor-file ~/.cache/cmux/orch.seq --reconnect --no-heartbeat \
  | jq -c '{seq, name, surface_id, payload}'\n"
```

Now any time an agent fires a hook, that pane prints a line. Useful subscriptions:

- `--name feed.item.received` — new approval needed
- `--name feed.item.completed` — approval resolved
- `--name agent.hook.PreToolUse` — agent about to call a tool
- `--name notification.created` — anyone called `cmux notify`
- `--category surface --name surface.closed` — a child agent's pane closed

### 3.7 Monitor — fallback channel: screen polling

When the event stream isn't enough (e.g. you need to see specific output text), poll `read-screen`:

```bash
# Last 30 lines of every child
for ref in $A1 $A2 $A3 $A4 $A5; do
  echo "=== $ref ==="
  cmux read-screen --surface $ref --lines 30
done

# Or grep across panes
for ref in $A1 $A2 $A3 $A4 $A5; do
  echo "=== $ref ==="
  cmux pipe-pane --surface $ref --command "tail -20 | grep -Ei 'error|done|complete|failed'"
done
```

`cmux top --json` shows CPU + memory per surface — useful to catch a runaway loop:

```bash
cmux top --json --processes | jq -c '.[] | select(.kind=="surface")'
```

### 3.8 Approve / deny from a script (optional)

If you want the controller to auto-approve specific Feed cards instead of the human:

```bash
# Stream Feed cards
cmux events --category feed --name feed.item.received --no-heartbeat --no-ack \
  | while read -r line; do
      req=$(echo "$line" | jq -r .payload.request_id)
      typ=$(echo "$line" | jq -r .payload.request_type)
      tool=$(echo "$line" | jq -r '.payload.tool // empty')
      # Approve safe reads, deny everything else:
      case "$tool" in
        Read|Glob|Grep|LS|WebFetch)
          cmux rpc feed.permission.reply "{\"request_id\":\"$req\",\"decision\":\"once\"}"
          ;;
        *)
          cmux rpc feed.permission.reply "{\"request_id\":\"$req\",\"decision\":\"deny\",\"feedback\":\"auto-denied\"}"
          ;;
      esac
    done
```

This is advanced and should be sandboxed. See [feed-events.md](references/feed-events.md) for the full decision model.

### 3.9 Collect results and clean up

Poll for summary files:

```bash
while true; do
  done=0
  for name in claude codex opencode qwen gemini; do
    test -f "scratchpad/${name}-summary.md" && done=$((done+1))
  done
  pct=$(awk "BEGIN{printf \"%.2f\", $done/5}")
  cmux set-progress "$pct" --label "$done of 5 done"
  [ $done -eq 5 ] && break
  sleep 5
done

# Close each pane as soon as its file is in
for pair in "$A1 claude" "$A2 codex" "$A3 opencode" "$A4 qwen" "$A5 gemini"; do
  read -r ref name <<< "$pair"
  test -f "scratchpad/${name}-summary.md" && {
    cmux set-status "agent-${name}" done --color "#27ae60" --icon "checkmark"
    cmux log "$name finished" --level success --source "$name"
    cmux close-surface --surface $ref
  }
done

# Wipe transient sidebar state
cmux clear-status agent-claude
cmux clear-status agent-codex
cmux clear-status agent-opencode
cmux clear-status agent-qwen
cmux clear-status agent-gemini
cmux clear-progress

# Big success notification (in-app + macOS)
cmux notify --title "Orchestration done" --body "All 5 agents complete"
osascript -e 'display notification "All 5 agents complete" with title "cmux" sound name "Hero"'
```

Inspect the summaries:

```bash
for f in scratchpad/*-summary.md; do echo "=== $f ==="; cat "$f"; echo; done
```

---

## Stage 4 — Recurring patterns

### 4.1 "Run X across the codebase"

Spawn N agents, each on a slice of the work, gather summaries. The orchestration template above is the answer. Vary by:

- Slicing the work into prompts before launch (controller writes `scratchpad/agent-N-prompt.md` files).
- Picking one agent CLI for the whole fleet (use `cmux claude-teams` or `cmux codex-teams` for native sub-agent panes).
- Mixing agent CLIs (use plain `cmux new-split` + `cmux send`).

### 4.2 "Human-in-the-loop review"

Spawn agents without YOLO. Feed surfaces each PermissionRequest in the sidebar. Human clicks through. Agents proceed.

### 4.3 "Long-running watch"

Launch one agent with a long prompt, then keep the controller's event subscription running:

```bash
cmux events --category feed --category agent --reconnect --no-heartbeat \
  --cursor-file ~/.cache/cmux/watch.seq
```

Reconnects forever; resumes from the last seq after a network blip or app relaunch.

### 4.4 "Browser-driven agent"

The browser pane is a Playwright-shaped surface. From the controller:

```bash
B=$(cmux browser open https://app.example.com --json | jq -r .surface_ref)
cmux browser --surface $B wait --load-state complete
cmux browser --surface $B snapshot --interactive --compact
cmux browser --surface $B fill --selector "input[name=email]" --text "$EMAIL"
cmux browser --surface $B click --selector "button[type=submit]"
cmux browser --surface $B state save ~/.cache/cmux/app.state.json
```

Hand the snapshot text to one of the agents as part of its prompt for true vision+act loops. See [browser.md](references/browser.md).

### 4.5 "Restart everything cleanly"

```bash
cmux send --surface $A ctrl+c        # interrupt running command (but pane stays open)
cmux send-key --surface $A ctrl+c    # — same effect via send-key
cmux clear-history --surface $A      # clear scrollback
cmux respawn-pane  --surface $A      # restart the shell process
cmux close-surface --surface $A      # remove the surface entirely
```

---

## Cheatsheet

| Need | Command |
|---|---|
| Verify cmux | `cmux ping` → `PONG` |
| One-time hooks setup | `cmux hooks setup` |
| Orient | `cmux identify --json` · `cmux tree --json` · `cmux top --json` |
| Split (no focus steal) | `S=$(cmux new-split right \| awk '{print $2}')` |
| Send command (Enter included) | `cmux send --surface $S "claude '…'\n"` |
| Send control key | `cmux send-key --surface $S ctrl+c` |
| Read screen | `cmux read-screen --surface $S --lines 30` |
| Stream all events | `cmux events --category feed --category agent --reconnect --no-heartbeat` |
| Show Feed sidebar | `cmux right-sidebar feed` |
| Open Feed TUI in this pane | `cmux feed tui` |
| Set sidebar status | `cmux set-status <key> <text> [--icon I] [--color #hex]` |
| Set progress | `cmux set-progress 0.5 --label "X of Y"` |
| Log entry | `cmux log "<msg>" --level <info\|success\|warning\|error>` |
| In-app notify | `cmux notify --title T --body B` |
| macOS notify | `osascript -e 'display notification "B" with title "T" sound name "Hero"'` |
| Browser open | `B=$(cmux browser open <url> --json \| jq -r .surface_ref)` |
| Browser act | `cmux browser --surface $B <click\|fill\|wait\|get\|screenshot>` |
| Wait/send signal | `cmux wait-for <name>` · `cmux wait-for --signal <name>` |
| Close child | `cmux close-surface --surface $S` |
| Restart child shell | `cmux respawn-pane --surface $S` |
| Team-mode wrappers | `cmux claude-teams …` · `cmux codex-teams …` · `cmux omc \| omx \| omo` |

---

## Where to read deeper

- **[SKILL.md](SKILL.md)** — quick reference + golden paths, always loaded.
- **[references/agents.md](references/agents.md)** — per-CLI invocation: claude, codex, opencode, qwen, gemini.
- **[references/orchestration.md](references/orchestration.md)** — layout recipes, monitoring loops, error recovery.
- **[references/feed-events.md](references/feed-events.md)** — Feed approval model + event stream protocol + replying via `cmux rpc`.
- **[references/browser.md](references/browser.md)** — full browser API.
- **[references/sidebar.md](references/sidebar.md)** — status/progress/log + notification decision matrix.
- **[references/commands.md](references/commands.md)** — every command, every flag.

---

*Guide by Anthony Vdovitchenko.*
