# Claude Code Worktree Isolation & Agent Architecture Analysis

**Date:** 2026-03-30
**Source:** Claude Code leaked codebase (`/Users/dennisonbertram/Downloads/Claude Code Leak/`)

---

## 1. Worktree Creation and Cleanup

### Core Utility: `utils/worktree.ts`

The worktree system has two tiers: **session-level** (EnterWorktree/ExitWorktree tools used by the user) and **agent-level** (createAgentWorktree/removeAgentWorktree used by the Agent tool and bridge).

#### Session-Level Worktree (EnterWorktreeTool)

1. **Validates** the slug with `validateWorktreeSlug()` -- rejects path traversal (`..`), absolute paths, and special characters. Each `/`-separated segment must match `[a-zA-Z0-9._-]+`, max 64 chars total.

2. **Resolves to canonical git root** via `findCanonicalGitRoot(getCwd())` -- this ensures worktrees always land under the main repo even when called from inside an existing worktree.

3. **Creates via `getOrCreateWorktree()`:**
   - Fast resume path: reads `.git` pointer file directly (no subprocess) to detect if the worktree already exists.
   - For new worktrees: fetches `origin/<defaultBranch>` (skipped if already local), then runs `git worktree add -B worktree-<slug> <path> <baseBranch>`.
   - The `-B` flag (not `-b`) resets orphan branches left by prior removes, saving a `git branch -D` subprocess.
   - Supports `settings.worktree.sparsePaths` for partial checkout (tears down on failure to prevent corrupt resume).

4. **Post-creation setup (`performPostCreationSetup()`):**
   - Copies `settings.local.json` to worktree's `.claude/` directory
   - Configures `core.hooksPath` to point to main repo's `.husky` or `.git/hooks`
   - Symlinks directories listed in `settings.worktree.symlinkDirectories` (e.g., `node_modules`) to avoid disk bloat
   - Copies gitignored files matching `.worktreeinclude` patterns (for config files, secrets, etc.)
   - Installs commit attribution hooks

5. **Session state updates:**
   - `process.chdir()` to worktree path
   - `setCwd()`, `setOriginalCwd()` updated
   - `saveWorktreeState()` persists to disk
   - Clears system prompt sections, memory file caches, plans directory cache

#### Worktree Location

All worktrees live under `<repoRoot>/.claude/worktrees/<flattenedSlug>`. The slug's `/` characters are replaced with `+` to avoid nested directory conflicts (which would cause `git worktree remove` to delete children with uncommitted work).

#### Cleanup on Exit (ExitWorktreeTool)

**Safety checks before removal:**
- Counts uncommitted files via `git status --porcelain`
- Counts new commits via `git rev-list --count <originalHead>..HEAD`
- If either is non-zero, **refuses** removal unless `discard_changes: true` is explicitly set
- If git commands fail (corrupted index, lock file), returns null -- treated as "unknown, assume unsafe" (fail-closed)

**Cleanup sequence:**
1. `process.chdir(originalCwd)`
2. For git worktrees: `git worktree remove --force <path>`, then `git branch -D <branch>` (with 100ms sleep for lock release)
3. For hook-based worktrees: delegates to `WorktreeRemove` hook
4. Clears session state, system prompt caches, memory file caches

#### Agent-Level Worktree (`createAgentWorktree`)

A lighter version that does NOT touch global session state:
- No `process.chdir()`, no `currentWorktreeSession` mutation, no project config save
- Uses the same `getOrCreateWorktree()` and `performPostCreationSetup()` internals
- For resumed worktrees, bumps mtime via `utimes()` so stale cleanup doesn't delete active worktrees

#### Stale Worktree Cleanup (`cleanupStaleAgentWorktrees`)

Runs periodically (from `utils/cleanup.ts`, 30-day default cutoff):
- Only targets slugs matching ephemeral patterns: `agent-a<7hex>`, `wf_<runId>-<idx>`, `bridge-<id>`, `job-<template>-<8hex>`
- **Never** touches user-named EnterWorktree worktrees
- Skips the current session's worktree
- Fail-closed: skips if `git status -uno` shows tracked changes OR if `git rev-list HEAD --not --remotes` shows unpushed commits
- After cleanup, runs `git worktree prune`

### Hook-Based Worktrees (Non-Git VCS)

The system supports non-git VCS via `WorktreeCreate` / `WorktreeRemove` hooks in settings.json. When a `WorktreeCreate` hook is configured, it is called instead of `git worktree add`. The hook receives the slug as an argument and must return a worktree path. This enables Perforce, Mercurial, etc.

---

## 2. Agent Isolation from Each Other

### Filesystem Isolation via CWD Override

When `isolation: "worktree"` is set on an Agent tool call:

1. A stable agent ID is generated early (`createAgentId()`)
2. A worktree is created with slug `agent-<first8chars>` via `createAgentWorktree()`
3. The agent's execution is wrapped in `runWithCwdOverride(worktreePath, fn)` -- this means all filesystem operations within the agent resolve relative to the worktree, not the parent's cwd
4. The worktree path is also passed as `cwdOverridePath` to the Bash tool prefix system

### Agent Worktree Lifecycle in AgentTool.tsx

```
1. createAgentWorktree(slug)
2. runAgent(..., { worktreePath })  -- wrapped in runWithCwdOverride
3. On completion: hasWorktreeChanges(path, headCommit)
   - If no changes: removeAgentWorktree() -- clean delete
   - If changes exist: keep worktree, log path for user
```

The cleanup is **fail-closed**: if `hasWorktreeChanges()` returns true (including on git command failure), the worktree is preserved rather than deleted.

### No Shared Mutable State

- Each agent gets its own conversation history (`agentMessages` array)
- Each agent gets its own progress tracker
- Each agent gets its own abort controller
- CWD isolation is per-execution-context, not per-process (multiple agents can run in the same process with different CWD overrides)
- Agent-specific MCP servers are connected at start and cleaned up at finish

### Fork Subagent Path

When the fork experiment is active and `subagent_type` is omitted:
- The child inherits the parent's full conversation context and system prompt (byte-exact for cache sharing)
- All tool results use identical placeholder text (`"Fork started -- processing in background"`)
- Only the final directive text differs per child -- maximizes API prompt cache hits
- Fork children are **prevented from forking** (recursive fork guard via `isInForkChild()`)
- If a fork child is in a worktree, a `buildWorktreeNotice()` is injected telling the child to translate paths

---

## 3. Task Types

### `LocalAgentTask` (in-process subagent)

**File:** `tasks/LocalAgentTask/LocalAgentTask.tsx`

