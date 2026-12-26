#!/usr/bin/env python3
"""Prepare the 26 accepted recovered owner PNGs and two approved manual beta drafts.
Source archive is preserved in the owner's Library; supply its exact bytes or
use the checked-in pristine source copies. Hand-authored per-pose anchor and
weapon interior coordinates follow real geometry; no random/AI art, borrowed
body parts, generated placeholders or recoloring of any source pixel.
"""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
import argparse,hashlib,io,json,re,zipfile
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
MAN=ROOT/'docs/RECOVERED_HERO_ASSETS.json'
RAW=ROOT/'assets/art/source/recovered_owner'; DST=ROOT/'assets/art/generated'
# x body/pelvis center, scalp y, actual sole baseline y, face center x,
# optional standing-equivalent physical height (from same character head/body
# measurements in actual idle/attack). Not bounding box size or wing extent.
ANCHORS={
3:(573,95,1518,580,None),4:(535,27,1479,530,None),5:(470,297,1467,443,1282),6:(580,6,893,785,1468),
7:(571,99,1517,580,None),8:(523,27,1481,528,None),9:(575,98,1518,580,None),10:(530,27,1481,531,None),
11:(566,3,888,782,1468),12:(570,98,1518,584,None),13:(466,296,1459,444,1282),14:(575,96,1518,580,None),
15:(810,80,1018,793,None),16:(572,5,889,785,1468),17:(530,29,1480,527,None),18:(813,19,1014,779,None),
19:(468,300,1476,447,1282),20:(535,27,1480,528,None),21:(810,71,1016,799,None),22:(573,6,891,783,1468),
23:(815,42,1014,778,None),24:(464,268,1493,440,1284),25:(787,78,888,864,1410),26:(575,6,886,786,1468),
27:(779,151,1017,764,1162),28:(467,300,1494,443,1320),
}
# Berserker blade interior only, excluding hands, grip, face, pommel and guard.
# Small closed polygons deliberately keep inside the visible metal at overlaps.
B={
3:[[(17,14),(137,17),(489,157),(480,174),(480,199),(475,215),(458,235),(432,228),(420,211),(400,221),(351,235),(116,106),(55,53)],[(648,225),(694,245),(687,255),(673,267),(636,257)]],
7:[[(16,14),(141,17),(493,155),(482,177),(480,202),(493,220),(485,250),(465,263),(393,233),(115,106),(53,53)],[(643,226),(694,246),(682,272),(636,251)]],
9:[[(16,15),(139,17),(491,157),(480,180),(480,207),(468,231),(455,241),(430,233),(406,224),(354,235),(114,107),(53,53)],[(645,226),(693,246),(681,265),(634,254)]],
12:[[(18,13),(151,18),(174,42),(320,88),(335,112),(365,106),(384,129),(398,120),(414,145),(433,137),(447,155),(463,151),(492,171),(482,204),(465,221),(432,214),(404,197),(350,183),(313,177),(108,111),(54,53)],[(647,224),(684,233),(677,250),(643,244)]],
14:[[(18,15),(143,17),(489,151),(482,171),(480,195),(464,215),(442,218),(420,205),(392,211),(346,222),(115,105),(53,53)],[(645,223),(690,238),(674,258),(636,248)]],
15:[[(272,12),(389,13),(720,120),(712,142),(704,158),(697,173),(666,168),(599,143),(477,113),(350,72)],[(830,156),(866,168),(856,182),(825,174)]],
21:[[(338,15),(437,17),(736,115),(726,140),(717,156),(704,173),(675,166),(595,140),(471,106),(416,80)],[(857,157),(903,169),(894,185),(847,179)]],
11:[[(1010,432),(1616,616),(1739,696),(1602,704),(982,522)]],
6:[[(1027,410),(1624,603),(1742,695),(1595,695),(1000,517),(1012,480),(1040,465)]],
16:[[(1022,438),(1622,623),(1739,697),(1605,700),(1001,524)]],
22:[[(1040,447),(1108,477),(1153,493),(1193,503),(1265,528),(1612,629),(1740,728),(1592,722),(1008,531),(1030,510)]],
26:[[(1109,451),(1605,604),(1734,685),(1580,682),(1052,541),(1063,511),(1081,484)]],
25:[[(1110,508),(1190,545),(1360,624),(1555,716),(1643,742),(1736,815),(1622,796),(1507,747),(1341,676),(1160,606),(1096,577),(1099,549)]],
}
# Real bow centerline guides: (x,y) on actual wood, upper and lower excluding
# occluded leather grip/hand. For transparent isolated limb use source alpha
# run following it; on winged art use narrow hand-authored varying core width.
A={
8:([(866,56),(846,71),(835,109),(842,152),(866,200),(893,255),(916,315),(927,371),(923,415),(908,466),(892,510),(883,560)],[(875,715),(887,760),(900,815),(907,870),(907,928),(898,997),(877,1060),(853,1122),(824,1188),(797,1251),(783,1305),(781,1360),(788,1394)]),
10:([(903,54),(875,68),(851,106),(863,150),(887,201),(922,253),(946,307),(958,350),(950,394),(931,444),(914,486),(900,530),(895,564)],[(884,734),(895,781),(910,823),(922,875),(928,931),(919,990),(902,1040),(880,1100),(852,1160),(819,1221),(794,1275),(788,1325),(797,1365),(823,1385)]),
4:([(918,49),(882,75),(869,105),(864,125),(873,150),(881,175),(895,200),(923,250),(943,300),(955,350),(957,400),(951,450),(932,475),(915,500),(903,525),(900,550),(896,566)],[(880,719),(877,750),(872,775),(879,800),(888,825),(898,850),(907,875),(916,900),(918,950),(912,1000),(900,1050),(886,1100),(866,1150),(842,1200),(816,1250),(805,1275),(795,1300),(789,1325),(788,1350),(793,1375),(812,1400),(818,1412)]),
17:([(928,47),(890,53),(852,93),(852,127),(867,167),(897,210),(926,252),(954,292),(960,332),(950,377),(934,421),(908,457),(889,492),(898,530),(900,565)],[(877,724),(868,757),(867,785),(888,818),(911,856),(925,897),(932,942),(920,996),(899,1050),(871,1103),(835,1161),(808,1218),(790,1271),(785,1328),(799,1364),(835,1387)]),
20:([(906,24),(917,52),(881,81),(842,108),(845,145),(864,190),(898,230),(922,276),(940,319),(954,351),(947,397),(925,446),(906,476),(890,510),(887,557)],[(884,714),(870,750),(866,785),(888,825),(909,871),(933,917),(938,963),(925,1015),(903,1064),(871,1111),(840,1158),(818,1212),(799,1270),(786,1326),(792,1373),(815,1402),(846,1412)]),
18:([(1067,19),(1039,41),(1019,70),(1018,99),(1031,133),(1047,165),(1071,205),(1091,244),(1101,274),(1095,298),(1076,331),(1057,353),(1054,379)],[(1052,496),(1055,523),(1070,554),(1091,584),(1104,617),(1100,654),(1088,692),(1066,734),(1043,775),(1018,817),(1001,858),(990,901),(999,934),(1022,962)]),
23:([(1072,13),(1046,19),(1018,46),(1005,82),(1007,108),(1020,140),(1043,179),(1062,216),(1077,249),(1081,276),(1070,310),(1045,339),(1036,368),(1038,397)],[(1038,518),(1034,539),(1046,565),(1065,593),(1076,629),(1070,671),(1054,709),(1031,749),(1008,791),(989,836),(979,875),(980,911),(989,943),(1006,963)]),
13:([(838,56),(812,65),(794,101),(796,135),(810,171),(842,211),(875,257),(896,305),(907,356),(910,421)],[(907,585),(911,626),(910,670),(901,720),(884,770),(860,811),(831,852),(803,894),(785,932),(786,970),(797,987)]),
19:([(856,75),(826,80),(805,108),(799,142),(808,179),(832,214),(863,252),(895,296),(918,343),(919,383),(916,421)],[(912,588),(926,628),(931,670),(923,715),(906,757),(878,800),(841,840),(805,878),(789,916),(791,944),(813,965),(839,972)]),
5:([(815,90),(784,104),(763,135),(770,163),(783,187),(808,213),(840,237),(870,271),(900,311),(916,349),(925,381),(920,414),(903,435)],[(906,579),(913,610),(930,645),(933,675),(924,707),(904,745),(877,780),(848,811),(816,843),(793,875),(774,905),(770,937),(789,963),(813,972)]),
24:([(860,37),(829,40),(805,57),(788,87),(790,121),(805,157),(831,185),(860,212),(892,248),(914,288),(923,326),(917,358),(899,386),(886,408)],[(897,571),(901,604),(918,641),(937,674),(936,709),(922,747),(899,784),(870,817),(835,848),(805,878),(793,913),(804,945),(839,973)]),
28:([(845,30),(858,58),(835,88),(804,112),(788,138),(792,165),(814,195),(843,226),(871,252),(898,286),(917,323),(927,356),(911,389),(890,412),(888,448)],[(890,571),(888,606),(907,642),(932,679),(939,714),(934,751),(908,786),(881,815),(851,846),(822,876),(798,906),(783,943),(787,977),(807,1012),(840,1041)]),
27:([(1103,8),(1070,15),(1050,43),(1047,72),(1055,100),(1075,128),(1100,150),(1128,178),(1148,209),(1151,234),(1144,260),(1138,285)],[(1148,403),(1157,430),(1172,458),(1182,486),(1177,514),(1160,545),(1137,575),(1110,604),(1090,631),(1081,658),(1087,681),(1100,701),(1125,709)]),
}
# Only visible shaft past the face and the arrowhead, never quiver or string.
ARROW={13:(520,451,982),19:(525,447,997),5:(523,449,997),24:(526,425,997),28:(520,454,986),27:(829,300,1228)}
# Manual drafts keep the exact legendary attack pose, same physical anchors.
ANCHORS[29]=ANCHORS[25];ANCHORS[30]=ANCHORS[27]
B[29]=B[25];A[30]=A[27];ARROW[30]=ARROW[27]
WING={18,23,27,30}

