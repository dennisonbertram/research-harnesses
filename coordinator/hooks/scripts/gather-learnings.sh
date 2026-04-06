#!/usr/bin/env bash
set -euo pipefail

# Guard: if claude CLI is not in PATH, log and exit cleanly (don't block the session)
if ! command -v claude &>/dev/null; then
    printf '[%s] [gather-learnings] claude CLI not found in PATH — skipping learning extraction\n' \
        "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" >&2
    exit 0
fi

# Read hook input from stdin
INPUT=$(cat)
SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // empty')
TRANSCRIPT_PATH=$(echo "$INPUT" | jq -r '.transcript_path // empty')
CWD=$(echo "$INPUT" | jq -r '.cwd // empty')
HOOK_EVENT=$(echo "$INPUT" | jq -r '.hook_event_name // "unknown"')

# Use project dir from env or cwd
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$CWD}"
LOG_DIR="$PROJECT_DIR/.coord/learnings"
mkdir -p "$LOG_DIR"

LOG_FILE="$LOG_DIR/learnings.log"

log() {
  printf '[%s] [%s] %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$HOOK_EVENT" "$1" >> "$LOG_FILE"
}

# Guard: need transcript
if [ -z "$TRANSCRIPT_PATH" ] || [ ! -f "$TRANSCRIPT_PATH" ]; then
  log "No transcript at '$TRANSCRIPT_PATH' — skipping"
  exit 0
fi

# Dedup: skip if we already processed this session
DEDUP_FILE="$LOG_DIR/.last-session-id"
if [ -f "$DEDUP_FILE" ] && [ "$(cat "$DEDUP_FILE")" = "$SESSION_ID" ] && [ "$HOOK_EVENT" != "SessionEnd" ]; then
  log "Already processed session $SESSION_ID on Stop — skipping (SessionEnd will re-run)"
  exit 0
fi

# For Stop hook: only analyze if transcript is substantial (>50KB suggests real work)
TRANSCRIPT_SIZE=$(wc -c < "$TRANSCRIPT_PATH" 2>/dev/null || echo "0")
if [ "$HOOK_EVENT" = "Stop" ] && [ "$TRANSCRIPT_SIZE" -lt 51200 ]; then
  log "Transcript too small ($TRANSCRIPT_SIZE bytes) for Stop analysis — skipping"
  exit 0
fi

echo "$SESSION_ID" > "$DEDUP_FILE"
log "Starting learning extraction for session $SESSION_ID ($TRANSCRIPT_SIZE bytes)"

# Read existing docs for dedup context
CLAUDE_MD=""
[ -f "$PROJECT_DIR/CLAUDE.md" ] && CLAUDE_MD=$(head -c 5000 "$PROJECT_DIR/CLAUDE.md")

REPO_PRACTICES=""
[ -f "$PROJECT_DIR/docs/context/repo-practices.md" ] && REPO_PRACTICES=$(cat "$PROJECT_DIR/docs/context/repo-practices.md")

KNOWN_ISSUES=""
[ -f "$PROJECT_DIR/docs/context/known-issues.md" ] && KNOWN_ISSUES=$(cat "$PROJECT_DIR/docs/context/known-issues.md")

EXISTING_SKILLS=""
[ -d "$HOME/.claude/skills" ] && EXISTING_SKILLS=$(ls "$HOME/.claude/skills/" 2>/dev/null | tr '\n' ', ')

PROJECT_SKILLS=""
[ -d "$PROJECT_DIR/.claude/skills" ] && PROJECT_SKILLS=$(ls -R "$PROJECT_DIR/.claude/skills/" 2>/dev/null | tr '\n' ', ')

# Single pass: pipe full transcript + context through sonnet
log "Piping full transcript to claude -p --model sonnet..."

