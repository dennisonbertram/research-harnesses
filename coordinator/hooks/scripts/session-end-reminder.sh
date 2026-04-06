#!/usr/bin/env bash
# session-end-reminder.sh
# Stop hook (async). Warns if coordinator state hasn't been saved or in-flight tasks exist.
# Always exits 0 (non-blocking).

INPUT=$(cat)
REPO_ROOT=$(echo "$INPUT" | jq -r '.cwd // "."')
RECENT_THRESHOLD=600  # 10 minutes in seconds
NOW=$(date +%s)

COORD_DIR="${REPO_ROOT}/.coord"
CONTEXT_PACKET="${COORD_DIR}/context-packet.md"
TASK_LEDGER="${COORD_DIR}/task-ledger.json"

# Only proceed if coordinator was active this session
if [[ ! -d "$COORD_DIR" ]]; then
    # Coordinator was not active — output minimal JSON and exit
    jq -n '{
        additionalContext: {
            type: "session-end-check",
            severity: "info",
            summary: "No coordinator state directory found. Nothing to save."
        }
    }'
    exit 0
fi

warnings=()
details=()

# Helper: get file modification time in seconds since epoch (macOS)
file_mtime() {
    stat -f %m "$1" 2>/dev/null
}

# Check if context-packet.md was updated recently
context_stale=false
if [[ -f "$CONTEXT_PACKET" ]]; then
    mtime=$(file_mtime "$CONTEXT_PACKET")
    if [[ -n "$mtime" ]]; then
        age=$(( NOW - mtime ))
        if (( age > RECENT_THRESHOLD )); then
            age_min=$(( age / 60 ))
            context_stale=true
            warnings+=("context-packet.md has not been updated in ${age_min} minutes")
            details+=(".coord/context-packet.md last modified ${age_min} minutes ago — session work may not be captured")
        fi
    fi
else
    context_stale=true
    warnings+=("context-packet.md does not exist")
    details+=(".coord/context-packet.md is missing — coordinator state has never been saved this session")
fi

# Check task-ledger.json for in-flight tasks
in_flight_count=0
if [[ -f "$TASK_LEDGER" ]]; then
    if command -v jq &>/dev/null; then
        in_flight_count=$(jq '[.[] | select(.status == "in-flight")] | length' "$TASK_LEDGER" 2>/dev/null || echo 0)
    else
        in_flight_count=$(grep -c '"status".*"in-flight"' "$TASK_LEDGER" 2>/dev/null || echo 0)
    fi
    if (( in_flight_count > 0 )); then
        warnings+=("${in_flight_count} task(s) still marked in-flight")
        details+=("task-ledger.json has ${in_flight_count} in-flight task(s) — these will appear as stale state when the session resumes")
    fi
fi

# Emit output
if (( ${#warnings[@]} > 0 )); then
    warnings_json=$(printf '%s\n' "${warnings[@]}" | jq -R . | jq -s .)
    details_json=$(printf '%s\n' "${details[@]}" | jq -R . | jq -s .)

    jq -n \
        --argjson warnings "$warnings_json" \
        --argjson details "$details_json" \
        '{
            additionalContext: {
                type: "session-end-coordinator-reminder",
                severity: "warning",
                summary: "Coordinator end-of-session protocol may not have been completed.",
                warnings: $warnings,
                details: $details,
                recommended_action: "Before closing: (1) update .coord/context-packet.md with session summary, (2) mark any completed tasks in task-ledger.json, (3) post a handoff comment on in-flight GitHub issues so the next session can resume cleanly."
            }
        }'
else
    jq -n '{
        additionalContext: {
            type: "session-end-check",
            severity: "info",
            summary: "Coordinator state is current and no in-flight tasks remain. Safe to close."
        }
    }'
fi

exit 0
