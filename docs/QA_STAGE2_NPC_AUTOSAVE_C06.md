# Stage 2 NPC-only automatic positive save boundary QA (C06)

**Exact parser and actual positive/unsealed correctness PASS (107/107); predeclared zero NOT_RUN; synchronous boundary latency requires review, not performance clearance.** Additive isolated QA child of exact corrected Stage 2 `8bb12851a476c58001dc1af6b38b28791d55048d` / tree `01bbcb886e79b886d353ff79f383739e56275972`, no production/core/UI code changes. New runner `tests/stage2_npc_automatic_save_qa.gd` exact source `02be340e6da16451987757aebb4c3f14c1777054`, blob `565d298b8e27d434c2ee90f77133196ba55cbde0` (additive replay of initial QA-only c27aff on corrected parent; prior branch retained, no force). No stage1/main/release merge. Actual baseline ordinary tactical mechanics proven separately, this test specifically verifies new Stage 2 positive NPC-only same-completion persistence instead of masking it with explicit fixture saves.

## Authorization and setup

Only after a distinct exact resource-owner gate, use a **fresh isolated** absolute XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_CACHE_HOME, one headless engine/worker, controlled startup minimum and live memory guard, bounded wall timeout. No external/user live saves, raw natural-world archives or private real player state. The runner requires `C06_STAGE2_SAVE_QA_CLEARANCE=confirmed` and `C06_STAGE2_SAVE_QA_XDG` equal actual absolute fresh XDG_DATA_HOME, and fresh empty Game/unique synthetic save path. These flags are prerequisite checks, not authorization.

Actual script choice: run one explicitly predeclared `-- case=positive` or `-- case=zero` per authorized slot. Require exactly one explicit case flag; duplicate or absent flags are blocked. Do not retry until a convenient result or change seed/profiles to force XP. Exit 1 on missing actual prerequisite, blocked setup, or failure; no claimed PASS from source inspection.

## Fixed actual positive and ordinary no-write control

The positive case retains exact deterministic synthetic readiness/roster/world seed sequence of `8b44223f4de46ca3c610a232c1ea87ebe432eb16` actual durable fixture (current exact Stage 2 core full107 rerun). Existing genuine NPC-only autonomous stronger raid (five real fighters, actual willing NPC leader/command appointment/accepted prepared consent) produced independently observed +1 in 8b. Positive control must actually qualify again under final exact source; no forced points. Existing player-led NPC battle is setup only, not NPC-only extra-save evidence.

At the actual computed timed reservation, explicitly save/reload the timed job, then measure **only** the next exact canonical completion. Require:
- one real pending timed NPC-only job (player absent, NPC leader, no tournament/manual/legacy), no other active jobs, read-only passive market boundary lookup (actual canonical snapshot digest unchanged) and no unrelated passive market expiry/claim due at or before completion, no wall autosave worker/queue, process disabled, no pending save or clock/offline error, same held synthetic save lease;
- actual on-disk timed job exact byte/canonical data and committed generation, before file size/SHA and generation counters;
- actual `Game.activity_process_due_until(job.end_ms)`, no clock jump outside defined boundary, observe wall time and actual generation/committed delta, file bytes before/after, hash changed/unchanged, no player battle/completion signals;
- for genuine positive NPC award, exactly +1 sync attempt and committed generation, final hash changed, job absent and exact actual on-disk six-field scheduler receipt, actor portfolio receipt/digest/issuer/points and guild summary/receipt match the actual live state **before any explicit save**; load directly from automatic durable commit, verify exact portfolio/summary/no replay;
- then real unsealed ordinary NPC-only raid from same actual ordered roster and catalogue raid after actual +200 canonical minutes and observed raid cooldown expired, no redundant cooldown edit (its own real new canonical seed), no delegation although current role exists: real raw Combat result none of the tactical metadata; same measured canonical completion, zero extra save generation/hash change, exact five-field ring receipt, no guild tactical summary/award or participant XP change, role unchanged. Only after no-write proof may an explicit QA save/reload occur.

The extra control compares actual IO at each fixed canonical completion boundary, not a claim that different legitimate battles have identical duration or that Stage 1 and Stage 2 natural 1000-NPC world streams remain identical. Output NPC_SAVE_BOUNDARY structured measurements (actual ms, saved file bytes, hash change, gens/commits, canonical job/start/end/duration, passive boundary and signals). Broad fixed-horizon IO/wall/count and ordinary same-input/seed/raw result parity remain separate coordinated gates.

## Predeclared historical zero candidate

