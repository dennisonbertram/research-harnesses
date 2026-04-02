# Coordinator Control-Plane System for Long-Running Coding Agents

## Executive Summary

This document describes a full operating system for long-running coding agents built around a top-level coordinator, delegated worker and reviewer subagents, a hook-driven control plane, compact durable memory, and explicit task tracking.

The central design choice is:

- use `GitHub Issues` as the primary external task tracker
- use a local `.coord/` directory as the machine-operational state store
- use human-readable docs under `docs/` as the durable memory and process layer

I recommend `GitHub Issues + Projects` over `Linear` as the primary tracker for this system.

## Why I Recommend GitHub Issues Over Linear

As of March 15, 2026, GitHub Issues and Projects are strong enough to serve as the primary task layer for a repo-centric agent system, and they are a better fit than Linear for this specific design.

## Recommendation

Use:

- `GitHub Issues` for durable external task tracking
- `GitHub Projects` for project views, workflow fields, automations, and issue hierarchy visibility
- `.coord/` for machine state
- `docs/` for durable repo memory

Do not use Linear as the primary tracker unless your main problem is cross-functional product planning rather than repo-centric agent execution.

## Why GitHub Wins Here

### 1. The work already lives in GitHub

This system is fundamentally code-centric:

- implementation happens in a repo
- review happens on diffs and pull requests
- status often depends on code state and tests
- automation is easiest when tracking is close to the code host

GitHub keeps the task object near:

- branches
- pull requests
- review state
- issue forms
- code owners
- actions

That makes it easier for both humans and agents to reason about the same source of truth.

### 2. GitHub now has enough issue hierarchy and project structure

GitHub now supports:

- nested sub-issues
- parent issue and sub-issue progress fields in projects
- custom fields
- iteration fields
- built-in project workflows

Official docs and changelogs:

- GitHub sub-issues support up to `100` sub-issues per parent and up to `8` nested levels: https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/adding-sub-issues
- GitHub Projects has custom text, number, date, single-select, iteration, issue, and sub-issue fields: https://docs.github.com/en/issues/planning-and-tracking-with-projects/understanding-fields
- GitHub Projects has built-in automations for status and item management: https://docs.github.com/en/issues/planning-and-tracking-with-projects/automating-your-project/using-the-built-in-automations
- GitHub hierarchy view became available in public preview on January 15, 2026: https://github.blog/changelog/2026-01-15-hierarchy-view-now-available-in-github-projects/

That is enough structure for milestone -> task -> subtask tracking in an agentic system.

### 3. GitHub issue intake is now highly automatable

GitHub issue forms support structured fields and, as of March 5, 2026, upload fields for logs, screenshots, and crash reports.

Sources:

- GitHub issue forms and templates: https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/configuring-issue-templates-for-your-repository
- GitHub changelog on upload fields in issue forms from March 5, 2026: https://github.blog/changelog/2026-03-05-hierarchy-view-improvements-and-file-uploads-in-issue-forms/

This is valuable for agent systems because issue creation can be standardized and machine-readable.

### 4. GitHub is cheaper and simpler for repo-native execution

As of March 15, 2026:

- GitHub Free includes unlimited public/private repositories and free usage for public-repo Actions minutes
- GitHub Team is listed at `$4/user/month`
- Linear Free is limited to `250 issues` and `2 teams`
- Linear Basic is listed at `$10/user/month`

Sources:

- GitHub pricing: https://github.com/pricing
- Linear pricing: https://linear.app/pricing

For a coordinator system centered on code and automation, GitHub has lower integration overhead and usually lower cost.

### 5. GitHub is easier to automate from repo-local hooks and agents

This system wants:

- issue creation
- status updates
- linking reviews to tasks
- associating changes with code
- reducing context from diffs and task completions

GitHub works naturally with:

- `gh`
- Actions
- REST and GraphQL APIs
- issue/PR references in commits and branches

That makes it easier to build the control plane.

## Where Linear Is Better

