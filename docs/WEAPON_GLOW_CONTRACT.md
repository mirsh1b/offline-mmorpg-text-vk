# Equipment enhancement weapon glow (approved next visual feature)

**Status: runtime weapon-mask shader and cached hero texture implemented and headless QA passed; exact new artwork and real Windows shader visual QA remain gates.** No new combat stat or vanity upgrade tier is introduced. Glow is a visual consequence of the actual equipped weapon's existing `upgrade` level, not a way to increase it.

## Single source and shared data

`Economy.MAX_UPGRADE` currently equals 10. For each live actor (human or persistent NPC), derive the effect from its actual `equipment.weapon`: valid `slot:"weapon"`, unique owned nonempty ID and real item stats, integer `upgrade` clamped to 0..MAX_UPGRADE. Invalid/no equipped weapon means 0. Never use a weapon in the bag, character level, VIP/donation, power, appearance tier, cosmetic ownership, arbitrary actor flags or a temporary UI choice. The existing upgrade action already changes actual stats and owns cost; the glow must not change damage, GS, power, critical rates or any other value again. Existing item +N and saved NPC/hero equipment remain authoritative; persistence stays v4.

New Combat summary/unit rows should copy the derived `weapon_upgrade` (and no new combat stat); for a replay/snapshot without live equipment the renderer reads that value, defaulting missing old sessions to 0. A live actor's real equipment always wins over a supplied snapshot value. Large team replay carries the value in initial units; no per-event duplication of unchanged visual data. A manual pending battle uses its frozen real snapshot. No mutation of old saves or rewriting NPCs for the glow.

| Actual +N | Visual effect |
|---|---|
| +0–3 | None; no residual emissive layer/particles. |
| +4 | First meaningful silver/pale cyan edge, restrained emission. |
| +5–8 | Gradually stronger and more saturated blue, deep blue at +8. |
| +9 | Rare restrained crimson transition. |
| +10 | Vivid red highlight with softened local halo; the underlying blade remains legible. |

## Artist and renderer interface

Each exact class/tier/pose owns its weapon. Canonical mask for a hero bitmap `hero_<class>{suffix}[_attack].png` is `hero_<class>{suffix}[_attack]_weapon_mask.png`, same source width/height and pixel placement, alpha only on that actual weapon's blade or relevant visible metallic/head area. The drawing remains original project art. If using a normalized anchor/shape instead of a mask, define it in source pixel coordinates relative to the actual exact bitmap, inspect alignment for each outfit and pose, never guess a sword position from class alone. Preserve the source bitmap's common crop/scale/offset when fitting the overlay; **do not crop/center a mask independently by its smaller bounding box.**

Warrior has one visible sword, assassin's actual paired daggers may both shine, mage's visible staff/head glows, berserker has a single actual greatsword behind the shoulder/back at idle and a corresponding two-handed forward strike pose. No duplicate floating weapon, no glow across the whole body/armor/face, no borrowed pose or asset from another tier. Static generic weapon-skin effects must not cause a second sword; an unavailable exact weapon mask/anchor suppresses the effect in development rather than faking one. Earned cosmetics and upgrade effect are separate; cosmetic unlock data is preserved.

Render restrained masked additive edge/halo with optional pulse/tween and small weapon-local particles. Profile/hero and arena use the same underlying derived level and actual outfit, with static/pulsed exact mask as appropriate; a tight portrait crop that omits its weapon does not acquire face glow. Show actual +N in existing item details/labels, never inflate the stat display. Duel/team/mass use same-tier idle and attack masks with their real recorded pose transitions. A 30×30 field should use cached texture/layer and minimal pulse per visible combatant, cap sparks to the currently shown strike(s), not emit independent heavy particles on every unit. Restore idle alignment when an attack ends, skips, or a fresh snapshot replaces it.

## Test and release acceptance

1. Test actual `Economy.generate_item` + ownership/equip + `upgrade` path for every rank +0…+10, same actor without weapon and upgraded weapon only in bag. A bogus live `weapon_upgrade` override must have no effect. Verify all boundaries and +N text. Save/load a human and multiple actual NPCs with differing upgrades; exact item stats/IDs/weapon upgrade remain unchanged. No schema reset; v4 old snapshots without visual metadata show no glow.
2. Test mask alignment per exact artwork/tier/pose, alpha has no body coverage, +0 produces no layer, increased bins differ. Verify base combat stats/GS/power are identical before and after rendering; the existing real upgrade action still changes stats once. Cache keys include exact asset, pose, skin, render size and actual upgrade.
3. Actual rendered game frames: hero/profile, arena NPC/hero, duel, team, 30×30 at representative +0/+3/+6/+8/+10. Visually inspect single weapon silhouette and no glowing face/body, no detached overlay, clean movement, readable mass battle. Existing art/replay/legacy/core tests + performance smoke before release. Missing masks or visually wrong artwork remain a final visual blocker, not solved by a placeholder.

## Verified checkpoint

`tests/weapon_glow_qa.gd`: 112/112 with a genuine paid upgrade sequence and explicitly labeled fixture resources; player +10 and NPC +7 saved/loaded with exact item IDs/stats. +0/+3 texture is identical for the same outfit; +4…+10 changes only actual mask and narrow halo, not original Art cache, GS/power or stats. Real duel and 60-actor mass replay; 2.3–2.6× stronger actual emission after feedback, intermediate gradation refined; verified +7 and +10 entirely pixel-identical at all three display sizes to approved proof, widened exact blade halo, higher-rank sparse masked GPU sparks and pulse; mass pulse/sparks off and shader uses half angular samples, 275 ms headless layout/skip measured. Real Godot hero-texture atlas can be reproduced with `-- --atlas=/absolute/qa-output.png` (left-to-right +0,+3,+4,+5,+6,+7,+8,+9,+10; rows 420, 144, 96 px); it is not a Windows window screenshot. Live GPU rendering still needs native QA. No change to enhancement cost or success probability by the visual code.
