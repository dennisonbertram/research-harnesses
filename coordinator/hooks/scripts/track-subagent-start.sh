#!/usr/bin/env bash
# track-subagent-start.sh
# PreToolUse hook (synchronous) matched on Agent tool.
# Records subagent spawn to .coord/inflight/{agent-id}.json for crash recovery.
# MUST be fast (<50ms). No stdout output. Exit 0 always.

set -euo pipefail

INPUT=$(cat)

# Extract cwd from hook input
REPO_ROOT=$(printf '%s' "$INPUT" | jq -r '.cwd // "."')

# If .coord/ does not exist in this project, coordinator is not active — exit silently
if [[ ! -d "${REPO_ROOT}/.coord" ]]; then
    exit 0
fi

INFLIGHT_DIR="${REPO_ROOT}/.coord/inflight"
mkdir -p "$INFLIGHT_DIR"

# Extract fields from tool_input
AGENT_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_input.name // ""')
AGENT_TYPE=$(printf '%s' "$INPUT" | jq -r '.tool_input.subagent_type // "unknown"')
DESCRIPTION=$(printf '%s' "$INPUT" | jq -r '.tool_input.description // ""')
PROMPT_FULL=$(printf '%s' "$INPUT" | jq -r '.tool_input.prompt // ""')
ISOLATION=$(printf '%s' "$INPUT" | jq -r '.tool_input.isolation // ""')

# Truncate prompt to first 500 chars
PROMPT_PREVIEW=$(printf '%s' "$PROMPT_FULL" | cut -c1-500)

# Determine agent ID: use name if present, else {type}-{timestamp}
TIMESTAMP=$(date -u +"%Y%m%dT%H%M%SZ")
if [[ -n "$AGENT_NAME" ]]; then
    AGENT_ID="$AGENT_NAME"
else
    AGENT_ID="${AGENT_TYPE}-${TIMESTAMP}"
fi

STARTED_AT=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Write inflight file using jq for safe JSON construction
jq -n \
    --arg agent_id "$AGENT_ID" \
    --arg agent_type "$AGENT_TYPE" \
    --arg description "$DESCRIPTION" \
    --arg prompt_preview "$PROMPT_PREVIEW" \
    --arg isolation "$ISOLATION" \
    --arg started_at "$STARTED_AT" \
    '{
        agent_id: $agent_id,
        agent_type: $agent_type,
        description: $description,
        prompt_preview: $prompt_preview,
        isolation: $isolation,
        status: "starting",
        started_at: $started_at,
        ended_at: null,
        result_summary: null
    }' > "${INFLIGHT_DIR}/${AGENT_ID}.json"

exit 0