RESULT=$({
  printf 'You are a learning extraction system for a Claude Code development session. Analyze the FULL session transcript below.\n\n'
  printf 'For each learning, decide the BEST destination:\n\n'
  printf '1. **claude_md** — Project-level rules, conventions, or constraints that should guide ALL future sessions. Only for durable, cross-cutting rules.\n'
  printf '2. **repo_practices** — Repository-specific development practices, build commands, testing patterns, deployment procedures.\n'
  printf '3. **known_issues** — Bugs, workarounds, gotchas, tech debt discovered during the session.\n'
  printf '4. **skill** — A reusable workflow, tool integration, or multi-step procedure involving specific libraries/frameworks that would benefit from a dedicated skill file with clear invocation rules. Must be non-trivial and reusable.\n'
  printf '5. **skip** — Not worth documenting. Trivial, one-off, or already documented.\n\n'
  printf 'IMPORTANT:\n'
  printf '- Do NOT duplicate content that already exists in the provided docs.\n'
  printf '- Extract SPECIFIC details — error messages, file paths, commands, code patterns. Not vague summaries.\n'
  printf '- For skills: include specific library versions, API patterns, and exact invocation triggers.\n\n'
  printf 'Return valid JSON (no markdown fences, no extra text) with this structure:\n'
  printf '{\n'
  printf '  "learnings": [\n'
  printf '    {\n'
  printf '      "title": "Short descriptive title",\n'
  printf '      "content": "Specific, actionable learning content with details.",\n'
  printf '      "destination": "claude_md | repo_practices | known_issues | skill | skip",\n'
  printf '      "reason": "Why this destination",\n'
  printf '      "skill_meta": {\n'
  printf '        "name": "kebab-case-name",\n'
  printf '        "description": "When to invoke — specific trigger phrases and contexts",\n'
  printf '        "libraries": ["lib1", "lib2"],\n'
  printf '        "instructions": "Full skill instructions in markdown"\n'
  printf '      }\n'
  printf '    }\n'
  printf '  ],\n'
  printf '  "session_summary": "One-line summary"\n'
  printf '}\n\n'
  printf '## Existing CLAUDE.md (do not duplicate):\n%s\n\n' "$CLAUDE_MD"
  printf '## Existing repo-practices.md:\n%s\n\n' "$REPO_PRACTICES"
  printf '## Existing known-issues.md:\n%s\n\n' "$KNOWN_ISSUES"
  printf '## Existing skills:\nGlobal: %s\nProject: %s\n\n' "$EXISTING_SKILLS" "$PROJECT_SKILLS"
  printf '## Full session transcript:\n'
  cat "$TRANSCRIPT_PATH"
} | claude -p --model sonnet 2>>"$LOG_FILE" || echo '{"learnings":[]}')

if [ -z "$RESULT" ]; then
  log "ERROR: Empty response from claude -p"
  exit 0
fi

# Save raw result for debugging
printf '%s\n' "$RESULT" > "$LOG_DIR/last-analysis.json"

log "Analysis received. Processing learnings..."

# Process each learning
LEARNING_COUNT=$(printf '%s\n' "$RESULT" | jq -r '.learnings | length' 2>/dev/null || echo "0")
log "Found $LEARNING_COUNT learnings"

