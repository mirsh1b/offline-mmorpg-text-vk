from PIL import Image, ImageDraw, ImageFilter, ImageFont
import numpy as np, math
from scipy.ndimage import distance_transform_edt, gaussian_filter
from pathlib import Path
from functools import lru_cache

ROOT=Path(__file__).resolve().parents[1]
SRC=ROOT/'assets/art/generated'
S=2
rng=np.random.default_rng(20261226)

def rgba(src):return Image.open(SRC/(src+'.png')).convert('RGBA')
def scale(p):return tuple(round(z*S) for z in p)
def bez(a,b,c,d,n=20):
 return [tuple((1-t)**3*a[i]+3*(1-t)**2*t*b[i]+3*(1-t)*t*t*c[i]+t*t*t*d[i] for i in (0,1)) for t in np.linspace(0,1,n)]
def path(start,*segments):
 p=[start]
 for seg in segments:
  if len(seg)==2 and isinstance(seg[0],(int,float)):p.append(seg)
  else:p+=bez(p[-1],*seg)[1:]
 return p
def lerp(c0,c1,t):return np.array(c0)[None,None,:]*(1-t[...,None])+np.array(c1)[None,None,:]*t[...,None]
def trim(im,pad=24):
 # Existing project illustrations contain near-zero-alpha chroma fringe. Trim only
 # that visibly stray fringe and retain antialias, not opaque painted content.
 aa=np.asarray(im.getchannel('A')).copy()
 aa[aa<15]=0
 im.putalpha(Image.fromarray(aa,'L'))
 box=im.getchannel('A').getbbox()
 if box is None:return im
 c=im.crop(box);out=Image.new('RGBA',(c.width+pad*2,c.height+pad*2));out.alpha_composite(c,(pad,pad))
 # Weapon mask is cropped/padded by the source body rectangle, never its own.
 if hasattr(im,'_weapon_mask'):
  m=im._weapon_mask.crop(box);dst=Image.new('L',out.size);dst.paste(m,(pad,pad));out._weapon_mask=dst
 if hasattr(im,'_body_anchor'):
  bx,top,feet,hx=im._body_anchor;out._body_anchor=(bx-box[0]+pad,top-box[1]+pad,feet-box[1]+pad,hx-box[0]+pad)
 return out
def shift(points,dx,dy):return [(x+dx,y+dy) for x,y in points]
def poly_mask(size,pts,feather=0):
 im=Image.new('L',size)
 ImageDraw.Draw(im).polygon([scale(p) for p in pts],fill=255)
 return im.filter(ImageFilter.GaussianBlur(feather*S)) if feather else im
def mark_weapon(canvas,points):
 # Only actual weapon silhouette, supplied at creation time. No character
 # body, shield, detached emission, glove or aura is included.
 if not hasattr(canvas,'_weapon_mask'):canvas._weapon_mask=Image.new('L',canvas.size)
 ImageDraw.Draw(canvas._weapon_mask).polygon([scale(p) for p in points],fill=255)
def mark_body(canvas,cls,ox,oy):
 # Source elite figure coordinates from the game's actual production heads and
 # boot soles. Armor crest, staff and wings never redefine body scale.
 coords={'warrior':(275,31,988,292),'assassin':(368,55,983,390),'mage':(381,65,1011,400)}
 bx,top,feet,hx=coords[cls]
 canvas._body_anchor=((bx+ox)*S,(top+oy)*S,(feet+oy)*S,(hx+ox)*S)
def place(target,source,x,y):
 xy=(round(x*S),round(y*S));target.alpha_composite(source,xy)
 if hasattr(source,'_weapon_mask'):
  if not hasattr(target,'_weapon_mask'):target._weapon_mask=Image.new('L',target.size)
  target._weapon_mask.paste(source._weapon_mask,xy)
 if hasattr(source,'_body_anchor'):
  bx,top,feet,hx=source._body_anchor;target._body_anchor=(bx+xy[0],top+xy[1],feet+xy[1],hx+xy[0])
def original(name,f=1):
 im=rgba(name)
 return im.resize((round(im.width*S*f),round(im.height*S*f)),Image.Resampling.LANCZOS)
def cut(name,points,feather=.65,source=None):
 im=source.copy() if source is not None else original(name)
 m=poly_mask(im.size,points,feather)
 aa=np.asarray(im.getchannel('A')).astype(float)*np.asarray(m)/255
 im.putalpha(Image.fromarray(aa.astype('uint8'),'L'))
 bbox=im.getchannel('A').getbbox()
 return im.crop(bbox), (bbox[0]/S,bbox[1]/S)
def remove(im,points,feather=.65):
 m=poly_mask(im.size,points,feather)
 a=np.asarray(im.getchannel('A')).astype(float)*(1-np.asarray(m)/255)
 im.putalpha(Image.fromarray(a.astype('uint8'),'L'))
 return im
def graded(im,style):
 a=np.array(im,dtype=np.float32); rgb=a[:,:,:3]; r,g,b=rgb.transpose(2,0,1)
 maxc=np.max(rgb,2); minc=np.min(rgb,2); lum=(r*.2126+g*.7152+b*.0722)/255
 mask=np.clip((b-r+14)/40,0,1)*np.clip((b-g+18)/45,0,1)*np.clip((maxc-minc)/25,0,1)
 if style=='ember':
  # Transform purple cloth, not the original browns/cool highlight metal textures.
  cloth=np.maximum(np.clip((r-g-3)/25,0,1)*np.clip((b-g-2)/23,0,1),np.clip((b-r+11)/40,0,1)*np.clip((g-r+3)/30,0,1))
  t=np.stack([r*1.14+15,g*.72+6,b*.67+2],2)
  rgb=rgb*(1-cloth[...,None]*.93)+t*cloth[...,None]*.93
  rgb=rgb*.89+np.array([12,5,0])
 elif style=='astral':
  # Existing steel is cooled in shadow while preserving gold relief and skin tone.
  steel=np.clip((g-r+16)/30,0,1)*np.clip((b-r+14)/32,0,1)*np.clip((100-(maxc-minc))/70,0,1)
  t=np.stack([r*.66+8,g*.76+12,b*.98+17],2)
  rgb=rgb*(1-steel[...,None]*.65)+t*steel[...,None]*.65
 a[:,:,:3]=np.clip(rgb,0,255);return Image.fromarray(a.astype('uint8'),'RGBA')

# Hand-painted-looking material shader. Shape-specific distance-to-edge relief, one glancing
# key light, multiscale brush grain, irregular dark creases and raised borders.
# All paths below are manually authored; no model, downloaded texture or API.
STEELS={
 'night':((16,22,35),(63,74,101),(172,187,209)),
 'pearl':((53,57,76),(126,140,159),(238,234,222)),
 'bronze':((37,23,20),(105,73,54),(205,155,96)),
 'obsidian':((18,15,20),(70,56,63),(164,136,127)),
 'gold':((76,40,23),(170,117,57),(255,225,155)),
 'teal':((9,29,39),(36,85,101),(146,216,222)),
 'ruby':((46,11,22),(108,28,47),(231,91,74)),
 'violet':((22,20,47),(75,51,110),(170,136,207)),
 'leather':((21,16,15),(78,55,43),(143,105,73)),
}
def mat(canvas,pts,mat='night',edge='gold',bevel=2.7,angle=-35,seed=1,texture=1.0,alpha=1.0,iris=False):
 pts=[(float(x),float(y)) for x,y in pts]
 xx=[x for x,y in pts]; yy=[y for x,y in pts]
 bounds=(max(0,int(min(xx)*S)-4),max(0,int(min(yy)*S)-4),min(canvas.width,int(max(xx)*S)+5),min(canvas.height,int(max(yy)*S)+5))
 x0,y0,x1,y1=bounds; w,h=x1-x0,y1-y0
 if w<=0 or h<=0:return
 m=Image.new('L',(w,h))
 d=ImageDraw.Draw(m);d.polygon([(round(x*S-x0),round(y*S-y0)) for x,y in pts],fill=255)
 ma=np.array(m)>0
 if not np.any(ma):return
 dist=distance_transform_edt(ma)/S
 # softened perimeter and natural relief across the panel
 Y,X=np.mgrid[0:h,0:w]; u=(X/max(w-1,1)*2-1); v=(Y/max(h-1,1)*2-1)
 ang=math.radians(angle); light=u*math.cos(ang)+v*math.sin(ang)
 # Band-shaped polished reflection and subdued secondary dark band
 spec=np.exp(-((light+.22)/.23)**2); soft=np.exp(-((light-.53)/.29)**2)
 rr=np.random.default_rng(seed)
 fine=rr.standard_normal((h,w))
 brush=gaussian_filter(fine,(.7,1.8))*.8
 coarse=gaussian_filter(rr.standard_normal((h,w)),4)*1.5
 band=.44-.28*light+.32*spec-.13*soft + .08*np.sin(u*4.8+v*1.8)
 # Re-render local reflectivity from hand-painted metal pixels in our own source.
 sources=[('hero_warrior',(265,232,335,286)),('hero_warrior',(109,354,141,414)),
          ('hero_assassin',(365,291,426,345)),('enemy_undead',(229,90,286,136)),
          ('hero_warrior',(142,747,177,805)),('hero_mage',(377,235,422,287))]
 source_name,source_crop=sources[seed%len(sources)]
 source_patch=rgba(source_name).crop(source_crop).convert('L').resize((w,h),Image.Resampling.BICUBIC)
 painted=(np.asarray(source_patch,dtype=float)/255-.43)
 band+=texture*((brush+coarse)*.016+painted*.30)
 relief_factor=np.clip(dist/max(bevel*2,.1),0,1)
 band=band*.93 + .07*relief_factor
 lo,mid,hi=STEELS[mat]
 rgb=lerp(lo,mid,np.clip(band*1.62,0,1))
 rgb=rgb*(1-np.clip((band-.48)*1.8,0,1)[...,None])+np.array(hi)[None,None,:]*np.clip((band-.48)*1.8,0,1)[...,None]
 # crisp dark engraver's line, bevel with light concentrated above-left.
 edge_dark=np.clip((1.45-dist)/1.45,0,1)*.93
 rgb=rgb*(1-edge_dark[...,None])+np.array([10,11,14])[None,None,:]*edge_dark[...,None]
 if edge and bevel:
  halo=np.exp(-((dist-bevel*.7)/max(bevel*.4,.65))**2)*np.clip((dist-.7)/.6,0,1)
  # variation along perimeter hand-engraved warm metal
  intensity=np.clip(.54-.31*light+.16*spec+.06*np.sin(10*u+7*v),0,1)
  e0,e1,e2=STEELS[edge]
  rim=lerp(e0,e1,np.clip(intensity*1.5,0,1))
  rim=rim*(1-np.clip((intensity-.35)*1.4,0,1)[...,None])+np.array(e2)[None,None,:]*np.clip((intensity-.35)*1.4,0,1)[...,None]
  rgb=rgb*(1-halo[...,None]*.96)+rim*halo[...,None]*.96
 # Contour-specific directional edge normal: the upper/left bevel catches
 # the same light as the old painted armor; opposite edge folds into shadow.
 gy,gx=np.gradient(dist) if h>1 and w>1 else (np.zeros_like(dist),np.zeros_like(dist))
 norm=np.sqrt(gx*gx+gy*gy)+1e-5
 n=(gx*.70+gy*.70)/norm
 rim=np.exp(-((dist-max(1.0,bevel*1.05))/max(.9,bevel*.75))**2)*np.clip((dist-.45)/1.3,0,1)
 gloss=np.clip(n,0,1)*rim*.30
 dark=np.clip(-n,0,1)*rim*.34
 rgb=rgb*(1-gloss[...,None])+np.array(hi)[None,None,:]*gloss[...,None]
 rgb=rgb*(1-dark[...,None])+np.array(lo)[None,None,:]*dark[...,None]
 # Contact shadow only on underlying visible pixels: not a halo outside hero,
 # but a softly occluded plate/fabric seam. This keeps additions anchored.
 under=np.asarray(canvas.crop((x0,y0,x1,y1)).getchannel('A'),dtype=float)/255
 shadowm=np.asarray(m.filter(ImageFilter.GaussianBlur(2.6*S)),dtype=float)/255
 sh=np.zeros_like(shadowm);dy=min(h,round(1.6*S));dx=min(w,round(1.1*S))
 if h>dy and w>dx:sh[dy:,dx:]=shadowm[:h-dy,:w-dx]
 sh=sh*under*.55
 so=np.zeros((h,w,4),dtype=np.uint8);so[:,:,:3]=[16,13,16];so[:,:,3]=np.uint8(sh*255)
 canvas.alpha_composite(Image.fromarray(so,'RGBA'),(x0,y0))
 # Soft but crisp 2x supersampled edge; no off-silhouette opacity.
 msoft=np.array(m.filter(ImageFilter.GaussianBlur(.48*S)),np.float32)/255
 out=np.empty((h,w,4),dtype='uint8');out[:,:,:3]=np.uint8(np.clip(rgb,0,255));out[:,:,3]=np.uint8(msoft*255*alpha)
 canvas.alpha_composite(Image.fromarray(out,'RGBA'),(x0,y0))