Linear is still very strong if your primary problem is product planning rather than repo execution.

Linear has excellent support for:

- multi-team projects
- cycles
- project documents
- status automation from Git activity
- GitHub sync
- a polished planning UX
- GraphQL API and webhooks

Relevant docs:

- Projects: https://linear.app/docs/projects
- Cycles: https://linear.app/docs/use-cycles
- GitHub integration and automation: https://linear.app/docs/github-integration
- API and webhooks: https://linear.app/docs/api-and-webhooks

But for this agent system, Linear is better as an optional secondary planning layer, not the primary source of truth.

## My Final Tracking Recommendation

Use a three-layer tracking system.

### Layer 1: `.coord/` machine state

Purpose:

- real-time coordinator state
- task ledger
- learning inbox
- milestone state

This is the coordinator’s operational memory.

### Layer 2: GitHub Issues and Projects

Purpose:

- durable external task tracking
- review and collaboration surface
- milestone and status visibility
- human and agent shared accountability

This is the public durable tracker.

### Layer 3: `docs/`

Purpose:

- durable repo memory
- process runbooks
- current intent
- execution brief
- known issues
- practices

This is the human-readable memory and operating layer.

## Why Not Linear As Primary

If Linear is primary, you introduce these extra problems:

- sync complexity between code and planning system
- another API and auth surface to manage
- duplicate task identity between repo and tracker
- more room for drift between implementation and task state
- paid limits appear earlier for issue volume and teams

I would only choose Linear as primary if:

- the system is multi-repo and heavily product-managed
- non-engineering stakeholders live in the tracker every day
- cross-team roadmap work matters more than repo-local agent execution

## Recommended Hybrid Option

If you want some of Linear’s benefits later, use:

- GitHub as primary task tracker
- Linear as optional portfolio/roadmap mirror

Do not start with dual-write.

Start with one source of truth.

## System Overview

This system has 7 components:

1. coordinator mode
2. worker mode
3. reviewer mode
4. hook control plane
5. `.coord/` machine-state layer
6. `docs/` durable-memory layer
7. GitHub Issues and Projects task layer

## Component 1: Coordinator Mode

The coordinator is the top-level Claude session.

It should be read-only plus delegation.

Recommended tool policy:

- allow:
  - `Read`
  - `Glob`
  - `Grep`
  - `Task`
- deny:
  - `Edit`
  - `Write`
  - `MultiEdit`
  - `NotebookEdit`
  - `Bash`

The coordinator’s job is to:

- preserve context
- plan work
- choose delegation boundaries
- integrate subagent results
- request review
- promote learnings
- update the active memory

It should not be doing direct implementation.

## Component 2: Worker Mode

Workers are scoped implementation agents.

They can:

- edit files
- run tests
- bash
- write code
- make localized documentation changes if requested

Each worker must be tightly scoped by:

- task ID
- allowed files
- explicit goal
- dependencies
- test obligations

## Component 3: Reviewer Mode

Reviewer agents are read-only.

They exist to:

- identify bugs
- identify regressions
- identify missing tests
- identify concurrency or state hazards
- identify user-visible and security risks

Review should be required for risky work, not for trivial isolated changes.

## Component 4: Hook Control Plane

This is the most important piece after the coordinator itself.

Hooks enforce structure around:

- task creation
- task completion
- review triggering
- learning extraction
- milestone closure
- context packet generation

Use deterministic scripts for validation and state transitions.

Use an LLM only for:

- summarization
- learning extraction
- classification
- review recommendation in borderline cases

## Component 5: `.coord/` Machine-State Layer

This is the private operational state for the coordinator.

Recommended structure:

```text
.coord/
  context-packet.md
  session-state.json
  task-ledger.json
  learning-inbox.jsonl
  tasks/
    TASK-001.json
    TASK-002.json
  reviews/
    REVIEW-001.json
  milestones/
    M1.json
```

Purpose of each:

- `context-packet.md`: compressed working context for the current session
- `session-state.json`: current coordinator state
- `task-ledger.json`: all tasks and statuses
- `learning-inbox.jsonl`: candidate learnings extracted from task outputs
- `tasks/*.json`: normalized artifacts for individual tasks
- `reviews/*.json`: normalized review artifacts
- `milestones/*.json`: milestone summaries and promotion checkpoints

## Component 6: `docs/` Durable-Memory Layer

This is the human-readable operating memory.

Recommended files:

```text
AGENTS.md
CLAUDE.md
docs/
  INDEX.md
  context/
    critical-context.md
    current-intent.md
    repo-practices.md
    known-issues.md
  plans/
    PLAN_TEMPLATE.md
    active-plan.md
    execution-brief.md
  runbooks/
    testing.md
    worktree-flow.md
    review.md
    debugging.md
    local-dev.md
    deployment.md
    ui-validation.md
  logs/
    engineering-log.md
```

These docs are not machine-state. They are the durable memory and process layer that humans and agents can both read.

## Component 7: GitHub Issues and Projects

This is the external durable tracker.

Recommended GitHub structure:

### Issue hierarchy

- parent issue = milestone or major feature slice
- child issue = concrete implementation task
- sub-issue = narrowly scoped subtask when truly needed

### Project usage

Use one GitHub Project per major initiative or per repository execution board.

Recommended fields:

- Status
- Priority
- Effort
- Risk
- Review Required
- Milestone
- Team or Owner
- Parent Issue
- Sub-issue Progress

### Labels

Recommended label families:

- `type:feature`
- `type:bug`
- `type:review`
- `type:docs`
- `type:investigation`
- `risk:security`
- `risk:concurrency`
- `risk:user-visible`
- `risk:architecture`
- `risk:event-surface`
- `state:blocked`

### Issue forms

Set up issue forms for:

- bug reports
- feature requests
- implementation tasks
- review requests
- incident or regression reports

Use structured fields and uploads where useful.

## System Data Flow

The system should operate in this loop:

1. intake
2. planning
3. task creation
4. delegation
5. completion normalization
6. review
7. learning extraction
8. milestone compaction
9. durable promotion
10. closure

## The State Machine

The coordinator should explicitly operate as a state machine:

- `intake`
- `plan`
- `delegate`
- `integrate`
- `review`
- `promote-learnings`
- `close`

This prevents the top level from becoming a loose conversational manager.

## Build Plan

Build this system in 8 phases.

## Phase 1: Install the Documentation Control Plane

Create:

- `AGENTS.md`
- `CLAUDE.md`
- `docs/context/*`
- `docs/plans/*`
- `docs/runbooks/*`
- `docs/logs/*`

Goals:

- define operating policy
- define current intent
- define execution brief
- define runbooks
- define known issues and practices

This gives you durable context and process before you build automation.

## Phase 2: Install Coordinator Mode

Create a coordinator launcher, for example `claude-coordinate`, that:

- denies editing and shell tools at the top level
- appends a coordinator system prompt
- preserves normal `claude` usage for non-coordinator sessions

Recommended behavior:

- `claude` = normal mode
- `claude-coordinate` = top-level coordinator mode
- optionally `claude-review` = reviewer mode

## Phase 3: Install the `.coord/` State Layer

Create:

- `.coord/task-ledger.json`
- `.coord/learning-inbox.jsonl`
- `.coord/tasks/`
- `.coord/reviews/`
- `.coord/milestones/`

Seed minimal schemas so the coordinator has somewhere to write normalized task state.

Recommended initial ledger schema:

```json
{
  "version": 1,
  "active_milestone": null,
  "tasks": []
}
```

## Phase 4: Define the Task Contract

Every delegated task should include:

- title
- type
- scope
- allowed_files
- forbidden_files
- dependencies
- labels
- test_requirements
- review_hint
- output_contract

Every task result should return exactly:

1. Scope completed
2. Files changed
3. Tests run
4. New invariants or assumptions
5. Risks or blockers
6. Exact next step

Do not allow freeform prose as the default result format.

