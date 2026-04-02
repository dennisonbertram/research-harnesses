# Claude Code Coordinator System

A multi-agent coordination system for Claude Code that orchestrates complex software engineering tasks through specialized subagents with strict task contracts, TDD enforcement, and multi-model review.

## Overview

This repo contains two coordinator agents, their full subagent team, and a coordinated issue-walking skill:

### Coordinators

| Agent | Description |
|-------|-------------|
| **[coordinator](agents/coordinator.md)** | Read-only orchestrator with `Read, Glob, Grep, Agent` tools. Plans work, delegates to subagents, maintains `.coord/` state, and promotes learnings. Requires explicit user approval at phase gates. |
| **[coordinator-experimental](agents/coordinator-experimental.md)** | Pure-delegation variant with **only** the `Agent` tool. ALL I/O — including file reads and writes — goes through specialized subagents. Adds intent validation, multi-model review (GPT-5.4, Gemini 3.1), and strict TDD enforcement. |

### Subagent Team

| Agent | Model | Tools | Purpose |
|-------|-------|-------|---------|
| [briefer](agents/briefer.md) | Haiku | Read, Glob, Grep | Reads context files, returns structured briefings |
| [planner](agents/planner.md) | Sonnet | Read, Glob, Grep, Agent | Analyzes codebase + requirements, produces task breakdowns with behavioral test specs |
| [worker](agents/worker.md) | Sonnet | Full toolset | Scoped implementation with TDD |
| [worker-experimental](agents/worker-experimental.md) | Sonnet | Full toolset | Strict TDD — must prove test-first with failing test output before coding |
| [reviewer](agents/reviewer.md) | Opus | Read, Bash, Glob, Grep | Code review + GPT-5.4 external review |
| [ui-tester](agents/ui-tester.md) | Sonnet | Read, Bash, Glob, Grep | Visual quality inspection + Gemini 3.1 visual review |
| [ux-tester](agents/ux-tester.md) | Opus | Read, Bash, Glob, Grep | Usability evaluation + Gemini 3.1 UX review |
| [system-tester](agents/system-tester.md) | Sonnet | Read, Bash, Glob, Grep | Full test suite execution, coverage analysis, regression validation |
| [scribe](agents/scribe.md) | Haiku | Read, Write | Lightweight state writer for `.coord/` and `docs/` |
| [intent-writer](agents/intent-writer.md) | Sonnet | Read, Write, Glob, Grep | Owns the intent capture process — reads prior context, asks clarifying questions, drafts and confirms `docs/context/command-intent.md` (runs foreground) |
| [intent-validator](agents/intent-validator.md) | Opus | Read, Glob, Grep | Validates completed work matches user's original intent (runs foreground) |

### Skills

| Skill | Description |
|-------|-------------|
| [coord-walk-the-issues](skills/coord-walk-the-issues/SKILL.md) | Orchestrates GitHub issue grooming and implementation with full `.coord/` state tracking. Grooms open issues, implements well-specified ones with TDD, creates PRs, and maintains session state for resumption. |

## Key Design Principles

### State Machine Architecture
Both coordinators operate as explicit state machines with defined phases (`intake` → `plan` → `delegate` → `integrate` → `review` → `test` → `close`). Phase transitions are announced clearly.

### Three State Layers
1. **`.coord/`** — Ephemeral machine state (task ledger, context packets, learnings inbox)
2. **GitHub Issues** — Durable public tracker
3. **`docs/`** — Durable human-readable memory (intent, plans, practices)

### Task Contracts
Every delegated task includes: scope, allowed/forbidden files, dependencies, behavioral tests, regression test requirements, and a structured output contract.

### Overlap Prevention
No two concurrent workers may touch the same file. The coordinator checks the task ledger before delegating.

### Multi-Model Review
- **GPT-5.4** for code review (via `llm` CLI + `repomix`)
- **Gemini 3.1** for visual/UX review (multimodal screenshot analysis)
- Reviewers evaluate external findings and incorporate or dismiss with reasoning

### Intent Validation
Before closing any session, the intent-validator compares what was built against the user's original request — catching the gap between "task contract fulfilled" and "user actually wanted this."

## Installation

Copy the agents and skills into your Claude Code configuration:

```bash
# Copy agents
cp agents/*.md ~/.claude/agents/

# Copy skills
cp -r skills/coord-walk-the-issues ~/.claude/skills/
```

### Prerequisites for Multi-Model Review

The reviewer, ui-tester, and ux-tester agents use external models via the [`llm` CLI](https://llm.datasette.io/):

```bash
# Install llm CLI
pip install llm

# Install model plugins
llm install llm-openai  # for GPT-5.4
llm install llm-gemini  # for Gemini 3.1

# Install repomix for code bundling (used by reviewer)
npm install -g repomix
```

## Usage

### Using the Coordinator

Invoke via Claude Code's agent system:

```
# Standard coordinator (has read access)
Use the coordinator agent to plan and implement feature X

# Experimental coordinator (pure delegation)
Use the coordinator-experimental agent to implement feature X
```

### Walking Issues

```
/coord-walk-the-issues
```

This grooms all open GitHub issues, implements well-specified ones with TDD, creates PRs, and tracks state in `.coord/` for session resumption.

## Session Hooks

The repo includes two hooks that prevent stale state from silently poisoning coordinator sessions:

### `hooks/check-stale-state.sh` (SessionStart, async)

Fires at the start of every session. Checks:
- Is `.coord/context-packet.md` older than 2 hours?
- Is `docs/context/command-intent.md` older than 2 hours?
- Are there in-flight tasks in the ledger from a prior session?
- Is the `gh` CLI accessible?

If anything is stale, it injects a warning into Claude's context via `additionalContext`, telling it to re-verify against GitHub before acting on cached state.

### `hooks/session-end-reminder.sh` (Stop, async)

Fires when Claude finishes a response. Checks:
- Was the coordinator active this session (`.coord/` exists)?
- Has `context-packet.md` been updated in the last 10 minutes?
- Are there still in-flight tasks?

If the end-of-session protocol appears skipped, it reminds Claude to save state before closing.

### Hook Configuration

Hooks are configured in `.claude/settings.local.json`. To use them in your own project, copy the hooks directory and add the hook entries to your settings file.

## Research Context

The `docs/` directory contains research notes on the design of this coordination system:

- [The Harness is Everything](docs/the-harness-is-everything.md) — Core thesis on agent harness design
- [Context-Preserving Agent Operating System](context-preserving-agent-operating-system.md) — Design for context management
- [Coordinator Control Plane System](coordinator-control-plane-system.md) — Architecture of the coordinator state machine

## License

MIT
