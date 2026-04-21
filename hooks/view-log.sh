#!/bin/bash
# View prompt-tracker logs in a human-readable format.
# Usage:
#   view-log.sh                    # today's log
#   view-log.sh 2026-04-21         # specific date
#   view-log.sh --all              # all logs
#   view-log.sh --json             # raw JSONL (today)
#   view-log.sh --stats            # summary statistics

DATA_DIR="${CLAUDE_PLUGIN_DATA:-$HOME/.prompt-tracker}"
LOG_DIR="$DATA_DIR/logs"

if [ ! -d "$LOG_DIR" ]; then
    echo "No logs found yet."
    exit 0
fi

show_entry() {
    local entry="$1"
    local prompt=$(echo "$entry" | jq -r '.prompt')
    local prompt_ts=$(echo "$entry" | jq -r '.prompt_timestamp')
    local stop_ts=$(echo "$entry" | jq -r '.stop_timestamp')
    local file_count=$(echo "$entry" | jq -r '.file_count')
    local files=$(echo "$entry" | jq -r '.files_changed | join(", ")')
    local new_files=$(echo "$entry" | jq -r '.new_files | join(", ")')
    local diff=$(echo "$entry" | jq -r '.diff')
    local cwd=$(echo "$entry" | jq -r '.cwd')
    local head_before=$(echo "$entry" | jq -r '.head_before' | head -c 8)
    local head_after=$(echo "$entry" | jq -r '.head_after' | head -c 8)

    echo "========================================================================"
    echo "  Time:    $prompt_ts -> $stop_ts"
    echo "  Dir:     $cwd"
    echo "  Prompt:  $prompt"
    echo "------------------------------------------------------------------------"
    echo "  Files changed ($file_count): $files"
    if [ -n "$new_files" ] && [ "$new_files" != "" ]; then
        echo "  New files: $new_files"
    fi
    if [ "$head_before" != "$head_after" ]; then
        echo "  Commits: $head_before -> $head_after"
    fi
    echo "------------------------------------------------------------------------"
    echo "$diff"
    echo ""
}

show_stats() {
    local files="$@"
    local total_entries=0
    local total_files_changed=0
    local total_new_files=0

    for f in $files; do
        [ -f "$f" ] || continue
        while IFS= read -r line; do
            total_entries=$((total_entries + 1))
            fc=$(echo "$line" | jq -r '.file_count')
            nf=$(echo "$line" | jq -r '.new_files | length')
            total_files_changed=$((total_files_changed + fc))
            total_new_files=$((total_new_files + nf))
        done < "$f"
    done

    echo "=== Prompt Tracker Stats ==="
    echo "Total prompts with code changes: $total_entries"
    echo "Total files modified: $total_files_changed"
    echo "Total new files created: $total_new_files"
    echo ""

    echo "Most frequently changed files:"
    for f in $files; do
        [ -f "$f" ] || continue
        cat "$f"
    done | jq -r '.files_changed[]' 2>/dev/null | sort | uniq -c | sort -rn | head -10
}

case "${1:-}" in
    --all)
        for f in "$LOG_DIR"/*.jsonl; do
            [ -f "$f" ] || continue
            echo "=== $(basename "$f" .jsonl) ==="
            while IFS= read -r line; do
                show_entry "$line"
            done < "$f"
        done
        ;;
    --json)
        DATE="${2:-$(date -u +%Y-%m-%d)}"
        LOG_FILE="$LOG_DIR/${DATE}.jsonl"
        if [ -f "$LOG_FILE" ]; then
            cat "$LOG_FILE"
        else
            echo "No log for $DATE"
        fi
        ;;
    --stats)
        show_stats "$LOG_DIR"/*.jsonl
        ;;
    "")
        DATE="$(date -u +%Y-%m-%d)"
        LOG_FILE="$LOG_DIR/${DATE}.jsonl"
        if [ ! -f "$LOG_FILE" ]; then
            echo "No entries for today ($DATE)."
            exit 0
        fi
        while IFS= read -r line; do
            show_entry "$line"
        done < "$LOG_FILE"
        ;;
    *)
        LOG_FILE="$LOG_DIR/${1}.jsonl"
        if [ -f "$LOG_FILE" ]; then
            while IFS= read -r line; do
                show_entry "$line"
            done < "$LOG_FILE"
        else
            echo "No log for $1"
        fi
        ;;
esac
