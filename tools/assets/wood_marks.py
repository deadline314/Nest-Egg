#!/usr/bin/env python3
"""木頭東西被打壞的樣子（NE-662）：彈孔、被近距離霰彈打斷的木板、刀口、舊裂痕，用木箱圖同樣的精細度畫。
每一格 96×48，八個像素是一個世界像素；順序和 prop_blend.gdshaderinc 的 prop_wood 一致。先放大八倍畫再縮回來，種子固定，重跑結果一樣。
同時把 data/environment/wood_boards.json 的每塊木板畫成一張編號圖，洞和裂痕才不會跨到隔壁那一塊。
用法：python tools/assets/wood_marks.py [--preview <png>]（畫完跑 texture_import.py 再匯入）"""
import argparse, json, math, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
S = 8; W, H = 96, 48                                   # one cell of the sheet in picture pixels (8 = one world pixel)
ROOT = Path(__file__).resolve().parents[2]
SHEET = ROOT/'art/environment/fixtures/wood_marks.png'
RAW, PALE, INK = np.array((.62, .42, .25)), np.array((.80, .615, .415)), np.array((.055, .035, .028))
yy, xx = np.mgrid[0:H*S, 0:W*S]/S
def noise(seed, sx, sy, amp=1.0):
    r = np.random.default_rng(seed); a = r.random((max(2, int(H/sy)+2), max(2, int(W/sx)+2)))
    return (np.asarray(Image.fromarray((a*255).astype('uint8')).resize((W*S, H*S), Image.BICUBIC))/255-.5)*2*amp
GRAIN = noise(3, 14, .7)*.6+noise(4, 30, 1.6)*.4       # fibres along the board
def mask(pts=None, line=None, width=1.0, round_=None):
    m = Image.new('L', (W*S, H*S)); d = ImageDraw.Draw(m)
    if pts: d.polygon([(x*S, y*S) for x, y in pts], fill=255)
    if line:
        for i, (a, b) in enumerate(zip(line, line[1:])):
            w = width*(1-(i+.5)/(len(line)-1))+.35; d.line([(a[0]*S, a[1]*S), (b[0]*S, b[1]*S)], fill=255, width=max(2, round(w*S)))
    return np.asarray(m)/255.
def soft(m, px): return np.asarray(Image.fromarray((m*255).astype('uint8')).filter(ImageFilter.GaussianBlur(px*S)))/255.
def shift(m, dx, dy): return np.roll(np.roll(m, round(dy*S), 0), round(dx*S), 1)
class Cell:
    def __init__(s): s.rgb = np.zeros((H*S, W*S, 3)); s.a = np.zeros((H*S, W*S))
    def put(s, col, m, k=1.0):
        m = np.clip(m*k, 0, 1); a = m+s.a*(1-m); c = np.broadcast_to(col, s.rgb.shape) if np.ndim(col) < 3 else col
        s.rgb = np.where(a[..., None] > 0, (c*m[..., None]+s.rgb*(s.a*(1-m))[..., None])/np.maximum(a, 1e-6)[..., None], 0); s.a = a
    def done(s):
        pre = np.dstack([s.rgb*s.a[..., None], s.a]).reshape(H, S, W, S, 4).mean((1, 3)); a = pre[..., 3:]
        return Image.fromarray((np.dstack([np.where(a > 0, pre[..., :3]/np.maximum(a, 1e-6), 0), a])*255+.5).clip(0, 255).astype('uint8'), 'RGBA')
def wood(tone): return np.clip(tone*(1+.38*GRAIN)[..., None], 0, 1)
def crack(c, r, x, y, way, long, width=1.1):
    pts = [(x, y)]; n = max(4, int(long/3.2)); drift = 0
    for i in range(1, n+1):
        drift += r.choice((0, 0, .9, -.9, .4)); pts.append((x+way*long*i/n, y+drift))
    m = mask(line=pts, width=width); c.put(PALE*.75, shift(m, 0, .8), .4); c.put(INK, m, .95)