for i in $(seq 0 $((LEARNING_COUNT - 1))); do
  TITLE=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].title // empty")
  CONTENT=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].content // empty")
  DEST=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].destination // \"skip\"")

  if [ "$DEST" = "skip" ] || [ -z "$CONTENT" ]; then
    log "  [$i] SKIP: $TITLE"
    continue
  fi

  log "  [$i] $DEST: $TITLE"

  case "$DEST" in
    claude_md)
      CLAUDE_FILE="$PROJECT_DIR/CLAUDE.md"
      if ! grep -q "## Auto-Captured Learnings" "$CLAUDE_FILE" 2>/dev/null; then
        printf '\n## Auto-Captured Learnings\n\n' >> "$CLAUDE_FILE"
      fi
      printf '### %s\n%s\n\n' "$TITLE" "$CONTENT" >> "$CLAUDE_FILE"
      log "    → Appended to CLAUDE.md"
      ;;

    repo_practices)
      PRACTICES_FILE="$PROJECT_DIR/docs/context/repo-practices.md"
      mkdir -p "$(dirname "$PRACTICES_FILE")"
      if [ ! -f "$PRACTICES_FILE" ]; then
        printf '# Repository Practices\n\n' > "$PRACTICES_FILE"
      fi
      printf '\n### %s\n%s\n\n' "$TITLE" "$CONTENT" >> "$PRACTICES_FILE"
      log "    → Appended to repo-practices.md"
      ;;

    known_issues)
      ISSUES_FILE="$PROJECT_DIR/docs/context/known-issues.md"
      mkdir -p "$(dirname "$ISSUES_FILE")"
      if [ ! -f "$ISSUES_FILE" ]; then
        printf '# Known Issues\n\n' > "$ISSUES_FILE"
      fi
      DATE=$(date -u '+%Y-%m-%d')
      printf '\n## %s\n**Discovered:** %s\n\n%s\n\n' "$TITLE" "$DATE" "$CONTENT" >> "$ISSUES_FILE"
      log "    → Appended to known-issues.md"
      ;;

    skill)
      SKILL_NAME=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].skill_meta.name // empty")
      SKILL_DESC=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].skill_meta.description // empty")
      SKILL_LIBS=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].skill_meta.libraries // [] | join(\", \")")
      SKILL_INSTRUCTIONS=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].skill_meta.instructions // empty")

      if [ -z "$SKILL_NAME" ] || [ -z "$SKILL_DESC" ]; then
        log "    → SKIP skill: missing name or description"
        continue
      fi

      if [ -d "$PROJECT_DIR/.claude/skills/$SKILL_NAME" ] || [ -d "$HOME/.claude/skills/$SKILL_NAME" ]; then
        log "    → SKIP skill '$SKILL_NAME': already exists"
        continue
      fi

      log "    → Creating skill '$SKILL_NAME' with context7 research..."

      SKILL_PROMPT="Create a new skill called '$SKILL_NAME'.

Description: $SKILL_DESC

This skill involves these libraries/tools: $SKILL_LIBS

Instructions from session analysis:
$SKILL_INSTRUCTIONS

IMPORTANT STEPS:
1. First, use context7 (resolve-library-id then get-library-docs) to research each of these libraries/tools to make sure the skill references correct, up-to-date APIs: $SKILL_LIBS
2. Then create the skill at $PROJECT_DIR/.claude/skills/$SKILL_NAME/SKILL.md with:
   - Proper YAML frontmatter (name, description with clear trigger phrases, allowed-tools, etc.)
   - Clear invocation rules: when should this skill be triggered? Be specific.
   - Accurate instructions based on the context7 research
   - The skill should be project-scoped (in .claude/skills/, not here)
3. The skill should work with the coordinator-experimental agent workflow.

Write the skill file directly. Do not ask questions."

      timeout 120 claude -p "$SKILL_PROMPT" --allowedTools "Read,Write,Glob,Grep,mcp__context7__resolve-library-id,mcp__context7__get-library-docs" 2>>"$LOG_FILE" || {
        log "    → ERROR: claude CLI skill creation failed or timed out for '$SKILL_NAME'"
      }

      if [ -f "$PROJECT_DIR/.claude/skills/$SKILL_NAME/SKILL.md" ]; then
        log "    → Skill '$SKILL_NAME' created successfully"
      else
        log "    → Skill '$SKILL_NAME' creation may have failed — file not found"
      fi
      ;;
  esac
done

# Log session summary
SESSION_SUMMARY=$(printf '%s\n' "$RESULT" | jq -r '.session_summary // "No summary"')
log "Session summary: $SESSION_SUMMARY"

# Append to learning inbox if .coord exists
if [ -d "$PROJECT_DIR/.coord" ]; then
  INBOX="$PROJECT_DIR/.coord/learning-inbox.jsonl"
  for i in $(seq 0 $((LEARNING_COUNT - 1))); do
    DEST=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].destination // \"skip\"")
    if [ "$DEST" != "skip" ]; then
      TITLE=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].title // empty")
      CONTENT=$(printf '%s\n' "$RESULT" | jq -r ".learnings[$i].content // empty")
      TIMESTAMP=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
      printf '%s\n' "$RESULT" | jq -c --arg sid "$SESSION_ID" --arg ts "$TIMESTAMP" --arg dest "$DEST" --argjson idx "$i" \
        '{session_id: $sid, learning: (.learnings[$idx].title + ": " + .learnings[$idx].content), category: $dest, timestamp: $ts}' \
        >> "$INBOX"
    fi
  done
  log "Appended learnings to .coord/learning-inbox.jsonl"
fi

log "Learning extraction complete for session $SESSION_ID"
exit 0
