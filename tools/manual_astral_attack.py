"""Manual astral attack proof, owner-supplied source archive only.
Hand-authored source-coordinate masks, color/metal glazing, true idle wing
feather layers, small manually drawn star/crystal detail. No image models.
"""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter,ImageChops
import numpy as np
from scipy import ndimage
import math
R=Path(__file__).resolve().parents[1]
S=R/'assets/art/source/recovered_owner'; P=Path('.')
SOURCE_SLOTS={21:'hero_berserker_prestige_4.png',23:'hero_archer_prestige_4.png',25:'hero_berserker_prestige_3_attack.png',27:'hero_archer_prestige_3_attack.png'}
BG=(24,30,42,255)

def clean(im):
    a=np.asarray(im.getchannel('A')).copy()
    lab,n=ndimage.label(a>128); cnt=np.bincount(lab.ravel());cnt[0]=0
    main=lab==cnt.argmax()
    # retain real attached antialias and tiny nearby feather/string tips,
    # remove isolated diffuse alpha speckles outside the actual silhouette.
    near=ndimage.binary_dilation(main,iterations=4)
    a=np.where(near,a,0).astype(np.uint8)
    out=im.copy();out.putalpha(Image.fromarray(a));return out

def load(i):return clean(Image.open(S/SOURCE_SLOTS[i]).convert('RGBA'))

def mask(size,polys,blur=0.6):
    f=2;m=Image.new('L',(size[0]*f,size[1]*f),0);d=ImageDraw.Draw(m)
    for ps in polys:d.polygon([(round(x*f),round(y*f)) for x,y in ps],fill=255)
    m=m.resize(size,Image.Resampling.LANCZOS)
    if blur:m=m.filter(ImageFilter.GaussianBlur(blur))
    return m

def slice_poly(im,polys,blur=0.5):
    out=im.copy();out.putalpha(ImageChops.multiply(im.getchannel('A'),mask(im.size,polys,blur)));return out

def save_view(im,n,w=1100):
    thumb=im.copy();thumb.thumbnail((w,w),Image.Resampling.LANCZOS)
    bg=Image.new('RGBA',thumb.size,BG);bg.alpha_composite(thumb);bg.convert('RGB').save(P/n,quality=95)

