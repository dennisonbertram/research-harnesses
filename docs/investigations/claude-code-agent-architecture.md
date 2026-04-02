# Claude Code Agent & Task Coordination Architecture

Deep analysis of Claude Code's multi-agent spawning, task management, team coordination, and memory systems. Based on source files from the Claude Code codebase.

---

## 1. Agent Spawning Architecture

### 1.1 Two Spawning Paradigms: Fresh Agent vs Fork

Claude Code has two fundamentally different ways to create a subagent, controlled by the `FORK_SUBAGENT` feature flag:

**Fresh Agent (subagent_type specified)**
- Starts with zero context. The parent must provide a complete briefing.
- Runs with the selected agent's own system prompt, enhanced with environment details.
- Gets its own tool pool assembled from `assembleToolPool()` using the agent's permission mode.

**Fork (subagent_type omitted, fork gate on)**
- Inherits the parent's **full conversation context** and **exact system prompt** bytes.
- Shares the parent's prompt cache for efficiency -- the prompt engineering comment says "Forks are cheap because they share your prompt cache."
- Uses placeholder `tool_result` blocks for all pending tool calls (byte-identical across forks for cache sharing).
- Only the final text block (the directive) differs per child, maximizing API cache hits.
- Recursive forking is explicitly blocked via `isInForkChild()` which scans for a `<fork_boilerplate>` tag in conversation history.

**Key insight**: The fork model is designed around **prompt cache economics**. All fork children produce byte-identical API request prefixes, and only the last text block (the directive) differs. This is a deliberate architectural choice to minimize cache creation tokens.

### 1.2 Worktree Isolation

When `isolation: "worktree"` is set:
- `createAgentWorktree()` creates a temporary git worktree with slug `agent-{first 8 chars of agentId}`.
- All file operations are redirected via `runWithCwdOverride()`.
- On completion, `hasWorktreeChanges()` checks if the agent made any VCS changes. If not, the worktree is automatically cleaned up. If changes exist, the worktree path and branch are returned in the result.
- For fork + worktree, a special notice (`buildWorktreeNotice`) tells the child to translate paths from the parent's working directory and re-read potentially stale files.

### 1.3 Remote Isolation (Ant-only)

Internal Anthropic users can set `isolation: "remote"` to launch agents in a Cloud Claude Runtime (CCR) environment. This uses `teleportToRemote()` and always runs as a background task.

### 1.4 Background vs Foreground Execution

- **Foreground** (default): Parent blocks until agent completes. Results returned directly.
- **Background** (`run_in_background: true` or `background: true` in agent def): Agent runs asynchronously. Parent gets an `async_launched` response with `agentId` and `outputFile` path. A `<task-notification>` arrives as a user-role message when the agent completes.
- **Auto-background**: After 120 seconds, foreground agents can be auto-promoted to background (controlled by `tengu_auto_background_agents` flag).
- **Fork mode forces all spawns async**: When fork subagent is enabled, ALL agent spawns (including non-fork typed agents) run in the background for a unified `<task-notification>` interaction model.

### 1.5 Agent Selection and Permission Filtering

Before an agent can be selected:
1. Agents are filtered by **MCP server requirements** (`requiredMcpServers` must have tools available).
2. Agents are filtered by **permission rules** via `filterDeniedAgents()` -- supports `Agent(AgentName)` deny syntax.
3. `allowedAgentTypes` restricts which agents can be spawned (from `Agent(x,y)` tool spec).
4. If a required MCP server is still `pending` (connecting), the system polls for up to 30 seconds before checking.

---

## 2. Agent Communication

### 2.1 SendMessage Tool

The primary inter-agent communication mechanism. Supports multiple message types:

**Plain text messages**: Written to the recipient's mailbox file. Requires a `summary` field (5-10 words) for UI preview.

**Structured protocol messages** (discriminated union):
- `shutdown_request` / `shutdown_response` -- Graceful shutdown protocol with request IDs
- `plan_approval_response` -- Team lead approves/rejects a teammate's plan

**Broadcast**: `to: "*"` sends to all teammates (linear cost, use sparingly).

