# Multi-agent orchestration

Patterns for running several AI coding agents in parallel — each in its own cmux pane — while one controller pane coordinates them. This skill is purely about the cmux plumbing; the agents you launch could be Claude Code, Codex, OpenCode, Qwen Code, Gemini CLI, or any shell.

For the per-CLI invocation details (one-shot vs interactive, YOLO flags) see [agents.md](agents.md). For Feed + event-stream monitoring see [feed-events.md](feed-events.md).

## Two structuring choices

| Splits inside one workspace | One workspace per agent |
|---|---|
| Same project root (`--cwd`) | Different project roots (e.g. monorepo packages) |
| Single sidebar entry — easy to see all panes | One sidebar entry per agent |
| `cmux new-split` | `cmux new-workspace --cwd <root>` |
| Default choice for parallel sub-tasks | Special case |

Splits are usually right. A workspace per task is overkill and harder to monitor.

## The split-and-launch primitive

`new-split` without `--surface` splits the **focused** pane. That makes splits recursive — one pane keeps halving while others sit untouched. Always pass `--surface` to target a specific pane.

`new-split` also doesn't move focus by default (`--focus false`). The controller stays where it is.

Capture every new surface ref from stdout. The output is `OK <surface-ref> <workspace-ref>` — `awk '{print $2}'` extracts the surface ref:

```bash
ORIG=$(cmux identify --json | jq -r .focused.surface_ref)

A1=$(cmux new-split right                 | awk '{print $2}')
A2=$(cmux new-split down  --surface $A1   | awk '{print $2}')
A3=$(cmux new-split down  --surface $ORIG | awk '{print $2}')
```

Verify topology any time:

```bash
cmux tree --json
cmux list-panes --json
```

## Layout recipes

Pick by agent count. Each recipe captures every child ref into a shell var.

### 1 agent — vertical split

```bash
A1=$(cmux new-split right | awk '{print $2}')
# [ controller 50% | A1 50% ]
```

### 2 agents — controller column + stacked agents

```bash
A1=$(cmux new-split right              | awk '{print $2}')
A2=$(cmux new-split down --surface $A1 | awk '{print $2}')
# [ controller 50% | A1 25% ]
#                  | A2 25% ]
```

### 3 agents — 2×2 grid (all panes equal)

```bash
ORIG=$(cmux identify --json | jq -r .focused.surface_ref)
A1=$(cmux new-split right                | awk '{print $2}')
A2=$(cmux new-split down  --surface $A1  | awk '{print $2}')
A3=$(cmux new-split down  --surface $ORIG | awk '{print $2}')
# [ controller 25% | A1 25% ]
# [ A3 25%         | A2 25% ]
```

### 4–5 agents — extend by splitting the largest remaining pane

```bash
# After the 2×2 above:
A4=$(cmux new-split right --surface $A2 | awk '{print $2}')
A5=$(cmux new-split right --surface $A3 | awk '{print $2}')
# Alternate `right` / `down` to keep proportions reasonable.
```

Practical ceiling on a laptop is ~5–7 concurrent agents before API rate limits, merge conflicts, and review bottlenecks dominate.

## Launching agents

Two rules that come up every time:

1. **Interactive mode unless you specifically want fire-and-forget.** Interactive streams output in real-time so the controller can read-screen and watch progress. The various CLIs default differently — see [agents.md](agents.md) for the exact invocation per CLI.
2. **Always persist results to `scratchpad/`.** The pane closes when the agent task ends; the file survives. Include "save summary to `scratchpad/<name>.md`" in every prompt.

### Simple one-liner prompts

Inline single-quoted prompt + `\n` to press Enter:

```bash
cmux send --surface $A1 "claude 'implement auth. Save summary to scratchpad/auth.md'\n"
cmux send --surface $A2 "codex 'write tests for src/auth. Save to scratchpad/tests.md'\n"
cmux send --surface $A3 "gemini -p 'review src/auth.ts and write findings to scratchpad/review.md'\n"
```

### Multi-line or complex prompts — use a prompt file

Inline multi-line prompts get corrupted: `cmux send` turns `\n` and `\r` into Enter, splitting the command across shell lines and triggering `quote>` continuation. Write the prompt to a file, then read it back with `$(cat)`:

```bash
# 1. Write each prompt with the Write tool, NOT echo/cat-heredoc:
#    scratchpad/agent-1-prompt.md, scratchpad/agent-2-prompt.md, …
#    Each prompt file must end with "save summary to scratchpad/<name>.md".
#
# 2. Launch:
cmux send --surface $A1 "claude \"\$(cat scratchpad/agent-1-prompt.md)\"\n"
cmux send --surface $A2 "codex  \"\$(cat scratchpad/agent-2-prompt.md)\"\n"
```

Avoid `$`, backticks, and stray `"` inside the prompt file — they get expanded by the shell during `$(cat)` substitution.

Never use `/tmp/` for prompts. `scratchpad/` is the project-local convention so prompts and summaries live alongside the code.

### Pre-labelled launches with sidebar status

```bash
cmux set-status agent-1 starting --color "#3498db" --icon "play.fill"
cmux send --surface $A1 "claude \"\$(cat scratchpad/agent-1-prompt.md)\"\n"

cmux set-status agent-2 starting --color "#2ecc71" --icon "play.fill"
cmux send --surface $A2 "codex \"\$(cat scratchpad/agent-2-prompt.md)\"\n"

cmux set-progress 0.0 --label "0 of 2 agents complete"
```

## Permission prompts — Feed instead of polling

Run `cmux hooks setup` once. With hooks installed, every supported agent's permission/plan/question pause surfaces in the cmux Feed sidebar — one approval UI for all of them. The controller can either:

- **Let the human approve.** Cards appear in the right-sidebar Feed (`cmux right-sidebar feed` to show, `cmux feed tui` for keyboard-first OpenTUI).
- **Auto-pre-approve in agent config.** For Claude: `--permission-mode bypassPermissions`. For Codex: `-c approval_policy=never`. For Gemini/Qwen: `--yolo` or `--approval-mode yolo`.
- **Watch programmatically.** Subscribe to `cmux events --category feed --name feed.item.received` and respond via `cmux events --category feed --name feed.item.completed` (advanced — see [feed-events.md](feed-events.md)).

Without hooks installed, permission prompts stay in each agent's TUI and you can fall back to manual reactive approval:

```bash
cmux read-screen --surface $A1 --lines 10                # check for prompt
cmux send-key --surface $A1 enter                         # approve (Yes, option 1)
cmux send     --surface $A1 "2\n"                         # alternative choice
```

## Monitoring agents

Two channels:

### A. Event stream (preferred — push, not pull)

```bash
cmux events --category feed --category agent --category notification \
            --cursor-file ~/.cache/cmux/orch-events.seq \
            --reconnect --no-heartbeat \
    | jq -c '{seq, name, surface_id, payload}'
```

Each line is a JSON event with `seq`, `id`, `name`, `category`, `payload`, `occurred_at`, `workspace_id`, `surface_id`. Useful event names: `feed.item.received` (new Feed card), `feed.item.completed` (Feed card decided), `agent.hook.PreToolUse`, `agent.hook.PermissionRequest`, `notification.created`. Resume from the last received sequence with `--cursor-file` or `--after`.

### B. Screen polling (fallback — pull)

```bash
while true; do
  for S in $A1 $A2 $A3; do
    last=$(cmux read-screen --surface $S --lines 3)
    case "$last" in
      *"\$ "*|*"❯ "*|*"PONG"*) cmux set-status "$S" done --color "#27ae60" ;;
    esac
  done
  test -f scratchpad/auth.md && test -f scratchpad/tests.md && break
  sleep 5
done
```

Completion heuristics for an interactive agent:

- Shell prompt at the end (`$`, `>`, `❯`)
- The agent's `scratchpad/*.md` summary file exists
- `cmux surface-health --json` shows the surface as idle

`cmux top --json` shows CPU/RSS per surface — useful to catch a runaway agent loop.

## Synchronization

Named sync tokens coordinate dependent agents:

```bash
# Agent A's prompt ends with: "When done, run: cmux wait-for --signal auth-ready"
# Agent B's prompt starts with: "First run: cmux wait-for auth-ready --timeout 600"
```

Named buffers move data between panes without writing files:

```bash
cmux set-buffer  --name api-key "$TOKEN"
cmux paste-buffer --name api-key --surface $A   # types into the surface
```

## Cleanup

Close each pane the moment its agent reports done — don't wait to batch-close at the end. Output is already in `scratchpad/`.

```bash
# Per-agent
test -f scratchpad/auth.md  && cmux close-surface --surface $A1
test -f scratchpad/tests.md && cmux close-surface --surface $A2
cmux set-status agent-1 done --color "#27ae60"
cmux set-progress 0.5 --label "1 of 2 agents complete"

# Final
cmux clear-status agent-1
cmux clear-status agent-2
cmux clear-progress
cmux log "All agents done — see scratchpad/" --level success
```

