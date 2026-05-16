# Complete cmux CLI catalog

Every command, grouped by category. For golden paths see [orchestration.md](orchestration.md), [agents.md](agents.md), [feed-events.md](feed-events.md), [browser.md](browser.md), and [sidebar.md](sidebar.md).

## Global flags (any command)

| Flag | Notes |
|---|---|
| `--socket <path>` | Override the Unix socket. Falls back to `$CMUX_SOCKET_PATH`. Default on modern builds: `~/Library/Application Support/cmux/cmux.sock`. |
| `--password <pw>` | Falls back to `$CMUX_SOCKET_PASSWORD` or password saved in Settings. |
| `--json` | Structured output. Supported on most read commands. |
| `--id-format refs\|uuids\|both` | Handle format in JSON / supported text output. Default: `refs`. |
| `--window <id>` | Route through a specific window (auto-focuses). |
| `--workspace <id>` | Route through a workspace. |
| `--pane <id>` | Route through a pane. |
| `--surface <id>` | Route through a surface. |

Handles accept UUIDs, short refs (`window:1`, `workspace:2`, `pane:1`, `surface:7`, `tab:4`), or bare integer indexes (resolved in current scope).

Environment:

| Var | Used as default for | Notes |
|---|---|---|
| `CMUX_SOCKET_PATH` | every CLI call | canonical override |
| `CMUX_SOCKET` | (deprecated) | alias for `CMUX_SOCKET_PATH`; conflict fails fast |
| `CMUX_SOCKET_PASSWORD` | socket auth | when Automation mode requires a password |
| `CMUX_WORKSPACE_ID` | `--workspace` | auto-set inside a cmux terminal |
| `CMUX_SURFACE_ID` | `--surface` | auto-set |
| `CMUX_TAB_ID` | `--tab` for `tab-action` / `rename-tab` | auto-set |

Exit codes: `0` success, `1` error (message on stderr). Help probes (`cmux <cmd> --help`, `cmux version`, `cmux docs …`, `cmux settings path`, `cmux config path|doctor`) work without a socket connection.

## System / meta

| Command | Purpose |
|---|---|
| `cmux <path>` | Open a directory or URL in cmux (launches app if needed). |
| `cmux open <path-or-url>...` | Same as positional form; explicit. |
| `cmux version` | Print version. |
| `cmux ping` | Probe socket connectivity → `PONG`. |
| `cmux capabilities [--json]` | List available v2 socket methods. |
| `cmux identify [--workspace W] [--surface S] [--no-caller]` | Server identity + caller context + socket path. |
| `cmux tree [--all] [--workspace W] [--json]` | Full window→workspace→pane→surface topology. |
| `cmux top [--all] [--workspace W] [--processes] [--sort cpu\|rss\|proc] [--flat] [--format tree\|tsv] [--json]` | CPU + RSS per node. |
| `cmux welcome` | Show welcome screen (works without socket). |
| `cmux shortcuts` | Open keyboard-shortcut settings. |
| `cmux themes [list\|set\|clear]` | Theme management. Interactive picker in a TTY. |
| `cmux feedback [--email E --body B [--image P …]]` | Submit feedback. |
| `cmux restore-session` | Restore previously saved cmux session. |
| `cmux reload-config` | Tell the running app to reload `~/.config/cmux/cmux.json` and Ghostty config. |
| `cmux refresh-surfaces` | Force refresh terminal snapshots. |
| `cmux debug-terminals` | Print debug state of terminal surfaces. |

## Docs and config

| Command | Purpose |
|---|---|
| `cmux docs` | List docs topics. |
| `cmux docs settings\|shortcuts\|api\|browser\|agents\|dock` | Docs URLs + raw resources + useful commands for a topic. |
| `cmux settings` | Open the Settings window. |
| `cmux settings open [target]` | Open Settings to a section. Aliases: `shortcuts`, `json`, `cmux-json`, `browser`, `automation`. |
| `cmux settings path` | Print cmux.json paths (no socket). |
| `cmux settings docs` | Same as `docs settings` (no socket). |
| `cmux config doctor [--path <file>] [--json]` | Validate cmux.json + project `.cmux/cmux.json` + legacy paths. Repeatable `--path`. |
| `cmux config check\|validate` | Aliases for `config doctor`. |
| `cmux config path\|paths` | Print cmux.json paths (no socket). |
| `cmux config docs\|documentation` | Same as `docs settings` (no socket). |
| `cmux config reload` | Same as `reload-config`. |

