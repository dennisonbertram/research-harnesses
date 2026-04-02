# Coordinated Walk-the-Issues

Orchestrate GitHub issue grooming and implementation with full coordinator state tracking. This skill is the coordinator-experimental-compatible version of walk-the-issues — it runs the same proven workflow but maintains `.coord/` state at every phase transition for tracking, learning, and session resumption.

**Designed for**: coordinator-experimental agent (pure delegation control plane)
**State layer**: `.coord/` (ephemeral machine state) + GitHub (durable public tracker) + `docs/` (durable human memory)

---

## Trigger Phrases

- "walk the issues", "coordinated walk", "work through github issues"
- "groom and implement issues", "tackle the issue backlog"
- "start the issue loop", "go through tickets", "clear the backlog"

---

## Prerequisites

Before starting, the coordinator MUST:

1. **Ensure `.coord/` exists and is in `.gitignore`** — spawn a scribe to check/create
2. **Initialize or resume task-ledger.json** — spawn a briefer to read existing state
3. **Write command-intent.md** — spawn a scribe to capture the user's request verbatim

If `.coord/context-packet.md` exists from a previous session, spawn a briefer to read it and resume from where we left off instead of starting fresh.

---

## Phase 0: Startup & Intake

### State initialization

Spawn a **scribe** to ensure these files exist:

```
.coord/task-ledger.json    — { "sessions": [...], "tasks": {}, "summary": {} }
.coord/learning-inbox.jsonl — empty file
.coord/context-packet.md   — initial context
```

### Intent capture

Spawn an **intent-writer** in **foreground**, passing the user's request. The intent-writer owns the full intent capture process: it reads prior context, asks clarifying questions, drafts `docs/context/command-intent.md`, and confirms it with the user.

Do NOT proceed until the intent-writer returns `Status: CONFIRMED`. If it returns `NEEDS-REVISION`, re-spawn with the user's feedback. If it returns `ABANDONED`, stop and surface this to the user.

### State write

Spawn a **scribe** to update `.coord/task-ledger.json`:
```json
{
  "sessions": [{ "id": "SESSION-{timestamp}", "started": "ISO-8601", "intent": "..." }],
  "tasks": {},
  "summary": { "phase": "grooming", "total_issues": 0, "completed": 0 }
}
```

---

## Phase 1: Grooming

### Setup

```bash
unset GITHUB_TOKEN && gh auth switch --user dennisonbertram
gh issue list --state open --json number,title,labels,body,assignees --limit 200
```

### Spawn grooming subagents

For each open issue, spawn a **read-only Explore subagent** (no worktree needed) in parallel batches of 4-6. Each evaluates:

1. **Already addressed?** — Search codebase for evidence the issue is already fixed. Check recent commits, PR history, relevant source files.
2. **Clarity** — Is the problem statement unambiguous?
3. **Acceptance criteria** — Are "done" conditions explicit?
4. **Scope** — Is the issue atomic (one concern only)?
5. **Blockers** — Does it depend on another issue?
6. **Labels** — Does it have appropriate labels?
7. **Effort signal** — Rough size (small/medium/large)?

Each subagent outputs findings to `docs/investigations/issue-{number}-grooming.md`.

### Apply grooming results

- **Close already-resolved issues** with a comment explaining what existing code/commit addresses it
- Add labels: `well-specified`, `needs-clarification`, `blocked`, `small`, `medium`, `large`
- Post comments on unclear issues asking for clarification
- Close duplicates with references
- Update issue body with structured acceptance criteria if missing

### State write — CRITICAL

After grooming completes, spawn a **scribe** to:

1. **Update `.coord/task-ledger.json`** — add an entry for every issue groomed:
   ```json
   "TASK-{number}": {
     "issue": {number},
     "title": "...",
     "status": "groomed|needs-clarification|already-resolved|blocked",
     "labels": ["..."],
     "effort": "small|medium|large",
     "groomed_at": "ISO-8601"
   }
   ```

2. **Append to `.coord/learning-inbox.jsonl`** — any learnings from grooming:
   ```json
   {"task_id": "GROOMING", "learning": "...", "category": "issue|pattern|decision", "timestamp": "ISO-8601"}
   ```

3. **Update summary**: `{ "phase": "implementation", "total_issues": N, "well_specified": N, "needs_clarification": N }`

Only issues labeled `well-specified` (and still open) enter the implementation loop.

---

## Phase 2: Implementation Loop

Repeat until all `well-specified` open issues have associated PRs.

### Step 1 — Select next issue

```bash
gh issue list --state open --label "well-specified" --json number,title,labels --limit 1
```

