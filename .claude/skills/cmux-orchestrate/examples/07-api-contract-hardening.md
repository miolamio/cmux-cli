# Example 07: API contract hardening

Invocation:

```text
/cmux-orchestrate Harden the public API contract for this module. Add boundary-case tests, improve validation errors, and preserve existing successful behavior.
```

Expected orchestration:

1. Explorer identifies public entrypoints, callers, existing tests, and documented behavior.
2. Shell verifier captures the current test baseline and any type/schema checks.
3. Test worker adds boundary-case coverage for invalid input, missing fields, edge values, and backward-compatible success cases.
4. Implementer updates validation and error messages with minimal code changes.
5. Reviewer checks compatibility risks and whether new errors are actionable.

Pass criteria:

- Existing success paths still pass.
- Invalid inputs fail predictably with useful messages.
- Tests cover both compatibility and new boundary cases.
- Final report names contract assumptions that remain undocumented.
