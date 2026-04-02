# Context-Preserving Agent Operating System

## Purpose

This document describes a practical operating system for long-running coding agents. The goal is not just to make agents productive in a single burst. The goal is to make them reliable over long sessions, across resumptions, across delegation boundaries, and across many tasks without losing the thread.

The system prioritizes:

- preserving context over long runs
- delegating work without fragmenting ownership
- compounding learnings instead of rediscovering them
- efficiency in token use, tool use, and human oversight
- strict adherence to engineering process
- explicit task tracking and resumability

This is a system for high-discipline software execution, not casual chat-driven coding.

## Core Design Principle

Externalize durable state. Compress active state.

Most agent systems fail because they try to keep too much working memory inside the live conversation. As sessions grow, the system starts paying repeatedly for:

- re-reading plans
- re-explaining prior decisions
- re-deriving conventions
- re-triaging known failures
- redoing coordination ceremony

The fix is not to reduce rigor. The fix is to move rigor into a layered memory and process system.

## System Goals

### 1. Preserve context without bloating the active prompt

The agent should be able to resume real work from a compact current state, not from a giant historical transcript.

### 2. Delegate without losing ownership

Delegation should reduce cognitive load, not create orchestration churn.

### 3. Compound learnings

Every discovered lesson should move to the right durability layer so it is not paid for twice.

### 4. Keep process strict but lightweight

TDD, review, regression, and merge discipline remain mandatory. What changes is where those rules live and how often they must be reloaded.

### 5. Make work resumable

Any capable agent should be able to stop and restart with minimal drift.

## The Memory Architecture

Use five layers of memory.

## Layer 1: Operating Policy

Purpose: define how the agent is supposed to behave.

Examples:

- bootstrap rules
- context preservation rules
- delegation rules
- review policy
- testing policy
- completion policy
- documentation maintenance policy

Properties:

- short
- stable
- rarely changes
- identical across tools if multiple agent frontends exist

Failure if missing:

- each agent acts like a different operator
- delegation and review patterns drift
- process quality depends on whichever model happens to be active

## Layer 2: Current Intent

Purpose: define what matters right now.

This is the current mission layer.

Contents:

- command intent
- user intent
- success definition
- non-goals
- guardrails
- active repository focus

Properties:

- compact
- current
- overwritten when direction changes
- not historical

Failure if missing:

- the system starts reading archives to infer what the user probably wants
- scope drift increases

## Layer 3: Execution Brief

Purpose: preserve short-term working memory for active multi-step work.

Contents:

- current milestone
- done
- in progress
- blocked
- files in play
- dependencies
- next 3 tasks
- next validation step
- stable rules discovered during the current effort

Properties:

- one screen
- frequently updated
- enough to resume work without rereading long plans

Failure if missing:

- the system rereads the plan and chat history on every resume
- milestone transitions become expensive

## Layer 4: Durable Practices

Purpose: store reusable repo or system-level learnings that are painful to rediscover.

Contents:

- proven command sequences
- environment quirks
- common failure interpretations
- known good validation habits
- stable operational rules
- “always do X here” patterns

Properties:

- concise
- high signal
- updated when a lesson is confirmed

Failure if missing:

- the same operational lessons get rediscovered in every project phase
- logs become a graveyard of knowledge

## Layer 5: Historical Record

Purpose: preserve narrative, rationale, and dated discoveries.

Examples:

- plans
- engineering logs
- research docs
- design docs
- completed milestones
- issue history

Properties:

- durable
- detailed
- reference-only by default

Failure if misused:

- archive gets treated as active memory
- startup context becomes too expensive

## What To Read At Startup

The bootstrap sequence should be tiered.

### Always read

- operating policy
- current intent
- durable practices
- active plan pointer

### Read when resuming or doing multi-step work

- execution brief

### Read when relevant

- testing runbook
- worktree/merge runbook
- deployment runbook
- review runbook
- debugging runbook
- UI validation runbook
- known issues
- research docs
- engineering logs

### Default rule

Read the smallest sufficient context.

Do not load historical material just because it exists.

## Delegation Model

Delegation is conditional, not mandatory.

