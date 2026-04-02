# Claude Code Prompt Engineering Patterns -- Deep Analysis

**Date**: 2026-03-30
**Source**: Claude Code leaked source code (`/Users/dennisonbertram/Downloads/Claude Code Leak/`)

---

## 1. System Prompt Assembly Architecture

### How The System Prompt Is Built

The system prompt is assembled from multiple layers in `constants/prompts.ts` via the `getSystemPrompt()` function. It returns a `string[]` array (branded type `SystemPrompt`), where each element is a distinct section. The sections are divided into two halves by a **dynamic boundary marker** (`__SYSTEM_PROMPT_DYNAMIC_BOUNDARY__`):

**Static sections** (cacheable across users/sessions via `cacheScope: 'global'`):
1. Identity/intro section
2. System behavior rules
3. "Doing tasks" coding guidelines
4. "Executing actions with care" -- reversibility/blast-radius rules
5. "Using your tools" -- tool preference hierarchy
6. "Tone and style"
7. "Output efficiency" / "Communicating with the user"

**Dynamic sections** (per-session, managed via a section registry):
- Session-specific guidance (agent tool, skills, verification)
- Memory prompt (MEMORY.md contents)
- Ant-specific model overrides
- Environment info (cwd, OS, shell, git status, model name)
- Language preference
- Output style
- MCP server instructions
- Scratchpad instructions
- Function result clearing
- Summarize tool results
- Numeric length anchors (ant-only: "keep text between tool calls to <=25 words")
- Token budget instructions
- Brief/proactive mode section

### The Section Caching System (`systemPromptSections.ts`)

Each dynamic section is wrapped in either:
- **`systemPromptSection(name, compute)`** -- computed once, memoized until `/clear` or `/compact`. This is the default.
- **`DANGEROUS_uncachedSystemPromptSection(name, compute, reason)`** -- recomputes every turn. Requires a string reason explaining why cache-breaking is necessary (e.g., "MCP servers connect/disconnect between turns").

This is a clever optimization: sections that rarely change get computed once, while volatile sections (like MCP instructions that can change mid-session) are explicitly marked as cache-breaking with mandatory documentation.

### Priority System in `buildEffectiveSystemPrompt()` (`utils/systemPrompt.ts`)

```
0. Override prompt (replaces everything, e.g. loop mode)
1. Coordinator prompt (if coordinator mode active)
2. Agent prompt (if mainThreadAgentDefinition set)
   - Proactive mode: agent prompt APPENDED to default
   - Normal mode: agent prompt REPLACES default
3. Custom system prompt (--system-prompt flag)
4. Default system prompt (standard Claude Code prompt)
+ appendSystemPrompt always appended at end (except with override)
```

### Key Takeaway

The prompt is modular and composable. Each section is independent, conditionally included, and can be cached independently. The static/dynamic boundary is explicit and enforced to maximize prompt caching efficiency.

---

## 2. Notable Prompt Engineering Techniques

### 2.1 Role and Identity Framing

The intro is intentionally minimal:
```
You are an interactive agent that helps users with software engineering tasks.
Use the instructions below and the tools available to you to assist the user.
```

For coordinator mode, identity is more specific:
```
You are Claude Code, an AI assistant that orchestrates software engineering tasks
across multiple workers.
```

For proactive/autonomous mode, even simpler:
```
You are an autonomous agent. Use the available tools to do useful work.
```

**Pattern**: Match identity complexity to the mode. Simple identity for general use; richer identity for specialized modes.

### 2.2 Anti-Pattern Naming (What NOT To Do)

Claude Code's prompts are unusually heavy on explicit anti-patterns. Nearly every tool prompt includes "When NOT to use" sections with specific bad examples:

- EnterPlanMode has separate "GOOD" and "BAD" examples with reasoning
- AgentTool has "When NOT to use the Agent tool" with specific alternative tools
- TodoWriteTool has full "Examples of When NOT to Use" with `<reasoning>` tags
- BashTool says "IMPORTANT: Avoid using this tool to run `find`, `grep`, `cat`..."

**Pattern**: Negative examples are as valuable as positive ones. The model needs to know what to avoid, not just what to do.

### 2.3 Hierarchical Bullet Structure with `prependBullets()`

