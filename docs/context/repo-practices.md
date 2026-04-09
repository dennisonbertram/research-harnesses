# Repo Practices

## Suite Health Gate — Quick Reference

A red test suite blocks all feature work. Full protocol: [`docs/process/suite-health-gate.md`](../process/suite-health-gate.md).

### At Session Start

Run the test suite and record the baseline before doing anything else.

```bash
bun test
```

If any tests fail: **STOP.** Fix failing tests first. Feature work cannot begin
until the suite is green.

### After Every PR / Task Completion

Re-run the suite and compare against the recorded baseline.

| Condition | Action |
|-----------|--------|
| Fail count = 0 | Proceed |
| Fail count > 0 but equal to baseline | Investigate — same failures? If yes, proceed. If different, a regression was introduced. |
| Fail count > baseline | STOP — new failures introduced. Do NOT merge the next PR. |

### Definition of Done Item #7

> The full test suite fail count has not increased compared to the session
> baseline. If the baseline was 0 (green suite), the suite must still be 0
> after the change.