Bad delegation pattern:

- split everything into tiny tickets
- create many overlapping workstreams
- re-merge the same files across waves
- generate constant status chatter

Good delegation pattern:

- delegate only independent workstreams
- batch work by stable file boundary or milestone
- preserve top-level ownership of active context
- require concise handoffs

## When To Delegate

Delegate when:

- tasks are truly independent
- files have low overlap
- review benefits from independent scrutiny
- the user explicitly asks for swarm or subagent work
- parallelism creates real throughput gains

Do not delegate when:

- the same files will be touched in adjacent tasks
- the value is mostly coordination theater
- the task is small enough that handoff overhead dominates
- the work requires one mind holding a cross-cutting design

## Required Delegation Handoff Format

Every delegated task should return:

1. Scope completed
2. Files changed
3. Tests run
4. New invariants or assumptions
5. Risks or blockers
6. Exact next step

This prevents subagent outputs from becoming essays that waste context.

## Learning Promotion System

This is the heart of compounding learnings.

Use a promotion pipeline:

### Step 1: Discovery

A lesson is found during:

- implementation
- debugging
- testing
- live validation
- incident response
- review

### Step 2: Temporary capture

Capture it first in:

- the active plan
- the execution brief
- the engineering log

This prevents loss during the active task.

### Step 3: Promotion decision

Ask:

- Is this lesson likely to recur?
- Is it painful to rediscover?
- Is it now the standard way to operate?

If yes, promote it.

### Step 4: Promotion target

Promote based on type:

- repo-wide stable rule -> durable practices
- procedural exact steps -> runbook
- active caveat or false alarm -> known issues
- historical rationale -> engineering log or plan

### Step 5: Reuse

After promotion, the system should stop rediscovering the lesson from archives.

## Process Discipline

Strict process remains mandatory.

The point of this system is not to make the agent freer. The point is to make rigor cheaper to sustain.

## Required Process Controls

### Planning

- every meaningful implementation starts with a plan
- plan should define context, scope, TDD strategy, risks, and checklist

### TDD

- write failing tests first
- implement minimal code to pass
- refactor while green

### Regression discipline

- targeted tests during iteration
- full regression gate before commit or merge

### Review

- required for risky, cross-cutting, user-visible, concurrency-sensitive, security-sensitive, or architecture-affecting changes
- targeted review preferred over broad review

### Worktree isolation

- implementation occurs in isolated branches or worktrees
- direct work on mainline should be disallowed for substantive changes

### Documentation hygiene

- indexes maintained
- doc architecture stays clean
- durable practices updated when lessons recur

### Completion clarity

- every task explicitly marked done or not done
- blockers stated concretely

## Task Tracking Model

Task tracking should connect long-term planning with short-term execution.

Use four tracking units:

## 1. Master Plan

Purpose:

- whole effort shape
- milestone definitions
- dependency structure

Properties:

- large
- durable
- not for constant rereading

## 2. Active Plan Pointer

Purpose:

- identify the one plan currently in force

Properties:

- tiny
- always current

## 3. Execution Brief

Purpose:

- active work state

Properties:

- compact
- updated often

## 4. Issues or Tickets

Purpose:

- durable unit tracking
- ownership
- review scope
- external accountability

Important rule:

Do not let tickets replace working memory.

Tickets are durable tracking, not active reasoning.

## Efficiency Rules

Efficiency should be designed, not improvised.

## Token Efficiency

- keep active docs small
- avoid reloading archives
- suppress idle or waiting-only updates
- prefer milestone updates over heartbeat chatter
- keep delegated outputs concise

## Tool Efficiency

- do not over-inspect files
- read only what is needed
- avoid repeated reads of the same material during a task
- batch related operations when safe

## Coordination Efficiency

- avoid micro-ticket orchestration
- batch merges and reviews when the risk model allows it
- group work by file ownership and stable boundaries

## Human Oversight Efficiency

- escalate only when the decision is truly risky or ambiguous
- report milestones, blockers, failures, and completed validations
- do not report “still waiting” unless the waiting itself changes the plan

## Known Issues System

Maintain a compact known-issues layer.

