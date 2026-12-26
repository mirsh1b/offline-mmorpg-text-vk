"""Generate Godot source anchor data from independently inspected art metadata.
Input: manual_raster_art.py's hero_body_anchors.json, amended after visual QA for any new original poses.
No images are edited. Use measured source pixel coordinates, not image extents as body height.
"""
import argparse,json
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument('manifest',type=Path)
p.add_argument('--output',type=Path,default=Path(__file__).resolve().parents[1]/'scripts/art_body_anchors.gd')
a=p.parse_args()
data=json.loads(a.manifest.read_text())
assert isinstance(data,dict)
lines=['extends RefCounted','## Explicit source-pixel coordinates: width, height, body center X, scalp top, boot sole baseline,','## head center X, content crop left/top/right/bottom. Only negligible alpha fringe is trimmed.','## New original outfits (never wings or staff extents) retain their actual body anchors.','## Optional eleventh value: standing-equivalent physical height for an authored crouched attack.','const DATA:Dictionary={']
for key,v in sorted(data.items()):
 assert key.startswith('hero_') and len(v) in (10,11)
 w,h,bx,top,feet,hx,x0,y0,x1,y1=v[:10]
 if len(v)==11:assert key.endswith("_attack") and v[10]>0
 assert 0<=x0<bx<x1<=w and 0<=y0<=top<feet<=y1<=h and 0<=hx<w
 lines.append('\t"'+key+'":'+str([round(float(x),6) if not isinstance(x,int) else x for x in v])+',')
lines.append('}')
a.output.write_text('\n'.join(lines)+'\n')
