# StemDNA (repo `Pastiche`): project status, 2026-11-03

Briefing for the agent that plans the next task(s). Every number below was checked on 2026-11-03 against the repo, the
data directory or the machine, unless a source document is named. Read `AGENTS.md` before acting; its rules still apply.

## 1. Snapshot

| Item | State |
|---|---|
| Phase | POC 1 complete, released as tag `v0.1-poc1` on `main`. POC 2 (commercial) exists on paper only. The project was paused on 2026-10-29 and resumed on 2026-11-02 only for nightly-job and player work. |
| Branches | `dev` at `3f5ab8b`, pushed and clean. `main` at `6b655a8`. `dev` is 4 commits ahead of `main` (nightly docs, unused-wrapper cleanup, a player fix; 9 files). Three merged remote branches (plus a local copy of one) still await deletion by the user. |
| Tests | `uv run pytest`: **427 passed, 0 failed, 0 skipped** in 388 s. The browser tests run on the system Microsoft Edge, against both the mock and the real backend. |
| Tasks | T-001 to T-031 are all done; **no open tasks**. GPU, CPU and NPU locks are free. |
| Running now | Nothing from the project except an idle `ollama serve`, started by the 11:01 nightly run; the job leaves it running by design. The player was stopped. |
| Scheduled | Windows task **Pastiche Nightly Insights**: daily 03:00, user `Arnav`, interactive only, missed-start catch-up, no wake. Last result 0. Next run 2026-11-04 03:00. Docs: `docs/NIGHTLY.md`. |
| Free disk | 512 GB on `C:`. The bench floor is 10 GB. |

## 2. What the system is

A local pipeline (package `src/remixer/`, CLI `remixer`, Python 3.11 with `uv`, Windows laptop) runs these stages:

1. Ingest a music library.
2. Separate each track into stems with Demucs on the GPU.
3. Analyze tempo, key and loudness per 5-second window.
4. Embed stems and windows with CLAP.
5. Learn the owner's taste: an MLP over embeddings, exported to the NPU via OpenVINO.
6. Plan new tracks as recipes of recombined stems. Recipes are content-addressed, versioned and banned by lineage.
7. Render them with Rubber Band and Pedalboard, section-cached, so a ban re-renders only the affected sections.
8. Play them in a web player that logs every control.
9. Turn skips into a heatmap and fatigue model, then into nightly plain-language insights from a local LLM through Ollama.

| Area | Where | Key commands |
|---|---|---|
| Core interfaces and adapters (SQLite catalog/queue, Parquet events, hnswlib, fs blobs, Ollama) | `interfaces.py`, `adapters/` | `info`, `ingest` |
| GPU lane: Demucs, CLAP, taste MLP, MusicGen (stretch) | `gpu/` | `separate`, `embed`, `taste`, `musicgen` |
| CPU lane: analysis, assemble, render, tuner | `cpu/` (gpt-sol) | `analyze`, `assemble`, `render`, `cpu` |
| NPU/iGPU lane (OpenVINO) | `npu/` (gpt-sol) | `npu` |
| Synthetic corpus, synth lab | `corpus/`, `synth/` | `corpus`, `synth` |
| Planner (recipes, bans, lineage, patches) | `planner/`, `adapters/planner_catalog.py`, `cpu/patch_render.py` | via `product.py` |
| Events, heatmap, fatigue | `analytics/`, `fatigue/` | n/a |
| Insight agents (analyst, skeptic, narrator) and nightly job | `insights/`, `adapters/insight_job.py` | `insights nightly` |
| Player: static UI in `web/`, real FastAPI backend | `server/app.py`, `web/` | `serve [--demo]` |
| Product glue (lanes to planner, origin isolation) | `product.py` | n/a |
| Whole-loop smoke test | `demo.py` | `demo` (about 3 min) / `demo --fast` |
| Telemetry and benchmarks | `telemetry/`, `bench/` | `telemetry`, `bench stress` |

