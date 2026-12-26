"""Owner-approved Archer elite source. Preserve actual pixels and author
visible bow-limb alpha; no quiver arrows, string, hand, cloth or borrowed art.
"""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
import hashlib
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'assets/art/source/hero_archer_owner_original.png'; DST=ROOT/'assets/art/generated'
EXPECTED='6b5f735ab900dce77b05ea81727929183fc53ed4934b20b5dd9743e4737d0ed6'
assert hashlib.sha256(SRC.read_bytes()).hexdigest()==EXPECTED
im=Image.open(SRC).convert('RGBA');assert im.size==(1024,1536)
raw=np.asarray(im).copy();a=raw[:,:,3].copy();a[a<=2]=0
im.putalpha(Image.fromarray(a,'L'));im.save(DST/'hero_archer.png',optimize=True)
# Trace only the visible recurved bow limbs and gilded fittings. There is no
# drawn arrow in this idle illustration; the arrows in the quiver are excluded.
# End upper at the top visible leather grip (before finger overlap), begin
# lower beneath it. Thin bowstring is deliberately not an emission surface.
upper=[(844,121),(845,90),(874,63),(904,48),(928,46),(933,67),
       (911,85),(895,113),(893,146),(912,181),(940,226),(963,275),
       (979,319),(985,370),(985,421),(980,456),(955,473),(930,510),
       (914,548),(912,566),(875,565),(874,541),(883,509),(908,470),
       (919,438),(932,404),(936,362),(932,322),(920,285),(902,247),
       (886,217),(866,182),(852,155)]
lower=[(859,715),(909,716),(901,754),(894,788),(906,824),(924,854),
       (937,881),(935,930),(926,977),(915,1019),(899,1065),
       (877,1113),(850,1164),(830,1205),(812,1240),(797,1274),
       (784,1306),(776,1341),(783,1370),(797,1389),(824,1399),
       (827,1414),(804,1417),(780,1397),(758,1369),(746,1341),
       (749,1310),(765,1276),(788,1235),(812,1191),(835,1149),
       (859,1093),(877,1045),(890,997),(897,956),(900,916),
       (896,882),(881,853),(861,818),(849,785),(851,749)]
# Alpha-run trace follows the actual complex curved wood, not the string.
# Measured centerline guide and visible y bounds keep the body/hand out.
def trace_limb(alpha,lo,hi,guide):
    result=np.zeros_like(alpha)
    ys=[q[0] for q in guide]; xs=[q[1] for q in guide]
    for y in range(lo,hi+1):
        cx=float(np.interp(y,ys,xs))
        row=alpha[y]>=3; edges=np.where(np.r_[False,row,False][1:]!=np.r_[False,row,False][:-1])[0]
        runs=[(int(l),int(r)) for l,r in zip(edges[::2],edges[1::2]) if r-l>=2 and abs((l+r)*.5-cx)<26]
        if not runs:continue
        l,r=min(runs,key=lambda q: abs((q[0]+q[1])*.5-cx)-min(q[1]-q[0],30)*.12)
        # Exclude tiny isolated string runs wherever the wood is separate.
        if r-l<3 and y>60 and y<1398:continue
        result[y,max(l-1,0):min(r+1,alpha.shape[1])]=255
    return result
upper_guide=[(49,917),(75,881),(100,867),(125,863),(150,873),(175,881),(200,895),(250,923),(300,943),(350,955),(400,957),(450,951),(475,932),(500,915),(525,903),(550,900),(566,896)]
lower_guide=[(717,880),(750,877),(775,872),(800,879),(825,888),(850,898),(875,907),(900,916),(950,918),(1000,912),(1050,900),(1100,886),(1150,866),(1200,842),(1250,816),(1275,805),(1300,795),(1325,789),(1350,788),(1375,793),(1400,812),(1412,818)]
limb=np.maximum(trace_limb(a,48,566,upper_guide),trace_limb(a,718,1412,lower_guide))
mask=Image.fromarray(limb,"L").filter(ImageFilter.GaussianBlur(.5))
ma=np.minimum(np.asarray(mask),a);ma[ma<=2]=0
out=Image.new('RGBA',im.size,(255,255,255,0));out.putalpha(Image.fromarray(ma,'L'));out.save(DST/'hero_archer_weapon_mask.png',optimize=True)
assert np.array_equal(np.asarray(im)[:,:,:3],raw[:,:,:3]);assert np.array_equal(np.asarray(im)[:,:,3][raw[:,:,3]>2],raw[:,:,3][raw[:,:,3]>2]);assert np.max(ma.astype(np.int16)-a.astype(np.int16))<=0;assert np.count_nonzero(ma>128)>10000
print('owner archer exact SHA-256:',EXPECTED,'content',im.getchannel('A').getbbox(),'weapon pixels',np.count_nonzero(ma>128))
