"""城市地圖的手繪筆觸（NE-673）：每個地方一張圖，左到右三格——去過的線、只知道有的斷線、底色與亮著的窗。
線是白的，遊戲照「去過／你在這裡／選到」染色。每一格蓋住 data/navigation/city_maps.json 那個地方的 art 範圍，畫到範圍外會報錯。
座標是 1920×1080 畫面的像素：示意圖的 (0, 0) 在 (450, 159)，一個單位 3 像素。
  python tools/assets/city_map_art.py            （需要 pillow、numpy）
"""
import json, math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / 'data/navigation/city_maps.json'
OUT = ROOT / 'art/city_map'
CHAPTER = 'ch1_kasa'
ORIGIN, UNIT = (450, 159), 3
S = 3                     # 先畫大三倍再縮
KEEP = 4 / 3              # 存檔的倍率：2560×1440 的螢幕剛好一比一
INK, WARM = (9, 12, 20), (255, 214, 140)
rng = np.random.default_rng(673)


def wander(n, step=9):
    """慢慢飄的 -1..1，讓線不是尺畫的。"""
    k = max(2, int(n / step) + 2); v = rng.uniform(-1, 1, k); x = np.linspace(0, k - 1, n)
    i = np.minimum(x.astype(int), k - 2); f = x - i; f = f * f * (3 - 2 * f)
    return v[i] * (1 - f) + v[i + 1] * f


def sample(pts, step=2.):
    out = []
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        n = max(1, int(math.hypot(bx - ax, by - ay) / step))
        out += [(ax + (bx - ax) * i / n, ay + (by - ay) * i / n) for i in range(n)]
    return np.array(out + [pts[-1]], float)


def hang(a, b, sag, n=14):
    return [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n + sag * 4 * (i / n) * (1 - i / n)) for i in range(n + 1)]


def ring(x, y, rx, ry, a=0., b=2 * math.pi, n=30):
    return [(x + rx * math.cos(t), y + ry * math.sin(t)) for t in np.linspace(a, b, n)]


class Place:
    """一個地方的筆：lines 是白線，body 是底色。dark＝只知道有，線斷斷續續，細節不畫。"""

    def __init__(s, frame, dark):
        s.dark = dark; s.at = (ORIGIN[0] + frame[0] * UNIT, ORIGIN[1] + frame[1] * UNIT)
        s.size = (frame[2] * UNIT, frame[3] * UNIT)
        s.lines = Image.new('RGBA', (s.size[0] * S, s.size[1] * S), (255, 255, 255, 0)); s.body_ = Image.new('RGBA', s.lines.size, (0, 0, 0, 0))

    def put(s, pts): return [((x - s.at[0]) * S, (y - s.at[1]) * S) for x, y in pts]

    def stroke(s, pts, w=2.4, a=255, rough=.8, taper=True, gaps=0.):
        """一筆：粗細會變、線會飄、頭尾收尖；gaps 是筆斷掉的比例。"""
        p = sample(pts); n = len(p); p[:, 0] += wander(n, 14) * rough; p[:, 1] += wander(n, 14) * rough
        wid = w * (1 + .42 * wander(n, 22) + .12 * wander(n, 4))
        if taper:
            e = np.minimum(np.arange(n), np.arange(n)[::-1]) * 2. / 10.; wid = wid * np.clip(.35 + e * .65, 0, 1)
        keep = np.ones(n, bool) if gaps <= 0 else wander(n, 5) > (-1 + 2 * gaps * .8)
        al = np.clip(a * (1 + .16 * wander(n, 18)), 0, 255); q = s.put(p)
        one = Image.new('L', s.lines.size, 0); d = ImageDraw.Draw(one)
        for i in range(n - 1):
            if not keep[i]: continue
            r = max(.35, wid[i] / 2) * S; c = int(al[i])
            d.line([q[i], q[i + 1]], fill=c, width=max(1, round(r * 2)))
            if r > 1.2: d.ellipse([q[i][0] - r, q[i][1] - r, q[i][0] + r, q[i][1] + r], fill=c)
        old = np.asarray(s.lines.getchannel('A')).astype(float) / 255; new = np.asarray(one).astype(float) / 255
        s.lines.putalpha(Image.fromarray(((1 - (1 - old) * (1 - new)) * 255).astype('uint8')))

    def solid(s, pts, c, a):
        """底色；墨色的底會蓋掉後面已經畫好的線。"""
        m = Image.new('L', s.lines.size, 0); ImageDraw.Draw(m).polygon(s.put(pts), fill=a)
        if c == INK:
            k = np.asarray(s.lines.getchannel('A')).astype(float) * (1 - np.asarray(m) / 255.); s.lines.putalpha(Image.fromarray(k.astype('uint8')))
        s.body_.alpha_composite(Image.merge('RGBA', [Image.new('L', m.size, v) for v in c] + [m]))

    def body(s, pts):
        s.solid(pts, INK, 225)
        s.stroke(pts + [pts[0]], 1.9 if s.dark else 3., 255 if s.dark else 245, 1.1, False, .2 if s.dark else 0)

    def line(s, pts, w=1.5, a=170):
        if not s.dark: s.stroke(pts, w, a, .6)

    def key(s, pts, w=2.2, a=235): s.stroke(pts, 1.7 if s.dark else w, 232 if s.dark else a, .7, True, .12 if s.dark else 0)

    def box(s, x, y, w, h, lw=1.4, a=165, warm=False):
        if warm: s.solid([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], WARM, 150)
        s.line([(x, y), (x + w, y), (x + w, y + h), (x, y + h), (x, y)], lw, a)

    def word(s, x, y, text, size):
        """招牌上的字：用遊戲自己的字型寫。"""
        if s.dark: return
        f = ImageFont.truetype(str(ROOT / 'art/fonts/NestEggTextTC-Regular.otf'), int(size * S)); m = Image.new('L', s.lines.size, 0)
        ImageDraw.Draw(m).text(s.put([(x, y)])[0], text, font=f, anchor='mm', fill=245)
        s.lines.alpha_composite(Image.merge('RGBA', [Image.new('L', m.size, 255)] * 3 + [m]))