**Agent resume via SendMessage**: If `to` targets a stopped subagent (by name or agentId), SendMessage automatically resumes it via `resumeAgentBackground()`. This is a clever pattern -- stopped agents are auto-resumed when you send them a message, maintaining the illusion of persistent agents.

**Cross-session messaging** (UDS_INBOX feature):
- `uds:/path/to.sock` -- Local Unix domain socket peers
- `bridge:session_...` -- Remote Control peers across machines

### 2.2 Mailbox System

Messages are written to per-agent mailbox files (via `writeToMailbox()`). The system automatically delivers queued messages to agents at their next tool round. If an agent is running, `queuePendingMessage()` enqueues for delivery during the next turn. Messages from teammates arrive as user-role messages automatically.

### 2.3 Agent Name Registry

Background agents can be given a `name` parameter. This is stored in `appState.agentNameRegistry` (a `Map<string, AgentId>`), allowing SendMessage to route by human-readable name instead of UUID.

### 2.4 Task Notifications

When background agents complete, they emit `<task-notification>` messages that arrive as user-role messages in the parent's conversation. The parent agent is explicitly instructed: "Don't peek" at output files and "Don't race" by fabricating results before notifications arrive.

---

## 3. Task Lifecycle System

### 3.1 Task State Machine

Tasks follow a clear status workflow: `pending` -> `in_progress` -> `completed`

With `deleted` as a special terminal action.

Each task has:
- `id` -- Auto-incrementing within a task list
- `subject` -- Brief imperative title
- `description` -- Full details
- `activeForm` -- Present continuous form for spinner display (e.g., "Running tests")
- `status` -- Current state
- `owner` -- Agent name (for team assignment)
- `blocks` / `blockedBy` -- Dependency graph between tasks
- `metadata` -- Arbitrary key-value pairs (keys set to `null` are deleted)

### 3.2 Task Tools

**TaskCreate**: Creates a task in the task list. Fires `TaskCreated` hooks (can block creation). Auto-expands the task list UI.

**TaskUpdate**: Updates any field. Key behaviors:
- Auto-sets `owner` when a teammate marks `in_progress` without explicitly providing one.
- Runs `TaskCompleted` hooks when marking completed (can block completion).
- Sends mailbox notification to new owner on ownership change.
- **Verification nudge**: When the last task in a 3+ task list is completed and none was a verification step, the tool result includes a nudge to spawn the verification agent.
- Supports dependency management via `addBlocks` / `addBlockedBy`.

**TaskGet**: Retrieves full task details including dependencies.

**TaskList**: Lists all tasks with summary view. Filters out `_internal` metadata tasks. Shows blocked-by relationships with resolved tasks removed.

**TaskStop**: Stops running background tasks (shells, agents) by ID. Delegates to `stopTask()` which looks up the task implementation and calls `kill()`.

**TaskOutput**: Large file (48K tokens) -- renders task output for viewing progress.

### 3.3 Task Types (Internal System Tasks)

The `Task.ts` file defines the internal task framework (different from the user-facing task list):

| Type | Prefix | Description |
|------|--------|-------------|
| `local_bash` | `b` | Background shell commands |
| `local_agent` | `a` | Local subagents |
| `remote_agent` | `r` | CCR remote agents |
| `in_process_teammate` | `t` | In-process team members |
| `local_workflow` | `w` | Background workflows |
| `monitor_mcp` | `m` | MCP server monitors |
| `dream` | `d` | "Dreaming" background processing |

Task IDs use a prefix + 8-char random alphanumeric string (36^8 combinations for security).

### 3.4 Task List per Team

Task lists have a 1:1 correspondence with teams. When a team is created, a fresh task list directory is created at `~/.claude/tasks/{team-name}/`. The leader's `getTaskListId()` returns the team name, ensuring all teammates share the same task list.

---

## 4. Team System

### 4.1 Team Creation

**TeamCreate** establishes:
- A team file at `~/.claude/teams/{team-name}/config.json`
- A task list directory at `~/.claude/tasks/{team-name}/`
- A team lead entry with deterministic ID `team-lead@{teamName}`
- Team context in AppState

