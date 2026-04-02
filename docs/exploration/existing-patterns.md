# Exploration: Existing Agent & Coordination Patterns

## Executive Summary

This exploration documents three interconnected systems for multi-agent orchestration in Claude Code:
1. **claude-coordinator** — A structured project management plugin for Claude Code
2. **Agent Definitions** — 12 specialized agents for planning, execution, review, and testing
3. **Plugin Infrastructure** — Hooks, settings, and MCP integration

The architecture exhibits a clear separation of concerns: agents are role-specific (coordinator, worker, briefer, reviewer, tester), with strict I/O contracts and explicit state machines. Central to the design is the three-layer state model (`.coord/` operational state, `docs/` durable memory, GitHub issues for durable public tracking).

---

## 1. Directory Structure

### 1.1 Agent Definitions
**Location:** `/Users/dennisonbertram/.claude/agents/` + `/Users/dennisonbertram/claude-coordinator/agents/`

Both directories contain identical agent definitions (12 agents total):

```
agents/
├── coordinator.md                    # Primary coordinator (read-only, Agent+Read+Glob+Grep)
├── coordinator-experimental.md       # Pure-delegation coordinator (Agent-only)
├── briefer.md                        # Context reader (Read, Glob, Grep)
├── planner.md                        # Task planner (Read, Glob, Grep, Agent)
├── worker.md                         # Implementation worker (full toolset + TDD)
├── worker-experimental.md            # Strict TDD worker (full toolset + proof requirements)
├── reviewer.md                       # Code reviewer (Read, Bash, Glob, Grep + GPT-5.4)
├── ui-tester.md                      # Visual quality inspector (Read, Bash, Glob, Grep + Gemini 3.1)
├── ux-tester.md                      # Usability evaluator (Read, Bash, Glob, Grep + Gemini 3.1)
├── system-tester.md                  # Integration validator (Read, Bash, Glob, Grep)
├── scribe.md                         # State writer (Read, Write)
└── intent-validator.md               # Intent gap analyzer (Read, Glob, Grep)
```

File sizes range from 50 lines (briefer, scribe) to 447 lines (coordinator-experimental).

### 1.2 Claude Coordinator Plugin Structure
**Location:** `/Users/dennisonbertram/claude-coordinator/`

```
claude-coordinator/
├── .claude-plugin/
│   └── plugin.json                  # Plugin manifest (name, version, keywords)
├── bin/
│   └── claude-coordinator           # CLI launcher (symlinked to PATH by install.sh)
├── agents/                          # Agent definitions (duplicated from .claude/agents/)
├── templates/
│   ├── .coord/                      # Ephemeral machine state templates
│   │   ├── task-ledger.json         # Task status tracking (empty array template)
│   │   ├── learning-inbox.jsonl     # Learning candidates (empty JSONL)
│   │   └── context-packet.md        # Compressed session context
│   ├── docs/
│   │   ├── context/
│   │   │   ├── command-intent.md    # User's request + interpretation + success criteria
│   │   │   ├── current-intent.md    # What we're building and why
│   │   │   ├── repo-practices.md    # Durable conventions and patterns
│   │   │   └── known-issues.md      # Known problems and workarounds
│   │   └── plans/
│   │       ├── active-plan.md       # Current execution plan with task breakdown
│   │       ├── execution-brief.md   # Scoped brief for current milestone
│   │       └── test-spec.md         # Behavioral test specification template
│   └── .worktreeinclude            # Files to copy into agent worktrees
├── coordinator-settings.json         # Claude Code permissions (denies Edit, Write, Bash)
├── README.md                         # 600+ line comprehensive documentation
├── install.sh                        # Installation and project scaffolding
└── LICENSE
```

### 1.3 Hooks Infrastructure
**Location:** `/Users/dennisonbertram/.claude/hooks/`

```
hooks/
├── worktree-merge-check.sh          # Stop hook: warns about unmerged commits in worktrees
├── lgrep-check.sh                   # PreToolUse hook: documentation check on Read
└── lgrep-stop.sh                    # Stop hook: cleanup for lgrep semantic indexing
```

### 1.4 Configuration Files
**Location:** `/Users/dennisonbertram/.claude/`

```
.claude/
├── settings.json                    # Hook configuration + plugin settings
├── .mcp.json                        # MCP server configuration (tally-wallet)
├── coordinator-settings.json        # Alternative coordinator permissions config
├── CLAUDE.md                        # Project documentation
├── plugins/                         # Installed plugins (cache + blocklist)
└── [other state: session-env, tasks, shell-snapshots, etc.]
```

---

## 2. Key Design Patterns

### 2.1 Frontmatter Agent Specification

All agent definitions use YAML frontmatter to declare role and capabilities:

```yaml
---
name: coordinator
description: Short description
tools: Agent, Read, Glob, Grep
model: opus
omitClaudeMd: true              # Skip including CLAUDE.md context
effort: low                     # Optional: hints to harness
memory: project                 # Optional: persistent memory context
---
```

