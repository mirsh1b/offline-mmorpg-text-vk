"""Original-source derivative for the city Treasury destination only.

Uses the approved closed coffer and peripheral jewelry-stall architecture,
not generated rewards, newly invented UI text, or altered gameplay. The shared
animated pack chest and the shop scene remain unchanged. The native card owns
its title, subtitle, destination, input handling and final readability scrim.
"""
from pathlib import Path
import hashlib
import json
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
DIR=ROOT/'assets/art/generated'
SHOP=DIR/'background_shop_painted.png'
CHEST=DIR/'chest_painted.png'
CROP=(899,300,1881,791)
COFFER=(87,317,798,804)
SIZE=(960,480)
COFFER_WIDTH=396
PLACEMENT=(534,50)
EXPECTED={'background_shop_painted.png':'303280c6269f939cf60434fa94677935e233e1b6','chest_painted.png':'d664670119fea88409d7feec60e98ece8df83366'}

def sha256(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def blob(p):
    data=p.read_bytes();return hashlib.sha1(f'blob {len(data)}\0'.encode()+data).hexdigest()

def main():
    for p in (SHOP,CHEST):
        if blob(p)!=EXPECTED[p.name]:raise SystemExit(f'Approved source changed: {p.name}; re-audit exact crop')
    shop=Image.open(SHOP).convert('RGB');coffer_atlas=Image.open(CHEST).convert('RGBA')
    assert shop.size==(1881,836) and coffer_atlas.size==(1774,887)
    # Deliberately new peripheral perspective: the actual jewelry/treasure
    # stalls to the right, not the broad central market destination crop.
    source=shop.crop(CROP).resize(SIZE,Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(0.65))
    w,h=SIZE;y,x=np.mgrid[0:h,0:w];nx=x/(w-1);ny=y/(h-1)
    # Natural exposure separation and quiet lower-left native label area.
    # No simulated loot glows or rarity colors; hue stays the original scene.
    light=.37 + .31*nx + .06*(1-ny) - .12*ny
    light-=.08*((nx-.65)**2+(.7*ny-.35)**2)
    backdrop=Image.fromarray(np.clip(np.array(source)*light[...,None],0,255).astype(np.uint8),'RGB').convert('RGBA')
    # Foreground is the real closed chest state, directly cropped from the
    # original paired atlas. Preserve the source blue gemstone.
    chest=coffer_atlas.crop(COFFER);a=np.array(chest);a[a[...,3]<=12]=0;chest=Image.fromarray(a,'RGBA')
    scale=COFFER_WIDTH/chest.width
    chest=chest.resize((COFFER_WIDTH,round(chest.height*scale)),Image.Resampling.LANCZOS)
    xx,yy=PLACEMENT;bottom=yy+chest.height
    # Tight contact shadow plus a soft penumbra, grounded on the scene floor.
    shadow=Image.new('RGBA',SIZE);d=ImageDraw.Draw(shadow)
    d.ellipse((xx+4,bottom-13,xx+chest.width+12,bottom+24),fill=(5,8,11,166))
    shadow=shadow.filter(ImageFilter.GaussianBlur(11));backdrop.alpha_composite(shadow)
    contact=Image.new('RGBA',SIZE);d=ImageDraw.Draw(contact)
    d.ellipse((xx+14,bottom-7,xx+chest.width-4,bottom+6),fill=(5,8,11,172))
    backdrop.alpha_composite(contact.filter(ImageFilter.GaussianBlur(4)))
    backdrop.alpha_composite(chest,PLACEMENT)
    output=DIR/'b12_city_treasury_card.webp';backdrop.convert('RGB').save(output,'WEBP',lossless=True,quality=80,method=6,exact=True)
    assert Image.open(output).size==SIZE
    proof={'source_shop':{'path':str(SHOP.relative_to(ROOT)),'git_blob':blob(SHOP),'sha256':sha256(SHOP),'crop_xyxy':CROP},'source_closed_chest':{'path':str(CHEST.relative_to(ROOT)),'git_blob':blob(CHEST),'sha256':sha256(CHEST),'crop_xyxy':COFFER,'original_blue_gem':True},'manual_derivative':True,'chest_placement_xy':PLACEMENT,'chest_dimensions':list(chest.size),'output':str(output.relative_to(ROOT)),'dimensions':SIZE,'sha256':sha256(output),'bytes':output.stat().st_size,'runtime_role':'City packs/treasury destination only, native text/controls, no specific reward or rarity represented'}
    (ROOT/'assets/art/source/b12_city_treasury_card.json').write_text(json.dumps(proof,indent=2)+'\n')
    print(json.dumps(proof,indent=2))
if __name__=='__main__':main()
