# Worker agent contract

Use this when spawning any lower-level agent.

Workers run by default as **live interactive TUI sessions** inside a cmux split. The orchestrator detects completion through two parallel signals: the `result.json` file on disk and an `__ORCH_DONE__` sentinel line visible on the cmux surface. Workers must produce both — the file is the source of truth; the sentinel is what unblocks the parent without polling files in a tight loop and lets `close-worker.sh` retire the pane.

If a worker is stuck or needs a decision the orchestrator must make for it, the worker prints **`__ORCH_NEED_HELP__ <reason>`** on its own line and waits. The background `watch-worker.sh` observes that line, flips `state.json.needs_help_pending=true`, logs to cmux, and `wait-worker.sh` exits with code 3 + `source:"needs_help"`. The orchestrator then answers via `send-to-worker.sh` and the worker resumes.

## Compact prompt template

```text
You are a bounded worker in a cmux-orchestrated multi-agent run.

ROLE: {{role}}
WORKDIR: {{workdir}}
WORKER_ID: {{worker_id}}
AGENT: {{agent}}
OUTPUT_JSON: {{worker_dir}}/result.json
SENTINEL: __ORCH_DONE__ {{worker_id}}

TASK:
{{task}}

CONTEXT:
{{minimal_context}}

CONSTRAINTS:
- Work autonomously. Do not ask the human for clarification.
- Use only the files, commands, and scope needed for this task.
- Avoid broad refactors and unrelated cleanup.
- Prefer deterministic commands over speculation.
- Keep final output concise.
- If blocked, write `status: "blocked"` with exact blocker and stop.
- If execution fails, write `status: "failed"`.
- If editing code, record changed files and commands run as evidence.

BUDGET:
- Max turns: {{max_turns}}
- Max wall time: {{max_minutes}} minutes
- Final summary: <=120 words

REQUIRED FINAL ARTIFACT:
Write valid JSON to {{worker_dir}}/result.json using exactly this schema:
{
  "worker_id": "{{worker_id}}",
  "agent": "{{agent}}",
  "status": "success|partial|failed|blocked",
  "summary": "<=120 words",
  "changes": [{"path": "relative/path", "summary": "what changed"}],
  "evidence": [{"kind": "command|file|diff|log", "value": "...", "note": "..."}],
  "risks": ["..."],
  "next_steps": ["..."]
}

REQUIRED COMPLETION SENTINEL:
After result.json is on disk, print exactly one line as the very last line of your reply:
__ORCH_DONE__ {{worker_id}} <status>

Replace <status> with the same value you wrote into result.json
(one of: success | partial | failed | blocked).
Do not print anything after the sentinel — the parent uses it as the close signal.

ESCALATION (when you cannot continue without a decision):
If you are mid-task and need the orchestrator to choose between options or
provide missing information, print a single line:
__ORCH_NEED_HELP__ <one-line description of what you need>

Then wait. The orchestrator will see the marker, decide, and send you the answer
through the same TUI. Do NOT write result.json when you emit this — it is not a
terminal state. Only the __ORCH_DONE__ sentinel finishes the worker.
```

## Sentinel and escalation protocols

The worker uses two greppable markers on their own lines:

| Marker | Meaning | Parser regex (used by `watch-worker.sh` / `wait-worker.sh`) |
|---|---|---|
| `__ORCH_DONE__ <worker_id> <status>` | Worker is done. `result.json` is on disk. | `^__ORCH_DONE__ <worker_id> (success\|partial\|failed\|blocked)$` |
| `__ORCH_NEED_HELP__ <reason>` | Worker is stuck and waiting for an orchestrator decision. | `^__ORCH_NEED_HELP__( \|$)` |

- Underscores on both sides keep both markers greppable and unlikely to clash with normal model output.
- Only `__ORCH_DONE__` is terminal. `__ORCH_NEED_HELP__` is reversible — when the orchestrator answers via `send-to-worker.sh`, the screen changes and `state.json.needs_help_pending` flips back to `false`.
- Headless runners emit `__ORCH_DONE__` automatically at the tail of `runner.sh`. Interactive workers must emit it themselves — repeat the requirement in every prompt.
- Headless workers do not emit `__ORCH_NEED_HELP__` because they cannot wait for an answer; they should resolve to `status:"blocked"` instead.

## Result schema semantics

- `success`: completed assigned task and verification relevant to this worker passed.
- `partial`: useful progress, but not complete.
- `blocked`: cannot proceed due to missing dependency, permission, auth, ambiguity, or failing prerequisite.
- `failed`: worker crashed, verification failed, or produced unusable output.

`changes` should include modified files only. Put commands, findings, logs, and artifacts under `evidence`.

## Reviewer prompt variant

```text
You are an independent reviewer. Do not modify files unless explicitly asked.
Review only the provided diff/context. Report correctness, security, test coverage, regressions, and merge risks.
Write result JSON to {{worker_dir}}/result.json, then emit:
__ORCH_DONE__ {{worker_id}} <status>
```

## Verifier prompt variant

Prefer shell verification over an LLM. If using an LLM verifier, give it only:

- acceptance criteria;
- changed-file list;
- relevant diff;
- test output tail;
- known risks.

A shell verifier runs in headless mode by default — `runner.sh` writes `result.json` from the exit code and prints the sentinel at the end.