Pick the lowest-numbered unhandled issue per dependency order. If none remain, the loop is complete.

**State write**: Spawn a scribe to update the task status to `in-flight`:
```json
"TASK-{number}": { ..., "status": "in-flight", "started_at": "ISO-8601" }
```

### Step 2 — Create working branch

```bash
ISSUE_NUM={number}
SLUG=$(echo "{title}" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]/-/g' | cut -c1-40)
BRANCH="issue-${ISSUE_NUM}-${SLUG}"
git checkout main && git pull origin main --ff-only
git checkout -b "$BRANCH"
```

All work for this issue happens on `$BRANCH`. Never commit directly to `main`.

### Step 3 — Research and planning

Spawn **read-only Explore subagents** (no worktree needed) to produce a structured implementation plan:

1. Read the issue body, comments, and referenced files
2. Explore relevant codebase sections
3. Identify all files likely to change
4. Use **Context7** to fetch documentation for unfamiliar libraries
5. Identify existing tests covering affected code
6. Output plan to `docs/plans/issue-{number}-plan.md`

Plan must include:
- Summary of changes required
- Files to create/modify (explicit list — this becomes `allowed_files` in task contract)
- Testing strategy (unit + regression)
- Risk areas / edge cases
- Behavioral tests (user-observable assertions, not implementation-level)
- Commit strategy

### Step 4 — Regression tests first

Spawn a **worker-experimental subagent with worktree isolation** to:

1. Read `docs/plans/issue-{number}-plan.md`
2. Write regression tests that will **fail** until implementation is correct
3. Include failing test output in worker report (TDD evidence — MANDATORY)
4. Commit: `test(#{number}): add regression tests for {area}`

**Reject any worker output that does not include actual failing test runner output.**

### Step 5 — Implement with swarms

Spawn **2-4 worker-experimental agents per wave** with `isolation: "worktree"`. Each gets a strict task contract:

```json
{
  "title": "Clear, descriptive task name",
  "type": "feature|bugfix|refactor",
  "scope": "Precise description",
  "allowed_files": ["explicit file list from plan"],
  "forbidden_files": ["files other workers own"],
  "dependencies": ["task IDs that must complete first"],
  "behavioral_tests": ["When X, then Y — user-observable assertions"],
  "regression_test_requirements": "What regression tests must exist",
  "output_contract": "structured output per coordinator spec"
}
```

**Review policy**: This is internal software. Single-round review is sufficient. Hard requirements:
1. All tests pass
2. Regression tests for every changed code path
3. New functionality has unit tests
4. TDD evidence in worker output (failing test output BEFORE implementation)

Only escalate to multi-round review for security-sensitive code (auth, permissions, tokens) or concurrent shared state.

**Commit discipline inside worktrees:**
- Commit after each logical unit: `feat(#{number}): {what}` or `fix(#{number}): {what}`
- Stage specific files — never `git add -A`

**After each wave:**
1. Merge worktrees back to `$BRANCH`
2. Resolve any conflicts
3. Commit: `chore(#{number}): merge wave-{n} to branch`
4. Run tests to verify green state

### Step 6 — Run tests

```bash
bun test        # or: go test ./...
bun run check   # TypeScript compilation
```

All tests must pass. If any fail, spawn a debug subagent to fix, then re-run.

### Step 7 — New tests for new functionality

Spawn a subagent to write unit tests for any new public APIs, types, or behaviors. Commit: `test(#{number}): add tests for new functionality`

### Step 8 — Integrate (coordinator state write — CRITICAL)

After implementation is complete and tests pass, spawn a **scribe** to:

1. **Create `.coord/tasks/TASK-{number}.json`**:
   ```json
   {
     "issue": {number},
     "title": "...",
     "status": "implemented",
     "branch": "issue-{number}-{slug}",
     "files_changed": ["list of all files created/modified"],
     "tests_added": ["list of test files"],
     "test_count": { "pass": N, "fail": 0, "skip": N },
     "behavioral_tests_verified": ["list of behavioral assertions that passed"],
     "worker_reports": ["summary of each worker's output"],
     "implemented_at": "ISO-8601"
   }
   ```

2. **Update `.coord/task-ledger.json`** — set task status to `implemented`

3. **Append learnings to `.coord/learning-inbox.jsonl`**:
   ```json
   {"task_id": "TASK-{number}", "learning": "...", "category": "practice|issue|pattern|decision", "timestamp": "ISO-8601"}
   ```

### Step 9 — Create PR

```bash
gh pr create \
  --title "feat(#{number}): {issue title}" \
  --body "Closes #{number}\n\n## Changes\n...\n\n## Tests\n..." \
  --base main \
  --head "$BRANCH"
```