The `prependBullets()` helper converts nested arrays into indented bullet lists:
```ts
function prependBullets(items: Array<string | string[]>): string[] {
  return items.flatMap(item =>
    Array.isArray(item)
      ? item.map(subitem => `  - ${subitem}`)
      : [` - ${item}`],
  )
}
```

This is used everywhere to create consistent visual hierarchy. Sub-items get double-indented, creating a scannable structure.

### 2.4 Conditional Prompt Variants by User Type

Throughout the codebase, prompts fork on `process.env.USER_TYPE === 'ant'` (internal Anthropic users) vs external users. Internal users get:
- Shorter prompts that reference skills (`/commit`, `/simplify`)
- More assertiveness guidance ("If you notice the user's request is based on a misconception... say so")
- Stricter output efficiency rules ("keep text between tool calls to <=25 words")
- Verification agent requirements for non-trivial implementations
- Numeric length anchors (research-backed ~1.2% output token reduction)
- Comment-writing suppression (model-specific, tagged with `@[MODEL LAUNCH]`)

External users get:
- Verbose inline instructions (full git commit workflow, full PR creation workflow)
- Gentler output efficiency ("Go straight to the point. Try the simplest approach first")

**Pattern**: Tune prompt verbosity and tone to the user sophistication level.

### 2.5 Model-Specific Tuning Tags

Comments like `@[MODEL LAUNCH]` mark sections that need updating when models change:
```ts
// @[MODEL LAUNCH]: Remove this section when we launch numbat.
// @[MODEL LAUNCH]: capy v8 thoroughness counterweight (PR #24302)
// @[MODEL LAUNCH]: False-claims mitigation for Capybara v8 (29-30% FC rate vs v4's 16.7%)
```

This is a maintenance discipline pattern -- tagging prompt sections that are model-specific workarounds so they can be revisited on model launches.

### 2.6 The "Blast Radius" / Reversibility Framework

The `getActionsSection()` prompt is one of the most sophisticated. It categorizes actions by:
1. **Reversibility** -- can you undo it?
2. **Blast radius** -- does it affect shared systems?
3. **Visibility** -- can others see it?

Then provides concrete examples of risky actions (force-push, database drops, sending messages) and establishes a clear decision framework: "measure twice, cut once."

**Pattern**: Teach the model a decision framework, not just rules. The framework generalizes to novel situations.

### 2.7 The "Don't Gold-Plate" Instructions

```
Don't add features, refactor code, or make "improvements" beyond what was asked.
Don't add error handling... for scenarios that can't happen.
Don't create helpers... for one-time operations.
Three similar lines of code is better than a premature abstraction.
```

This section directly combats LLM over-engineering tendencies. It's followed by verification requirements:
```
Before reporting a task complete, verify it actually works: run the test,
execute the script, check the output.
```

**Pattern**: Balance "don't overdo it" with "don't underdo it" -- minimum complexity does not mean skipping verification.

### 2.8 False-Claims Mitigation

A dedicated section for internal users combats hallucinated success:
```
Report outcomes faithfully: if tests fail, say so... Never claim "all tests pass"
when output shows failures... never characterize incomplete or broken work as done.
Equally, when a check did pass... state it plainly -- do not hedge confirmed results.
```

**Pattern**: Attack both ends -- don't fabricate success AND don't add false hedges to real success.

---

## 3. Tool Description Patterns

### 3.1 Tool Routing via Strong Preferences

The BashTool prompt is the centerpiece of tool routing. It explicitly redirects to specialized tools:

```
IMPORTANT: Avoid using this tool to run find, grep, cat... Instead, use:
 - File search: Use Glob (NOT find or ls)
 - Content search: Use Grep (NOT grep or rg)
 - Read files: Use Read (NOT cat/head/tail)
 - Edit files: Use Edit (NOT sed/awk)
 - Write files: Use Write (NOT echo >/cat <<EOF)
```

This is reinforced in the system prompt's "Using your tools" section. The rationale is explicit: "dedicated tools provide a better user experience and make it easier to review tool calls."

**Pattern**: When you have overlapping tools, explicitly route between them in both the generic tool AND the system prompt.

### 3.2 Read-Before-Write Enforcement

