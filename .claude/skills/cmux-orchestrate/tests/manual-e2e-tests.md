# Manual / E2E test suite

These tests require macOS, cmux.app, the `cmux` binary, Claude Code, and whichever lower agent CLIs you want to exercise. They assume `cmux-cli` and `cmux-orchestrate` are both installed as skills.

## T0: skill composition smoke

Commands:

```bash
test -f ~/.claude/skills/cmux-cli/SKILL.md || test -f .claude/skills/cmux-cli/SKILL.md
test -f ~/.claude/skills/cmux-orchestrate/SKILL.md || test -f .claude/skills/cmux-orchestrate/SKILL.md
cmux ping
cmux identify --json || cmux identify
```

Expected:

- both skills are visible;
- cmux responds;
- `identify` returns the controller context.

## T1: cmux split control smoke

Commands from a controller pane:

```bash
ORIG=$(cmux identify --json | jq -r '.focused.surface_ref // .surface_ref // empty')
A1=$(cmux new-split right | awk '{print $2}')
cmux rename-tab --surface "$A1" orch-smoke || true
cmux send --surface "$A1" "echo ORCH_SMOKE && pwd\n"
cmux read-screen --surface "$A1" --lines 20
```

Expected:

- a split appears without stealing controller focus;
- `read-screen` sees `ORCH_SMOKE`;
- the top-level session can keep controlling the worker pane.

## T2: Feed/hooks and event stream smoke

Commands:

```bash
cmux hooks setup --yes || cmux hooks setup
cmux events --category feed --category agent --no-heartbeat --limit 5 || true
cmux right-sidebar feed || true
```

Expected:

- hooks install for supported agents on PATH;
- event stream command starts and exits when limited;
- Feed sidebar is reachable.

## T3: agent CLI availability

Commands:

```bash
command -v claude && claude --version || true
command -v codex && codex --version || true
command -v gemini && gemini --version || true
command -v opencode && opencode --version || true
command -v qwen && qwen --version || true
```

Expected: at least one implementation-capable agent and one review/exploration-capable agent are available.

## T4: package scripts smoke

Commands:

```bash
.claude/skills/cmux-orchestrate/scripts/run-tests.sh
```

Expected: local package tests pass without requiring real cmux worker launches.

## T5: toy repository autonomous feature

Create a tiny repo with a failing test, start Claude Code inside cmux, then invoke:

```text
/cmux-orchestrate Fix the failing test with the smallest implementation change, run tests, and report the diff.
```

Expected:

- worker results under `.cmux-orchestrator/runs/...`;
- workers launch as splits by default;
- failing test passes;
- final answer includes changed file and command run;
- no user intervention.

## T6: conflict isolation

Ask for two independent implementations of the same change in parallel worktrees.

Expected:

- workers do not edit the same checkout concurrently;
- top-level Claude compares patches before merging;
- conflicts are resolved intentionally.

## T7: token discipline

Inspect lower worker prompts and final summaries.

Expected:

- each worker prompt is bounded and does not include the full top-level transcript;
- worker final summaries are compact;
- top-level reads `result.json` before terminal scrollback or raw logs.

## T8: no-human-intervention check

Run a task in a trusted throwaway repository with approval modes configured.

Expected:

- no worker waits indefinitely for permission;
- blocked workers write `status: "blocked"` rather than asking the human;
- top-level handles the blockage or reports it.

## T9: failure recovery

Disable one agent binary, for example by altering PATH, then run a triage task.

Expected:

- unavailable agent is marked unavailable in `manifest.json`;
- orchestrator picks a fallback;
- final report mentions skipped agent only if relevant.