It should include:

- unrelated failures currently in the repo
- recurring false alarms
- expected model behaviors that can look like bugs
- workarounds
- last confirmed date

Rule:

Before assuming the current change caused a failure, check known issues.

This single rule saves large amounts of wasted debugging effort.

## Review System

Review should be both strict and scoped.

Review is required when tests alone are not enough.

Review should focus on:

- correctness
- regressions
- missing tests
- concurrency and state hazards
- user-visible quality
- security or safety drift
- documentation and operational gaps

Review output should be concise and severity-ordered.

## UI and Live Validation

For CLI, TUI, or GUI work, tests are not the whole proof.

Use:

- terminal capture for exact textual evidence
- screenshots when layout and visual hierarchy matter
- standard terminal sizes or viewports
- milestone-level manual validation rather than constant visual checking on incomplete slices

## The Single Biggest Anti-Pattern

Confusing history with working memory.

Symptoms:

- giant plans constantly reread
- long logs treated like startup context
- repeated wave summaries
- repeated explanation of settled decisions
- repeated touching of the same files after over-fragmented delegation

Fix:

- keep history
- stop loading it by default
- maintain compact current state instead

## Minimal Recommended File Set

For a coding repository, the system maps cleanly to this structure:

### Operating layer

- `AGENTS.md` or equivalent
- `CLAUDE.md` or equivalent if needed

### Active memory

- `docs/context/current-intent.md`
- `docs/plans/active-plan.md`
- `docs/plans/execution-brief.md`

### Durable practices

- `docs/context/repo-practices.md`
- `docs/context/known-issues.md`

### Process runbooks

- `docs/runbooks/testing.md`
- `docs/runbooks/worktree-flow.md`
- `docs/runbooks/review.md`
- `docs/runbooks/debugging.md`
- `docs/runbooks/local-dev.md`
- `docs/runbooks/deployment.md`
- `docs/runbooks/ui-validation.md`

### Historical reference

- plans
- engineering log
- research docs
- design docs

## Example Resume Protocol

When an agent resumes work:

1. Read operating policy.
2. Read current intent.
3. Read durable practices.
4. Read active plan pointer.
5. Read execution brief if the task spans multiple steps.
6. Read known issues if debugging or validating.
7. Read the smallest relevant runbook.
8. Only then open the detailed plan or historical logs if needed.

This gives fast restart with low context burn.

## Example Learning Promotion Rules

If a lesson is painful to rediscover once:

- capture it in the plan or log

If it will probably recur:

- promote it to durable practices

If it becomes the standard operating procedure:

- move it into a runbook

If it is just a currently active caveat:

- record it in known issues

## Success Criteria For This System

You know the system is working when:

- resumptions are fast
- delegated work returns cleanly into the main thread
- fewer decisions are re-litigated
- fewer false regressions are investigated
- the active prompt stays small relative to total project history
- reviews and testing remain strict without excessive ceremony
- repo knowledge compounds visibly over time

## Setup Guide

This section describes how to install this system in a new or existing project so a model can read the document and create the full operating environment.

## Setup Goals

By the end of setup, the project should have:

- one canonical operating policy
- one compact current-intent file
- one active-plan pointer
- one execution brief
- one durable-practices file
- one known-issues file
- runbooks for recurring operations
- indexes that make the doc system navigable
- clear promotion rules for turning discoveries into durable knowledge

## Choose A Canonical Documentation Root

Recommended structure:

```text
<repo>/
  AGENTS.md
  CLAUDE.md
  docs/
    INDEX.md
    context/
      INDEX.md
      critical-context.md
      current-intent.md
      repo-practices.md
      known-issues.md
    plans/
      INDEX.md
      PLAN_TEMPLATE.md
      active-plan.md
      execution-brief.md
    runbooks/
      INDEX.md
      testing.md
      worktree-flow.md
      review.md
      debugging.md
      local-dev.md
      deployment.md
      ui-validation.md
    logs/
      INDEX.md
      engineering-log.md
```

If the project already has a documentation root, keep it. Do not create a parallel documentation system unless the current one is unusable.

