"""Original menu art variants painted over the original Beta6 item paintings.

This offline asset build changes no gameplay or item rarity. Each column/cell
retains its physical category; six rows of 4x4 blocks are the actual rarity
index. Source art is retained in the repository. No image/model service used.
"""
from pathlib import Path
import math
import argparse
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parents[1]
S=192; K=3; BIG=S*K
BASE=ROOT/'assets/art/generated/b6_ui_equipment_atlas.png'
OUT=ROOT/'assets/art/generated/b7_ui_equipment_rarity_atlas.webp'
BG=(15,31,43)
# Distinct construction materials, not a reskinned rarity border.
METALS=[((55,51,46),(110,105,93),(181,172,151)),((45,62,54),(98,130,100),(195,207,151)),((40,64,80),(112,153,176),(222,235,240)),((47,42,72),(111,105,156),(220,203,240)),((57,39,19),(165,111,46),(247,223,152)),((62,25,35),(143,53,62),(244,196,154))]
GEMS=[(107,122,126),(96,157,92),(97,172,216),(165,113,224),(224,173,68),(213,45,79)]
PAL=[(.64,.77,.94),(.75,.90,1.0),(.93,1.04,1.1),(1.00,1.03,1.12),(1.08,1.04,.92),(1.11,.88,.95)]

def coords(points):return [(round(x*K),round(y*K)) for x,y in points]

def metal(im,pts,r,edge=1.2,gem=False):
    """Hand-plotted beveled metal/faceted gemstone with local painted grain."""
    points=coords(pts); x0=max(0,min(i[0] for i in points)-3*K); y0=max(0,min(i[1] for i in points)-3*K)
    x1=min(BIG,max(i[0] for i in points)+3*K+1); y1=min(BIG,max(i[1] for i in points)+3*K+1)
    if x1<=x0 or y1<=y0:return
    shape=Image.new('L',(x1-x0,y1-y0)); d=ImageDraw.Draw(shape)
    local=[(x-x0,y-y0) for x,y in points];d.polygon(local,fill=255)
    shadow=Image.new('RGBA',im.size);ds=ImageDraw.Draw(shadow);ds.polygon([(x+K,y+2*K) for x,y in points],fill=(3,8,13,170));im.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(K*1.1)))
    dark,mid,hi=map(lambda a:np.array(a,float),METALS[r]);
    if gem:
        middle=np.array(GEMS[r],float);dark=middle*.35;mid=middle;hi=middle*.36+np.array((225,240,247))*.64
    yy,xx=np.mgrid[0:y1-y0,0:x1-x0];u=xx/max(1,x1-x0-1);v=yy/max(1,y1-y0-1)
    # Broad angled reflections, two faceted zones and fine hand-painted grain.
    t=np.clip(.22+.64*(1-v)+.23*np.sin((u+v*.45)*math.pi*2.7),0,1)
    arr=mid[None,None,:]+np.maximum(t-.5,0)[...,None]*2*(hi-mid)[None,None,:]+np.maximum(.5-t,0)[...,None]*2*(dark-mid)[None,None,:]
    grain=1.3*np.sin(xx*.31+yy*.18)+.9*np.sin(yy*.81);arr=np.clip(arr+grain[...,None],0,255).astype('uint8')
    layer=Image.fromarray(np.dstack((arr,np.asarray(shape))), 'RGBA');im.alpha_composite(layer,(x0,y0))
    draw=ImageDraw.Draw(im); line=tuple(map(int,hi*.75+mid*.25))+(240,)
    # dark structural perimeter and narrow upper-facing edge imply thickness.
    draw.line(points+[points[0]],fill=(13,16,22,220),width=max(K,round(edge*K)),joint='curve')
    for i,(a,b) in enumerate(zip(points,points[1:]+points[:1])):
        if b[0]>a[0] and abs(b[1]-a[1])<BIG*.50:draw.line([a,b],fill=line,width=max(1,round(.7*K)))

def stud(im,x,y,r,size=2.5):
    metal(im,[(x,y-size),(x+size,y),(x,y+size),(x-size,y)],r,.7)

def crystal(im,x,y,r,size=7):
    pts=[(x,y-size*1.35),(x+size*.75,y-size*.38),(x+size*.52,y+size*.7),(x,y+size*1.18),(x-size*.62,y+size*.5),(x-size*.68,y-size*.42)]
    metal(im,pts,r,.85,True)
    d=ImageDraw.Draw(im);d.line(coords([(x,y-size*1.25),(x-size*.16,y),(x,y+size*1.08)]),fill=(255,236,227,150),width=K)

