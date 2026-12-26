# Manual prestige art — WIP checkpoint, not a release

The owner directed manual artwork without ImageGen or another external generator. All 12 new idle candidates for warrior/assassin/mage above tier 2 are handcrafted raster composites of the repository's original artwork with explicitly designed new shapes, surface relief, clothing cuts, shield/weapon designs and class-specific late-game wing silhouettes. They are **candidates awaiting final visual approval**, not finished production assets. The nine pre-existing hero originals are unchanged. Existing ornaments/costume art is project-owned; no borrowed third-party game assets, SVG replacements, prompts to alternate generators, or generated face/body substitutes were used.

**Berserker is incomplete: all 7 idle and their attack outfit source PNGs remain absent, by design.** Rejected earlier body/face composites and standalone Blender drafts are not in the production asset directory. They must not be mistaken for ready class art. The final original Berserker requires a distinctly individual human anatomy/face, one two-handed massive sword visibly behind the shoulder in idle, both hands on that same blade for attack, no shield, and the same high fantasy quality bar.

## What is available in this checkpoint

- 12 new candidate `hero_{warrior,assassin,mage}_prestige_{1..4}.png`, distinct authored gear shapes and genuine transparency. Tier 3–4 clothing is structurally re-cut: shorter hunter trophy mantle/tassets vs fuller ivory relic coat, new assassin split coat panels, new arcanist expedition cloak vs ceremonial broad robe. Tiers 5/6 add independently shaped wings and other silhouettes distinct from the original elite tier.
- 21 precise weapon-only mask PNGs for the 9 legacy plus 12 new idle candidates (same original source dimensions). No upgrade glow permanently baked into the new weapon artwork. Existing intrinsic original material highlights remain separate from actual upgrade state.
- Source-coordinate body anchors for all 21 source images: head top, stop/boot sole baseline, body center X, head center X, content crop. `Art.normalized_hero`, `Art.sprite`, `Art.sprite_pose`, portraits and `Art.weapon_mask` share placement; body target height 0.88×size, common foot baseline. No weapon/wing-dependent scale reduction, no full-content clipping.
- `tools/manual_raster_art.py`: reproducible 12 hand-authored layouts. It is an offline raster painter/compositor, not an AI model and not a network generator. All source textures are from `assets/art/generated`. It outputs exact aligned masks, metadata and separate review atlas to an explicit output directory; does not install or overwrite game assets. Python has only Pillow/NumPy/SciPy dependencies.
- `tools/legacy_weapon_masks.py` traces actual old weapon silhouettes and writes new masks without touching body images. `tools/update_art_body_anchors.py` produces the Godot source coordinate data from reviewed metadata.

Reproduce into a fresh output directory:
```sh
python3 tools/manual_raster_art.py --output /tmp/rubezh-manual-prestige-review
python3 tools/legacy_weapon_masks.py --output /tmp/rubezh-legacy-mask-review
python3 tools/update_art_body_anchors.py /tmp/rubezh-manual-prestige-review/hero_body_anchors.json
```

## Verified QA

Godot 4.8 headless import exit 0. `art_body_scale.gd` PASS 21 exact body/feet anchor metadata at 96/144/420/520 (0 clipping). `art_weapon_masks.gd` PASS 21 source-size/alpha/fitted-mask checks. `art_prestige_api.gd` PASS, legacy `art_gear_progression.gd` PASS. `art_prestige_assets.gd` strict gate exit 1, exactly seven missing Berserker source originals; no other QA failures. The optional `--partial-atlas=...` is an explicit incomplete actual Godot proof and never changes the failing exit status. Missing fourth-row assets remain empty, not placeholders.

Final release requires visual acceptance and 28/28 strict original hero slots (including authored Berserker and body/weapon anchors), successful actual in-game validation, and all integration QA. **Do not publish this candidate checkpoint as a finished update.**
