# Example 06: flaky test investigation

Invocation:

```text
/cmux-orchestrate Investigate this flaky test without changing production code first. Reproduce it, identify the most likely nondeterminism source, then propose or apply the smallest safe fix.
```

Expected orchestration:

1. Shell verifier runs the suspect test repeatedly with a fixed command and records pass/fail counts.
2. Explorer maps test setup, shared fixtures, timers, random seeds, async waits, and global state.
3. Debug worker receives only:
   - repeated-run evidence;
   - failing output tail;
   - relevant test and helper files.
4. Implementer applies the smallest fix, preferring test determinism before production changes.
5. Reviewer checks that the fix does not hide real failures by weakening assertions.

Pass criteria:

- Flake is reproduced or a clear non-reproduction record is provided.
- Fix targets the identified source of nondeterminism.
- Repeated runs pass with the same command used for reproduction.
- Final report includes the reproduction command, counts, and residual risk.