def rooftop(P):  # 屋頂（站在當舖上面）
    G=462
    P.key([(486,G),(732,G)],3.4,250); P.line([(490,G+8),(728,G+8)],1.4,140)
    P.body([(508,G-2),(508,402),(502,398),(566,388),(566,G-2)]); P.box(526,420,20,40,1.6,200); P.line([(516,404),(558,398)],1.2,120)  # 樓梯間
    P.body([(590,418),(592,376),(604,366),(640,366),(652,376),(654,418)]); P.line([(592,386),(652,386)]); P.line([(591,404),(653,404)])  # 水塔
    P.line([(604,367),(622,356),(640,367)],1.8,210)
    for x in (596,614,632,648): P.key([(x,419),(x+rng.uniform(-3,3),G-2)],1.9,220)
    P.line([(597,438),(647,424)],1.2,130)
    P.key([(686,G-2),(686,344)],2.4); P.line([(668,358),(704,356)],1.8,220); P.line([(673,370),(699,369)],1.6,200); P.line([(677,382),(695,381)],1.5,190); P.line([(686,398),(708,G-3)],1.1,110)  # 天線
    P.line(hang((566,410),(590,412),6),1.2,150)
    P.line(hang((654,408),(686,410),7),1.2,150)


def pawnshop(P):  # 當舖
    P.body([(500,834),(501,650),(498,474),(717,473),(716,640),(719,834)])
    P.line([(499,536),(716,535)],1.6,170); P.line([(500,602),(716,602)],1.6,170); P.key([(496,684),(722,683)],2.6,235)
    lit={(0,2),(1,0),(1,1)}
    for r,y in enumerate((490,554,619)):
        for c,x in enumerate((524,590,656)):
            h=30+(r==1)*2; P.box(x,y,34,h,1.7,200,(r,c) in lit); P.line([(x+17,y+1),(x+17,y+h-1)],1.1,120)
            if (r+c)%2: P.line([(x-3,y+h+4),(x+38,y+h+4)],1.5,150)
    P.box(560,560,18,13,1.2,150); P.line([(563,573),(561,596),(566,676)],1.1,110)  # 冷氣與滴水
    P.line([(709,476),(708,560),(711,680)],1.8,140)
    P.line([(506,690),(514,706),(706,706),(712,690)],1.8,215)  # 遮雨棚
    for x in range(526,704,15): P.line([(x+rng.uniform(-1,1),690),(x+1,705)],1.,95)
    P.box(518,722,112,74,2.0,225,True)
    for x in range(530,628,12): P.line([(x,724),(x,795)],1.5,170)  # 鐵窗
    P.line([(518,752),(630,752)],1.3,140); P.box(652,722,42,110,2.0,225); P.box(659,732,28,34,1.2,130); P.line(ring(686,784,1.5,1.5),1.6,220)
    P.line([(518,808),(630,808)],1.2,110)
    P.key([(719,612),(752,611)],2.2); P.line([(738,612),(738,620)],1.4,200)  # 圓招牌
    P.solid(ring(738,639,19,19,0,6.28,30),INK,240)
    P.key(ring(738,639,19,19,-1.6,4.75,34),2.4); P.word(738,638,'當',20)


