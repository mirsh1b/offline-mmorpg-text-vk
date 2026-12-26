"""Owner-approved Archer elite aiming pose: preserve original pixels,
trace actual visible bow limbs and nocked arrow, excluding hand/face/string.
"""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
import hashlib
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'assets/art/source/hero_archer_attack_owner_original.png';DST=ROOT/'assets/art/generated'
EXPECTED='2623aa89cd80e3347206b9cf580fdece9b014b27c0d055cdf95f0c4fd499b4fc'
assert hashlib.sha256(SRC.read_bytes()).hexdigest()==EXPECTED
im=Image.open(SRC).convert('RGBA');assert im.size==(1024,1536)
raw=np.asarray(im).copy();a=raw[:,:,3].copy();a[a<=2]=0
im.putalpha(Image.fromarray(a,'L'));im.save(DST/'hero_archer_attack.png',optimize=True)
upper=[(743,130),(765,102),(795,88),(822,85),(828,103),(800,123),
       (789,147),(796,165),(818,188),(855,216),(890,251),(923,295),
       (938,330),(947,369),(946,391),(930,393),(924,414),(922,437),
       (887,438),(884,420),(892,396),(894,372),(889,342),(878,312),
       (859,283),(835,255),(808,231),(783,206),(763,179),(748,154)]
lower=[(885,573),(929,573),(935,601),(957,628),(963,657),(951,689),
       (931,727),(906,762),(877,795),(847,821),(815,849),(795,876),
       (785,900),(785,922),(795,943),(818,962),(822,971),(802,979),
       (779,964),(757,938),(747,908),(753,880),(765,850),(786,818),
       (816,789),(842,759),(865,725),(885,686),(900,652),(898,620),
       (888,600)]
arrow=[(523,446),(957,446),(960,440),(950,437),(969,441),(1000,451),(972,458),(951,465),(962,454),(957,452),(523,452)]
mask=Image.new('L',im.size);d=ImageDraw.Draw(mask)
for poly in (upper,lower,arrow):d.polygon(poly,fill=255)
mask=mask.filter(ImageFilter.GaussianBlur(.45));ma=np.minimum(np.asarray(mask),a);ma[ma<=2]=0
out=Image.new('RGBA',im.size,(255,255,255,0));out.putalpha(Image.fromarray(ma,'L'));out.save(DST/'hero_archer_attack_weapon_mask.png',optimize=True)
assert np.array_equal(np.asarray(im)[:,:,:3],raw[:,:,:3])
assert np.array_equal(np.asarray(im)[:,:,3][raw[:,:,3]>2],raw[:,:,3][raw[:,:,3]>2])
assert np.max(ma.astype(np.int16)-a.astype(np.int16))<=0;assert np.count_nonzero(ma>128)>10000
print('owner archer attack exact SHA-256:',EXPECTED,'body bounds',im.getchannel('A').getbbox(),'weapon pixels',np.count_nonzero(ma>128))
