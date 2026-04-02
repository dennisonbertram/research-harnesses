# Coordinator Dashboard — Real-Time Agent Visibility

## Overview

A standalone Next.js 15 app that watches the `.coord/` directory produced by the `coordinator-experimental` agent and renders live agent activity in the browser. Read-only observer — zero risk to any project being coordinated.

## Architecture

```
Browser (localhost:4242)
    │
    │  EventSource (SSE)
    ▼
Next.js App Router ─── GET /api/stream
    │
    │  chokidar file watcher
    ▼
.coord/  (in any project)
    ├── task-ledger.json
    ├── activity.jsonl        ← NEW: real-time event stream
    ├── learning-inbox.jsonl
    ├── tasks/TASK-XXX.json
    ├── reviews/REVIEW-XXX.json
    ├── milestones/M-XXX.json
    └── context-packet.md
```

- **Backend**: Chokidar recursive file watcher + SSE streaming via Next.js route handler
- **Frontend**: Zustand store + native `EventSource` hook + Tailwind CSS components
- **Port**: 4242 (configurable via `PORT` env var)
- **Project targeting**: `COORD_PATH` env var points at any project's `.coord/` directory
- **Tech stack**: Next.js 15, TypeScript, Tailwind CSS, Zustand, Vitest

## Key Contract Change: `activity.jsonl`

The only change to the coordinator-experimental agent protocol. All agents append structured JSON lines to `.coord/activity.jsonl`:

### Entry Types

```typescript
type ActivityEntryType =
  | "phase_transition"   // coordinator moves between phases
  | "agent_start"        // any agent begins work
  | "agent_complete"     // any agent finishes work
  | "agent_error"        // any agent encounters an error
  | "scribe_write"       // scribe writes a state file
  | "finding"            // reviewer emits a finding
  | "test_result"        // any tester emits a result

interface ActivityEntry {
  type: ActivityEntryType
  timestamp: string          // ISO-8601
  agent: string              // e.g. "worker-experimental", "reviewer", "coordinator"
  task_id?: string           // e.g. "TASK-001"
  message: string            // human-readable description
  metadata?: Record<string, unknown>  // type-specific data
}
```

### Phase Transition Example
```json
{"type":"phase_transition","timestamp":"2026-03-30T14:22:01Z","agent":"coordinator","message":"Transitioning from plan to delegate","metadata":{"from":"plan","to":"delegate"}}
```

### Agent Start/Complete Example
```json
{"type":"agent_start","timestamp":"2026-03-30T14:22:05Z","agent":"worker-experimental","task_id":"TASK-003","message":"Starting: Implement rate limiter middleware"}
{"type":"agent_complete","timestamp":"2026-03-30T14:25:12Z","agent":"worker-experimental","task_id":"TASK-003","message":"Completed: 4 files changed, all tests passing","metadata":{"files_changed":4,"tests_passed":true}}
```

## JSON Schemas for `.coord/` Files

### task-ledger.json
```typescript
interface TaskLedger {
  tasks: TaskEntry[]
  last_updated: string  // ISO-8601
}

interface TaskEntry {
  id: string            // "TASK-001"
  title: string
  type: "feature" | "bugfix" | "refactor" | "test" | "investigation" | "review"
  status: "pending" | "in-flight" | "blocked" | "done" | "failed"
  assigned_agent?: string
  dependencies: string[]
  created_at: string
  updated_at: string
}
```

### tasks/TASK-XXX.json
```typescript
interface TaskArtifact {
  id: string
  title: string
  scope_completed: string[]      // bullet list of what was done
  files_changed: string[]        // absolute paths
  tests_run: TestRunEntry[]
  new_invariants: string[]
  risks_or_blockers: string[]
  next_step: string
  tdd_evidence?: string          // test runner output proving test-first
  completed_at: string
}

interface TestRunEntry {
  name: string
  status: "pass" | "fail" | "skip"
}
```

