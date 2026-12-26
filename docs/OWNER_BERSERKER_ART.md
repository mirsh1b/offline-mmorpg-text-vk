# Owner-approved Berserker art
The project owner provided a new original transparent illustration for the
two-handed Berserker and explicitly selected it for the game. It supersedes
all previous manual Berserker concepts and Blender drafts.

- Unmodified original: `assets/art/source/hero_berserker_owner_original.png`
  SHA-256 `198fdc3bf76d459f1406cda446a2b4784b86338ffdbd417a068bf3f99239c307`.
- Canonical tier 2 idle: `assets/art/generated/hero_berserker.png`,
  1024×1536. Only 0..2/255 alpha fringe is trimmed. All RGB and substantial
  alpha pixels remain identical. No generative tool or borrowed material.
- Explicit visible blade-only mask `hero_berserker_weapon_mask.png`,
  exact same dimensions; excludes overlapping hair, face, cape, armor,
  guard, hilt and gripping hand. No enchant glow baked into the costume.
- Body center 573 px, scalp top 95 px, sole baseline 1518 px, head center
  580 px; full crop (12,9) to (1006,1521). Normalize physical body height
  independently of the huge weapon.
- Reproduce canonical source and mask using `python tools/owner_berserker_base.py`.
- Godot actual body scale and mask tests pass for this exact source at
  96/144/420/520. Other six Berserker idle outfits and seven actual same-tier
  attack poses remain pending owner-provided art. Absence is an honest
  strict release failure; do not copy tier2 into other slots or substitute
  the rejected concept into the game.

## Authentic attack pose
The owner then provided the matching deep two-handed greatsword lunge.
Unmodified `assets/art/source/hero_berserker_attack_owner_original.png`,
1752×897, SHA-256 `5ffe1a2c397f340015aacd691a4dbfc247c54389b307d16e174a518c76d08d93`.
Canonical `hero_berserker_attack.png` trim removes only alpha <=7/255.
Both hands close on one weapon; exact visible-blade mask excludes guard,
grip, hands, body. Run `python tools/owner_berserker_attack.py`.
The physical standing-equivalent source span 1468 px is calibrated from
same-character head crown-to-jaw proportions, instead of magnifying the
shortened lunge to match the standing crown-to-sole distance. The centered
attack canvas is wider only horizontally around real body_x, same nominal
height, same feet baseline and no loss of full blade/cape. Idle still uses
a square canvas and actual visible body span. Weapon masks use the exact
same rendering transform. Six other authentic same-tier attacks pending.
