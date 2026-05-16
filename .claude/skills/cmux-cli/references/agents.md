# Per-CLI integration guide

How to drive each of the supported agent CLIs from a parent cmux session. Everything below assumes you've created a child split and captured its surface ref `$A`:

```bash
A=$(cmux new-split right | awk '{print $2}')
```

Quick comparison table — pick the right launch line:

| CLI | Default with positional prompt | One-shot (headless) flag | YOLO / auto-approve | Resume |
|---|---|---|---|---|
| **Claude Code** | interactive | `-p` / `--print` | `--dangerously-skip-permissions` or `--permission-mode bypassPermissions` | `-c` (continue) or `--resume <id>` |
| **Codex** | interactive | `codex exec '<prompt>'` | `--dangerously-bypass-approvals-and-sandbox` (terminal) or `-c approval_policy=never -c sandbox_mode=workspace-write` | `codex resume --last` |
| **OpenCode** | interactive TUI | `opencode run '<message>'` | configured per-agent in `opencode agent` | `opencode --session <id>` |
| **Qwen Code** | **one-shot** | (default; explicit `-p` deprecated) | `-y` / `--yolo` or `--approval-mode yolo` | `qwen --resume <id>` / `--resume latest` |
| **Gemini CLI** | **interactive** | `-p '<prompt>'` | `-y` / `--yolo` or `--approval-mode yolo` | `gemini --resume latest` / `gemini --resume <index>` |

The defaults differ — qwen one-shots when given a positional prompt, gemini stays interactive with one. Match the launch line to what you want.

All of these auto-route their permission prompts through the cmux Feed *if* `cmux hooks setup` was run once for the machine.

---

## Claude Code

### Launch in a split

```bash
# Interactive — streams output, can be observed via read-screen, accepts follow-up sends
cmux send --surface $A "claude 'implement auth in src/auth.ts. Save summary to scratchpad/auth.md'\n"

# Skip the trust prompt + auto-accept tool calls (for sandboxed runs only)
cmux send --surface $A "claude --permission-mode bypassPermissions 'fix imports in src/'\n"

# Use a specific model + project memory dir
cmux send --surface $A "claude --model sonnet --add-dir /repo/extra-context 'review TODO comments'\n"

# Headless one-shot — captures the full response after exit; no streaming
cmux send --surface $A "claude -p 'list public APIs in src/api/index.ts' > scratchpad/apis.md\n"
```

### Multi-line prompts

`cmux send` interprets `\n` as Enter, so inline multi-line prompts get split across shell lines and trigger `quote>` continuation. Write to a file first:

```bash
# 1. Write the prompt with the Write tool (NOT echo/cat-heredoc):
#    scratchpad/agent-N-prompt.md
#
# 2. Send:
cmux send --surface $A "claude \"\$(cat scratchpad/agent-N-prompt.md)\"\n"
```

Avoid `$`, backticks, and unescaped `"` inside the prompt file — they get expanded by the shell during `$(cat)` substitution.

### Session continuity

Claude Code persists sessions by working-dir. From the parent, the agent's own pane handles resume:

```bash
# In the agent's pane, after a restart:
cmux send --surface $A "claude -c\n"           # continue most recent in cwd
cmux send --surface $A "claude --resume <id>\n"
```

With `cmux hooks setup` (or the cmux Claude wrapper), workspace restore automatically resumes the agent's last session on cmux relaunch.

### Permission flow

When Claude Code wants permission for a tool, it parks on `PermissionRequest`. With hooks installed, that surfaces in the cmux Feed sidebar with Once / Always / All tools / Bypass / Deny. Outside cmux it falls back to the in-TUI prompt.

To watch permission requests from the parent:

```bash
cmux events --category feed --name feed.item.received --no-heartbeat
```

To deny everything programmatically, install a Feed bridge override (advanced — see [feed-events.md](feed-events.md)).

### Useful agent CLI flags worth pre-setting

| Flag | When |
|---|---|
| `--add-dir <dir>` | extra directories the agent may read (multiple allowed) |
| `--model sonnet\|opus\|haiku\|<id>` | force model choice |
| `--effort low\|medium\|high\|xhigh\|max` | tune reasoning budget |
| `--mcp-config <file\|json>` | load MCP servers for this session |
| `--agents '<json>'` | inline custom agent definitions |
| `--name <title>` | shown in /resume picker and terminal title |
| `--max-budget-usd <amount>` | hard cap (`--print` mode only) |
| `--allow-dangerously-skip-permissions` | enables the option but doesn't apply it; combine with `--permission-mode bypassPermissions` for full auto |
| `--no-session-persistence` | run that won't be resumable; pairs with `--print` |

---

## Codex

### Launch in a split

```bash
# Interactive (Codex TUI)
cmux send --surface $A "codex 'refactor src/api/* for readability'\n"

# Non-interactive one-shot (pure stdout)
cmux send --surface $A "codex exec 'lint src/api/*.ts and print findings'\n"

# Skip Codex's approval gating + sandbox (very dangerous; sandboxed contexts only)
cmux send --surface $A "codex --dangerously-bypass-approvals-and-sandbox 'apply prettier across the repo'\n"

# Override model + sandbox mode via TOML config dotted-path
cmux send --surface $A "codex -c model='o3' -c sandbox_mode='workspace-write' 'rewrite docs/'\n"
```

