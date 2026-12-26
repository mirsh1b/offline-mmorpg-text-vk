# Independent combat worker audit

## Scope and reproducibility

This audit tests the actual scheduler owner's pure `scripts/activity_combat_worker.gd` adapter, not an alternative implementation of the scheduler. No production combat, economy, world, player save or scheduler file is changed by the audit. It depends on the adapter having been integrated before the harness is run.

- Godot **4.8.stable.official.6b1d9928d** (Linux headless).
- Integrated combat source checkpoint `78ea26cc847fcf9badeabed9fc7e11c1fe5addac` (includes tactical decision commit `069dee2dca3a934cbd989d280002568b4d1c0e92`).
- Independently copied scheduler adapter file SHA-256 `931d7988711a4a8809f9bdcbecb32b308e17029b39ab0366f27089e5f4648221`. No adapter copy belongs to this QA commit.
- Cloud machine reported **9 logical processors**; audit processes used six-core CPU affinity (`taskset -c 0-5`) and nice priority +10 to leave other work responsive. The 12-task run is deliberately oversubscribed on that **six-core affinity**, not a benchmark of a Ryzen 5600 or any actual user computer. No production CPU cap is proposed.
- One actual, seeded, disposable 1,000-NPC world advanced 30 real simulated minutes. Highest actor level 4, 87 actual virtual spenders and 87 actors with non-default actual appearance. No synthetic results, currency, levels or items granted for benchmarking. Normal/elite/heroic enemies and the raid boss are built by Combat's actual main-thread APIs.
- 36 independent frozen jobs: 12 × 1v1, 6 × 2v2, 6 × 5v5, 9 × 30v30, 3 × 5v1 raid. Detailed and compact are both represented; 3 jobs return genuine pending manual sessions. Three batches of 12 are retained one at a time; each full result is hashed, then released. Input fixture compressed size about **1.4 MiB**.
- 14 representative full-actor versus projected-actor calls, including both detailed/compact and all team sizes, yielded identical entire session/result/RNG byte digests. Source dictionaries were untouched. Projected raw request bytes **5,548,252** versus **13,157,780** full (57.8% reduction). Node and duplicate actor-ID inputs rejected before dispatch. Fixture generation **767/767** checks.

Run from the integrated repository with a fresh dedicated test directory (never use a live user-data directory):

```bash
mkdir -p /tmp/rubezh-worker-audit
XDG_DATA_HOME=/tmp/rubezh-worker-audit/build godot --headless --path . \
  --script res://tests/activity_combat_worker_audit.gd -- \
  build /tmp/rubezh-worker-audit/frozen.bin
for mode in 1 4 6 12; do
  XDG_DATA_HOME=/tmp/rubezh-worker-audit/w$mode godot --headless --path . \
    --script res://tests/activity_combat_worker_audit.gd -- \
    bench /tmp/rubezh-worker-audit/frozen.bin "$mode"
done
XDG_DATA_HOME=/tmp/rubezh-worker-audit/verify godot --headless --path . \
  --script res://tests/activity_combat_worker_audit.gd -- \
  verify /tmp/rubezh-worker-audit/frozen.bin
```

The `build` command refuses to overwrite an existing fixture. Each worker mode is a new process and writes a small proof JSON containing every ordered per-job SHA-256, canonical duration summary and timings. The verify command compares them with the serial proof. In a shared development environment use low priority/appropriate temporary affinity; on the actual user's machine benchmark with its actual affinity. For process RSS on Linux, an external launcher can measure `resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss` (KiB). Godot's FileAccess could not read `/proc/self/status` here, so its internal RSS field is 0/unavailable, not zero consumption.

## Exact results

Same frozen input digest in all eight independent processes (two repetitions per mode):

`8dde169b045d52076d9694db916fbf1fd84099c5287b7cd7f2787fe13e519716`

Same ordered full output digest in all eight processes, including frozen session, actual result, replay, reports, RNG state and canonical logical duration:

`590c54f9a6b32cb242fffef047ed24ddcf08cc272c136e7e4e8723bee436084e`

33 actual completed results + 3 genuine pending manual sessions; canonical completed duration sum **182.750817213288 initiative units**. Every mode **155/155** checks; no serial fallback; requested and reported group task counts matched. Inputs and mutable dungeon metadata cache remained byte-identical. Group task count is not evidence that that many CPU cores ran simultaneously.

| Requested tasks | Adapter compute ms, pass 1 | Adapter compute ms, pass 2 | Speedup, pass 1 / 2 | Process RSS high-water, pass 2 |
|---:|---:|---:|---:|---:|
| 1 (serial) | 3431.487 | 3460.599 | 1.00× / 1.00× | 191.1 MiB |
| 4 | 2402.300 | 2441.689 | 1.43× / 1.42× | 197.0 MiB |
| 6 | 2334.595 | 2434.307 | 1.47× / 1.42× | 195.2 MiB |
| 12 | 2650.546 | 2533.578 | 1.29× / 1.37× | 191.5 MiB |

Compute includes the real adapter's main input validation/copying, dispatch, combat, output validation and collection. Independent full per-job SHA verification adds ~1.8–2.0 seconds of serial audit work, not simulated elapsed time or normal combat cost. RSS is whole Godot child high-water measured externally, not an incremental per-thread cost. These are short, mixed early-world snapshots, not a high-level world soak or an end-to-end scheduler throughput promise.

## Thread-safety boundary and recommendations

- `Combat.begin_battle`, `fight`, `team_fight`, `raid_fight` with **already resolved immutable actors/enemy/boss**, `battle_auto`, `battle_result`, and the read-only stats/summary functions operate on newly allocated session dictionaries and their caller-supplied local RNG. No Node/SceneTree, ResourceLoader, global OS RNG, player state mutation, reward settlement or resource cache is called on those paths. The tactic `hash`/SHA on primitive turn/identity data is deterministic in actual cross-process tests. Detailed recording adds no RNG rolls. Worker cannot perform manual input on the live game.
- `Combat._endgame_cache` is a mutable static dictionary, populated by `_catalog()` for elite and heroic metadata. **Do not call dungeon catalog, `stage_info`, `enemy`, `party_encounter` or any builder possibly reaching `_catalog` from workers.** Build every encounter and actor snapshot on the main thread. The audit checks the cache is unchanged throughout all worker executions. Do not rely on prewarming as a substitute for this contract.
- `Economy.set_bonuses`, gear score/tier and `cosmetic_visuals`, and `WeaponUpgradeVisual.level`, read only actor fields and static constants, allocating local result dictionaries. Keep complete equipped item dictionaries, actual cosmetic receipts/claims, progress, donation proof and raid wins in projection. Do not substitute cached unlock flags or summaries for authoritative data. Inventory, relations, chat and full battle history are not consumed by these pure paths. Worker `plain()` rejects Objects and non-finite numeric inputs.
- Adapter deep-copies inputs before submission; job outputs are preallocated, assigned once under mutex, and collected in original ordinal order after group completion. Keep all mutable Game/World/Party/Guild/Economy settlement, reservations, save operations, action scheduling and seed allocation on main, and never read/write a pending worker's session concurrently. Release/drain jobs before clearing world state. Snapshot validation and logical-time/lock/receipt semantics require end-to-end scheduler tests beyond this pure audit.
- Production Auto should use the machine's visible logical processor count, with adaptive bounded ready-job batches/work stealing and a responsive main thread. More threads are useful only when enough independent work exists; small batches, serial validation, memory, and oversubscription limit speedup. Avoid forcing 100% CPU, unbounded detailed replay retention, or treating the constrained cloud speedup as hard-coded worker-count policy. Benchmark actual Ryzen 5600/Windows separately before claiming its throughput.