### reviews/REVIEW-XXX.json
```typescript
interface ReviewArtifact {
  id: string
  reviewer: string
  task_ids: string[]
  findings: ReviewFinding[]
  overall_verdict: "approve" | "request-changes" | "comment"
  completed_at: string
}

interface ReviewFinding {
  severity: "critical" | "high" | "medium" | "low" | "info"
  description: string
  recommendation: string
  file?: string
  line?: number
}
```

### learning-inbox.jsonl (per line)
```typescript
interface LearningEntry {
  task_id: string
  learning: string
  category: "practice" | "issue" | "pattern" | "decision"
  timestamp: string
  promoted?: boolean
}
```

## Dashboard Panels

### 1. Phase Indicator
Horizontal stepper with 10 steps: startup → intake → plan → delegate → integrate → review → test → promote-learnings → validate → close. Current phase highlighted with spinner, completed phases show checkmarks, future phases dimmed. Shows elapsed time in current phase.

### 2. Task Board (Kanban)
5 columns: Pending, In-Flight, Blocked, Done, Failed. Each card shows task ID, title, type badge, assigned agent, last-updated timestamp. Click opens a slide-over drawer with full task JSON. CSS transitions for status changes.

### 3. Activity Feed
Reverse-chronological list of `activity.jsonl` entries. Color-coded agent badges (coordinator=indigo, worker=emerald, reviewer=amber, scribe=slate, testers=violet). Auto-scrolls to newest unless user has scrolled up. Filter bar: agent type, event type, task ID. Capped at 200 entries.

### 4. Review Panel
Grouped by review ID with collapsible sections. Findings sorted severity-descending. Summary bar: "2 critical · 3 high · 1 medium". Severity color coding: critical=red, high=orange, medium=yellow, low=blue, info=gray.

### 5. Test Results Panel
Three tester cards: System Tester, UI Tester, UX Tester. Each shows verdict badge (PASS=green, FAIL=red, NEEDS-WORK=yellow, PENDING=gray), last run timestamp, collapsible test result lines. Top banner: "All Tests Passing" / "Tests Failing" / "Needs Review".

### 6. Learning Stream
Live tail of `learning-inbox.jsonl`, newest first. Category badges (practice=teal, issue=rose, pattern=purple, decision=blue). Promoted entries show checkmark. Capped at 100 entries.

## Dashboard Layout

```
┌─────────────────────────────────────────────────────┐
│  coord-dashboard    /path/to/.coord    🟢 Connected │
├─────────────────────────────────────────────────────┤
│  ○ startup → ○ intake → ● plan → ○ delegate → ...  │
├─────────────────────────────────────────────────────┤
│  Task Board (full width kanban)                     │
│  ┌──────┐ ┌──────┐ ┌──────┐ ┌──────┐ ┌──────┐     │
│  │Pending│ │In-Flt│ │Blockd│ │ Done │ │Failed│     │
│  └──────┘ └──────┘ └──────┘ └──────┘ └──────┘     │
├────────────────────────┬────────────────────────────┤
│  Activity Feed         │  Review Panel              │
│  (live agent events)   │  (severity-coded findings) │
├────────────────────────┬────────────────────────────┤
│  Test Results          │  Learning Stream           │
│  (3 tester cards)      │  (live JSONL tail)         │
└────────────────────────┴────────────────────────────┘
```

## SSE Backend Design

### File Watcher (`lib/watcher.ts`)
- Chokidar watches `.coord/` recursively
- On `add`/`change`, identifies file type by path pattern
- For JSONL files: tracks byte offset per connection, reads only new bytes
- Heartbeat every 15s to prevent timeout
- Disposes watcher on client disconnect

### SSE Route (`app/api/stream/route.ts`)
- Returns `ReadableStream` as SSE response
- Event types: `task-ledger-updated`, `activity-appended`, `review-updated`, `task-updated`, `learning-appended`, `milestone-updated`
- Handles `COORD_PATH` not existing yet (polls for directory creation every 2s)
- Invalid JSON emits `error` event instead of crashing