The primary task type for agents running in the same process as the parent. State includes:
- `agentId`, `prompt`, `selectedAgent`, `model`
- `abortController` for cancellation
- `progress` with tool use count, token count, recent activities
- `messages` array for transcript view (separate from the agent's actual conversation)
- `isBackgrounded` flag (foreground vs background)
- `pendingMessages` queue for mid-turn user messages via SendMessage
- `retain`/`diskLoaded` for UI panel lifecycle
- `evictAfter` timestamp for GC eligibility

Key distinction: `isPanelAgentTask()` returns true for agents where `agentType !== 'main-session'` -- these render in the coordinator panel rather than the background task pill.

### `InProcessTeammateTask` (team member)

**File:** `tasks/InProcessTeammateTask/InProcessTeammateTask.tsx` + `types.ts`

An extension of the agent concept for team-based workflows:
- Has a `TeammateIdentity` with `agentId`, `agentName`, `teamName`, `color`, `planModeRequired`, `parentSessionId`
- Two abort controllers: `abortController` (kills whole teammate) and `currentWorkAbortController` (aborts current turn only)
- `awaitingPlanApproval` for plan-mode teammates
- Independent `permissionMode` cycled via Shift+Tab when viewing
- `pendingUserMessages` queue
- `isIdle` / `shutdownRequested` lifecycle flags
- `onIdleCallbacks` for efficient wait-without-polling

**Memory management:** `TEAMMATE_MESSAGES_UI_CAP = 50` -- only the 50 most recent messages are kept in `task.messages` (the AppState UI mirror). Full conversation lives in local `allMessages` array and on disk at the agent transcript path. This was added after analysis showed ~20MB RSS per agent at 500+ turns and ~125MB per concurrent agent in swarm bursts (one session launched 292 agents in 2 minutes, reaching 36.8GB).

### `RemoteAgentTask` (cloud-hosted agent)

**File:** `tasks/RemoteAgentTask/RemoteAgentTask.tsx`

For agents running in remote Claude Code Runner (CCR) environments:
- `remoteTaskType`: `'remote-agent' | 'ultraplan' | 'ultrareview' | 'autofix-pr' | 'background-pr'`
- `sessionId` for API calls
- `todoList` for tracking progress
- `log` of SDK messages
- `isLongRunning` flag for tasks that don't complete after first result
- `pollStartedAt` for timeout tracking (reset on resume to avoid immediate timeout)
- `reviewProgress` for ultrareview stage tracking
- `ultraplanPhase` for scanner-derived pill state

Eligibility requires: logged in, remote environment available, git repo with remote, GitHub app installed, not policy-blocked.

Completion is tracked via `RemoteTaskCompletionChecker` functions registered per task type, invoked on every poll tick.

### `DreamTask` (memory consolidation)

**File:** `tasks/DreamTask/DreamTask.ts`

A background task for automatic memory consolidation ("dreaming"):
- Purely UI-surfacing for a forked agent doing consolidation
- Tracks `phase`: `'starting' | 'updating'` (flips on first Edit/Write tool use)
- `filesTouched`: incomplete set of paths from Edit/Write tool_use blocks (misses bash-mediated writes)
- `turns`: last 30 assistant turns with text + tool use count
- `sessionsReviewing` count
- Has `abortController` and `priorMtime` for lock rollback on kill
- On kill, rolls back the consolidation lock mtime so the next session can retry

### `LocalMainSessionTask` (backgrounded main session)

**File:** `tasks/LocalMainSessionTask.ts`

When user presses Ctrl+B twice during a query, the main session is backgrounded:
- Reuses `LocalAgentTaskState` with `agentType: 'main-session'`
- Query continues running; UI clears to fresh prompt
- Notification sent on completion

### Task Type Union

**File:** `tasks/types.ts`

```typescript
type TaskState =
  | LocalShellTaskState
  | LocalAgentTaskState
  | RemoteAgentTaskState
  | InProcessTeammateTaskState
  | LocalWorkflowTaskState
  | MonitorMcpTaskState
  | DreamTaskState
```

Background tasks are those with `status === 'running' || status === 'pending'` and not explicitly foreground (`isBackgrounded !== false`).

---

## 4. Bridge / Remote Control System

### Architecture

**File:** `bridge/bridgeMain.ts` + `bridge/types.ts`

The bridge is a persistent server (`claude remote-control`) that accepts remote sessions from claude.ai. It registers an "environment" with the backend, then enters a poll loop waiting for work items.

### SpawnMode

Three modes for how sessions get working directories:

| Mode | Behavior |
|------|----------|
| `single-session` | One session in cwd, bridge tears down when it ends |
| `worktree` | Persistent server, each session gets isolated git worktree |
| `same-dir` | Persistent server, all sessions share cwd (can stomp each other) |

Users toggle between `same-dir` and `worktree` at runtime by pressing `w`.

### Bridge Worktree Integration

When `spawnMode === 'worktree'`:
1. Each new session gets `createAgentWorktree('bridge-' + safeFilenameId(sessionId))`
2. Session is spawned in the worktree directory
3. Worktree info is tracked in `sessionWorktrees` map keyed by sessionId
4. On session completion, worktree is cleaned up via `removeAgentWorktree()`

The initial session (if any) runs in `config.dir` directly so the first session matches the directory the user invoked `rc` from.

### Session Spawner

**File:** `bridge/sessionRunner.ts`

Sessions are spawned as child processes of the bridge:
- Each child gets an SDK URL, session ingress token, and access token
- Permission requests are forwarded from child to server via `PermissionRequest` events
- Activities (tool starts, text, results, errors) are extracted from child stdout and forwarded

### Work Protocol

1. Bridge registers environment via `registerBridgeEnvironment()`
2. Polls for work via `pollForWork()` (long-poll with backoff)
3. On receiving work: acknowledges it, decodes `WorkSecret` (contains session token, API URL, git info, MCP config, env vars)
4. Spawns a claude child process with appropriate flags
5. Heartbeats active work items periodically (handles JWT expiry via reconnect)
6. On session done: reports status, cleans up worktree if applicable

### Multi-Session Support

Gated behind `tengu_ccr_bridge_multi_session`. Default capacity is 32 sessions. The bridge tracks active sessions, session start times, work IDs, compat IDs, ingress tokens, timers, completed work IDs, and worktree info -- all in parallel maps.

---

## 5. Key Patterns for Safe Parallel Agent Execution

### Pattern 1: CWD Override (Not chdir)

Agents use `runWithCwdOverride()` which is likely an AsyncLocalStorage-based context override, not a `process.chdir()`. This allows multiple agents in the same process to have different working directories without stepping on each other.

### Pattern 2: Fail-Closed Safety

Every safety check defaults to "preserve data":
- `hasWorktreeChanges()` returns `true` on git command failure
- `countWorktreeChanges()` returns `null` on failure, treated as "unknown, assume unsafe"
- `cleanupStaleAgentWorktrees()` skips on any ambiguous state
- ExitWorktreeTool refuses removal if changes can't be verified

### Pattern 3: Canonical Git Root Resolution

`findCanonicalGitRoot()` (not `findGitRoot()`) is used for agent worktrees to ensure they always land in the main repo's `.claude/worktrees/` -- even when spawned from inside an existing worktree. This prevents nesting and ensures the periodic cleanup can find them.

### Pattern 4: Ephemeral Pattern Matching for Cleanup

Agent worktrees use predictable slug patterns (`agent-a<7hex>`, `bridge-<id>`, `wf_<runId>-<idx>`) matched by regex during stale cleanup. User-named worktrees are never auto-cleaned.

### Pattern 5: Symlink Deduplication

`node_modules` and other large directories are symlinked from the main repo to worktrees via `settings.worktree.symlinkDirectories`, avoiding gigabytes of duplication across parallel agents.

### Pattern 6: .worktreeinclude for Config Propagation

A `.worktreeinclude` file (gitignore syntax) specifies which gitignored files should be copied to worktrees -- essential for `.env` files, local configs, and secrets that agents need but git doesn't track.

### Pattern 7: Memory Capping

`TEAMMATE_MESSAGES_UI_CAP = 50` prevents unbounded memory growth in parallel swarms. The full transcript lives on disk; only recent messages are in memory.

### Pattern 8: Independent Abort Controllers

Each agent gets its own `AbortController`. InProcessTeammates get TWO: one for the whole lifecycle, one for the current turn -- enabling "interrupt current work" without killing the teammate entirely.

### Pattern 9: Worktree Branch Naming

Branches use `worktree-<flattenedSlug>` naming with `-B` flag (force create/reset). This means re-creating a worktree with the same name resets the orphan branch rather than failing, eliminating a common error path.

---

## 6. Recommendations for Our Coordinator

### What Claude Code Does Well (Steal These)

1. **Canonical root resolution** -- always resolve to the main repo root before creating worktrees. Our coordinator should do the same.

2. **Fail-closed change detection** -- before deleting a worktree, verify it has no uncommitted changes or unpushed commits. Default to keeping on ambiguity.

3. **Symlink deduplication** -- `node_modules` symlinks save massive disk space. We should support a configurable list.

4. **`.worktreeinclude`** -- excellent pattern for propagating `.env` files and local configs to worktrees. We could adopt this directly.

5. **Stale cleanup with pattern matching** -- agent worktrees use predictable slug patterns, and stale cleanup only targets those patterns. User-created worktrees are never auto-deleted.

6. **CWD override via context (not chdir)** -- critical for running multiple agents in the same process safely.

7. **Mtime bumping on resume** -- prevents stale cleanup from deleting active worktrees that were created long ago.

### What We Could Improve On

1. **The 100ms sleep before branch deletion** is a hack around git lock files. A retry loop with backoff would be more robust.

2. **Hook-based worktrees can't detect changes** -- they're always kept. We could require hooks to implement a "has changes" check.

3. **No cross-agent merge tooling** -- when multiple agents in worktrees make changes to different files, there's no built-in mechanism to merge their work back. Each worktree's branch must be manually merged or cherry-picked.

4. **Sparse checkout support is limited** -- `--cone` mode only, no fine-grained file-level sparse patterns.

5. **No worktree locking** -- two agents could theoretically get the same slug and race on worktree creation. The `-B` flag on `git worktree add` mitigates this somewhat.

---

## Key Files Referenced

- `/Users/dennisonbertram/Downloads/Claude Code Leak/utils/worktree.ts` -- Core worktree operations (1174 lines)
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tools/EnterWorktreeTool/EnterWorktreeTool.ts` -- User-facing enter tool
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tools/ExitWorktreeTool/ExitWorktreeTool.ts` -- User-facing exit tool
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tools/AgentTool/AgentTool.tsx` -- Agent tool with worktree isolation
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tools/AgentTool/forkSubagent.ts` -- Fork subagent with worktree notice
- `/Users/dennisonbertram/Downloads/Claude Code Leak/bridge/bridgeMain.ts` -- Bridge loop with worktree spawn mode
- `/Users/dennisonbertram/Downloads/Claude Code Leak/bridge/types.ts` -- SpawnMode and protocol types
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tasks/DreamTask/DreamTask.ts` -- Memory consolidation task
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tasks/LocalAgentTask/LocalAgentTask.tsx` -- Local agent task state
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tasks/RemoteAgentTask/RemoteAgentTask.tsx` -- Remote agent task
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tasks/InProcessTeammateTask/types.ts` -- Teammate task state
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tasks/types.ts` -- Task type union
- `/Users/dennisonbertram/Downloads/Claude Code Leak/utils/worktreeModeEnabled.ts` -- Feature gate (now always true)
- `/Users/dennisonbertram/Downloads/Claude Code Leak/utils/getWorktreePaths.ts` -- Worktree path detection
- `/Users/dennisonbertram/Downloads/Claude Code Leak/utils/cleanup.ts` -- Periodic cleanup including stale worktrees
- `/Users/dennisonbertram/Downloads/Claude Code Leak/tools/shared/gitOperationTracking.ts` -- Git operation detection
- `/Users/dennisonbertram/Downloads/Claude Code Leak/components/WorktreeExitDialog.tsx` -- UI dialog for worktree exit
