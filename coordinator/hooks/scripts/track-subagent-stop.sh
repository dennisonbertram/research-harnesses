#!/usr/bin/env bash
# track-subagent-stop.sh
# SubagentStop hook (async). Updates the inflight record when a subagent completes.
# Appends to .coord/inflight/history.jsonl for audit trail.
# Exit 0 always.

set -uo pipefail

INPUT=$(cat)

# Extract cwd; fall back to current working directory
REPO_ROOT=$(printf '%s' "$INPUT" | jq -r '.cwd // "."')

# If .coord/ does not exist, coordinator is not active — exit silently
if [[ ! -d "${REPO_ROOT}/.coord" ]]; then
    exit 0
fi

INFLIGHT_DIR="${REPO_ROOT}/.coord/inflight"
LOG_FILE="${INFLIGHT_DIR}/tracking.log"
mkdir -p "$INFLIGHT_DIR"

log_error() {
    printf '[%s] track-subagent-stop: %s\n' "$(date -u +"%Y-%m-%dT%H:%M:%SZ")" "$1" >> "$LOG_FILE" 2>/dev/null || true
}

# Extract fields from stdin — be defensive with // defaults
AGENT_NAME=$(printf '%s' "$INPUT" | jq -r '.agent_name // ""')
AGENT_TYPE=$(printf '%s' "$INPUT" | jq -r '.agent_type // "unknown"')
DURATION_MS=$(printf '%s' "$INPUT" | jq -r '.duration_ms // null')
ERROR=$(printf '%s' "$INPUT" | jq -r '.error // empty' 2>/dev/null || true)
RESULT_FULL=$(printf '%s' "$INPUT" | jq -r '.result // ""')

# Truncate result to first 1000 chars
RESULT_SUMMARY=$(printf '%s' "$RESULT_FULL" | cut -c1-1000)

# Determine status
if [[ -n "$ERROR" ]]; then
    STATUS="failed"
else
    STATUS="completed"
fi

ENDED_AT=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

# Determine agent ID from agent_name
AGENT_ID="$AGENT_NAME"

# Find the inflight file
INFLIGHT_FILE=""
if [[ -n "$AGENT_ID" && -f "${INFLIGHT_DIR}/${AGENT_ID}.json" ]]; then
    INFLIGHT_FILE="${INFLIGHT_DIR}/${AGENT_ID}.json"
fi

# If not found by name, scan for oldest matching by agent_type with status "starting"
if [[ -z "$INFLIGHT_FILE" ]]; then
    OLDEST_FILE=""
    OLDEST_MTIME=9999999999999
    for f in "${INFLIGHT_DIR}"/*.json; do
        [[ -f "$f" ]] || continue
        # Skip history and non-record files
        [[ "$f" == *history* ]] && continue
        f_type=$(jq -r '.agent_type // ""' "$f" 2>/dev/null || true)
        f_status=$(jq -r '.status // ""' "$f" 2>/dev/null || true)
        if [[ "$f_type" == "$AGENT_TYPE" && "$f_status" == "starting" ]]; then
            f_mtime=$(stat -f %m "$f" 2>/dev/null || stat -c %Y "$f" 2>/dev/null || echo 9999999999999)
            if (( f_mtime < OLDEST_MTIME )); then
                OLDEST_MTIME=$f_mtime
                OLDEST_FILE="$f"
            fi
        fi
    done
    if [[ -n "$OLDEST_FILE" ]]; then
        INFLIGHT_FILE="$OLDEST_FILE"
        log_error "No exact match for agent '${AGENT_ID}'; fell back to oldest matching file: ${OLDEST_FILE}"
    fi
fi

# Read existing data for history line, then update
STARTED_AT=""
DESCRIPTION=""
if [[ -n "$INFLIGHT_FILE" ]]; then
    STARTED_AT=$(jq -r '.started_at // ""' "$INFLIGHT_FILE" 2>/dev/null || true)
    DESCRIPTION=$(jq -r '.description // ""' "$INFLIGHT_FILE" 2>/dev/null || true)

    # Update inflight file in-place
    TMP_FILE=$(mktemp)
    jq \
        --arg status "$STATUS" \
        --arg ended_at "$ENDED_AT" \
        --arg result_summary "$RESULT_SUMMARY" \
        --argjson duration_ms "${DURATION_MS:-null}" \
        '.status = $status | .ended_at = $ended_at | .result_summary = $result_summary | .duration_ms = $duration_ms' \
        "$INFLIGHT_FILE" > "$TMP_FILE" 2>/dev/null && mv "$TMP_FILE" "$INFLIGHT_FILE" || {
            log_error "Failed to update inflight file: ${INFLIGHT_FILE}"
            rm -f "$TMP_FILE"
        }
else
    log_error "No inflight file found for agent '${AGENT_ID}' (type: ${AGENT_TYPE})"
fi

# Append to history.jsonl regardless of whether we found an inflight file
HISTORY_FILE="${INFLIGHT_DIR}/history.jsonl"
jq -cn \
    --arg agent_id "${AGENT_ID:-unknown}" \
    --arg agent_type "$AGENT_TYPE" \
    --arg status "$STATUS" \
    --arg started_at "$STARTED_AT" \
    --arg ended_at "$ENDED_AT" \
    --argjson duration_ms "${DURATION_MS:-null}" \
    --arg description "$DESCRIPTION" \
    '{
        agent_id: $agent_id,
        agent_type: $agent_type,
        status: $status,
        started_at: $started_at,
        ended_at: $ended_at,
        duration_ms: $duration_ms,
        description: $description
    }' >> "$HISTORY_FILE" 2>/dev/null || log_error "Failed to append to history.jsonl"

exit 0
