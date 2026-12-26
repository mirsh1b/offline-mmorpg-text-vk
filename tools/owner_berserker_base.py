"""Preserve and prepare the owner's approved original Berserker art.

No generative API, no repaint, no invented missing poses or tiers. Only
nearly invisible 0..2/255 alpha fringe is trimmed; source RGB and all
substantial alpha pixels remain identical. Blade mask is carefully traced
around the actual visible metal, preserving occlusion by face, hair, cloth,
shoulder, hand and hilt.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import hashlib
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'assets/art/source/hero_berserker_owner_original.png'
DST=ROOT/'assets/art/generated'
EXPECTED="198fdc3bf76d459f1406cda446a2b4784b86338ffdbd417a068bf3f99239c307"
assert hashlib.sha256(SRC.read_bytes()).hexdigest()==EXPECTED
im=Image.open(SRC).convert('RGBA')
assert im.size==(1024,1536)
raw=np.asarray(im).copy()
a=raw[:,:,3].copy(); a[a<=2]=0
im.putalpha(Image.fromarray(a,'L'))
im.save(DST/'hero_berserker.png',optimize=True)

# Exact visible broad blade extent, interrupted by overlapping pauldrons,
# windswept hair, neck, and scarf. No unrelated pixels or whole-figure glow.
blade_left=[
    (14,12),(140,15),(493,157),(485,165),(483,174),(488,179),
    (485,189),(489,195),(482,204),(484,211),(476,222),
    (463,229),(469,233),(462,238),(455,241),(433,231),
    (421,212),(416,211),(402,224),(376,234),(352,239),
    (114,108),(53,53),
]
blade_right=[
    (644,223),(695,244),(705,244),(697,250),(686,258),
    (677,264),(671,272),(653,267),(636,260),(629,253),
    (637,245),(640,235)
]
# Trace one step inside complex blade/body edges, anti-alias narrowly.
mask=Image.new('L',im.size); d=ImageDraw.Draw(mask)
d.polygon(blade_left,fill=255); d.polygon(blade_right,fill=255)
mask=mask.filter(ImageFilter.GaussianBlur(.65))
ma=np.minimum(np.asarray(mask),a)
ma[ma<=2]=0
out=Image.new('RGBA',im.size,(255,255,255,0));out.putalpha(Image.fromarray(ma,'L'))
out.save(DST/'hero_berserker_weapon_mask.png',optimize=True)
assert np.array_equal(np.asarray(im)[:,:,:3],raw[:,:,:3])
assert np.array_equal(np.asarray(im)[:,:,3][raw[:,:,3]>2],raw[:,:,3][raw[:,:,3]>2])
assert np.max(ma.astype(np.int16)-a.astype(np.int16))<=0
assert np.count_nonzero(ma>128)>10000
print('owner base exact original SHA-256:',EXPECTED)
print('canonical dimensions:',im.size,'content bounds:',im.getchannel('A').getbbox(),
      'trimmed tiny-alpha fringe:',np.count_nonzero((raw[:,:,3]>0)&(raw[:,:,3]<=2)),
      'weapon mask pixels:',np.count_nonzero(ma>128))