def wing(im,x,y,r,side,large):
    # Forged pointed leaf/pauldron, anchored to existing silhouette.
    k=1 if side>0 else -1;h=large;w=h*.64
    pts=[(x,y),(x+k*w*.55,y-h*.42),(x+k*w,y-h),(x+k*w*.93,y-h*.1),(x+k*w*.48,y+h*.25),(x,y+h*.35)]
    metal(im,pts,r)
    if r>=4:metal(im,[(x+k*w*.42,y-h*.28),(x+k*w*.86,y-h*.78),(x+k*w*.65,y-h*.06),(x+k*w*.24,y+h*.12)],r,.65)

def reinforce(im,cell,r):
    if r==0:return
    # Each slot has a different construction. Uncommon studs and straps,
    # rare plates and ridges, epic extensions, legendary and mythic crests.
    if cell in (7,8): # cuirass / leather chest
        if r==1:
            for x in (47,145):
                metal(im,[(x-11,49),(x+11,49),(x+15,63),(x-10,68)],r)
                for y in (67,82,96):stud(im,x,y,r,2.1)
            metal(im,[(70,139),(122,139),(122,145),(70,145)],r)
        elif r==2:
            for x,k in ((40,-1),(152,1)):
                metal(im,[(x-k*12,43),(x+k*10,48),(x+k*22,68),(x+k*7,74),(x-k*15,62)],r)
            metal(im,[(78,66),(96,59),(114,66),(111,96),(96,111),(81,96)],r)
        else:
            for x,k in ((35,-1),(157,1)):
                wing(im,x,58,r,k,21+7*(r-3))
                metal(im,[(x-k*3,67),(x+k*12,73),(x+k*8,90),(x-k*12,80)],r)
            metal(im,[(72,87),(96,63-4*(r-3)),(120,87),(111,117),(96,134+3*(r-3)),(81,117)],r)
            crystal(im,96,98,r,5+2*(r-3))
            if r>=4:
                for x,k in ((79,-1),(113,1)):wing(im,x,124,r,k,14+4*(r-4))
    elif cell in (9,10): # hand / gauntlet, diagonal arm cuff
        if r==1:
            metal(im,[(87,65),(120,35),(146,48),(115,77)],r)
            for x,y in ((71,94),(82,102),(93,110)):stud(im,x,y,r,3)
        elif r==2:
            metal(im,[(91,53),(135,30),(157,49),(131,79),(94,83)],r)
            for x,y in ((58,112),(73,119),(88,126)):metal(im,[(x-5,y-7),(x+5,y-3),(x+3,y+8),(x-6,y+5)],r)
        else:
            metal(im,[(89,70),(115,32),(153,23-3*(r-3)),(165,43),(138,78),(105,91)],r)
            wing(im,138,49,r,1,16+7*(r-3))
            for x,y in ((56,111),(71,118),(86,125)):
                metal(im,[(x-7,y-10),(x+5,y-5),(x+3,y+9),(x-8,y+13)],r)
            crystal(im,123,53,r,5+2*(r-3))
    elif cell in (11,12): # boots pair
        if r==1:
            for x in (58,134):
                metal(im,[(x-14,57),(x+14,58),(x+15,65),(x-13,65)],r)
                stud(im,x,63,r,4)
        elif r==2:
            for x in (57,133):
                metal(im,[(x-14,42),(x+13,42),(x+13,85),(x,106),(x-11,83)],r)
                metal(im,[(x-18,126),(x+13,122),(x+18,138),(x-22,140)],r)
        else:
            for x,k in ((56,-1),(134,1)):
                metal(im,[(x-16,38),(x,22-3*(r-3)),(x+16,38),(x+13,91),(x,119),(x-12,92)],r)
                wing(im,x+k*10,49,r,k,16+6*(r-3))
                crystal(im,x,63,r,4+1.4*(r-3))
                if r>=4:metal(im,[(x-16,123),(x,113),(x+16,123),(x+20,139),(x-21,139)],r)
    elif cell in (5,6): # helmet or crown
        if r==1:
            for x in (60,96,132):stud(im,x,98,r,4)
            metal(im,[(91,41),(100,41),(103,93),(96,105),(90,93)],r)
        elif r==2:
            metal(im,[(78,39),(96,26),(114,39),(108,86),(96,104),(84,86)],r)
        else:
            for x,k in ((50,-1),(142,1)):
                wing(im,x,74,r,k,25+8*(r-3))
            metal(im,[(75,57),(96,22-4*(r-3)),(118,57),(108,85),(96,98),(84,85)],r)
            crystal(im,96,65,r,7+2*(r-3))
            if r>=4:
                for x,k in ((59,-1),(133,1)):metal(im,[(x-8,90),(x,81),(x+k*6,117),(x+k*17,132),(x-k*1,128)],r)
    elif cell in (13,14): # ring / setting
        if r==1:
            metal(im,[(65,55),(85,40),(106,40),(123,57),(106,75),(81,75)],r)
            crystal(im,94,58,r,10)
        elif r==2:
            metal(im,[(67,45),(97,33),(128,45),(131,72),(101,87),(70,70)],r)
            crystal(im,98,57,r,14)
            for x in (70,127):stud(im,x,57,r,4)
        else:
            x,y=96,58
            metal(im,[(x-20,y-12),(x,y-27),(x+22,y-12),(x+25,y+9),(x,y+26),(x-24,y+12)],r)
            for k in (-1,1):wing(im,x+k*16,y+5,r,k,15+4*(r-3))
            crystal(im,x,y,r,15+2*(r-3))
    elif cell==15: # pendant cut, setting and prongs
        if r==1:metal(im,[(77,89),(96,80),(115,89),(116,119),(96,134),(76,119)],r);crystal(im,96,107,r,13)
        elif r==2:metal(im,[(96,70),(120,96),(115,126),(96,148),(76,126),(72,96)],r);crystal(im,96,110,r,17)
        else:
            for k in (-1,1):wing(im,96+k*18,106,r,k,21+8*(r-3))
            metal(im,[(96,68-4*(r-3)),(119,87),(125,111),(115,133),(96,151+3*(r-3)),(77,133),(67,111),(73,87)],r)
            crystal(im,96,109,r,20+3*(r-3))
            if r>=4:stud(im,96,150,r,5)
    elif cell in (0,1): # original sword / greatsword affinity
        if r==1:metal(im,[(46,126),(61,108),(68,119),(51,137)],r)
        elif r==2:metal(im,[(49,119),(66,101),(77,111),(95,111),(86,121),(67,125),(57,138)],r)
        else:
            # guard stays integral to the existing diagonal blade; stronger
            # forging grows a ridge/point on the blade near the upper third.
            metal(im,[(47,123),(59,106),(53,92),(73,103),(93,93),(86,111),(97,121),(74,120),(66,137)],r)
            metal(im,[(98,83),(129,46),(151,27),(143,48),(133,67),(120,76)],r)
            if r>=4:metal(im,[(109,72),(145,27),(158,19),(149,38),(147,57),(127,67)],r)
            crystal(im,72,112,r,5+1.4*(r-3))
    elif cell==2: # actual bow, not replaced with a blade
        if r==1:
            for x,y in ((54,104),(104,59)):metal(im,[(x-5,y-4),(x+6,y-8),(x+7,y+1),(x-4,y+6)],r)
        elif r==2:
            metal(im,[(47,111),(63,88),(69,72),(70,92),(57,114)],r)
            metal(im,[(100,68),(123,52),(145,41),(131,57),(118,69)],r)
        else:
            wing(im,47,114,r,-1,18+5*(r-3));wing(im,120,59,r,1,18+5*(r-3));crystal(im,61,93,r,5+1.2*(r-3))
    elif cell==3: # staff, crystal head and collar
        if r==1:metal(im,[(107,69),(118,53),(126,62),(114,79)],r)
        elif r==2:metal(im,[(115,49),(137,22),(157,21),(149,48),(133,65)],r);crystal(im,140,38,r,13)
        else:
            for k in (-1,1):wing(im,130+k*11,45,r,k,16+5*(r-3))
            metal(im,[(133,63),(116,39),(137,13),(164,23),(160,49)],r);crystal(im,141,37,r,13+2*(r-3))
    elif cell==4: # paired daggers
        if r==1:
            for x,y in ((67,70),(123,68)):metal(im,[(x-8,y-5),(x+8,y-5),(x+5,y+5),(x-5,y+5)],r)
        elif r==2:
            for x,k in ((63,-1),(129,1)):metal(im,[(x-10,66),(x,54),(x+10,66),(x+k*12,83),(x-k*6,77)],r)
        else:
            for x,k in ((63,-1),(129,1)):
                wing(im,x,79,r,k,18+5*(r-3));crystal(im,x,74,r,5+1.1*(r-3))
                if r>=4:metal(im,[(x,88),(x-k*30,116),(x-k*44,141),(x-k*24,126),(x+k*5,98)],r)