### Step 10 — Mark ticket handled

```bash
gh issue edit {number} --add-label "pr-created"
gh issue comment {number} --body "PR created: {pr-url}"
```

**State write**: Spawn a scribe to update task status:
```json
"TASK-{number}": { ..., "status": "pr-created", "pr_number": N, "pr_url": "..." }
```

### Step 11 — Merge PR

```bash
gh pr merge --squash --delete-branch
git checkout main && git pull origin main --ff-only
```

**State write**: Spawn a scribe to update task status to `done`:
```json
"TASK-{number}": { ..., "status": "done", "merged_at": "ISO-8601" }
```

### Step 12 — Loop

Return to Step 1 and select the next `well-specified` open issue.

---

## Phase 3: Session Boundary Operations

### After every 3-5 completed issues (milestone boundary)

Spawn a **scribe** to:

1. **Write `.coord/context-packet.md`**:
   - Current milestone and progress (X of Y issues done)
   - Key decisions made this session
   - Open blockers or pending tasks
   - Files most recently changed
   - Test count and status

2. **Promote learnings**: Spawn a briefer to read `.coord/learning-inbox.jsonl`, then spawn a scribe to write accepted learnings to `docs/context/repo-practices.md` or `docs/context/known-issues.md`, then clear promoted entries from inbox.

3. **Update `.coord/task-ledger.json` summary**:
   ```json
   "summary": { "phase": "implementation", "total_issues": N, "completed": N, "in_flight": N, "remaining": N }
   ```

### At session end (before closing)

1. **Run intent-validator** in FOREGROUND (mandatory, never skip):
   - Pass `docs/context/command-intent.md` path
   - Summary of all work completed
   - List of all files changed
   - If SATISFIED → proceed to close
   - If NEEDS-WORK → return to implementation loop
   - If NEEDS-DISCUSSION → facilitate, update intent doc, re-evaluate

2. **Write final context packet** via scribe — this is the handoff for the next session

3. **Print summary** to user: issues handled, PRs created, issues skipped, test count

---

## Phase 4: Session Resumption

When this skill is invoked and `.coord/context-packet.md` exists:

1. Spawn a **briefer** to read:
   - `.coord/context-packet.md`
   - `.coord/task-ledger.json`
   - `docs/context/command-intent.md`

2. **Verify before acting** — have the briefer re-read actual source files referenced in the context packet. Do not act on stale state.

3. **Resume from last completed step** — check task-ledger for in-flight tasks, verify their actual status (worktree may have completed, failed, or been partially applied).

4. **Re-read intent** — user intent may have evolved between sessions.

5. Continue the implementation loop from where it left off.

---

## Overlap Prevention

Before delegating any implementation task, spawn a **briefer** to read `.coord/task-ledger.json` and check for in-flight tasks touching the same files. If overlap:
- **Queue** the task until conflict resolves
- **Merge** tasks into one broader task
- **Scope** boundaries to eliminate collision

Never allow two concurrent workers to touch the same file.

---

## Commit Discipline

| When | What to commit | Format |
|------|---------------|--------|
| After regression tests | Test files only | `test(#{N}): add regression tests for {area}` |
| After each worktree wave | Merge commit | `chore(#{N}): merge wave-{n} to branch` |
| After implementation units | Specific changed files | `feat(#{N}): {what}` or `fix(#{N}): {what}` |
| After new functionality tests | Test files | `test(#{N}): add tests for new functionality` |

Never commit directly to `main`. Never use `git add -A`. Always stage specific files.

---

## State File Reference

| File | Written when | Contains |
|------|-------------|----------|
| `.coord/task-ledger.json` | Every phase transition | All tasks, statuses, session info, summary |
| `.coord/tasks/TASK-{N}.json` | After each issue implementation | Per-issue artifact: files, tests, worker reports |
| `.coord/learning-inbox.jsonl` | After grooming + each implementation | Candidate learnings (JSON lines) |
| `.coord/context-packet.md` | Every 3-5 issues + session end | Compressed context for resumption |
| `docs/context/command-intent.md` | Phase 0 intake | User's request + interpreted intent |
| `docs/investigations/issue-{N}-grooming.md` | Phase 1 grooming | Per-issue grooming analysis |
| `docs/plans/issue-{N}-plan.md` | Step 3 research | Per-issue implementation plan |

---

## Loop Completion

When no `well-specified` open issues remain:

1. Run intent-validator (mandatory)
2. Spawn scribe to write final context-packet and promote learnings
3. Print summary: issues handled, PRs created, issues skipped (needs-clarification), test count
4. List any issues filed for deferred work
5. Report `Task status: DONE`
