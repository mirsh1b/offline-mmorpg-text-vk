"""Owner-approved two-handed attack, exact raster with minor alpha cleanup.
Keep source pristine. Both hands remain on the one weapon. The hand-traced
blade-only mask excludes guard, grip, gloves, face, cape and armor.
"""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
import hashlib
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'assets/art/source/hero_berserker_attack_owner_original.png';DST=ROOT/'assets/art/generated'
EXPECTED='5ffe1a2c397f340015aacd691a4dbfc247c54389b307d16e174a518c76d08d93'
assert hashlib.sha256(SRC.read_bytes()).hexdigest()==EXPECTED
im=Image.open(SRC).convert('RGBA');assert im.size==(1752,897)
raw=np.asarray(im).copy();a=raw[:,:,3].copy();a[a<=7]=0
im.putalpha(Image.fromarray(a,'L'));im.save(DST/'hero_berserker_attack.png',optimize=True)
blade=[(1025,405),(1627,600),(1748,697),(1593,698),(995,518),
       (994,505),(1009,478),(1041,466),(1026,447),(1020,428)]
mask=Image.new('L',im.size);ImageDraw.Draw(mask).polygon(blade,fill=255)
mask=mask.filter(ImageFilter.GaussianBlur(.65));ma=np.minimum(np.asarray(mask),a);ma[ma<=2]=0
out=Image.new('RGBA',im.size,(255,255,255,0));out.putalpha(Image.fromarray(ma,'L'));out.save(DST/'hero_berserker_attack_weapon_mask.png',optimize=True)
assert np.array_equal(np.asarray(im)[:,:,:3],raw[:,:,:3])
assert np.array_equal(np.asarray(im)[:,:,3][raw[:,:,3]>7],raw[:,:,3][raw[:,:,3]>7])
assert np.max(ma.astype(np.int16)-a.astype(np.int16))<=0;assert np.count_nonzero(ma>128)>10000
print('owner Berserker attack SHA-256:',EXPECTED,'body bounds',im.getchannel('A').getbbox(),'weapon pixels',np.count_nonzero(ma>128))
