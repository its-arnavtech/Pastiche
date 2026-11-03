---
ts: 2026-11-03T17:13:11Z
agent: opus-cc
branch: dev
type: fix
tasks: [T-016]
files: [src/remixer/server/app.py, tests/test_player_backend.py, .claude/launch.json]
---

## What changed

The real player backend now lists and streams catalog tracks whose audio sits in place at source_path (read only), not only blob-store tracks; Range requests read just the requested bytes. Added a launch config to start the player (remixer serve on port 8765).

## Why

The catalog's 500 tracks all use source_path, so the player showed an empty library and the nightly job could never get real listening events.

## How to verify

tests/test_player_backend.py 6 passed (new: in-place track served, range read, file unchanged); tests/web 42 passed (21 x mock and fastapi); player loads 500 tracks in the browser, audio range request returns 206.

## Next / handoff

Listen in the player to generate playback events, then run the nightly job.
