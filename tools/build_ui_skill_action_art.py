"""Representative native skill-action art from approved original paintings.

The five basic attacks use neutral original B6 weapon silhouettes, never an
actual equipped item's rarity. Two Archer action glyphs use only extracted
shaft/head pixels of the existing approved novice attack arrow and its exact
weapon mask: the aim target and triple-arrow layout are communicative icons,
not replacements for any combat projectile, animation, gear, or skill rule.
"""
from pathlib import Path
import hashlib,json
from PIL import Image,ImageDraw
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
DIR=ROOT/'assets/art/generated'
BASE=DIR/'b6_ui_equipment_atlas.png'
ARCHER=DIR/'hero_archer_novice_attack.png'
MASK=DIR/'hero_archer_novice_attack_weapon_mask.png'
STEEL=DIR/'b12_ui_forged_steel_tile.png'
EXPECTED={BASE.name:'b3c3aca9189697b78ec951e1b6bdd39a7cfdace3',ARCHER.name:'a27d16cee74bfe34088e4e72788f722110561b87',MASK.name:'9c501454873f7aafe635ffae832802c2dcf39ec7',STEEL.name:'47446881f74aa911ce9f1ace2d49ec477d008c65'}
S=192
CLASSES=['warrior','berserker','archer','mage','assassin']
ARROW_POLYGON=[(436,440),(456,438),(482,443),(508,450),(947,450),(953,442),(990,453),(953,463),(947,457),(508,457),(483,464),(455,467),(436,465)]
ARROW_RECT=(431,432,994,471)