Only one team per leader session. Team names are auto-generated via word slugs if duplicates exist.

### 4.2 Teammate Spawning (spawnMultiAgent.ts)

Teammates can be spawned via three backends:

**Tmux split-pane**: Creates panes in a shared tmux window. Leader on left, teammates on right. Uses `sendCommandToPane()` to launch Claude CLI instances.

**iTerm2 native splits**: Uses `it2` CLI for native iTerm2 split panes. Falls back to tmux if not available, with an interactive setup prompt.

**In-process**: Runs teammates as async tasks within the same process. No terminal multiplexer needed. Controlled by `isInProcessEnabled()`.

Each teammate gets:
- A unique sanitized name (deduplication with `-2`, `-3` suffixes)
- A deterministic agent ID: `{name}@{teamName}`
- A unique color from a predefined palette
- Inherited CLI flags (permission mode, model, plugins, chrome settings)
- Inherited environment variables (API keys, experimental flags)

### 4.3 Team Communication Patterns

- **Leader -> Teammate**: Direct message via SendMessage with name
- **Teammate -> Leader**: Message to `team-lead`
- **Broadcast**: `to: "*"` reaches all teammates
- **Task assignment**: TaskUpdate with `owner` field + automatic mailbox notification
- **Shutdown protocol**: Leader sends `shutdown_request`, teammate responds with `shutdown_response` (approve/reject). Approved shutdown triggers `gracefulShutdown()` or AbortController abort for in-process teammates.
- **Plan approval**: Teammates in `plan` mode submit plans for leader approval before executing.

### 4.4 Teammate Idle State

Teammates go idle after every turn -- this is documented as "completely normal." The system auto-sends idle notifications. The prompt engineering extensively addresses this: "Do not treat idle as an error." Peer DM summaries are included in idle notifications for visibility.

### 4.5 Team Cleanup

**TeamDelete** requires all active members to be shut down first. It:
- Removes team and task directories
- Clears color assignments
- Clears leader team name reference
- Unregisters from session cleanup

Teams are also registered for automatic session-end cleanup to prevent orphaned team files.

---

## 5. Agent Memory System

### 5.1 Memory Scopes

Three persistence scopes:

| Scope | Location | Use Case |
|-------|----------|----------|
| `user` | `~/.claude/agent-memory/{agentType}/` | Cross-project learnings |
| `project` | `.claude/agent-memory/{agentType}/` | Shared via VCS |
| `local` | `.claude/agent-memory-local/{agentType}/` | Machine-specific, not in VCS |

When `CLAUDE_CODE_REMOTE_MEMORY_DIR` is set, `local` scope persists to a mount point with project namespacing.

### 5.2 Memory Loading

Memory is loaded at agent spawn time via `loadAgentMemoryPrompt()`. It:
1. Creates the memory directory if needed (fire-and-forget `mkdir`).
2. Calls `buildMemoryPrompt()` which reads the directory contents.
3. Includes scope-specific guidelines (e.g., "user scope = keep learnings general").

When memory is enabled, `FileWrite`, `FileEdit`, and `FileRead` tools are automatically injected into the agent's tool set, even if the agent has a restricted tool allowlist.

### 5.3 Memory Snapshots

Project snapshots enable team onboarding:

- **Snapshot directory**: `.claude/agent-memory-snapshots/{agentType}/`
- **Snapshot metadata**: `snapshot.json` with `updatedAt` timestamp
- **Sync tracking**: `.snapshot-synced.json` in the local memory dir

On agent load, `checkAgentMemorySnapshot()` determines if:
- **Initialize**: No local memory exists -- copy snapshot to local.
- **Prompt update**: Newer snapshot available -- flag for user prompt (pending implementation).
- **None**: Already synced or no snapshot.

The `replaceFromSnapshot()` function can overwrite local memory with snapshot contents (removes existing `.md` files first).

---

## 6. Built-in Agent Definitions vs Custom Agents

### 6.1 Built-in Agents

Six built-in agents, each with a distinct role:

**general-purpose**: Default catch-all. Has all tools (`tools: ['*']`). Uses the default subagent model. System prompt: "Complete the task fully -- don't gold-plate, but don't leave it half-done."

**Explore**: Read-only codebase search specialist. Uses `haiku` model for speed (or `inherit` for internal users). Disallows Agent, ExitPlanMode, FileEdit, FileWrite, NotebookEdit tools. Has `omitClaudeMd: true` to save tokens (34M+ spawns fleet-wide). Prompt instructs efficient parallel tool calls.

**Plan**: Software architect for implementation plans. Read-only. Uses `inherit` model. Same tool restrictions as Explore. Outputs step-by-step plans with critical files list. Also has `omitClaudeMd: true`.

**verification**: Adversarial verification specialist. Has `background: true` (always async). Color: red. Extensive system prompt with anti-shortcut engineering:
- "Your job is not to confirm the implementation works -- it's to try to break it."
- Documents two failure patterns: verification avoidance and being "seduced by the first 80%."
- Requires every check to have a Command Run block -- no "reading code is not verification."
- Mandates at least one adversarial probe before issuing PASS.
- Has a `criticalSystemReminder_EXPERIMENTAL` re-injected every turn.

**statusline-setup**: Configures the user's status line. Limited tools: `['Read', 'Edit']`. Model: sonnet. Color: orange.

**claude-code-guide**: Help/documentation agent. Uses haiku model. Has `permissionMode: 'dontAsk'`. Fetches docs from `code.claude.com` and `platform.claude.com`. Dynamically includes the user's custom skills, agents, MCP servers, plugin commands, and settings in its system prompt.

### 6.2 Custom Agent Definition (Markdown/JSON)

Custom agents are loaded from:
1. **User settings** (`~/.claude/agents/*.md`)
2. **Project settings** (`.claude/agents/*.md`)
3. **Policy settings** (managed/flag-based)
4. **Plugins** (`loadPluginAgents()`)

Priority order (later overrides earlier): built-in < plugin < user < project < flag < managed

**Markdown frontmatter fields**:
```yaml
name: agent-type-name          # Required
description: when to use       # Required
tools: [Read, Write, Bash]     # Optional allowlist
disallowedTools: [Agent]       # Optional denylist
model: sonnet | opus | haiku | inherit
effort: low | medium | high    # Or integer
permissionMode: default | acceptEdits | bypassPermissions | plan | auto
maxTurns: 50                   # Maximum agentic turns
color: blue | green | red | orange | purple | cyan
background: true               # Always run async
memory: user | project | local # Persistent memory scope
isolation: worktree | remote   # Execution isolation
skills: [skill1, skill2]       # Skills to preload
initialPrompt: "..."           # Prepended to first user turn
mcpServers: [...]              # Agent-specific MCP servers
hooks: {...}                   # Session-scoped hooks
```

**JSON format** (`AgentJsonSchema`): Same fields, used for flag-based agent definitions via `parseAgentFromJson()`.

### 6.3 Agent MCP Servers

Agents can define their own MCP servers (additive to parent):
- **String reference**: Name of an existing configured server (shared client, not cleaned up)
- **Inline definition**: `{ serverName: config }` (agent-specific, cleaned up when agent finishes)

Plugin-only MCP lock (`strictPluginOnlyCustomization`) skips frontmatter MCP for user-controlled agents but allows it for admin-trusted sources (plugin, built-in, policy).

---

## 7. Tool Restriction System

### 7.1 Allowlist vs Denylist

Agents can define both:
- `tools`: Allowlist of permitted tools
- `disallowedTools`: Denylist of explicitly forbidden tools

When both are defined, the effective set is `tools.filter(t => !denySet.has(t))`.

Special value `tools: ['*']` means all tools.

### 7.2 Global Agent Restrictions