## Phase 5: Install Hooks

Recommended scripts:

- `scripts/coord/build-context-packet.sh`
- `scripts/coord/pre-task.py`
- `scripts/coord/post-task.py`
- `scripts/coord/extract-learnings.py`
- `scripts/coord/maybe-request-review.py`
- `scripts/coord/close-milestone.py`

### `build-context-packet`

Reads:

- operating policy
- current intent
- durable practices
- active plan
- execution brief
- optionally known issues

Writes:

- `.coord/context-packet.md`

### `pre-task`

Responsibilities:

- validate task schema
- assign task ID
- check overlap with in-flight tasks
- register task in ledger
- classify obvious risk

If overlap exists, the hook should block or queue the task.

### `post-task`

Responsibilities:

- parse structured task output
- update ledger status
- record changed files and tests
- write `.coord/tasks/TASK-xxx.json`
- mark task as complete, blocked, or review-required

### `extract-learnings`

Responsibilities:

- read normalized task artifact
- propose candidate learnings
- write them to `learning-inbox.jsonl`

Use reduced artifacts, not full transcripts, by default.

### `maybe-request-review`

Responsibilities:

- check risk labels and risky file patterns
- decide whether review is required
- create review tasks when needed

### `close-milestone`

Responsibilities:

- dedupe candidate learnings
- shortlist accepted promotions
- update milestone state
- prepare doc-maintenance work

## Phase 6: Install GitHub Task Tracking

Set up:

- issue forms
- labels
- milestones
- project
- custom project fields
- automations

Recommended automations:

- when issue closed -> status done
- when PR merged -> status done
- when item added -> default status
- auto-add issues to project by repo filter if useful

GitHub built-in automations doc:

- https://docs.github.com/en/issues/planning-and-tracking-with-projects/automating-your-project/using-the-built-in-automations

## Phase 7: Install Review Automation

Auto-request review when:

- risky labels are present
- risky files changed
- task is user-visible
- concurrency/security/tooling/event-surface work occurred
- test coverage is obviously insufficient

Keep reviewer tasks targeted to the changed files or diff.

## Phase 8: Install Learning Promotion

Do not automatically write durable docs from every task completion.

Use this promotion flow:

1. task completion creates candidate learnings
2. candidates go into `learning-inbox.jsonl`
3. milestone close dedupes and filters candidates
4. coordinator launches a doc-maintenance task
5. durable docs are updated:
   - `repo-practices.md`
   - `known-issues.md`
   - runbooks
   - engineering log

This is how the system compounds learnings instead of polluting memory.

## Task Tracking Design

This is the recommended tracking model.

## Source of Truth Rules

### `.coord/`

Use `.coord/` as the operational source of truth for:

- in-flight task state
- overlap detection
- learning candidates
- milestone closure state

### GitHub Issues

Use GitHub Issues as the durable public source of truth for:

- task identity
- parent-child structure
- assignment
- reviewability
- cross-session resumption
- shared visibility

### `docs/`

Use docs as the durable source of truth for:

- current intent
- execution brief
- process
- durable learnings
- known issues

## Mapping Between `.coord/` and GitHub

Each machine task should carry:

- local `task_id`
- GitHub issue number if one exists

Example:

```json
{
  "id": "TASK-014",
  "github_issue": 128,
  "title": "Implement runner delta compaction",
  "status": "review_required"
}
```

This lets the coordinator maintain local operational state without forcing every tiny internal state transition into GitHub.

## When To Create GitHub Issues

Create a GitHub issue when:

- the task is a real unit of work worth review or tracking
- it may span multiple sessions
- it should be visible to humans besides the current coordinator
- it needs durable status and auditability

Do not create GitHub issues for:

- purely transient internal control-plane steps
- ephemeral summarization tasks
- minor internal compaction operations

Those belong only in `.coord/`.

## Coordinator Prompt

Use a coordinator prompt with these obligations:

- no direct implementation
- own active memory
- delegate only low-overlap tasks
- maintain task state
- request review when risk requires
- promote learnings
- minimize orchestration chatter

The coordinator should not just “delegate all work.”

It should be the memory owner and control plane.

## Worker Prompt

Workers should:

- stay in scope
- implement with TDD
- run the smallest sufficient tests
- report structured results only

## Reviewer Prompt

Reviewers should:

- list findings first
- focus on bugs, regressions, missing tests, hazards, and user impact
- keep review scope narrow

## Example Task Lifecycle

1. coordinator identifies work
2. coordinator or hook checks `.coord/task-ledger.json`
3. if no overlap, create or map GitHub issue
4. coordinator launches worker task
5. worker returns structured result
6. post-task hook updates `.coord`
7. review hook decides whether review is needed
8. reviewer task runs if needed
9. learning extractor proposes candidate learnings
10. milestone close promotes accepted learnings into docs

## Efficiency Rules

This system is designed to reduce wasted context and coordination.

### Read the smallest sufficient context

Startup should prefer:

- operating policy
- current intent
- repo practices
- active plan
- execution brief

Do not load historical plans or logs unless needed.

### Suppress low-signal chatter

Coordinator should not emit:

- idle updates
- “still waiting” messages
- repeated restatements of settled decisions

### Prevent overlapping work

The pre-task hook should reject or queue tasks that touch files already in flight.

### Batch by milestone or stable file boundary

Do not create micro-ticket swarms that all converge on the same files.

## Risks and Mitigations

## Risk: coordinator becomes bureaucracy

Mitigation:

- keep outputs structured
- keep active memory compact
- block idle chatter
- enforce task contracts

## Risk: dual state drift between `.coord/`, GitHub, and docs

Mitigation:

- define clear source-of-truth boundaries
- update `.coord/` automatically via hooks
- update docs at milestone boundaries
- use GitHub only for durable work items

## Risk: too many low-quality learnings

Mitigation:

- use a learning inbox
- promote only accepted items
- dedupe at milestone close

## Risk: GitHub Projects still trails Linear for some planning UX

Mitigation:

- accept GitHub as primary for repo execution
- add Linear later only if portfolio planning becomes a separate problem

## What I Would Build First

If implementing this system from scratch, build in this order:

1. docs control plane
2. coordinator launcher
3. `.coord/task-ledger.json`
4. pre-task and post-task hooks
5. GitHub issue forms and project
6. reviewer automation
7. learning inbox
8. milestone-close promotion flow

That order gives the fastest path to a functioning coordinator without overbuilding.

## Final Recommendation

For this coordinator architecture, choose:

- `GitHub Issues + Projects` as the primary tracker
- `.coord/` as the machine control plane
- `docs/` as the durable human-readable memory

Use Linear later only if you develop a separate cross-functional product planning problem that GitHub is no longer serving well.

## Sources

- GitHub sub-issues: https://docs.github.com/en/issues/tracking-your-work-with-issues/using-issues/adding-sub-issues
- GitHub project fields: https://docs.github.com/en/issues/planning-and-tracking-with-projects/understanding-fields
- GitHub built-in project automations: https://docs.github.com/en/issues/planning-and-tracking-with-projects/automating-your-project/using-the-built-in-automations
- GitHub hierarchy view changelog, January 15, 2026: https://github.blog/changelog/2026-01-15-hierarchy-view-now-available-in-github-projects/
- GitHub issue templates and forms: https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/configuring-issue-templates-for-your-repository
- GitHub issue form uploads changelog, March 5, 2026: https://github.blog/changelog/2026-03-05-hierarchy-view-improvements-and-file-uploads-in-issue-forms/
- GitHub pricing: https://github.com/pricing
- Linear projects: https://linear.app/docs/projects
- Linear cycles: https://linear.app/docs/use-cycles
- Linear GitHub integration: https://linear.app/docs/github-integration
- Linear API and webhooks: https://linear.app/docs/api-and-webhooks
- Linear pricing: https://linear.app/pricing