## Auth

| Command | Purpose |
|---|---|
| `cmux auth status [--json]` | Print signed-in state for cmux account. |
| `cmux auth login` (alias `cmux login`) | Begin sign-in through the app. |
| `cmux auth logout` (alias `cmux logout`) | Clear the cmux session. |

## Window

| Command | Purpose |
|---|---|
| `cmux list-windows [--json]` | List windows. |
| `cmux current-window` | Current window ID. |
| `cmux new-window` | Create a window. |
| `cmux focus-window --window W` | Bring window to front. |
| `cmux close-window --window W` | Close a window. |
| `cmux next-window` / `cmux previous-window` / `cmux last-window` | Cycle workspace selection. |

## Workspace

| Command | Purpose |
|---|---|
| `cmux list-workspaces [--json]` | List workspaces in current window. |
| `cmux current-workspace` | Current workspace info. |
| `cmux new-workspace [--name T] [--description D] [--cwd P] [--command T] [--layout JSON] [--window W] [--focus true\|false]` | Create workspace. `--command` appends `\n`. |
| `cmux select-workspace --workspace W` | Switch. |
| `cmux close-workspace --workspace W` | Close. |
| `cmux rename-workspace [--workspace W] <title>` | Rename. `rename-window` is an alias. |
| `cmux move-workspace-to-window --workspace W --window W` | Move between windows. |
| `cmux reorder-workspace --workspace W (--index N\|--before W\|--after W) [--window W]` | Reorder. |
| `cmux workspace-action --action <name> [--workspace W] [--title T] [--color C] [--description D]` | Context-menu actions. |
| `cmux move-tab-to-new-workspace [--tab T\|--surface S] [--workspace W] [--title T] [--focus true\|false]` | Promote a tab into a new workspace. |

`workspace-action` actions: `pin`, `unpin`, `rename`, `clear-name`, `set-description`, `clear-description`, `move-up`, `move-down`, `move-top`, `close-others`, `close-above`, `close-below`, `mark-read`, `mark-unread`, `set-color`, `clear-color`.

## Pane

| Command | Purpose |
|---|---|
| `cmux list-panes [--workspace W]` | List panes. |
| `cmux new-pane [--type terminal\|browser] [--direction left\|right\|up\|down] [--workspace W] [--url U] [--focus true\|false]` | Create pane. |
| `cmux new-split <left\|right\|up\|down> [--workspace W] [--surface S] [--panel S] [--focus true\|false]` | Split the current (or `--surface`) pane. **Defaults to `--focus false`.** |
| `cmux focus-pane --pane P [--workspace W]` | Focus pane. |
| `cmux resize-pane --pane P (-L\|-R\|-U\|-D) [--amount N]` | Resize. Default amount `1`. |
| `cmux swap-pane --pane P --target-pane P [--focus true\|false]` | Swap two panes. |
| `cmux break-pane [--pane P] [--surface S] [--no-focus]` | Move pane into a new workspace. |
| `cmux join-pane --target-pane P [--pane P] [--surface S] [--no-focus]` | Merge into another pane. |
| `cmux last-pane [--workspace W]` | Focus previously focused pane. |

## Surface (tab)