The default runtime mode is the thermally capped `stable` preset (decision 0030); `--unleashed` is opt-in. The LLM is
`qwen3:4b` through Ollama, the only model pulled on the machine.

## 3. Data on this machine (`data/`, gitignored)

| What | Count | Note |
|---|---|---|
| Tracks | 500 | **All synthetic** (seeded ground-truth corpus, about 30 audio hours). Audio stays in place at `source_path`; no blob copies. |
| Stems | 2,000 | Demucs output |
| CLAP embeddings | 2,000 stem + 86,816 window, twice | The v1 set has NaNs from an fp16 bug (kept for diagnosis only); the `...-logmel-f32-v2` set is current and finite |
| Analysis results | 502 JSON files in `data/analysis/` | **0 rows in the catalog `analysis` table.** `product.persist_analysis` has not been run on `data/`, so the planner sees 0 plannable stems in the main catalog. |
| Recipes / renders | 0 / 0 | The demo's recipes and renders live in `reports/demo/work/data`, not `data/` |
| Playback events / ratings | 0 / 0 | Nobody has listened through the player yet, so the nightly job has nothing to analyse (0 candidates, by design) |
| Real (user) music | none | No real track has ever gone through the pipeline |

## 4. Verified results

**Acceptance against spec section 10** (`docs/ACCEPTANCE.md`): 4 pass, 1 partial, 0 fail.

| Criterion | Result | Evidence |
|---|---|---|
| 200+ tracks, resumable after a forced kill | Pass | 500-track synthetic corpus; the demo killed separation and resumed |
| GPU and CPU mostly above 90 %, sustained | **Partial** | The two cannot be saturated together on this laptop (shared cooling) |
| Same recipe and seed give an identical render | Pass | Patched render byte-identical to a full render |
| The player logs every control; the heatmap is correct | Pass | Browser tests and a scripted session |
| A ban re-renders only the affected sections | Pass | Section-hash cache hits |

**Peaks** (`docs/PEAK_REPORT.md`, T-018). This is the most the laptop sustains without powering off; uncapped runs caused 2 unexpected shutdowns.

| Engine | Alone | All lanes on, sustained |
|---|---|---|
| RTX 4060, Demucs (light) | 66.6 audio-s/s | 58.4 (15 min), 59.7 (60 min) |
| CPU render lane | 12.6 rendered audio-s/s at 8 workers (13.7 at 16 uncapped) | 2.9 |
| NPU taste scorer | 50,700 inferences/s | 46,100 |

The limit is heat: the CPU falls from about 4 GHz to about 1.1 GHz when the GPU is busy. More throughput needs better
cooling, not software.

## 5. Known gaps, ranked by how much they block the product

From `docs/KNOWN_LIMITATIONS.md` plus what this check found. Effort: S, M or L.

1. **No real music has ever been processed** (S, user picks a folder). Demucs, the analysis and the planner have only seen synthetic tones; real vocals and real taste are untested. User audio must stay read-only (`tests/test_real_use_path.py` proves it).
2. **The main catalog is not planner-ready** (S). Analysis is not persisted into `data/catalog.sqlite`, so the planner, renders and generated tracks exist only inside the demo's own directory. A "run the product loop on `data/`" command does not exist; `product.py` has the pieces.
3. **The player has never produced a real listening event** (S, needs a person). The nightly insight job is scheduled and working but idle.
4. **Real ratings do not retrain the taste model** (M). The taste MLP is trained on synthetic ratings; the player's ratings only reach `rating_events`.
5. **Per-stem effects are not rendered** (M). Planner effects such as `reverb_mix` are listed as `unapplied_effects`, so tracks sound drier than intended.
6. **The local LLM is weak** (S to M). `qwen3:4b` garbles window ids in about half its analyst and skeptic replies; the pipeline rejects those safely.
   - **Cheap fix:** echo a short index instead of the full id.
   - **Bigger model:** an 8B model (about 5 GB) cannot share the GPU with Demucs, so it would need swap-aware scheduling at night.
