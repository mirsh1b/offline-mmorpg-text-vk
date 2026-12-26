# Archer combat and balance evidence

## Approved contract

`archer` / «Лучник» is a fragile physical-ranged specialist, not a reskinned Mage or a stat/VIP advantage. Default formation order is Warrior → Berserker → Assassin → Mage → Archer; actual positions still depend on team composition and declared formation. No shield, guard, stun, perk tree or new battle engine.

- Base HP 124, ATK 37, MATK 8, DEF 9, speed 112, crit .12, crit multiplier 1.78, dodge .065, lifesteal .018; growth `[17, 5.3, 1.3, 1.5, .75]` in the existing shared class curve. All four prior class stat tables remain unchanged.
- `basic` «Выстрел из лука»: 100% physical attack, living foremost and adjacent physical row. The distant row stays protected, except the one actual personally marked target described below.
- `primary` «Прицельный выстрел»: available on the second completed own attack, existing cooldown 3, 145% physical damage, legal target any living enemy. A landed arrow that actually damages the HP of a surviving enemy creates a personal mark for the next two completed own attacks. Only that marked enemy becomes additionally reachable with basic through protection. Next landed direct arrow by that same shooter at that target consumes the mark and adds 14 percentage points of crit chance. A miss, allied strike or unrelated target cannot consume it; shield-only primary damage cannot create it. Other protected rear targets stay illegal. No extra RNG rolls, no stacking/global debuff/extra turns.
- `utility` «Град стрел»: fifth attack, cooldown 5, 130% main hit plus 52% per up to two nearest distinct living targets in existing ordinary front/adjacent reach, selected **before** the main hit. Volley cannot inherit personal rear follow-through.
- Passive «Меткий глаз»: multiply actual effective dodge chance of the arrow's target by .80 (relative, not −20 percentage points). Shared mitigation, timing, crit, hit, healing, target rules and tactical decision engine apply to both actual NPC and human actions.
- Archer-only session/row/choice extras: `aim_active`, `aim_target_id`, `aim_target_name`, `aim_actions_left`; actual report counters `marks_applied`, `marks_consumed`, `volley_hits`, `volley_damage` (extra arrows). No extra fields on a previous-class fighter. Canonical logical duration unchanged. New World class selection samples five classes uniformly by the existing RNG; old actor dictionaries are not rewritten. Set target `archer` «Клятва следопыта», additive elite/heroic stage index 2 `set_families=[arcanum,berserker,archer]`; old `set_family=arcanum` preserved. Bow item/eligibility and Game/Party/UI registry integration belong to their corresponding modules.

## Real measured balance

Godot 4.8 headless. Combat work based on `76f4949f8b1ef920fd0cdb8eff10386a2c27239f`; independent combined validation with actual bow economy `66cffed0a2ef357bf222d9b9d93463c6ec5dcf8b`. Same actual generated lawful item tier, rarity and seed; equal decision-profile fixture on distinct combat IDs where specified; paired side reversal. Initial approved kit was weak: 233/1152 equal-tier PvP wins (20.2%). Bounded approved Archer-only adjustment then raised ATK 34→37, growth 4.9→5.3, aimed coefficient 130→145%, volley main 122→130%; the approved earlier aim + personal follow-through adds a genuine tactical option, not blanket rear bypass. No further buffs chased a 50% target.

Final same-tier 1v1 wins of 96 per matchup:

| Level | Warrior | Assassin | Mage | Berserker | Archer GS (opponents) |
|---:|---:|---:|---:|---:|---:|
| 1 | 27 | 32 | 61 | 18 | 199 (200) |
| 30 | 36 | 28 | 27 | 25 | 1544 (1551–1560) |
| 75 | 44 | 31 | 34 | 39 | 3363 (3377–3403) |

402/1152 overall (**34.9%**), with real counters, not a guaranteed equal win rate. Same Archer class/profile +22% actual GS (1774 vs 1453) won 79/96. Donation/VIP-only flip preserves exact stats, tactics, events and RNG. Bare trials (not a reason to tune geared balance) 429/1152 final.

Actual mixed 5v5 Archer compared with duplicate Assassin won 25/48 at lv30, 27/48 at lv75; compared with duplicate Berserker 27/48, 26/48. Mage AoE is a real hard counter: W+Archer vs W+Mage 11/48 lv30, 1/48 lv75; mixed 5v5 replacing the second Mage 10/48 and 16/48. Alternate predeclared Mage-counter compositions remained weak, no claim of a counter niche: Assassin+Archer 13/48 and 6/48; Berserker+Archer 15/48 and 10/48; two Archers 12/48 and 3/48; Warrior+Berserker+Archer 16/48 and 6/48. Actual deliberate manual focus pilot against the difficult Mage comp made 139 rear aims, 120 legal follow-through selections, 174 decisions different from auto, 12/96 different winners; manual 15/96 vs auto 17/96, not an automatic winning sequence. The user can outplay decisions, but cannot negate composition/gear counters.

A genuine sustained-physical niche is evident in fixed single-boss raids, using the same actual item tier/profile and balanced W/B/A/M + Archer compared with W/B/A/M + extra Mage:

- Raid 3, lvl30: both groups won 24/24 real trials. Archer dealt 45,633 actual HP damage vs replacement Mage 37,280 (+22.4%); 37 actual personal marks consumed.
- Raid 5, lvl75: both groups won 24/24. Archer damage 127,659 vs replacement Mage 102,615 (+24.4%); 46 marks consumed.

Actual accelerated full F2P Combat/Economy progression from the class's native starting gear with real reward/equip/purchase operations: seeds 54891,64921,77291 cleared all 60 normal/elite/heroic stages and level100 in 312/278/276 bouts; losses 44/19/19; no donated money, budget or VIP. This proves solo rules are viable, not a time-to-level claim for the scheduled game. Initial weaker kit also cleared in 346 bouts/86 losses. Game-level Archer creation, actual 1000-NPC five-class distribution and genuine old four-class save fixture should be verified on the combined Game/World/Economy integration, not the isolated Combat branch with prior Game registry.

## QA commands and limits

In the combined Game + Economy checkout after integration, use a fresh isolated XDG data directory:

```bash
godot --headless --path . --script res://tests/combat_archer.gd -- gear mass
# Requires actual Worker adapter from scheduler owner:
godot --headless --path . --script res://tests/combat_archer.gd -- workers
# Requires actual Game.CLASSES and Economy bow integration:
godot --headless --path . --script res://tests/combat_archer.gd -- world-only
# Real rule-based accelerated solo test, no fake progression:
godot --headless --path . --script res://tests/combat_endgame_progression.gd -- archer 54891 1200
```

Final actual combined gear/team/formation/raid/duration QA 9,863/9,863 checks. Exact 1/2/5/30 actor detailed/compact/manual same-choice result, RNG and canonical duration checks, including visible mark snapshot/compaction. Actual unchanged scheduler adapter file SHA-256 `931d7988711a4a8809f9bdcbecb32b308e17029b39ab0366f27089e5f4648221`: 1 vs 4 tasks, 4 actual 1/2/5/30 combat requests including pending manual, whole ordered output digest `17a84629a8bf01e44d69d1ca823b766fb2d3ce71b2175fd8f3460abc7af744d7`, 542/542 checks. No scheduler source changed.

The `world-only` test requires the separately integrated Game class registry and validates all 1000 actual NPCs, personal native bow, actual F2P human dungeon progression, identity stability and actual NPC Archer PvP. Don't run it on a half-integrated four-class Game. Natural five-class balance and Mage prevalence over the canonical scheduled world still require integration measurement before any further changes.