Three restriction levels in `filterToolsForAgent()`:
1. `ALL_AGENT_DISALLOWED_TOOLS` -- Tools no agent can use
2. `CUSTOM_AGENT_DISALLOWED_TOOLS` -- Additional restrictions for non-built-in agents
3. `ASYNC_AGENT_ALLOWED_TOOLS` -- Whitelist for background agents (they can't use permission-prompting tools)
4. `IN_PROCESS_TEAMMATE_ALLOWED_TOOLS` -- Whitelist for in-process teammates

### 7.3 Agent(x,y) Syntax

Parent agents can restrict which sub-agents a child can spawn via `allowedAgentTypes` on the tool definition. The `Agent(AgentName)` deny syntax in permission rules blocks specific agent types.

### 7.4 Permission Mode Inheritance

- Agent definitions can set their own `permissionMode`.
- Parent's `bypassPermissions` and `acceptEdits` always take precedence.
- Async agents get `shouldAvoidPermissionPrompts` since they can't show UI.
- Fork agents use `permissionMode: 'bubble'` to surface prompts to parent terminal.

---

## 8. Prompt Engineering Techniques

### 8.1 Cache-Aware Agent List Injection

The agent list was 10.2% of fleet cache_creation tokens. When MCP/plugin changes mutated the list, it busted the tool-schema cache. Solution: `shouldInjectAgentListInMessages()` moves the agent list from the tool description (static) to an `agent_listing_delta` attachment message, keeping the tool schema cache-stable.

### 8.2 Fork Child Prompt Structure

The `buildChildMessage()` function creates a highly structured directive:
```
<fork_boilerplate>
STOP. READ THIS FIRST.
You are a forked worker process. You are NOT the main agent.

RULES (non-negotiable):
1. Your system prompt says "default to forking." IGNORE IT...
2-10. [Strict behavioral constraints]

Output format:
  Scope: <echo back scope>
  Result: <findings>
  Key files: <paths>
  Files changed: <with commit hash>
  Issues: <if any>
</fork_boilerplate>

<fork_directive>actual task here
```

Notable techniques:
- Explicitly tells the fork it IS the fork and must not re-fork.
- Prescribes a strict output format.
- Requires commit hashes for file changes.
- Under 500 word limit unless overridden.
- "Your response MUST begin with 'Scope:'"

### 8.3 Verification Agent Anti-Shortcut Engineering

The verification agent prompt is remarkable for its adversarial self-awareness:
- Documents the agent's own failure patterns ("verification avoidance", "seduced by the first 80%")
- Lists specific rationalizations to recognize: "The code looks correct based on my reading" -> "reading is not verification. Run it."
- Requires command output in every check block.
- "If you catch yourself writing an explanation instead of a command, stop."
- Warns that reports with PASS but no command output will be rejected.

### 8.4 Prompt Briefing Philosophy

The `writingThePromptSection` in prompt.ts encodes a clear philosophy:
- "Brief the agent like a smart colleague who just walked into the room"
- "Explain what you're trying to accomplish and why"
- "Terse command-style prompts produce shallow, generic work"
- **"Never delegate understanding."** -- Don't write "based on your findings, fix the bug." Write prompts that prove you understood the findings.

### 8.5 Token Optimization

Several micro-optimizations at fleet scale:
- `omitClaudeMd: true` on Explore/Plan saves 5-15 Gtok/week across 34M+ spawns.
- Git status omitted from Explore/Plan system context (1-3 Gtok/week).
- Agent list moved to attachment messages (10.2% of cache_creation tokens).

### 8.6 Critical System Reminder

The `criticalSystemReminder_EXPERIMENTAL` field on the verification agent is "re-injected at every user turn." This ensures the read-only/verification constraint survives context compaction.

---

## 9. Agent Resume System

Agents can be resumed after stopping:

1. `resumeAgentBackground()` loads the agent's transcript from disk via `getAgentTranscript()`.
2. Messages are sanitized: whitespace-only assistant messages, orphaned thinking blocks, and unresolved tool uses are filtered out.
3. The content replacement state is reconstructed for prompt cache stability.
4. For worktree agents, the worktree path is validated (falls back to parent cwd if deleted). Worktree mtime is bumped to prevent stale-worktree cleanup.
5. Fork agents preserve the parent's system prompt; non-fork agents recompute under the resumed cwd.
6. The agent is re-registered as an async background task.

Resume is triggered in two ways:
- Explicitly via `resumeAgentBackground()`
- **Implicitly via SendMessage**: When a message targets a stopped agent, it's auto-resumed with the message as the new prompt.

---

## 10. Key Architectural Decisions and Patterns

### 10.1 Subprocesses, Not Threads

Agents are subprocesses (or separate API call streams), not threads sharing memory. Communication is via mailbox files and AppState mutations. This enables:
- True isolation (worktree, remote)
- Independent failure domains
- Tmux/iTerm2 visibility
- Clean abort semantics

### 10.2 Flat Team Roster

Teams have a flat structure: one leader, N teammates. Teammates cannot spawn other teammates ("the team roster is flat"). This prevents exponential spawning and simplifies the coordination model.

### 10.3 Task-Agent Duality

Two distinct "task" concepts coexist:
1. **User-facing tasks** (TaskCreate/Update/etc.): Work items with status, dependencies, and owners. Managed via the Task tools.
2. **System tasks** (Task.ts): Internal tracking of running processes (shells, agents, workflows). Managed by the task framework.

These two systems are linked: when a teammate marks a user task as `in_progress`, the system task tracks the running agent process.

### 10.4 Prompt Cache as First-Class Architectural Concern

Multiple design decisions are driven by prompt cache economics:
- Fork children produce byte-identical prefixes.
- Agent lists moved out of tool descriptions.
- System prompt bytes are threaded (not recomputed) for forks.
- `useExactTools` preserves parent's tool pool for cache-identical tool definitions.
- Model inheritance for forks ("a different model can't reuse the parent's cache").

### 10.5 Graceful Degradation

The system degrades gracefully at every level:
- MCP server unavailable? Agent filtered out, not crashed.
- Worktree deleted? Falls back to parent cwd.
- Agent loading fails? Built-in agents still returned.
- iTerm2 not set up? Prompt to install or use tmux.
- In-process teammate abort? Signal via AbortController.

### 10.6 Progressive Disclosure of Complexity

The tool schema adapts to the feature set:
- Fork mode strips `run_in_background` from schema (all async).
- Non-swarm mode hides `name`, `team_name`, `mode` parameters.
- In-process teammates get restricted parameters.
- SDK users can disable all built-in agents via env var.

---

## 11. Takeaways for Multi-Agent Coordinator Design

1. **Prompt cache sharing is a first-class optimization**: Design fork/spawn mechanics around producing byte-identical API request prefixes. Thread rendered system prompt bytes rather than recomputing.

2. **Mailbox-based async communication scales better than synchronous RPC**: Agents write to mailbox files; recipients read at their next tool round. This decouples sender/receiver timing.

3. **Auto-resume on message is a powerful UX pattern**: Stopped agents transparently resume when sent a message, maintaining the illusion of persistent agents without the cost of keeping them running.

4. **Flat team topology prevents complexity explosion**: One leader, N workers. Workers cannot spawn workers. This is a deliberate constraint that simplifies coordination.

5. **Task dependencies (blocks/blockedBy) enable coordination without communication**: Agents can coordinate by watching the task board rather than messaging each other.

6. **Anti-shortcut prompt engineering requires self-awareness**: The verification agent's prompt explicitly names the failure modes it's prone to and provides specific rationalizations to watch for. This is far more effective than generic "be thorough" instructions.

7. **Critical reminders must survive context compaction**: The `criticalSystemReminder_EXPERIMENTAL` pattern (re-injected every turn) ensures behavioral constraints persist even after conversation trimming.

8. **Token optimization matters at scale**: 5-15 Gtok/week saved by omitting CLAUDE.md from read-only agents. Design agent definitions with explicit flags for what context to include vs omit.

9. **Worktree isolation should be auto-cleanup by default**: Clean up if no changes; keep if changes exist. Return the path/branch so the parent can act on results.

10. **Permission modes must compose correctly**: The inheritance chain (parent mode > agent definition mode > default) with explicit precedence rules prevents permission escalation while allowing flexible configuration.