| Command | Purpose |
|---|---|
| `cmux new-surface [--type terminal\|browser] [--pane P] [--workspace W] [--url U] [--focus true\|false]` | Create surface inside a pane. |
| `cmux close-surface [--surface S] [--workspace W]` | Close. |
| `cmux list-pane-surfaces [--pane P] [--workspace W]` | List surfaces inside one pane. |
| `cmux list-panels [--workspace W]` | List all surfaces in workspace (compatibility alias). |
| `cmux focus-panel --panel P [--workspace W]` | Focus a surface. |
| `cmux move-surface --surface S [--pane P\|--workspace W\|--window W] [--before S\|--after S\|--index N] [--focus true\|false]` | Relocate. |
| `cmux split-off --surface S <left\|right\|up\|down> [--workspace W] [--focus true\|false]` | Move surface into a new split (no focus change by default). |
| `cmux reorder-surface --surface S (--index N\|--before S\|--after S) [--focus true\|false]` | Reorder within pane. |
| `cmux drag-surface-to-split --surface S <left\|right\|up\|down> [--workspace W] [--focus true\|false]` | Move surface into a split direction. |
| `cmux rename-tab [--workspace W] [--tab T\|--surface S] <title>` | Rename a tab. |
| `cmux trigger-flash [--workspace W] [--surface S]` | Flash unread indicator. |
| `cmux refresh-surfaces` | Refresh snapshots. |
| `cmux surface-health [--workspace W] [--json]` | Per-surface idle/busy + last activity. |
| `cmux tab-action --action <name> [--tab T] [--surface S] [--workspace W] [--title T] [--url U] [--focus true\|false]` | Tab context actions. |

`tab-action` actions: `rename`, `clear-name`, `close-left`, `close-right`, `close-others`, `new-terminal-right`, `new-browser-right`, `reload`, `duplicate`, `pin`, `unpin`, `mark-unread`.

## Terminal I/O

| Command | Purpose |
|---|---|
| `cmux send [--workspace W] [--surface S] [--] <text>` | Send text. `\n` or `\r` = Enter, `\t` = Tab. **Does not auto-press Enter.** |
| `cmux send-key [--workspace W] [--surface S] <key>` | Send one key event. Keys: `enter`, `tab`, `escape`, `up`, `down`, `left`, `right`, `home`, `end`, `pageup`, `pagedown`, `ctrl+c`, `ctrl+d`, `ctrl+z`, etc. |
| `cmux send-panel --panel P [--workspace W] <text>` | Send text to a specific panel. |
| `cmux send-key-panel --panel P [--workspace W] <key>` | Send key to a specific panel. |
| `cmux read-screen [--workspace W] [--surface S] [--scrollback] [--lines N]` | Read terminal text. |
| `cmux capture-pane [--workspace W] [--surface S] [--scrollback] [--lines N]` | Alias for `read-screen`. |
| `cmux pipe-pane --command <shell-cmd> [--workspace W] [--surface S]` | Pipe screen content through a shell command. |
| `cmux clear-history [--workspace W] [--surface S]` | Clear scrollback. |
| `cmux respawn-pane [--workspace W] [--surface S] [--command <cmd>]` | Restart shell or run a fresh command. |
| `cmux display-message [-p\|--print] <text>` | tmux-compat display message. |

## Notifications

| Command | Purpose |
|---|---|
| `cmux notify --title T [--subtitle S] [--body B] [--workspace W] [--surface S]` | In-app notification. |
| `cmux list-notifications` | Queued notifications (incl. `created_at`, `tab_title`). |
| `cmux dismiss-notification (--id <uuid> \| --all-read)` | Remove one or all read. |
| `cmux mark-notification-read (--id <uuid> \| --workspace W [--surface S] \| --all)` | Mark read. |
| `cmux open-notification --id <uuid>` | Focus the workspace/surface + mark read. |
| `cmux jump-to-unread` | Focus the latest unread notification. |
| `cmux clear-notifications` | Clear all. |

For system-level notifications visible outside cmux, use `osascript -e 'display notification ...'`. See [sidebar.md](sidebar.md) for the decision matrix.

## Right sidebar

| Command | Purpose |
|---|---|
| `cmux right-sidebar toggle\|show\|hide` | Visibility. |
| `cmux right-sidebar focus` | Focus current sidebar mode. |
| `cmux right-sidebar set <files\|find\|vault\|sessions\|feed\|dock> [--no-focus]` | Switch mode (and focus unless `--no-focus`). |
| `cmux right-sidebar files\|find\|vault\|sessions\|feed\|dock` | Short alias for `set <mode>`. |
| `cmux right-sidebar mode` | Print `{visible, mode}` as JSON. |

