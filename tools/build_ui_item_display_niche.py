"""Quiet two-item display niche from the approved original Oath Hall scene.

This is architecture only: never an example item, gear tier, hero, rank,
price, label or result. Actual selected/worn item textures and native text
remain authoritative and are laid over this optional decorative background.
"""
from pathlib import Path
import hashlib,json
from PIL import Image,ImageFilter
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
DIR=ROOT/'assets/art/generated'
SOURCE=DIR/'b11_oath_hall.png'
EXPECTED_BLOB='c468ff2ac54573265a955941afaf2ff98504c9cc'
CROP=(0,768,1086,1073)
SIZE=(1024,288)

def sha256(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def blob(p):
    z=p.read_bytes();return hashlib.sha1(f'blob {len(z)}\0'.encode()+z).hexdigest()

def main():
    if blob(SOURCE)!=EXPECTED_BLOB:raise SystemExit('Approved Oath Hall original changed; re-audit the architecture crop')
    im=Image.open(SOURCE).convert('RGB');assert im.size==(1086,1448)
    art=im.crop(CROP).resize(SIZE,Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(.48))
    # Preserve the actual painted bronze column edges and dark stone floor.
    # Two mild exposure wells leave enough visual separation for the actual
    # worn and selected icons; they are not emitted magic or rarity colors.
    w,h=SIZE;y,x=np.mgrid[0:h,0:w];nx=x/(w-1);ny=y/(h-1)
    pillars=np.exp(-((nx-.055)/.12)**2)+np.exp(-((nx-.945)/.12)**2)
    wells=np.exp(-(((nx-.27)/.19)**2+((ny-.40)/.56)**2)) + np.exp(-(((nx-.73)/.19)**2+((ny-.40)/.56)**2))
    shade=np.clip(.53+.23*pillars+.11*wells-.13*ny,.40,.80)
    raw=np.array(art,dtype=np.float32)
    out=np.clip(raw*shade[...,None],0,255).astype(np.uint8)
    dest=DIR/'b12_ui_item_display_niche.webp';Image.fromarray(out,'RGB').save(dest,'WEBP',lossless=True,quality=80,method=6,exact=True)
    assert np.array_equal(out,np.array(Image.open(dest).convert('RGB')))
    center=out[:,int(w*.15):int(w*.85)];lum=center @ np.array([.2126,.7152,.0722]);p95=float(np.percentile(lum,95))
    assert p95<72,'Center contrast too loud behind native labels'
    proof={'source':str(SOURCE.relative_to(ROOT)),'source_git_blob':blob(SOURCE),'source_sha256':sha256(SOURCE),'source_crop_xyxy':CROP,'manual_derivative':True,'output':str(dest.relative_to(ROOT)),'dimensions':SIZE,'sha256':sha256(dest),'bytes':dest.stat().st_size,'center_luminance_p95':round(p95,2),'runtime_role':'optional item comparison display niche; native existing actual item textures and labels overlay; no gear/hero/symbol/rarity/text depicted'}
    (ROOT/'assets/art/source/b12_ui_item_display_niche.json').write_text(json.dumps(proof,indent=2)+'\n')
    print(json.dumps(proof,indent=2))
if __name__=='__main__':main()