### Client Hook (`hooks/useCoordStream.ts`)
- Native `EventSource` to `/api/stream`
- Dispatches events to Zustand store actions
- Exponential backoff reconnection: 1s → 2s → 4s → ... → 30s cap
- Cleans up on unmount

## Implementation Tasks (12 tasks, 6 waves)

### Wave 1: Foundations
**TASK-001: JSON Schemas** — Formalize all `.coord/` file schemas as JSON Schema + TypeScript interfaces. Write to `schemas/` directory in the dashboard app.

### Wave 2: Activity Contract
**TASK-002: Activity Contract Spec** — Define the `activity.jsonl` format, all entry types, scribe delegation prompts, ordering guarantees.

### Wave 3: Scaffold + Agent Patch (parallel)
**TASK-003: Scaffold Dashboard App** — `create-next-app` with TypeScript, Tailwind, Zustand, Vitest. Port 4242. README with setup instructions.

**TASK-012: Agent Profile Patch Spec** — Document exact changes to `coordinator-experimental.md`: scribe calls for `phase_transition` at each phase, `agent_start`/`agent_complete` instructions for all delegated agents, failure tolerance rules.

### Wave 4: Backend
**TASK-004: SSE File Watcher Backend** — Chokidar watcher, offset-tracked JSONL tailing, SSE streaming route, heartbeat, cleanup on disconnect. **Highest complexity task.**

### Wave 5: UI Components (6 parallel)
**TASK-005**: PhaseIndicator
**TASK-006**: TaskBoard + TaskCard + TaskDetail
**TASK-007**: ActivityFeed + ActivityEntry
**TASK-008**: ReviewPanel + FindingRow
**TASK-009**: TestResultsPanel + TesterCard
**TASK-010**: LearningStream + LearningEntry

### Wave 6: Assembly
**TASK-011: Dashboard Shell** — `app/page.tsx` layout, `useCoordStream` hook, Zustand store, connection status, empty state.

### Dependency Graph
```
TASK-001
  └── TASK-002
        ├── TASK-012
        └── TASK-003
              └── TASK-004
                    ├── TASK-005 ─┐
                    ├── TASK-006  │
                    ├── TASK-007  │
                    ├── TASK-008  ├── TASK-011
                    ├── TASK-009  │
                    └── TASK-010 ─┘
```

## Coordinator Agent Profile Changes Needed

The `coordinator-experimental.md` profile at `~/.claude/agents/coordinator-experimental.md` needs these additions:

### 1. New section: "Activity Logging"
Every phase transition, the coordinator spawns a scribe to append a `phase_transition` entry to `.coord/activity.jsonl`.

### 2. Updated task contract template
Add to every delegated agent's instructions:
> Before your first action, append an `agent_start` entry to `.coord/activity.jsonl` via a scribe call. After your last action, append an `agent_complete` entry. If you encounter an error, append an `agent_error` entry. If a scribe append fails, proceed — do not block on activity logging.

### 3. Failure tolerance
Activity logging is best-effort. If the scribe fails to append, the agent continues. The dashboard handles missing entries gracefully.

## Risks and Mitigations

| Risk | Mitigation |
|------|-----------|
| Chokidar coalesces rapid JSONL appends | Offset tracking reads from last position to EOF — handles coalesced events correctly |
| Next.js SSE cancellation unreliable in dev | Secondary cleanup via `AbortSignal` from request object |
| `.coord/` doesn't exist at dashboard startup | Poll for directory creation every 2s before attaching watcher |
| Agents don't emit activity entries (old sessions) | Dashboard shows "No activity yet" — doesn't error |
| Zustand hydration mismatch with App Router SSR | Client-only store initialization via lazy-init pattern |
| Port 4242 conflict | Configurable via `PORT` env, startup checks availability |