## Sidebar metadata

| Command | Purpose |
|---|---|
| `cmux set-status <key> <value> [--workspace W] [--icon <name>] [--color <#hex>]` | Set a status pill. Keys unique per workspace. |
| `cmux clear-status <key> [--workspace W]` | Remove a pill. |
| `cmux list-status [--workspace W]` | List all pills. |
| `cmux set-progress <0.0-1.0> [--label T] [--workspace W]` | Progress bar. |
| `cmux clear-progress [--workspace W]` | Remove the bar. |
| `cmux log <message> [--level info\|progress\|success\|warning\|error] [--source S] [--workspace W]` | Append a log entry. |
| `cmux list-log [--limit N] [--workspace W]` | Read log entries. |
| `cmux clear-log [--workspace W]` | Clear log. |
| `cmux sidebar-state [--workspace W]` | Dump cwd, git branch, ports, status pills, progress, log. |

## App focus controls

| Command | Purpose |
|---|---|
| `cmux set-app-focus <active\|inactive\|clear>` | Override app focus state (tests). |
| `cmux simulate-app-active` | Trigger app-active handling (tests). |
| `cmux disable-browser` / `enable-browser` / `browser-status` | Globally toggle cmux browser creation + link interception. |

## Synchronization & buffers (tmux-compat)

| Command | Purpose |
|---|---|
| `cmux wait-for <name> [--timeout S]` | Block until a named signal arrives (default ~30 s). |
| `cmux wait-for --signal <name>` | Fire the signal so any waiter unblocks. |
| `cmux set-buffer [--name N] <text>` | Save text to a named buffer. |
| `cmux list-buffers [--json]` | List buffers. |
| `cmux paste-buffer [--name N] [--workspace W] [--surface S]` | Paste a buffer into a surface as if typed. |

## Search & hooks

| Command | Purpose |
|---|---|
| `cmux find-window [--content] [--select] <query>` | Search workspaces by title or terminal content. `--select` switches to first match. |
| `cmux set-hook <event> <command>` | Register a tmux-compat hook. |
| `cmux set-hook --list` | List hooks. |
| `cmux set-hook --unset <event>` | Remove a hook. |

## Agent hooks (Feed integration)

| Command | Purpose |
|---|---|
| `cmux hooks setup [agent\|--agent <name>] [--yes]` | Install hooks for all (or one) supported agents on PATH. |
| `cmux hooks uninstall [agent\|--agent <name>] [--yes]` | Remove. |
| `cmux hooks <agent> install [--yes] [--project]` | Install one agent. `--project` only valid for `opencode`. |
| `cmux hooks <agent> uninstall [--yes]` | Remove one agent. |
| `cmux hooks <agent> <event>` | Internal hook entry (called by generated config). |
| `cmux hooks feed --source <agent> [--event <event>]` | Internal Feed decision bridge. |
| `cmux claude-hook <session-start\|stop\|notification\|prompt-submit>` | Claude Code lifecycle hook (reads JSON from stdin); aliases `active`, `idle`, `notify`. |

Supported agents (binaries checked at install): `codex`, `opencode`, `pi`, `amp`, `cursor` (`cursor-agent`), `gemini`, `rovodev`/`rovo` (`acli`), `copilot`, `codebuddy`, `factory` (`droid`), `qoder` (`qodercli`). Claude Code is handled by the cmux wrapper, not by `hooks setup`. See [feed-events.md](feed-events.md) for the full integration matrix.

## Events stream

| Command | Purpose |
|---|---|
| `cmux events [options]` | Newline-delimited JSON event stream. |

Options:

| Flag | Notes |
|---|---|
| `--after <seq>` / `--after-seq <seq>` | Replay retained events after a sequence. |
| `--cursor-file <path>` | Read start seq from file; write each new seq to it. |
| `--name <event>` | Filter by event name (repeatable). |
| `--category <name>` | Filter by category (repeatable). |
| `--reconnect` | Reconnect forever and resume from last seq. |
| `--limit <n>` | Exit after `n` frames. |
| `--no-ack` | Suppress the ack frame. |
| `--no-heartbeat` / `--no-heartbeats` | Suppress heartbeats. |