# Each hand-traced central body retains the complete actual legendary attack
# head, hands, torso and stance. Outer legendary feather panels are isolated
# from it so actual matching astral feathers can be placed behind that body.
B_BODY=[
 [(560,205),(572,170),(610,154),(618,110),(640,151),(646,75),(675,126),(694,96),(720,139),(745,126),(772,177),(782,130),(795,94),(825,70),(874,73),(910,90),(933,120),(937,161),(930,192),(945,207),(923,225),(905,227),(938,218),(965,219),(984,236),(998,275),(986,298),(999,327),(1000,357),(1009,383),(1010,411),(1020,436),(1019,470),(1035,489),(1018,528),(982,543),(950,521),(936,560),(945,591),(980,630),(992,671),(1015,703),(1035,744),(1068,779),(1114,808),(1150,843),(1150,893),(929,896),(928,854),(911,819),(897,778),(870,738),(839,700),(816,662),(795,625),(739,605),(706,605),(680,638),(654,686),(632,731),(590,770),(543,795),(501,819),(453,808),(463,774),(486,739),(458,753),(415,778),(387,770),(398,740),(350,750),(300,775),(257,756),(288,708),(243,737),(213,716),(180,768),(160,803),(156,833),(222,860),(213,897),(126,895),(128,862),(146,818),(182,771),(230,724),(271,682),(311,643),(344,606),(369,574),(319,589),(263,635),(208,672),(173,692),(183,648),(233,592),(270,565),(216,572),(159,607),(138,639),(114,636),(134,583),(178,541),(215,504),(270,477),(317,455),(282,460),(218,454),(247,425),(309,413),(370,417),(409,425),(464,416),(509,390),(552,367),(584,330),(575,291),(561,266),(576,238)],
 # intact blade/hilt/crossguard, traced separately to omit back feathers
 [(790,451),(842,459),(907,469),(991,484),(1023,466),(1037,443),(1039,419),(1020,397),(1058,406),(1080,425),(1097,453),(1096,475),(1107,501),(1140,516),(1190,540),(1360,626),(1555,721),(1691,780),(1746,821),(1640,801),(1510,752),(1340,683),(1160,610),(1110,589),(1092,574),(1080,570),(1058,590),(1036,615),(1013,620),(977,593),(992,585),(1017,562),(1026,528),(1000,521),(933,513),(858,501),(800,483)],
 # Real left shin/foot, not a crop from a different pose.
 [(487,600),(472,647),(446,680),(412,703),(386,728),(355,748),(326,768),(299,792),(268,822),(247,842),(238,866),(230,895),(128,896),(130,858),(145,828),(177,791),(214,750),(251,714),(287,682),(323,652),(355,614),(400,590)]
]
A_BODY=[
 [(475,270),(489,259),(525,253),(568,260),(600,262),(632,272),(661,272),(679,252),(684,240),(664,225),(668,193),(696,166),(729,151),(781,146),(808,161),(825,180),(835,205),(828,231),(824,260),(815,276),(840,284),(858,295),(899,298),(916,315),(967,316),(1006,309),(1060,309),(1110,304),(1142,287),(1164,286),(1176,303),(1175,327),(1164,346),(1150,356),(1131,356),(1100,363),(1060,374),(1008,371),(965,367),(933,360),(907,379),(888,396),(881,428),(870,463),(904,508),(930,551),(958,599),(962,625),(950,647),(978,683),(1005,720),(1020,753),(1043,787),(1059,829),(1074,870),(1090,917),(1120,953),(1160,970),(1170,1001),(1150,1023),(1038,1023),(1005,990),(1006,951),(982,916),(970,875),(958,839),(938,806),(920,761),(889,725),(859,690),(833,669),(804,664),(780,697),(765,732),(738,765),(711,802),(694,847),(665,896),(628,943),(593,974),(572,1018),(471,1023),(462,1001),(467,968),(485,939),(508,902),(522,866),(539,827),(563,795),(584,752),(610,715),(624,687),(579,708),(558,740),(519,777),(482,809),(450,823),(425,815),(433,786),(394,833),(370,888),(359,936),(343,972),(327,950),(327,912),(304,874),(289,825),(288,775),(307,725),(286,695),(281,667),(302,628),(319,592),(350,566),(386,558),(373,537),(360,517),(366,485),(391,449),(435,425),(482,411),(503,397),(527,375),(546,350),(511,343),(481,322),(470,300)],
 # actual draw-arm hand, narrow arrow shaft and bow are retained.
 # Bow's fine string is manually restored underneath hand, no new arrow.
 [(1060,3),(1121,0),(1122,19),(1091,19),(1065,43),(1052,72),(1055,101),(1077,128),(1113,153),(1152,181),(1173,208),(1184,238),(1173,260),(1159,275),(1149,293),(1147,316),(1148,351),(1158,388),(1176,417),(1190,445),(1198,479),(1190,511),(1170,540),(1145,572),(1118,601),(1094,630),(1088,655),(1092,681),(1107,698),(1125,704),(1139,702),(1133,713),(1111,716),(1092,708),(1078,693),(1072,668),(1074,640),(1084,616),(1100,593),(1118,570),(1137,542),(1150,516),(1159,489),(1158,461),(1145,434),(1134,406),(1129,378),(1126,350),(1126,322),(1127,295),(1129,278),(1144,253),(1151,231),(1148,211),(1133,187),(1104,163),(1075,145),(1048,119),(1036,92),(1037,65),(1046,38)],
 [(690,290),(1231,290),(1234,306),(690,307)]
]
# Actual astral left wing texture cut from matching idle only (no head/body).
# The corresponding right wing uses its mirrored source feather texture with
# subtly different stretch; the central root is hidden behind the intact pose.
B_WING=[[(0,100),(240,100),(330,112),(418,111),(465,120),(500,166),(548,193),(598,206),(645,214),(625,256),(583,291),(566,336),(556,374),(535,421),(505,482),(466,518),(418,553),(393,590),(365,643),(340,702),(310,775),(304,1000),(0,1024)]]
A_WING=[[(0,0),(385,0),(414,30),(443,73),(474,100),(503,144),(545,176),(585,202),(635,220),(623,249),(594,276),(570,311),(557,352),(520,390),(486,418),(444,456),(418,500),(389,548),(351,593),(325,654),(310,810),(0,1024)]]

