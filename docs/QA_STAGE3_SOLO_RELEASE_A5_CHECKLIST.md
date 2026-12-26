# Future solo presentation release QA checklist (Stage3 integration)

Independent source-only checklist, no merge, no engine, no release authorization. Gameplay/provenance baseline exact Stage3 source `41161f4615d23d0d8ce4ab6148d79aa4e8b29345` tree `7218dab9822be16214838b25b6c46a54c9abb434`; actual combined Stage3 owner gates still required. Visual accepted predecessor `7baa2ff4976c297231076eb73043a22c4603768c` (owner reports parser0, restored c4e compact/mass1124/1124, actual grounded native4367/4367, raw motion/recovery/arena floor proof; no all15 solo claim). Separate future typography `efe03fe24fdc85ff09d7501582343175b736267f` is independent, not automatically included. Latest reviewed solo source `f28802a8e0df8ceaa00156f27eeb3b68f060c61b` remains source-only pending final conservative miss-clearance successor and actual native/engine acceptance. Do not equate any previous visual predecessor proof with the final all15 source. Co-op, guild commander/team and tournament integration exclusively owner04/06.

## 1. Freeze exact approved inputs; source merge gate

Direct Git blob comparison (abbreviated only for readability) shows why a full checkout replacement is unsafe:

| file | Stage3 41161 | visual 7baa | solo f288 |
|---|---|---|---|
| ability_event_presentation.gd | absent | 68722e9f | same |
| ability_fx.gd | absent | c364ef00 | bf3efac9 |
| ability_painterly_fx.gd | absent | decc6db4 | ddeae6e6 |
| ability_choreography.gd | absent | absent | e2e54786 |
| grounded_actor_visual.gd | absent | 585ed960 | same |
| arena_floor_projection.gd | absent | 17cb4f3a | same |
| battle_view.gd | c31137ce | c81c3954 | f52fa9b2 |
| team_battle_view.gd | a956c903 | e0eae40e | same |
| ui.gd | 84ab9f6a | 663446f3 | same |
| ui_manual.gd | 52886305 | 2388e522 | same |
| ui_battle_meter.gd | 3d3c7246 | same | same |
| mass_actor_presentation.gd | aa75adae | same | same |
| art.gd | 7e669dd9 | same | same |
| bow_projectile_fx.gd | 3f7a9ac4 | same | same |
| weapon_glow.gd | 8b3be5c5 | same | same |
| combat.gd | 72fbbafc | 75b8799c | same as visual |
| game.gd | 937dba83 | 7eff1094 | same as visual |

The later solo successor has only four production paths relative to visual 7baa (new choreography, AbilityFX, Painterly, BattleView); 7baa itself diverges from released c4e5 because it descends recovered2818 and carries additional future team/grounding/presentation dependencies. **Do not cherry-pick only the four files onto Stage3 without dependency review, and do not replace Stage3 from the visual branch.**

Concrete API mismatch: Stage3 BattleView.show_snapshot(snapshot,token) calls Stage3 TeamView.show_snapshot(snapshot) (one argument). Visual BattleView has a new manual presentation cursor and passes a second fx_start argument, requiring visual TeamView API; Stage3 ui_manual retains original wrapper. A full solo BattleView copy would therefore break the existing manual path even if solo replay compiled. Any solo-only integration must preserve the baseline TeamView, ui_manual, team dispatch, CameraMemory and existing selected target/manual wrapper; use a surgical hand graft of accepted solo-only replay fields/preloads, play/clear/skip/speed/grounding/pose/cues/step/impact/completion and necessary pure presentation modules. If a team/manual API transition is desired, route separately through 04/06, do not implement here. Arena floor projection belongs to their separate team visual scope.

Source gate on final exact candidate:
- Only approved final solo visual modules and necessary standalone solo execution hunks; exact source/test hashes frozen and independently compared. No gameplay or persisted metadata changes, no wholesale ui.gd overwrite (Stage3 pending-chat/privacy, market/provenance, season, receipt controls must survive). Preserve byte-identical Stage3 Combat, Game, Worker, Scheduler, Guild, Tactics, Season, SaveIntegrity, WorldChat, provenance, economy and reward/clock logic. Art/BowVFX/WeaponGlow/mass_actor_presentation/meter currently byte-identical; don't replace unnecessarily.
- Manual/TeamView and co-op authority remain exact current approved owner source. No solo painterly flag for team/mass/manual. Any future team visual integration requires explicit additional owner review and runtime proof; no claim it is part of solo-only acceptance.
- Ensure no active source debug/test mode, QA resource path, source-specific import metadata, synthetic detached fixture or private save enters release artifact. Build from exact clean candidate, preserve original released save/updater compatibility. No main/production merge without required approvals.

