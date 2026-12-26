# Archer economy contract

Additive fifth class from integrated risk-policy checkpoint
`76f4949f8b1ef920fd0cdb8eff10386a2c27239f`, Godot 4.8.

- Class and weapon affinity `archer`, real `weapon_type="bow"`, physical
  two-handed bow, base `atk=10.0, speed=1.35, crit=0.014`. It fills the
  existing weapon slot, never introduces a shield or offhand slot.
- Archer can wear only actual bows; Berserker keeps only its existing
  two-handed swords; warrior/assassin/mage retain their original
  cross-affinity and legacy weapons with no affinity metadata. Wrong-class
  gear remains genuinely owned/tradeable. Shared eligibility, score,
  compare, manual/quick equip and NPC/auction all use that rule.
- The old three paid targeted shop rolls preserve the original three
  affinities, Berserker gets its sword, Archer gets its bow (same actual
  shop price and rarity table). Starter count stays seven. Global actual
  packs/ordinary loot now have five weapon affinities; no hidden extra
  class-specific pack roll, rare compensation, reward change or upgrade
  cost/chance change.
- Fifth set ID `archer`, «Клятва следопыта», actual set thresholds:
  2: ATK 3.5, SPEED 1.5; 4: ATK 5.0, CRIT .012; 6: HP 16.0, SPEED 3.0,
  CRIT DMG .040. Existing four set definitions and order are unchanged.
  Random-family set rolls include all five; total set chance and rarity
  unchanged. A random set weapon for an exclusive class becomes the actual
  matching weapon; original set families retain their three-class pool.
  All seven real discoveries are required for new collection
  `archer_collection` («Следопыт Рубежа»), with the same reward quantities
  as other seven-piece sets and existing set cosmetic rule.
- Elite/heroic stage index 2 keeps the original fixed `arcanum` fallback;
  Combat provides `set_families=[arcanum,berserker,archer]`. Game and
  direct Economy reward API resolve only the actual recipient's listed
  exclusive family. Old stages lacking Archer in the list are not
  retconned. Party rewards remain member-specific. Boss/random families
  share the same single set roll; no new family gets a separate chance.
- All existing rarity, physical ownership, auction custody, genuine
  achievement/visual tier 0..6 and gold-only risk semantics remain intact.
  No rewriting existing four-class actor/item/save metadata.

## Isolated actual Godot module QA

- Archer economy: 5,892 checks, zero failures. Actual paid shop, five-class
  old-weapon compatibility, real seven-piece set/collection and aura,
  per-recipient targeted stages, actual bow auction custody and two real
  transfers, one payment/settlement, same ID and source; raw 10% conditional
  set chance 483/5000, distributed 105 Berserker, 104 original warrior,
  90 mage, 96 assassin, 88 Archer.
- Extended previous Berserker/prestige regression: 2,150 checks, zero failures.
  Real global pack and ordinary loot rolls observed all five affinities;
  five actual gear/achievement tiers 0..6 verified, with old four
  cross-affinity/price/custody and rank-gate behavior retained.
- Existing old four F2P direct combat/reward runs on seed 54891 under the new
  five-affinity economy still completed all heroic stages at level 100
  (warrior 274, assassin 280, mage 271, Berserker 263 fights), zero donor/VIP
  spend. Prior four-affinity risk-policy tests cleared at 258/272/254/257
  respectively. The modest naturally changed global weapon pool doesn't
  justify inflating rarity or adding free rewards.
- Archer's **actual new combat** and five-class world/old-save/party
  integration must be tested separately on the merged build with the
  Combat/World/Game owners; this isolated module checkout does not claim
  fifth-class combat or a completed release.

```sh
godot --headless --path . --script res://tests/economy_archer_qa.gd
godot --headless --path . --script res://tests/economy_berserker_prestige.gd
```

After the integrator's isolated full-world QA completed, the following
additional bounded, sequential actual Godot regressions also passed on this
Archer economy branch: old economy_endgame (489/5000 set rolls across all
five families and genuine boss/collection receipts), risk/loot (347 checks),
Game paid-failure/RNG/save atomicity (13 checks), economy_balance,
auction_market, auction_adversarial boundary mode (actual offline escrow
settled once). No additional economy balance or rarity modifications were
needed. The integrated Archer combat owner performs actual fifth-class
combat/gear benchmarking before considering any class balance adjustment.