def sha256(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def blob(p):
    z=p.read_bytes();return hashlib.sha1(f'blob {len(z)}\0'.encode()+z).hexdigest()

def plate(steel):
    # Full tile is neutral: no green/blue/purple/gold/red equipment rarity rim.
    layer=Image.new('RGBA',(S,S),(15,26,35,255));layer.alpha_composite(steel.convert('RGBA').resize((S,S),Image.Resampling.LANCZOS))
    a=np.array(layer);yy,xx=np.mgrid[0:S,0:S];d=np.sqrt(((xx-95.5)/96)**2+((yy-95.5)/96)**2)
    a[...,:3]=(a[...,:3]*np.clip(1.05-.24*d,.70,1.05)[...,None]).astype(np.uint8)
    out=Image.fromarray(a,'RGBA');draw=ImageDraw.Draw(out)
    draw.rounded_rectangle((2,2,S-3,S-3),radius=10,outline=(10,15,20,255),width=3)
    draw.rounded_rectangle((5,5,S-6,S-6),radius=8,outline=(93,111,113,255),width=2)
    for x,y,dx,dy in [(6,6,1,1),(S-7,6,-1,1),(6,S-7,1,-1),(S-7,S-7,-1,-1)]:
        draw.line([(x,y+dy*14),(x,y),(x+dx*14,y)],fill=(142,151,145,255),width=3)
    return out

def basic(src,steel,col):
    w,h=src.size;x,y=col%4,col//4
    bounds=(w*x//4,h*y//4,w*(x+1)//4,h*(y+1)//4)
    tile=src.crop(bounds).convert('RGB');a=np.array(tile).astype(np.float32)
    edge=np.concatenate((a[:7].reshape(-1,3),a[-7:].reshape(-1,3),a[:,:7].reshape(-1,3),a[:,-7:].reshape(-1,3)))
    bg=np.median(edge,axis=0);diff=np.linalg.norm(a-bg,axis=2)
    # Source opaque matte is approximately constant; remove only low-delta
    # background pixels and retain painted mid/highlights and fine outlines.
    alpha=np.clip((diff-7)/19,0,1);alpha[diff<8]=0
    obj=Image.fromarray(np.dstack((a.astype(np.uint8),(alpha*255).astype(np.uint8))),'RGBA')
    bb=obj.getchannel('A').point(lambda p:255 if p>30 else 0).getbbox();assert bb
    obj=obj.crop((max(0,bb[0]-2),max(0,bb[1]-2),min(obj.width,bb[2]+2),min(obj.height,bb[3]+2)))
    obj.thumbnail((170,170),Image.Resampling.LANCZOS)
    assert min(obj.size)>70
    out=plate(steel);out.alpha_composite(obj,((S-obj.width)//2,(S-obj.height)//2))
    return out,{'source_cell':col,'source_bounds_xyxy':bounds,'source_foreground_crop':bb,'fitted_dimensions':list(obj.size)}

def actual_arrow():
    src=Image.open(ARCHER).convert('RGBA').crop(ARROW_RECT)
    mask=Image.open(MASK).getchannel('A').crop(ARROW_RECT)
    polygon=Image.new('L',src.size);x,y=ARROW_RECT[:2]
    ImageDraw.Draw(polygon).polygon([(px-x,py-y) for px,py in ARROW_POLYGON],fill=255)
    alpha=np.minimum(np.minimum(np.array(src.getchannel('A')),np.array(mask)),np.array(polygon));alpha[alpha<=12]=0
    src.putalpha(Image.fromarray(alpha,'L'));bbox=src.getbbox();assert bbox
    obj=src.crop(bbox);assert obj.width>400 and obj.height<=25
    # Existing mask selects shaft+head only, not the obscured fletching. Do
    # not reconstruct it. For tiny pictograms shorten the long shaft while
    # keeping the painted head relatively broad, so the real arrow is clear.
    head_start=946-ARROW_RECT[0]-bbox[0]
    shaft=obj.crop((0,0,head_start,obj.height)).resize((107,33),Image.Resampling.LANCZOS)
    head=obj.crop((head_start,0,obj.width,obj.height)).resize((41,33),Image.Resampling.LANCZOS)
    out=Image.new('RGBA',(148,33));out.alpha_composite(shaft,(0,0));out.alpha_composite(head,(107,0))
    return out,{'source_crop_xyxy':ARROW_RECT,'mask_intersection_bbox':bbox,'polygon_xy':ARROW_POLYGON,'retained_nonzero_pixels':int(np.count_nonzero(alpha)), 'source_arrow_not_reconstructed':True}

def aim(steel,arrow):
    out=plate(steel);d=ImageDraw.Draw(out)
    # Semantic target, not a decorative quality badge or actual target lock.
    cx,cy=137,58;r=41;muted=(92,172,174,255);light=(169,226,223,255)
    d.ellipse((cx-r,cy-r,cx+r,cy+r),outline=muted,width=4)
    d.ellipse((cx-22,cy-22,cx+22,cy+22),outline=light,width=3)
    for dx,dy in [(1,0),(-1,0),(0,1),(0,-1)]:
        d.line([(cx+dx*26,cy+dy*26),(cx+dx*46,cy+dy*46)],fill=light,width=3)
    a=arrow.rotate(36,Image.Resampling.BICUBIC,expand=True)
    out.alpha_composite(a,(6,40))
    return out

def volley(steel,arrow):
    out=plate(steel)
    # Three distinct existing arrow silhouettes, illustrative multiple hits;
    # not three guaranteed projectiles or a count of actual combat targets.
    a=arrow.resize((140,30),Image.Resampling.LANCZOS).rotate(32,Image.Resampling.BICUBIC,expand=True)
    for x,y in [(3,8),(18,39),(33,70)]:out.alpha_composite(a,(x,y))
    return out

def main():
    files=(BASE,ARCHER,MASK,STEEL)
    for p in files:
        if blob(p)!=EXPECTED[p.name]:raise SystemExit(f'Approved source changed: {p.name}; re-audit exact crop')
    src=Image.open(BASE);steel=Image.open(STEEL);assert src.size==(1254,1254) and steel.size==(128,128)
    cells=[];mapping=[]
    for idx,cls in enumerate(CLASSES):
        icon,proof=basic(src,steel,idx);cells.append(icon);mapping.append({'column':idx,'class':cls,'action':'basic',**proof})
    arrow,arrow_proof=actual_arrow()
    cells.extend([aim(steel,arrow),volley(steel,arrow)])
    mapping.extend([{'column':5,'class':'archer','action':'primary','composition':'actual arrow segment + semantic aim target'},{'column':6,'class':'archer','action':'utility','composition':'three actual arrow segment silhouettes'}])
    atlas=Image.new('RGB',(len(cells)*S,S))
    for col,im in enumerate(cells):atlas.paste(im.convert('RGB'),(col*S,0))
    output=DIR/'b12_ui_skill_actions.webp';atlas.save(output,'WEBP',lossless=True,quality=80,method=6,exact=True)
    assert np.array_equal(np.array(atlas),np.array(Image.open(output).convert('RGB')))
    report={'manual_derivative':True,'source_files':[{'file':str(p.relative_to(ROOT)),'git_blob':blob(p),'sha256':sha256(p)} for p in files], 'arrow_proof':arrow_proof,'atlas':str(output.relative_to(ROOT)),'atlas_dimensions':list(atlas.size),'cell_size':S,'sha256':sha256(output),'bytes':output.stat().st_size,'mapping':mapping,'native_role':'representative legal action art only; not equipment rarity, skill state, projectile, combat rule, or damage'}
    (ROOT/'assets/art/source/b12_ui_skill_actions.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report,indent=2))
if __name__=='__main__':main()