Both FileEditTool and FileWriteTool enforce reading before writing:
```
You must use your Read tool at least once in the conversation before editing.
This tool will error if you attempt an edit without reading the file.
```

FileWriteTool adds:
```
If this is an existing file, you MUST use the Read tool first to read the
file's contents. This tool will fail if you did not read the file first.
```

**Pattern**: Enforce workflow prerequisites in tool descriptions AND with runtime enforcement.

### 3.3 AgentTool -- The Fork/Spawn Distinction

The AgentTool has two modes:
- **Fork** (omit `subagent_type`) -- inherits full conversation context, shares prompt cache, runs in background
- **Spawn** (`subagent_type` specified) -- starts fresh, needs complete context in prompt

The prompt explicitly teaches when to use each:
```
Fork yourself when the intermediate tool output isn't worth keeping in your context.
"will I need this output again" -- not task size.
```

And has critical anti-patterns:
```
Don't peek. The tool result includes an output_file path -- do not Read or tail it
unless the user explicitly asks.

Don't race. After launching, you know nothing about what the fork found.
Never fabricate or predict fork results.
```

**Pattern**: When tools have modes, teach the decision framework for choosing between them. Prevent common failure modes (peeking, racing) with explicit prohibitions.

### 3.4 Skill Tool Budget Management

The SkillTool has a sophisticated budget system:
- Skills get 1% of context window (in characters)
- Per-entry hard cap of 250 chars for descriptions
- Bundled skills are never truncated; user/plugin skills are truncated to fit
- Extreme case: non-bundled skills become names-only

**Pattern**: When injecting dynamic lists into prompts, enforce strict budgets to prevent context bloat. Prioritize critical entries (bundled) over optional ones.

### 3.5 WebFetch -- Copyright-Safe Summarization

```
For preapproved domains:
  "Include relevant details, code examples, and documentation excerpts as needed."

For other domains:
  "Enforce a strict 125-character maximum for quotes from any source document."
  "Use quotation marks for exact language from articles."
  "Never produce or reproduce exact song lyrics."
```

**Pattern**: Apply different extraction rules based on content source trustworthiness.

### 3.6 WebSearch -- Mandatory Source Attribution

```
CRITICAL REQUIREMENT - You MUST follow this:
  After answering... include a "Sources:" section
  This is MANDATORY - never skip including sources
```

Also includes temporal awareness:
```
The current month is ${currentMonthYear}. You MUST use this year when searching
for recent information.
```

---

## 4. Safety and Permission Systems

### 4.1 Bash Security (`bashSecurity.ts`)

The bash security system is the most complex component. It implements defense-in-depth:

**Command Substitution Detection** -- blocks `$()`, `${}`, `$[]`, process substitution `<()` `>()`, Zsh-specific patterns like `=()`, `~[`, `(e:`, `(+`, `always {}`, and even PowerShell comment syntax `<#` as defense against future changes.

**Zsh-Specific Dangerous Commands** -- blocks `zmodload` (gateway to dangerous modules), `emulate` (eval-equivalent), and all module builtins (`sysopen`, `sysread`, `zpty`, `ztcp`, `zsocket`, `zf_rm`, etc.)

**Quote Extraction** -- three levels of extraction:
1. `withDoubleQuotes` -- strips single-quoted content
2. `fullyUnquoted` -- strips all quoted content
3. `unquotedKeepQuoteChars` -- strips quoted content but preserves quote delimiters (for detecting `'x'#` adjacency)

**Safe Redirection Stripping** -- recognizes `/dev/null` and `2>&1` as safe, but with a critical security note:
```
SECURITY: All three patterns MUST have a trailing boundary (?=\s|$).
Without it, `> /dev/nullo` matches `/dev/null` as a PREFIX...
```

### 4.2 Command Semantics (`commandSemantics.ts`)

Maps commands to custom exit-code interpreters:
- `grep`/`rg`: exit 1 = "No matches found" (not error)
- `find`: exit 1 = "Some directories were inaccessible"
- `diff`: exit 1 = "Files differ"
- `test`/`[`: exit 1 = "Condition is false"

**Pattern**: Don't treat all non-zero exits as errors. Map domain-specific exit codes to meaningful messages.

