# Example 08: frontend production hardening

Invocation:

```text
/cmux-orchestrate Make this UI production-ready for edge cases. Fix loading, empty, error, disabled, long-text, and narrow-screen states without changing the product flow.
```

Expected orchestration:

1. Explorer maps the component/page ownership, data states, routing, and existing design-system patterns.
2. UI implementer adds missing states and responsive behavior within the existing styling system.
3. Test worker adds or updates component/unit/e2e coverage for key states when the project has a test harness.
4. Reviewer checks accessibility, text overflow, keyboard reachability, and visual consistency.
5. Top-level Claude runs lint/typecheck/tests and inspects the final diff for unrelated visual churn.

Pass criteria:

- Empty, loading, error, disabled, and long-content states render coherently.
- Mobile/narrow layout has no overlapping controls or clipped critical text.
- Existing flows still work.
- Final report lists any states that still require product/design input.