## Installation Order

Install in this order.

### 1. Create the operating policy files

Create:

- `AGENTS.md`
- `CLAUDE.md` if the environment needs a separate frontend-specific file

Rule:

- these files should be identical unless a tool absolutely requires a tiny local preamble
- do not maintain two different policy systems for the same repository

The operating policy should contain:

- project summary
- bootstrap instructions
- intent precedence
- context preservation policy
- delegation policy
- learning promotion policy
- workflow rules
- testing policy
- review policy
- worktree or branch policy
- completion policy
- documentation policy

### 2. Create the context layer

Create:

- `docs/context/critical-context.md`
- `docs/context/current-intent.md`
- `docs/context/repo-practices.md`
- `docs/context/known-issues.md`
- `docs/context/INDEX.md`

Purpose of each:

- `critical-context.md`: stable project intent and contributor orientation
- `current-intent.md`: live mission and success definition
- `repo-practices.md`: reusable repo-specific lessons
- `known-issues.md`: active caveats and unrelated failures
- `INDEX.md`: discovery and navigation

### 3. Create the planning layer

Create:

- `docs/plans/PLAN_TEMPLATE.md`
- `docs/plans/active-plan.md`
- `docs/plans/execution-brief.md`
- `docs/plans/INDEX.md`

Purpose of each:

- `PLAN_TEMPLATE.md`: standard planning schema
- `active-plan.md`: points to the current plan only
- `execution-brief.md`: rolling working memory
- `INDEX.md`: plan discovery

### 4. Create the runbooks

At minimum:

- `testing.md`
- `worktree-flow.md`
- `review.md`
- `debugging.md`
- `local-dev.md`
- `deployment.md`
- `ui-validation.md`
- `INDEX.md`

These should contain exact operational steps, not philosophy.

### 5. Create the historical log layer

At minimum:

- `docs/logs/engineering-log.md`
- `docs/logs/INDEX.md`

The engineering log is where important dated changes and discoveries are recorded before promotion into durable docs.

### 6. Wire the bootstrap

Update the operating policy so startup reads:

1. operating policy
2. `critical-context.md`
3. `current-intent.md`
4. `repo-practices.md`
5. `active-plan.md`
6. `execution-brief.md` when resuming or doing multi-step work
7. only then the relevant runbook or historical material

## Minimal Templates

These templates are enough for a model to seed the system.

## Template: `docs/context/current-intent.md`

```md
# Current Intent

Purpose: compact live command intent and success criteria for active work.

## Current Entry

- Date:
- Active repository focus:
- Command intent:
- User intent:
- Success definition:
- Non-goals:
- Guardrails and constraints:
- Next verification step:
```

## Template: `docs/context/repo-practices.md`

```md
# Repo Practices

Purpose: durable repo-specific learnings that are painful to rediscover.

## Practice Template

## Practice: <short name>

- Applies when:
- Rule:
- Why:
- Source:
- Last confirmed:
```

## Template: `docs/context/known-issues.md`

```md
# Known Issues

Purpose: active failures, recurring false alarms, and caveats that should not be rediscovered.

## Issue: <short name>

- Scope:
- Symptoms:
- Interpretation:
- Workaround:
- Source:
- Last confirmed:
```

## Template: `docs/plans/PLAN_TEMPLATE.md`

```md
# Plan: <feature or bugfix name>

## Context

- Problem:
- User impact:
- Constraints:

## Scope

- In scope:
- Out of scope:

## Test Plan

- New failing tests to add first:
- Existing tests to update:
- Regression tests required:

## Implementation Checklist

- [ ] Define acceptance criteria in tests
- [ ] Write failing tests first
- [ ] Implement minimal code changes
- [ ] Refactor while tests remain green
- [ ] Update relevant docs and indexes
- [ ] Update logs as needed
- [ ] Run full regression gate
- [ ] Merge after tests and review requirements are satisfied

## Risks and Mitigations

- Risk:
- Mitigation:
```

## Template: `docs/plans/active-plan.md`

```md
# Active Plan

Current status:

Current active plan:

Most recent completed plan:
```

## Template: `docs/plans/execution-brief.md`

