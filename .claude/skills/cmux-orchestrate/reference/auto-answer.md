# Auto-answering permission and trust dialogs

The watcher (`watch-worker.sh`) runs a permission-dialog scanner on every tick.
When it sees a known dialog signature on the worker's screen, it sends the
configured response through the same `send-to-worker.sh` plumbing the
orchestrator uses for manual interventions and logs the answer to
`interventions.jsonl` with `sender: "watcher"`.

This closes the gap between "agent has permission flags" and "agent never
hangs on a dialog" — even with `--permission-mode acceptEdits`, Claude
still surfaces per-Bash-tool prompts; Gemini still asks "Do you trust the
files in this folder?" on first run; codex without `approval_policy=never`
can fall back to interactive y/N.

## Layout

```
scripts/auto-answer/
├── README.md         # format spec
├── claude.tsv        # Claude Code dialogs
├── codex.tsv         # Codex CLI dialogs (defensive — approval_policy=never preferred)
├── gemini.tsv        # Gemini CLI dialogs
├── qwen.tsv          # Qwen Code dialogs
├── opencode.tsv      # OpenCode TUI dialogs (empty until observed)
└── shell.tsv         # placeholder (shell workers have no dialogs)
```

Profiles are tab-separated: `name<TAB>pattern<TAB>kind<TAB>value<TAB>cooldown<TAB>reason`.
Lines starting with `#` are ignored.

## Default rules shipped

- **claude**: `Yes, and don't ask again` → text `2` (accept-always on Bash/Write/Edit perms); `Plan mode is on … shift+tab` → key `shift+tab`; trust-folder → `1`.
- **gemini**: `Do you trust the files in this folder` → `1`; tool approval `[y/n/a]` → `a`.
- **qwen**: mirror of gemini.
- **codex**: `Allow command? [y/N]` → `y` (defensive, normally suppressed by `approval_policy=never`).

## How firing works

1. Watcher snapshots the worker's screen into `screen.last.txt`.
2. For each rule whose `pattern` matches (extended regex, substring search),
   it checks `auto-answers.state` for the last-fired epoch of that rule.
3. If `(now - last_fired) >= cooldown`, it calls
   `send-to-worker.sh --sender watcher --reason "auto-answer(<name>): <reason>" \
       --text|--key <value>`.
4. On success: counter `auto_answers_fired` in `state.json` increments,
   `last_auto_answer` + `last_auto_answer_at` update, cooldown is recorded.

Cooldowns prevent storm-typing when the dialog stays on screen between two
polls (or when the agent re-prompts within seconds). 30s is the safe default;
trust-folder dialogs use 120s because they should only ever appear once.

The TSV is hot-reloaded: each tick the watcher stats the profile and, if its
mtime has changed (or the file just appeared/disappeared), it re-parses the
rules in place. You can add a new rule mid-run and the running watcher will
pick it up on its next poll without needing a restart. Cooldowns survive
reload — they live in `auto-answers.state`, not in memory.

## Disabling

- Per-worker: pass `--no-auto-answer` to `watch-worker.sh` (or to
  `spawn-worker.sh`, propagated automatically once you wire it through).
- Whole agent: empty the corresponding `<agent>.tsv` (keep the file so the
  watcher does not log a "profile missing" warning).
- One rule: comment it out with a leading `#`.

## Adding a new rule

1. Reproduce the dialog in a real run.
2. Open `debug-session.sh --worker <id> --screen-tail 40` (or just
   `cat $WORKER_DIR/screen.last.txt`) at the moment of escalation.
3. Pick a pattern that is unambiguous to this dialog and unlikely to recur
   in normal agent output. Substrings like `Yes, and don't ask again` or
   `Do you trust the files in this folder` are good — they are dialog-only.
4. Add a row to the agent's TSV. Use cooldown ≥ the dialog's typical
   on-screen lifetime (usually 30s, 120s for trust prompts).
5. Add a fixture-based assertion to `scripts/run-tests.sh` modeled on the
   existing `watch-worker auto-answers Claude Bash perm dialog` test.

## Observability

Use `debug-session.sh --run-dir <dir>` to see auto-answer fires interleaved
with watcher diagnostics and manual interventions:

```
2026-05-17T02:27:26Z  w2-engine  intervention  watcher/send(text='2') — auto-answer(bash-perm-always): Claude permission prompt: accept always
2026-05-17T02:27:43Z  w2-engine  watcher       screen advanced after needs_help; clearing pending flag
```

`state.json` exposes the counters directly:

```json
"auto_answers_fired": 3,
"last_auto_answer": "bash-perm-always",
"last_auto_answer_at": "2026-05-17T02:27:26Z"
```