## 2. Latest standalone solo actual visual gate

Parser/import exact candidate in isolated lane, then focused actual Combat-generated fixture; not inferred from source. Require 15 direct styles (three per actual class) by exact localized skill/class/kind, actual raw event indices and source metadata, plus actual distinct actual mirrored avatars/sides, real miss/full/partial absorb/crit/status/DoT/reflect/passive if observed, explicit unavailable categories if not. No invented hits/XP/target/status/loot, no source modification or fabricated events.

- At ×1 actual pre-impact raw prefix remains unchanged; publish one canonical event only at impact, exact resulting HP/shield/absorbed/numbers/status/crit. Matching prior windup retired; ×8/×16 actual events and normal recovery/skip reset still exact, bounded effects and caches. Raw Combat digest immutable before/after; actual Game RNG untouched. No duplicate arrow, label, fake future crit or red damage/motion on miss/full absorb. DoT/reflect only actual recorded HP and status.
- Weapon source is independent alpha sample on actual fitted opaque blade/bow mask from current render transform, both sides/avatars; if unavailable explicitly tag fallback/unverified, not pretend bbox/centroid is a real blade. Mage actual arm-height contour and documented short outward release offset, native check anatomical appearance; shield/body contour truthful fallback. Hit target actual opaque contour at blade/impact height. Archer exactly one shaft node and pigment share actual source/endpoint/time, retire at exact event boundary/skip.
- MISS actual off-silhouette endpoint AND whole visual envelope (warm plume forward extent can exceed centerline clearance; f288 17px is insufficient for up to ~30px forward pigment and whiff half-width >20px). Verify final conservative style clearance and whole actual moving/whiff envelope, common shaft/pigment endpoint, no hit/HP flinch/fake effect. Actual native miss for archer and mage (if lawful fixture produces each), mirrored source origin; test centerline alpha alone insufficient.
- Ground: real lower opaque support pixels transformed at release, mid-motion/contact and recovery relative to actual visible ground/shadow, body scale unchanged/no vertical leap or stretch, normal pose reset. Independent actual opaque support region, not only virtual stored pivot or metadata alpha. Distinct actual anticipation/contact/recovery and raw-event markers per style; continuous native actual gameplay replay and unedited frame evidence, not assembled scenario images. Rigid idle warrior/assassin translation with lean is a ground transfer, **not an anatomical walk/gait**; don't claim gait without actual pose/art. Parent/user visual acceptance remains necessary for whether it looks natural vs sliding.
- Native actual captures at user-relevant 1080/1440, readable labels and existing UI frame, no fake mass animation. All fifteen actual direct event markers in continuous recording; count PNG phases honestly if fewer than 15. Check opacity/feet/miss visual in real video, not just headless geometry. No sound/music added unless approved separately.

## 3. Combined candidate QA before release

- Compare exact final solo graft against standalone approved raw results, Game/Scheduler actual settlement, battle-meter/prefix/skip and ordinary player battle outcomes/receipts/clock independent from render speed. Run actual Stage3 combined owner gates (old .1/.2 migration, real persisted pending winner/order, typed privacy/market/provenance, guild/season/tactics custody and writer behavior) at candidate source with isolated real synthetic fixtures, no user save. Prior Stage3/Stage2 proofs separately labeled until exact final combination actually passes.
- Preserve real previous visual-approved compact fit/actual HP/nameplate/meter/camera. Verify existing team/manual path still works using owner04/06's accepted exact runtime gate; don't duplicate/alter their tests or claim mass all15 activation. Any separately approved team visual merge needs actual 2v2/5v5/30v30, real raw manual pointer/reply/target and camera/dedup/skip coverage under those owners.
- Protected old-save migration/reload and actual world parity: no new save fields, reward RNG/canonical event/receipt/actor/clock progression unaffected by visual render at any speed; original input bytes preserved, no user/live files or rank spoilers. Fixed actual sample only, not a seed hunt. Use prior whole-world/canonical regression owner paths and focused exact source tests where approved; no broad duplicate gate on an active resource lane.
- Build/export only from reviewed exact accepted source with approved release version/assets. Actual Windows smoke via parent-controlled approved isolated target: start, UI scale/solo replay/skip, existing old save updater and no accidental override of previous stable build. Verify exported artifact hash, source commit, actual logs, user-facing release/rollback instructions; no production update/publish until root authorization and actual checks.

Guard each separate actual process (parent/03 lane, startup≥5GiB, live>3GiB, fixed bounded cap; no overlap), preserve raw logs/native recordings/screenshots/synthetic checkpoint bytes immediately to private evidence and rehash. Report exact tested SHA, actual pass/failure/partial/runtime unavailable and visual owner approval separately. This checklist is not actual evidence, a production patch, a release, or a co-op change.
