# Example 09: release preparation

Invocation:

```text
/cmux-orchestrate Prepare this repository for a release. Verify the package, inspect recent changes, update release notes, and report any blockers. Do not publish.
```

Expected orchestration:

1. Shell verifier gathers deterministic release facts:
   - current branch and dirty status;
   - version files;
   - package/build/test commands;
   - recent commits since the last tag.
2. Explorer reviews changelog, README install steps, examples, and packaging metadata.
3. Docs worker drafts release notes from real commits and changed files.
4. Reviewer checks for missing validation, stale install instructions, and accidental local artifacts.
5. Top-level Claude runs the release verification commands and synthesizes blockers.

Pass criteria:

- Working tree state and version metadata are reported.
- Release notes are grounded in commits or diffs, not guesses.
- Build/test/package checks pass or exact blockers are listed.
- No publish command is run.