def sha(b):return hashlib.sha256(b).hexdigest()
def alpha_run_mask(a,guide):
    out=np.zeros_like(a);xx,yy=zip(*guide)
    for y in range(max(0,yy[0]),min(a.shape[0],yy[-1]+1)):
        cx=float(np.interp(y,yy,xx));row=a[y]>2
        edge=np.where(np.r_[False,row,False][1:]!=np.r_[False,row,False][:-1])[0]
        # Do not let a connected cape/hand/body become a weapon. Narrow
        # detached runs only, guided along actual visible limb center.
        cand=[(int(l),int(r)) for l,r in zip(edge[::2],edge[1::2]) if 2<=r-l<=86 and abs((l+r)*.5-cx)<=46]
        if cand:
            l,r=min(cand,key=lambda q: abs((q[0]+q[1])*.5-cx)-min(q[1]-q[0],35)*.13)
            if r-l>=3:out[y,l:r]=255
    return out

def mask_for(index,im,a):
    m=Image.new('L',im.size);d=ImageDraw.Draw(m)
    if index in B:
        for p in B[index]:d.polygon(p,fill=255)
    else:
        if index in WING:
            # Hand trace visible core on winged poses where source alpha is
            # contiguous with feathers. Exclude grip, body, wings and string.
            for g in A[index]:
                d.line(g,fill=255,width=13,joint='curve')
        else:
            for g in A[index]:m=Image.fromarray(np.maximum(np.asarray(m),alpha_run_mask(a,g)));d=ImageDraw.Draw(m)
        if index in ARROW:
            x,y,e=ARROW[index];d.line((x,y,e-23,y),fill=255,width=3);d.polygon([(e-26,y-6),(e,y),(e-26,y+6),(e-17,y)],fill=255)
    ma=np.minimum(np.asarray(m.filter(ImageFilter.GaussianBlur(.35))),a);ma[ma<=2]=0
    assert np.count_nonzero(ma>128)>2000,(index,np.count_nonzero(ma>128))
    return ma

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--archive',type=Path);ap.add_argument('--review',type=Path);ap.add_argument('--draft-dir',type=Path);ap.add_argument('--only',type=int,nargs='+');args=ap.parse_args()
    m=json.loads(MAN.read_text());RAW.mkdir(parents=True,exist_ok=True)
    z=None
    if args.archive:
        assert sha(args.archive.read_bytes())==m['archive_sha256'];z=zipfile.ZipFile(args.archive)
    data={}
    for row in m['assets']:
        src=row['source'];k=row['asset_key'];i=src.get('archive_index')
        if not i:i=29 if row['class_id']=='berserker' else 30
        if args.only and i not in args.only:continue
        p=RAW/(k+'.png')
        if src.get('archive_index'):b=z.read(src['archive_member']) if z else p.read_bytes()
        else:b=(args.draft_dir/src['path']).read_bytes() if args.draft_dir else p.read_bytes()
        assert sha(b)==row['sha256'] and len(b)==row['size_bytes'];p.write_bytes(b)
        im=Image.open(io.BytesIO(b)).convert('RGBA');raw=np.asarray(im).copy();a=raw[:,:,3].copy()
        # Only negligible alpha fringe <=2/255. The previously approved
        # wide elite attack used <=7 cleanup; retain that exact threshold.
        lim=7 if i==6 else 2;a[a<=lim]=0
        im.putalpha(Image.fromarray(a,'L'));im.save(DST/(k+'.png'),optimize=True)
        ma=mask_for(i,im,a);out=Image.new('RGBA',im.size,(255,255,255,0));out.putalpha(Image.fromarray(ma,'L'));out.save(DST/(k+'_weapon_mask.png'),optimize=True)
        assert np.array_equal(np.asarray(im)[:,:,:3],raw[:,:,:3])
        assert np.array_equal(np.asarray(im)[:,:,3][raw[:,:,3]>lim],raw[:,:,3][raw[:,:,3]>lim]);assert np.max(ma.astype(np.int16)-a.astype(np.int16))<=0
        box=im.getchannel('A').getbbox();bx,hd,ft,hx,ref=ANCHORS[i];data[k]=[im.width,im.height,bx,hd,ft,hx,*box]+([ref] if ref else [])
        if args.review:
            args.review.mkdir(exist_ok=True,parents=True);tint=Image.new('RGBA',im.size,(255,20,124,0));tint.putalpha(Image.fromarray((ma.astype(np.float32)*.66).astype(np.uint8)));vis=Image.new('RGBA',im.size,(23,29,39,255));vis.alpha_composite(im);vis.alpha_composite(tint);vis.thumbnail((780,650),Image.Resampling.LANCZOS);vis.convert('RGB').save(args.review/f'{i:02d}-{k}.jpg',quality=93)
        print(f'{i:02d} {k} {box} weapon={np.count_nonzero(ma>128)} SHA {row["sha256"][:12]}')
    assert len(data)==(len(args.only) if args.only else 28)
    p=ROOT/'scripts/art_body_anchors.gd';s=p.read_text();lines=s.splitlines();names=set(data);lines=[l for l in lines if not any(l.startswith(f'\t"{k}":') for k in names)]
    end=lines.index('}');lines[end:end]=[f'\t"{k}":{json.dumps(v,separators=(",", ":"))},' for k,v in sorted(data.items())];p.write_text('\n'.join(lines)+'\n')
    if z:z.close()
if __name__=='__main__':main()