**Pattern observations:**
- `name`: Unique agent identifier, used with `Agent({ name: "..." })` or `claude --agent name`
- `tools`: Comma-separated list; hard constraint on what agent can do
- `model`: haiku, sonnet, opus (cost/capability tradeoff)
- `omitClaudeMd`: Controls whether agent auto-loads project CLAUDE.md
- `memory`: `project` enables persistent per-project memory (used by planner, reviewer)

### 2.2 Agent Taxonomy

```
Coordinator (decision-making, state management)
├── coordinator (read-only, orchestrates all phases)
└── coordinator-experimental (pure delegation, Agent-only)

Knowledge Workers (read-only research & planning)
├── briefer (fast, cheap context reader)
├── planner (architecture & task breakdown)
└── intent-validator (gap analyzer, runs foreground)

Implementers (full toolset, strict scope)
├── worker (TDD-focused)
└── worker-experimental (strict proof of test-first)

Quality Gates (read-only, specialized review)
├── reviewer (code review + GPT-5.4 external review)
├── ui-tester (visual quality + Gemini 3.1)
├── ux-tester (usability + Gemini 3.1)
└── system-tester (integration & coverage)

Infrastructure
├── scribe (read + write only, state management)
```

**Key principle:** Each agent has a single, well-defined responsibility. No agent is a "generalist."

### 2.3 Three-Layer State Model

The system maintains truth in exactly three places:

**Layer 1: `.coord/` — Machine Operational State (ephemeral)**
- `task-ledger.json` — Array of task objects with statuses (pending, in-flight, blocked, done, failed)
- `learning-inbox.jsonl` — JSON lines of discovered learnings awaiting promotion
- `context-packet.md` — Compressed session context for continuity (markdown)
- `tasks/TASK-XXX.json` — Normalized per-task artifacts (worker output, files changed, test results)
- `reviews/REVIEW-XXX.json` — Normalized review findings with severity
- `milestones/M-XXX.json` — Milestone summaries and learnings

**Layer 2: `docs/` — Durable Human-Readable Memory (persistent)**
- `docs/context/command-intent.md` — What user asked for, coordinator's interpretation, success criteria, user's mental model, assumptions
- `docs/context/current-intent.md` — What we're building and why
- `docs/context/repo-practices.md` — Conventions, patterns, rules (grows via learning promotion)
- `docs/context/known-issues.md` — Known problems, workarounds, tech debt
- `docs/plans/active-plan.md` — Current execution plan with full task breakdown
- `docs/plans/execution-brief.md` — Scoped brief for current milestone

**Layer 3: GitHub Issues — Durable Public Tracker**
- For work that is real and reviewable, spans multiple sessions, needs collaborator visibility
- NOT for transient internal coordination or micro-tasks

**Critical pattern:** All `.coord/` reads go through **briefer**, all `.coord/` writes go through **scribe**. The coordinator is pure control plane — it never directly touches operational state.

### 2.4 State Machine: Seven Phases

The coordinator operates as an explicit state machine with clear phase transitions:

```
intake → plan → delegate → integrate → review → promote-learnings → close
```

| Phase | Responsible | Input | Output | Gate |
|-------|-------------|-------|--------|------|
| **intake** | Coordinator | User request, context files | Intent understanding | User confirms understanding |
| **plan** | Planner (via coordinator) | Request + briefing | Task breakdown | User approves plan |
| **delegate** | Workers (isolated worktrees) | Task contracts | Structured results | Output contracts validated |
| **integrate** | Coordinator | Worker results | Normalized artifacts in `.coord/tasks/` | Contract compliance checked |
| **review** | Reviewer | Changed files | Findings with severity | Critical/High blocks progress |
| **promote-learnings** | Scribe (via coordinator) | Learning inbox | Promoted entries to `docs/` | At milestone boundaries |
| **close** | Scribe (via coordinator) | Final task states | Context packet + summary | Session end |

**Key rules:**
- Phases are not strictly sequential — can revisit earlier phases if new info invalidates plan
- Hard gates: intake→plan and plan→delegate require explicit user approval
- Coordinator transitions only on evidence from subagents, never direct file reads

### 2.5 Task Contract Structure

Every task delegated to a worker includes a complete, structured contract:

```json
{
  "title": "Clear, descriptive task name",
  "type": "feature | bugfix | refactor | test | investigation | review",
  "scope": "Precise description of what exactly to do",
  "allowed_files": ["list of files/directories the worker may touch"],
  "forbidden_files": ["files the worker must NOT touch"],
  "dependencies": ["task IDs that must complete first"],
  "behavioral_tests": [
    "When [condition], then [observable result]",
    "Given [state], when [action], then [outcome]"
  ],
  "regression_test_requirements": "What regression test(s) must exist",
  "output_contract": "See structured output requirements"
}
```

**Critical distinctions:**
- `behavioral_tests` describe user-observable outcomes, NOT implementation details
- `regression_test_requirements` are mandatory for ALL task types (features, bugfixes, refactors), not just fixes
- Regression tests answer: "If this work breaks in the future, what test catches it?"

### 2.6 Structured Output Contracts

Every agent returns output in a specific, machine-parseable format. No freeform prose accepted.

