#!/bin/bash
# Hook: Stop
# Captures the git diff produced by Claude's response and pairs it with the prompt.

set -euo pipefail

INPUT=$(cat)
SESSION_ID=$(echo "$INPUT" | jq -r '.session_id')
CWD=$(echo "$INPUT" | jq -r '.cwd')

# Use plugin data dir if available, fallback to ~/.prompt-tracker
DATA_DIR="${CLAUDE_PLUGIN_DATA:-$HOME/.prompt-tracker}"
STATE_DIR="$DATA_DIR/state"
STATE_FILE="$STATE_DIR/${SESSION_ID}.json"
LOG_DIR="$DATA_DIR/logs"
mkdir -p "$LOG_DIR"

# No state file means no prompt was captured (non-git dir, empty prompt, etc.)
if [ ! -f "$STATE_FILE" ]; then
    exit 0
fi

STATE=$(cat "$STATE_FILE")
PROMPT=$(echo "$STATE" | jq -r '.prompt')
HEAD_REV=$(echo "$STATE" | jq -r '.head_rev')
BASELINE_DIFF=$(echo "$STATE" | jq -r '.baseline_diff')
BASELINE_STAGED=$(echo "$STATE" | jq -r '.baseline_staged')
BASELINE_UNTRACKED=$(echo "$STATE" | jq -r '.baseline_untracked')
PROMPT_TIMESTAMP=$(echo "$STATE" | jq -r '.timestamp')
SAVED_CWD=$(echo "$STATE" | jq -r '.cwd')

if ! git -C "$SAVED_CWD" rev-parse --is-inside-work-tree &>/dev/null; then
    rm -f "$STATE_FILE"
    exit 0
fi

# Capture current state
CURRENT_HEAD=$(git -C "$SAVED_CWD" rev-parse HEAD 2>/dev/null || echo "no-commits")
CURRENT_UNTRACKED=$(git -C "$SAVED_CWD" ls-files --others --exclude-standard 2>/dev/null || true)

# Build the total diff of what Claude changed
TOTAL_DIFF=""

# 1. New commits made during this turn
if [ "$HEAD_REV" != "$CURRENT_HEAD" ] && [ "$HEAD_REV" != "no-commits" ]; then
    COMMITTED_DIFF=$(git -C "$SAVED_CWD" diff "$HEAD_REV".."$CURRENT_HEAD" 2>/dev/null || true)
    if [ -n "$COMMITTED_DIFF" ]; then
        TOTAL_DIFF="${TOTAL_DIFF}${COMMITTED_DIFF}"
    fi
fi

# 2. Uncommitted changes (subtract baseline to get only Claude's changes)
if [ -z "$BASELINE_DIFF" ] && [ -z "$BASELINE_STAGED" ]; then
    # Baseline was clean — current uncommitted changes are all Claude's
    WORKING_DIFF=$(git -C "$SAVED_CWD" diff 2>/dev/null || true)
    STAGED_DIFF=$(git -C "$SAVED_CWD" diff --cached 2>/dev/null || true)
    if [ -n "$WORKING_DIFF" ]; then
        TOTAL_DIFF="${TOTAL_DIFF}${WORKING_DIFF}"
    fi
    if [ -n "$STAGED_DIFF" ]; then
        TOTAL_DIFF="${TOTAL_DIFF}${STAGED_DIFF}"
    fi
else
    # Baseline was dirty — capture full diff vs HEAD if no new commits
    if [ "$HEAD_REV" = "$CURRENT_HEAD" ]; then
        WORKING_DIFF=$(git -C "$SAVED_CWD" diff HEAD 2>/dev/null || true)
        if [ "$WORKING_DIFF" != "$BASELINE_DIFF" ]; then
            TOTAL_DIFF="${TOTAL_DIFF}${WORKING_DIFF}"
        fi
    fi
fi

# 3. New untracked files
NEW_UNTRACKED=$(comm -13 <(echo "$BASELINE_UNTRACKED" | sort) <(echo "$CURRENT_UNTRACKED" | sort) 2>/dev/null || true)
if [ -n "$NEW_UNTRACKED" ]; then
    while IFS= read -r f; do
        if [ -n "$f" ] && [ -f "$SAVED_CWD/$f" ]; then
            TOTAL_DIFF="${TOTAL_DIFF}
--- /dev/null
+++ b/$f
$(sed 's/^/+/' "$SAVED_CWD/$f")"
        fi
    done <<< "$NEW_UNTRACKED"
fi

# Skip logging if there were no code changes
if [ -z "$TOTAL_DIFF" ] && [ -z "$NEW_UNTRACKED" ]; then
    rm -f "$STATE_FILE"
    exit 0
fi

# Write log entry
LOG_FILE="$LOG_DIR/$(date -u +%Y-%m-%d).jsonl"

jq -n -c \
    --arg prompt "$PROMPT" \
    --arg timestamp "$PROMPT_TIMESTAMP" \
    --arg diff "$TOTAL_DIFF" \
    '{
        prompt: $prompt,
        timestamp: $timestamp,
        diff: $diff
    }' >> "$LOG_FILE"

# Clean up state file
rm -f "$STATE_FILE"

exit 0
