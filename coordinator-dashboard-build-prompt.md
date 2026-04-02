# Build Prompt: Coordinator Dashboard

Use this prompt to kick off implementation of the coordinator dashboard.

---

## Prompt

Build a real-time web dashboard for the `coordinator-experimental` agent system. The full plan is at `/Users/dennisonbertram/Develop/research-harnesses/coordinator-dashboard-plan.md` — read it completely before starting.

### What to build

A standalone Next.js 15 app at `~/tools/coord-dashboard/` that watches a project's `.coord/` directory via chokidar and streams updates to the browser over SSE. The dashboard visualizes:

1. **Phase indicator** — 10-step horizontal stepper showing coordinator state machine phase
2. **Task board** — kanban columns (pending/in-flight/blocked/done/failed) from `task-ledger.json`
3. **Activity feed** — live reverse-chronological stream from `activity.jsonl`
4. **Review panel** — severity-coded findings from `reviews/REVIEW-XXX.json`
5. **Test results** — pass/fail cards for system/ui/ux testers
6. **Learning stream** — live tail of `learning-inbox.jsonl`

### Tech stack
- Next.js 15, App Router, TypeScript
- Tailwind CSS for styling
- Zustand for client state
- Chokidar for file watching
- Native EventSource for SSE
- Vitest + React Testing Library for tests

### Key design decisions
- `COORD_PATH` env var points the dashboard at any project's `.coord/` directory
- Default port 4242, configurable via `PORT`
- SSE route at `/api/stream` — chokidar watches `.coord/`, pushes typed events
- JSONL files (`activity.jsonl`, `learning-inbox.jsonl`) use byte-offset tracking to emit only new lines
- Heartbeat every 15s to prevent timeout
- Client reconnects with exponential backoff (1s → 30s cap)
- Dashboard is read-only — never writes to `.coord/`

### Implementation order (6 waves)

**Wave 1**: Define TypeScript interfaces and Zod schemas for all `.coord/` file types in `types/coord.ts` and `schemas/`

**Wave 2**: Define the `activity.jsonl` entry types and contract

**Wave 3** (parallel):
- Scaffold the Next.js app with all dependencies
- Write the coordinator agent profile patch spec (what changes to `~/.claude/agents/coordinator-experimental.md`)

**Wave 4**: Implement SSE backend — `app/api/stream/route.ts`, `lib/watcher.ts`, `lib/parsers.ts`

**Wave 5** (6 tasks parallel — zero file overlap):
- `components/PhaseIndicator.tsx`
- `components/TaskBoard.tsx` + `TaskCard.tsx` + `TaskDetail.tsx`
- `components/ActivityFeed.tsx` + `ActivityEntry.tsx`
- `components/ReviewPanel.tsx` + `FindingRow.tsx`
- `components/TestResultsPanel.tsx` + `TesterCard.tsx`
- `components/LearningStream.tsx` + `LearningEntry.tsx`

**Wave 6**: Assemble shell — `app/page.tsx`, `hooks/useCoordStream.ts`, `store/coordStore.ts`

### After building the dashboard

Apply the agent profile patch to `~/.claude/agents/coordinator-experimental.md`:
1. Add "Activity Logging" section — scribe appends `phase_transition` to `activity.jsonl` at each phase boundary
2. Update task contract template — all agents emit `agent_start`/`agent_complete`/`agent_error` entries
3. Add failure tolerance rule — activity logging is best-effort, never blocks

### Testing requirements
- Every component has a Vitest + React Testing Library test
- SSE backend has tests using temp directories with mock `.coord/` files
- Offset tracking has a dedicated test: append 3 lines, assert exactly 3 events (not full re-reads)
- Store has tests mocking EventSource
- Reconnection backoff has a test asserting 30s cap

### What "done" looks like
1. `npm run dev` starts the dashboard on port 4242
2. Point `COORD_PATH` at a project's `.coord/` directory
3. Run the coordinator-experimental agent on that project
4. Browser shows live phase transitions, task status changes, agent activity, review findings, test results, and learnings updating in real time
5. All tests pass
