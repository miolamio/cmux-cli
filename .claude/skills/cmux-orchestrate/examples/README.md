# cmux-orchestrate examples

Copy an invocation into Claude Code as `/cmux-orchestrate ...` when the task
matches the scenario. Each example is intentionally generic enough to adapt to
different repositories while still giving the top-level orchestrator a clear
worker topology and pass criteria.

| Example | Use when |
|---|---|
| [01-repo-triage.md](01-repo-triage.md) | You need a read-only risk map and migration plan. |
| [02-feature-implementation.md](02-feature-implementation.md) | You want a bounded feature built, reviewed, and verified. |
| [03-regression-fix.md](03-regression-fix.md) | You have a known failing test or regression to fix minimally. |
| [04-parallel-review.md](04-parallel-review.md) | You want independent reviewers for security, correctness, and test coverage. |
| [05-dependency-upgrade.md](05-dependency-upgrade.md) | You need a dependency or framework upgrade with lockfile and test validation. |
| [06-flaky-test-investigation.md](06-flaky-test-investigation.md) | You need to reproduce and stabilize nondeterministic test failures. |
| [07-api-contract-hardening.md](07-api-contract-hardening.md) | You need stronger validation, error handling, and boundary-case tests. |
| [08-frontend-production-hardening.md](08-frontend-production-hardening.md) | You need UI edge states, responsive behavior, and accessibility checks. |
| [09-release-prep.md](09-release-prep.md) | You need release readiness checks and release notes without publishing. |