def bullet(seed, rad, cracks):
    c, r = Cell(), random.Random(seed); cx, cy = W/2, H/2
    ang = np.arctan2(yy-cy, xx-cx); far = np.hypot(xx-cx, yy-cy)
    for way, long, off in cracks: crack(c, r, cx+way*rad*.8, cy+off, way, long)
    n = 15; ragged = [(cx+(rad+r.uniform(.7, 1.5)+abs(math.cos(a*6.283/n))**3*r.uniform(.6, 3.4))*math.cos(a*6.283/n), cy+(rad+r.uniform(.4, 1.1))*math.sin(a*6.283/n)) for a in range(n)]
    lip = mask(ragged); c.put(INK*2.4, soft(lip, .5), .8); c.put(wood(RAW), lip)
    c.put(wood(PALE), lip*(yy > cy+rad*.35)*(far > rad), .85)                    # the lower lip catches the light
    c.put(RAW*.45, lip*(yy < cy-rad*.2), .75)                                    # the upper one is in shade
    hole = (far < rad*(1+.05*np.sin(ang*5+seed)))*1.; deep = np.clip((yy-cy+rad)/(2*rad), 0, 1)
    c.put(wood(np.array((.20, .125, .08)))*(deep**2.2)[..., None]+INK*.35, hole)  # wall of the hole: dark above, a little light below
    c.put(INK*.25, (np.hypot(xx-cx, yy-cy+rad*.3) < rad*.74)*1.)
    return c.done()
def snapped(seed, gap, lean):
    """一整塊板子（42 高）斷掉，看得到後面。"""
    c, r = Cell(), random.Random(seed); hi = 42; y0, y1 = 3, 45; cx = W/2
    inside = ((yy > y0) & (yy < y1))*1.; gone = np.zeros((H*S, W*S))
    fresh = np.zeros_like(gone)
    for side in (-1, 1):
        # 斷口往洞裡是長短不一的尖刺；往外是順著木紋撕掉的一層皮，另外算，兩條邊才不會長得一樣
        at = lambda y: cx+side*gap/2+lean*(y-(y0+y1)/2)
        y = y0; edge = [(cx, y0-2), (at(y0)+side*2, y0-2)]
        while y < y1-.5:
            w = min(r.choice((2.4, 3.4, 5, 7, 9)), y1-y); tip = r.choice((2, 4, 7, 11, 16))*min(1, w/4); k = r.uniform(.3, .7)
            edge += [(at(y)+side*r.uniform(0, 5), y), (at(y)-side*tip*.35, y+w*k*.75), (at(y)-side*tip, y+w*k), (at(y)-side*tip*.3, y+w*(k+.2))]; y += w
        gone = np.maximum(gone, mask(edge+[(at(y1)+side*3, y1+2), (cx, y1+2)]))
        y = y0; skin = [(cx, y0-2), (at(y0)+side*4, y0-2)]
        while y < y1-.5:
            w = min(r.choice((1.6, 2.4, 3.6, 5)), y1-y); far = r.choice((3, 4, 5, 7, 9, 15, 24)); k = r.uniform(.3, .7)
            skin += [(at(y)+side*r.uniform(2.5, 5), y), (at(y)+side*(3+far*.45), y+w*k*.7), (at(y)+side*(3+far), y+w*k), (at(y)+side*(3+far*.4), y+w*(k+.18))]; y += w
        fresh = np.maximum(fresh, mask(skin+[(at(y1)+side*4, y1+2), (cx, y1+2)]))
    gone *= inside; fresh *= inside*(1-gone)
    for side in (-1, 1):
        for y in sorted(r.sample(range(y0+4, y1-3), 3)): crack(c, r, cx+side*(gap/2+4), y, side, r.uniform(16, W/2-gap/2-6), 1.3)
    fibre = noise(seed+40, 26, .9)*.65+noise(seed+41, 11, 2.2)*.5
    c.put(INK*1.6, soft(np.maximum(fresh, gone), .4)*inside, .9); c.put(wood(RAW), fresh)
    c.put(wood(PALE), fresh*np.clip((fibre-.02)*7, 0, 1), .85); c.put(INK*2.2, fresh*np.clip((-fibre-.27)*9, 0, 1), .8)     # 亮的纖維和纖維中間的暗縫
    c.put(PALE*1.1, np.clip(fresh-shift(fresh, 0, .55), 0, 1), .5); c.put(INK*1.4, np.clip(fresh-shift(fresh, 0, -.5), 0, 1), .55)
    # what is behind: the far wall of the crate, two boards and the seam between them, in shade
    v = (yy-y0)/(y1-y0); back = wood(np.array((.215, .14, .098)))*(.5+.5*np.clip((v-.2)/.6, 0, 1))[..., None]
    back = np.where((np.abs(yy-(y0+hi*.56)) < .7)[..., None], INK*.4, back); back = np.where(((yy-(y0+hi*.56) > .7) & (yy-(y0+hi*.56) < 1.5))[..., None], back*1.5, back)
    c.put(back, gone)
    c.put(INK*.3, gone*np.clip(1.25-v/.26+.12*noise(seed+5, 9, 9), 0, 1), .96)                       # shadow of the upper board
    cast = np.maximum(shift(1-gone, 1.6, 2.6), shift(1-gone, -1.2, 2.6)); c.put(INK*.4, gone*soft(cast, .5), .6)
    ledge = gone*(yy > y1-3.4-.5*noise(seed+7, 6, 9)); c.put(wood(RAW*.98), ledge); c.put(PALE, gone*(np.abs(yy-(y1-3.3)) < .42), .9); c.put(INK, gone*(yy > y1-.8), .85)
    return c.done()
