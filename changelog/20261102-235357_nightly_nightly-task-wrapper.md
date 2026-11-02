---
ts: 2026-11-02T23:53:57Z
agent: nightly
branch: dev
type: feat
tasks: [T-029]
files: [scripts/nightly_insights.cmd, docs/NIGHTLY.md, docs/NEEDS_USER.md]
---

## What changed

Task Scheduler wrapper for the nightly insight job: starts Ollama if it is not answering (and stops it afterwards only if it started it), runs .venv python -m remixer.cli insights nightly from the repo root, appends to data/logs/nightly.log. docs/NIGHTLY.md has the exact Register-ScheduledTask (daily 03:00, StartWhenAvailable) and the disable and remove commands.

## Why

The user asked to register T-029 in Windows Task Scheduler as 'Pastiche Nightly Insights'.

## How to verify

Ran by hand: Ollama down gives {skipped: llm unavailable}, exit 0; the wrapper started Ollama, ran a real night (0 candidates: no playback events in data/ yet), stopped Ollama, exit 0; a normal rerun the same day gives not due, exit 0. Registration was refused by the permission system (persistent configuration) and was not attempted another way; schtasks /run is therefore untested.

## Next / handoff

User: run the Register-ScheduledTask block in docs/NIGHTLY.md, then schtasks /run /tn "Pastiche Nightly Insights" and check data/logs/nightly.log.
