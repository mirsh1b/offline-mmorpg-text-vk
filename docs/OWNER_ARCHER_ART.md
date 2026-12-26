# Owner-approved Archer art

The owner supplied these original full-body transparent hero illustrations,
and selected them for the new fifth class `archer` (Лучник). Use them,
not unrelated NPC artwork or another class's sprite.

| Asset | Original metadata |
|---|---|
| Idle | 1024×1536 PNG, SHA-256 `6b5f735ab900dce77b05ea81727929183fc53ed4934b20b5dd9743e4737d0ed6` |
| Attack | 1024×1536 PNG, SHA-256 `2623aa89cd80e3347206b9cf580fdece9b014b27c0d055cdf95f0c4fd499b4fc` |

Pristine originals are in `assets/art/source` (excluded from Godot runtime
import). Canonical tier2 `hero_archer.png` and `hero_archer_attack.png`
retain identical RGB and substantial alpha; only 0..2/255 fringe trimmed.
Reproduce with `python tools/owner_archer_base.py` and
`python tools/owner_archer_attack.py`. Exact masks share source pixel
dimensions; idle glow is visible curved bow limbs, attack also includes
the nocked arrow shaft/head. Exclude hand, face, cape, quiver, string and
unrelated background. No permanent enchant glow in artwork.

Standing body anchoring uses measured crown 27, sole 1479, body center X
535. Attack is a drawn bow in a naturally lower stance; crown 297, sole
1467, body center 470. Calibrated standing-equivalent span 1282 pixels
from same-character crown-to-jaw proportions (143 attack vs 162 idle)
preserves anatomically equal scale and entire bow instead of magnifying
the lower crouch. Feet baseline and exact body/mask transforms are shared.
The seventh-tier wardrobe is not duplicated: other six idle outfits,
six matching attack poses and their masks await owner-provided originals.

Art recognizes numeric alias 4/Лучник, exact class/tier filenames and bow
gear, aimed shot and arrow volley item/skill glyphs. Missing new hero art
is an explicit empty/missing state, never another tier or class. Strict
release gate requires 35 separate exact idle images+weapon masks and all
14 matching Berserker/Archer attacks+weapon masks; the available-only
pose check reports missing slots honestly.
