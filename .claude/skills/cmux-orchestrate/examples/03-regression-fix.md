# Example 03: regression fix

Invocation:

```text
/cmux-orchestrate Fix the failing checkout test. Use the smallest code change. Keep the public API unchanged.
```

Expected orchestration:

1. Shell verifier runs the failing test and captures the last 120 lines.
2. Debug worker receives only:
   - failing command;
   - error tail;
   - relevant test file path;
   - likely source files from grep.
3. Implementer patches the minimal file set.
4. Reviewer checks for public API or behavior drift.
5. Top-level Claude reruns the specific failing test, then broader suite if cheap.

Pass criteria:

- Failing test passes.
- Broader relevant test suite passes or risk is reported.
- Diff is minimal.