def stall(P):  # 宵夜麵攤
    G=576
    P.key([(812,G),(980,G)],3.0,240)
    P.body([(822,492),(836,470),(938,468),(952,490)])
    P.line([(822,492),(830,500),(838,492),(847,501),(856,492),(866,501),(876,492),(886,501),(896,492),(906,501),(916,491),(926,500),(936,491),(944,499),(952,490)],1.8,220)
    P.line([(850,471),(842,491)],1.1,110); P.line([(886,470),(886,491)],1.1,110); P.line([(922,469),(930,490)],1.1,110)
    P.key([(834,496),(834,532)],1.9); P.key([(938,494),(938,532)],1.9)
    P.body([(826,532),(946,531),(942,560),(832,561)]); P.line([(828,540),(944,539)],1.2,140)
    for x in (850,922): 
        P.solid(ring(x,566,11,11,0,6.28,20),INK,255); P.key(ring(x,566,10,10,0,6.4,24),1.8); P.line([(x-8,566),(x+8,566)],1.,130); P.line([(x,558),(x,574)],1.,130)
    P.body([(868,531),(864,514),(898,514),(894,531)]); P.line([(861,514),(901,513)],1.8,220)  # 湯鍋與熱氣
    for k,x in enumerate((872,882,892)): P.line([(x+4*math.sin(i*.9+k),510-i*3.2) for i in range(5)],1.5,120)
    P.solid(ring(954,512,7,10,0,6.28,20),WARM,190); P.line([(950,491),(954,501)],1.2,170); P.line(ring(954,512,7,10,0,6.4,20),1.4,220)
    P.line([(954,522),(954,529)],1.1,170)
    for x in (962,): P.key([(x-9,552),(x+9,552)],2.); P.line([(x-7,553),(x-9,575)],1.6,200); P.line([(x+7,553),(x+9,575)],1.6,200)


def lounge(P):  # 復原館：屋頂一只霓虹酒杯
    P.key([(1034,576),(1228,576)],2.)
    P.body([(1044,576),(1044,500),(1078,500),(1080,488),(1190,488),(1192,500),(1218,500),(1218,576)])
    P.key([(1113,432),(1157,431),(1135,458),(1113,432)]); P.key([(1135,458),(1135,478)]); P.key([(1122,479),(1148,479)]); P.key([(1140,446),(1163,418)])
    for x in (1058,1160): P.solid([(x,518),(x+42,518),(x+42,546),(x,546)],WARM,150)
    P.key([(1116,576),(1116,528),(1130,517),(1144,528),(1144,576)]); P.key([(1058,518),(1100,518),(1100,546),(1058,546),(1058,518)]); P.key([(1160,518),(1204,518),(1204,546),(1160,546),(1160,518)])


def handoff(P):  # 交接櫃：一格一格的櫃子，旁邊兩張椅子
    P.key([(1286,576),(1496,576)],2.)
    P.body([(1300,576),(1300,484),(1422,483),(1422,576)])
    P.solid([(1332,508),(1360,508),(1360,528),(1332,528)],WARM,150)  # 開著的那一格
    for x in (1330,1361,1392): P.key([(x,488),(x,574)],1.6)
    for y in (506,529,552): P.key([(1302,y),(1420,y)],1.6)
    P.key([(1292,474),(1430,468)],2.2); P.key([(1440,556),(1476,556)]); P.key([(1442,556),(1440,528)]); P.key([(1474,556),(1476,574)]); P.key([(1444,556),(1442,574)])


