#!/usr/bin/env bash
# check-uncommitted-work.sh
# Stop hook (async). Safety net that warns if there are uncommitted changes,
# especially in a git worktree where uncommitted work would be lost on cleanup.
# Always exits 0 (non-blocking).

# Check if we're in a git repo at all
if ! git rev-parse --is-inside-work-tree &>/dev/null; then
    exit 0
fi

# Check for uncommitted changes (staged + unstaged + untracked)
DIRTY=$(git status --porcelain 2>/dev/null)
if [[ -z "$DIRTY" ]]; then
    exit 0
fi

# Count changed files
CHANGED_COUNT=$(echo "$DIRTY" | wc -l | tr -d ' ')

# Check if we're in a worktree (higher severity — work will be lost on cleanup)
IN_WORKTREE=false
if git rev-parse --git-common-dir &>/dev/null; then
    GIT_DIR=$(git rev-parse --git-dir 2>/dev/null)
    GIT_COMMON=$(git rev-parse --git-common-dir 2>/dev/null)
    if [[ "$GIT_DIR" != "$GIT_COMMON" ]]; then
        IN_WORKTREE=true
    fi
fi

BRANCH=$(git branch --show-current 2>/dev/null || echo "unknown")

if [[ "$IN_WORKTREE" == "true" ]]; then
    SEVERITY="warning"
    SUMMARY="UNCOMMITTED WORK IN WORKTREE — ${CHANGED_COUNT} file(s) will be LOST when this worktree is cleaned up. You must commit before reporting completion."
    ACTION="Stage and commit your changes NOW: git add <specific files> && git commit -m 'feat: description'. Worktree cleanup will destroy uncommitted work."
else
    SEVERITY="warning"
    SUMMARY="Uncommitted changes detected — ${CHANGED_COUNT} file(s) on branch '${BRANCH}'. Commit before reporting completion."
    ACTION="Stage and commit your changes: git add <specific files> && git commit -m 'feat: description'. Uncommitted work cannot be merged by the coordinator."
fi

# Build file list (first 10 files max)
FILE_LIST=$(echo "$DIRTY" | head -10 | awk '{print $2}' | jq -R . | jq -s .)

jq -n \
    --arg severity "$SEVERITY" \
    --arg summary "$SUMMARY" \
    --arg action "$ACTION" \
    --arg branch "$BRANCH" \
    --argjson files "$FILE_LIST" \
    --arg in_worktree "$IN_WORKTREE" \
    --arg changed_count "$CHANGED_COUNT" \
    '{
        additionalContext: {
            type: "uncommitted-work-warning",
            severity: $severity,
            summary: $summary,
            branch: $branch,
            in_worktree: $in_worktree,
            changed_file_count: $changed_count,
            changed_files_sample: $files,
            recommended_action: $action
        }
    }'

exit 0