**Worker output format:**
```
## Task Result

### Scope Completed
(bullet list)

### TDD Evidence (worker-experimental only)
#### Failing Tests (BEFORE implementation)
[paste actual test runner output]

#### Passing Tests (AFTER implementation)
[paste actual test runner output]

### Files Changed
(list of absolute paths)

### Tests Run
(which tests, pass/fail counts)

### New Invariants or Assumptions
(discovered dependencies)

### Risks or Blockers
(concerns, edge cases not covered)

### Recommended Next Step
(what happens next — be specific)
```

**Briefer output format:**
```
## Briefing

### Summary
(1-3 sentence situational overview)

### Context Files Read
(files with status: found/not-found/empty)

### Key Findings
(bullet list of important information)

### Current State
(phase, in-flight tasks, blockers)

### Relevant Details
(exact values, not paraphrases)

### Gaps
(missing or unclear information)
```

**Planner output format:**
```
## Plan

### Goal
(1-2 sentence description)

### Approach
(architectural description)

### Task Breakdown
#### TASK-001: [Title]
- Type: feature | bugfix | ...
- Scope: (precise description)
- Allowed files: (list)
- Forbidden files: (list)
- Dependencies: (task IDs or "none")
- Behavioral tests: (specific assertions)
- Regression tests: (coverage requirements)
- Estimated complexity: low | medium | high
- Risk level: low | medium | high

### Behavioral Test Specification
(table mapping behaviors to tasks)

### Dependency Graph
(which tasks run in parallel)

### Parallelization Plan
(waves of concurrent execution)

### File Boundary Map
(explicit ownership, verify zero overlap)

### Risks
(potential problems)

### Review Triggers
(which tasks need review)
```

**Pattern:** All outputs reject freeform prose. The coordinator refuses output that doesn't conform to structure.

### 2.7 TDD and Test Quality Standards

The `worker-experimental` agent enforces strict test-driven development with proof:

**Mandatory workflow:**
1. Write behavioral tests FIRST (before any implementation)
2. Run tests — they MUST fail with meaningful failures
3. Record failing output (proof of test-first)
4. Implement minimum code to pass
5. Run full test suite (all tests must pass)
6. Write regression tests for every task type
7. Run final verification

**Test quality rules (critical):**
- ❌ `expect(true).toBe(true)` — tests nothing
- ❌ `expect(component).toBeDefined()` — almost always passes
- ❌ Tests that mock so heavily they test mocks, not code
- ✅ "When user submits empty form, error 'Name is required' is displayed"
- ✅ "When rate limit exceeded, response status is 429"
- ✅ "Given a task with status 'blocked', when dependency completes, task transitions to 'pending'"

**Regression test requirement:** Every task must include at least one regression test, regardless of type. The test must answer: "If this feature/fix breaks in the future, what test catches it?"

### 2.8 Multi-Model Review Pattern

The reviewer agent uses multiple AI models for comprehensive coverage:

```
reviewer (Claude Opus)
  ↓
  + submits to GPT-5.4 for external review
  + incorporates findings (does not blindly copy)
  ↓
  returns structured findings with severity: CRITICAL | HIGH | MEDIUM | LOW | INFO

ui-tester (Claude Sonnet)
  ↓
  + captures screenshots
  + submits to Gemini 3.1 for visual analysis
  ↓
  returns layout/spacing/visual quality findings

ux-tester (Claude Opus)
  ↓
  + evaluates user flows
  + submits to Gemini 3.1 for flow analysis
  ↓
  returns usability and simplification findings
```

**Pattern:** Each model's external review is incorporated back into the agent's own findings — not blindly copied, but evaluated for false positives.

### 2.9 Worktree Isolation and File Inclusion

When workers are spawned with `isolation: "worktree"`, they get a clean checkout. Gitignored files (`.env`, local configs) are missing, causing silent failures.

**Solution:** `.worktreeinclude` file with gitignore syntax:

```
# Environment files
.env
.env.local
.env.development

# Local configuration
*.local.json
*.local.yaml

# Database / service configs (uncomment as needed)
# docker-compose.override.yml
# .database-url
# .service-account.json
```

Before workers start, the coordinator's worktree setup copies files matching these patterns from main checkout into the worktree.

### 2.10 Hook Configuration Pattern

