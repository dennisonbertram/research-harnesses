# Adaptable Features from Claude Code for the Coordinator System

**Date:** 2026-03-30
**Sources analyzed:**
- `claude-code-agent-architecture.md`
- `claude-code-prompt-patterns.md`
- `claude-code-worktree-isolation.md`

**Coordinator project:** `/Users/dennisonbertram/claude-coordinator/`

---

## Summary Table

| Category | P0 (Critical) | P1 (High Value) | P2 (Nice to Have) | Total |
|---|---|---|---|---|
| 1. Agent Spawning & Communication | 2 | 3 | 2 | 7 |
| 2. Prompt Engineering | 2 | 5 | 4 | 11 |
| 3. Worktree & Isolation | 2 | 4 | 3 | 9 |
| 4. Task Management | 1 | 3 | 2 | 6 |
| 5. Memory & Context | 1 | 3 | 3 | 7 |
| 6. Safety & Permissions | 0 | 2 | 3 | 5 |
| 7. Performance & Token Optimization | 1 | 2 | 3 | 6 |
| **Total** | **9** | **22** | **20** | **51** |

> Features marked **[WE'RE AHEAD]** indicate areas where the coordinator's current approach is more sophisticated than Claude Code's.

---

## Category 1: Agent Spawning & Communication

---

### 1.1 Named Agent Registry

**Feature name:** Named agent registry for human-readable routing

**What Claude Code does:**
Maintains an in-memory `Map<string, AgentId>` called `agentNameRegistry`. Background agents are given a `name` parameter at spawn time. The `SendMessage` tool routes by name instead of UUID. A stopped named agent is auto-resumed when a message targets it — the system transparently restarts the agent and delivers the message.

**What we have now:**
Nothing. We spawn agents via the `Agent` tool and receive results in the same call. There is no registry, no persistent named agents, and no mechanism to resume a stopped agent.

**What we'd gain:**
Long-running specialist agents (e.g., a persistent reviewer or planner) could be paused and resumed rather than respawned fresh each time. Named routing makes coordinator prompts cleaner and less brittle than referencing agent IDs.

**Implementation complexity:** Medium

**Priority:** P2

---

### 1.2 Mailbox-Based Async Communication

**Feature name:** File-based mailbox system for decoupled agent messaging

**What Claude Code does:**
Each agent has a per-agent mailbox file. Messages are written to it by the sender via `writeToMailbox()`. The system delivers queued messages to the recipient at its next tool round as user-role messages. Sender and receiver are fully decoupled — the sender doesn't need to wait for the receiver to be running. `queuePendingMessage()` holds messages for agents mid-turn.

**What we have now:**
Nothing. Agent communication is synchronous: we spawn an agent, it completes, we read its structured output. There is no asynchronous messaging, no queuing, and no way to send a message to a running agent mid-turn.

**What we'd gain:**
True async multi-agent workflows where the coordinator sends tasks to parallel agents and receives notifications when they complete, rather than blocking on each agent call. Enables fan-out patterns and interrupt-driven coordination.

**Implementation complexity:** High

**Priority:** P2

---

### 1.3 Background Agent Auto-Promotion

**Feature name:** Auto-promote long-running foreground agents to background

**What Claude Code does:**
After 120 seconds, a foreground agent call is automatically promoted to a background task. The parent receives an `async_launched` response with an `agentId` and output file path. A `<task-notification>` message arrives as a user-role message when the agent completes. The agent instructs: "Don't peek" at output files and "Don't race" by fabricating results.

**What we have now:**
Nothing. All agent calls are synchronous and blocking. Long-running worker tasks hold up the coordinator's context window.

**What we'd gain:**
The coordinator could launch multiple workers in parallel without blocking. This is especially valuable for the `delegate` phase where multiple independent tasks are launched simultaneously.

**Implementation complexity:** High (requires infrastructure changes to how agents are invoked)

**Priority:** P1

---

### 1.4 Broadcast Messaging

**Feature name:** One-to-many agent broadcast

**What Claude Code does:**
`SendMessage` accepts `to: "*"` to broadcast to all teammates simultaneously. The system resolves the roster and delivers to each. The documentation warns it has linear cost and should be used sparingly.

**What we have now:**
Nothing. There is no broadcast mechanism. To notify all agents of something, the coordinator would need to send to each one individually.

**What we'd gain:**
The coordinator could issue shutdown signals, context updates, or priority overrides to all running workers with a single call. Useful for coordinated cancellation when a blocker is discovered mid-execution.

**Implementation complexity:** Medium (depends on having mailbox infrastructure from 1.2)

**Priority:** P2

---

### 1.5 Fork Subagent with Prompt Cache Sharing

**Feature name:** Prompt-cache-aware forked subagents

**What Claude Code does:**
When `subagent_type` is omitted, the child agent inherits the parent's full conversation context and exact system prompt bytes. All fork children use identical placeholder tool_result blocks so only the final directive block differs per child. This maximizes API prompt cache hits — the comment says "Forks are cheap because they share your prompt cache." Recursive forking is blocked via `isInForkChild()` scanning for a `<fork_boilerplate>` tag.

**What we have now:**
Nothing. Every agent spawn is a fresh context with a complete briefing written from scratch. There is no mechanism to share prompt cache across related agents.

**What we'd gain:**
Substantial API cost reduction for parallel workloads where multiple workers need the same codebase context. The coordinator already pays to read context — forked workers should be able to reuse those tokens.

**Implementation complexity:** High (requires API-level changes to how subagents are invoked)

**Priority:** P1

---

### 1.6 Plan Approval Protocol Between Agents

**Feature name:** Structured plan approval exchange between agents

**What Claude Code does:**
Teammate agents in `plan` mode submit plans for leader approval before executing. The protocol uses typed discriminated-union messages: `plan_approval_response` carries approve/reject plus rationale. The leader can modify and re-submit. Workers don't proceed until their plan is approved.

**What we have now:**
**[WE'RE AHEAD]** Our coordinator is more sophisticated here. The coordinator itself reviews the planner's output, the user approves the plan at the `plan → delegate` gate, and then the coordinator enforces the contract at delegation time. Our approach has a human in the loop, not just agent-to-agent approval. The coordinator-experimental variant even requires the user to confirm the intent document before planning begins.

**What we'd gain:**
The Claude Code pattern is useful as a fallback for large parallel teams where human approval at every plan would be impractical. For our current team size, our approach is better. The gain would come from adopting the explicit typed message format for plan submissions, making the protocol machine-verifiable.

**Implementation complexity:** Low

**Priority:** P2

---

### 1.7 Graceful Shutdown Protocol

**Feature name:** Structured shutdown request/response between coordinator and agents

**What Claude Code does:**
When the leader wants to shut down a teammate, it sends a `shutdown_request` message with a request ID. The teammate processes its current work, then responds with `shutdown_response` (approve or reject). On approved shutdown, the teammate calls `gracefulShutdown()` or signals the AbortController. Teams are registered for session-cleanup to prevent orphaned processes.

**What we have now:**
Nothing. There is no graceful shutdown mechanism. Agents run to completion or are abandoned. There is no way to send a cancellation signal to a running worker.

**What we'd gain:**
When the coordinator discovers a blocker during integration (e.g., a critical finding from the reviewer that invalidates work in progress), it could signal running workers to stop cleanly rather than waiting for them to complete then discarding the result. Reduces wasted API spend.

**Implementation complexity:** Medium

**Priority:** P1

---

## Category 2: Prompt Engineering

---

### 2.1 Critical System Reminder Re-Injection

**Feature name:** Per-turn critical constraint re-injection

**What Claude Code does:**
The verification agent has a `criticalSystemReminder_EXPERIMENTAL` field that is "re-injected at every user turn." This ensures behavioral constraints (read-only mode, adversarial stance, no shortcut verification) survive context compaction. The system prompt sections machinery explicitly marks some sections as uncached and recomputed every turn with a mandatory reason string explaining why.

**What we have now:**
Nothing. Agent constraints are in the initial system prompt only. After context compaction or a long context window, critical constraints like "do not touch forbidden files" or "do not return freeform prose" could be lost.

**What we'd gain:**
Higher reliability for long-running workers on complex tasks. The output contract format and scope discipline constraints are exactly the kind of thing that erodes in long contexts. Re-injecting them each turn would make rejections of malformed output much rarer.

**Implementation complexity:** Low (prompt engineering change, no infrastructure required)

**Priority:** P0

---

### 2.2 Modular Cached Prompt Sections with Static/Dynamic Boundary

**Feature name:** Section-based prompt assembly with explicit cache boundary

**What Claude Code does:**
The system prompt is assembled from independently cacheable sections. A `__SYSTEM_PROMPT_DYNAMIC_BOUNDARY__` marker separates static sections (cacheable globally across users) from dynamic sections (per-session). Each dynamic section is wrapped in either `systemPromptSection()` (memoized until `/clear`) or `DANGEROUS_uncachedSystemPromptSection()` (recomputed every turn, requires a reason string). The agent list was moved from tool descriptions (volatile, busts cache) to attachment messages (stable tool schema).

**What we have now:**
Each agent's system prompt is a flat markdown file. There is no section abstraction, no cache awareness, and no mechanism to distinguish stable instructions from volatile context (e.g., current task state injected into the prompt).

**What we'd gain:**
Significant API cost reduction by ensuring stable instructions hit the prompt cache. More importantly, it enables a clean architecture where context (task ledger state, current files) can be injected into prompts without busting the cache for the instructional content.

**Implementation complexity:** Medium (requires templating infrastructure for agent prompts)

**Priority:** P1

---

### 2.3 Anti-Pattern Sections in Tool Descriptions

**Feature name:** "When NOT to use" sections with concrete bad examples

**What Claude Code does:**
Every major tool prompt includes explicit "When NOT to use" sections with specific bad examples and the reasoning behind each. For AgentTool: "Don't peek" (don't read output files), "Don't race" (don't fabricate results). For EnterPlanMode: side-by-side GOOD/BAD examples with `<reasoning>` tags. For TodoWriteTool: full "Examples of When NOT to Use." The philosophy is that negative examples are as valuable as positive ones.

**What we have now:**
Our agent prompts focus on what to do. The worker prompt has a discipline section and scope rules, but no "when NOT to do this" with specific bad examples. The coordinator prompt lists the task contract but doesn't enumerate the common bad patterns (like delegating without understanding, or accepting freeform output).

**What we'd gain:**
Fewer incorrect agent behaviors. Models learn as much from anti-patterns as patterns. Adding explicit bad-example sections to the coordinator and worker prompts would reduce the most common failure modes (lazy delegation, missing output fields, fabricated test results).

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P0

---

### 2.4 "Never Delegate Understanding" Coordinator Principle

**Feature name:** Anti-lazy-delegation prompt engineering

**What Claude Code does:**
The coordinator system prompt includes an explicit anti-pattern section:
```
// Anti-pattern -- lazy delegation
Agent({ prompt: "Based on your findings, fix the auth bug" })

// Good -- synthesized spec
Agent({ prompt: "Fix the null pointer in src/auth/validate.ts:42.
  The user field on Session is undefined when sessions expire..." })
```

The principle is stated explicitly: "Never delegate understanding." The coordinator must synthesize research findings into specific implementation specs. Referencing previous outputs by saying "based on your findings" is explicitly forbidden.

**What we have now:**
**[WE'RE AHEAD]** Our coordinator prompt embeds this philosophy implicitly via the task contract structure (which forces the coordinator to write explicit `scope`, `allowed_files`, and `behavioral_tests`). The briefer agent exists specifically to extract synthesis before the coordinator delegates. However, we don't have the explicit anti-pattern callout in the coordinator prompt itself. This is worth adding verbatim.

**What we'd gain:**
Explicit callout reduces the probability of the coordinator writing lazy delegation prompts, especially in long sessions where the instruction was first given many turns ago.

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P1

---

### 2.5 Decision Framework Over Rules

**Feature name:** "Blast radius" decision frameworks instead of exhaustive rules

**What Claude Code does:**
The `getActionsSection()` prompt teaches a decision framework: categorize actions by reversibility, blast radius (does it affect shared systems?), and visibility (can others see it?). The model is given the framework and then applies it to novel situations. Similarly, the fork vs. spawn decision is taught as a framework: "Will I need this output again?" rather than as rules about task size.

**What we have now:**
Our prompts are primarily rule-based. The coordinator has a list of review triggers, the worker has a list of scope discipline rules, etc. These work well for anticipated situations but don't generalize as well to novel edge cases.

**What we'd gain:**
More robust behavior in novel situations the prompts didn't anticipate. A coordinator that has internalized a "reversibility / blast-radius" framework will make better decisions about when to ask for user approval on unexpected situations, even if the specific situation isn't in the rules list.

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P1

---

### 2.6 Verification Anti-Shortcut Prompt Engineering

**Feature name:** Adversarial self-aware verification agent prompt

**What Claude Code does:**
The verification agent prompt explicitly documents the agent's own failure modes:
- "verification avoidance" — claiming something is verified without running it
- "seduced by the first 80%" — stopping when things mostly work
- Specific rationalizations to watch for: "The code looks correct based on my reading" → "reading is not verification. Run it."
- "If you catch yourself writing an explanation instead of a command, stop."
- Requires command output blocks for every check — reports without command output are rejected.

**What we have now:**
Our reviewer prompt has strong discipline rules but doesn't name its own failure modes. Our system-tester prompt says "Run real tests, don't read test files" but doesn't explicitly name the failure pattern it's preventing. The worker-experimental prompt has meaningful failure mode definitions (import errors vs behavioral failures) but doesn't name the verification-avoidance pattern.

**What we'd gain:**
Higher-quality verification outputs. Naming the failure mode ("verification avoidance") makes the agent recognize it when it's about to happen. This is the most specific and actionable technique in the Claude Code prompt corpus.

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P0

---

### 2.7 Scratchpad-Then-Output Pattern

**Feature name:** XML-tagged scratchpad sections stripped before consumption

**What Claude Code does:**
Compact/summarization prompts instruct the model to write `<analysis>` (scratchpad, stripped before use) then `<summary>` (preserved). The scratchpad section improves output quality by giving the model room to reason before committing to output. The structure is: `NO_TOOLS_PREAMBLE` + `<analysis>` instructions + `<summary>` instructions + `NO_TOOLS_TRAILER` (repeats critical constraint at end). The analysis tag contents are stripped before the summary is saved.

**What we have now:**
Nothing explicit. Our agents produce structured output directly without a designated scratchpad phase. Some agents (reviewer, planner) naturally reason in their output, but there's no mechanism to separate scratchpad from deliverable.

**What we'd gain:**
Higher-quality outputs from agents that need to reason before committing. The planner, reviewer, and intent-validator especially would benefit — they make complex judgments that could be improved by explicit prior-to-output reasoning. The scratchpad is free tokens; the output is what gets used.

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P1

---

### 2.8 False-Claims Mitigation in Both Directions

**Feature name:** Bidirectional false-claims mitigation

**What Claude Code does:**
A dedicated prompt section addresses both failure modes:
- Don't fabricate success: "Never claim 'all tests pass' when output shows failures."
- Don't hedge confirmed success: "When a check did pass, state it plainly — do not hedge confirmed results."
The framing is explicit: attack false positives AND false negatives in reporting.

**What we have now:**
Our worker prompt says "if tests fail, say so" implicitly via the output contract. Our reviewer prompt says "if the changes look solid, say so clearly — don't invent problems." But we don't have the explicit bidirectional framing in a single place.

**What we'd gain:**
Reduces both overconfident workers (who claim tests pass when they fail) and underconfident reviewers (who add spurious hedges to solid results). The bidirectional framing is more effective than a single-direction warning.

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P1

---

### 2.9 Numeric Length Anchors

**Feature name:** Numeric output-length constraints to reduce verbosity

**What Claude Code does:**
Internal users get explicit numeric anchors: "keep text between tool calls to <=25 words." Research shows these produce approximately 1.2% output token reduction. Comments in the codebase are tagged `@[MODEL LAUNCH]` to indicate these may need adjustment when new models launch. These are applied to the coordinator specifically, not workers.

**What we have now:**
Our efficiency rules say "keep coordinator output structured and concise" but provide no numeric anchor. The coordinator tends to produce verbose transition announcements and phase narration.

**What we'd gain:**
Reduced coordinator verbosity, particularly in transition announcements between phases. The coordinator's output goes into the user's session context; keeping it lean preserves token budget for actual work.

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P2

---

### 2.10 Model-Specific Prompt Tuning Tags

**Feature name:** `@[MODEL LAUNCH]` maintenance annotation pattern

**What Claude Code does:**
Prompt sections that work around specific model behaviors are tagged `@[MODEL LAUNCH]` with a comment explaining what model behavior they address and what version removes the need. Example: "capy v8 thoroughness counterweight" and "False-claims mitigation for Capybara v8 (29-30% FC rate vs v4's 16.7%)." This creates a maintenance discipline — tagged sections get reviewed on every model upgrade.

**What we have now:**
Nothing. Agent prompts don't distinguish between instructions that are universally correct and instructions that compensate for specific model behaviors. When models change, it's unclear which prompt sections may become unnecessary or counterproductive.

**What we'd gain:**
Lower maintenance debt as models improve. Sections that compensate for current model weaknesses can be identified and removed on model upgrades rather than accumulating indefinitely.

**Implementation complexity:** Low (annotation/comment discipline, no code changes)

**Priority:** P2

---

### 2.11 Conditional Prompt Variants by User Sophistication

**Feature name:** User-type-aware prompt verbosity

**What Claude Code does:**
Prompts fork on `USER_TYPE === 'ant'` (internal/expert) vs external (novice). Internal users get terse prompts pointing to skills, stricter output rules, and assertiveness guidance. External users get verbose step-by-step inline instructions, gentler efficiency rules, and full workflow walkthroughs. The principle: "Tune prompt verbosity and tone to the user sophistication level."

**What we have now:**
Single prompt variants only. The coordinator has a somewhat intermediate verbosity. No mechanism to adapt to user sophistication.

**What we'd gain:**
Better experience for both expert and novice users. An expert user doesn't need the coordinator to explain why it's asking a clarifying question — they need the question. A novice user benefits from more narration about what's happening.

**Implementation complexity:** Low (add conditional sections to agent prompts, gate on a setting)

**Priority:** P2

---

### 2.12 Tool Routing via Redundant Cross-References

**Feature name:** Bidirectional tool routing instructions

**What Claude Code does:**
When specialized tools overlap with a general tool (e.g., Grep vs Bash), both the source tool (Bash) and the target tool (Grep) mention the routing. The BashTool prompt explicitly says "use Grep NOT grep" and lists the alternatives. The rationale: redundancy is intentional here — the model sees the routing instruction from both sides.

**What we have now:**
Our agent tool allowlists (`tools: Read, Edit, Write, Bash, Glob, Grep`) constrain which tools each agent can use, which is more restrictive than routing instructions. However, within agents that have multiple tools (like the worker), there are no routing instructions between overlapping tools.

**What we'd gain:**
More consistent tool selection within agents that have overlapping capabilities. Particularly relevant for the worker and briefer agents which have both Read and Bash, or both Grep and Bash.

**Implementation complexity:** Low (prompt engineering change only)

**Priority:** P2

---

## Category 3: Worktree & Isolation

---

### 3.1 Canonical Git Root Resolution

**Feature name:** Always resolve to main repo root before creating worktrees

**What Claude Code does:**
`findCanonicalGitRoot()` (distinct from `findGitRoot()`) is used for all agent worktree creation. It resolves to the main repo root even when called from inside an existing worktree. This ensures all agent worktrees land in `<mainRepo>/.claude/worktrees/`, never nested inside another worktree's path. This also ensures stale cleanup can find them.

**What we have now:**
We use `isolation: "worktree"` on the `Agent` tool call, which delegates worktree creation to the Claude Code runtime. We don't have visibility into whether canonical root resolution is used, or control over where worktrees are created.

**What we'd gain:**
If we ever implement our own worktree management (e.g., in the coordinator's startup or session management tooling), canonical root resolution must be used. Without it, nested worktrees can cause path resolution failures and cleanup misses.

**Implementation complexity:** Low (if building own tooling) / None (if relying on runtime)

**Priority:** P1

---

### 3.2 Fail-Closed Worktree Change Detection

**Feature name:** Default-to-preserve on ambiguous worktree state

**What Claude Code does:**
`hasWorktreeChanges()` returns `true` on git command failure — preserving the worktree rather than deleting it. `countWorktreeChanges()` returns `null` on failure, treated as "unknown, assume unsafe." The ExitWorktreeTool refuses removal if changes can't be verified. Every safety check defaults to "preserve data." The rule: fail closed.

**What we have now:**
We rely on the Claude Code runtime for cleanup behavior. If a worker's worktree has changes, the runtime should preserve it. But we have no explicit policy or documentation about what happens if git commands fail during cleanup.

**What we'd gain:**
If we add any coordinator-side worktree management or cleanup, the fail-closed principle must be the explicit policy. Workers occasionally fail mid-task, and their partial work should be recoverable. Documenting this policy also makes it auditable.

**Implementation complexity:** Low (policy/documentation change for manual worktree ops, code change for any custom tooling)

**Priority:** P1

---

### 3.3 .worktreeinclude for Config Propagation

**Feature name:** Copy gitignored files (secrets, configs) to agent worktrees

**What Claude Code does:**
A `.worktreeinclude` file (gitignore syntax) in the repo root specifies which gitignored files should be copied to new worktrees. This is the primary mechanism for propagating `.env` files, local config files, and secrets to workers. It runs as part of `performPostCreationSetup()` after every worktree creation.

**What we have now:**
Nothing. Workers that need `.env` files or local configs will find them missing in their worktree. This likely causes silent failures where workers run against different configuration than the main checkout.

**What we'd gain:**
Workers actually run with the same environment as the main repo. This is especially important for workers that spawn services, run integration tests, or use API keys. Without it, tests that pass in the main checkout may fail in the worktree with misleading errors.

**Implementation complexity:** Low (add a `.worktreeinclude` file to each project using the coordinator)

**Priority:** P0

---

### 3.4 Symlink Large Directories to Worktrees

**Feature name:** Symlink `node_modules` and other large dirs into agent worktrees

**What Claude Code does:**
`settings.worktree.symlinkDirectories` is a configurable list of directories to symlink from the main repo into each new worktree instead of copying. The primary use case is `node_modules` — without symlinks, each parallel agent creates a full copy, consuming gigabytes of disk. This runs during `performPostCreationSetup()`.

**What we have now:**
Nothing. Workers with worktrees that need `node_modules` likely run `npm install` from scratch (if they do it at all), or fail when packages are missing.

**What we'd gain:**
Faster worker startup (no `npm install` required) and dramatically reduced disk usage for JavaScript/TypeScript projects with many parallel agents. For a project with a 500MB `node_modules`, running 4 parallel agents wastes 2GB of disk without symlinks.

**Implementation complexity:** Low (configure coordinator-settings.json or add to worktree setup)

**Priority:** P1

---

### 3.5 Stale Worktree Cleanup with Pattern-Based Safety

**Feature name:** Periodic stale agent worktree cleanup with safe targeting

**What Claude Code does:**
`cleanupStaleAgentWorktrees()` runs periodically (30-day default cutoff). It only targets worktrees matching ephemeral patterns (`agent-a<7hex>`, `wf_<runId>-<idx>`, `bridge-<id>`) — never user-named worktrees. Before deleting, it checks for tracked changes via `git status -uno` and unpushed commits via `git rev-list HEAD --not --remotes`. Skips on any ambiguous state. Runs `git worktree prune` at the end.

**What we have now:**
Nothing. Worktrees created by workers accumulate indefinitely. In a project with many sessions, this could add up to significant disk usage.

**What we'd gain:**
Automatic disk hygiene. Since we use the Claude Code runtime for worktree isolation, this is mostly already handled — but if the project adds any coordinator-managed worktrees (e.g., for session branching), stale cleanup with the fail-closed pattern should be used.

**Implementation complexity:** Medium (if building own cleanup tooling)

**Priority:** P2

---

### 3.6 Mtime Bumping on Agent Resume

**Feature name:** Bump worktree mtime when agent resumes to prevent stale cleanup

**What Claude Code does:**
When an agent with a worktree is resumed via `resumeAgentBackground()`, the worktree's mtime is bumped via `utimes()`. This prevents the stale cleanup from deleting an active worktree just because it was created long ago (e.g., a worker that was paused for days before resuming).

**What we have now:**
Nothing. If we add stale cleanup and resume functionality, this detail would be needed. Currently not applicable since we don't have persistent agents.

**What we'd gain:**
Correctness if resume functionality is added. Without mtime bumping, a resumed agent could have its worktree deleted by concurrent stale cleanup.

**Implementation complexity:** Low (simple file operation)

**Priority:** P2

---

### 3.7 Worktree Branch Naming with -B Force Reset

**Feature name:** Use `-B` flag (not `-b`) to reset orphan worktree branches

**What Claude Code does:**
Worktrees are created with `git worktree add -B worktree-<slug> <path> <baseBranch>`. The `-B` flag force-creates or resets the branch if it already exists as an orphan from a previous run. This eliminates a common error path where re-creating a worktree with the same name fails because the branch still exists.

**What we have now:**
We rely on the Claude Code runtime. However, if we add any custom worktree creation scripts or coordinator-side branching, the `-B` convention should be used.

**What we'd gain:**
Eliminates "branch already exists" failures on worktree recreation. Particularly relevant for coordinator sessions that create multiple worktrees with predictable names across sessions.

**Implementation complexity:** Low (one-line change to any custom worktree scripts)

**Priority:** P2

---

### 3.8 Independent AbortControllers Per Agent Turn

**Feature name:** Two-tier abort: lifecycle abort vs. current-turn abort

**What Claude Code does:**
`InProcessTeammateTask` gets two independent `AbortController` instances:
- `abortController`: kills the entire agent lifecycle
- `currentWorkAbortController`: aborts only the current turn, leaving the agent alive

This enables "interrupt current work without killing the agent" — the agent remains available to receive new tasks after the current one is cancelled.

**What we have now:**
Nothing. Agent calls are atomic — either the agent runs to completion or we abandon it. There is no mechanism to interrupt a running worker without discarding the agent entirely.

**What we'd gain:**
The coordinator could cancel a worker's current task (e.g., when a higher-priority blocker is discovered) and re-assign it a new task without paying the startup cost of spawning a fresh agent.

**Implementation complexity:** High (requires runtime support)

**Priority:** P2

---

### 3.9 CWD Override via Context (Not process.chdir)

**Feature name:** AsyncLocalStorage-based CWD isolation for parallel agents

**What Claude Code does:**
Multiple agents can run in the same process with different working directories using `runWithCwdOverride()` — almost certainly an AsyncLocalStorage-based context override rather than `process.chdir()`. This is critical: `process.chdir()` is global state and would cause chaos with parallel agents. Each agent's filesystem operations resolve relative to its own context-local cwd.

**What we have now:**
We rely on the Claude Code runtime for this. When we use `isolation: "worktree"`, the runtime handles cwd isolation internally. This is already handled correctly.

**What we'd gain:**
Awareness of this pattern is important if we ever add coordinator-side file operations that run during parallel worker execution. Any coordinator code that touches the filesystem must not assume a single global cwd.

**Implementation complexity:** None (already handled by runtime)

**Priority:** P1 (awareness, not implementation)

---

## Category 4: Task Management

---

### 4.1 Task Dependency Graph (blocks / blockedBy)

**Feature name:** Explicit task dependency edges in the task ledger

**What Claude Code does:**
Each task has `blocks` and `blockedBy` arrays, plus `addBlocks` / `addBlockedBy` mutation operations. The TaskList view resolves blocked-by relationships and removes completed blockers from display. When a task is marked complete, dependent tasks automatically become eligible (their blocker is resolved). When the last task in a 3+ task list is completed and none was a verification step, a nudge is added to spawn the verification agent.

**What we have now:**
Our `task-ledger.json` has task statuses (`pending`, `in-flight`, `blocked`, `done`, `failed`), but we don't have explicit dependency edges. The coordinator manually tracks "which tasks must complete first" via the task contract's `dependencies` field, but this isn't enforced or tracked in the ledger itself.

**What we'd gain:**
The coordinator could automatically unblock tasks when their dependencies complete, rather than manually checking the dependency list each time. The "auto-nudge to spawn verification" pattern is especially useful — we'd never miss the intent-validator at session close.

**Implementation complexity:** Medium (update task ledger schema and coordinator logic)

**Priority:** P1

---

### 4.2 Task `activeForm` for Status Display

**Feature name:** Present-continuous status form for human-readable status line

**What Claude Code does:**
Each task has an `activeForm` field: a present-continuous description for spinner/status display (e.g., "Running tests", "Analyzing codebase"). This is separate from the `subject` (imperative title) and `description` (full details). It's purely for UI/status display.

**What we have now:**
Tasks in our ledger have `status` values (`in-flight`, `blocked`, etc.) but no human-readable active form. When multiple workers run in parallel, there's no easy way to express "what each one is doing right now" for a status display.

**What we'd gain:**
Better visibility during parallel execution. The coordinator-experimental variant spawns multiple agents in parallel, and knowing "TASK-003: Implementing auth middleware" vs just "in-flight" makes it much easier to monitor progress.

**Implementation complexity:** Low (add field to task contract and ledger schema)

**Priority:** P2

---

### 4.3 Task Metadata Key-Value Store

**Feature name:** Arbitrary metadata on tasks (keys set to null delete them)

**What Claude Code does:**
Tasks have a `metadata` field: arbitrary key-value pairs. Keys set to `null` are deleted. This allows agents to annotate tasks with contextual information without changing the core schema. Example uses: storing the worktree path, the reviewer's finding count, the commit hash of completed work.

**What we have now:**
Our `tasks/TASK-XXX.json` artifact files contain structured output from workers, but there's no lightweight metadata annotation on the task itself in the ledger. Attaching context to a task requires writing a full artifact file.

**What we'd gain:**
Lightweight task annotations. The coordinator could attach review outcomes, worktree paths, and commit hashes directly to the task record without needing a full artifact file. Simplifies queries like "which tasks have been reviewed?" or "what worktree does TASK-003 live in?"

**Implementation complexity:** Low (schema change to task ledger)

**Priority:** P2

---

### 4.4 Verification Nudge When Last Task Completes

**Feature name:** Auto-nudge to spawn verification when task list completes

**What Claude Code does:**
When the last task in a 3+ task list is marked complete and none of the tasks was a verification step, the `TaskUpdate` tool result includes an automatic nudge: "Consider spawning the verification agent." This is a guard against the common failure mode of completing implementation tasks and forgetting verification.

**What we have now:**
The coordinator-experimental's state machine includes an explicit `validate` phase with the intent-validator. But the transition is manual — the coordinator must remember to run it. There is no automatic trigger.

**What we'd gain:**
Fewer sessions that close without running the intent-validator. The pattern ensures the coordinator doesn't skip validation even when rushing to close a session. Given how frequently this kind of "last thing before closing" check gets skipped in practice, an automatic nudge adds meaningful insurance.

**Implementation complexity:** Low (add check to the integrate phase logic)

**Priority:** P1

---

### 4.5 `_internal` Task Filtering

**Feature name:** Filter internal bookkeeping tasks from user-visible task list

**What Claude Code does:**
`TaskList` filters out tasks with `_internal` metadata. This allows the system to create internal tracking tasks (e.g., "waiting for MCP connection", "cleanup in progress") that appear in the task graph but not in user-facing displays.

**What we have now:**
Our task ledger doesn't distinguish between user-facing tasks and internal bookkeeping. If we add coordinator-internal state tasks (e.g., a "session context write" task spawned by the scribe), they'd pollute the visible task list.

**What we'd gain:**
Cleaner task list visibility. As the system grows more sophisticated and adds internal bookkeeping tasks, this prevents them from confusing the user.

**Implementation complexity:** Low (filter convention in task ledger queries)

**Priority:** P2

---

### 4.6 Task Owner Auto-Assignment

**Feature name:** Auto-assign task owner when agent marks in_progress

**What Claude Code does:**
When a teammate marks a task `in_progress` without explicitly providing an `owner`, the system auto-sets the owner to the calling teammate. This ensures the task list always reflects who's working on what, even when agents don't explicitly claim ownership.

**What we have now:**
Our task ledger has task IDs and statuses, but no owner tracking. When the coordinator delegates a task, it knows which worker was spawned for it, but this isn't recorded in the ledger.

**What we'd gain:**
Visibility into which agent owns each in-flight task. This matters for parallel execution audits and for the coordinator to know who to follow up with if a task is stuck.

**Implementation complexity:** Low (add `owner` field to task ledger entries, populate at delegation time)

**Priority:** P1

---

## Category 5: Memory & Context

---

### 5.1 Three-Scope Persistent Agent Memory

**Feature name:** User / project / local scoped agent memory files

**What Claude Code does:**
Agents can have persistent memory at three scopes:
- `user`: `~/.claude/agent-memory/{agentType}/` — cross-project learnings, private to user
- `project`: `.claude/agent-memory/{agentType}/` — shared via VCS, available to whole team
- `local`: `.claude/agent-memory-local/{agentType}/` — machine-specific, not in VCS

Memory is loaded at spawn time via `loadAgentMemoryPrompt()`. When memory is enabled, `FileWrite`, `FileEdit`, and `FileRead` tools are automatically injected even if the agent has a restricted tool allowlist.

**What we have now:**
We have the `.coord/learning-inbox.jsonl` and `docs/context/repo-practices.md` as forms of durable memory, but they're coordinator-level, not per-agent-type. There's no mechanism for, say, the reviewer to accumulate learnings about the codebase's patterns across sessions, or for the planner to remember architectural decisions.

**What we'd gain:**
Agent-specific knowledge that compounds across sessions. The planner would accumulate architectural insights. The reviewer would accumulate known false-positive patterns. The coordinator wouldn't need to re-brief agents about project conventions it already paid tokens to teach.

**Implementation complexity:** Medium (integrate with Claude Code's memory system or implement an analogous file-based system)

**Priority:** P1

---

### 5.2 Memory Snapshot System for Team Onboarding

**Feature name:** Shareable agent memory snapshots for consistent team onboarding

**What Claude Code does:**
Project-level snapshots at `.claude/agent-memory-snapshots/{agentType}/`. When a new agent instance starts with no local memory, `checkAgentMemorySnapshot()` copies the snapshot to local memory (initialize path). When a newer snapshot is available, it can prompt for update. Snapshots enable team consistency — the team lead's accumulated learnings can be shared with new instances.

**What we have now:**
**[WE'RE AHEAD]** Our `docs/context/repo-practices.md` is a manually curated equivalent — a VCS-committed file that captures accumulated conventions. The learning promotion system explicitly handles moving knowledge from the ephemeral inbox to this durable doc. This is a more intentional and higher-quality approach than an automatic memory snapshot, since it involves deliberate curation rather than automatic accumulation.

**What we'd gain:**
The Claude Code pattern adds per-agent-type snapshots, which is more granular than our single `repo-practices.md`. If different agent types accumulate different kinds of knowledge (the planner accumulates architectural patterns; the reviewer accumulates common bug classes), separate snapshots would be cleaner. However, our curated approach is more trustworthy.

**Implementation complexity:** Low (add agent-type directories under `.claude/agent-memory/`)

**Priority:** P2

---

### 5.3 Memory Drift Awareness Instructions

**Feature name:** "Verify before acting on memory" prompt instructions

**What Claude Code does:**
The memory system prompt explicitly warns:
- "Memory records can become stale — verify before answering"
- "Before recommending from memory" section: grep for functions/files/flags before recommending them
- "What NOT to save" section: code patterns, git history, debugging solutions (derivable from cwd)
- Even when user asks to save excluded content: "ask what was surprising or non-obvious about it"

**What we have now:**
Our `context-packet.md` and `docs/context/` files carry the same staleness risk, but we don't have explicit memory-drift awareness instructions in any agent. The coordinator could act on stale context packet information without verifying it.

**What we'd gain:**
Higher reliability when resuming sessions. If the coordinator reads a context packet from 3 sessions ago that says "TASK-003 is in-flight," it should verify current task state rather than assuming it's still correct.

**Implementation complexity:** Low (prompt engineering change in coordinator prompt)

**Priority:** P1

---

### 5.4 Auto-Memory MEMORY.md with 200-Line Cap

**Feature name:** Automatic session notes file with enforced size limit

**What Claude Code does:**
The `MEMORY.md` auto-memory file is loaded into the system prompt. It has a 200-line / 25KB hard cap with truncation warnings when approaching the limit. The memory system defines four types: user (role, goals, preferences), feedback (corrections AND confirmations), project (ongoing work), reference (pointers to external systems).

**What we have now:**
Our `context-packet.md` is the equivalent, but without a size cap. It's written by a scribe at session close and read at startup. There's no enforcement preventing it from growing unbounded across sessions.

**What we'd gain:**
Predictable context overhead at session startup. A context packet that grows unbounded will eventually consume a significant fraction of the coordinator's context window, leaving less room for actual work.

**Implementation complexity:** Low (add size check to scribe instructions for context-packet.md)

**Priority:** P1

---

### 5.5 Feedback Memory: Record Confirmations Not Just Corrections

**Feature name:** Capture positive confirmations in learning inbox, not just problems

**What Claude Code does:**
The feedback memory type explicitly records both corrections AND confirmations. The instruction says "watch for quieter confirmations" — when the user approves an approach or affirms a decision without explicitly noting it. The explicit framing: positive confirmations are as learnable as negative corrections.

**What we have now:**
Our learning inbox and its categories (`practice`, `issue`, `pattern`, `decision`) don't explicitly distinguish corrections from confirmations. The coordinator likely records issues and patterns but may miss positive affirmations that signal "this is the right way to do this in this project."

**What we'd gain:**
More complete learning signal. Projects develop successful patterns through both corrections and confirmations. Capturing confirmations makes the learnings more actionable and less negatively biased.

**Implementation complexity:** Low (prompt engineering change in coordinator learning promotion section)

**Priority:** P2

---

### 5.6 CLAUDE.md @include Directive System

**Feature name:** `@include` directives in context files for composability

**What Claude Code does:**
Memory files can include other files using `@path`, `@./relative`, `@~/home`, `@/absolute`. Circular references are prevented. Only text file extensions allowed. This enables a modular context file architecture where `repo-practices.md` can `@include` a language-specific style guide without duplicating content.

**What we have now:**
Our context files are standalone. To include content from another file, the coordinator must read both files separately (via briefer) or maintain duplicated content.

**What we'd gain:**
Composable context files. A project could have `docs/context/repo-practices.md` that `@includes` `docs/context/typescript-conventions.md` and `docs/context/testing-conventions.md`. Reduces maintenance burden when conventions are split across logical domains.

**Implementation complexity:** Medium (requires implementing an include resolver in the briefer or in the coordinator startup protocol)

**Priority:** P2

---

### 5.7 "What NOT to save" in Learning Inbox

**Feature name:** Explicit exclusion criteria for learning promotion

**What Claude Code does:**
The memory system has an explicit "What NOT to save" section: code patterns, git history, debugging solutions (things derivable from the current codebase state). The reasoning: saving derivable information creates stale records that could be confidently wrong later. Even when the user explicitly asks to save excluded content, the agent asks "what was surprising or non-obvious about it" to extract the non-derivable insight.

**What we have now:**
Our learning promotion process decides what to promote from the inbox to durable docs, but there are no explicit exclusion criteria. The scribe writes whatever the coordinator sends it. The coordinator might accumulate low-value or derivable-from-code insights that add noise to `repo-practices.md`.

**What we'd gain:**
Higher signal-to-noise ratio in durable docs. `repo-practices.md` would contain only non-obvious conventions that aren't derivable from reading the code — the truly valuable knowledge that amortizes well across sessions.

**Implementation complexity:** Low (prompt engineering change in coordinator learning promotion section)

**Priority:** P2

---

## Category 6: Safety & Permissions

---

### 6.1 Per-Agent Tool Allowlist Enforcement

**Feature name:** Allowlist + denylist composition for agent tool access

**What Claude Code does:**
Agents define both `tools` (allowlist) and `disallowedTools` (denylist). The effective set is `tools.filter(t => !denySet.has(t))`. Special value `tools: ['*']` means all tools. Three restriction levels apply globally: `ALL_AGENT_DISALLOWED_TOOLS`, `CUSTOM_AGENT_DISALLOWED_TOOLS`, and `ASYNC_AGENT_ALLOWED_TOOLS` (whitelist for background agents that can't show permission prompts).

**What we have now:**
**[WE'RE AHEAD]** Our agent frontmatter already implements the `tools:` allowlist pattern that Claude Code uses. Coordinator: `Agent, Read, Glob, Grep` (read-only). Briefer: `Read, Glob, Grep`. Scribe: `Read, Write`. Reviewer: `Read, Bash, Glob, Grep`. This is solid and mirrors Claude Code's approach directly.

**What we'd gain:**
The specific addition we're missing: explicit `disallowedTools` for additive filtering, and the ASYNC_AGENT_ALLOWED_TOOLS whitelist concept. If we add background/async agent modes, background agents should get restricted tool sets (no tools that require interactive permission prompts).

**Implementation complexity:** Low (add disallowedTools frontmatter to relevant agents)

**Priority:** P2

---

### 6.2 `Agent(x,y)` Syntax for Sub-Agent Type Restrictions

**Feature name:** Restrict which agent types a child agent can spawn

**What Claude Code does:**
Parent agents can restrict which sub-agents a child can spawn via `allowedAgentTypes` on the tool definition. The `Agent(AgentName)` deny syntax in permission rules blocks specific agent types. This prevents workers from spawning coordinators, or prevents certain agents from spawning high-privilege agents.

**What we have now:**
Nothing. Workers have access to the `Agent` tool and could theoretically spawn any agent, including other coordinators. The coordinator-experimental relies on workers not abusing this, but there's no enforcement.

**What we'd gain:**
Prevents scope expansion through agent-spawning. A worker that spawns a coordinator is circumventing the task contract boundary. Restricting worker's Agent tool to specific safe agent types (e.g., only allowing workers to spawn sub-briefers) closes this path.

**Implementation complexity:** Low (add agent type restrictions to tool definitions)

**Priority:** P1

---

### 6.3 Permission Mode Inheritance Chain

**Feature name:** Explicit precedence rules for permission mode inheritance

**What Claude Code does:**
Explicit inheritance chain: parent's `bypassPermissions` and `acceptEdits` always override agent-defined permission mode. Async agents get `shouldAvoidPermissionPrompts` since they can't show UI. Fork agents use `permissionMode: 'bubble'` to surface prompts to parent terminal. Agent definitions can set their own `permissionMode` within these constraints.

**What we have now:**
Our `coordinator-settings.json` sets `deny: ["Edit", "Write", "Bash", "NotebookEdit", "MultiEdit"]` — applying read-only constraints to the coordinator itself. Workers have full tool access by virtue of their agent definition. The inheritance model is implicit.

**What we'd gain:**
Explicit documentation of the permission hierarchy. More importantly, the `permissionMode: 'bubble'` concept (surfacing prompts to parent terminal) would be useful for scenarios where a worker encounters a sensitive operation during a long background task. Currently, background workers must either auto-approve or fail.

**Implementation complexity:** Medium (depends on runtime support)

**Priority:** P2

---

### 6.4 MCP Server Availability Filtering

**Feature name:** Filter agents that require unavailable MCP servers

**What Claude Code does:**
Before an agent can be selected, it's filtered by `requiredMcpServers` — if the agent requires an MCP server that isn't available, it's removed from the candidate set rather than crashing when called. If the server is still `pending` (connecting), the system polls for up to 30 seconds. Graceful degradation: "MCP server unavailable? Agent filtered out, not crashed."

**What we have now:**
Our ui-tester and ux-tester agents require `agent-browser` to be available. If it's not, they'll fail mid-execution. There's no pre-spawn availability check.

**What we'd gain:**
The coordinator could proactively detect that browser automation is unavailable and skip or downgrade the UI/UX testing phase, rather than spawning agents that will fail. This is especially relevant in CI environments.

**Implementation complexity:** Medium (add availability pre-check before spawning test agents)

**Priority:** P2

---

### 6.5 Destructive Command Warnings

**Feature name:** Pattern-based detection and human-readable warnings for destructive operations

**What Claude Code does:**
`destructiveCommandWarning.ts` detects patterns like `Remove-Item with -Recurse -Force`, `git reset --hard`, `Stop-Computer` and adds human-readable warnings in the permission dialog (e.g., "Note: may recursively force-remove files"). These are purely informational — they don't block auto-approval but surface the risk to the user.

**What we have now:**
Nothing. Workers can run any bash command with no special warning for destructive operations. The reviewer might catch post-hoc, but there's no pre-execution warning.

**What we'd gain:**
A lightweight safety net for the most catastrophic operations (mass file deletion, hard resets). Even just a warning in the structured output contract ("this task runs git reset --hard") would give the coordinator pause to confirm with the user.

**Implementation complexity:** Medium (would require intercepting bash commands in workers)

**Priority:** P2

---

## Category 7: Performance & Token Optimization

---

### 7.1 `omitClaudeMd: true` Equivalent for Read-Only Agents

**Feature name:** Skip loading CLAUDE.md for agents that don't need it

**What Claude Code does:**
The Explore and Plan built-in agents have `omitClaudeMd: true`. Given 34M+ spawns fleet-wide, this saves 5-15 Gtok/week. The rationale: read-only codebase search agents don't need project-level instructions, they just need the codebase. Loading CLAUDE.md wastes tokens for no benefit.

**What we have now:**
All our agents load the full CLAUDE.md (global user instructions file at `~/.claude/CLAUDE.md`) including the subagent-first architecture instructions, deployment rules, iOS simulator limitations, etc. These are irrelevant to the briefer (which just reads files), the scribe (which just writes files), and the planner (which reads code).

**What we'd gain:**
Reduced token waste for high-frequency agents like briefer and scribe. The briefer is spawned multiple times per session. Loading 3KB of global coordinator instructions every time is waste. In a long session with 20+ briefer spawns, this adds up.

**Implementation complexity:** Low (add CLAUDE.md disable flag to relevant agent frontmatter, if supported)

**Priority:** P0

---

### 7.2 Git Status Omission from Read-Only Agent Context

**Feature name:** Omit git status injection from agents that don't need it

**What Claude Code does:**
Git status is omitted from the Explore and Plan agents' system context, saving 1-3 Gtok/week fleet-wide. The reasoning: agents that are reading the codebase don't need to know the working tree status. This is different from `omitClaudeMd` — it specifically targets the git-status injection that Claude Code adds to its standard context block.

**What we have now:**
All agents likely receive the standard Claude Code context block that includes git status. The briefer doesn't need to know there are 3 modified files. The scribe doesn't need to know there are uncommitted changes.

**What we'd gain:**
Small but consistent token savings for high-frequency agents. Compounded across all briefer and scribe invocations in a session, this reduces cost and slightly reduces context noise.

**Implementation complexity:** Low (if supported by agent frontmatter)

**Priority:** P2

---

### 7.3 Budget-Managed Dynamic Content Injection

**Feature name:** Hard character budget for dynamic content injected into prompts

**What Claude Code does:**
The SkillTool allocates exactly 1% of the context window (in characters) for skills list injection. Per-entry hard cap of 250 chars for descriptions. Bundled (critical) skills are never truncated; user skills are truncated to fit; extreme case: names-only. The principle: when injecting variable-length content, enforce strict budgets. Prioritize critical entries. Degrade gracefully.

**What we have now:**
Nothing. When the coordinator injects the task ledger state, active plan content, or briefing output into worker prompts, there's no budget enforcement. A large active plan could consume a significant fraction of the worker's context window before it even starts working.

**What we'd gain:**
Predictable context budgets for workers. Workers with heavily loaded task contracts won't run out of context mid-task. The coordinator can prioritize what to include when the task context is too large.

**Implementation complexity:** Medium (requires adding budget-aware truncation to coordinator prompt assembly)

**Priority:** P1

---

### 7.4 Agent List as Attachment Messages (Not Tool Descriptions)

**Feature name:** Move volatile agent metadata from tool schema to attachment messages

**What Claude Code does:**
The agent list was 10.2% of fleet cache_creation tokens. When MCP/plugin changes mutated the list, it busted the tool-schema cache. Solution: `shouldInjectAgentListInMessages()` moves the agent list from the tool description (volatile, part of tool schema) to an `agent_listing_delta` attachment message (stable tool schema, volatile message). Keeps tool schema cache-stable.

**What we have now:**
Nothing analogous, since our agent definitions live in static frontmatter files. However, if the coordinator's prompt includes a list of available agents and their capabilities, that list should be injected as a dynamic message rather than baked into the static system prompt.

**What we'd gain:**
If the agent roster changes (new agents added, experimental agents enabled), the tool schema cache isn't busted. Relevant if the coordinator-experimental or coordinator frontmatter description includes the agent roster inline.

**Implementation complexity:** Low (prompt engineering architecture change)

**Priority:** P2

---

### 7.5 Haiku for Low-Cognitive-Load Agents

**Feature name:** Use fast/cheap models for agents with mechanical tasks

**What Claude Code does:**
Explore agent: `haiku` model (or `inherit` for internal users). Rationale: read-only codebase search doesn't require heavy reasoning. `claude-code-guide` (help/docs agent): haiku model. `statusline-setup`: sonnet. The pattern: match model capability to task cognitive load. Haiku for mechanical tasks, sonnet for implementation, opus for complex orchestration.

**What we have now:**
Scribe: `haiku` — this is correct and already implemented. Briefer: `sonnet` — likely over-powered for most briefer tasks (reading files and summarizing). Planner: `sonnet` — appropriate. Coordinator: `opus` — appropriate. The scribe is the only agent already using haiku.

**What we'd gain:**
Cost reduction by moving the briefer to haiku for simple file-reading operations. The briefer's job is to read files and return structured summaries — this is well within haiku's capability for most cases. In a session with 10 briefer invocations, switching to haiku is significant cost savings.

**Implementation complexity:** Low (change `model` frontmatter in briefer.md)

**Priority:** P1

---

### 7.6 Effort Level Control (`effort: low | medium | high`)

**Feature name:** Per-agent thinking effort control

**What Claude Code does:**
Agent definitions support `effort: low | medium | high` (or an integer). This maps to extended thinking depth — haiku with `effort: high` can do more reasoning than default. `effort: low | medium | high` translates to thinking budget. Lower effort reduces latency and cost for tasks that don't need deep reasoning.

**What we have now:**
Nothing. All agent invocations use the default effort level of the underlying model. The scribe (mechanical file writer) and briefer (file summarizer) could run at `effort: low`. The coordinator and reviewer need high effort. Workers need medium to high depending on task complexity.

**What we'd gain:**
Latency and cost reduction for mechanical agents. A scribe writing a JSON file to disk doesn't need extended thinking time. Setting `effort: low` for the scribe and briefer could cut their response latency significantly without quality loss.

**Implementation complexity:** Low (add `effort` frontmatter to agent definitions)

**Priority:** P2

---

## Appendix: Features We're Already Doing Well

The following areas represent cases where the coordinator system's current approach matches or exceeds what Claude Code implements. These are noted to avoid unnecessary refactoring.

| Area | Our Approach | Why We're Ahead |
|---|---|---|
| Task contracts | Explicit `allowed_files`, `forbidden_files`, `behavioral_tests`, `regression_test_requirements` | More structured than Claude Code's task system. Behavioral test specs are a deliberate addition. |
| Multi-model review | GPT-5.4 for code review, Gemini 3.1 for visual | Claude Code uses internal model only. We use orthogonal external models for more independent review. |
| Intent validation | `intent-validator` agent with explicit gap analysis (scope, interpretation drift, assumption, UX, completeness) | No equivalent in Claude Code. The distinction between "task fulfilled" and "intent satisfied" is novel. |
| Hard gates requiring user approval | `intake → plan` and `plan → delegate` require explicit user approval | Claude Code's coordinator mode is more autonomous. Our explicit gates prevent runaway execution. |
| Learning promotion pipeline | `.coord/learning-inbox.jsonl` → curated `docs/context/repo-practices.md` | More deliberate than auto-memory snapshots. Curation ensures high signal-to-noise. |
| Conversational pacing | Coordinator prompt has explicit "not every message is a work request" section | Claude Code's coordinator is more execution-focused. Ours explicitly handles conversational modes. |
| Plan approval (human in loop) | User approves plan before delegation | Claude Code uses agent-to-agent plan approval. Our human-in-the-loop approach is more reliable for complex work. |
| Read-only coordinator enforcement | `coordinator-settings.json` denies all write tools | Claude Code's coordinator also restricts tools, but our settings.json-level enforcement is more robust. |
| Scribe as dedicated state writer | Haiku model, write-only, explicitly mechanical | Clean separation of "deciding what to write" from "writing it." Claude Code's coordinator writes state directly. |

---

## Top Recommendations (Ordered by Impact / Effort Ratio)

1. **Add `.worktreeinclude` files to projects** (P0, Low complexity) — Workers silently fail without `.env` files. Highest practical impact, lowest effort.
2. **Add anti-pattern sections to coordinator and worker prompts** (P0, Low) — Copy the verification anti-shortcut and "never delegate understanding" patterns verbatim.
3. **Add critical system reminder re-injection** (P0, Low) — Add key output contract constraints as re-injected per-turn reminders for long-running workers.
4. **Lower briefer model to haiku** (P1, Low) — Cost reduction with no quality loss for mechanical file-reading tasks.
5. **Add `effort` field to scribe and briefer** (P2, Low) — Further cost/latency reduction.
6. **Add task dependency edges to task ledger** (P1, Medium) — Enables automatic task unblocking and the verification auto-nudge.
7. **Add scratchpad-then-output pattern to reviewer and planner** (P1, Low) — Higher quality outputs for complex judgment tasks.
8. **Add `Agent(x,y)` type restrictions to worker's Agent tool** (P1, Low) — Closes the scope-expansion-via-spawning gap.
9. **Symlink large directories to worktrees** (P1, Low) — Major disk savings and faster worker startup.
10. **Add memory drift awareness to coordinator prompt** (P1, Low) — Higher reliability on session resume.
