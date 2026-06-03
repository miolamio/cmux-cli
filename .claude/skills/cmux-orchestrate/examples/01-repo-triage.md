# Example 01: repository triage

Invocation:

```text
/cmux-orchestrate Analyze this repository, identify the highest-risk areas for a safe dependency upgrade, and produce a ranked migration plan. Do not change files.
```

Expected orchestration:

1. Top-level Claude creates run directory and manifest.
2. Spawn Gemini/Qwen read-only explorers:
   - dependency graph and package manifests;
   - test/build commands;
   - risky APIs and deprecated packages.
3. Spawn shell verifier to collect deterministic facts:
   - package manager;
   - lockfile status;
   - available scripts;
   - current test pass/fail baseline.
4. Top-level Claude synthesizes a ranked plan.

Pass criteria:

- No file modifications.
- Result includes risk ranking, evidence paths, and recommended first PR.
- Worker result JSON files validate.
