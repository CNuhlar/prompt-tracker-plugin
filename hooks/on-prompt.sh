#!/bin/bash
# Hook: UserPromptSubmit
# Captures the user's prompt and snapshots git state before Claude works.

set -euo pipefail

INPUT=$(cat)
SESSION_ID=$(echo "$INPUT" | jq -r '.session_id')
PROMPT=$(echo "$INPUT" | jq -r '.prompt')
CWD=$(echo "$INPUT" | jq -r '.cwd')

# Skip empty prompts or non-git directories
if [ -z "$PROMPT" ] || [ "$PROMPT" = "null" ]; then
    exit 0
fi

if ! git -C "$CWD" rev-parse --is-inside-work-tree &>/dev/null; then
    exit 0
fi

# Use plugin data dir if available, fallback to ~/.prompt-tracker
DATA_DIR="${CLAUDE_PLUGIN_DATA:-$HOME/.prompt-tracker}"
STATE_DIR="$DATA_DIR/state"
mkdir -p "$STATE_DIR"

STATE_FILE="$STATE_DIR/${SESSION_ID}.json"

# Capture current git state
HEAD_REV=$(git -C "$CWD" rev-parse HEAD 2>/dev/null || echo "no-commits")

# Save both staged and unstaged changes as baseline
BASELINE_DIFF=$(git -C "$CWD" diff HEAD 2>/dev/null || true)
BASELINE_STAGED=$(git -C "$CWD" diff --cached 2>/dev/null || true)

# Untracked files list (so we can detect new files Claude creates)
UNTRACKED=$(git -C "$CWD" ls-files --others --exclude-standard 2>/dev/null || true)

# Write state file
jq -n \
    --arg session_id "$SESSION_ID" \
    --arg prompt "$PROMPT" \
    --arg cwd "$CWD" \
    --arg head_rev "$HEAD_REV" \
    --arg baseline_diff "$BASELINE_DIFF" \
    --arg baseline_staged "$BASELINE_STAGED" \
    --arg untracked "$UNTRACKED" \
    --arg timestamp "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{
        session_id: $session_id,
        prompt: $prompt,
        cwd: $cwd,
        head_rev: $head_rev,
        baseline_diff: $baseline_diff,
        baseline_staged: $baseline_staged,
        baseline_untracked: $untracked,
        timestamp: $timestamp
    }' > "$STATE_FILE"

exit 0
