"""Derive small, neutral UI chrome from approved original Frontier sigil material.

This never copies the heraldic crest, tower, jewel, emblem or semantic badge.
The steel/bronze microtexture originates only in measured non-symbol rectangles.
The frame and divider geometry is authored here for native nine-slice controls;
all text, content, status and interaction remain native. No external service.
"""
from pathlib import Path
import hashlib
import json
from PIL import Image, ImageDraw
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
DIR = ROOT / "assets/art/generated"
SOURCE = DIR / "b10_ui_frontier_sigil.png"
SOURCE_BLOB = "b71705f08b1813fa111879f3c156a028067b31ca"
# These rectangles contain only uninterrupted steel / bronze grain, not signs.
STEEL = (481, 322, 543, 384)
BRONZE = (147, 368, 167, 410)
K = 4

def mirror_tile(im, size):
    p = np.array(im.convert("RGB"))
    p = np.concatenate((p, p[:, ::-1]), axis=1)
    p = np.concatenate((p, p[::-1]), axis=0)
    arr = np.array(Image.fromarray(p).resize(size, Image.Resampling.LANCZOS))
    arr[-1] = arr[0]
    arr[:, -1] = arr[:, 0]
    return arr

def save_png(im, name):
    path = DIR / name
    im.save(path, format="PNG", optimize=True)
    return {"file": str(path.relative_to(ROOT)), "dimensions": list(im.size),
            "mode": im.mode, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}

def poly_mask(size, points):
    m = Image.new("L", tuple(v*K for v in size))
    ImageDraw.Draw(m).polygon([(round(x*K), round(y*K)) for x,y in points], fill=255)
    return np.array(m).astype(np.float32)/255.0

def octagon(w,h,inset,clip):
    l,t,r,b=inset,inset,w-1-inset,h-1-inset
    return [(l+clip,t),(r-clip,t),(r,t+clip),(r,b-clip),(r-clip,b),(l+clip,b),(l,b-clip),(l,t+clip)]

def over(layer, rgb, a):
    rgba = np.dstack((np.clip(rgb,0,255).astype(np.uint8),np.clip(a*255,0,255).astype(np.uint8)))
    layer.alpha_composite(Image.fromarray(rgba,"RGBA"))

def matte(texture, target, amplitude):
    p=texture.astype(np.float32)
    lum = p @ np.array([.2126,.7152,.0722], dtype=np.float32)
    signal = np.clip((lum-np.mean(lum))/(np.std(lum)+1e-6),-2.5,2.5)
    return np.clip(np.array(target)[None,None,:]+signal[...,None]*amplitude,0,255).astype(np.uint8)

def main():
    data=SOURCE.read_bytes()
    blob=hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()
    if blob!=SOURCE_BLOB: raise SystemExit("Original Frontier material changed; re-audit source rectangles before rebuilding")
    im=Image.open(SOURCE).convert("RGBA")
    assert im.size==(1254,1254)
    steel=mirror_tile(im.crop(STEEL),(128,128))
    # Quiet enough behind native labels, strong nearby material grain at 1:1.
    steel=matte(steel,(21,31,41),1.6)
    steel[-1]=steel[0];steel[:,-1]=steel[:,0]
    files=[save_png(Image.fromarray(steel,"RGB"),"b12_ui_forged_steel_tile.png")]
    # Bronze rail pixels retain an actual painted grain from the existing gold.
    bronze=mirror_tile(im.crop(BRONZE),(128*K,128*K))
    def pattern(size, target, amplitude=6.0):
        w,h=size
        p=np.tile(bronze, (int(np.ceil(h*K/bronze.shape[0])),int(np.ceil(w*K/bronze.shape[1])),1))[:h*K,:w*K]
        return matte(p,target,amplitude)
    def fill(size,color):return np.broadcast_to(np.array(color),(size[1]*K,size[0]*K,3))
    size=(256,128);w,h=size
    layer=Image.new("RGBA",(w*K,h*K))
    # Outer dark seal + narrow warm rail + inner dark bevel. Transparent center.
    outer=poly_mask(size,octagon(w,h,1.0,12.0))
    inner=poly_mask(size,octagon(w,h,5.75,9.0))
    outer_rim=poly_mask(size,octagon(w,h,2.0,11.0))
    bevel_inner=poly_mask(size,octagon(w,h,4.0,9.5))
    over(layer,fill(size,(9,13,17)),np.maximum(0,outer-inner)*.92)
    over(layer,pattern(size,(115,83,49)),np.maximum(0,outer_rim-inner)*.96)
    over(layer,pattern(size,(172,126,76),7),np.maximum(0,outer_rim-bevel_inner)*.82)
    # Four small notched corner brackets, geometry only, no emblem or rarity.
    corner=[(2.5,15),(15,2.5),(23,2.5),(19,5.5),(16,5.5),(5.5,16),(5.5,19),(2.5,23)]
    for mx,my in ((False,False),(True,False),(False,True),(True,True)):
        pts=[(w-1-x if mx else x,h-1-y if my else y) for x,y in corner]
        mask=poly_mask(size,pts)
        over(layer,pattern(size,(191,147,91),8),mask*.95)
    frame=layer.resize(size,Image.Resampling.LANCZOS)
    a=np.array(frame)
    a[24:h-24,24:w-24]=0
    a[a[...,3]<=2]=0
    frame=Image.fromarray(a,"RGBA")
    assert np.max(a[24:h-24,24:w-24,3])==0
    files.append(save_png(frame,"b12_ui_forged_frame.png"))
    # Long material divider, fades toward both ends and has a neutral centre joint.
    size=(256,12);w,h=size;layer=Image.new("RGBA",(w*K,h*K))
    x=np.arange(w*K)/K;y=np.arange(h*K)/K
    fade=np.clip(np.minimum(x,w-x)/28,0,1)[None,:]
    strip=(np.abs(y[:,None]-5.5)<=1.05)*fade
    over(layer,pattern(size,(142,105,66),7),strip*.84)
    highlight=(np.abs(y[:,None]-4.75)<=.32)*fade
    over(layer,pattern(size,(188,144,90),5),highlight*.8)
    # Tiny rectangular joining collar rather than symbolic gem.
    m=poly_mask(size,[(121,4),(124,2.5),(131,2.5),(134,4),(134,7),(131,8.5),(124,8.5),(121,7)])
    over(layer,pattern(size,(174,129,80),6),m*.95)
    divider=layer.resize(size,Image.Resampling.LANCZOS)
    files.append(save_png(divider,"b12_ui_forged_divider.png"))
    manifest={"source": str(SOURCE.relative_to(ROOT)),"source_git_blob":blob,"source_sha256":hashlib.sha256(data).hexdigest(),
              "rectangles_xyxy":{"steel":STEEL,"bronze":BRONZE},"manual_derivative":True,
              "frame_fixed_slice_px":24,"frame_center_alpha_zero":True,"tile_seamless":True,
              "files":files,"runtime_roles":{"frame":"rare large shell / hero / section overlays only; 24px slices, draw_center=false", "steel":"tile repeat, subdued native scrim, major header only", "divider":"decorative neutral section separator, no gameplay meaning"}}
    out=ROOT/"assets/art/source/b12_ui_forged_materials.json"
    out.write_text(json.dumps(manifest,indent=2)+"\n")
    print(json.dumps(manifest,indent=2))

if __name__=="__main__": main()
