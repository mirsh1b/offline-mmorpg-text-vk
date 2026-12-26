# QA A5: guarded natural-world continuation plan (V2)

**Not executed, and no new gate has passed.** Recovered beta.2 baseline `2818d86f30c80dff24ff360db5aeb5658d89504f`, which is not asserted source-identical to the previous synthetic V1 run. The old 72h evidence and original synthetic file are privately retained and hash checked; neither the original save, raw logs, actor dataset, report, Library identifiers nor player details are committed here. No actual user save is permitted.

## Run guard

Only after the independent full-gate owner explicitly says resources are clear; exactly one engine, one combat worker, `nice 10`. Use a separate clean checkout of this QA branch. Read the actual private handoff and pass the explicitly verified synthetic checkpoint, never a player's local save. Example (replace actual absolute paths; use a never-existing run dir outside checkout):

```sh
A5_RESOURCE_CLEARANCE=confirmed ./tests/run_qa_a5_natural_continuation.sh \
  /absolute/private/synthetic-v1.save /absolute/private/new-a5-v2-run 1440 /path/to/godot
```

Optional explicit 2880 instead of 1440 is the hard upper bound; don't run both and don't retry the same baseline to select favorable results. Wrapper rejects wrong bytes, changed runtime from the beta.2 baseline, uncommitted tracked edits, a reused run dir, and missing explicit clearance. It copies exact verified bytes to a new isolated XDG slot, preserves the original, records source, actual process exit, wall/RSS, console, checkpoints and hashes. The script uses `Game.load_game(false)` with no offline time/reward addition; requires actual time 4320 and calendar 5400 unchanged. If migration/load fails, stop and retain evidence, do not edit the save to enable it. No new seed and no resetting game data. Record source compatibility explicitly; the original V1 runtime differs from this recovered source, so no same-build numerical regression claim.

## Lawful public-action policy

- Usual 2h morning session (08–10) can be replaced, not expanded, by one awake interval overlapping an actually published, approved 5v5 attendance window. Evening 18–23 and ordinary sleep 23–07 remain. Max 84 ordinary 5-minute decision opportunities per calendar day, including 24 morning opportunities already used by V1 on the boundary day. Need for genuine rest takes priority; no forced wake or online schedule edits. A failed action is logged and may fall back within the same slot; never accept more than one normal action in that slot.
- Active 5v5 attempts prioritized during real approved window, actual `Game.team_arena_state` / `team_arena_match`, actual roster and rival readiness; no forced consent, no hidden NPC availability or results, no asynchronous attacks misclassified as active 5v5. Existing active 2v2/social party retained. If the required window is unavailable, state that fact, not PASS.
- Guild: real offers/applications, match public UI minimum level and `min(capacity,recruit_target)` with target minimum3, no already pending applications or endless repeat denials. Ordinary member may reserve eligible actual activities or contribute earned gold. No automatic membership/role changes by test.
- Party: existing NPC-led member can start only the publicly assigned exact dungeon/stage/difficulty; actual ready group selected and validated by production. A leader may use real LFG and invitations; no fabricated consent or scheduling. The old policy incorrectly skipped nonleader's assigned run.
- Existing real 2v2 companion first for varied ordinary available chat suggestions; party/guild contacts next. No manipulating trust, days, friendship labels, readiness, class, gear or resources. Assess actual reciprocal `Друг` labels and mutual threshold separately from single-direction values.
- Solo: first visible suggested top-five opponent not encountered in the last 60m (public own arena history), otherwise skip/fallback. No hidden win probabilities and no rank maximization target. Earned packs, daily rewards, upgrade/quick equip and actual dungeon/tower activity use production APIs only.

## Evidence and gate semantics

`qa-a5-continuation.log.jsonl` actual attempts, completion receipts, canonical elapsed/timing, readiness reasons and published windows, passive wallet observations, hour and six-hour checkpoints, daily decision slot accounting, independent final result. `qa-a5-continuation.actors.jsonl` original 1000 NPC identities and raw actor data with engine-recorded `playtime_min` at base and checkpoints; player session is separately tracked by planned blocks/slots/actual actions rather than treating NPC `playtime_min` or awake time as active human gameplay. Do not equate complete calendar time with time spent actively clicking.

Old career history is bounded. Initialize deduplication from actual old recent history and compare only new receipts to the absolute career-total delta; never reclassify old receipts. Each real completion durable, original hash unchanged each 6h, player F2P zero budget/donation/VIP throughout, identical 1000 NPC IDs/classes. Isolated passive intervals with no active pending measured separately; if another transaction coincides, classify ambiguous, not an asset bug without proof. Final `complete` means the requested chronological time and structural integrity checks completed; it **does not** mean all natural coverage reached. A separate `gates` object distinguishes new 5v5 active, joined guild, real party dungeon, reciprocal full friendship, and actual new 2v2. Report any absent goal honestly, no reseed to obtain it. Keep raw actor stats, rank, gear, loot, projections and relationships internal to QA: no spoilers in player-facing summaries.

Before execution: bash syntax and source inspection only. Compile, simulation and replay not claimed. If any test fails or resource cap is approached, stop preserving partial artifacts and notify the coordinator rather than starting another run.