### 4.3 PowerShell Security (`powershellSecurity.ts`, `modeValidation.ts`)

Full AST-based analysis using a PowerShell parser. Key defenses:

- **Alternative parameter prefixes**: detects en-dash, em-dash, horizontal-bar, and `/` as parameter markers (PowerShell accepts all of these)
- **AcceptEdits mode**: only auto-allows simple write cmdlets (`Set-Content`, `Add-Content`, `Remove-Item`, `Clear-Content`) after verifying no subexpressions, script blocks, member invocations, splatting, assignments, or expandable strings
- **Compound cwd desync guard**: refuses to auto-allow writes in compound commands containing `Set-Location`/`Push-Location` because path validation would use stale cwd
- **Symlink creation guard**: blocks `New-Item -ItemType SymbolicLink/Junction/HardLink` in compounds because "path validation cannot follow just-created links"

### 4.4 Destructive Command Warnings (`destructiveCommandWarning.ts`)

Pattern-based detection with human-readable warnings:
```
Remove-Item with -Recurse -Force  -> "Note: may recursively force-remove files"
git reset --hard                  -> "Note: may discard uncommitted changes"
Stop-Computer                     -> "Note: will shut down the computer"
```

These are purely informational -- shown in the permission dialog but don't affect auto-approval logic.

### 4.5 Cyber Risk Instruction

A single paragraph owned by the Safeguards team with explicit change-control:
```
Assist with authorized security testing, defensive security, CTF challenges,
and educational contexts. Refuse requests for destructive techniques, DoS attacks,
mass targeting, supply chain compromise, or detection evasion for malicious purposes.
```

**Pattern**: Security-critical prompt text gets explicit ownership, change-control processes, and is separated into its own file with warnings.

---

## 5. CLAUDE.md Loading and Prioritization

### Loading Order (from `utils/claudemd.ts`)

Files are loaded in ascending priority order (later = higher priority):

1. **Managed memory** (`/etc/claude-code/CLAUDE.md`) -- global instructions for all users
2. **User memory** (`~/.claude/CLAUDE.md`) -- private global instructions
3. **Project memory** (`CLAUDE.md`, `.claude/CLAUDE.md`, `.claude/rules/*.md` in project roots) -- checked into codebase
4. **Local memory** (`CLAUDE.local.md` in project roots) -- private project-specific

**File discovery**: traverses from cwd upward to root. Files closer to cwd have higher priority.

### Key Design Details

- **@include directives**: Memory files can include other files using `@path`, `@./relative`, `@~/home`, `@/absolute`. Circular references are prevented. Only text file extensions allowed (prevents binary inclusion).
- **Max character limit**: 40,000 characters per memory file
- **Instruction prompt**: "IMPORTANT: These instructions OVERRIDE any default behavior and you MUST follow them exactly as written."
- **Integration with memory system**: Auto-memory (`MEMORY.md`) has a 200-line / 25KB cap with truncation warnings

### Memory System (`memdir/memdir.ts`, `memoryTypes.ts`)

The memory system defines four types:
1. **user** -- role, goals, preferences (always private)
2. **feedback** -- corrections AND confirmations (default private)
3. **project** -- ongoing work, goals, initiatives (bias toward team)
4. **reference** -- pointers to external systems (usually team)

Notable memory engineering:
- Explicit "What NOT to save" -- code patterns, git history, debugging solutions (derivable from cwd)
- Even when user explicitly asks to save excluded content: "ask what was *surprising* or *non-obvious* about it"
- Memory drift caveat: "Memory records can become stale... verify before answering"
- "Before recommending from memory" section: grep for functions/files/flags before recommending them
- Feedback memories record both corrections AND confirmations -- "watch for quieter confirmations"

---

## 6. How Plan Mode Works

### Entry (`EnterPlanModeTool`)

Two prompt variants:
- **External users**: extensive "When to Use" guidance with 7 conditions (new features, multiple approaches, multi-file changes, unclear requirements, etc.)
- **Internal users**: narrower scope -- only for "genuine ambiguity" about the approach

The tool takes no parameters. It:
1. Changes the permission mode to `plan` (read-only)
2. Returns instructions to explore the codebase and design an approach
3. Tells the model "DO NOT write or edit any files yet"