### Codex sub-commands worth knowing

```bash
codex exec   '<prompt>'         # one-shot (alias: codex e)
codex review                    # non-interactive code review
codex resume --last             # resume last session
codex fork --last               # branch a previous session
codex apply                     # git-apply the latest produced diff
codex sandbox <cmd>             # run cmd inside Codex's sandbox
codex cloud                     # browse Codex Cloud tasks
codex mcp ls                    # list configured MCP servers
codex login | logout
```

### Permission flow

Codex's `PreToolUse` and `PermissionRequest` hooks fire via `~/.codex/hooks.json`, installed by `cmux hooks setup` or `cmux hooks codex install`. Each request surfaces in Feed. Codex's `request_user_input` (plan-mode multi-choice) currently stays in the Codex TUI — cmux can route the permission gate but not the plan question.

### Useful config overrides

```bash
codex -c model='claude-sonnet-4-6' '<prompt>'
codex -c approval_policy='never' '<prompt>'
codex -c sandbox_mode='workspace-write' '<prompt>'   # read/write inside cwd
codex -c shell_environment_policy.inherit=all '<prompt>'
codex --enable streaming '<prompt>'                   # feature flag
codex --disable telemetry '<prompt>'
```

`CODEX_HOME` env redirects the config dir; `CMUX_CODEX_HOOKS_DISABLED=1` disables cmux hooks for one process.

---

## OpenCode

### Launch in a split

```bash
# Interactive TUI (default)
cmux send --surface $A "opencode\n"

# Headless one-shot — prints message result
cmux send --surface $A "opencode run 'add unit tests for src/utils/parse.ts'\n"

# Open the web UI alongside (browser surface)
cmux send --surface $A "opencode web\n"
```

### Useful sub-commands

```bash
opencode run    '<msg>'           # non-interactive single message
opencode serve                    # headless server
opencode attach <url>             # attach to a running opencode server
opencode session ls               # list sessions
opencode session restore <id>     # restore a session
opencode pr <num>                 # checkout PR + run opencode
opencode agent ls                 # list configured agents
opencode providers                # auth/list providers (alias: opencode auth)
opencode models                   # list available models
opencode export <sessionID>       # export session to JSON
opencode mcp ls                   # configured MCP servers
```

### Hooks

`cmux hooks opencode install` installs `~/.config/opencode/plugins/cmux-session.js` and `cmux-feed.js`. Add `--project` to write `.opencode/plugins/cmux-feed.js` in the current repo (project-local Feed). `OPENCODE_CONFIG_DIR` redirects the config dir; `CMUX_OPENCODE_HOOKS_DISABLED=1` disables hooks for one process.

OpenCode's plugin event bus exposes a richer hook surface than the other agents — every tool call becomes a Feed item.

---

## Qwen Code

### Launch in a split

```bash
# Default with positional prompt = ONE-SHOT (different from claude/gemini)
cmux send --surface $A "qwen 'document src/db/migrations'\n"

# Interactive — explicit
cmux send --surface $A "qwen --prompt-interactive 'plan integration tests'\n"

# YOLO mode (auto-approve all tools)
cmux send --surface $A "qwen --yolo 'apply prettier across the repo'\n"

# Or: explicit approval-mode
cmux send --surface $A "qwen --approval-mode auto-edit 'fix lint errors'\n"
```

### Useful flags

| Flag | Notes |
|---|---|
| `-i, --prompt-interactive '<prompt>'` | Execute prompt then drop into interactive TUI |
| `-m, --model <name>` | Force model |
| `--system-prompt '<text>'` | Override session system prompt |
| `--append-system-prompt '<text>'` | Add to default system prompt |
| `--bare` | Minimal mode: skip auto-discovery, only honor explicit inputs |
| `-r, --resume <id>` | Resume specific session; without id shows picker |
| `--chat-recording` | Required for resume to work |
| `-s, --sandbox` | Run inside sandbox |
| `--acp` | Start in ACP (Agent Client Protocol) mode |

### Hooks

Qwen Code is **not** in cmux's auto-supported hooks list (as of the catalog in [feed-events.md](feed-events.md)). You can still drive it via `cmux send`/`read-screen` and capture progress via `cmux log` / `cmux set-status` from a wrapper script around `qwen`. Permission prompts stay in Qwen's TUI.

If you want lifecycle visibility for Qwen, write a small shell wrapper:

```bash
cmux set-status qwen-1 running --color "#9b59b6"
qwen --yolo "$1" ; rc=$?
cmux set-status qwen-1 "$( [ $rc -eq 0 ] && echo done || echo failed )" --color "$( [ $rc -eq 0 ] && echo "#27ae60" || echo "#e74c3c" )"
cmux log "qwen exit=$rc" --level "$( [ $rc -eq 0 ] && echo success || echo error )" --source qwen-1
```