def booth_alley(P):  # 電話亭巷
    G=771
    P.key([(786,G),(942,G)],3.0,240)
    P.body([(792,G),(794,690),(790,676),(822,674),(822,G)]); P.body([(908,G),(908,668),(938,670),(936,G)])
    for y in (690,708,726,744): P.line([(796,y),(818,y+1)],1.1,100)
    P.box(912,684,18,14,1.3,170); P.box(912,704,18,14,1.3,170); P.line([(921,718),(920,768)],1.3,130)
    P.line(hang((822,684),(908,682),9),1.2,140)
    P.solid([(846,768),(886,768),(900,771),(832,771)],WARM,90)
    P.body([(845,G),(845,704),(849,698),(883,698),(887,704),(887,G)]); P.solid([(851,714),(881,714),(881,764),(851,764)],WARM,140); P.box(851,713,30,52,1.7,215); P.line([(866,714),(866,764)],1.2,150); P.line([(851,738),(881,738)],1.2,150)
    P.line([(848,706),(884,706)],1.6,220); P.line([(857,724),(857,734)],2.4,230); P.line([(857,734),(860,744),(863,738)],1.2,170)


def street(P):  # 港區街道（凜在這裡）
    G=834
    P.body([(996,G),(996,748),(1060,747),(1060,G)]); P.body([(1060,G),(1060,722),(1150,720),(1150,G)]); P.body([(1150,G),(1150,744),(1222,743),(1222,G)]); P.body([(1222,G),(1222,730),(1300,730),(1300,G)])
    P.line([(1000,772),(990,784),(1056,785),(1060,772)],2.2,235); P.box(1006,792,44,26,1.5,190,True)
    for x in range(1002,1056,10): P.line([(x,773),(x-1,784)],1.1,130)
    P.line([(1064,764),(1058,777),(1152,778),(1148,764)],2.2,235)
    for x in range(1070,1148,11): P.line([(x,765),(x,777)],1.1,130)
    P.box(1070,786,34,46,1.6,200); P.box(1112,786,30,26,1.5,190,True); P.box(1072,734,20,18,1.4,180,True); P.box(1104,734,20,18,1.4,170)
    for y in range(764,832,9): P.line([(1156,y),(1216,y+rng.uniform(-1,1))],1.2,120)  # 拉下的鐵門
    P.box(1154,758,64,75,1.6,190); P.box(1232,786,28,46,1.6,200); P.box(1268,788,24,22,1.5,190,True); P.line([(1226,768),(1218,780),(1304,781),(1300,768)],2.2,235); P.box(1238,742,16,16,1.3,160); P.box(1268,742,16,16,1.3,160)
    P.body([(1140,700),(1158,700),(1158,752),(1140,752)]); P.line([(1145,710),(1153,710)],1.6,200); P.line([(1149,717),(1149,730)],1.6,200); P.line([(1145,737),(1153,743)],1.6,200)  # 直招牌，只有線條
    P.key([(1324,G),(1324,706),(1318,696),(1304,694)],2.6); P.line([(1298,698),(1310,698)],3.,250); # 路燈
    P.line(hang((1060,714),(1140,702),8),1.1,140); P.line(hang((1158,704),(1324,708),13),1.1,140); P.line(hang((1158,709),(1324,714),17),1.,110)
    P.key([(990,G),(1340,G)],3.4,255)


def warehouse(P):  # 碼頭倉庫：斜頂、大門、吊臂吊著一只貨櫃
    P.key([(1412,742),(1412,664)],2.6); P.key([(1394,674),(1566,662)],2.6); P.line([(1412,656),(1566,662)],1.4,190); P.line([(1412,656),(1394,674)],1.4,190); P.key([(1412,674),(1412,655)],2.2)
    for x in range(1428,1552,20): P.line([(x,671-(x-1412)*.075),(x+10,658+(x-1412)*.03)],1.,120)
    P.line([(1548,664),(1548,680)],1.4,220); P.line([(1548,680),(1534,687)],1.2,190); P.line([(1548,680),(1562,687)],1.2,190); P.body([(1528,687),(1568,687),(1568,704),(1528,704)])
    for x in (1537,1547,1557): P.line([(x,689),(x,702)],1.,130)
    P.body([(1398,834),(1399,742),(1488,706),(1584,744),(1583,834)]); P.key([(1390,746),(1488,706),(1592,748)],3.4,250)
    for x in range(1410,1580,13): 
        top=742-(1-abs(x-1488)/92)*34+10; P.line([(x,top+rng.uniform(0,3)),(x,762)],1.,85)
    P.line([(1400,764),(1582,764)],1.6,180); P.box(1440,776,96,57,2.,230); P.line([(1488,777),(1488,832)],1.6,190)
    for x in (1452,1464,1476,1500,1512,1524): P.line([(x,779),(x,831)],1.,95)
    P.box(1408,778,20,16,1.4,180,True); P.box(1548,778,20,16,1.4,180); P.box(1474,734,28,16,1.5,190)
    for x in (1402,1580): P.key([(x,836),(x+rng.uniform(-2,2),896)],2.2,190)
    P.line([(1404,856),(1422,838)],1.2,120); P.line([(1578,856),(1560,838)],1.2,120); P.key([(1390,834),(1592,834)],3.2,250)


