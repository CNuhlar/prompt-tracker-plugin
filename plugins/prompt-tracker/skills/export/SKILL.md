---
name: export
description: Export prompt-tracker logs as a self-contained HTML report for accuracy analysis
argument-hint: "[date|--all]"
allowed-tools: [Bash]
---

Export prompt-tracker logs as an interactive HTML report.

## Arguments

The user invoked this with: $ARGUMENTS

## Instructions

Run the following command:

```bash
bash ${CLAUDE_PLUGIN_ROOT}/hooks/export-html.sh $ARGUMENTS
```

If no argument was given, run without arguments (exports today's log).

The script will output the path to the generated HTML file. Tell the user where the file was saved.