### Exit (`ExitPlanModeTool`)

The model writes its plan to a plan file, then calls ExitPlanMode which:
1. Reads the plan from the file
2. Presents it to the user for approval
3. If approved, mode switches back to the previous mode

Key instruction: "Do NOT use AskUserQuestion to ask 'Is this plan okay?' -- that's exactly what THIS tool does."

### Interview Phase (V2)

When `isPlanModeInterviewPhaseEnabled()`, the detailed workflow instructions come via a `plan_mode` attachment instead of the tool prompt, keeping the tool description stable for caching.

---

## 7. Coordinator Mode

### Architecture (`coordinator/coordinatorMode.ts`)

The coordinator system prompt (`getCoordinatorSystemPrompt()`) is a masterclass in multi-agent orchestration prompting. Key sections:

**Role definition**: "You are a coordinator. Your job is to help the user, direct workers, synthesize results, and communicate."

**Tool set**: Only Agent, SendMessage, TaskStop, and subscription tools. No file I/O.

**Workflow phases**:
| Phase | Who | Purpose |
|-------|-----|---------|
| Research | Workers (parallel) | Investigate codebase |
| Synthesis | **Coordinator** | Read findings, craft specs |
| Implementation | Workers | Make changes per spec |
| Verification | Workers | Prove code works |

**Anti-patterns** explicitly called out:
```
// Anti-pattern -- lazy delegation
Agent({ prompt: "Based on your findings, fix the auth bug" })

// Good -- synthesized spec
Agent({ prompt: "Fix the null pointer in src/auth/validate.ts:42.
  The user field on Session is undefined when sessions expire..." })
```

**Continue vs. Spawn decision matrix**:
- High context overlap with next task -> continue (SendMessage)
- Low overlap -> spawn fresh (Agent)
- Failure correction -> continue (has error context)
- Verification -> spawn fresh (independent eyes)

---

## 8. Compact/Summarization Prompt

### Structure (`services/compact/prompt.ts`)

The compact prompt is sophisticated:

1. **NO_TOOLS_PREAMBLE** (critical): "CRITICAL: Respond with TEXT ONLY. Do NOT call any tools. Tool calls will be REJECTED and will waste your only turn."
2. **Analysis + Summary structure**: Model writes `<analysis>` (scratchpad, stripped before use) then `<summary>` (preserved)
3. **9-section summary format**: Primary Request, Technical Concepts, Files and Code, Errors and Fixes, Problem Solving, All User Messages, Pending Tasks, Current Work, Optional Next Step
4. **NO_TOOLS_TRAILER**: Repeats the no-tools instruction at the end

Three variants: full compact, partial compact (recent messages), and partial "up_to" (for the prefix being summarized).

**Pattern**: Use scratchpad (`<analysis>`) to improve summary quality, then strip it. Repeat critical constraints at both beginning and end.

---

## 9. Actionable Patterns for Multi-Agent Prompt Engineering

### Pattern 1: Modular, Cached Prompt Sections
Split system prompts into independently cacheable sections. Mark volatile sections explicitly. Use a boundary marker to separate static from dynamic content.

### Pattern 2: Strong Negative Examples
Every tool prompt should include "When NOT to use" with concrete bad examples. Models learn as much from anti-patterns as patterns.

### Pattern 3: Decision Frameworks Over Rules
Teach the model how to decide (blast radius, reversibility, context overlap) rather than exhaustive rules. Frameworks generalize; rules don't.

### Pattern 4: Explicit Tool Routing
When tools overlap, both the "source" tool (Bash) and the "target" tool (Grep) should mention the routing. Redundancy is good here.

### Pattern 5: Fork vs. Spawn Clarity
For subagent systems, clearly distinguish between context-inheriting forks and fresh spawns. Teach when each is appropriate with a decision table.

### Pattern 6: "Never Delegate Understanding"
The coordinator prompt's strongest pattern: the orchestrator must synthesize research findings into specific implementation specs. "Based on your findings" is explicitly forbidden.

### Pattern 7: Scratchpad-Then-Output
Use XML-tagged scratchpad sections (`<analysis>`) to improve output quality, then strip them before consumption. This is used in both compact prompts and planning.

