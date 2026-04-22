---
name: view-log
description: View prompt-tracker logs — shows prompts and the code diffs they produced
argument-hint: "[date|--all|--stats|--json]"
allowed-tools: [Bash]
---

View the prompt-tracker audit log. Run the viewer script to display logged prompts and their resulting diffs.

## Arguments

The user invoked this with: $ARGUMENTS

## Instructions

Run the following command, substituting the user's argument if provided:

```bash
bash ${CLAUDE_PLUGIN_ROOT}/hooks/view-log.sh $ARGUMENTS
```

If no argument was given, run it without arguments (shows today's log).

Display the output to the user. If there are no logs yet, tell the user that no prompts with code changes have been recorded yet.

Available arguments:
- No argument: today's entries
- A date like `2026-04-21`: entries for that specific date
- `--all`: all entries across all dates
- `--stats`: summary statistics (total prompts, most-changed files)
- `--json`: raw JSONL output for today (for scripting/analysis)