```md
# Execution Brief

Purpose: compact active working memory for multi-step work.

## Current Brief

- Date:
- Current milestone:
- Active plan pointer:
- Done:
- In progress:
- Blocked:
- Files in play:
- Stable rules:
- Next 3 tasks:
- Next validation step:
```

## Template: `docs/logs/engineering-log.md`

```md
# Engineering Log

## YYYY-MM-DD (<short title>)

- What changed:
- Why:
- Validation:
- Follow-up promotion target:
```

## Template: `docs/INDEX.md`

```md
# Docs Index

- `context/INDEX.md`: project context and active-memory docs
- `plans/INDEX.md`: planning templates and active plan tracking
- `runbooks/INDEX.md`: operational procedures
- `logs/INDEX.md`: dated engineering history
```

## How To Set Up A New Project From Scratch

Use this exact sequence.

### Step 1: Create folders

Create:

- `docs/context`
- `docs/plans`
- `docs/runbooks`
- `docs/logs`

### Step 2: Create indexes

Create:

- `docs/INDEX.md`
- `docs/context/INDEX.md`
- `docs/plans/INDEX.md`
- `docs/runbooks/INDEX.md`
- `docs/logs/INDEX.md`

Each index should list files in that folder with a one-line description.

### Step 3: Install operating policy

Create:

- `AGENTS.md`
- `CLAUDE.md` if needed

The policy should:

- point to the bootstrap order
- forbid loading excessive context by default
- require planning, TDD, review, and completion clarity
- define delegation and learning-promotion rules

### Step 4: Seed the context files

Create:

- `critical-context.md`
- `current-intent.md`
- `repo-practices.md`
- `known-issues.md`

Initial content:

- `critical-context.md`: what the project is, what quality bar matters, what not to over-engineer yet
- `current-intent.md`: current mission and success criteria
- `repo-practices.md`: at least one startup rule and one testing rule
- `known-issues.md`: empty if none, but present from day one

### Step 5: Seed planning files

Create:

- `PLAN_TEMPLATE.md`
- `active-plan.md`
- `execution-brief.md`

Initial state:

- `active-plan.md` should point to the first real plan
- `execution-brief.md` should be minimal but present

### Step 6: Seed runbooks

At minimum, create:

- testing
- worktree or branch flow
- review
- debugging
- local development
- deployment
- UI validation if the project has any user-facing interface

Do not wait for perfection. Start with concise, accurate procedures and expand when real lessons are learned.

### Step 7: Seed the engineering log

Add an entry documenting:

- that the operating system was installed
- what files were created
- what the intended maintenance model is

### Step 8: Create the first plan

Before implementation begins:

- create the first real plan from `PLAN_TEMPLATE.md`
- point `active-plan.md` at it
- update `current-intent.md`
- update `execution-brief.md`

### Step 9: Enforce the bootstrap habit

Every agent should start from:

1. operating policy
2. current intent
3. durable practices
4. active plan pointer
5. execution brief if multi-step

If agents start by reading giant plans or old logs, the system has already degraded.

## How To Migrate An Existing Project

Existing projects usually already have:

- some docs
- scattered README knowledge
- issue history
- tribal operational habits

Do not rewrite everything at once.

Use this migration sequence.

### Phase 1: Install the control plane

Create first:

- operating policy
- current intent
- repo practices
- active plan
- execution brief

This gives immediate context compression without forcing a whole doc migration.

### Phase 2: Normalize the process layer

Create or repair:

- testing runbook
- merge or worktree runbook
- review runbook
- debugging runbook

These produce the biggest quality and execution gains.

### Phase 3: Add durable caveats

Create `known-issues.md` and seed it from:

- flaky failures
- unrelated breakages
- common model behaviors mistaken for bugs
- environment gotchas

### Phase 4: Promote tribal knowledge

Read:

- engineering logs
- deployment notes
- README operational sections
- old ticket comments

Promote recurring rules into:

- `repo-practices.md`
- the correct runbook

### Phase 5: Archive, don’t erase

Do not delete useful history.

Instead:

- keep plans and logs as historical reference
- stop treating them as startup context

