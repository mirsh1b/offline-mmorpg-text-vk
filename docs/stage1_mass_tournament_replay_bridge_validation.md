# Stage 1 mass tournament → durable own report → c4e5 replay bridge

Production source exact `9fc1a03899e1daf3b05323007933d0d0382c1c7f`, the verified source union of published beta.2 `c4e5c419912a9110f81e66c075fc0541dfa2ec5c` and independently tested season/raid `e6423a89a05cd85f887a4ac7220f88f5afe947bf`.

QA-only exact `bd8f40cfbda5a2b1facf6ab16991ab6dd4d7859c`: one new test `tests/stage1_mass_tournament_replay_bridge_qa.gd`; no production source change. This is a separate future QA branch, not main or release.

Independent full-tree audit at the production SHA checked all 795 tree paths/modes/blobs against base and both parents: 769 unchanged base, 10 beta-only, 15 season-only, zero unexpected; the sole overlap `scripts/ui.gd` is exactly one season-signature line added to the beta.2 UI. No changed Scheduler, GameClock, Combat, GroupTiming or release channels.

## Actual bounded run

Parser-only exact test script exited 0. One native X11 Godot 4.8 software GL llvmpipe 1920×1080 process, one worker, separate synthetic XDG profile, pre-imported unchanged assets, no fresh import. Input was actual Godot Control pointer dispatch, not direct signal emission. The genuine isolated pre-tournament recovered beta.2 fixture was generated earlier under exact `2818d86f30c80dff24ff360db5aeb5658d89504f`; SHA-256 `ecb85b324c724a931f4f06ad29235f3630262e8d9a2aed961cbb04f5a1538b2b`, checked before and after the test. The reader created its own isolated copy. No user save or simulated natural progression claim.

Actual final output:
```
STAGE1 MASS TOURNAMENT REPLAY BRIDGE checks=270 failures=0 pointer_clicks=9 battle_signals=1 durable_completions=1
NATIVE_EXIT=0 MEMORY_GUARD=0
```

Actual checked transition:

- Real load of unchanged old 7-day state, original day-7 boundary and separate 30-day epoch, carried gear and career state.
- Actual player guild founding through existing Scheduler with stored old funds; QA-only current level/online/energy/seed-readiness on actual persistent IDs, explicit current consent. Actual pointer mass registration and RSVP, independent rival manager and individual NPC decisions; real own-left full sixty roster.
- Failed start-save rollback restores exact canonical actor/energy, guild, scheduler and bracket state. One subsequent durable ordinary-auto reservation, 25 energy per actual actor, no fabricated winner before actual due.
- Actual detailed Combat result and canonical digest. Deliberate failed completion save leaves last durable disk checkpoint pending, no confirmed new report, no new battle signal, no early victory or champion in the last-confirmed UI. Retrying the write commits the exact same settled world once, no second energy or reward.
- One actual five-key Scheduler receipt, same exact tournament proof and champion, one confirmed own report with the actual raw source digest and active player identity, one durable battle signal and completion.
- Actual c4e5 mass replay with sixty canonical actor IDs, actual current guild nameplate metadata, two true compact/detailed toggle clicks, real observed positive DPS and canonical elapsed time in a nonterminal replay prefix. Real pointer skip, exact receipt archive selection, return to completed result without another replay, true champion and canonical receipt on the tournament screen.
- Exact state and own report preserved on reload; repeated same canonical boundary cannot debit/award or emit again. Original genuine fixture bytes unchanged.

Two unwritable-save warnings intentionally exercised reservation and completion rollback/confirmation; software-renderer V-Sync unsupported warning expected. No script errors, no memory guard.

Pristine actual synthetic QA PNGs have exact physical dimensions 1920×1080. SHA-256 hashes, not screenshots generated separately:

| Capture | SHA-256 |
| --- | --- |
| Running, no confirmed champion | `2896b7fdc5e912cd015507b988f8b70e09712a58b506c3d883755ba0afbeed27` |
| Actual 60-actor replay prefix | `64c34e41e4bc9ab76d68bfcf4710c914fb1ba2da82e677cd30e87b7100836fa9` |
| Confirmed tournament receipt following replay | `66a31abe1b4a6144958e78ca631dd8696f9a59ee39c7635bdde5c7add9d9171b` |

Raw Godot log SHA-256 `b1cbad1f756aaf1accf2bb0f42cb3792d6951f849a2e7b2453781b28d27750d2`. This extra bridge proves the precise Stage 1 production tree through the added QA fixture. It does not establish a combined future commander, provenance, or weekly planner integration. No production edits or release.
