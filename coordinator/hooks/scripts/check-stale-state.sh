#!/usr/bin/env bash
# check-stale-state.sh
# SessionStart hook (async). Checks if .coord/ state files are stale and warns Claude.
# Always exits 0 (non-blocking).

INPUT=$(cat)
REPO_ROOT=$(echo "$INPUT" | jq -r '.cwd // "."')
STALE_THRESHOLD=7200  # 2 hours in seconds
NOW=$(date +%s)

CONTEXT_PACKET="${REPO_ROOT}/.coord/context-packet.md"
COMMAND_INTENT="${REPO_ROOT}/docs/context/command-intent.md"
TASK_LEDGER="${REPO_ROOT}/.coord/task-ledger.json"

warnings=()
details=()

# Helper: get file modification time in seconds since epoch (macOS)
file_mtime() {
    stat -f %m "$1" 2>/dev/null
}

# Check context-packet.md
if [[ -f "$CONTEXT_PACKET" ]]; then
    mtime=$(file_mtime "$CONTEXT_PACKET")
    if [[ -n "$mtime" ]]; then
        age=$(( NOW - mtime ))
        if (( age > STALE_THRESHOLD )); then
            age_hours=$(( age / 3600 ))
            warnings+=("context-packet.md is ${age_hours}h old")
            details+=(".coord/context-packet.md last modified ${age_hours} hours ago — may not reflect current GitHub state")
        fi
    fi
fi

# Check command-intent.md
if [[ -f "$COMMAND_INTENT" ]]; then
    mtime=$(file_mtime "$COMMAND_INTENT")
    if [[ -n "$mtime" ]]; then
        age=$(( NOW - mtime ))
        if (( age > STALE_THRESHOLD )); then
            age_hours=$(( age / 3600 ))
            warnings+=("command-intent.md is ${age_hours}h old")
            details+=("docs/context/command-intent.md last modified ${age_hours} hours ago — intent may be outdated")
        fi
    fi
fi

# Check task-ledger.json for in-flight tasks
in_flight_count=0
if [[ -f "$TASK_LEDGER" ]]; then
    if command -v jq &>/dev/null; then
        in_flight_count=$(jq '[.[] | select(.status == "in-flight")] | length' "$TASK_LEDGER" 2>/dev/null || echo 0)
    else
        # Fallback: grep-based count
        in_flight_count=$(grep -c '"status".*"in-flight"' "$TASK_LEDGER" 2>/dev/null || echo 0)
    fi
    if (( in_flight_count > 0 )); then
        warnings+=("${in_flight_count} in-flight task(s) in ledger from prior session")
        details+=("task-ledger.json shows ${in_flight_count} task(s) still marked in-flight — verify actual status on GitHub before resuming")
    fi
fi

# Confirm gh CLI works and repo has a remote (only if .coord/ exists at all)
gh_status=""
if [[ -d "${REPO_ROOT}/.coord" ]]; then
    if command -v gh &>/dev/null; then
        gh_check=$(gh issue list --state open --json number --limit 1 2>&1)
        if [[ $? -ne 0 ]]; then
            warnings+=("gh CLI check failed: ${gh_check}")
            details+=("gh CLI returned an error — GitHub access may be unavailable: ${gh_check}")
        else
            gh_status="ok"
        fi
    else
        warnings+=("gh CLI not found in PATH")
        details+=("gh CLI is not available — cannot verify GitHub issue state")
    fi
fi

# Build output JSON
if (( ${#warnings[@]} > 0 )); then
    # Serialize arrays to JSON
    warnings_json=$(printf '%s\n' "${warnings[@]}" | jq -R . | jq -s .)
    details_json=$(printf '%s\n' "${details[@]}" | jq -R . | jq -s .)

    jq -n \
        --argjson warnings "$warnings_json" \
        --argjson details "$details_json" \
        --arg gh_status "$gh_status" \
        '{
            additionalContext: {
                type: "stale-coordinator-state-warning",
                severity: "warning",
                summary: "Coordinator state files from a prior session may be stale. Re-verify against GitHub before acting on cached state.",
                warnings: $warnings,
                details: $details,
                gh_cli_status: $gh_status,
                recommended_action: "Before resuming: (1) run `gh issue list` to get current open issues, (2) re-read .coord/context-packet.md critically, (3) do not trust in-flight task statuses without confirming on GitHub."
            }
        }'
else
    # No warnings — output minimal JSON (still valid hook output)
    jq -n '{
        additionalContext: {
            type: "stale-coordinator-state-check",
            severity: "info",
            summary: "Coordinator state files are fresh or absent. No stale-state risk detected."
        }
    }'
fi

exit 0