def line(canvas,pts,col=(221,179,93),width=1.2,shadow=True):
 d=ImageDraw.Draw(canvas);p=[scale(t) for t in pts]
 if shadow:d.line([(x+S*.55,y+S*.9) for x,y in p],fill=(17,12,16,230),width=max(1,round((width+1.0)*S)),joint='curve')
 d.line(p,fill=(*col[:3],255),width=max(1,round(width*S)),joint='curve')
def ornament(c,pts,color=(225,190,115),width=1.0):line(c,pts,color,width)
def gem(canvas,x,y,rx,ry,col='teal',seed=2):
 # inlaid jewel with raised prongs and hard interior facets
 mat(canvas,[(x,y-ry-4),(x+rx+4,y),(x,y+ry+4),(x-rx-4,y)],'gold','gold',1.8,seed=seed)
 mat(canvas,[(x,y-ry),(x+rx,y),(x,y+ry),(x-rx,y)],col,None,1, -30,seed)
 d=ImageDraw.Draw(canvas)
 lum=STEELS[col][2]
 d.polygon([scale((x,y-ry+1)),scale((x-rx+1,y)),scale((x-1,y+ry*.28))],fill=(*lum,220))
 d.polygon([scale((x,y-ry+1)),scale((x+rx-1,y)),scale((x-1,y+ry*.28))],fill=(*STEELS[col][1],250))
 line(canvas,[(x-1,y-ry+2),(x-1,y+ry-2)],(252,239,214),.7,False)
def leaf(c,x,y,dx,dy,material='gold',seed=1):
 # a tapered cast-metal leaf with sculptural split
 nx,ny=-dy*.25,dx*.25
 p=path((x,y),((x+dx*.2+nx,y+dy*.2+ny),(x+dx*.7+nx,y+dy*.7+ny),(x+dx,y+dy)),((x+dx*.73-nx,y+dy*.73-ny),(x+dx*.22-nx,y+dy*.22-ny),(x,y)))
 mat(c,p,material,None,1.0,-32,seed)
 line(c,[(x,y),(x+dx*.9,y+dy*.9)],STEELS[material][2],.55,False)
def filigree(c,x,y,sx,sy,seed=1):
 # asymmetric vine filigree, tapering leaves and curled line; modeled after in-game art
 gold=(226,184,100)
 for flip in [-1,1]:
  P=lambda a,b:(x+a*sx*flip,y+b*sy)
  ornament(c,bez(P(0,0),P(16,-9),P(23,-32),P(8,-48)),gold,1.0)
  ornament(c,bez(P(8,-48),P(0,-39),P(13,-32),P(15,-40)),gold,.8)
  for n,(a,b,dx,dy) in enumerate([(6,-14,12,-4),(13,-25,-7,-13),(16,-32,10,-10),(10,-42,-4,-10)]):
   xx,yy=P(a,b); leaf(c,xx,yy,dx*sx*flip,dy*sy,'gold',seed+n)
def rivet(c,x,y,r=3,col=(237,195,112)):
 d=ImageDraw.Draw(c);d.ellipse(scale((x-r,y-r,x+r,y+r)),fill=(36,28,28,255))
 d.ellipse(scale((x-r+.6,y-r+.5,x+r-.4,y+r-.4)),fill=(149,103,54,255))
 d.ellipse(scale((x-r+.7,y-r+.7,x+.5,y+.5)),fill=(*col,255))
def mapped_piece(canvas,source,source_anchor,source_tip,target_anchor,target_tip,length_scale,width_scale,mask_points,style=None):
 # Directly sample genuine painted pixels along a newly re-proportioned component.
 # A local longitudinal/transverse coordinate transform preserves the original
 # brushwork, engravings and edge highlights while allowing unique forged shapes.
 im=original(source)
 if style:im=graded(im,style)
 m=poly_mask(im.size,mask_points,.35)
 a=np.asarray(im.getchannel('A')).astype(float)*np.asarray(m)/255
 im.putalpha(Image.fromarray(a.astype('uint8'),'L'))
 ds=np.array(source_tip)-source_anchor;ds=ds/np.linalg.norm(ds)
 dt=np.array(target_tip)-target_anchor;dt=dt/np.linalg.norm(dt)
 Vs=np.stack([ds,[ds[1],-ds[0]]],1)
 Vt=np.stack([dt,[dt[1],-dt[0]]],1)
 inverse=Vs@np.diag([1/length_scale,1/width_scale])@Vt.T
 trans=(np.array(source_anchor)-inverse@np.array(target_anchor))*S
 aff=(inverse[0,0],inverse[0,1],trans[0],inverse[1,0],inverse[1,1],trans[1])
 mapped=im.transform(canvas.size,Image.Transform.AFFINE,aff,Image.Resampling.BICUBIC)
 canvas.alpha_composite(mapped)

def sword(canvas,guard,tip,width,hilt,metal='night',jewel='teal',seed=10,grip=True,orn=True):
 # Each weapon is custom shaped and layered in an oriented sword coordinate space.
 gx,gy=guard;tx,ty=tip;dx,dy=tx-gx,ty-gy;L=math.hypot(dx,dy);ux,uy=dx/L,dy/L;vx,vy=uy,-ux
 def P(a,b):return (gx+ux*a+vx*b,gy+uy*a+vy*b)
 def pp(coords):return [P(*p) for p in coords]
 # extended handle below guard
 if grip:
  mat(canvas,pp([(-hilt-18,-width*.20),(-hilt-23,0),(-hilt-18,width*.20),(-hilt+1,width*.15),(-hilt+1,-width*.15)]),'gold','gold',1.0,seed=seed)
  mat(canvas,pp([(-hilt,-width*.12),(-11,-width*.12),(-11,width*.12),(-hilt,width*.12)]),'leather','bronze',1.0,seed=seed+1)
  for j in np.linspace(-hilt+5,-15,9):
   line(canvas,pp([(j,-width*.105),(j+6,width*.105)]),(187,137,81),1.6)
  # Actual leather/metal highlights from the game's gilded dark staff shaft
  # serve as grip material, enlarged for two hands and capped by a custom guard.
  shaft=[(229,365),(242,365),(255,502),(245,511),(236,493)]
  mapped_piece(canvas,'hero_mage',(236,367),(250,505),P(-hilt+6,0),P(-12,0),(hilt-18)/139.0,width*.20/11.0,shaft,'ember')
  pommel,loc=cut('hero_warrior',[(65,406),(75,397),(87,397),(96,406),(93,421),(82,432),(70,428),(64,419)],.4)
  pommel=pommel.resize(scale((width*.37,width*.39)),Image.Resampling.LANCZOS)
  q=P(-hilt-13,0);place(canvas,pommel,q[0]-pommel.width/(2*S),q[1]-pommel.height/(2*S))
 # blade exterior bladed shoulders expanded into flared ricasso and tapered point
 shape=pp([(0,-width*.24),(width*.36,-width*.54),(L*.24,-width*.46),(L*.62,-width*.40),(L*.88,-width*.21),(L,0),(L*.88,width*.21),(L*.62,width*.40),(L*.24,width*.46),(width*.36,width*.54),(0,width*.24)])
 mat(canvas,shape,'pearl',None,1.9,-28,seed+2)
 mark_weapon(canvas,shape)
 # main inner forged steel sides, silver cutting edge remains
 for side in (-1,1):
  side_pts=[(width*.22,0),(width*.52,side*width*.38),(L*.24,side*width*.33),(L*.62,side*width*.29),(L*.86,side*width*.14),(L*.97,0)]
  mat(canvas,pp(side_pts),metal,None,1.4, -48 if side>0 else 31,seed+4+side)
 # dark central fuller outlined with bright metallic filament
 mat(canvas,pp([(width*.32,0),(width*.73,-width*.13),(L*.60,-width*.075),(L*.86,0),(L*.60,width*.075),(width*.73,width*.13)]),'obsidian','gold',1.2,seed=seed+8)
 line(canvas,pp([(width*.25,0),(L*.70,0),(L*.86,0)]),(248,232,193),.9,False)
 if orn:
  # Narrow tapered gold inlay makes blade read as forged, not a lightsaber.
  for j in range(5):
   a=width*.95+j*(max(1,L*.51-width*.95)/5)
   for side in [-1,1]:
    ornament(canvas,pp([(a,0),(a+width*.11,side*width*.085),(a+width*.21,side*width*.045),(a+width*.35,0)]),(204,158,78),.8)
 # Keep the new local blade design, but integrate a hand-painted inlay from our
 # original weapon, retaining its individual gold etchings and irregular reflection.
 # Its transverse width is changed independently; custom outline remains broader.
 blade_mask=[(168,503),(182,511),(200,526),(211,539),(214,555),(235,589),(267,638),(307,704),(351,777),(383,854),(385,863),
  (368,852),(328,806),(285,751),(242,678),(207,624),(182,587),(160,568),(148,548),(144,533),(149,522),(168,503)]
 style='ember' if jewel=='ruby' else 'astral'
 mapped_piece(canvas,'hero_warrior',(168,515),(385,862),P(width*.20,0),tip,(L-width*.20)/409.2,width*.79/41.0,blade_mask,style)
 # sweeping forged crossguard, each quillon individually detailed
 guard_shape=[(-width*.09,-width*.82),(-width*.26,-width*.70),(-width*.20,-width*.52),(-width*.06,-width*.34),(-width*.26,0),(-width*.06,width*.34),(-width*.20,width*.52),(-width*.26,width*.70),(-width*.09,width*.82),(width*.18,width*.63),(width*.14,width*.32),(width*.31,0),(width*.14,-width*.32),(width*.18,-width*.63)]
 mat(canvas,pp(guard_shape),'gold','bronze',1.7,-50,seed+11)
 for side in [-1,1]:
  ornament(canvas,pp([(width*.12,side*width*.12),(width*.02,side*width*.42),(-width*.14,side*width*.62)]),(255,226,152),1.1)
 # The crossguard itself uses the actual elaborate relief of our painted item as
 # a raised center ornament and a different outer forged silhouette.
 if jewel=='ruby':
  guard_mask=[(184,282),(204,265),(220,258),(244,260),(257,279),(276,289),(266,305),(278,329),(260,343),(247,319),(223,316),(207,333),(196,314),(207,299),(184,282)]
  mapped_piece(canvas,'enemy_undead',(229,291),(539,419),P(0,0),tip,1.14,width*.97/61,guard_mask,'ember')
 else:
  guard_mask=[(118,496),(137,478),(161,474),(180,460),(195,454),(208,473),(215,489),(201,510),(173,507),(164,524),(150,529),(141,554),(120,558),(107,546),(117,523),(118,496)]
  mapped_piece(canvas,'hero_warrior',(158,502),(385,861),P(0,0),tip,1.05,width*.95/62,guard_mask,'astral')
 g=P(width*.13,0);gem(canvas,*g,width*.084,width*.121,jewel,seed+16)
 return P