def color_mask(im,polys,kind,protect=None):
    """Manually glazed metal/cloth while retaining source highlights, engraved
    gold/skin and original silhouettes. Region masks, not a global recolor."""
    arr=np.array(im).astype(np.float32);rgb=arr[:,:,:3];r,g,b=[rgb[:,:,i] for i in range(3)]
    m=np.asarray(mask(im.size,polys,4.0 if kind.startswith('A') else 2.2)).astype(np.float32)/255
    if protect:
        m*=1-np.asarray(mask(im.size,protect,1.4)).astype(np.float32)/255
    v=np.max(rgb,axis=2)/255
    l=(r*.32+g*.53+b*.15)/255
    # Preserve the ornate gold edges, not just hue shift every pixel.
    gold=np.clip((g/(r+1)-0.58)/0.28,0,1)*np.clip((r-b-12)/45,0,1)*np.clip((r-35)/100,0,1)
    if kind.startswith('B'):
        red=np.clip((r-g-5)/30,0,1)*np.clip((r-b-3)/25,0,1)
        w=m*red*(1-gold*.97)
        t=np.clip((v-.045)/.86,0,1)**.78
        if kind=='Bgem':
            lo=np.array([9,32,115]);hi=np.array([206,242,255]);t=np.clip((v-.02)/.84,0,1)**.7;w=m*.96*(1-gold)
        elif kind=='Bmetal':
            lo=np.array([34,39,65]);hi=np.array([232,238,250]);t=np.clip((v-.02)/.88,0,1)**.57
        elif kind=='Bivory':
            lo=np.array([40,40,65]);hi=np.array([245,244,240]);t=np.clip((v-.02)/.9,0,1)**.60
        elif kind=='Bblade':
            lo=np.array([22,38,86]);hi=np.array([155,204,255]);t=np.clip((v-.025)/.86,0,1)**.65
        else:
            lo=np.array([16,21,56]);hi=np.array([100,128,222]);t=np.clip((v-.02)/.9,0,1)**.78
    else:
        # Green/neutral plate shading lifted into pearl silver; gold edges
        # and actual face/skin stay original. Cloth keeps deeper teal tones.
        non_gold=1-gold*.96
        if kind=='Ametal':
            w=m*non_gold*.86
            t=np.clip((l*.70+v*.30-.025)/.77,0,1)**.57
            lo=np.array([30,39,50]);hi=np.array([241,247,247])
        elif kind=='Aivory':
            w=m*non_gold*.9
            t=np.clip((l*.63+v*.37-.02)/.8,0,1)**.65
            lo=np.array([32,45,59]);hi=np.array([244,240,226])
        elif kind=='Atrousers':
            w=m*non_gold*.83
            t=np.clip((l*.75+v*.25-.015)/.74,0,1)**.57
            lo=np.array([25,30,40]);hi=np.array([225,225,222])
        elif kind=='Abow':
            green=np.clip((g-r+14)/32,0,1)*np.clip((g-b+26)/48,0,1)
            w=m*green*non_gold*.88
            t=np.clip((v-.015)/.70,0,1)**.50
            lo=np.array([18,60,65]);hi=np.array([141,243,235])
        else:
            green=np.clip((g-r+16)/38,0,1)
            w=m*green*non_gold*.90
            t=np.clip((l*.85+v*.15-.005)/.8,0,1)**.62
            lo=np.array([11,28,40]);hi=np.array([81,149,148])
    target=lo[None,None,:]+t[:,:,None]*(hi-lo)[None,None,:]
    arr[:,:,:3]=rgb*(1-w[:,:,None])+target*w[:,:,None]
    return Image.fromarray(np.uint8(np.clip(arr,0,255)),mode='RGBA')

# Exact region glazing: preserve actual face/arms, scarf and real gold filigree.
B_SKIN=[[(780,65),(915,65),(948,145),(936,214),(885,255),(789,242),(762,171)],
[(649,220),(727,214),(774,275),(770,325),(738,341),(690,320),(649,287)],
[(860,265),(941,260),(985,311),(987,363),(962,380),(905,363),(858,325)],
[(765,184),(866,205),(929,225),(905,274),(844,300),(779,269),(737,235)]]
B_METAL=[
 [(553,120),(756,87),(794,175),(769,235),(716,229),(652,223),(599,280),(550,247)],
 [(883,221),(986,217),(1005,290),(945,290),(899,262)],
 [(590,286),(693,275),(743,316),(786,358),(832,380),(870,429),(861,473),(843,483),(793,484),(729,426),(690,369),(614,359)],
 [(910,343),(982,337),(1018,420),(1031,477),(987,492),(944,475),(916,427)],
 [(370,579),(491,551),(516,599),(475,653),(393,720),(330,746),(306,699),(341,645)],
 [(125,895),(130,845),(177,791),(214,748),(252,710),(296,681),(340,656),(407,637),(442,655),(407,705),(365,731),(326,765),(290,797),(254,835),(231,895)],
 [(788,539),(850,545),(925,577),(986,655),(1033,740),(1093,802),(1157,834),(1155,895),(916,895),(915,826),(875,745),(831,659)],
 [(587,285),(744,270),(815,290),(889,288),(884,365),(800,384),(706,371),(692,399),(650,425),(606,414),(570,390),(603,363)]
]
B_CLOTH=[[(110,430),(300,400),(570,390),(665,430),(730,480),(706,650),(648,790),(440,821),(262,782),(141,719),(120,547)]]
B_IVORY=[[(495,492),(527,485),(548,497),(507,531),(476,560),(455,584),(429,607),(408,613),(365,590),(328,593),(354,572),(391,548),(444,522)],
 [(624,497),(653,496),(665,511),(654,563),(635,625),(614,671),(592,709),(567,714),(578,683),(595,626),(611,564)],
 [(720,488),(762,487),(795,509),(797,530),(757,549),(723,560),(698,536),(694,511)]]
