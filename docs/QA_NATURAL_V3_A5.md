# Independent fixed V3 observation (not a release gate)

**Source-only plan; no V3 result until the actual engine and verified archive exist.**

V1 is the protected synthetic 72-hour world. V2 ran its separately declared fixed +1440 canonical minutes through four immutable six-hour checkpoints, ending at world minute 5760 (calendar 6840). The V2 final archive/Controller/Game SHA are pinned in the V3 wrapper. The recovered game engine and all V2 QA source are unchanged from audited V2 commit `3a45222d235e6db7f28553b8538953a2685af49e` and recovered beta.2 baseline `2818d86f30c80dff24ff360db5aeb5658d89504f`.

V3 is now separately bounded at **+360 minutes from t5760 to t6120**, one run/one worker. The previously published 5v5 window overlapped the ordinary evening session, but current availability is unknown until the fresh public view after exact non-offline load. A zero active5 count is an honest possible result; no forced login, roster edits, schedule changes, resource injection, future-result lookahead, altered RNG, or repeated run selection. Use the same inherited V2 `decide()`, cadence, normal player actions and controller counters; no new policy priority. First log the live public window/readiness, then let the existing decision policy operate. Only an actual durable synchronous active5 completion with exactly ten real participants plus the exact new player career receipt can substantiate a result; forfeit is separately disclosed. Never count passive or asynchronous matches as active5.

The V2 controller writes before its final write/readback check, so the exact V2 final total 7703 and stored controller counter 7702 are both kept explicit. V3 new checks and new receipts are reported separately from the V2 totals. No prior final event or outcome is reclassified. Prior source / input / raw V2 checkpoint remain immutable and no live user save is accepted.

Start only after explicit release-priority resource clearance. Fresh Linux `MemAvailable` must be at least 5 GiB immediately before the sole process, monitored every two seconds and stopped if at or below 3 GiB; stopped attempts are archived as partial, never retried automatically. Runtime requires the actual final V2 Library archive ID and exact restored bytes, plus the protected V1 original and a fresh separate private directory. All raw logs, actor snapshots, Game/controller output, resource guard and final receipt are packaged with member SHA256; the caller must upload the private archive and re-materialize/check its SHA immediately. No private save/report or Library ID belongs in Git. There is no V4 authorization or continuation mechanism here.

```sh
# Substitute authorized private paths/receipt; no source-only invocation launches.
# Once the release gate owner has expressly cleared this one V3 run:
A5_V3_RESOURCE_CLEARANCE=confirmed ./tests/run_qa_a5_natural_v3.sh \
  /absolute/protected-v1.save /absolute/fresh-private-v3-dir /absolute/godot \
  /absolute/library-restored-v2-final.tar.gz \
  8ad731a5567a6d9f1aafb0d2e7315ea8da269ced9e29c51c0e9d8f4d94fccdd5 \
  <actual-prior-library-id>
```

The V3 helper `verify` checks the materialized archive and all raw members. This plan is not a claim about release candidate integration or user progress. Only report the actual gate status; no personal rank, loot, name, or world spoilers in public user messages.
