# Example 05: dependency upgrade

Invocation:

```text
/cmux-orchestrate Upgrade the selected dependency to the latest compatible major version. Keep behavior unchanged, update lockfiles, run the relevant test suite, and produce a migration note.
```

Expected orchestration:

1. Shell verifier collects deterministic facts:
   - package manager and lockfile type;
   - current dependency version;
   - scripts for test, lint, typecheck, and build.
2. Read-only explorer checks release notes, migration docs, and local usage sites.
3. Implementer updates manifests, lockfiles, and only the code required by the migration.
4. Reviewer inspects the diff for broad refactors or missed usage sites.
5. Top-level Claude runs targeted tests first, then the broader cheap suite.

Pass criteria:

- Dependency and lockfile versions are consistent.
- No unrelated package churn.
- Relevant tests pass or exact blockers are reported.
- Final report includes migration risks and follow-up checks.