B_BLADE=[[(1082,487),(1145,497),(1745,822),(1635,810),(1110,575),(1060,557)]]
A_SKIN=[[(668,147),(835,137),(851,250),(813,292),(689,289),(650,235)],
[(1127,278),(1186,280),(1186,360),(1126,360)],
[(705,283),(745,277),(763,315),(715,337),(680,327)]]
A_METAL=[
 [(470,250),(586,239),(690,276),(720,317),(675,339),(605,335),(547,341),(481,328)],
 [(849,282),(986,302),(1088,291),(1149,307),(1146,360),(1062,380),(1010,371),(939,375),(882,358)],
 [(603,312),(693,287),(803,278),(873,314),(891,374),(860,477),(721,479),(647,419)],
 [(691,470),(819,474),(852,502),(848,530),(808,526),(747,525),(687,526),(651,517),(665,490)],
 [(552,702),(632,694),(673,737),(641,792),(609,828),(577,875),(560,933),(541,1017),(460,1023),(465,958),(500,901),(522,837),(540,780)],
 [(905,675),(971,694),(1032,755),(1067,841),(1076,918),(1118,968),(1155,981),(1155,1021),(1003,1023),(1005,950),(965,875),(944,817),(913,750)]
]
A_CLOTH=[[(300,400),(616,349),(687,411),(679,487),(589,657),(544,721),(441,827),(349,979),(284,941),(260,793),(269,650)]]
A_IVORY=[[(670,510),(715,508),(721,564),(705,597),(681,633),(662,654),(628,669),(604,669),(635,640),(655,601)],
 [(790,511),(810,516),(844,545),(883,581),(924,626),(904,639),(864,642),(843,607),(830,575)],
 [(766,528),(789,525),(810,550),(812,609),(789,650),(769,621)],
 [(721,542),(748,534),(759,554),(756,620),(748,682),(733,712),(717,672),(703,647)]]
A_TROUSERS=[[(851,646),(884,633),(928,638),(945,659),(934,688),(918,704),(900,715),(875,693)],[(620,694),(647,671),(677,666),(694,674),(680,695),(659,712),(641,721),(622,718)]]
A_BOW=[[(1030,0),(1150,0),(1167,250),(1176,350),(1194,438),(1130,529),(1098,620),(1151,723),(1020,735),(1010,552),(1092,420),(1090,278),(1030,140)]]