def warp_piece(source,points,target_center,out_size=None,angle=0,mirror=False):
 part,_=cut('',points,.8,source)
 if out_size:part=part.resize(scale(out_size),Image.Resampling.LANCZOS)
 if mirror:part=part.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
 if angle:part=part.rotate(angle,Image.Resampling.BICUBIC,expand=True)
 x=target_center[0]-part.width/(2*S); y=target_center[1]-part.height/(2*S)
 return part,x,y

def warrior_astral():
 # Reference portrait and core armor are original Rubezh illustrations. This is a new
 # hand-authored celestial knight composite: new shoulder silhouette, weapon, shield fins,
 # forged ornamentation, articulated front plates and cloth crests.
 ox,oy=76,14
 c=Image.new('RGBA',scale((755,1100)))
 base=graded(original('hero_warrior'),'astral')
 # Remove the old knight shield to create a different celestial shield, and
 # replace the large crimson cape with a newly authored pair of longer astral-blue
 # embroidered cape tails sampled from our own painted fabric.
 remove(base,[(409,274),(444,259),(482,286),(512,343),(532,429),(510,515),(474,594),(432,585),(416,535),(401,485),(391,385),(398,334)],.55)
 remove(base,[(8,252),(118,252),(99,288),(91,324),(91,389),(88,474),(100,539),(90,594),(100,643),(99,692),(80,745),(85,840),(0,847)],.65)
 # genuine cloth from mage artwork, with hand-labelled source contours
 cape,loc=cut('hero_mage',[(115,782),(126,729),(147,674),(175,626),(204,577),(238,545),(258,558),(258,600),(235,657),(221,699),(199,747),(197,790),(174,830),(156,866),(167,914),(132,887),(117,853)],.6)
 cape=cape.resize(scale((163,515)),Image.Resampling.LANCZOS)
 place(c,cape,ox-10,oy+307)
 # cloth mantle extension behind original figure: tapered star-embroidered layers, not opaque ground.
 def Q(p):return shift(p,ox,oy)
 def M(pts,*args,**kwargs):mat(c,Q(pts),*args,**kwargs)
 # plume armor fins behind shoulder/cape
 fins=[
 path((144,165),((86,145),(63,111),(66,48)),((93,76),(129,72),(176,117)),(197,171),(144,165)),
 path((132,198),((92,192),(56,170),(32,118)),((67,144),(114,139),(159,164)),(174,209),(132,198)),
 path((352,206),((366,162),(381,114),(416,86)),((407,133),(420,174),(404,224)),(368,247),(352,206)),
 ]
 for j,p in enumerate(fins):
  M(p,'night','gold',3.3,seed=40+j)
  line(c,Q(p[::max(1,len(p)//8)][:6]),(133,157,196),1.1)
 place(c,base,ox,oy)
 mark_body(c,"warrior",ox,oy)
 # Angular new cloth panels: keep the waist armor, cover its old red central
 # hanging banner using the original star-map embroidery as a cloth material.
 tab,loc=cut('hero_mage',[(396,486),(448,482),(474,529),(480,606),(471,685),(469,754),(460,821),(468,856),(400,845),(389,809),(374,736),(380,671),(388,583)],.6)
 tab=tab.resize(scale((91,355)),Image.Resampling.LANCZOS)
 place(c,tab,ox+312,oy+405)
 # left shoulder crest with overlapping dark-blue platinum material panels, orbit crest and sharp gold edge
 for j,pts in enumerate([
  path((99,153),((111,126),(135,113),(168,111)),((184,104),(218,119),(234,151)),(226,177),(201,165),(152,164),(100,181),(99,153)),
  path((115,137),((133,123),(149,117),(162,117)),(168,139),((143,137),(123,151),(108,169)),(99,160),(115,137)),
  path((185,123),((205,120),(226,132),(239,156)),(224,175),(208,153),(189,150),(185,123)),
  [(351,183),(370,159),(389,143),(398,172),(396,198),(380,213),(365,196)],
 ]):
  M(pts,'pearl' if j==1 else 'night','gold',2.45,seed=51+j)
 for (x,y) in [(125,148),(190,138),(211,147),(379,175)]:rivet(c,x+ox,y+oy,2.6)
 # central cuirass new blue-steel articulated segments and ornate crest
 for j,pts in enumerate([
  path((256,207),((271,194),(285,197),(309,202)),((331,212),(342,225),(347,245)),(328,258),(305,239),(282,236),(259,248),(249,229),(256,207)),
  path((260,247),((278,241),(296,246),(312,252)),(341,267),(333,290),(312,279),(286,264),(267,267),(260,247)),
  path((275,276),((295,274),(319,287),(337,294)),(333,317),(309,310),(288,294),(277,295),(275,276))
 ]):
  M(pts,'night','gold',1.9,seed=57+j)
 gem(c,303+ox,230+oy,7,10,'teal',31)
 filigree(c,303+ox,248+oy,.53,.48,34)
 # add welded engraved shoulder and lower leg plates
 for j,pts in enumerate([
  [(116,304),(139,295),(151,309),(146,335),(125,354),(111,343)],
  path((106,363),(121,348),(140,354),(145,375),(133,411),(116,424),(105,410),(106,363)),
  [(145,717),(169,692),(202,699),(199,723),(177,748),(149,753),(138,738)],
  [(361,689),(379,671),(397,659),(410,679),(401,709),(380,719),(361,704)],
  [(118,839),(145,818),(164,831),(160,862),(136,885),(113,874)]
 ]):
  M(pts,'night' if j%2==0 else 'pearl','gold',2.2,seed=70+j)
  xx=sum(x for x,y in pts)/len(pts);yy=sum(y for x,y in pts)/len(pts)
  gem(c,xx+ox,yy+oy,4,7,'teal',80+j)
 # thin brow tiara and central gem placed in hair, face remains visible.
 ornament(c,Q([(245,67),(263,57),(276,48),(291,58),(308,61),(324,72)]),(220,185,111),2)
 gem(c,277+ox,53+oy,5.3,8.2,'teal',43)
 # New celestial shield: a flared elongated kite with molded crescent fins and
 # a raised astrolabe boss, not the existing lion emblem enlarged.
 sh=path((398,337),((424,315),(438,271),(443,248)),((462,277),(482,301),(512,309)),(534,342),(516,366),((537,407),(533,467),(510,521)),(471,590),((447,556),(418,524),(405,489)),((389,440),(389,380),(385,360)),(398,337))
 M(sh,'night','gold',4.6,seed=82)
 inlay=path((418,339),(444,282),(471,312),(505,330),(512,366),(516,422),(502,478),(470,552),(435,511),(415,454),(410,390),(418,339))
 M(inlay,'teal','gold',2.4,seed=83)
 # authentic embossed golden ring and crystal from the original RPG arcanist staff,
 # isolated and transformed into heraldic raised centerpiece, no staff/other weapon.
 center,loc=cut('hero_mage',[(145,130),(156,94),(182,77),(216,70),(244,82),(258,109),(264,143),(242,169),(215,177),(182,164),(152,147)],.5)
 center=center.resize(scale((93,117)),Image.Resampling.LANCZOS)
 place(c,center,ox+414,oy+350)
 for x,y in [(442,275),(511,354),(513,445),(471,565),(404,399)]:
  gem(c,x+ox,y+oy,4.2,8.0,'teal',91)
 for x,y in [(422,337),(482,332),(485,497),(457,520),(423,466)]:
  leaf(c,x+ox,y+oy,9 if x<455 else -9,15,'gold',seed=91+int(y))
 filigree(c,470+ox,531+oy,.43,.70,96)
 # replacing sword silhouette: new slightly longer blade, broad guard and original gauntlet preserved.
 sword(c,(ox+166,oy+500),(ox+423,oy+910),68,105,'teal','teal',104,True,True)
 # restore real hand over new extended grip
 hand,_=cut('hero_warrior',[(105,430),(129,429),(140,442),(142,460),(137,487),(119,499),(103,485),(101,464)],.7,base)
 place(c,hand,ox+99,oy+428)
 return trim(c,26)

def celestial_wings(hero):
 # Hand-drawn articulated armor wings: an asymmetric spread, seven overlapping
 # sculptural feather plates per side, real Rubezh crystal surface insets, softly
 # radiant underlay. No detached particles or opaque ground. Kept <= body height.
 height=hero.height/S
 cw=height*.98+40
 c=Image.new('RGBA',scale((cw,height+35)))
 W=cw; C=W*.5
 # glow kept immediately around the wings, bounded in canvas to preserve foot anchor
 glow=Image.new('RGBA',c.size)
 for cx,cy,rx,ry in [(C-215,258,230,215),(C+215,238,230,215)]:
  bb=(max(0,int((cx-rx)*S)),max(0,int((cy-ry)*S)),min(c.width,int((cx+rx)*S)),min(c.height,int((cy+ry)*S)))
  w=bb[2]-bb[0];h=bb[3]-bb[1]; yy,xx=np.mgrid[0:h,0:w]
  rad=np.sqrt(((xx/S+bb[0]/S-cx)/rx)**2+((yy/S+bb[1]/S-cy)/ry)**2)
  a=np.uint8(np.clip((1-rad),0,1)**2*52)
  v=np.empty((h,w,4),dtype='uint8');v[:,:,:3]=[69,169,235];v[:,:,3]=a
  glow.alpha_composite(Image.fromarray(v,'RGBA'),(bb[0],bb[1]))
 c.alpha_composite(glow)
 for side in (-1,1):
  R=(C+side*63,245)
  def P(x,y):return (C+side*x,y)
  # Wing feathers sweep in long curved arcs with distinct lengths, broad root and
  # edges. Fanned, highly directional silhouette unlike existing cosmetic PNG.
  feathers=[
   (454,53,318,64,76),(448,142,299,110,65),(435,236,300,182,69),(409,321,277,244,71),
   (368,406,249,302,70),(309,482,220,361,61),(240,551,180,411,51)]
  for j,(end_x,end_y,mid_x,mid_y,wide) in reversed(list(enumerate(feathers))):
   root=P(68+j*7,220+j*9)
   tip=P(end_x,end_y)
   p=path(root,
       (P(171+j*8,mid_y-65),P(mid_x,mid_y-50),tip),
       (P(end_x-25,end_y+wide*.75),P(mid_x-25,mid_y+wide*.85),P(100+j*6,271+j*12)),
       root)
   palette='night' if j%3!=1 else 'pearl'
   mat(c,p,palette,'gold',2.5,-42 if side<0 else -125,seed=310+j+side*11,texture=1.2)
   # panel inside with inset crystalline vein and gold central spine. Actual source
   # metal detail is preserved and repeated geometry broken by independent shape curves.
   vine=bez(root,P(172+j*8,mid_y-37),P(mid_x+5,mid_y-12),tip,31)
   line(c,vine,(177,212,225) if j%2==0 else (235,206,141),1.25,True)
   line(c,bez(P(92+j*7,252+j*9),P(176+j*8,mid_y+20),P(mid_x+3,mid_y+26),P(end_x-25,end_y+wide*.4)),(93,143,177),.85)
   # crystal visible nodes use individually selected fragments of the existing
   # painted golem stone, rotated/recolored as embedded crafted jewels.
   if j in (0,2,4,6):
    crystals=[[(173,26),(194,34),(209,49),(216,75),(202,100),(180,93)],
              [(248,22),(267,34),(283,52),(287,69),(275,74),(257,58)],
              [(294,50),(309,48),(328,77),(334,111),(318,142),(303,117)],
              [(121,105),(139,124),(151,153),(142,171),(124,159),(116,137)]]
    q=j//2;piece,_,_=warp_piece(original('enemy_golem'),crystals[q],(0,0),(26+j*1.6,55+j*4),angle=(-54+8*j)*side,mirror=side<0)
    px,py=P(mid_x+j*2,mid_y+7)
    place(c,piece,px-piece.width/(2*S),py-piece.height/(2*S))
   for k in (0,1):
    a0=95+j*8+k*25
    xx,yy=P(a0,246+j*9+k*7)
    rivet(c,xx,yy,2.1,(203,195,139))
  # articulated wing root: multi-part shoulder hinge and jewel
  for k in range(3):
   pts=[P(55+k*11,210+k*13),P(91+k*13,193+k*10),P(119+k*12,221+k*11),P(110+k*11,267+k*10),P(76+k*10,261+k*12)]
   mat(c,pts,'gold' if k%2==0 else 'night','gold',2.8,seed=363+k+side)
  gem(c,*P(102,245),10,16,'teal',367)
 # Feet centered and fixed. Wing tips remain above waist and never exceed source height.
 place(c,hero,C-hero.width/(2*S),10)
 return trim(c,22)

def cloth_grade(im, hue, metal_hint=None):
    """Selective material recolor: preserve skin, gold, grayscale armor and original alpha."""
    a=np.array(im,dtype=np.float32);rgb=a[:,:,:3];r,g,b=rgb.transpose(2,0,1)
    lo=np.min(rgb,2);hi=np.max(rgb,2);lum=(r*.2126+g*.7152+b*.0722)
    sat=(hi-lo)/(hi+1)
    # saturated cloth, blue/violet/red hue range; exclude warm gold and flesh
    cool=np.clip((b-r+18)/44,0,1)
    plum=np.clip((r-g-12)/46,0,1)*np.clip((b-g+3)/28,0,1)
    m=np.maximum(cool,plum)*np.clip((sat-.15)/.45,0,1)
    h=np.array(hue,float)
    target=lum[...,None]*.53+h[None,None,:]*(.40+.18*(lum[...,None]/255))
    rgb=rgb*(1-m[...,None]*.88)+target*m[...,None]*.88
    if metal_hint is not None:
        sm=np.clip((.3-sat)/.24,0,1)*np.clip((lum-35)/75,0,1)
        tint=np.array(metal_hint,float)
        target=rgb*.83+tint[None,None,:]*.17
        rgb=rgb*(1-sm[...,None]*.7)+target*sm[...,None]*.7
    a[:,:,:3]=np.clip(rgb,0,255)
    return Image.fromarray(a.astype('uint8'),'RGBA')

def painted_panel(c,source,coords,at,size,hue=None,angle=0,mirror=False):
    im=original(source)
    if hue is not None:im=cloth_grade(im,hue)
    part,_,_=warp_piece(im,coords,(0,0),size,angle,mirror)
    place(c,part,at[0]-part.width/(2*S),at[1]-part.height/(2*S))
    return part

# Art-directed fabric patterns. These are isolated cloth panels only, sampled
# from the game's own illustration. They vary in cut, drape and length, not just hue.
CAPE_BLUE=[(115,782),(126,729),(147,674),(175,626),(204,577),(238,545),(258,558),(258,600),(235,657),(221,699),(199,747),(197,790),(174,830),(156,866),(167,914),(132,887),(117,853)]
ROBE_IVORY=[(441,426),(464,422),(490,452),(506,502),(503,574),(503,641),(514,701),(508,759),(498,812),(487,860),(449,881),(416,874),(412,830),(426,777),(438,719),(438,641),(431,561),(430,490)]
ASS_SCARF=[(89,393),(112,365),(153,341),(205,321),(244,305),(263,310),(255,334),(221,353),(174,371),(147,394),(136,423),(145,452),(128,484),(108,463),(94,432),(89,393)]
WARR_RED=[(35,398),(49,366),(78,339),(98,351),(98,404),(91,447),(70,490),(83,530),(83,576),(66,608),(43,584),(39,547),(50,515),(39,463),(35,398)]
MAGE_WAIST=[(344,481),(387,471),(417,483),(423,538),(413,610),(398,675),(385,734),(377,780),(339,758),(334,704),(339,637),(340,555)]
def fabric(c,source,coords,at,size,hue=None,angle=0,mirror=False):
    return painted_panel(c,source,coords,at,size,hue,angle,mirror)
def glow(c,x,y,rx,ry,col,opacity=60):
    bbox=(max(0,int((x-rx)*S)),max(0,int((y-ry)*S)),min(c.width,int((x+rx)*S)),min(c.height,int((y+ry)*S)))
    w=bbox[2]-bbox[0];h=bbox[3]-bbox[1]
    if w<1 or h<1:return
    yy,xx=np.mgrid[0:h,0:w];r=np.sqrt(((xx/S+bbox[0]/S-x)/rx)**2+((yy/S+bbox[1]/S-y)/ry)**2)
    out=np.empty((h,w,4),dtype='uint8');out[:,:,:3]=col;out[:,:,3]=np.uint8(np.clip(1-r,0,1)**2*opacity)
    c.alpha_composite(Image.fromarray(out,'RGBA'),(bbox[0],bbox[1]))

def dragon_wings(hero, tier, hue, style):
    # The membrane is our own original painted dragon illustration. Exact original
    # membrane texture, newly proportioned and inset with custom spine and metal edge.
    # Berserker and Assassin deliberately differ in opening angle and wing length.
    h=hero.height/S
    w=max(hero.width/S,h*.96)
    canvas=Image.new('RGBA',scale((w+35,h+28)))
    C=(w+35)*.5
    coords=[(54,427),(66,381),(73,328),(80,287),(101,226),(132,175),(184,133),(230,103),(285,73),(329,55),(357,47),(382,64),(380,83),(349,81),(328,98),(308,126),(290,162),(303,177),(321,206),(301,228),(262,227),(232,246),(209,279),(187,319),(188,365),(163,341),(147,376),(146,409),(123,389),(95,415),(68,443)]
    im=cloth_grade(original('enemy_dragon'),hue)
    for side in (-1,1):
        frac=(.35 if tier==5 else .43)
        if style=='assassin6':frac=.39
        ww=h*frac;hh=h*(.56 if style=='assassin6' else .41 if style=='assassin' else .48)
        part,_=cut('enemy_dragon',coords,.45,im)
        part=part.resize(scale((ww,hh)),Image.Resampling.LANCZOS)
        if side>0:part=part.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        angle=side*(-33 if style=='assassin6' else -17 if style=='assassin' else 8)
        part=part.rotate(angle,Image.Resampling.BICUBIC,expand=True)
        px=C+side*h*(.24 if tier==5 else .28)-part.width/(2*S)
        py=h*(.035 if style=='assassin6' else .10 if style=='assassin' else .06)
        glow(canvas,C+side*h*.24,py+hh*.44,ww*.54,hh*.55,hue,82 if tier==6 else 42)
        place(canvas,part,px,py)
    place(canvas,hero,C-hero.width/(2*S),6)
    return trim(canvas,20)

def arcane_wings(hero,tier,hue):
    # Arcanist wings are floating crescent-shaped luminous panels instead of
    # warrior's armor feathers. Shape hand-authored, crystal inlays are a
    # project-owned painted golem surface with different orientations.
    h=hero.height/S; W=h*.94+36; C=W*.5
    c=Image.new('RGBA',scale((W,h+26)))
    for side in [-1,1]:
        P=lambda x,y:(C+side*x*h,y*h)
        glow(c,*P(.28,.29),h*.21,h*.20,hue,113 if tier==6 else 65)
        tiers=[(.44,.07,.29,.12),(.42,.19,.27,.25),(.36,.34,.22,.38),(.26,.46,.17,.48)] if tier==6 else [(.40,.06,.22,.18),(.29,.43,.20,.27)]
        for j,(ex,ey,mx,my) in reversed(list(enumerate(tiers))):
            start=P(.08+j*.025,.24+j*.026)
            tip=P(ex,ey)
            pts=path(start,(P(.17,my-.09),P(mx,ey-.06),tip),(P(ex-.055,ey+.11),P(mx-.04,my+.13),P(.12+j*.026,.37+j*.03)),start)
            mat(c,pts,'teal' if tier==6 else 'violet','gold',1.8,seed=610+j+side*7,texture=1.1)
            line(c,bez(start,P(.17,my-.035),P(mx,my+.022),tip),tuple(min(255,q+30) for q in hue),1.6)
            # actual crystalline inset, layered but not full diffuse halo
            q=P(mx-.015,my+.003)
            crystal=[(173,26),(194,34),(209,49),(216,75),(202,100),(180,93)] if j%2==0 else [(248,22),(267,34),(283,52),(287,69),(275,74),(257,58)]
            painted_panel(c,'enemy_golem',crystal,q,(h*.022,h*.055),hue,angle=side*(45-j*13),mirror=side>0)
            gem(c,*P(.14+j*.025,.265+j*.026),6+j,11+j,'teal' if tier==6 else 'violet',620+j)
    place(c,hero,C-hero.width/(2*S),5)
    return trim(c,20)

def warrior_prestige(tier):
    if tier==6:return celestial_wings(warrior_astral())
    spec={
       3:dict(hue=(48,106,81),mat='bronze',edge='gold',jewel='teal',shield=3,w=77,
         shoulder=[(90,183),(99,144),(117,119),(143,103),(168,106),(188,94),(214,122),(239,154),(228,185),(203,169),(171,162),(137,180),(106,205)],
         chest=[(246,192),(275,187),(317,202),(345,226),(356,248),(330,281),(300,265),(276,251),(252,258)],
         crown=[(246,61),(267,50),(283,53),(305,65)]),
       4:dict(hue=(75,104,161),mat='night',edge='gold',jewel='teal',shield=4,w=82,
         shoulder=[(88,174),(93,130),(117,105),(151,96),(173,76),(199,97),(225,115),(244,147),(239,180),(209,189),(177,170),(146,169),(107,196)],
         chest=[(237,193),(270,177),(307,190),(333,201),(363,233),(348,267),(326,279),(294,255),(272,253),(247,266),(236,237)],
         crown=[(242,74),(261,58),(276,41),(293,63),(319,69)]),
       5:dict(hue=(141,48,53),mat='ruby',edge='gold',jewel='ruby',shield=5,w=94,
         shoulder=[(78,198),(86,148),(101,112),(96,82),(131,107),(152,85),(171,62),(181,96),(218,104),(246,148),(244,187),(206,191),(176,175),(145,188),(114,210)],
         chest=[(234,204),(250,174),(278,181),(306,171),(343,199),(368,229),(357,258),(333,282),(300,266),(276,273),(243,280),(233,243)],
         crown=[(236,73),(252,49),(274,39),(286,61),(305,44),(324,72)])}[tier]
    ox,oy=85,22
    c=Image.new('RGBA',scale((780,1120)));base=cloth_grade(original('hero_warrior'),spec['hue'])
    remove(base,[(409,274),(444,259),(482,286),(512,343),(532,429),(510,515),(474,594),(432,585),(416,535),(401,485),(391,385),(398,334)],.5)
    remove(base,[(4,251),(117,251),(101,300),(92,327),(92,390),(91,473),(100,539),(90,594),(100,643),(99,693),(81,746),(86,840),(0,848)],.55)
    cape_coords=[(115,782),(126,729),(147,674),(175,626),(204,577),(238,545),(258,558),(258,600),(235,657),(221,699),(199,747),(197,790),(174,830),(156,866),(167,914),(132,887),(117,853)]
    if tier==3:
        # Trophy warrior trades the aristocratic long cape for an asymmetric
        # shorter hunter's shoulder drape and split leather skirt.
        fabric(c,'hero_assassin',ASS_SCARF,(ox+73,oy+396),(163,300),(123,86,52),angle=9)
        fabric(c,'hero_warrior',WARR_RED,(ox+86,oy+464),(105,242),(111,64,32),angle=-8)
    elif tier==4:
        # Relic knight has a substantially longer ivory-and-blue split crusader
        # coat, thick layered cloth on both sides, distinctly architectural hem.
        fabric(c,'hero_mage',ROBE_IVORY,(ox+49,oy+569),(164,566),(124,149,187),angle=-8)
        fabric(c,'hero_mage',CAPE_BLUE,(ox+93,oy+550),(140,490),(60,101,171),angle=6)
        # shoulder bridge connects the front white train to its mantle;
        # genuinely attached drapery, not a floating fabric cutout.
        fabric(c,'hero_mage',ROBE_IVORY,(ox+91,oy+344),(119,285),(131,149,180),angle=-13)
        fabric(c,'hero_mage',CAPE_BLUE,(ox+134,oy+268),(93,182),(63,100,167),angle=-21)
    else:
        fabric(c,'hero_mage',CAPE_BLUE,(ox+65,oy+580),(192,550),spec['hue'],angle=-9)
    place(c,base,ox,oy)
    mark_body(c,"warrior",ox,oy)
    Q=lambda p:shift(p,ox,oy)
    M=lambda pts,*args,**kwargs:mat(c,Q(pts),*args,**kwargs)
    # Complete new ceremonial cloak panel and oversized, overlapping shoulder
    # pauldrons. Their main relief is real sculptural artwork from our sources.
    tab=[(396,486),(448,482),(474,529),(480,606),(471,685),(469,754),(460,821),(468,856),(400,845),(389,809),(374,736),(380,671),(388,583)]
    if tier==3:
        # Short leather tabards, much wider rugged waist, armored skirt with
        # multiple angled tassets. Original elite gold/red panel no longer primary.
        fabric(c,'hero_warrior',WARR_RED,(ox+366,oy+518),(117,243),(125,73,43),angle=-8)
        fabric(c,'hero_assassin',ASS_SCARF,(ox+274,oy+596),(112,263),(58,89,61),angle=14,mirror=True)
        for pts in [path((268,386),(297,387),(325,415),(322,464),(306,496),(276,483),(258,450),(268,386)),
                    path((349,387),(381,392),(409,420),(414,468),(397,503),(366,486),(348,451),(349,387))]:
            M(pts,'bronze','gold',2.4,seed=701+tier)
    elif tier==4:
        # Relic: sweeping pair of ivory brocade tails replaces narrow elite red
        # tabard (different length, width and layered robe silhouette).
        fabric(c,'hero_mage',ROBE_IVORY,(ox+354,oy+599),(133,408),(128,151,192),angle=-3)
        fabric(c,'hero_mage',MAGE_WAIST,(ox+281,oy+598),(104,370),(65,97,177),angle=8)
        fabric(c,'hero_mage',ROBE_IVORY,(ox+401,oy+590),(85,362),(158,161,182),angle=-9)
        M(path((262,382),(301,364),(344,379),(358,404),(346,448),(315,465),(278,453),(253,419),(262,382)),'night','gold',2.1,seed=708)
    else:
        fabric(c,'hero_mage',ROBE_IVORY,(ox+363,oy+578),(148,395),(158,71,74),angle=-11)
        fabric(c,'hero_mage',tab,(ox+275,oy+620),(97,350),spec['hue'],angle=9,mirror=True)
    M(spec['shoulder'],spec['mat'],'gold',3.3,seed=700+tier)
    M(spec['chest'],spec['mat'],'gold',2.4,seed=711+tier)
    # authentic ornamental shoulder crest, centered on different armor silhouette
    crest=[(199,104),(218,84),(243,75),(271,67),(298,62),(315,68),(325,87),(320,120),(299,149),(265,156),(235,145),(212,132),(194,119)]
    painted_panel(c,'enemy_undead',crest,(ox+167,oy+156),(113+tier*6,91+tier*2),spec['hue'],angle=-7+tier*4)
    for j,pts in enumerate([[(108,300),(139,287),(155,309),(149,344),(125,362),(106,343)],
        [(107,363),(134,348),(148,371),(147,410),(119,429),(105,410)],
        [(145,717),(169,692),(202,699),(203,729),(177,748),(149,755),(138,738)],
        [(358,678),(379,657),(401,661),(413,683),(404,718),(374,729),(356,708)]]):
        M(pts,'pearl' if tier==4 else spec['mat'],'gold',2.2,seed=720+j+tier*4)
        xx=sum(x for x,y in pts)/len(pts);yy=sum(y for x,y in pts)/len(pts)
        gem(c,xx+ox,yy+oy,4.2,7,spec['jewel'],740+j)
    ornament(c,Q(spec['crown']),(242,203,127),2.3)
    gem(c,ox+279,oy+63,5.4,8,spec['jewel'],742+tier)
    filigree(c,ox+301,oy+251,.85,.67,746+tier)
    gem(c,ox+310,oy+222,8,11,spec['jewel'],748+tier)
    # Each guard has a different silhouette, purpose-built rather than the old
    # single lion enlarged. Tier3 octagonal trophy, tier4 relic plate, tier5 spoked sun.
    shields={
      3:[(400,326),(438,271),(478,264),(516,315),(529,383),(516,458),(477,552),(435,521),(401,463),(387,389)],
      4:[(395,339),(440,244),(491,292),(520,324),(537,372),(524,454),(513,503),(474,580),(429,535),(395,477),(382,401)],
      5:[(392,334),(414,293),(429,298),(451,244),(472,286),(500,276),(513,319),(546,343),(531,390),(544,425),(526,475),(513,516),(472,592),(440,550),(425,529),(400,477),(386,422),(377,381)]}
    M(shields[tier],spec['mat'],'gold',4.3,seed=751+tier)
    inset=path((416,352),(444,306),(480,326),(506,356),(518,409),(498,474),(469,537),(436,489),(420,445),(410,390),(416,352))
    M(inset,'teal' if tier==3 else 'pearl' if tier==4 else 'obsidian','gold',2.3,seed=759+tier)
    # trophy boss uses actual painted crystal/ring, other tiers use original dragon/go
    # crystal fragments as deliberate distinct emblem decoration.
    if tier==3:
        # A genuinely shaped luminous trophy jewel mounted on a sculpted radial
        # boss, with original crystal surface and a new bronze bezel.
        gem(c,ox+468,oy+407,33,48,'teal',756)
        painted_panel(c,'enemy_golem',[(173,26),(194,34),(209,49),(216,75),(202,100),(180,93)],(ox+468,oy+402),(42,71),spec['hue'],angle=0)
        for j in range(6):
            a=math.tau*j/6;rivet(c,ox+468+math.cos(a)*38,oy+407+math.sin(a)*58,2.4)
    elif tier==4:
        painted_panel(c,'hero_mage',[(145,130),(156,94),(182,77),(216,70),(244,82),(258,109),(264,143),(242,169),(215,177),(182,164),(152,147)],(ox+466,oy+406),(104,124),spec['hue'],angle=-8)
    else:
        painted_panel(c,'enemy_dragon',[(337,239),(368,224),(393,233),(429,248),(438,269),(420,291),(394,297),(365,289),(346,270)],(ox+466,oy+404),(103,125),spec['hue'],angle=5)
    for x,y in [(442,288),(507,351),(511,431),(469,542),(410,395)]:
        gem(c,x+ox,y+oy,4.0,7.5,spec['jewel'],769)
    filigree(c,470+ox,509+oy,.53,.67,773)
    sword(c,(ox+166,oy+500),(ox+423,oy+915),spec['w'],103,spec['mat'],spec['jewel'],778+tier)
    hand,loc=cut('hero_warrior',[(105,430),(129,429),(140,442),(142,460),(137,487),(119,499),(103,485),(101,464)],.7,base)
    place(c,hand,ox+99,oy+428)
    hero=trim(c,24)
    if tier==5:return dragon_wings(hero,5,(220,129,67),'warrior')
    return hero

def dagger(c,guard,tip,width,tier,side,metal,jewel):
    dx,dy=tip[0]-guard[0],tip[1]-guard[1];L=math.hypot(dx,dy);u=(dx/L,dy/L);v=(u[1],-u[0])
    P=lambda a,b:(guard[0]+u[0]*a+v[0]*b,guard[1]+u[1]*a+v[1]*b)
    # a tapering curved twin blade, new crest and one engraved inlay from each
    # original hand-painted dagger. Tier 6 has hooked fang profile, tier3 narrow.
    curve=width*(.32 if tier==3 else .5 if tier==4 else .66 if tier==5 else .93)
    blade=path(P(0,-width*.30),(P(L*.28,-width*.48),P(L*.58,-width*.36),P(L*.82,-width*.19)),P(L,curve*.18),
        (P(L*.78,width*.18+curve*.24),P(L*.52,width*.41+curve*.22),P(L*.28,width*.52)),P(width*.16,width*.34),P(0,-width*.30))
    mat(c,blade,'pearl','gold',1.4,seed=800+tier*3+side)
    mark_weapon(c,blade)
    inner=path(P(width*.32,0),(P(L*.35,-width*.24),P(L*.63,-width*.17),P(L*.94,0)),(P(L*.69,width*.13+curve*.12),P(L*.39,width*.28),P(width*.32,0)))
    mat(c,inner,metal,None,1,seed=812+tier+side)
    if side==0:
        coords=[(185,504),(205,497),(218,506),(204,531),(192,550),(163,583),(124,612),(83,631),(111,609),(137,581),(159,553),(171,526)]
        mapped_piece(c,'hero_assassin',(201,508),(83,628),P(width*.16,0),tip,(L-width*.16)/168.8,width*.70/27,coords,'astral')
    else:
        coords=[(540,505),(556,506),(575,522),(595,547),(621,580),(650,619),(621,607),(590,579),(571,561),(563,541),(550,529),(536,520)]
        mapped_piece(c,'hero_assassin',(552,517),(650,620),P(width*.16,0),tip,(L-width*.16)/142,width*.72/21,coords,'astral')
    mat(c,[P(-10,-width*.7),P(-17,-width*.33),P(-16,0),P(-17,width*.33),P(-10,width*.7),P(10,width*.47),P(width*.23,0),P(10,-width*.47)],'gold','bronze',1.5,seed=820+tier)
    gem(c,*P(width*.12,0),width*.12,width*.18,jewel,830+tier)

def assassin_prestige(tier):
    spec={3:((65,61,97),'obsidian','gold','violet',36),4:((102,52,119),'violet','gold','violet',43),
          5:((131,47,83),'ruby','gold','ruby',48),6:((77,68,174),'night','gold','violet',55)}[tier]
    hue,met,ed,gemstyle,blade_w=spec
    ox,oy=92,20;c=Image.new('RGBA',scale((870,1080)));base=cloth_grade(original('hero_assassin'),hue)
    # Existing trailing scarf is replaced by a distinct new coat cut; mask
    # its outer cloth outside the arms and body, preserving ponytail and contours.
    remove(base,[(47,308),(193,294),(232,311),(198,341),(162,359),(146,401),(150,432),(135,469),(140,492),(122,523),(88,573),(46,566),(47,308)],.55)
    # Clear previous exposed dagger blades, but retain real hands and their straps.
    remove(base,[(82,624),(117,593),(141,555),(164,519),(185,500),(216,502),(226,515),(202,558),(167,590),(119,626)],.55)
    remove(base,[(536,503),(555,505),(578,520),(605,548),(650,607),(662,628),(625,613),(591,590),(568,561),(543,539),(526,521)],.55)
    place(c,base,ox,oy)
    mark_body(c,"assassin",ox,oy)
    Q=lambda p:shift(p,ox,oy);M=lambda pts,*args,**kw:mat(c,Q(pts),*args,**kw)
    # Long new cloak panel using an existing painted star-embroidered fabric,
    # transformed into each outfit's own angular layered silhouette.
    coords=[(115,782),(126,729),(147,674),(175,626),(204,577),(238,545),(258,558),(258,600),(235,657),(221,699),(199,747),(197,790),(174,830),(156,866),(167,914),(132,887),(117,853)]
    if tier==3:
        # Hunter's short hood mantle and split leather coat, calf-length
        # red-violet outer panel. Not the old long fluttering scarf.
        fabric(c,'hero_warrior',WARR_RED,(ox+211,oy+417),(133,270),(94,66,79),angle=-17)
        fabric(c,'hero_assassin',ASS_SCARF,(ox+278,oy+580),(117,302),(96,78,100),angle=19)
        fabric(c,'hero_mage',MAGE_WAIST,(ox+392,oy+526),(113,240),(74,68,97),angle=-8)
    elif tier==4:
        # Relic assassin wears a long courtly split coat with ivory-silver
        # patterned cloak tails and tall high-collar silhouette.
        fabric(c,'hero_mage',ROBE_IVORY,(ox+222,oy+615),(151,435),(117,82,147),angle=-15)
        fabric(c,'hero_mage',CAPE_BLUE,(ox+376,oy+612),(133,386),(125,71,153),angle=9,mirror=True)
        fabric(c,'hero_mage',MAGE_WAIST,(ox+391,oy+386),(122,200),(98,64,145),angle=-2)
    elif tier==5:
        fabric(c,'hero_warrior',WARR_RED,(ox+215,oy+525),(196,355),(166,49,65),angle=-17)
        fabric(c,'hero_mage',ROBE_IVORY,(ox+366,oy+648),(128,363),(159,51,74),angle=13)
    else:
        # Astral duelist has split cream-and-violet tails, no repeated old scarf.
        fabric(c,'hero_mage',ROBE_IVORY,(ox+214,oy+606),(177,432),(183,166,229),angle=-18)
        fabric(c,'hero_mage',MAGE_WAIST,(ox+412,oy+574),(141,371),(98,83,187),angle=11,mirror=True)
    # The belt is a continuous painted leather/metal harness, joining all
    # coat-panel attachments before foreground plates are layered.
    painted_panel(c,'hero_assassin',[(290,390),(320,368),(358,376),(391,373),(428,365),(465,380),(476,401),(441,422),(409,426),(373,420),(338,431),(303,424),(282,413)],(ox+381,oy+419),(174,69),hue,angle=0)
    shoulders={
      3:[(264,233),(267,204),(285,185),(310,185),(332,194),(353,215),(345,241),(320,248),(299,245),(278,261)],
      4:[(252,236),(260,200),(280,185),(295,173),(321,179),(346,197),(362,218),(346,246),(321,253),(296,240),(268,259)],
      5:[(243,245),(254,204),(264,181),(284,163),(297,188),(324,179),(350,196),(366,226),(346,252),(320,259),(292,251),(269,266)],
      6:[(234,248),(244,205),(260,173),(279,151),(292,178),(314,157),(333,181),(359,200),(372,224),(351,257),(326,268),(298,256),(271,276)]}
    M(shoulders[tier],met,ed,2.1,seed=837+tier)
    # The actual original polished filigree/leather relief is inlaid into the
    # new angular pauldron; avoid a flat patch where the wearer turns.
    painted_panel(c,'hero_assassin',[(278,209),(301,198),(322,211),(338,229),(328,248),(304,265),(279,270),(266,250)],(ox+298,oy+230),(60+tier*5,54+tier*4),hue,angle=tier*3-14)
    # Opposite pauldron and raised double collar, plus waist lamellae, are distinct
    # in silhouette; real source breastplate and leather texture remain visible.
    M([(429,241),(452,223-tiershift(tier)),(478,240),(489,267),(475,285),(453,271),(437,263)],met,ed,1.9,seed=845+tier)
    M(path((332,208),(353,194),(375,193),(396,203),(431,215),(436,231),(412,240),(387,228),(353,230),(331,220),(332,208)),met,ed,1.6,seed=851+tier)
    # Raised layered waist belts and coat panels are structurally different.
    if tier==3:
        M(path((319,378),(344,358),(384,367),(410,390),(400,415),(369,423),(337,410),(316,399),(319,378)),'leather','bronze',1.8,seed=846)
        M(path((315,409),(341,413),(357,437),(342,493),(308,510),(289,475),(298,432),(315,409)),'obsidian','gold',1.5,seed=847)
    elif tier==4:
        M(path((301,374),(330,359),(369,363),(408,350),(446,364),(462,391),(442,423),(403,438),(367,429),(329,425),(303,403),(301,374)),'violet','gold',2.2,seed=850)
        M(path((296,416),(328,401),(357,421),(360,476),(341,528),(312,538),(294,501),(286,458),(296,416)),'violet','gold',1.8,seed=851)
    # new armored corset, right split lames and long pointed coat armor
    for j,pts in enumerate([
      [(338,304),(354,282),(397,278),(438,297),(447,330),(425,358),(384,350),(347,335)],
      [(327,386),(352,359),(375,370),(374,419),(350,455),(323,438)],
      [(421,377),(447,366),(475,389),(492,426),(466,458),(441,433)],
      [(237,350),(250,328),(276,340),(281,369),(259,395),(236,408),(228,386)],
      [(499,395),(515,405),(537,430),(541,459),(519,473),(496,457),(484,427)],
      [(219,712),(251,696),(273,710),(268,741),(242,775),(212,758)],
      [(469,709),(499,686),(522,703),(519,738),(494,769),(469,752)]
     ]):
        M(pts,met if j%3!=0 else 'pearl' if tier==6 else met,ed,1.9,seed=856+j+tier*7)
        xx=sum(x for x,y in pts)/len(pts);yy=sum(y for x,y in pts)/len(pts)
        if j in (0,1,2,5,6):gem(c,xx+ox,yy+oy,4.3,7,gemstyle,870+j)
    filigree(c,ox+390,oy+338,.70,.54,880+tier)
    # unique hairpiece: advancing from trophy comb to crown-like constellation crest
    ornaments={3:[(324,103),(343,85),(356,78),(368,86)],4:[(317,103),(329,84),(348,68),(365,84),(375,94)],5:[(315,107),(329,79),(344,59),(356,76),(371,69),(388,99)],6:[(310,109),(328,77),(343,50),(356,76),(374,56),(391,100)]}
    ornament(c,Q(ornaments[tier]),(237,193,118),2)
    gem(c,ox+348,oy+86,4.5,7,gemstyle,890+tier)
    # paired blades both identities retained with independently reshaped silhouettes.
    left_tip=(ox+[65,49,32,12][tier-3],oy+[642,656,670,685][tier-3])
    right_tip=(ox+[668,685,707,725][tier-3],oy+[641,656,671,686][tier-3])
    dagger(c,(ox+200,oy+510),left_tip,blade_w,tier,0,met,gemstyle)
    dagger(c,(ox+553,oy+521),right_tip,blade_w,tier,1,met,gemstyle)
    # Original real hands over grips: avoid imprecise alpha and retain distinct pose.
    for coords,loc in [([(193,456),(210,446),(230,453),(245,472),(235,498),(216,508),(199,501),(187,480)],(ox+187,oy+445)),
                       ([(513,466),(533,457),(549,468),(563,491),(559,512),(541,522),(524,516),(511,493)],(ox+510,oy+456))]:
        part,_=cut('hero_assassin',coords,.6,base);place(c,part,*loc)
    hero=trim(c,24)
    if tier==5:return dragon_wings(hero,5,(105,66,139),'assassin')
    if tier==6:return dragon_wings(hero,6,(109,84,219),'assassin6')
    return hero

def tiershift(tier):return [0,5,12,22,32,45,56][tier]

def mage_prestige(tier):
    spec={
      3:dict(hue=(46,114,141),mat='teal',edge='gold',jewel='teal', glow=(77,205,222), mantle=[(277,202),(286,172),(304,159),(339,171),(365,192),(407,211),(425,234),(412,253),(378,246),(350,237),(320,242),(287,231)],staff='trident'),
      4:dict(hue=(91,91,161),mat='night',edge='gold',jewel='teal', glow=(129,147,255), mantle=[(263,205),(270,168),(288,146),(323,154),(345,142),(375,185),(409,202),(443,228),(427,253),(400,261),(368,239),(332,249),(301,240),(273,227)],staff='relic'),
      5:dict(hue=(103,46,137),mat='violet',edge='gold',jewel='violet', glow=(176,96,238), mantle=[(248,209),(260,172),(270,143),(294,128),(317,151),(341,134),(366,165),(399,191),(437,201),(454,233),(429,267),(400,268),(366,252),(329,252),(296,242),(261,236)],staff='crescent'),
      6:dict(hue=(55,124,170),mat='teal',edge='gold',jewel='teal', glow=(93,220,249), mantle=[(243,212),(252,169),(247,139),(272,113),(290,132),(311,113),(333,143),(355,126),(381,159),(411,192),(454,208),(468,236),(446,270),(411,278),(372,252),(337,264),(299,250),(263,236)],staff='star')
    }[tier]
    ox,oy=83,38;c=Image.new('RGBA',scale((820,1160)));base=cloth_grade(original('hero_mage'),spec['hue'])
    # Delete old head of staff without changing the existing grasping hand,
    # shaft and facial identity. Each new weapon has its own celestial structure.
    remove(base,[(92,29),(311,13),(333,35),(336,86),(321,144),(300,191),(269,229),(249,248),(203,240),(177,212),(115,179),(90,146)],.5)
    # Remove the old left outer robe train and its narrow edge at the hip,
    # leaving body, boots, staff shaft and bent arm untouched. New cloth is
    # layered behind before the core original is placed.
    remove(base,[(90,557),(169,530),(199,549),(206,607),(172,650),(173,695),(151,727),(151,771),(173,812),(167,859),(176,921),(113,949),(91,901),(91,557)],.55)
    # Back robe train differs by tier. The genuine brocade and star embroidery
    # came from our own original Rubezh illustrations. No props behind feet.
    coords=[(54,605),(118,572),(185,570),(235,594),(245,638),(218,688),(180,735),(145,785),(129,836),(95,804),(69,752),(57,687)]
    # Actual source cloth is from assassin's embroidery. Isolated to remove body.
    ass_cloak=[(77,685),(95,661),(124,640),(164,621),(200,609),(236,604),(220,633),(188,665),(167,696),(148,744),(147,777),(156,817),(133,802),(121,767),(99,746),(83,747)]
    if tier==3:
        # Short asymmetric expedition cloak; different hem, dangling sleeve
        # length and visible rough travel robe folds.
        fabric(c,'hero_warrior',WARR_RED,(ox+135,oy+585),(194,357),(51,113,125),angle=8)
        fabric(c,'hero_assassin',ASS_SCARF,(ox+208,oy+457),(138,300),(63,122,142),angle=-19)
        fabric(c,'hero_mage',ROBE_IVORY,(ox+151,oy+765),(164,333),(119,154,153),angle=14)
        fabric(c,'hero_mage',CAPE_BLUE,(ox+192,oy+496),(139,355),(63,122,142),angle=13)
    elif tier==4:
        # Large ceremonial ivory archmage mantle and broad flowing two-piece
        # gown, entirely different hem contour from the old pointed blue cloak.
        fabric(c,'hero_mage',ROBE_IVORY,(ox+137,oy+658),(245,511),(152,159,192),angle=0)
        fabric(c,'hero_mage',CAPE_BLUE,(ox+187,oy+633),(181,444),(79,101,185),angle=11)
        fabric(c,'hero_mage',ROBE_IVORY,(ox+206,oy+405),(166,420),(147,155,190),angle=13)
    elif tier==5:
        fabric(c,'hero_assassin',ass_cloak,(ox+132,oy+700),(201,444),spec['hue'],angle=-21)
        fabric(c,'hero_warrior',WARR_RED,(ox+205,oy+567),(139,330),(123,51,142),angle=15)
    else:
        fabric(c,'hero_mage',ROBE_IVORY,(ox+119,oy+700),(218,475),(157,196,219),angle=8)
        fabric(c,'hero_mage',CAPE_BLUE,(ox+201,oy+646),(183,456),spec['hue'],angle=-13)
        fabric(c,'hero_mage',ROBE_IVORY,(ox+215,oy+454),(148,395),(153,196,219),angle=19)
    place(c,base,ox,oy)
    mark_body(c,"mage",ox,oy)
    Q=lambda p:shift(p,ox,oy);M=lambda pts,*args,**kw:mat(c,Q(pts),*args,**kw)
    # Original profession-specific outer mantle with more pronounced crest,
    # broad true fabric insets and hand-painted metal bracing per tier.
    M(spec['mantle'],spec['mat'],'gold',3.3,seed=910+tier)
    shoulder_cape=[(292,167),(317,164),(349,174),(383,189),(407,204),(413,226),(390,245),(353,241),(319,257),(286,271),(266,250),(271,221)]
    painted_panel(c,'hero_mage',shoulder_cape,(ox+335,oy+220),(126+tier*7,102+tier*2),spec['hue'],angle=5-tier*3)
    # Free right casting shoulder is visibly built up, preserving the original
    # bent arm and gesture; robe trim highlights class rather than a knight plate.
    M([(454,235),(478,220-tier*3),(498,244),(511,272),(506,295),(486,301),(467,279),(451,268)],spec['mat'],'gold',2.2,seed=920+tier)
    M(path((382,218),(410,198),(434,211),(450,234),(454,277),(438,294),(417,265),(395,251),(382,218)),spec['mat'],'gold',1.8,seed=925+tier)
    # Re-cut the robe dress front around the same belt and boots. Material and
    # geometric lengths vary, not a pure hue rotation.
    robe=[(396,486),(448,482),(474,529),(480,606),(471,685),(469,754),(460,821),(468,856),(400,845),(389,809),(374,736),(380,671),(388,583)]
    tab_size=[(84,340),(100,390),(112,422),(128,443)][tier-3]
    if tier==3:
        fabric(c,'hero_assassin',ASS_SCARF,(ox+396,oy+580),(154,342),(57,121,139),angle=-7)
        fabric(c,'hero_mage',MAGE_WAIST,(ox+435,oy+727),(115,244),(95,154,159),angle=3)
    elif tier==4:
        # Large ivory front panel plus broad gold-trim fabric bulk, not a dye
        # of the old blue/white robe. A complete new skirt waist/hem arrangement.
        fabric(c,'hero_mage',ROBE_IVORY,(ox+415,oy+688),(207,438),(150,158,198),angle=-3)
        fabric(c,'hero_mage',ROBE_IVORY,(ox+502,oy+673),(117,394),(174,168,190),angle=10,mirror=True)
        fabric(c,'hero_mage',MAGE_WAIST,(ox+367,oy+602),(108,304),(87,101,173),angle=9)
    elif tier==5:
        fabric(c,'hero_mage',ROBE_IVORY,(ox+423,oy+649),(183,418),(140,78,176),angle=-14)
        fabric(c,'hero_mage',robe,(ox+377,oy+685),(107,372),spec['hue'],angle=11)
    else:
        fabric(c,'hero_mage',ROBE_IVORY,(ox+422,oy+671),(196,447),(149,205,220),angle=-6)
        fabric(c,'hero_mage',MAGE_WAIST,(ox+377,oy+642),(119,379),spec['hue'],angle=12)
    for j,pts in enumerate([
      [(250,322),(268,309),(285,323),(288,348),(270,373),(252,356)],
      [(511,401),(533,388),(553,409),(550,433),(533,448),(512,430)],
      [(386,367),(416,350),(446,366),(456,389),(442,417),(409,411),(386,393)],
      [(361,487),(389,473),(409,486),(410,539),(390,560),(368,544)],
      [(470,490),(490,475),(513,487),(515,535),(495,556),(475,540)]
    ]):
        M(pts,spec['mat'],'gold',1.8,seed=930+j+tier*5)
        xx=sum(x for x,y in pts)/len(pts);yy=sum(y for x,y in pts)/len(pts)
        gem(c,xx+ox,yy+oy,4.7,7.3,spec['jewel'],940+j)
    filigree(c,ox+419,oy+406,.72,.68,950+tier)
    # hair crest progressing from circlet to open constellation diadem
    crown={3:[(356,99),(377,82),(399,81),(421,95)],4:[(352,104),(373,82),(388,68),(406,82),(429,99)],
           5:[(347,106),(365,80),(383,62),(397,79),(412,69),(437,101)],
           6:[(344,108),(361,76),(378,50),(396,76),(415,52),(438,101)]}[tier]
    ornament(c,Q(crown),(239,200,119),2.1);gem(c,ox+389,oy+84,5.2,8.0,spec['jewel'],957)
    # Build distinct staff heads with real crystal texture and sculptural hand-
    # forged ornaments. All connect back to the same actual planted staff shaft.
    cx=217+ox;cy=145+oy;head=spec['staff'];jew=spec['jewel'];m=spec['mat']
    # Gem itself is material artwork, not an upgrade glow. Only real equipped
    # weapon_upgrade drives emission; do not bake a halo into the costume.
    # central socket and actual original central shaft; raised ring and gold collar
    mat(c,[(cx-12,cy+63),(cx+13,cy+63),(cx+17,cy+108),(cx-15,cy+108)],'gold','bronze',1.6,seed=970+tier)
    if head=='trident':
        forms=[[(cx-13,cy+66),(cx-43,cy+35),(cx-63,cy-7),(cx-57,cy-48),(cx-45,cy-28),(cx-32,cy-3),(cx-11,cy+25)],
               [(cx+13,cy+66),(cx+43,cy+35),(cx+63,cy-7),(cx+57,cy-48),(cx+45,cy-28),(cx+32,cy-3),(cx+11,cy+25)],
               [(cx-24,cy-20),(cx,cy-83),(cx+23,cy-20),(cx+14,cy+16),(cx,cy+30),(cx-15,cy+16)]]
    elif head=='relic':
        forms=[]
        for k in range(8):
            angle=math.radians(k*45);x=cx+math.cos(angle)*68;y=cy+math.sin(angle)*63
            ux=math.cos(angle);uy=math.sin(angle);vx=-uy;vy=ux
            forms.append([(cx+ux*39+vx*12,cy+uy*39+vy*12),(x+vx*10,y+vy*10),(x+ux*11,y+uy*11),(x-vx*10,y-vy*10),(cx+ux*39-vx*12,cy+uy*39-vy*12)])
    elif head=='crescent':
        forms=[
          path((cx-14,cy+70),((cx-62,cy+42),(cx-83,cy-18),(cx-51,cy-71)),((cx-76,cy-3),(cx-30,cy+18),(cx-14,cy+6)),(cx-9,cy+53),(cx-14,cy+70)),
          path((cx+14,cy+70),((cx+62,cy+42),(cx+83,cy-18),(cx+51,cy-71)),((cx+76,cy-3),(cx+30,cy+18),(cx+14,cy+6)),(cx+9,cy+53),(cx+14,cy+70)),
          [(cx,cy-96),(cx+20,cy-42),(cx+32,cy-23),(cx,cy+10),(cx-32,cy-23),(cx-20,cy-42)]]
    else:
        forms=[]
        for k in range(6):
            a=math.radians(k*60-90);u=(math.cos(a),math.sin(a));v=(-u[1],u[0]);L=90 if k%2==0 else 76
            forms.append(path((cx+u[0]*22+v[0]*16,cy+u[1]*22+v[1]*16),
                 ((cx+u[0]*61+v[0]*17,cy+u[1]*61+v[1]*17),(cx+u[0]*84+v[0]*3,cy+u[1]*84+v[1]*3),(cx+u[0]*L,cy+u[1]*L)),
                 ((cx+u[0]*65-v[0]*12,cy+u[1]*65-v[1]*12),(cx+u[0]*38-v[0]*18,cy+u[1]*38-v[1]*18),(cx+u[0]*22-v[0]*16,cy+u[1]*22-v[1]*16))))
    for n,pts in enumerate(forms):
        mat(c,pts,m,'gold',2.5,seed=980+tier*12+n)
        mark_weapon(c,pts)
    # Explicit mask includes actual staff's new center gem and the old visible
    # shaft sections, conservatively omitting the grip/hand.
    mark_weapon(c,[(cx,cy-51),(cx+31,cy),(cx,cy+55),(cx-31,cy)])
    mark_weapon(c,[(cx-12,cy+58),(cx+15,cy+58),(cx+17,cy+108),(cx-15,cy+108)])
    mark_weapon(c,Q([(211,248),(229,248),(238,302),(227,302)]))
    mark_weapon(c,Q([(230,353),(244,354),(251,422),(257,507),(272,650),(291,800),(317,927),(311,966),(299,948),(278,801),(258,652),(244,509),(235,423)]))
    # Genuine original staff crystal, separate source from the original gold ring.
    crystal_coords=[(207,89),(222,111),(238,130),(226,153),(216,173),(201,150),(188,130),(198,107)]
    painted_panel(c,'hero_mage',crystal_coords,(cx,cy),(47+tier*3,87+tier*3),spec['hue'],angle=0)
    # Additional real angular fragments from the game golem embedded at tips
    cc=[(173,26),(194,34),(209,49),(216,75),(202,100),(180,93)]
    for sign in (-1,1):
        painted_panel(c,'enemy_golem',cc,(cx+sign*(38+tier*3),cy-5),(22+tier,43+tier),spec['hue'],angle=sign*30,mirror=sign>0)
    for j in range(6):
        a=j*math.tau/6;gem(c,cx+math.cos(a)*42,cy+math.sin(a)*42,3.8,6.2,jew,1000+j)
    # connect staff head to source shaft via original ornamental detail
    sock,loc=cut('hero_mage',[(195,211),(213,203),(231,213),(244,233),(231,251),(213,252),(201,240),(193,225)],.5)
    sock=sock.resize(scale((45,51)),Image.Resampling.LANCZOS);place(c,sock,cx-22,cy+61)
    hero=trim(c,24)
    if tier>=5:return arcane_wings(hero,tier,spec['glow'])
    return hero

LEGACY_ANCHORS={
 "warrior":[(278,24,520,285),(284,59,561,279),(275,31,988,292)],
 "assassin":[(310,20,507,310),(310,71,561,307),(368,55,983,390)],
 "mage":[(335,24,520,326),(326,66,567,300),(381,65,1011,400)]
}
def get_content_rect(im,threshold=12):
    a=np.asarray(im.getchannel('A'));yy,xx=np.where(a>=threshold)
    return (max(0,int(xx.min())-3),max(0,int(yy.min())-3),min(im.width,int(xx.max())+4),min(im.height,int(yy.max())+4))
def source_meta(im,anchor):
    return [im.width,im.height,*map(float,anchor),*get_content_rect(im)]
def normalize_review(im,anchor,cell_w,cell_h,body_h=336):
    w,h,bx,top,feet,hx,x0,y0,x1,y1=anchor
    if im.size!=(w,h):raise ValueError("Body anchor/source dimensions differ")
    crop=im.crop((x0,y0,x1,y1));k=body_h/(feet-top)
    a=crop.resize((round(crop.width*k),round(crop.height*k)),Image.Resampling.LANCZOS)
    x=round(cell_w*.5-(bx-x0)*k);y=round(cell_h-22-(feet-y0)*k)
    # Alignment only, never scale the body down because the wings or staff extend
    # farther. The proof allocates a generous square-ish cell.
    x=clampi_py(x,0,max(0,cell_w-a.width))
    o=Image.new('RGBA',(cell_w,cell_h));o.alpha_composite(a,(x,y));return o
def clampi_py(v,lo,hi):return max(lo,min(v,hi))
def contact_sheet(items,dst):
    W=7*360;H=3*446
    canvas=Image.new('RGB',(W,H),(15,21,30));d=ImageDraw.Draw(canvas)
    font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',19) if Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').exists() else ImageFont.load_default()
    for row,(cls,images,anchors) in enumerate(items):
        for col,(im,anchor) in enumerate(zip(images,anchors)):
            x=col*360;y=row*446
            d.rounded_rectangle((x+4,y+4,x+355,y+441),radius=10,fill=(24,32,45),outline=(72,77,82),width=1)
            d.text((x+13,y+12),f'{cls.upper()} · {col}',fill=(232,216,179),font=font)
            a=normalize_review(im,anchor,354,406,body_h=321)
            canvas.paste(a,(x+3,y+32),a)
            d.line((x+12,y+416,x+348,y+416),fill=(83,75,64),width=1)
    canvas.save(dst,quality=95)

def main():
    import argparse
    parser=argparse.ArgumentParser(description="Manual original-file composite prestige art. No external API or generative model.")
    parser.add_argument('--output',type=Path,required=True,help='Fresh preview directory. Does not install into game automatically.')
    parser.add_argument('--classes',nargs='+',choices=['warrior','assassin','mage'],default=['warrior','assassin','mage'])
    parser.add_argument('--tier',type=int,choices=[3,4,5,6],nargs='+',default=[3,4,5,6])
    args=parser.parse_args();out=args.output;out.mkdir(parents=True,exist_ok=True)
    funcs={'warrior':warrior_prestige,'assassin':assassin_prestige,'mage':mage_prestige}
    import json
    manifest={}
    for cls,anchors in LEGACY_ANCHORS.items():
        for suf,coord in zip(['_novice','_mid',''],anchors):
            key='hero_'+cls+suf
            manifest[key]=source_meta(rgba(key),coord)
    for cls in args.classes:
        for tier in args.tier:
            dest=out/f'hero_{cls}_prestige_{tier-2}.png'
            im=funcs[cls](tier)
            # Supersampled strokes and source texture are composited at 2x,
            # then downsampled once to the production scale comparable to old
            # 1023–1058px elite sprites. Keeps 30v30 GPU and artifact size reasonable.
            source_mask=getattr(im,'_weapon_mask',None)
            body_anchor=im._body_anchor;old_size=im.size
            im.thumbnail((1300,1080),Image.Resampling.LANCZOS)
            scale_x=im.width/old_size[0];scale_y=im.height/old_size[1]
            bx,top,feet,hx=body_anchor
            manifest[dest.stem]=source_meta(im,(bx*scale_x,top*scale_y,feet*scale_y,hx*scale_x))
            im.save(dest,optimize=True)
            if source_mask is not None:
                m=source_mask.resize(im.size,Image.Resampling.LANCZOS)
                a=np.minimum(np.asarray(m),np.asarray(im.getchannel('A'))).astype('uint8')
                mask=Image.new('RGBA',im.size,(255,255,255,0));mask.putalpha(Image.fromarray(a,'L'))
                mask.save(dest.with_name(dest.stem+'_weapon_mask.png'),optimize=True)
            print(f'{dest.name}: {im.size} RGBA, alpha extrema {im.getchannel("A").getextrema()}',flush=True)
    (out/'hero_body_anchors.json').write_text(json.dumps(manifest,indent=2))
    if set(args.tier)=={3,4,5,6} and set(args.classes)=={'warrior','assassin','mage'}:
        items=[]
        for cls in args.classes:
            ids=['hero_'+cls+suffix for suffix in ['_novice','_mid','']]
            ids.extend(f'hero_{cls}_prestige_{t-2}' for t in range(3,7))
            arr=[rgba(k) if k in ids[:3] else Image.open(out/(k+'.png')).convert('RGBA') for k in ids]
            items.append((cls,arr,[manifest[k] for k in ids]))
        contact_sheet(items,out/'manual-prestige-comparison.jpg')
if __name__=='__main__':main()
