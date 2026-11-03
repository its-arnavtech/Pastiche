---
ts: 2026-11-03T16:57:38Z
agent: nightly
branch: dev
type: docs
tasks: [T-029]
files: [docs/NEEDS_USER.md, docs/NIGHTLY.md, scripts/nightly_insights.cmd]
---

## What changed

NEEDS_USER item 5 marked done (task registered by gpt-sol in 926b8c3) and its broken log path fixed; removed the unused scripts/nightly_insights.cmd and the NIGHTLY.md line that pointed at it.

## Why

The user asked to clean up the stale note and the unused wrapper after gpt-sol registered the task with an inline Python action.

## How to verify

Registered task unchanged: Ready, next run 03:00, last result 0; no remaining references to the wrapper outside the changelog.

## Next / handoff

None.
