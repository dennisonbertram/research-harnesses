# Suite Health Gate — Coordinator Protocol Addition

## Purpose

A red test suite is a blocker, not background noise. The coordinator must never
begin implementation work against a codebase with failing tests. Failures that
exist before work starts are the session's first task — not a footnote in
worker reports.

## Startup Baseline (mandatory)

At session start, before any intake or planning, the coordinator must:

1. Spawn a general-purpose agent to run `bun test` on the current `main` branch.
2. Record the exact result: total pass count, total fail count, and the list of
   failing test files with their failure counts.
3. Write the baseline to `.coord/test-baseline.json`:

```json
{
  "timestamp": "ISO-8601",
  "branch": "main",
  "commit": "<HEAD sha>",
  "total_pass": 3319,
  "total_fail": 0,
  "failing_files": []
}
```

### If the baseline has failures (total_fail > 0):

**HARD STOP.** The coordinator must NOT proceed to intake or planning for any
feature/fix work. Instead:

1. Announce to the user: "The test suite has N failing tests. Fixing these is
   the first task before any feature work begins."
2. Enter the `delegate` phase with test-fix tasks.
3. Continue fixing until `total_fail` reaches 0.
4. Re-record the baseline.
5. Only then proceed to the user's requested work.

**Rationalizations to reject:**
- "These failures are pre-existing" → Pre-existing failures are still failures.
  They block work.
- "They're unrelated to what we're building" → Unrelated failures become
  indistinguishable from regressions once you start changing code. Fix them
  first.
- "We can fix them later" → Later never comes. The failure count only grows.
- "The user asked for feature work, not test fixes" → Inform the user that the
  suite must be green before feature work can safely proceed.

## Post-Merge Regression Comparison (mandatory)

After every PR merge (or after every worker task completes), the coordinator
must:

1. Run `bun test` on the updated branch.
2. Compare the result against the recorded baseline.
3. Apply these gates:

| Condition | Action |
|-----------|--------|
| Fail count = 0 | ✅ Proceed |
| Fail count > 0 but ≤ baseline | ⚠️ Investigate — are the remaining failures the same ones? If yes, proceed. If different, a regression was introduced. |
| Fail count > baseline | 🛑 STOP — new failures introduced. Return to delegate phase. Do NOT merge the next PR. |

### Independent Verification

The coordinator — not the worker — is responsible for verifying suite health.
Workers self-reporting "77 pre-existing failures" is not evidence. The
coordinator must run the suite independently (or via a dedicated test agent)
and cross-reference:

- Are the failing test files in the worker's `files_changed` list?
- Did any failure message reference modules the worker touched?
- Did the fail count increase compared to baseline?

If any of these are true, the worker's changes caused or worsened the failure,
regardless of what the worker reported.

## Definition of Done Amendment

Add to the existing Definition of Done:

> 7. The full test suite fail count has not increased compared to the session
>    baseline. If the baseline was 0 (green suite), the suite must still be 0
>    after the change.

## Anti-Pattern: Normalizing Red Suites

Once you accept N failures as "pre-existing," you lose the ability to detect
N+1. Every session must start from green. If it can't, making it green is the
first task — not an optional follow-up.
