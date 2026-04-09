# Claude Guide

Use this file as the Claude-specific operating guide for `research-harnesses`.

## Definition of Done

A non-trivial change is not done until all of the following are true:

1. The intended behavior is covered by a test that was observed failing first.
2. The targeted test suite is green.
3. The adjacent regression or integration suite is green for the touched area.
4. Relevant docs and checklist items are updated.
5. The work still fits one clean issue/PR-sized slice.
6. A commit has been made with a descriptive message.
7. The full test suite fail count has not increased compared to the session
   baseline. If the baseline was 0 (green suite), the suite must still be 0
   after the change.

## Suite Health Gate

A red test suite is a blocker, not background noise. Before any feature or fix
work, verify the suite is green. If it is not, fixing the suite is the first
task.

Full protocol: [`docs/process/suite-health-gate.md`](docs/process/suite-health-gate.md)

Quick reference: [`docs/context/repo-practices.md`](docs/context/repo-practices.md)