7. **Thermal guard outside the bench only logs** (M). Separation and embed workers don't reduce load at 93 °C. The 93 °C cutoff and the final stable configuration never had their own 60-minute sustain.
8. **Embedding registration is not one transaction** (S). A narrow resume window remains in the embedder.
9. **The planner's 5 % per-song cap needs a library of about 100+ songs** (none for real libraries; small ones need a lower recipe count).
10. **POC 2 adapter leaks** (M to L). Stems are local files rather than `BlobStore` objects, among 4 leaks found; commercial profile adapters are not built.
11. **Stale doc:** `KNOWN_LIMITATIONS.md` item 3 still says the nightly job is unscheduled; it is now scheduled.

## 6. Decisions and actions only the user can take (`docs/NEEDS_USER.md`)

- **Choose a real-music folder** to ingest (gap 1).
- **Legal path** for anything commercial (`docs/legal-paths.md`); this needs a qualified reviewer.
- **Licensing:**
  - **GPL:** Pedalboard is GPL-3.0 and Rubber Band is GPL or paid; this matters for any distributed or client-side build.
  - **MusicGen weights:** non-commercial only.
  - **LLM licenses:** some come with conditions (`docs/licenses.md`).
- **Cooling:** fan profile, original charger, vents. This is the only lever for combined throughput.
- **Optional:**
  - Pull a better LLM (`qwen3:8b`, Apache-2.0).
  - Run one 60-minute sustain under the stable preset.
  - `playwright install chromium`.
  - Delete the merged branches (the 4 commands are in item 9 of `docs/NEEDS_USER.md`).

## 7. Candidate next goals (for planning; none started)

| Goal | What it unlocks | Size | Needs from the user |
|---|---|---|---|
| A. Real-library run: ingest a small real folder, then separate, analyze (persisted), embed, plan, render, and listen in the player | First evidence the product works on music; real events for insights and taste | M (S of code: a `remixer run`/`plan` command over `data/` using `product.py`) | A folder path; some listening time |
| B. Close the loop: player ratings retrain the taste model nightly next to the insight job | Taste that learns from the user, the core product promise | M | Listening data (follows A) |
| C. Render quality: per-stem effects in the renderer, with effects in the cache key | Tracks sound as planned; patch equals full render with effects | M | none |
| D. Insight quality: short-index echo, plus swap-aware 8B model scheduling at night | Useful insight sentences instead of fallbacks | S to M | Approve a model download |
| E. Robustness: the guard reduces worker load at 93 °C, the embedder registers atomically, a 60-minute stable sustain | Safe unattended long runs | M | Approve the sustain run (shutdown risk) |
| F. POC 2 groundwork: fix the 4 adapter leaks (stems into `BlobStore`) and a commercial-profile adapter stub under the contract suite | Path to a hosted product | L | Legal path first |
| G. Housekeeping: merge `dev` into `main`, refresh `KNOWN_LIMITATIONS.md`, delete merged branches | Clean baseline | S | Branch deletion is the user's |

A, then B, is the shortest path from "works on synthetic data" to "useful to its owner".

## 8. Where to look

`AGENTS.md` (rules, lanes, git), `docs/ACCEPTANCE.md`, `docs/KNOWN_LIMITATIONS.md`, `docs/NEEDS_USER.md`,
`docs/PEAK_REPORT.md`, `docs/NIGHTLY.md`, `docs/decisions/` (0001-0031; 0030 stable preset, 0031 wrap-up),
`docs/specs/stemdna-poc1-local-max.md`, `docs/commercial.md`, `src/remixer/product.py`, `src/remixer/demo.py`.

**Working rules any next agent must keep:**
- **Git:** commit only its own paths (never `git add -A`), add a changelog entry via `scripts/agentctl.py`, and never stash, reset or force-push.
- **User data:** user music is read-only, and synthetic and real data never mix (`product.py` raises `OriginMixError`).
- **Heavy runs:** no stress or sustain benchmark without the user's say-so.
- **Permissions:** the permission system refuses persistent system changes (scheduled tasks, branch deletion), so plan for the user to run those.