Categories: `feed`, `agent`, `notification`, `workspace`, `surface`, `pane`, `window`. Frame shape + persistence rules in [feed-events.md](feed-events.md).

## Raw RPC

| Command | Purpose |
|---|---|
| `cmux rpc <method> [json-params]` | Call a raw v2 socket method. |

Use `cmux capabilities --json` to discover available methods. Useful for replying to Feed cards from a script (`feed.permission.reply`, `feed.question.reply`, `feed.exit_plan.reply`).

## VM / cmux Cloud

| Command | Purpose |
|---|---|
| `cmux vm ls\|list` | List VMs. |
| `cmux vm new\|create [--image I] [--provider P] [--detach\|-d]` | Create. |
| `cmux vm shell\|attach <name>` | Interactive shell. |
| `cmux vm ssh <name>` | Open a cmux-managed SSH workspace. |
| `cmux vm ssh-info <name>` | Print SSH connection info. |
| `cmux vm rm\|destroy\|delete <name>` | Destroy. |
| `cmux vm exec <name> -- <cmd>` | Run a shell command inside a VM. |
| `cmux cloud …` | Alias for `cmux vm …`. |
| `cmux ssh <destination> [--name T] [--port N] [--identity P] [--ssh-option opt] [--no-focus] [-- <remote-cmd-args>]` | Open an SSH-backed workspace (works against any reachable host, not just cmux Cloud). |
| `cmux remote-daemon-status [--os darwin\|linux] [--arch arm64\|amd64]` | Bundled remote daemon version + cache status. |

## Markdown viewer

| Command | Purpose |
|---|---|
| `cmux markdown [open] <path> [--focus true\|false]` | Open Markdown in cmux's formatted viewer with live reload. |

## Team-mode launchers

| Command | Wraps |
|---|---|
| `cmux claude-teams [args…]` | `claude` with cmux/tmux agent-team integration. |
| `cmux codex-teams [args…]` | `codex` with cmux-managed subagent panes. |
| `cmux omc [args…]` | Oh My Claude Code (multi-agent for Claude). |
| `cmux omx [args…]` | Oh My Codex (multi-agent for Codex). |
| `cmux omo [args…]` | OpenCode + oh-my-openagent (multi-model). |

See [agents.md](agents.md) for what each wrapper does and when to use it.

## Browser commands

Dispatch:

```
cmux browser [--surface <ref> | <surface-ref-positional>] <subcommand> [args]
cmux browser disable | enable | status      # global browser toggle
```

All subcommands documented in [browser.md](browser.md). Categories: navigation, snapshot, interaction (click/fill/type/press/select/scroll), wait, data extraction (get/is/find), cookies/storage/state, tabs/profiles/import, diagnostics (console/errors/highlight/screenshot/download), advanced (frame/dialog/inject/CSS).

WKWebView limits — these return `not_supported`: `viewport.set`, `geolocation.set`, `offline.set`, `trace`, `network.route|unroute|requests`, `screencast`, low-level `input_mouse`/`input_keyboard`/`input_touch`.

Legacy aliases: `open-browser`, `navigate`, `browser-back`, `browser-forward`, `browser-reload`, `get-url`, `focus-webview`, `is-webview-focused` — all forward to the corresponding `browser <subcommand>`.

## tmux-compat placeholders

| Command | State |
|---|---|
| `cmux popup` | Placeholder, currently unsupported. |
| `cmux bind-key` / `unbind-key` / `copy-mode` | Placeholders, unsupported. |

## Internal / hidden

| Command | State |
|---|---|
| `__tmux-compat` | Internal tmux compatibility dispatcher. |
| `vm-pty-attach` / `vm-pty-connect` / `vm-ssh-attach` / `ssh-session-end` | Internal helpers, not for direct use. |
