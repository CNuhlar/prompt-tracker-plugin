#!/bin/bash
# Export prompt-tracker logs as a self-contained HTML report.
# Usage:
#   export-html.sh                 # today's log
#   export-html.sh 2026-04-21      # specific date
#   export-html.sh --all           # all logs

set -euo pipefail

DATA_DIR="${CLAUDE_PLUGIN_DATA:-$HOME/.prompt-tracker}"
LOG_DIR="$DATA_DIR/logs"
EXPORT_DIR="$DATA_DIR/exports"
mkdir -p "$EXPORT_DIR"

if [ ! -d "$LOG_DIR" ]; then
    echo "No logs found yet."
    exit 0
fi

# Collect entries
ENTRIES="[]"

case "${1:-}" in
    --all)
        LABEL="all"
        for f in "$LOG_DIR"/*.jsonl; do
            [ -f "$f" ] || continue
            while IFS= read -r line; do
                ENTRIES=$(echo "$ENTRIES" | jq --argjson entry "$line" '. + [$entry]')
            done < "$f"
        done
        ;;
    "")
        LABEL="$(date -u +%Y-%m-%d)"
        LOG_FILE="$LOG_DIR/${LABEL}.jsonl"
        if [ ! -f "$LOG_FILE" ]; then
            echo "No entries for today ($LABEL)."
            exit 0
        fi
        while IFS= read -r line; do
            ENTRIES=$(echo "$ENTRIES" | jq --argjson entry "$line" '. + [$entry]')
        done < "$LOG_FILE"
        ;;
    *)
        LABEL="$1"
        LOG_FILE="$LOG_DIR/${1}.jsonl"
        if [ ! -f "$LOG_FILE" ]; then
            echo "No log for $1"
            exit 1
        fi
        while IFS= read -r line; do
            ENTRIES=$(echo "$ENTRIES" | jq --argjson entry "$line" '. + [$entry]')
        done < "$LOG_FILE"
        ;;
esac

COUNT=$(echo "$ENTRIES" | jq 'length')
if [ "$COUNT" -eq 0 ]; then
    echo "No entries to export."
    exit 0
fi

EXPORT_FILE="$EXPORT_DIR/prompt-tracker-${LABEL}.html"

# Escape JSON for embedding in HTML
ENTRIES_JSON=$(echo "$ENTRIES" | jq -c '.')

cat > "$EXPORT_FILE" << 'HTMLEOF'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>Prompt Tracker Report</title>
<style>
  * { margin: 0; padding: 0; box-sizing: border-box; }
  body { font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', system-ui, sans-serif; background: #0d1117; color: #e6edf3; line-height: 1.5; }
  .container { max-width: 1200px; margin: 0 auto; padding: 24px; }
  header { border-bottom: 1px solid #30363d; padding-bottom: 16px; margin-bottom: 24px; display: flex; justify-content: space-between; align-items: center; }
  h1 { font-size: 24px; font-weight: 600; }
  .stats { display: flex; gap: 24px; }
  .stat { text-align: center; }
  .stat-value { font-size: 28px; font-weight: 700; color: #58a6ff; }
  .stat-label { font-size: 12px; color: #8b949e; text-transform: uppercase; }
  .entry { background: #161b22; border: 1px solid #30363d; border-radius: 8px; margin-bottom: 16px; overflow: hidden; }
  .entry-header { padding: 16px; cursor: pointer; display: flex; justify-content: space-between; align-items: flex-start; gap: 16px; }
  .entry-header:hover { background: #1c2129; }
  .prompt-text { font-size: 15px; flex: 1; word-break: break-word; }
  .entry-meta { display: flex; gap: 12px; flex-shrink: 0; align-items: center; }
  .badge { font-size: 12px; padding: 2px 8px; border-radius: 12px; background: #1f6feb33; color: #58a6ff; white-space: nowrap; }
  .badge-new { background: #23863633; color: #3fb950; }
  .timestamp { font-size: 12px; color: #8b949e; white-space: nowrap; }
  .chevron { color: #8b949e; transition: transform 0.2s; font-size: 18px; }
  .entry.open .chevron { transform: rotate(90deg); }
  .entry-body { display: none; border-top: 1px solid #30363d; }
  .entry.open .entry-body { display: block; }
  .file-list { padding: 12px 16px; background: #0d1117; font-size: 13px; color: #8b949e; }
  .file-list span { color: #e6edf3; }
  .diff-container { padding: 0; overflow-x: auto; }
  .diff-line { font-family: 'SF Mono', 'Fira Code', 'Consolas', monospace; font-size: 13px; padding: 1px 16px; white-space: pre-wrap; word-break: break-all; }
  .diff-add { background: #12261e; color: #3fb950; }
  .diff-del { background: #2d1215; color: #f85149; }
  .diff-hunk { background: #1c2333; color: #58a6ff; padding: 4px 16px; font-style: italic; }
  .diff-file { background: #161b22; color: #d2a8ff; padding: 6px 16px; font-weight: 600; border-top: 1px solid #30363d; }
  .diff-ctx { color: #8b949e; }
  .filter-bar { margin-bottom: 20px; display: flex; gap: 12px; }
  .filter-bar input { flex: 1; padding: 8px 12px; background: #0d1117; border: 1px solid #30363d; border-radius: 6px; color: #e6edf3; font-size: 14px; outline: none; }
  .filter-bar input:focus { border-color: #58a6ff; }
  .filter-bar select { padding: 8px 12px; background: #0d1117; border: 1px solid #30363d; border-radius: 6px; color: #e6edf3; font-size: 14px; }
  .no-results { text-align: center; padding: 48px; color: #8b949e; }
</style>
</head>
<body>
<div class="container">
  <header>
    <h1>Prompt Tracker Report</h1>
    <div class="stats">
      <div class="stat"><div class="stat-value" id="total-prompts">0</div><div class="stat-label">Prompts</div></div>
      <div class="stat"><div class="stat-value" id="total-files">0</div><div class="stat-label">Files Changed</div></div>
      <div class="stat"><div class="stat-value" id="total-additions">0</div><div class="stat-label">Additions</div></div>
      <div class="stat"><div class="stat-value" id="total-deletions">0</div><div class="stat-label">Deletions</div></div>
    </div>
  </header>
  <div class="filter-bar">
    <input type="text" id="search" placeholder="Filter prompts...">
    <select id="sort">
      <option value="newest">Newest first</option>
      <option value="oldest">Oldest first</option>
      <option value="most-files">Most files changed</option>
      <option value="most-diff">Largest diff</option>
    </select>
  </div>
  <div id="entries"></div>
</div>
<script>
const DATA = __DATA_PLACEHOLDER__;

function escapeHtml(s) {
  return s.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
}

function renderDiff(diff) {
  if (!diff) return '';
  return diff.split('\n').map(line => {
    const esc = escapeHtml(line);
    if (line.startsWith('+++') || line.startsWith('---')) return `<div class="diff-line diff-file">${esc}</div>`;
    if (line.startsWith('@@')) return `<div class="diff-line diff-hunk">${esc}</div>`;
    if (line.startsWith('+')) return `<div class="diff-line diff-add">${esc}</div>`;
    if (line.startsWith('-')) return `<div class="diff-line diff-del">${esc}</div>`;
    return `<div class="diff-line diff-ctx">${esc}</div>`;
  }).join('');
}

function countLines(diff, prefix) {
  if (!diff) return 0;
  return diff.split('\n').filter(l => l.startsWith(prefix) && !l.startsWith(prefix + prefix + prefix)).length;
}

function render(data) {
  const container = document.getElementById('entries');
  let totalFiles = 0, totalAdd = 0, totalDel = 0;

  data.forEach(e => {
    totalFiles += e.file_count || 0;
    totalAdd += countLines(e.diff, '+');
    totalDel += countLines(e.diff, '-');
  });

  document.getElementById('total-prompts').textContent = data.length;
  document.getElementById('total-files').textContent = totalFiles;
  document.getElementById('total-additions').textContent = totalAdd;
  document.getElementById('total-deletions').textContent = totalDel;

  if (data.length === 0) {
    container.innerHTML = '<div class="no-results">No matching entries.</div>';
    return;
  }

  container.innerHTML = data.map((e, i) => {
    const files = (e.files_changed || []).join(', ');
    const newFiles = (e.new_files || []);
    const additions = countLines(e.diff, '+');
    const deletions = countLines(e.diff, '-');
    const ts = e.prompt_timestamp ? e.prompt_timestamp.replace('T', ' ').replace('Z', ' UTC') : '';
    return `
      <div class="entry" id="entry-${i}">
        <div class="entry-header" onclick="toggle(${i})">
          <div class="prompt-text">${escapeHtml(e.prompt || '')}</div>
          <div class="entry-meta">
            <span class="badge">${e.file_count || 0} file${(e.file_count||0)!==1?'s':''}</span>
            <span class="badge" style="color:#3fb950">+${additions}</span>
            <span class="badge" style="color:#f85149">-${deletions}</span>
            ${newFiles.length ? `<span class="badge badge-new">${newFiles.length} new</span>` : ''}
            <span class="timestamp">${ts}</span>
            <span class="chevron">&#9654;</span>
          </div>
        </div>
        <div class="entry-body">
          <div class="file-list">Files: <span>${escapeHtml(files)}</span></div>
          <div class="diff-container">${renderDiff(e.diff)}</div>
        </div>
      </div>`;
  }).join('');
}

function toggle(i) {
  document.getElementById('entry-' + i).classList.toggle('open');
}

let current = [...DATA];

document.getElementById('search').addEventListener('input', function() {
  const q = this.value.toLowerCase();
  current = DATA.filter(e => (e.prompt||'').toLowerCase().includes(q) || (e.files_changed||[]).some(f => f.toLowerCase().includes(q)));
  applySort();
});

document.getElementById('sort').addEventListener('change', applySort);

function applySort() {
  const sort = document.getElementById('sort').value;
  const sorted = [...current];
  if (sort === 'newest') sorted.sort((a,b) => (b.prompt_timestamp||'').localeCompare(a.prompt_timestamp||''));
  if (sort === 'oldest') sorted.sort((a,b) => (a.prompt_timestamp||'').localeCompare(b.prompt_timestamp||''));
  if (sort === 'most-files') sorted.sort((a,b) => (b.file_count||0) - (a.file_count||0));
  if (sort === 'most-diff') sorted.sort((a,b) => (b.diff||'').length - (a.diff||'').length);
  render(sorted);
}

render(DATA);
</script>
</body>
</html>
HTMLEOF

# Inject the actual data (use python — sed breaks on large/multiline JSON)
python3 -c "
import sys, json
html = open('$EXPORT_FILE').read()
data = sys.stdin.read()
with open('$EXPORT_FILE', 'w') as f:
    f.write(html.replace('__DATA_PLACEHOLDER__', data))
" <<< "$ENTRIES_JSON"

echo "$EXPORT_FILE"