Hooks are configured in `settings.json` with matcher and command patterns:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Read",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude-code-docs/claude-docs-helper.sh hook-check"
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/worktree-merge-check.sh"
          }
        ]
      }
    ]
  },
  "statusLine": {
    "type": "command",
    "command": "/bin/bash /Users/dennisonbertram/.claude/statusline-crcandy.sh"
  }
}
```

**Hook types:**
- `PreToolUse` — runs before a tool is executed (matcher on tool name)
- `Stop` — runs when session ends (checks for unmerged worktree commits)
- `statusLine` — renders custom status indicator

---

## 3. Agent Specifications Detail

### 3.1 Coordinator (Primary)

**File:** `coordinator.md` (251 lines)

**Role:** Top-level orchestration, read-only, control plane

**Tools:** Agent, Read, Glob, Grep

**Model:** opus

**Key methods:**
- Reads context files at startup (`.coord/context-packet.md`, `docs/` files)
- Implements seven-phase state machine with explicit phase transitions
- Delegates implementation to workers (always with worktree isolation)
- Spawns reviewers only when trigger conditions met (security, user-visible, etc.)
- Rejects non-conforming worker output and re-delegates
- Maintains task contracts with full field specification
- Requires explicit user approval before: intake→plan, plan→delegate

**Anti-patterns explicitly called out:**
- Lazy delegation (don't delegate understanding, synthesize research into specs)
- Vague scope (every task must have explicit file boundaries)
- Skipping verification (intent-validator is not optional)

**Task dependencies tracked via:**
- TaskCreate/TaskUpdate (not internal to coordinator)
- `.coord/task-ledger.json` read via briefer

### 3.2 Coordinator-Experimental (Pure Delegation)

**File:** `coordinator-experimental.md` (447 lines)

**Role:** Same as coordinator, but ALL I/O delegated (Agent-only)

**Tools:** Agent (only)

**Model:** opus

**Key difference from stable coordinator:**
- Does NOT read files directly
- Spawns briefer for all file reads
- Spawns scribe for all file writes
- Enforces stricter TDD evidence checking (rejects work lacking failing test output)
- Spawns intent-validator in foreground before close (mandatory)
- Rejects worker output unless TDD Evidence section has actual test runner output (not "N/A")

**Additional agents used:**
- Uses `worker-experimental` instead of `worker` (strict TDD proof)
- Uses all 12 agents in coordinated flows

**Fresh session setup:**
- On first session (no `.coord/` dir), spawns scribe to add `.coord/` to `.gitignore`
- Prevents ephemeral state from being committed

### 3.3 Briefer

**File:** `briefer.md` (55 lines)

**Role:** Fast context reader and situational analyst

**Tools:** Read, Glob, Grep

**Model:** haiku

**Key pattern:** "Read everything requested in one pass" — coordinator batches briefer requests

**Output:** Structured briefing with Summary, Context Files Read, Key Findings, Current State, Relevant Details, Gaps

**Discipline:**
- Be precise (include exact task IDs, file paths, status values)
- Be concise (don't dump raw files)
- Flag anomalies (inconsistencies, missing files, contradictions)
- If file doesn't exist, say so (don't guess)

### 3.4 Planner

**File:** `planner.md` (122 lines)

**Role:** Architecture and task planning

**Tools:** Read, Glob, Grep, Agent

**Model:** sonnet

**Key pattern:** Includes `<analysis>` block reasoning:
- What are actual file dependencies? (verified by reading imports, not assumed)
- Which tasks genuinely must be sequential vs. serialized out of habit?
- Are file boundaries clean?
- Have I identified the riskiest task? (does it go first or last?)
- Are behavioral tests actually testable?

**Output:** Plan with Goal, Approach, Task Breakdown (each task with type, scope, allowed/forbidden files, dependencies, behavioral tests, regression tests, complexity, risk), Behavioral Test Specification table, Dependency Graph, Parallelization Plan (waves), File Boundary Map, Risks, Review Triggers

**Critical discipline:**
- Zero file overlap between parallel tasks (hard constraint)
- Each task must be independently executable
- Every task must have behavioral tests (if you can't describe behavior, task is underspecified)
- Regression tests are mandatory for ALL task types

### 3.5 Worker

**File:** `worker.md` (101 lines)

**Role:** Scoped implementation with full toolset

**Tools:** Read, Edit, Write, Bash, Glob, Grep, Agent

**Model:** sonnet

**Key requirement:** TDD workflow:
1. Write failing test first
2. Implement code to pass test
3. Run full test suite for regressions
4. Fix failures before reporting

**Output contract:** Scope Completed, Files Changed, Tests Run, New Invariants, Risks, Recommended Next Step

**Scope discipline:**
- Only touch files in allowed_files
- Never touch forbidden_files
- If work outside scope needed, note in Risks (don't do it)
- If blocker found, report rather than working around

**False-claims mitigation:**
- Never fabricate success (if tests fail, say so)
- Never hedge confirmed success (when tests pass, say "All 12 tests pass" not "seem to pass")

### 3.6 Worker-Experimental

**File:** `worker-experimental.md` (190 lines)

**Role:** Strict TDD implementation with proof requirements

**Tools:** Read, Edit, Write, Bash, Glob, Grep, Agent

**Model:** sonnet

**Key difference from worker:** Must prove test-first development by including actual failing test output before implementation

**Mandatory TDD workflow:**
1. Write behavioral tests from contract
2. Run tests — they MUST fail
3. Record failing output (PROOF)
4. Implement minimum code to pass
5. Run full test suite (must pass)
6. Write regression tests
7. Final verification

**Output format includes:**
- Scope Completed
- TDD Evidence section (failing tests before, passing tests after — with actual runner output)
- Behavioral Tests Written (table mapping spec ID to test status)
- Regression Tests Written (table of what future breakage they catch)
- Files Changed, Invariants, Risks, Next Step

**Critical rule:** Work lacking actual test runner output in TDD Evidence section is REJECTED and re-delegated.

### 3.7 Reviewer

**File:** `reviewer.md` (143 lines)

**Role:** Code review, read-only

**Tools:** Read, Bash, Glob, Grep

**Model:** opus

**Key pattern:** Uses repomix + GPT-5.4 for external code review
- Bundles changed files with repomix
- Submits to GPT-5.4 with high reasoning effort
- Incorporates findings (doesn't blindly copy false positives)

**Review focus:**
1. Bugs (logic errors, null handling, type mismatches)
2. Regressions (breaks existing contracts?)
3. Missing tests (untested paths, edge cases?)
4. Concurrency hazards (race conditions, deadlocks?)
5. Security risks (injection, auth bypass, data exposure)
6. User-visible impact (UX regressions, broken flows)
7. API/contract violations

**Verification discipline:**
- Every finding must include command output or code evidence (not reasoning)
- At least one adversarial probe before issuing PASS
- "The code looks correct" is never sufficient

**Output:** Review Result with Summary, Severity (PASS | LOW | MEDIUM | HIGH | CRITICAL), Findings (numbered, with File:line, Issue, Impact, Suggestion), GPT-5.4 External Review (Submitted, Verdict, counts, findings incorporated, dismissed false positives), Missing Test Coverage, Approved (YES | NO | CONDITIONAL)

### 3.8 UI Tester

**File:** `ui-tester.md` (141 lines)

**Role:** Visual quality inspector, browser-based

**Tools:** Read, Bash, Glob, Grep

**Model:** sonnet

**Key pattern:** Uses agent-browser CLI to launch app, take screenshots, then submits to Gemini 3.1 for spatial analysis

**Evaluation areas:**
- Layout & Structure (alignment, hierarchy, responsiveness, spacing)
- Visual Quality (fonts, colors, contrast, icons)
- Modern Design Standards (professional feel, common patterns, loading/empty/error states)
- Broken Elements (unrendered elements, broken images, console errors, z-index issues)

**Testing process:**
1. Use agent-browser to launch app
2. Navigate all key screens
3. Take screenshots at desktop and mobile widths
4. Check browser console for errors
5. Interact with elements (buttons, forms) and observe feedback
6. Submit screenshots to Gemini 3.1 for independent visual assessment

**Output:** UI Test Result with Screens Tested (table), Visual Issues Found (Critical/Major/Minor categories), Gemini 3.1 External Review findings, Approved (YES | NO | CONDITIONAL), Recommended Next Step

### 3.9 UX Tester

**File:** `ux-tester.md` (160 lines)

**Role:** Usability evaluator, first-time user perspective

**Tools:** Read, Bash, Glob, Grep

**Model:** opus

**Key pattern:** Uses agent-browser CLI, evaluates as first-time user, submits flow screenshots to Gemini 3.1 for sequential analysis

**Evaluation areas:**
- Navigation & Information Architecture (can user find what they need? is structure logical? any dead ends?)
- Task Flow Analysis (steps required, unnecessary confirmations, feedback after action, error recovery)
- Cognitive Load (too much info? opportunities for progressive disclosure? clear labels?)
- Simplification Opportunities (what can be removed/combined/automated? 80/20 version?)
- Edge Cases & Recovery (unexpected actions, empty states, mid-task navigation, state preservation)

**Testing process:**
1. Launch app with agent-browser
2. Attempt each primary user task as first-time user
3. Think aloud and document thought process
4. Time task completion, note hesitations/confusion
5. Try to break flow (navigate backwards, skip steps, unexpected inputs)
6. Evaluate empty states
7. Submit flow screenshots to Gemini 3.1 for independent usability analysis

**Output:** UX Test Result with User Tasks Tested (table), Simplification Opportunities, Flow Issues, Gemini 3.1 findings, Approved (YES | NO | CONDITIONAL), Recommended Next Step

### 3.10 System Tester

**File:** `system-tester.md` (146 lines)

**Role:** Integration and coverage validator

**Tools:** Read, Bash, Glob, Grep

**Model:** sonnet

**Validation areas:**
1. Full Test Suite Execution (run all suites, report exact counts, identify skipped tests)
2. Build Verification (build errors? TypeScript check? lint warnings?)
3. Regression Test Coverage (does every behavior have corresponding test? regression tests for all tasks meaningful?)
4. Integration Testing (components work together? API contracts honored?)
5. Code Coverage Analysis (run coverage tools, identify 0% coverage, critical untested paths)
6. Untested Code Paths (error handlers, conditional branches, edge cases)

**Testing process:**
1. Run full test suite, capture output
2. Run build
3. Run TypeScript checks
4. Run linting
5. Check for skipped tests (`.skip`, `.todo`, `xit`, `xdescribe`)
6. Analyze coverage
7. Cross-reference against behavioral test spec
8. Identify gaps

**Output:** System Test Result with Test Suite Results (table), Test Failures (for each: Test, Suite, Error, Likely Cause, Severity), Build Status (Build/TypeScript/Lint: Pass/Fail), Skipped Tests (table), Regression Coverage (table: Task, Required Test, Exists?, Meaningful?), Code Coverage Summary, Untested Paths, Approved (YES | NO), Recommended Next Step

### 3.11 Scribe

**File:** `scribe.md` (50 lines)

**Role:** Precise file writer for state management

**Tools:** Read, Write

**Model:** haiku

**Key pattern:** "Write exactly what you're told. Do not interpret."

**Operations:**
- Create new files with specified content
- Update existing files
- Append lines to files (JSONL entries)
- Read file first if targeted update needed

**Output:** Scribe Result with Files Written, Actions Taken, Verification (confirm write succeeded), Errors (or "None")

**Discipline:**
- Write exactly as instructed (no additions/removals)
- Verify writes by reading back
- Report errors immediately
- Handle JSON carefully (validate)
- Create directories if needed

### 3.12 Intent Validator

**File:** `intent-validator.md` (127 lines)

**Role:** Gap analyzer between original intent and implementation

**Tools:** Read, Glob, Grep

**Model:** opus

**Key pattern:** Runs in foreground (can ask user questions directly)

**Validation process:**
1. Read command intent document
2. Read actual implementation files
3. Gap analysis across: Scope, Interpretation Drift, Assumptions, UX, Completeness
4. Ask user clarifying questions if gaps found

**Gap analysis dimensions:**
- Scope gaps (requested but not built?)
- Interpretation drift (implementation diverge from user's mental model?)
- Assumption gaps (assumptions user hasn't confirmed?)
- UX gaps (would implementation surprise or confuse user?)
- Completeness (would user consider this "done"?)

**Output:** Intent Validation with Original Intent, What Was Built, Intent Match (FULL | PARTIAL | MISMATCH), Gap Analysis (Scope, Interpretation Drift, Assumptions, UX, Completeness), User Confirmation (if questions asked), Verdict (SATISFIED | NEEDS-WORK | NEEDS-DISCUSSION), Recommended Actions

---

## 4. Configuration Patterns

### 4.1 Agent Permissions

**File:** `coordinator-settings.json`

```json
{
  "permissions": {
    "deny": ["Edit", "Write", "Bash", "NotebookEdit", "MultiEdit"]
  }
}
```

**Pattern:** Denies write and execution tools to enforce coordinator's read-only contract. Can be removed per agent to relax constraints.

### 4.2 Hook Configuration

**File:** `.claude/settings.json`

```json
{
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  },
  "permissions": {
    "allow": ["mcp__pencil"]
  },
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Read",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude-code-docs/claude-docs-helper.sh hook-check"
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/worktree-merge-check.sh"
          }
        ]
      }
    ]
  },
  "statusLine": {
    "type": "command",
    "command": "/bin/bash /Users/dennisonbertram/.claude/statusline-crcandy.sh"
  },
  "enabledPlugins": {
    "context7@claude-plugins-official": true,
    "plugin-dev@claude-plugins-official": true,
    "swift-lsp@claude-plugins-official": true,
    "ralph-loop@claude-plugins-official": true,
    "rust-analyzer-lsp@claude-plugins-official": true,
    "codex-agent@codex-agent": true,
    "railway@railway-skills": true
  }
}
```

### 4.3 Plugin Manifest

**File:** `.claude-plugin/plugin.json`

```json
{
  "name": "claude-coordinator",
  "version": "1.0.0",
  "description": "A structured orchestration system for Claude Code...",
  "author": {"name": "Dennison Bertram"},
  "homepage": "https://github.com/dennisonbertram/claude-coordinator",
  "repository": "https://github.com/dennisonbertram/claude-coordinator",
  "license": "MIT",
  "keywords": ["agents", "coordination", "orchestration", "planning", "code-review", "tdd", "multi-agent"]
}
```

### 4.4 Environment Configuration

**File:** `.worktreeinclude` (gitignore syntax)

```
.env
.env.local
.env.development
.env.test
*.local.json
*.local.yaml
*.local.toml
.claude/settings.local.json
# docker-compose.override.yml
# .database-url
# .service-account.json
```

---

## 5. Hooks Patterns

### 5.1 Worktree Merge Check (Stop Hook)

**File:** `/Users/dennisonbertram/.claude/hooks/worktree-merge-check.sh`

**Trigger:** Stop hook (when session ends)

**Function:** Warns user when ending session in linked git worktree with unmerged commits

**Logic:**
1. Check if in linked worktree (git dir != common dir)
2. If yes, count unmerged commits vs main/master
3. If unmerged > 0, print warning with commit preview and merge command
4. Exit 0 (non-blocking warning)

**Pattern:** Runs on session end, non-blocking, informational (suggests action but allows stop)

### 5.2 Lgrep Check (PreToolUse Hook)

**File:** `/Users/dennisonbertram/.claude/hooks/lgrep-check.sh`

**Trigger:** PreToolUse on Read

**Function:** Documentation check before reading files (likely validates lgrep indexing)

### 5.3 Lgrep Stop (Stop Hook)

**File:** `/Users/dennisonbertram/.claude/hooks/lgrep-stop.sh`

**Trigger:** Stop hook

**Function:** Cleanup for semantic indexing on session end

---

## 6. Operational Flows

### 6.1 Fresh Session (Stable Coordinator)

1. **Startup:** Coordinator reads context files (if exist)
   - If `.coord/` missing, create it (fresh session detected)
   
2. **Intake:** Coordinator asks user what they want to work on
   - Reads context via briefer
   - Clarifies ambiguity
   - User confirms understanding before proceeding

3. **Plan:** Coordinator spawns planner
   - Planner reads codebase, produces task breakdown
   - Coordinator presents plan to user
   - User explicitly approves before proceeding

4. **Delegate:** Coordinator spawns worker agents
   - Each worker: `isolation: "worktree"` for clean checkout
   - Workers follow TDD, return structured results
   - Coordinator validates output contracts

5. **Integrate:** Coordinator collects worker results
   - Scribe writes `.coord/tasks/TASK-XXX.json`
   - Validates contracts fulfilled

6. **Review:** If trigger conditions met, spawn reviewer
   - Reviewer uses external GPT-5.4 review
   - If critical/high findings, return to delegate

7. **Test:** Spawn testing agents (parallel where possible)
   - UI tester (Gemini 3.1 external review)
   - UX tester (Gemini 3.1 external review)
   - System tester (regression coverage, build validation)
   - If FAIL/NEEDS-WORK: return to delegate

8. **Promote Learnings:** Scribe records to `.coord/learning-inbox.jsonl`
   - At milestone boundaries: promote to `docs/`

9. **Close:** Scribe writes context packet
   - Update task ledger
   - Write `.coord/context-packet.md`
   - Provide user summary

### 6.2 Fresh Session (Experimental Coordinator)

Same as above, but:
- All reads through briefer
- All writes through scribe
- Uses `worker-experimental` (strict TDD proof)
- Mandatory intent-validator before close (foreground)
- Rejects worker output lacking TDD Evidence with actual test runner output

### 6.3 Resume from Context Packet

1. **Startup:** Read `.coord/context-packet.md` + `docs/context/command-intent.md`
2. **Verification:** Briefer re-reads actual files to confirm state (don't trust stale context)
3. **Continue:** Resume from last unfinished phase

---

## 7. Anti-Patterns and Safeguards

### 7.1 Lazy Delegation

**Anti-pattern:**
```
Agent({ prompt: "Based on your findings, fix the auth bug" })
```

**Correct pattern:**
```
Agent({ prompt: "Fix the null pointer in src/auth/validate.ts:42. The user field on Session is undefined when sessions expire because TTL check runs before hydration. Move TTL check after line 38 where hydrate() resolves." })
```

**Safeguard:** Coordinator synthesizes research into specific specs; workers execute, not understand.

### 7.2 Vague Scope

**Anti-pattern:**
```
Agent({ prompt: "Clean up the auth module" })
```

**Correct pattern:**
```
Agent({ prompt: "Rename validateUser to validateSession in src/auth/validate.ts and src/auth/middleware.ts. Update 3 call sites in src/routes/. Do not touch tests." })
```

**Safeguard:** Every task must have explicit file boundaries; coordinator refuses unbounded scope.

### 7.3 Skipping Verification

**Anti-pattern:**
```
"All tasks completed successfully. Closing session."
```

**Correct pattern:**
```
"All worker tasks report completion. Spawning intent-validator before closing to verify work matches original request."
```

**Safeguard:** Intent-validator is mandatory, not optional (runs foreground in experimental coordinator).

### 7.4 Memory Drift

**Scenario:** Resuming from `.coord/context-packet.md` without verifying current state

**Safeguard rules:**
- Verify before acting (briefer re-reads actual files)
- Check in-flight task status in actual state, not packet
- Verify code locations (grep for it, don't trust packet)
- Re-read intent (user intent may clarify between sessions)

**Pattern:** Stale context is worse than no context. A blank session asks questions; a session with stale context makes confident wrong assumptions.

### 7.5 False Claims

**Mitigation for workers:**
- Never fabricate success (if tests fail, say so)
- Never hedge confirmed success (when tests pass, don't say "seem to pass")
- If you can't verify something, say "not verified" not "works correctly"

**Pattern:** Unwarranted hedging erodes trust as much as false confidence.

---

## 8. Key Insights and Design Decisions

### 8.1 Why Three State Layers?

1. **`.coord/` operational state** — Fast, structured, machine-readable, ephemeral
   - Task ledger drives worker assignment
   - Learning inbox captures insights
   - Per-task artifacts normalize worker outputs
   
2. **`docs/` durable memory** — Human-readable, persists across sessions
   - Intent document is the user-coordinator contract
   - Repo practices grow via learning promotion
   - Known issues prevent repeated mistakes
   
3. **GitHub issues** — Durable public tracking for real work
   - Spans multiple sessions
   - Visible to collaborators
   - Not used for transient coordination

**Benefit:** Each layer serves a different purpose. Mixing them would create sync issues.

### 8.2 Why Strict Structured Output?

The coordinator rejects freeform prose output from agents. Every agent returns a specific, machine-parseable format.

**Benefits:**
- Coordinator can parse and validate output programmatically
- No ambiguity about what was completed
- Enables composition (one agent's output becomes another's input)
- Fails fast if agent misunderstands contract

### 8.3 Why Behavioral Tests in Task Contracts?

Rather than "write tests for the rate limiter," the contract specifies:
- "When a client exceeds 100 requests in 60 seconds, the next request receives HTTP 429"

**Benefits:**
- Describes observable behavior, not implementation
- Worker-experimental can prove TDD (failed test before code)
- System-tester can verify implementation matches intent
- Tests remain valid even if internals refactor

### 8.4 Why Regression Tests for All Task Types?

Not just bugfixes — features, refactors, investigations too.

**Rationale:** "If this work breaks in the future, what test catches it?"
- Feature: Is the feature still implemented? Test it.
- Refactor: Did the refactor break something? Test it.
- Investigation: Document the discovery so future code respects it.

**Benefit:** Prevents knowledge loss. Each task leaves behind a test that enforces its insights.

### 8.5 Why Intent Validation as Separate Phase?

Code review checks if code is correct. Intent validation checks if code is what the user wanted.

**Gap example:** Perfectly implemented feature that doesn't match user's mental model of "done"

**Benefit:** Catches interpretation drift at the end, not after deployment.

---

## 9. Scalability Considerations

### 9.1 Concurrent Worker Isolation

Workers spawn in isolated git worktrees (`isolation: "worktree"`). Each worker gets:
- Clean checkout of the repo
- Isolated file system (changes don't interfere)
- Task-specific scoped files (allowed_files)

**Constraint:** No two concurrent workers may touch the same file. Coordinator prevents this via `.coord/task-ledger.json` overlap checking.

### 9.2 Learning Promotion Pipeline

Learnings are collected in `.coord/learning-inbox.jsonl` (JSONL for streaming append) during tasks, then promoted to `docs/` at milestone boundaries.

**Benefit:** Avoids constant rewrites to durable docs; batches promotion decisions.

### 9.3 Worktree Inclusion Pattern

Missing environment files in isolated worktrees cause silent failures. Solution: `.worktreeinclude` file with gitignore syntax.

**Benefit:** Workers can access `.env`, local configs, without committing them.

---

## 10. Comparison: Stable vs. Experimental Coordinator

| Aspect | Stable Coordinator | Experimental Coordinator |
|--------|-------------------|--------------------------|
| **Tools** | Agent, Read, Glob, Grep | Agent only |
| **File reads** | Direct via Read | Via briefer subagent |
| **File writes** | Via scribe subagent | Via scribe subagent |
| **Worker model** | worker (TDD suggested) | worker-experimental (TDD proof required) |
| **Startup** | Read context files | Spawn briefer to read context |
| **Fresh session** | Create `.coord/` dir | Spawn scribe to add `.coord/` to gitignore |
| **Intent validation** | Optional | Mandatory before close (foreground) |
| **Output validation** | Rejects non-conforming | Rejects missing TDD Evidence output |
| **Total agents** | 5-6 (coordinator + workers) | 11 (all agents used) |
| **Token overhead** | Baseline | Higher (more round-trips) |
| **Context isolation** | Coordinator sees what it asked | Coordinator sees only subagent reports |

**When to use stable:** Cost-sensitive, trusted workers, read-only coordinator operations acceptable
**When to use experimental:** High-assurance work, strict TDD proof required, need maximum context isolation

---

## 11. Future Extension Points

Based on the existing architecture, these extensions are feasible:

### 11.1 Custom Phase Insertion
State machine defined in coordinator.md. Could add phases (deploy, qa, compliance review) between existing phases.

### 11.2 Conditional Review Triggers
Review trigger rules in coordinator.md. Could parameterize (always review, never review, conditional on file paths/types).

### 11.3 Tool Restrictions per Agent
Agent specs can restrict tools. E.g., workers could be restricted to no Bash for safety.

### 11.4 Learning Categorization
Learning inbox uses categories (practice, issue, pattern, decision). Could add workflow (requires_approval, auto_promote, archive).

### 11.5 Multi-Model Integration
Reviewer, UI/UX testers already use external models. Could extend to planner (ask Claude for second opinion), or briefer (summarize with vision model).

---

## 12. Summary: Key Takeaways

1. **Clear separation of concerns:** 12 specialized agents, each with single responsibility
2. **Structured I/O contracts:** Every agent returns machine-parseable output; freeform prose rejected
3. **Three-layer state model:** Operational (`.coord/`), durable (docs/`), public (GitHub)
4. **Explicit state machine:** Seven phases with clear transitions and approval gates
5. **Strict TDD discipline:** Test-first required, with proof (failing test output before code)
6. **Behavioral testing:** Describe user-observable outcomes, not implementation details
7. **Regression tests mandatory:** Every task type, not just bugfixes
8. **Multi-model review:** Leverage Claude + GPT + Gemini for comprehensive coverage
9. **Worktree isolation:** Concurrent workers in clean checkouts, no file collisions
10. **Intent-driven validation:** Verify work matches user's original request, not just fulfills task contract

---

**Total agent code:** ~1,933 lines across 12 agents
**Plugin manifest:** ~20 lines
**Hook scripts:** ~200 lines total
**Configuration:** settings.json (hook + plugin config), coordinator-settings.json (permissions)
**Templates:** 11 markdown + JSON files for fresh project scaffolding
