# 高架上遠遠看到的廣場隊伍：由關卡裡的實際隊伍縮小而成，再壓暗、補上濕地面的倒影與燈下的光。
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageEnhance
from pathlib import Path
import sys
import numpy as np
ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/'tools/assets')); import repaint
S=Path(__file__).with_name('plaza_queue_strip.png')
a=Image.open(S).convert('RGBA'); foot=516
# 截圖之後隊伍改成全部面向機器：小販和隊尾的人原地左右翻（截圖裡他們還面向右）
for box,knee_x in (((972,300,1030,512),1025),((1216,290,1292,512),None)):   # knee_x：從這裡往右、不是圍裙的黃色就是前面蹲著的人的膝蓋，不跟著翻
    person=a.crop(box); a.paste((0,0,0,0),box); stay=Image.new('RGBA',person.size)
    for x in range((knee_x or box[2])-box[0],person.width):
        for y in range(380-box[1],person.height):
            r,g,b,_=px=person.getpixel((x,y))
            if r<b+60: stay.putpixel((x,y),px); person.putpixel((x,y),(0,0,0,0))
    a.alpha_composite(stay,box[:2]); a.alpha_composite(person.transpose(Image.FLIP_LEFT_RIGHT),box[:2])
for x in range(1030,1040):   # 圍裙下襬翻走以後留在膝蓋旁的一小角
    for y in range(440,512):
        r,g,b,_=a.getpixel((x,y))
        if r>=b+60: a.putpixel((x,y),(0,0,0,0))
# 隊伍的順序照關卡（ST-99）：抱外套的人、工人、撐傘的人、護理師。小販站在燈下最後一個，聽到名字之後會走，遠景裡就不畫他
people=[]
for box,cut,dx in (((1020,366,1098,516),(1020,366,1034,440),None),((1020,232,1206,516),(1020,320,1098,516),-90),((868,290,944,516),(868,290,877,516),76),((1216,290,1292,512),None,-342)):
    person=a.crop(box)
    if cut: person.paste((0,0,0,0),(cut[0]-box[0],cut[1]-box[1],cut[2]-box[0],cut[3]-box[1]))
    people.append((person,box,dx))
people[1][0].paste((0,0,0,0),(1194-1020,320-232,1206-1020,516-232))      # 欄柱留在原地
people[1][0].paste((0,0,0,0),(0,0,10,284)); a.paste((0,0,0,0),(873,290,877,395))      # 圍裙和安全帽剩下的邊
rail=a.crop((952,396,956,520))
for person,box,dx in people[1:]+people[:1]: a.paste((0,0,0,0),(max(box[0],877) if box[0]<1000 else box[0],box[1],box[2] if box[2]<1207 or box[0]>1207 else 1194,520))
a.paste((0,0,0,0),(970,300,1030,520))
for x in range(878,1194,4): a.paste(rail,(x,396))
for person,box,dx in people:
    if dx is not None: a.alpha_composite(person,(box[0]+dx,box[1]))
# 排隊的女人站著（使用者 2026-12-28）：截圖裡蹲著的她不貼回去，換上站著的（npc_motion_strip 拍的 wait_tired，腳底在圖的下緣）
nurse=Image.open(Path(__file__).with_name('nurse_standing.png')).convert('RGBA')
lit=ImageEnhance.Brightness(Image.blend(nurse.convert('RGB'),Image.new('RGB',nurse.size,(170,200,205)),.18)).enhance(1.25); lit.putalpha(nurse.getchannel('A'))   # 和旁邊的人同樣亮
a.alpha_composite(lit,(1199-nurse.width//2,foot-nurse.height+2))
# 地上的黑影在遠處看不到，切掉腳底以下
fig=a.crop((590,110,1350,foot+4))
W,H=fig.width+260,fig.height+150
top=40; g=top+fig.height
o=Image.new('RGBA',(W,H),(0,0,0,0))
# 地面：中間亮、邊緣散掉的濕路面
ground=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(ground)
d.ellipse((20,g-26,W-20,g+62),fill=(44,54,72,235))
ground=ground.filter(ImageFilter.GaussianBlur(16)); o.alpha_composite(ground)
pool=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(pool)
d.ellipse((130+560,g-14,130+860,g+30),fill=(255,206,140,120)); d.ellipse((130+110,g-10,130+330,g+26),fill=(70,220,215,95))
o.alpha_composite(pool.filter(ImageFilter.GaussianBlur(14)))
ref=fig.transpose(Image.FLIP_TOP_BOTTOM).crop((0,0,fig.width,90)); ref=ref.resize((fig.width,60)).filter(ImageFilter.GaussianBlur(4))
al=ref.getchannel('A'); fade=Image.linear_gradient('L').resize(al.size).transpose(Image.FLIP_TOP_BOTTOM).point(lambda v:int(v*.33))
ref.putalpha(ImageChops.multiply(al,fade)); o.alpha_composite(ref,(130,g-2))
dim=ImageEnhance.Brightness(ImageEnhance.Color(fig.convert('RGB')).enhance(.72)).enhance(.62)
tint=Image.new('RGB',dim.size,(40,58,92)); dim=Image.blend(dim,tint,.2); dim=dim.convert('RGBA'); dim.putalpha(fig.getchannel('A'))
o.alpha_composite(dim,(130,top))
# 牌子上的字縮小後讀不出來，改成線條
d=ImageDraw.Draw(o); d.rectangle((182,345,207,369),fill=(112,120,140,255)); d.line((185,351,204,351),fill=(48,54,70,255),width=2); d.line((188,362,201,362),fill=(48,54,70,255),width=2)
d.rectangle((315,279,336,288),fill=(96,140,104,255)); d.line((320,284,331,284),fill=(150,176,150,255),width=2)
o=o.resize((W//2,H//2),Image.LANCZOS)
o=Image.fromarray(repaint.rim([np.array(o),None],{'kind':'rim'})[0])      # 去背留下的洋紅邊
o.save(ROOT/'art/environment/backdrop/plaza_queue_far.png')