### Pattern 8: Anti-Fabrication Guards
Explicitly prohibit fabricating results from incomplete data. "Never fabricate or predict fork results." "Report outcomes faithfully." Attack both false-positive and false-negative reporting.

### Pattern 9: Safety as Defense-in-Depth
Layer multiple independent safety checks (pattern matching, AST analysis, quote extraction, semantic interpretation). Each layer catches what others miss.

### Pattern 10: Prompt Text Ownership
Critical prompt text (cyber risk, safety instructions) gets explicit ownership annotations, change-control requirements, and separate files. This prevents accidental modifications.

### Pattern 11: Budget-Managed Dynamic Lists
When injecting variable-length content (skills, agents, MCP tools) into prompts, enforce character/token budgets. Prioritize critical entries. Truncate gracefully (full description -> truncated description -> name only).

### Pattern 12: User-Type Prompt Variants
Tailor verbosity, examples, and guardrails to user sophistication. Expert users get terse prompts pointing to skills; novice users get inline step-by-step instructions.

### Pattern 13: Temporal Awareness
Inject current date and use it in search prompts. "You MUST use this year when searching for recent information."

### Pattern 14: Memory Decay Awareness
Teach the model that memories are "claims about the past" that may be stale. "Check the file exists" before recommending from memory. Prefer current state over remembered state.

---

## 10. Files Referenced

| File | Purpose |
|------|---------|
| `constants/prompts.ts` | Main system prompt assembly |
| `constants/systemPromptSections.ts` | Section caching infrastructure |
| `utils/systemPrompt.ts` | Prompt priority/composition logic |
| `utils/systemPromptType.ts` | Branded type for system prompt arrays |
| `utils/claudemd.ts` | CLAUDE.md file loading and prioritization |
| `tools/BashTool/prompt.ts` | Bash tool description + git/PR instructions |
| `tools/BashTool/bashSecurity.ts` | Bash command security analysis |
| `tools/BashTool/commandSemantics.ts` | Exit code interpretation |
| `tools/FileEditTool/prompt.ts` | Edit tool description |
| `tools/FileReadTool/prompt.ts` | Read tool description |
| `tools/FileWriteTool/prompt.ts` | Write tool description |
| `tools/GlobTool/prompt.ts` | Glob tool description |
| `tools/GrepTool/prompt.ts` | Grep tool description |
| `tools/WebFetchTool/prompt.ts` | Web fetch + copyright-safe summarization |
| `tools/WebSearchTool/prompt.ts` | Web search + mandatory sources |
| `tools/SkillTool/prompt.ts` | Skill tool + budget management |
| `tools/AgentTool/prompt.ts` | Agent/fork/spawn logic |
| `tools/EnterPlanModeTool/prompt.ts` | Plan mode entry conditions |
| `tools/ExitPlanModeTool/prompt.ts` | Plan mode exit + approval |
| `tools/EnterPlanModeTool/EnterPlanModeTool.ts` | Plan mode tool implementation |
| `tools/BriefTool/prompt.ts` | Brief/SendUserMessage for proactive mode |
| `tools/SleepTool/prompt.ts` | Sleep tool with tick check-ins |
| `tools/TodoWriteTool/prompt.ts` | Task tracking with when-to-use/when-not-to-use |
| `coordinator/coordinatorMode.ts` | Coordinator system prompt + worker management |
| `services/compact/prompt.ts` | Compaction/summarization prompts |
| `memdir/memdir.ts` | Memory system (MEMORY.md) |
| `memdir/memoryTypes.ts` | Memory type taxonomy |
| `constants/cyberRiskInstruction.ts` | Safety instruction (Safeguards team owned) |
| `tools/PowerShellTool/powershellSecurity.ts` | PowerShell AST-based security |
| `tools/PowerShellTool/modeValidation.ts` | Permission mode validation |
| `tools/PowerShellTool/destructiveCommandWarning.ts` | Destructive pattern detection |
| `tools/PowerShellTool/commandSemantics.ts` | PowerShell exit code interpretation |
| `buddy/prompt.ts` | Companion (buddy) pet system |
| `services/MagicDocs/prompts.ts` | Auto-updating documentation |
| `services/SessionMemory/prompts.ts` | Session notes persistence |