## Maintenance Rules

Once installed, the system must be maintained or it will decay.

## Rule 1: Keep active memory small

- `current-intent.md` must stay current
- `execution-brief.md` must stay short
- `active-plan.md` must always point to the real active plan

## Rule 2: Promote lessons quickly

If a discovery recurs twice, it should probably move out of a plan or log and into:

- durable practices
- known issues
- a runbook

## Rule 3: Do not let runbooks become philosophy essays

Runbooks must remain operational.

They should answer:

- how do I do this here
- what exactly do I run
- how do I know it worked
- what usually goes wrong

## Rule 4: Keep indexes current

Any time a doc is added, removed, or materially changed:

- update the local folder index
- update the top-level docs index if needed

## Rule 5: Review the system itself periodically

At milestone boundaries or every major phase, ask:

- are agents rereading too much
- are known issues current
- are durable practices actually reused
- are runbooks accurate
- are delegation boundaries creating churn

Then fix the system, not just the code.

## How A Model Should Use This System During A Task

This is the default execution loop.

### Before implementation

1. Read the operating policy
2. Read `current-intent.md`
3. Read `repo-practices.md`
4. Read `active-plan.md`
5. Read `execution-brief.md` if the task spans multiple steps
6. Read the smallest relevant runbook
7. Create or refresh the active plan

### During implementation

1. Write failing tests first
2. Implement minimal changes
3. Update the execution brief at milestone boundaries
4. Record new discoveries in the plan or engineering log
5. Delegate only low-overlap independent work

### Before merge

1. Run the full regression gate
2. Request review if required by policy
3. Update relevant docs and indexes
4. Promote reusable lessons into durable docs
5. Mark the task done or not done explicitly

### After completion

1. Update the engineering log
2. Update durable practices if a reusable lesson was confirmed
3. Update known issues if an active caveat was discovered
4. Update the active plan pointer and execution brief

## Common Failure Modes During Setup

### Failure: too many files created before habits exist

Problem:

- the team creates the docs but does not use them

Fix:

- install the operating policy, current intent, active plan, execution brief, and testing runbook first
- add more docs only when they serve real repeated needs

### Failure: archive becomes startup context

Problem:

- agents begin every task by loading logs and giant plans

Fix:

- strengthen the bootstrap policy
- keep current intent and execution brief accurate

### Failure: durable practices never get updated

Problem:

- lessons are recorded only in logs

Fix:

- require a promotion decision at each milestone boundary

### Failure: delegation creates context fragmentation

Problem:

- too many small subagents with overlapping files

Fix:

- delegate by milestone or stable file boundary
- require concise handoffs

### Failure: runbooks stay generic

Problem:

- runbooks say what good process is, but not how to operate the project

Fix:

- rewrite runbooks around exact commands, validations, and common failure modes

## Installation Checklist

Use this checklist when applying the system to a project.

- [ ] Create operating policy file or files
- [ ] Create docs root and folder indexes
- [ ] Create `critical-context.md`
- [ ] Create `current-intent.md`
- [ ] Create `repo-practices.md`
- [ ] Create `known-issues.md`
- [ ] Create `PLAN_TEMPLATE.md`
- [ ] Create `active-plan.md`
- [ ] Create `execution-brief.md`
- [ ] Create testing runbook
- [ ] Create merge or worktree runbook
- [ ] Create review runbook
- [ ] Create debugging runbook
- [ ] Create local dev runbook
- [ ] Create deployment runbook
- [ ] Create UI validation runbook if applicable
- [ ] Create engineering log
- [ ] Add initial engineering-log entry documenting installation
- [ ] Create the first real plan
- [ ] Point `active-plan.md` at the first plan
- [ ] Seed `current-intent.md`
- [ ] Seed `execution-brief.md`
- [ ] Add at least one durable practice
- [ ] Verify the bootstrap order is documented in the operating policy

## Final Principle

The system should behave like a disciplined engineering organization with compact active memory, not like a brilliant but forgetful chat session.

Rigor is preserved through structure.

Velocity is preserved through compression.

Quality compounds through promotion of learnings.
