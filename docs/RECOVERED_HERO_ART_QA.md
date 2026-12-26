# Recovered five-class art matrix (beta candidate)

This completes the actual source-slot inventory for 35 idle figures and the 14 new-class attack poses. It is an **art candidate and mechanical QA checkpoint**, not an assertion that all visuals have final owner approval or a stable release is ready. Provenance for each recovered asset, exact archive index/name/SHA-256 and two rejected alternate faces is in `RECOVERED_HERO_ASSETS.json`.

- **26 exact owner archive originals:** fourteen idle figures (Berserker/Archer, all seven tiers) and twelve same-class/same-tier attack illustrations. The exact raw PNGs are preserved under `assets/art/source/recovered_owner/` (Godot ignores this archival directory to avoid importing/exporting duplicates). Runtime PNGs keep identical RGB and meaningful alpha; only 1–2/255 fringe is removed (the already-approved Berserker elite attack uses the old 7/255 fringe limit). No reshaping, recoloring, missing-tier placeholders or replacement attacks are applied to these originals.
- **Two manual astral T6 attacks:** the corresponding owner legendary attack's intact pose/anatomy and weapon; actual feather layers from the owner's astral idle art; manually traced masks, silver/teal glazing and constellation details. No image generator used. These are authored approximations provisionally accepted for the beta candidate, not identical to the native original astral armor design. Separate raw draft source copies and exact checksums in the manifest.
- **T3–T6 of the three older classes:** twelve previous manual WIP raster/mask pairs, byte-for-byte from author commit `01057d2e531c0e52479c457dcf0a24853d95d623`; their precise anchors match that commit. These are explicitly candidates requiring final visual review, not new owner-image originals. The nine legacy T0–T2 figures remain unchanged.

## Geometry and masks

Source coordinates were measured on each real figure. Each idle face/scalp to sole height equals 0.88 of the requested nominal slot. Actual lunges/aim poses use standing-equivalent anatomical scale measured from their paired character, so a real bent knee/lunge is naturally shorter vertically, not shrunk to fit a weapon. A rectangular atlas symmetrically pads wide wings/bows and any vertical overflow about the nominal square center. Centered Sprite2D world position and nominal sole baseline stay fixed. Weapon glow uses the exact same crop/scale/position and an alpha-limited actual blade or bow limb/visible arrow mask, not the hand, body, wings, bowstring, quiver or separate imaginary weapon. Static cosmetic layers remain nominal-size and centered over the expanded base, so they cannot squeeze or crop the true character raster.

The `TextureRect` profile/gallery's aspect fit can show the full wide texture in a narrower panel; UI panel space remains a separate layout question. Battle sprites use the same nominal world scale independent of canvas width. All images are genuine authored art; the two manual drafts and twelve earlier WIP assets need final gameplay-scale visual sign-off even if mechanical tests pass.

## Reproduction

`python tools/recovered_owner_art.py` (Pillow + NumPy) checks exact archived source bytes and generates the runtime art/masks and measured anchor rows. For an original recovery run use `--archive <exact owner ZIP> --draft-dir <approved draft PNG folder>`. The archive SHA is verified before extraction; raw names, lengths and SHA are verified before processing. `python tools/manual_astral_attack.py --out <review_directory>` reproduces the two manually layered proofs using only the archived source copies (Pillow, NumPy, SciPy). The prior WIP pairs have their own distinct provenance and are not changed by this script.

## Actual Godot 4.8 QA

Tested from the exact clean five-class core checkout and this art-only slice. Actual import exit 0. `tests/art_recovered_matrix.gd` 35 idle +14 attack, 49 distinct source hashes, **1410 checks, 0 failures** (including optional actual PNG exports at 30/144/420; precise scale also checked at 520, aligned cosmetic and glow canvas). Other strict existing gates all exit 0:

- `art_new_class_pose_assets.gd`: 14 exact attack/mask sources, 0 missing, strict mode, 0 failures; 30/64/96/144/420/520.
- `art_body_scale.gd`: 35 body/feet anchors, 0 missing, no clipping/shrink at 30/64/96/144/420/520.
- `art_weapon_masks.gd`: 35 exact source masks, 0 missing; no mask outside real visible source and no substantial body coverage.
- `art_prestige_assets.gd`: strict 35/35, distinct source + silhouettes + portraits, actual transparent rendered source; no missing raster.
- `art_prestige_api.gd`: exact five-class, seven-tier routing and old class compatibility.
- `art_rendered_asset_smoke.gd`: existing actual background/wing cosmetic resources remain intact.

The complete visual review sheets are assembled from real Godot exports, not synthetic thumbnails. Each row uses the same slot center and actual common world sole baseline. The 144px sheet also includes the separately rendered actual 30px sprites. No visual sign-off or publication is implied by these mechanical QA passes.
