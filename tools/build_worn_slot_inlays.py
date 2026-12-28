"""Build sparse exact-source material inlays. No source pixels or silhouettes are edited.
Every panel is manually authored in worn_slot_panels.py, its alpha clipped to near-
opaque source and kept 2px away from the original weapon-only alpha. Six original
material structures are baked as compact, lossless patch atlases for native blits.
Run from any directory; generated source-pose IDs/dimensions must match at runtime.
Pass one or more family names to build a batch. Metadata merges previous batches.
"""
from pathlib import Path
import hashlib, json, sys
from PIL import Image, ImageDraw, ImageFilter
import numpy as np
from worn_slot_panels import PANELS, SUFFIXES
ROOT=Path(__file__).resolve().parents[1]
ASSETS=ROOT/'assets/art/generated'; OUT=ROOT/'assets/art/worn_slot'; OUT.mkdir(exist_ok=True)
DARK=np.array([(54,49,44),(48,57,43),(42,56,70),(55,40,67),(80,51,24),(70,23,34)],float)
MID=np.array([(118,105,87),(118,133,91),(111,155,185),(135,94,159),(183,138,63),(160,57,69)],float)
LIGHT=np.array([(186,169,143),(200,211,154),(212,235,246),(218,193,241),(255,220,136),(251,195,166)],float)
GEMS=np.array([(155,143,125),(169,200,112),(141,214,244),(214,154,245),(255,222,127),(250,75,97)],float)

def material(source, mask, points, slot, r):
    rgb=source[...,:3].astype(float); h,w=mask.shape; yy,xx=np.mgrid[0:h,0:w]
    p=np.asarray(points,float); center=p.mean(axis=0); major=np.linalg.eigh(np.cov(p.T))[1][:,-1]
    if major[1]<0:major=-major
    minor=np.array([-major[1],major[0]])
    v=(xx-center[0])*major[0]+(yy-center[1])*major[1]; u=(xx-center[0])*minor[0]+(yy-center[1])*minor[1]
    pv=(p-center)@major; pu=(p-center)@minor; v=(v-pv.min())/max(1,np.ptp(pv));u=(u-pu.min())/max(1,np.ptp(pu))
    # Keep original sculpted light and shadow, rather than a flat sticker.
    lum=rgb@np.array([.24,.65,.11])/255
    t=np.clip(lum*.92+.04+.06*np.sin((u+v*.45)*np.pi*4),0,1)
    colored=DARK[r]+np.clip(t*2,0,1)[...,None]*(MID[r]-DARK[r])+np.clip(t*2-1,0,1)[...,None]*(LIGHT[r]-MID[r])
    alpha=[.24,.38,.44,.49,.53,.57][r]*mask
    def band(z,at,width):return np.clip(1-np.abs(z-at)/width,0,1)
    def paint(feature, color, strength):
        nonlocal colored,alpha
        f=np.clip(feature*strength,0,1)*mask/255
        colored=colored*(1-f[...,None])+color*f[...,None]
        alpha=np.maximum(alpha,f*255)
    medial=(u>.18)&(u<.82)&(v>.12)&(v<.88)
    edge=(u>.10)&(u<.90)&(v>.09)&(v<.91)
    def oval(cx,cy,rx,ry):return np.clip(1-((u-cx)/rx)**2-((v-cy)/ry)**2,0,1)
    if r==0: # simple stitch seam and worn material
        paint(band(u,.28,.035)*(v>.12)*(v<.86)*(np.sin(v*18*np.pi)>.08),LIGHT[r],.46)
    elif r==1: # reinforced leather: twin raised piping and rivets
        paint((band(u,.22,.038)+band(u,.78,.038))*edge,LIGHT[r],.70)
        for q in (.27,.52,.76):paint(oval(.50,q,.09,.04),GEMS[r],.85)
    elif r==2: # articulated blue steel lamellae; real beveled ribs
        for q in (.26,.50,.74):
            groove=v-.09*(1-np.abs(u-.5)*2)
            paint(band(groove,q+.035,.043)*medial,DARK[r],.78)
            paint(band(groove,q,.033)*medial,LIGHT[r],.88)
        paint((band(u,.24,.035)+band(u,.76,.035))*edge,LIGHT[r],.68)
    elif r==3: # violet alloy, two pointed engraved escutcheons
        for cy in (.34,.68):
            shape=np.abs((u-.5)/.30)+np.abs((v-cy)/.17)
            paint(band(shape,1,.17)*edge,DARK[r],.80);paint(band(shape,.84,.12)*edge,LIGHT[r],.94)
            paint(np.clip(1-shape*2,0,1),GEMS[r],.92)
        paint(band(u,.16,.03)*edge,LIGHT[r],.72)
    elif r==4: # raised gilt tracery with central medallion and paired curls
        diamond=np.abs((u-.5)/.29)+np.abs((v-.5)/.23)
        paint(band(diamond,1.08,.16)*edge,DARK[r],.83);paint(band(diamond,.86,.14)*edge,LIGHT[r],1)
        paint(np.clip(1-diamond*1.7,0,1),GEMS[r],.96)
        for s in (-1,1):
            curve=.5+s*(.21+.10*np.sin((v-.11)*np.pi*3.1))
            paint(band(u-curve,0,.043)*edge,LIGHT[r],.93)
        for q in (.19,.81):paint(oval(.50,q,.085,.043),GEMS[r],.96)
    else: # crimson mythic: black segmented alloy; nested facets / ember crystal
        fac=np.abs((u-.5)/.31)+np.abs((v-.5)/.30)
        paint(np.clip(1-fac*.68,0,1),DARK[r],.86)
        for off in (.29,.51,.73):
            q=v-.16*(1-np.abs(u-.5)*2)
            paint(band(q,off+.044,.045)*medial,DARK[r],.94)
            paint(band(q,off,.040)*medial,LIGHT[r],.98)
        paint(band(fac,.87,.13)*edge,LIGHT[r],.93)
        crystal=np.abs((u-.5)/.16)+np.abs((v-.49)/.20)
        paint(np.clip(1-crystal*.80,0,1),GEMS[r],1)
        paint((band(u,.20,.035)+band(u,.80,.035))*edge,GEMS[r],.77)
    # Native masked blit copies exact source alpha instead of growing it.
    mix=np.minimum(alpha,mask)/255
    final=rgb*(1-mix[...,None])+colored*mix[...,None]
    arr=np.dstack((np.clip(np.rint(final),0,255),np.where(mask>0,source[...,3],0))).astype('uint8')
    arr[arr[...,3]==0]=0
    return Image.fromarray(arr,'RGBA')