The separate zero case uses the exact three-fighter actual NPC-led raid0 configuration from historical observed `8bb0ee32f4de4b03629693b7a8e1f0d8dc03a1d3` (which had actual zero XP, not positive evidence). With current source actual qualification may legitimately differ; if positive it is a real positive but the zero-control prerequisite is unavailable, resulting incomplete/failed control. Observe the legitimate outcome and stop further controls; no seed hunt or fake award. Genuine zero command must retain exact actual canonical six-field ring, eight-field tactic summary with actual diagnostic/count/reason/ended_by and no positive award, and have **no extra** forced completion generation/hash write; explicit later save/reload is outside measurement.

05 owns the separate two-positive pending-writer fault/async generation gate (actual second NPC positive not presumed). This runner does not duplicate that fault.

Separate resource-owner-approved exact source parser check on Godot 4.8 official: `--headless --check-only --script res://tests/stage2_npc_automatic_save_qa.gd`, exit 0. No scene/world/fixture execution or actual IO measurement. Raw 71-byte output `docs/qa/stage2-c06-autosave-02be340-parser.log`, SHA256 b869eb13ba027841af39c37bee0267042beb30fec6fe9e0bd5b86a48383cb573, exact Git blob2519d965f728cefead7132a546cfd520684e0e6e. Actual positive/unsealed ran below; zero remains separately NOT_RUN.

## Actual positive plus unsealed run: correctness PASS, IO latency review

Exact source `02be340e6da16451987757aebb4c3f14c1777054`, tree `0fa8c69479aa1898533409a8c00e51c1042a54dc`, script SHA256 `be896d26699f60f02273d16a79a5c15bc2331a413872104476b5e902ad9862a8`. Godot official 4.8 binary SHA256 `282e94c68452b889e85f8ce42bc08ddc3bab8fce0633c567ddd4856c02e1942a`; fresh synthetic XDG, existing cache only, no user save. Actual command `godot --headless --path <isolated-project> --script res://tests/stage2_npc_automatic_save_qa.gd -- case=positive`. Guard startup available 9,464,700 KiB, minimum 8,952,088 KiB, wall 28.085 s, exit 0; fixture 107 checks / 0 failures, 0 engine/script errors. No retries.

| Actual measured canonical boundary | Positive NPC-only sealed | Genuine unsealed NPC-only |
|--|--:|--:|
| Award XP | 1 | 0 |
| Canonical job | activity_job:12 | activity_job:13 |
| Start → end (game ms) | 12015810 → 12027922 | 24027922 → 24040043 |
| Canonical duration (ms) | 12112 | 12121 |
| Next unrelated passive boundary (ms) | 12300000 | 24300000 |
| Save attempt generation | 15 → 16 | 18 → 18 |
| Durable commit generation | 15 → 16 | 18 → 18 |
| Compressed save before → after bytes | 5009278 → 4996299 | 5016398 → 5016398 |
| Disk hash changed | true | false |
| Player completion/battle signal counts | [0,0] | [0,0] |
| Actual end-to-end boundary wall | 629.744 ms | 27.489 ms |

Actual timed positive result had 27 executed decision events and one qualified XP; full on-disk six-field scheduler receipt/eight-field tactic summary with actor and guild award confirmed before any explicit save, then **direct load**. Genuine ordinary control retained exact five canonical keys, no tactical summary/award or participant XP, unchanged appointment, no write before explicit later QA checkpoint. Setup's player-led delegated NPC award +9 is not the NPC-only extra-save evidence. Raw log exact `docs/qa/stage2-c06-autosave-02be340-positive-pass.log` (17109 bytes, SHA256 `0518da9238246ab97862fc90f57e2d42aad4d2fdf86e3aef44d4f5c0b0588628`, blob `f539e367136c983b2a7d7d1331cda57e99ff15a9`, proof commit `2af61eb61f03295905bed08efc667157b09b9459`, exact byte readback).

**Performance review required:** 629.744 ms synchronous same-completion main-thread boundary exceeds the agreed >250 ms review trigger. The 4,996,299-byte compressed full-file payload is not measured operating-system I/O; boundary includes actual settlement/compression/hash/atomic writer work. The separate legitimate unsealed battle is not identical workload and the observed difference is not isolated writer cost. No broad same-source or cross-source IO performance equality claimed; save-disabled fixed horizon parity is not IO proof. Do not clear performance/release gate without reviewed coordination or acceptable batching/coalescing design, actual failure/retry durability and measured positive frequency. Predeclared zero remains NOT_RUN, no seed hunt.
