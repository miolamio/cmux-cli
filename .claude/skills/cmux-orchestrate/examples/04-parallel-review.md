# Example 04: parallel independent review

Invocation:

```text
/cmux-orchestrate Review the current diff for security, correctness, and test coverage. Do not change code; produce a final prioritized issue list.
```

Expected orchestration:

1. Top-level Claude captures `git diff --stat` and a bounded diff.
2. Spawn three read-only reviewers:
   - security reviewer;
   - correctness reviewer;
   - test coverage reviewer.
3. Top-level Claude deduplicates findings and labels severity.

Pass criteria:

- No file modifications.
- Findings cite changed files/lines when possible.
- Final list is prioritized and actionable.