def bow_string(im):
    # The source string is isolated from the discarded wing; retrace the same
    # endpoints and draw-hand line in a delicate metallic thread at supersampling.
    f=3;lay=Image.new('RGBA',(im.width*f,im.height*f));d=ImageDraw.Draw(lay)
    p=[(round(x*f),round(y*f)) for x,y in [(1046,73),(741,300),(1085,651)]]
    d.line(p,fill=(61,57,38,235),width=5*f//2)
    d.line(p,fill=(238,222,171,255),width=f)
    lay=lay.resize(im.size,Image.Resampling.LANCZOS);lay.alpha_composite(im)
    return lay

def paint_body(i):
    im=load(i);body=slice_poly(im,B_BODY if i==25 else A_BODY)
    if i==25: body=clean(body) # Remove only disconnected remnants of discarded red feathers.
    save_view(body, 'B-body-mask.jpg' if i==25 else 'A-body-mask.jpg')
    if i==25:
        body=color_mask(body,B_METAL,'Bmetal',B_SKIN)
        body=color_mask(body,B_IVORY,'Bivory',B_SKIN)
        body=color_mask(body,B_CLOTH,'Bcloth',B_SKIN)
        body=color_mask(body,B_BLADE,'Bblade')
        gems=[[(704,427),(714,425),(720,438),(717,451),(708,456),(701,444)],[(747,299),(751,289),(760,293),(762,305),(755,316),(748,309)],[(1041,520),(1052,511),(1064,517),(1068,530),(1056,543),(1045,537)],[(872,571),(881,563),(889,571),(890,584),(881,593),(872,582)]]
        body=color_mask(body,gems,'Bgem')
    else:
        body=color_mask(body,A_CLOTH,'Acloth',A_SKIN)
        body=color_mask(body,A_METAL,'Ametal',A_SKIN)
        body=color_mask(body,A_TROUSERS,'Atrousers',A_SKIN)
        body=color_mask(body,A_IVORY,'Aivory',A_SKIN)
        body=color_mask(body,A_BOW,'Abow')
        body=bow_string(body)
    return body

def wing(i,polygon,anchor,scale_x,scale_y):
    im=load(i);cut=slice_poly(im,polygon)
    a=np.asarray(cut.getchannel('A'));ys,xs=np.where(a>32)
    bbox=(max(0,int(xs.min())-3),max(0,int(ys.min())-3),min(im.width,int(xs.max())+4),min(im.height,int(ys.max())+4))
    cut=cut.crop(bbox);xy=((anchor[0]-bbox[0])*scale_x,(anchor[1]-bbox[1])*scale_y)
    cut=cut.resize((round(cut.width*scale_x),round(cut.height*scale_y)),Image.Resampling.LANCZOS)
    return cut,xy

def stars(im,groups,theme):
    f=3;lay=Image.new('RGBA',(im.width*f,im.height*f));d=ImageDraw.Draw(lay)
    def p(x,y):return round(x*f),round(y*f)
    for nodes in groups:
        d.line([p(x,y) for x,y,r in nodes],fill=(214,190,127,178),width=2*f//2)
        for x,y,r in nodes:
            # restrained fine engraved points in cloth and blade, aligned by hand
            d.line([p(x-r*1.6,y),p(x+r*1.6,y)],fill=(232,199,131,180),width=f)
            d.line([p(x,y-r*1.6),p(x,y+r*1.6)],fill=(232,199,131,190),width=f)
            d.line([p(x-r*.72,y-r*.72),p(x+r*.72,y+r*.72)],fill=(245,223,174,165),width=f)
            d.line([p(x-r*.72,y+r*.72),p(x+r*.72,y-r*.72)],fill=(245,223,174,165),width=f)
            d.ellipse([p(x-r*.38,y-r*.38),p(x+r*.38,y+r*.38)],fill=(248,240,217,225))
    lay=lay.resize(im.size,Image.Resampling.LANCZOS);lay.putalpha(ImageChops.multiply(lay.getchannel('A'),im.getchannel('A')));result=im.copy();result.alpha_composite(lay);return result

def alpha_comp_at(canvas,im,xy):
    canvas.alpha_composite(im,(round(xy[0]),round(xy[1])))

def compose(cls):
    if cls=='berserker':
        body=paint_body(25);src=21;poly=B_WING;anchor=(635,215);left_target=(700,210);right_target=(960,215)
        l,la=wing(src,poly,anchor,.92,.82);rr,ra=wing(src,poly,anchor,.94,.87)
    else:
        body=paint_body(27);src=23;poly=A_WING;anchor=(630,220);left_target=(665,275);right_target=(845,301)
        l,la=wing(src,poly,anchor,.93,.8);rr,ra=wing(src,poly,anchor,.92,.83)
    save_view(l,cls+'-wing-cut.jpg')
    rr=rr.transpose(Image.Transpose.FLIP_LEFT_RIGHT);ra=(rr.width-ra[0],ra[1])
    out=Image.new('RGBA',body.size)
    alpha_comp_at(out,l,(left_target[0]-la[0],left_target[1]-la[1]))
    alpha_comp_at(out,rr,(right_target[0]-ra[0],right_target[1]-ra[1]))
    if cls=='berserker':
        body=stars(body,[[(510,460,3),(543,451,4),(579,466,3)],[(438,524,4),(467,508,3),(493,511,2)],[(1185,559,3),(1244,588,4),(1279,610,2)],[(1403,668,3),(1461,695,4),(1521,722,2)]],'blue')
    else:
        body=stars(body,[[(434,583,4),(455,602,3),(476,593,2)],[(366,724,3),(385,740,4),(412,723,2)],[(505,497,3),(529,474,3),(552,471,2)]],'teal')
    out.alpha_composite(body)
    out.save(P/f'{cls}-astral-attack-draft.png')
    save_view(out,cls+'-astral-attack-preview.jpg',1200)
    return out
if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser();parser.add_argument('--out',type=Path,required=True);args=parser.parse_args();P=args.out;P.mkdir(parents=True,exist_ok=True)
    compose('berserker');compose('archer')