manifest=OUT/'source_proofs.json'; proofs=json.loads(manifest.read_text()) if manifest.exists() else {}
DATA={n:row['layout'] for n,row in proofs.items()};coverage=[]
families=sys.argv[1:] or list(PANELS)
for family in families:
    rows=PANELS[family]; cls=family.replace('_attack',''); attack=family.endswith('_attack'); gw,gh=(310,260) if attack and cls=='berserker' else (230,345)
    W,H=gw+10,gh+26;out=Image.new('RGB',(W*4,H*2),'#282d38'); d=ImageDraw.Draw(out)
    for tier,row in enumerate(rows):
        name='hero_'+cls+SUFFIXES[tier]+('_attack' if attack else '')
        srcpath=ASSETS/(name+'.png'); weaponpath=ASSETS/(name+'_weapon_mask.png')
        source=Image.open(srcpath).convert('RGBA'); sw,sh=source.size; src=np.array(source)
        weapon=Image.open(weaponpath).convert('RGBA').getchannel('A'); assert weapon.size==source.size
        excluded=np.array(weapon.point(lambda n:255 if n else 0).filter(ImageFilter.MaxFilter(5)))>0
        safe=(src[...,3]>=245)&~excluded; claimed=np.zeros((sh,sw),bool)
        patches=[]; debug=Image.new('RGBA',source.size); dcolor=[(224,190,103),(65,209,198),(192,133,237),(230,109,120)]
        slots=row.split('|'); assert len(slots)==4
        for slot,raw in enumerate(slots):
            for panel in raw.split(';'):
                if not panel:continue
                points=[tuple(map(int,p.split(','))) for p in panel.split()]
                if slot==0:
                    # Fitted headband/circlet across upper hair only, not face.
                    p=np.asarray(points,float); q=(p[2]+p[3])*.5; c=p.mean(axis=0)
                    points=[p[0],p[1],p[2],q,q*.72+c*.28,p[2]*.72+c*.28,p[1]*.72+c*.28,p[0]*.78+c*.22]
                points=[(round(x*sw/gw),round(y*sh/gh)) for x,y in points]
                x0=max(0,min(x for x,y in points)); y0=max(0,min(y for x,y in points)); x1=min(sw,max(x for x,y in points)+1);y1=min(sh,max(y for x,y in points)+1)
                local=[(x-x0,y-y0) for x,y in points]; w,h=x1-x0,y1-y0
                m=Image.new('L',(w,h));ImageDraw.Draw(m).polygon(local,fill=255);hard=np.array(m)>0
                mask=np.array(m.filter(ImageFilter.GaussianBlur(.9))).copy(); valid=safe[y0:y1,x0:x1]&~claimed[y0:y1,x0:x1]&hard
                mask[~valid]=0; claimed[y0:y1,x0:x1]|=mask>0
                if np.count_nonzero(mask)<24:continue
                rgba=src[y0:y1,x0:x1,:];variants=[material(rgba,mask,local,slot,r) for r in range(6)]
                # Validate exact alpha, identical mask and all six distinct interiors.
                variant_arrays=[np.asarray(z) for z in variants]
                for z in variant_arrays:assert np.array_equal(z[...,3][mask>0],rgba[...,3][mask>0]) and not np.any(z[...,3][mask==0])
                assert len({hashlib.sha256(z.tobytes()).digest() for z in variant_arrays})==6
                coverage.append((name,slot,np.count_nonzero(mask),int(hard.sum())))
                patches.append((slot,x0,y0,w,h,variants))
                dbg=Image.new('RGBA',(w,h),dcolor[slot]+(255,));dbg.putalpha(Image.fromarray((mask*.58).astype('uint8'),'L'));debug.alpha_composite(dbg,(x0,y0))
        assert set(p[0] for p in patches)=={0,1,2,3}, (name,'empty slot')
        aw=max(p[3]*6 for p in patches); ah=sum(p[4] for p in patches);assert aw<=8192 and ah<=8192
        atlas=Image.new('RGBA',(aw,ah)); at_y=0; index=[]
        for slot,x,y,w,h,variants in patches:
            index.append([slot,x,y,w,h,at_y])
            for rank,img in enumerate(variants):atlas.paste(img,(rank*w,at_y))
            at_y+=h
        path=OUT/(name+'.webp');atlas.save(path,lossless=True,quality=80,method=4,exact=True)
        assert atlas.tobytes()==Image.open(path).convert('RGBA').tobytes(),name
        DATA[name]=[[sw,sh],[aw,ah],index]
        proofs[name]={'source_sha256':hashlib.sha256(srcpath.read_bytes()).hexdigest(),'weapon_sha256':hashlib.sha256(weaponpath.read_bytes()).hexdigest(),'atlas_sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'layout':DATA[name]}
        source.alpha_composite(debug);x=tier%4*W;y=tier//4*H
        tile=Image.new('RGBA',(gw,gh),'#343b46');tile.alpha_composite(source.resize((gw,gh),Image.Resampling.LANCZOS));out.paste(tile.convert('RGB'),(x,y+20));d.text((x+3,y+3),name,fill='#ffffff')
        print(name,len(patches),(aw,ah),sum(a for n,s,a,b in coverage if n==name),flush=True)
        # Save metadata incrementally so an interrupted family does not erase work.
        manifest.write_text(json.dumps(proofs,sort_keys=True,indent=2)+'\n')
    out.save(ROOT.parent/('b8-04-'+family+'-actual-masks.png'))
with (ROOT/'scripts/worn_slot_panels.gd').open('w') as f:
    f.write('extends RefCounted\n## Generated by tools/build_worn_slot_inlays.py from original hand-plotted source panels.\n## Source dimensions, atlas dimensions, then [slot,x,y,w,h,atlas_y]. Six variants per patch row.\nconst DATA:Dictionary={\n')
    for k,v in sorted(DATA.items()):f.write(f'\t"{k}":{json.dumps(v,separators=(",",":"))},\n')
    f.write('}\n')
print('coverage',len(DATA),'total sources, this batch',len(coverage),'patches',sum(p[2] for p in coverage),'safe pixels',sum(p[3] for p in coverage),'authored polygon pixels')
