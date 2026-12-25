#!/usr/bin/env python3
"""地上的碎屑（NE-662）：木刺、石塊、玻璃、紙皮、鏽片，每種八個，灰階，由遊戲染成那件東西的顏色。
每格 48×32，八個像素是一個世界像素；順序和 game/props/crumbs.gd 的 Kind 一致。種子固定，重跑結果一樣。
用法：python tools/assets/crumbs.py（畫完跑 texture_import.py 再匯入）"""
import math, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
W, H, S = 48, 32, 8
OUT = Path(__file__).resolve().parents[2]/'art/environment/fixtures/crumbs.png'
def poly(d, pts, v, a=255): d.polygon([(x*S, y*S) for x, y in pts], fill=(int(v*255),)*3+(a,))
def splinter(d, r):
    """順著木紋撕下來的一條：一頭尖、一頭斷成兩三根。"""
    long, thick, tilt = r.uniform(26, 42), r.uniform(4, 9), r.uniform(-.22, .22); x0 = (W-long)/2; mid = H-3-thick/2-abs(tilt)*long/2
    at = lambda u, v: (x0+u*long, mid+(u-.5)*long*tilt+v*thick)
    teeth = [(1, -.35), (.86, -.1), (.97, .12), (.8, .28), (.9, .5)] if r.random() < .6 else [(.93, -.4), (1, 0), (.84, .2), (.88, .5)]
    top = [(0, .15), (r.uniform(.1, .2), -.2), (.4, r.uniform(-.55, -.4)), (.7, -.45)]
    poly(d, [at(*p) for p in top+teeth+[(.5, .5), (.15, .45)]], .52)
    poly(d, [at(*p) for p in top+[teeth[0], (.75, -.12), (.35, -.1)]], .86)
    for _ in range(3):
        u, v = r.uniform(.1, .5), r.uniform(-.2, .4); d.line([tuple(c*S for c in at(u, v)), tuple(c*S for c in at(u+r.uniform(.2, .4), v))], fill=(70, 70, 70, 255), width=S)
    poly(d, [at(.12, .38), at(.5, .3), at(.88, .34), at(.9, .5), at(.5, .55)], .26)
def stone(d, r):
    """敲下來的碎塊：上面一片受光，正面暗，斷面坑坑疤疤，不是一顆一顆切好的。"""
    w, h = r.uniform(14, 38), r.uniform(7, 17); x0, base = (W-w)/2, H-3
    top = [(x0, base-h*r.uniform(.1, .45))]+[(x0+w*u, base-h*r.uniform(.62, 1.05)) for u in (r.uniform(.1, .25), r.uniform(.32, .5), r.uniform(.6, .72), r.uniform(.8, .9))]+[(x0+w, base-h*r.uniform(.05, .5))]
    ridge = [(x0+w*u, base-h*r.uniform(.3, .58)) for u in (.84, .66, .47, .3, .14)]
    poly(d, top+[(x0+w*.93, base), (x0+w*.5, base+.4), (x0+w*.06, base)], .4); poly(d, top+ridge, .72)
    poly(d, [ridge[1], ridge[0], top[-1], (x0+w*.93, base), (x0+w*r.uniform(.6, .75), base)], .24)
    for _ in range(int(w/3)):
        x, y = x0+w*r.uniform(.12, .88), base-h*r.uniform(.08, .8); q = r.uniform(.5, 1.1); poly(d, [(x-q, y), (x, y-q*.7), (x+q, y+.1), (x, y+q*.6)], r.choice((.2, .3, .62, .97)))
def shard(d, r):
    """躺著的一片：薄、斜，只有朝上的一邊反光。"""
    w, h = r.uniform(16, 40), r.uniform(3, 9); x0, base = (W-w)/2, H-3; flip = r.random() < .5
    pts = [(0, r.uniform(0, .25)), (r.uniform(.25, .6), 1), (r.uniform(.7, .85), r.uniform(.55, .95)), (1, r.uniform(.05, .3)), (r.uniform(.45, .7), 0)]
    pts = [(x0+w*(1-u if flip else u), base-h*v) for u, v in pts]; poly(d, pts, .5, 120); poly(d, [pts[1], pts[2], pts[4]], .8, 120)
    d.line([(x*S, y*S) for x, y in pts[1:3]], fill=(255, 255, 255, 240), width=S); d.line([(x*S, y*S) for x, y in pts[:2]], fill=(255, 255, 255, 120), width=round(S*.7))
def card(d, r):
    """撕下來的一片紙皮：邊是毛的，一頭翹起來捲著，翻出淺色的裡層。"""
    w, h = r.uniform(18, 40), r.uniform(6, 13); x0, base = (W-w)/2, H-3; flip = r.random() < .5; n = 9
    at = lambda u, v: (x0+w*(1-u if flip else u), base-h*v); lift = lambda u: max(0, u-.45)**1.6*2.1
    back = [at(i/n, lift(i/n)+.3+r.uniform(-.07, .07)) for i in range(n+1)]; front = [at(i/n, lift(i/n)*.72+r.uniform(-.03, .05)) for i in range(n, -1, -1)]
    poly(d, [at(.5, 0), at(1.0, 0), at(.97, .12), at(.6, .16)], .05, 110); poly(d, back+front, .6)
    curl = [at(.8, lift(.8)+.3), at(1, lift(1)+.3), at(1.0+r.uniform(-.08, .04), lift(1)+.02), at(.82, lift(.8)*.75)]; poly(d, curl, .95)
    d.line([(x*S, y*S) for x, y in front], fill=(56, 56, 56, 255), width=round(S*.9))
    for i in range(2, n-1): x, y = front[i]; d.line([(x*S, y*S), (x*S, (y-h*.16)*S)], fill=(112, 112, 112, 255), width=round(S*.6))
def flake(d, r):
    w, h = r.uniform(12, 30), r.uniform(4, 9); cx, base = W/2, H-3; n = 9
    ring = [(cx+w/2*math.cos(i*6.283/n)*r.uniform(.75, 1.1), min(base, base-h/2-h/2*math.sin(i*6.283/n)*r.uniform(.6, 1.2))) for i in range(n)]
    poly(d, ring, .5); poly(d, [ring[i] for i in (1, 2, 3, 4)]+[(cx-w*.1, base-h*.55), (cx+w*.2, base-h*.6)], .85); poly(d, [ring[6], ring[7], ring[8], (cx, base-h*.25)], .25)
if __name__ == '__main__':
    sheet = Image.new('RGBA', (W*8, H*5))
    for row, draw in enumerate((splinter, stone, shard, card, flake)):
        for i in range(8):
            big = Image.new('RGBA', (W*S, H*S)); draw(ImageDraw.Draw(big), random.Random(row*100+i))
            a = np.asarray(big, float)/255; a = np.dstack([a[..., :3]*a[..., 3:], a[..., 3]]).reshape(H, S, W, S, 4).mean((1, 3)); k = a[..., 3:]
            sheet.paste(Image.fromarray((np.dstack([np.where(k > 0, a[..., :3]/np.maximum(k, 1e-6), 0), k])*255+.5).clip(0, 255).astype('uint8'), 'RGBA'), (i*W, row*H))
    sheet.save(OUT)