def crop_variant(src,cell,r):
    col=cell%4;row=cell//4;w,h=src.size
    image=src.crop((w*col//4,h*row//4,w*(col+1)//4,h*(row+1)//4)).convert('RGB')
    # Alpha extraction only isolates the painted silhouette, retaining its
    # real fine textures. The old background is approximately constant.
    rgb=np.asarray(image).astype(float);bg=np.array(BG,float)
    diff=np.linalg.norm(rgb-bg,axis=2)
    alpha=np.clip((diff-8)/28,0,1)
    # Retain low-light painted material. A broad tone treatment maps actual
    # existing highlights/material detail instead of flattening to a tint.
    lum=(rgb[...,0]*.2126+rgb[...,1]*.7152+rgb[...,2]*.0722)
    warm=(rgb[...,0]>rgb[...,2]*1.17)&(rgb[...,1]>rgb[...,2]*1.02)
    dst=rgb*np.array(PAL[r]); gray=lum[...,None]*np.ones((1,1,3))
    if r<=2:
        mix=[.60,.36,.48][r];dst=dst*(1-mix)+gray*mix
        # Convert elaborate brass to ordinary iron on a common weapon, or
        # brushed nickel on rare steel without erasing engraving/texture.
        metal_t=np.array([(1.02,.92,.79),(.95,1.02,.88),(.85,.96,1.13)])[r]
        if cell in (0,1,2,3,4,5,6,8,10,12,14,15):dst=np.where(warm[...,None],(gray*metal_t)*(.74+.12*r),dst)
    elif r==3:
        dst=np.where(warm[...,None],gray*np.array((.97,.91,1.12)),dst*.94)
    elif r==5:
        dst=np.where(warm[...,None],dst, dst*.76+gray*np.array((.17,.055,.11)))
    rgba=np.dstack((np.clip(dst,0,255).astype('uint8'),(alpha*255).astype('uint8')))
    art=Image.fromarray(rgba,'RGBA');factor=[.77,.84,.9,.93,.97,.99][r]
    d=int(BIG*factor);art=art.resize((d,d),Image.Resampling.LANCZOS)
    im=Image.new('RGBA',(BIG,BIG),BG+(255,));im.alpha_composite(art,((BIG-d)//2,(BIG-d)//2))
    # Faint local backlight only for actual high rarities; painting is opaque.
    if r>=3:
        back=Image.new('RGBA',im.size);dd=ImageDraw.Draw(back);tone=GEMS[r]
        dd.ellipse((32*K,35*K,160*K,157*K),fill=tone+(25 if r==3 else 37,))
        base=Image.new('RGBA',im.size,BG+(255,));base.alpha_composite(back.filter(ImageFilter.GaussianBlur(25*K)))
        base.alpha_composite(art,((BIG-d)//2,(BIG-d)//2));im=base
    reinforce(im,cell,r)
    return im.convert('RGB').resize((S,S),Image.Resampling.LANCZOS)

def main():
    # The committed production atlas now includes hand-authored rarity cells.
    # Broad Beta7 reconstruction is useful only as an experimental scratch
    # reference. It must never silently erase approved painted equipment.
    parser=argparse.ArgumentParser(description="Build a legacy Beta7 atlas in a NEW scratch WebP outside the repository; production art is protected.")
    parser.add_argument("--output",required=True,type=Path,help="new .webp outside this repository (no overwrite)")
    args=parser.parse_args()
    supplied=args.output.expanduser().absolute()
    if supplied.is_symlink() or any(p.is_symlink() for p in supplied.parents):
        parser.error("scratch output must not use a symbolic link")
    output=supplied.resolve()
    if output==OUT.resolve() or output==ROOT or ROOT in output.parents:
        parser.error("scratch output must be outside the repository; committed atlas is protected")
    if output.suffix.lower()!='.webp' or not output.parent.is_dir() or output.exists():
        parser.error("output must be a NEW .webp in an existing scratch directory; no overwrite")
    src=Image.open(BASE).convert('RGB');atlas=Image.new('RGB',(16*S,6*S),BG)
    for r in range(6):
        for c in range(16):atlas.paste(crop_variant(src,c,r),(c*S,r*S))
    # Exclusive creation closes the race with a pre-existing regular file or
    # an unexpected final-component symlink after the initial validation.
    with output.open('xb') as scratch:
        atlas.save(scratch,'WEBP',quality=93,method=6)
    print(output,atlas.size,output.stat().st_size)
if __name__=='__main__':main()
