# auto-answer profiles

Per-agent dialog signatures consumed by `watch-worker.sh`. When the watcher
sees a known permission/trust dialog on a worker's screen, it injects the
configured response through `send-to-worker.sh --sender watcher` and logs the
intervention to `interventions.jsonl` just like a human-driven answer.

## File format

One profile per agent (`claude.tsv`, `codex.tsv`, `gemini.tsv`, `qwen.tsv`,
`opencode.tsv`). Tab-separated, lines starting with `#` are ignored. Columns:

```
name        Short label (used for cooldown bookkeeping and the intervention log).
pattern     Extended-regex (grep -E) substring searched anywhere in the latest
            screen snapshot. Keep it specific — the watcher will fire as soon
            as a single line matches.
kind        text | key
value       Text to type, or key name (enter, escape, ctrl+c, …).
cooldown    Seconds the watcher must wait before re-firing the same `name` for
            this worker. Prevents storm-typing when the dialog stays on screen
            between two polls.
reason      Free-form, logged into interventions.jsonl.
```

A `text` answer automatically appends Enter (same behaviour as
`send-to-worker.sh`). Use `--no-enter` semantics by sending a `key` followed
by a separate text profile if you ever need raw input — uncommon.

## Adding a profile

1. Observe the dialog once during a real run (`debug-session.sh --run-dir ...`
   shows the screen tail at the moment of escalation).
2. Pick a pattern that is unambiguous to that dialog and unlikely to recur in
   normal agent output.
3. Add a row to the corresponding `<agent>.tsv`. Use a cooldown of at least
   the dialog's typical lifetime; 30s is a safe default.
4. Run `scripts/run-tests.sh` — there is a fixture-based test that verifies
   each profile parses cleanly and matches its sample screen.

## Disabling

Pass `--no-auto-answer` to `watch-worker.sh` (or `--auto-answer-profile
/dev/null` to keep the loader code path but match nothing).