def cut(seed, long, turn, wide):
    c, r = Cell(), random.Random(seed); cx, cy = W/2, H/2; u = (xx-cx)*math.cos(turn)+(yy-cy)*math.sin(turn); v = (yy-cy)*math.cos(turn)-(xx-cx)*math.sin(turn)
    t = np.clip(1-(np.abs(u+long*.06)/(long/2))**2.2, 0, 1); bow = v+.9*np.sin(u*.045+seed); nick = .35*noise(seed, 3.2, 40)
    c.put(INK*2.2, soft((np.abs(bow) < wide*t*1.5+.2)*(t > 0)*1., .5), .55)
    lower = ((bow > 0) & (bow < (wide*1.55+nick*1.6)*t))*1.; upper = ((bow <= 0) & (bow > -(wide*.95+nick)*t))*1.
    c.put(wood(PALE*.98), lower); c.put(wood(RAW*.62), upper)
    slot = (np.abs(bow-.1) < (wide*.62+nick*.5)*t)*1.; c.put(INK*.45, slot)
    c.put(PALE*1.12, ((np.abs(bow-(wide*.62+.35)*t) < .3) & (t > .15))*1., .8)
    for k in range(3):                                                           # fibres the blade tore out along the grain
        x = cx+r.uniform(-.3, .3)*long*math.cos(turn); y = cy+(x-cx)*math.tan(turn); crack(c, r, x, y+wide*.8, r.choice((-1, 1)), r.uniform(6, 13), .7)
    return c.done()
def old(seed, long):
    """舊裂痕：順著木紋，兩道錯開，邊緣磨舊了，看不到新的木頭。"""
    c, r = Cell(), random.Random(seed); x = W/2-long*.5
    crack(c, r, x, H/2-1.5, 1, long*.62, 1.9); crack(c, r, x+long*.98, H/2+1.8, -1, long*.55, 1.6); crack(c, r, x+long*.4, H/2-3.5, 1, long*.25, .8)
    return c.done()
CELLS = lambda: [bullet(1, 4.3, ((1, 17, .4), (-1, 9, -.6))), bullet(2, 5.0, ((-1, 20, .8),)), bullet(3, 3.9, ((1, 12, -.8),)), bullet(4, 4.6, ((-1, 14, -1), (1, 7, 1.2))),
    snapped(38, 25, .28), snapped(37, 18, -.42), cut(5, 84, .42, 2.5), cut(8, 58, -.40, 2.2), old(3, 52), old(9, 40)]
def board_map(entry, size):
    """每塊木板一個灰階編號（鐵件是 0）：著色器比對打中的那一點和這一個像素是不是同一塊。"""
    m = Image.new('L', size); d = ImageDraw.Draw(m)
    for i, b in enumerate(entry['boards']):
        x0, y0, x1, y1 = b['line']; l = math.hypot(x1-x0, y1-y0); ux, uy = (x1-x0)/l, (y1-y0)/l; k = b['wide']/2; e = k*.9
        d.polygon([(x0-ux*e-uy*k, y0-uy*e+ux*k), (x1+ux*e-uy*k, y1+uy*e+ux*k), (x1+ux*e+uy*k, y1+uy*e-ux*k), (x0-ux*e+uy*k, y0-uy*e-ux*k)], fill=(i+1)*20)
    for box in entry.get('metal', []): d.rectangle([box[0], box[1], box[2]-1, box[3]-1], fill=0)
    return m
if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('--preview'); args = ap.parse_args()
    cells = CELLS(); sheet = Image.new('RGBA', (W*4, H*3))
    for i, c in enumerate(cells): sheet.paste(c, (i % 4*W, i//4*H))
    sheet.save(SHEET)
    for name, entry in json.loads((ROOT/'data/environment/wood_boards.json').read_text('utf8')).items():
        if name == '_': continue
        picture = Image.open(ROOT/entry['picture']).convert('RGBA'); m = board_map(entry, picture.size); m.save(ROOT/entry['map'].removeprefix('res://'))
        if args.preview: Image.blend(picture.convert('RGB'), Image.merge('RGB', (m, m.point(lambda v: v*7 % 256), m.point(lambda v: v*13 % 256))), .45).resize((1024, 1024), 0).save(args.preview)
