# Example 02: feature implementation

Invocation:

```text
/cmux-orchestrate Implement dark-mode persistence across reloads. Preserve existing theme behavior, add tests, and verify with the project test suite.
```

Expected orchestration:

1. Explorer worker maps theme-related files and current tests.
2. Implementer worker creates an isolated worktree and applies minimal code changes.
3. Reviewer worker reviews the diff only.
4. Top-level Claude runs tests and inspects `git diff`.
5. If tests fail, spawn targeted fix worker with only failing output and relevant files.

Pass criteria:

- Feature works per acceptance criteria.
- Tests added or updated.
- No unrelated refactors.
- Final report names files changed and verification commands.