## Error recovery

```bash
# Detect failure via event stream
cmux events --category notification --name notification.created --limit 1 --no-heartbeat

# Or via screen
cmux read-screen --surface $A1 --lines 20
cmux pipe-pane   --surface $A1 --command "grep -ci 'error\|failed\|exception'"

# Interrupt running process
cmux send-key --surface $A1 ctrl+c

# Retry in same shell
cmux clear-history --surface $A1
cmux send --surface $A1 "claude 'retry: implement auth'\n"

# Or hard restart the shell
cmux respawn-pane --surface $A1
cmux send --surface $A1 "claude 'retry: implement auth'\n"

# Mark in sidebar
cmux set-status agent-1 retrying --color "#e74c3c" --icon "arrow.clockwise"
```

Emergency stop everything:

```bash
for S in $A1 $A2 $A3; do cmux send-key --surface $S ctrl+c; done
```

## Workspace-per-project pattern

Reserved for cases where agents need different `--cwd` roots (monorepo packages, separate repos):

```bash
F=$(cmux new-workspace --cwd /repo/frontend --command "claude 'rebuild components'\n" --json | jq -r .workspace_ref)
B=$(cmux new-workspace --cwd /repo/backend  --command "codex  'optimize endpoints'\n" --json | jq -r .workspace_ref)
I=$(cmux new-workspace --cwd /repo/infra    --command "claude 'update terraform'\n"  --json | jq -r .workspace_ref)

cmux rename-workspace --workspace $F frontend
cmux rename-workspace --workspace $B backend
cmux rename-workspace --workspace $I infra

# Hop to one
cmux select-workspace --workspace $F
cmux read-screen --workspace $F --lines 20
```

`find-window` is useful when you've forgotten which workspace runs what:

```bash
cmux find-window --content "test failed" --select
```

`move-tab-to-new-workspace` promotes a child pane to its own workspace once its scope grows:

```bash
cmux move-tab-to-new-workspace --tab $A1 --title "auth"
```

## Team-mode wrappers vs manual orchestration

The first-party wrappers give you native cmux pane spawning if the parent IS one of the supported agent CLIs:

```bash
cmux claude-teams '<top-level prompt>'   # spawned sub-agent panes become cmux splits
cmux codex-teams  '<prompt>'
cmux omc                                  # Oh My Claude Code multi-agent system
cmux omx                                  # Oh My Codex
cmux omo                                  # OpenCode + oh-my-openagent
```

`omc/omx/omo` need their underlying multi-agent tool installed (separate from `claude`/`codex`/`opencode`). All wrappers inject a tmux shim so the tool's "open new pane" calls become native cmux splits.

Choose **manual** (`new-split` + `send`) when:
- Mixing different agent CLIs (claude + codex + gemini in one orchestration)
- The parent is a shell or a higher-level script
- You want explicit control over every pane and prompt

Choose **team wrappers** when:
- The parent IS one of `claude` / `codex` / `opencode`
- You want consistent sidebar telemetry for the sub-agent team
- You don't mind being constrained to one underlying CLI per orchestration

## Anti-patterns

| Don't | Do |
|---|---|
| Skip capturing the new surface ref | `S=$(cmux new-split right \| awk '{print $2}')` and reuse `$S` for every op |
| Split without `--surface` and hope focus is right | Always target the parent split explicitly |
| Run `claude -p` and stare at a blank pane | Use interactive `claude '...'`; reserve `-p` for headless CI |
| Inline multi-line prompts in `cmux send` | Write to `scratchpad/agent-N.md`, send `"$(cat scratchpad/agent-N.md)"` |
| Write prompts to `/tmp/` or temp shell scripts | Use `scratchpad/` so prompts version with the code |
| Forget to instruct agents to save output | Every prompt ends with "save summary to scratchpad/<name>.md" |
| Batch-close panes at the end | Close each pane the moment its summary file appears |
| Notify silently from a backgrounded cmux | Use `osascript` for system-level alerts; reserve `cmux notify` for in-app |
| Poll `read-screen` in a 1-second loop | Subscribe with `cmux events --category feed --category agent --reconnect` |
| Reinvent permission prompts per agent | `cmux hooks setup` once; every supported agent routes through Feed |
