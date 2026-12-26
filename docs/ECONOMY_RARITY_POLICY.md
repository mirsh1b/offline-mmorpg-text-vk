# Actual rarity and gold-only enhancement

This is a balancing record, not a promise of gear after any number of days.
The world uses the same item, paid upgrade, auction and combat functions for
the resident and the player. There are no NPC-only lucky rolls, generated
auction history, rank grants, destruction, upgrade resets or real-money charges.

## Before tuning (old deterministic enhancements)

A genuine 1,000-NPC run from fresh seed `20261227`, no player actions, old
world timing, source `54cb606745c34782aaf6b1bc07ae7558ccb68065`.
The observer is injected into a disposable copy at actual first item ownership
registration, actual paid enhancement and actual settled sales. It reads state
only and never draws RNG. The final day-7 audit returned zero invariant failures.
Every held/auction/guild-escrow physical item ID was checked for duplication.

| Game time | Equipped legendary | Equipped mythic | Held legendary | Held mythic |
|---|---:|---:|---:|---:|
| 6 h | 46 | 6 | 59 | 7 |
| 1 d | 74 | 8 | 98 | 11 |
| 3 d | 167 | 18 | 227 | 23 |
| 7 d | 506 | 38 | 646 | 52 |

At day 7: 7,000 equipped pieces and 27,800 distinct owned/escrow IDs; 41
residents owned a mythic, 37 wore one. Of 807 true F2P and 193 residents with
a nonzero virtual budget (the historical audit's "donor" cohort), the former
wore 364 legendary and 20 mythic; the latter 142 and 18. Actual day-7
spending inspection identified 186 residents who had spent virtual ₽ and
seven budgeted residents who had not. Subsequent audits report the
actual-spending cohorts separately as well as comparable budget cohorts. The 16
residents at Lv75+ in this particular sample were all F2P. The game has real
multiple loot sources (ordinary/elite dungeons, packs, boss, raid banks),
not one guaranteed or exclusive item stream. 837 legendary and 52 mythic
items were actually assigned in the observation period. The source weights
and reward amounts are unchanged by this policy.

The old actual paid enhancement count by target:

| Target | Attempts (all successful under old rules) |
|---|---:|
| +1 / +2 / +3 | 11,966 / 4,281 / 1,508 |
| +4 / +5 / +6 | 339 / 99 / 34 |
| +7 / +8 / +9 / +10 | 10 / 3 / 1 / 0 |

18,241 total attempts consumed 13,596,220 gold. One actual F2P actor
had a +9 mythic, none had a +10. Gold wallet median 8,148, P95 95,387,
maximum 174,486; Lv75+ median 78,429, mean cumulative earned gold 294,046.
Forty-seven legendary and two mythic auction sales actually settled over
seven days. Recent history is bounded, so the complete observer count differs
from the latest-history count. There are no fake transactions in these figures.

## Player and NPC shared policy

| Attain rank | Success chance |
|---|---:|
| +1, +2, +3 | 100% |
| +4 | 95% |
| +5 | 85% |
| +6 | 75% |
| +7 | 60% |
| +8 | 42% |
| +9 | 24% |
| +10 | 12% |

The existing exact per-attempt gold cost stays
`round((35 + item_level*9) * (1 + rarity*0.75) * 1.55^attained_rank)`.
Gold is the actual already-existing upgrade resource; no new fictitious
materials or real-money resource are introduced. A Lv90 legendary expects
about 93,260 total gold to reach +6, 344,354 to reach +8, 813,554 to reach +9
and 2,268,079 to reach +10, with geometric retry expectation (not a price cap
or guaranteed requirement). For the actual +9→+10 attempt the quote is
174,543 gold, expected 8.33 attempts. A Lv70 epic expects roughly 1.45M total
for +10, while a Lv100 mythic expects 2.98M. Extreme ranks are season-long
targets, not prerequisites for early progression and not mathematical locks.
These projections are not counts of real future items.

`Economy.upgrade_chance(item)` returns a probability 0..1, zero for cap.
`upgrade_cost(item)` returns a gold price, zero at cap.
`Economy.upgrade(actor, item_id, game.rng)` pays one quoted price for a
valid attempt. Guaranteed ranks consume no RNG; risky ranks use exactly one
draw from the actual caller's persisted world RNG, and reject a missing RNG.
`ok=true` means the economic transaction happened, not that it succeeded:
`upgraded`, `rank_before`, `rank_after`, `chance`, `cost`, `gold` and the
actual item report the result. A paid failure leaves every item field and
current attained rank intact; it must still be durably saved. An invalid,
unaffordable or capped attempt does not spend or draw RNG. The Game wrapper
and UI must reflect these semantics and persist RNG/owner state together.

## Real NPC loot and spending intentions

- Existing profile, current actual worn gear, compatible class, favorite slot,
  focus, frugality, risk, actual wallet and next gear reserve affect choices.
  A cash-constrained trader/casual can sell a marginal nonfavorite rare upgrade;
  a combat-focused resident tends to equip it. Collectors hold named or uncommon
  special trophies and can buy missing actual collection discoveries. They do
  not create new items or receive stat bonuses for holding one.
- One actual gear object moves through the existing auction escrow, with the
  same permanent item ID/source, actual seller/buyer wallets and real fees.
  Market samples remain completed sales only; skill affects the real quoted
  ask around the measured/base estimate. Untraded asks are not sale receipts.
- NPC vendor cleanup protects legendary/mythic, sets, special/unique and
  exceptional high-rank gear. The protection also applies to ordinary-rarity
  items with unusually high enhancement. Human explicit inventory commands
  remain unchanged.
- Risk-taking respects available gold, a reserve based on actual shop prices
  and favored piece, long-lived value, and different risk/frugality. Some
  ambitious specialists focus on a favorite long-lived piece; conservative
  residents distribute enhancement or save. This changes their spending
  decisions only; every actual attempt uses the same player curve.
- Base estimate for actual +7 and higher gear includes a conservative fraction
  of expected finishing investment. It is an estimate, never a manufactured
  completed market price.

## Reproducing

```sh
python3 -B tests/run_economy_rarity_audit.py --root . \
  --scratch /path/to/disposable-disk-audit --godot /path/to/godot \
  --seed 20261227 --minutes 10080
godot --headless --path . --script res://tests/economy_risk_loot_qa.gd
```

Use a new empty scratch path and isolated QA user data, preferably persistent
disk rather than tmpfs. To observe late progression from the genuine prior
audit snapshot, use `--resume /absolute/path/to/QA.save --minutes 20160`.
The new observer counts transactions since resume, while gear snapshots describe
the complete actual held state. The earlier baseline uses old timing rules.
Once the canonical busy scheduler is integrated, repeat fresh and late audits
with the same seed and horizon before judging actual season prevalence. Do not
adjust loot weights or enhance costs merely to force a desired numeric count.


### Focused regressions on the old timing base after implementing the policy

Actual Godot 4.8 results: risk/loot 347 checks, Berserker/prestige 1,611
checks, old adversarial economy, cosmetics, GS/balance, auction market,
full 61-minute offline auction escrow/one-time settlement, combat progression,
party boss balance, endgame loot, 1,000-NPC Berserker roster and both party
transaction tests all passed. Four accelerated real F2P combat progression
runs on seed 54891 reached all 20 heroic stage clears at level 100 (warrior
258 battles, assassin 272, mage 254, Berserker 257); their gold remained earned
and no donation/VIP was granted. These runs exercise the actual shared
probabilistic enhancement API, not a direct rank assignment. They are
progression viability checks, not a prediction of wall-clock completion after
the new canonical busy scheduler.

The stricter actual singleton World NPC regression (seed 5193781) also
passed unchanged: Berserker full heroic clear step 305, level 100, true relic
tier 4 first step 1547. Final actual worn equipment was Lv91 epic weapon and
helmet +8; Lv91 legendary chest/gloves/boots +9, legendary ring +10 and
Lv86 legendary amulet +8. It did not reach tier 5 because it had only five
legendary slots, while the real tier requires six at Lv75+ with +5. The
intensive compressed singleton QA proves +10 is possible with entirely F2P
earned resources, not how common it is in the ordinary 1,000-NPC world.

The read-only day-seven snapshot inspector with the new decision rules found
16 late F2P actors. Their seven actual held spare legendary objects were
surplus, not positive-score eligible upgrades wrongly withheld; eight actual
rare worn pieces at attained +3 or higher were eligible and affordable for
a further willing attempt. The original deterministic baseline's sole +9
was a Lv18 mythic ring on a Lv82 character; rational residents no longer sink
late high-rank risk into obsolete beginner items. This is a decision based on
real level, quality, preferences and reserves, not an item/rank grant.

To inspect a **copy** of an isolated prior QA snapshot (no simulation or save
of the copy):

```sh
godot --headless --path . --script res://tests/economy_rarity_snapshot_inspection.gd -- /absolute/QA-snapshot-copy.save
```

### Genuine day-7 → day-10 continuation (new risk, old timing)

Resumed a disposable copy of the exact old day-7 snapshot, without giving gold,
loot, wins, ranks or time bonuses to any actor. Audit ended at 14,400 minutes,
zero invariant failures, 1,000 residents and 28,985 distinct owned/escrow IDs.
At day 10: 805 legendary and 49 mythic worn; 1,227 legendary and 73 mythic
held. 79 late Lv75+ actors, 78 true F2P and one virtual-budget resident.
Four actors held +8 or better, one held +9 (the existing baseline item), and
none held +10. Observed real new transactions since resume, not reconstructed
history:

| Target | Actual success | Actual paid failure |
|---|---:|---:|
| +1 / +2 / +3 | 3515 / 1897 / 1014 | 0 / 0 / 0 |
| +4 | 582 | 27 |
| +5 | 360 | 64 |
| +6 | 66 | 31 |
| +7 | 16 | 8 |
| +8 | 1 | 1 |
| +9 / +10 | 0 / 0 | 0 / 0 |

7,582 real paid attempts consumed 21,202,356 gold, including all actual
failures. Legendary/Mythic assignments 584/21. Ninety actual rare sales:
89 legendary (2,381–12,092 gold) and one mythic (16,511 gold); 114 actual
rare auction listings through owned custody. One economy archetype sale and
one cash-goal optimizer listing occurred; the three-day sample does not
establish how frequent the specific cash-constrained trader/casual sale is
over a season. That decision is independently proven with real NPC actor_action,
actual ownership and money settlement tests, not fabricated trades. Repeat on
canonical timing before deciding whether genuine target-saving needs/listing
frequency need refinement. No game odds are changed to force a desired sale
or enhancement count.