---

## Gemini CLI

### Launch in a split

```bash
# Default with positional prompt = INTERACTIVE (note: opposite of qwen)
cmux send --surface $A "gemini 'review src/auth.ts'\n"

# Headless one-shot
cmux send --surface $A "gemini -p 'list all TODO comments in src/'\n"

# Auto-approve all tools (YOLO mode)
cmux send --surface $A "gemini --yolo 'reformat all .ts files with prettier'\n"

# Skip trust prompt + run in a new git worktree
cmux send --surface $A "gemini --skip-trust --worktree feature/x 'implement feature X'\n"
```

### Useful flags

| Flag | Notes |
|---|---|
| `-p, --prompt '<prompt>'` | Headless mode (default with no positional = interactive) |
| `-i, --prompt-interactive '<prompt>'` | Execute prompt then stay interactive |
| `--approval-mode default\|auto_edit\|yolo\|plan` | Tool-approval policy |
| `--policy <file>` / `--admin-policy <file>` | Load policy files |
| `--allowed-mcp-server-names <names...>` | Restrict MCP servers |
| `-e, --extensions <list>` | Limit which extensions load |
| `-w, --worktree [name]` | Start inside a fresh git worktree |
| `-r, --resume latest\|<index>` | Resume a previous session |
| `--list-sessions` | Show sessions then exit |
| `-o, --output-format text\|json\|stream-json` | Headless output format |
| `--skip-trust` | Skip workspace trust prompt for this session |
| `--acp` | ACP mode |

### Hooks

`cmux hooks gemini install` writes hooks into `~/.gemini/settings.json`. Gemini's `PreToolUse` events become Feed PermissionRequest cards. `CMUX_GEMINI_HOOKS_DISABLED=1` disables hooks for one process.

---

## Multi-line prompts — the file pattern (works for ALL agents)

`cmux send` interprets `\n`/`\r` as Enter, so a multi-line string in the send arg becomes "Enter, then keep typing on next shell line" — broken for any agent. Write prompts to files in `scratchpad/` and pass via `$(cat)`:

```bash
# 1. Write each agent's prompt with the Write tool:
#    scratchpad/agent-1-prompt.md, scratchpad/agent-2-prompt.md, …
#
#    Include "save summary to scratchpad/agent-N-summary.md" at the end of each prompt.
#
# 2. Launch:
cmux send --surface $A1 "claude \"\$(cat scratchpad/agent-1-prompt.md)\"\n"
cmux send --surface $A2 "codex  \"\$(cat scratchpad/agent-2-prompt.md)\"\n"
cmux send --surface $A3 "gemini \"\$(cat scratchpad/agent-3-prompt.md)\"\n"
cmux send --surface $A4 "qwen   \"\$(cat scratchpad/agent-4-prompt.md)\"\n"
```

Don't put `$`, backticks, or unescaped `"` in the prompt file — they expand during `$(cat)`. Don't use `/tmp/` for prompts; use `scratchpad/` so prompts version with the code.

---

## Team-mode wrappers (cmux first-party)

| Wrapper | Wraps | What it does |
|---|---|---|
| `cmux claude-teams [claude-args…]` | `claude` | Launches Claude Code with cmux/tmux-style multi-agent integration — sub-agent panes become native cmux splits |
| `cmux codex-teams [codex-args…]` | `codex` | Codex with cmux-managed subagent panes |
| `cmux omc [omc-args…]` | Oh My Claude Code | Multi-agent Claude system with specialized agents, smart model routing, team pipelines — child panes become cmux splits |
| `cmux omx [omx-args…]` | Oh My Codex | Multi-agent layer for Codex (team mode, HUD, agent panes) |
| `cmux omo [opencode-args…]` | OpenCode + oh-my-openagent | Multi-model agent orchestration through OpenCode |

`omc/omx/omo` require their underlying multi-agent tool to be installed (separate from `claude`/`codex`/`opencode`). All wrappers inject a private tmux shim so the underlying tool's "open new pane" calls land as native cmux splits with sidebar metadata and notifications.

Use these when:
- the parent IS one of `claude` / `codex` / `opencode` itself and you want native cmux pane spawning instead of in-TUI sub-agent windows
- you want consistent sidebar telemetry for the whole sub-agent team

Use plain `cmux new-split` + `cmux send` instead when:
- mixing different agent CLIs (claude + codex + gemini)
- the parent is a shell or a higher-level script, not one of the agent CLIs
- you want maximum control over which agent runs where

---

## Disabling cmux integration per-process

Some agents take a `CMUX_<AGENT>_HOOKS_DISABLED=1` env var:

```bash
CMUX_CODEX_HOOKS_DISABLED=1   codex '<prompt>'
CMUX_OPENCODE_HOOKS_DISABLED=1 opencode run '<msg>'
CMUX_GEMINI_HOOKS_DISABLED=1  gemini '<prompt>'
```

Useful when one agent's hooks are misbehaving and you don't want to uninstall them globally.