def vault(P):  # 倉庫深處：很高，裡面一層一層的貨架
    P.body([(1662,834),(1662,424),(1732,423),(1732,382),(1822,381),(1822,834)])
    for y in (496,572,648,724): P.key([(1676,y),(1808,y)],1.6)
    for x in (1690,1794): P.key([(x,440),(x,826)],1.5)
    for x,y,w in ((1698,470,34),(1744,540,40),(1700,620,30),(1738,616,46),(1702,694,44),(1756,700,28)): P.key([(x,y+24),(x,y),(x+w,y),(x+w,y+24)],1.5)
    P.solid([(1772,350),(1782,350),(1785,362),(1769,362)],WARM,190)
    P.key([(1777,381),(1777,362)]); P.key([(1769,362),(1785,362),(1782,350),(1772,350),(1769,362)]); P.key([(1742,424),(1742,742),(1736,752),(1744,758)],1.5)
    for x in (1668,1816): P.key([(x,836),(x,894)],1.6)


def rin():
    """小小的凜，撐著傘：站在她現在的地方。"""
    P=Place((0,0,14,18),False); x=ORIGIN[0]+21; y=ORIGIN[1]+51
    P.stroke([(x-15,y-34),(x-9,y-42),(x,y-45),(x+9,y-42),(x+15,y-34)],2.4,255,.2); P.stroke([(x-15,y-34),(x+15,y-34)],1.6,220,.2); P.stroke([(x+2,y-44),(x+2,y-17)],1.4,240,.2)
    d=ImageDraw.Draw(P.lines); q=P.put([(x-6,y-33),(x+1,y-26)]); d.ellipse(q[0]+q[1],fill=(255,255,255,255))
    d.polygon(P.put([(x-6,y-25),(x+1,y-25),(x+4,y-10),(x-9,y-10)]),fill=(255,255,255,255))
    P.stroke([(x-5,y-10),(x-7,y)],2.2,255,.1); P.stroke([(x,y-10),(x+2,y)],2.2,255,.1); P.stroke([(x-6,y-31),(x-13,y-26),(x-15,y-20)],1.8,240,.2)
    return P.lines


def save(im,path):
    w,h=round(im.width/S*KEEP),round(im.height/S*KEEP); a=np.asarray(im).astype(float); a[...,:3]*=a[...,3:]/255
    a=np.stack([np.asarray(Image.fromarray(a[...,i].astype('float32')).resize((w,h),Image.LANCZOS)) for i in range(4)],2)
    a[...,:3]=np.where(a[...,3:]>1,a[...,:3]*255/np.maximum(a[...,3:],1),255); path.parent.mkdir(parents=True,exist_ok=True)
    Image.fromarray(a.clip(0,255).astype('uint8')).save(path,lossless=True)


def main():
    global rng
    city=json.loads(DATA.read_text(encoding='utf8'))['chapters'][CHAPTER]
    for i,place in enumerate(city['places']):
        frames=[]
        for dark in (False,True):
            rng=np.random.default_rng(673+i); P=Place(place['art'],dark); globals()[place['id']](P); frames.append(P)
            rim=np.asarray(P.lines.getchannel('A')).copy(); rim[2:-2,2:-2]=0
            if rim.max()>40: raise SystemExit(f"{place['id']} 畫到 art 範圍外面，把 city_maps.json 的 art 放大")
        w,h=frames[0].lines.size; sheet=Image.new('RGBA',(w*3,h),(0,0,0,0))
        for k,im in enumerate((frames[0].lines,frames[1].lines,frames[0].body_)): sheet.paste(im,(k*w,0))
        save(sheet,OUT/CHAPTER/f"{place['id']}.webp")
    rng=np.random.default_rng(1); save(rin(),OUT/'rin.webp')


if __name__=='__main__': main()
