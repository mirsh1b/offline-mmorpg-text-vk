# Completed battle playback speed

Scope: completed, non-interactive playback only. The existing controls ×1, ×2,
×4 and Skip are retained, with ×8 and ×16 added to the same command row.
Both `BattleView` (solo) and `TeamBattleView` (small/mass) accept the new
speed; the local animation tweens obey it. The cosmetic rig keeps its existing
visual-motion moderation. No Game clock, job, world speed, RNG, settlement,
manual turn/timer, loot, event list or damage calculation changes.

## Reproduction

Run in an isolated Godot 4.8 project data directory (do not use a player's
existing save):

```sh
export XDG_DATA_HOME="$PWD/.godot/replay_qa_data"
godot --headless --editor --path . --import --quit
godot --headless --path . --script res://tests/replay_speed_qa.gd
```

The QA script uses an actual canonical dungeon reservation, computation and
durable due settlement. It clicks the actual GUI with mouse input in the three
requested window sizes, then replays the authoritative result. The 5v5 and
30v30 inputs are short, explicit starting-health QA fixtures using real actor
identities and the actual Combat engine, not invented events or results.
It instruments the real renderer methods without replacing their effects.

Passed **728/728** checks, **18 actual GUI clicks**, no signal fallback.
Godot 4.8 headless logical layout 1920×1080 at physical 1280×720, 1920×1080,
2560×1440. Each control remained in the visible viewport with no overlaps;
there is no native screenshot claim for the headless test.

Observed wall-clock playback durations in milliseconds (120 FPS upper bound,
normal live frame/tween timing, no fixed-delta or world-speed override):

| Actual report | Events | ×1 | ×4 | ×8 | ×16 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dungeon duel | 8 | 3204 | 819 | 417 | 220 |
| 5v5 | 9 | 3455 | 913 | 487 | 243 |
| 30v30 | 60 | 13581 | 3540 | 1946 | 1172 |

Wall-clock measurements include frame scheduling; dense mass VFX and finite
refresh cadence mean ratios need not be exactly nominal. Every naturally
played event/snapshot was consumed in order, and all final actor HP, status,
report metrics, and the winner matched the same authoritative result at every
rate. Skip snaps to that exact final result, emits completion once, and a
second skip cannot repeat completion. The one original durable battle receipt,
player, activity ledger, recorded result, RNG, farm state and paused canonical
clock remained unchanged after all speed changes, playback and skip operations.
