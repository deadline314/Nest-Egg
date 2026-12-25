"""紙箱、水泥、磚、磁磚、薄木板被打壞的樣子（NE-662）：由 wood_marks.py 接在木頭那幾格下面，一種材質三排十二格，
順序和 prop_blend.gdshaderinc 的 prop_painted 一致：彈孔四種、近距離霰彈兩種、刀口兩種（薄木板見 PLANK）。"""
import math, random
import numpy as np
from wood_marks import Cell, W, H, S, INK, RAW, PALE, crack, cut, mask, noise, old, shift, soft, wood, xx, yy
CX, CY = W/2, H/2
def blob(r, cx, cy, rx, ry, n, rough, start=None):
    """有稜角、不對稱的一塊。"""
    a0 = r.uniform(0, 6.283) if start is None else start
    return [(cx+rx*r.uniform(1-rough, 1+rough)*math.cos(a), cy+ry*r.uniform(1-rough, 1+rough)*math.sin(a)) for a in (a0+(i+r.uniform(-.3, .3))*6.283/n for i in range(n))]
def facets(seed, step):
    """敲開的斷面：一小片一小片各朝不同方向，亮暗不一。"""
    g = np.random.default_rng(seed); n = int(W*H/step/step); px, py, v = g.uniform(0, W, n), g.uniform(0, H, n), g.uniform(-1, 1, n)
    small = np.argmin((np.arange(W*2)[None, :, None]/2-px)**2+(np.arange(H*2)[:, None, None]/2-py)**2*1.5, 2); return np.kron(v[small], np.ones((S//2, S//2)))
def pit(c, m, col, seed, step=5, rough=.3, deep=1.0):
    """凹下去的斷面：光從左上來，左上緣有影子、右下緣接到光。"""
    c.put(np.clip(np.array(col)*(1+rough*facets(seed, step)+.14*noise(seed+1, 2, 2))[..., None], 0, 1), m)
    c.put(INK, m*soft(1-shift(m, 1.3*deep, 1.7*deep), .35), .72); c.put(np.array(col)*1.5, np.clip(m-shift(m, -.8, -.9), 0, 1), .75)
def bits(c, r, col, count, reach, start=0.):
    for _ in range(count):
        a, d = r.uniform(0, 6.283), r.uniform(start, reach); x, y, q = CX+d*math.cos(a), CY+d*.6*math.sin(a), r.uniform(.5, 1.3)
        m = mask(blob(r, x, y, q, q*.8, 5, .3)); c.put(INK, shift(m, .4, .5), .4); c.put(np.array(col)*r.uniform(.8, 1.15), m, .9)

# --- 紙箱：不裂，是撕開和翻邊 -------------------------------------------------
CARD, TORN, FACE = np.array((.42, .30, .18)), np.array((.78, .65, .47)), np.array((.56, .42, .265))
def flute(m): return m*(np.sin(xx*2.6) > .1)                                       # 紙板裡一條一條的波浪
def flap(c, pts, lit, seed):
    m = mask(pts); c.put(INK, soft(shift(m, .5, 1.4), .7), .45); c.put(np.clip(TORN*lit*(1+.12*noise(seed, 3, 2))[..., None], 0, 1), m); c.put(TORN*lit*1.25, np.clip(m-shift(m, 0, .6), 0, 1), .6); c.put(INK*2, np.clip(m-shift(m, 0, -.6), 0, 1), .45)
def card_bullet(seed, rad):
    c, r = Cell(), random.Random(seed); far = np.hypot(xx-CX, yy-CY); c.put(INK, soft((far < rad*1.9)*1., 1.6), .32)
    a = r.uniform(0, 1); lips = []
    while a < 6.1:                                                                 # 一圈往外翻的小紙邊，大小不一，中間有缺口
        w = r.uniform(.55, 1.25); lips.append((a, w, rad*r.uniform(.35, 1.15))); a += w+r.uniform(0, .45)
    for a, w, out in sorted(lips, key=lambda v: math.sin(v[0])):
        p = lambda t, d: (CX+d*math.cos(t), CY+d*math.sin(t)); mid = a+w/2
        flap(c, [p(a, rad*.9), p(a+w*.25, rad+out*.75), p(mid+r.uniform(-.1, .1), rad+out), p(a+w*.8, rad+out*.6), p(a+w, rad*.9)], .72+.42*max(0, math.sin(mid)), seed)
    c.put(INK*.35, (far < rad)*1.); c.put(CARD*.55, ((far < rad) & (np.hypot(xx-CX, yy-CY+rad*.45) > rad))*1., .8)
    return c.done()
def card_torn(seed, rx, ry):
    c, r = Cell(), random.Random(seed); ring = blob(r, CX, CY-1, rx, ry, 13, .2); hole = mask(ring)
    peel = np.maximum(mask([(CX+(x-CX)*r.uniform(1.06, 1.3), CY-1+(y-CY+1)*r.uniform(1.06, 1.34)) for x, y in ring]), hole)  # 表層的紙撕得比洞大一圈
    c.put(INK, soft(peel, 1.2), .35); c.put(np.clip(TORN*(.92+.14*noise(seed, 5, 2))[..., None], 0, 1), peel); c.put(CARD*.8, flute(np.clip(soft(hole, .9)*2.2, 0, 1)*peel), .8)
    c.put(TORN*1.2, np.clip(peel-shift(peel, -.5, -.7), 0, 1), .6)
    v = np.clip((yy-CY+ry)/(2*ry), 0, 1); c.put(np.clip(FACE*(.12+.36*v)[..., None]*(1+.1*np.sin(xx*1.3))[..., None], 0, 1), hole)      # 裡面：對面那片紙板，上面暗
    for k in range(3):                                                             # 裡面塞的東西：皺紙和一條綁帶
        m = mask(blob(r, CX+r.uniform(-.6, .6)*rx, CY+ry*r.uniform(.35, .7), rx*r.uniform(.2, .42), ry*r.uniform(.2, .4), 7, .3)); c.put(np.array((.44, .45, .46))*(.55+.2*k)*(1+.35*facets(seed+k, 4))[..., None], m*hole)
    c.put(INK*.3, hole*soft(1-shift(hole, 1.4, 3.6), .8), .85)
    for side, low in ((-1, False), (1, False), (r.choice((-1, 1)), True)):           # 還連著的紙片：兩邊往外翻，下面那片垂下來
        if low: x, w = CX+side*rx*.25, rx*.75; flap(c, [(x-w/2, CY+ry*.72), (x+w/2, CY+ry*.68), (x+w*.42, CY+ry+5), (x+w*.1, CY+ry+r.uniform(6, 9)), (x-w*.38, CY+ry+4)], .95, seed+3)
        else: y, h = CY-1+r.uniform(-.45, .1)*ry, ry*r.uniform(.6, .95); flap(c, [(CX+side*rx*.86, y-h/2), (CX+side*(rx+r.uniform(6, 11)), y-h*.3), (CX+side*(rx+r.uniform(4, 9)), y+h*.35), (CX+side*rx*.84, y+h/2)], .8 if side < 0 else .62, seed+side)
    return c.done()
def card_cut(seed, long, turn, wide):
    c, r = Cell(), random.Random(seed); u, v = (xx-CX)*math.cos(turn)+(yy-CY)*math.sin(turn), (yy-CY)*math.cos(turn)-(xx-CX)*math.sin(turn)
    t = np.clip(1-(np.abs(u-long*.07)/(long*.5))**2, 0, 1); on = (np.abs(u) < long/2)*1.
    c.put(INK, soft(((v > 0) & (v < wide*2.4*t))*1., 1), .4); c.put(TORN*.98, ((v > 0) & (v < wide*1.75*t))*1.); c.put(CARD, flute(((v > wide*.8*t) & (v < wide*1.05*t+.3))*1.), .7)
    c.put(TORN*.5, ((v <= 0) & (v > -wide*1.15*t))*1.); c.put(INK*.4, (np.abs(v) < wide*.72*t+.28)*on); c.put(TORN*1.22, (np.abs(v-wide*1.75*t) < .3)*(t > .1)*1., .8)
    return c.done()

# --- 水泥：崩一片，看得到裡面的石子 --------------------------------------------
GREY = np.array((.60, .585, .56))
def stone_bullet(seed, rad):
    c, r = Cell(), random.Random(seed); m = mask(blob(r, CX, CY, rad*1.7, rad*1.25, 9, .3)); pit(c, m, GREY, seed, 3.2, .22, .7)
    far = np.hypot((xx-CX-.4)*.95, yy-CY-.3); c.put(INK, soft((far < rad*.62)*1., .4), .9)
    crack(c, r, CX+rad*1.3, CY+r.uniform(-1, 1), 1, r.uniform(5, 11), .7); bits(c, r, GREY, 4, rad*3.2, rad*1.9)
    return c.done()
def stone_big(seed, rx, ry):
    """水泥剝掉一片：外面一圈只掉了皮，深淺不一；裡面偏在一邊才露出石子和一小截鋼筋。"""
    c, r = Cell(), random.Random(seed); way = r.choice((-1, 1)); ox, oy = CX+way*rx*.2, CY+ry*.12
    outer = np.maximum(mask(blob(r, ox, CY, rx*.8, ry, 9, .3)), mask(blob(r, CX-way*rx*.5, CY-ry*.3, rx*.62, ry*.5, 7, .4))); inner = mask(blob(r, ox, oy, rx*.5, ry*.62, 9, .34))*outer
    pit(c, outer, GREY*.78, seed, 7, .3); pit(c, inner, GREY*.5, seed+5, 4, .3, 1.3)
    for _ in range(11):                                                            # 露出來的石子
        x, y = ox+r.uniform(-.5, .5)*rx, oy+r.uniform(-.55, .55)*ry; q = r.uniform(1, 2.5); m = mask(blob(r, x, y, q*1.2, q, 8, .12))*inner
        c.put(INK, shift(m, .5, .7)*inner, .6); c.put(np.array(r.choice(((.52, .50, .49), (.40, .37, .35), (.62, .58, .52))))*r.uniform(.85, 1.1), m); c.put(np.array((.8, .78, .74)), np.clip(m-shift(m, .5, .5), 0, 1), .6)
    y = oy+r.uniform(-1, 2); bar = mask([(CX-rx, y-1.2-way), (CX+rx, y-1.2+way), (CX+rx, y+.7+way), (CX-rx, y+.7-way)])*inner                     # 一截生鏽的鋼筋
    c.put(INK, shift(bar, 0, 1.6)*inner, .7); c.put(np.array((.30, .19, .13))*(1+.3*np.sin(xx*2.2))[..., None], bar); c.put(np.array((.46, .32, .24)), np.clip(bar-shift(bar, 0, .8), 0, 1), .5)
    bits(c, r, GREY, 7, rx*1.4, rx*1.05); return c.done()
def scrape(seed, long, turn, wide, col, breaks, chips):
    """刀在硬東西上劃過：淺淺一道，斷斷續續，旁邊崩幾個小口。"""
    c, r = Cell(), random.Random(seed); u, v = (xx-CX)*math.cos(turn)+(yy-CY)*math.sin(turn), (yy-CY)*math.cos(turn)-(xx-CX)*math.sin(turn)
    t = np.clip(1-(np.abs(u)/(long/2))**2.5, 0, 1); v = v+.5*noise(seed, 6, 40)
    for b in breaks: t = t*(1-np.clip(1.6-np.abs(u-b*long)/1.4, 0, 1))
    m = (np.abs(v) < wide*t*(1+.5*noise(seed+2, 2, 40)))*(t > .02)*1.; c.put(np.clip(np.array(col)*1.12*(1+.2*noise(seed+1, 2, 2))[..., None], 0, 1), m); c.put(INK*1.5, m*(v < -wide*.15*t), .8); c.put(np.array(col)*1.35, m*(v > wide*.6*t), .8)
    for _ in range(chips):
        k = r.uniform(-.42, .42)*long; x, y = CX+k*math.cos(turn), CY+k*math.sin(turn)+r.uniform(-1, 1.6); pit(c, mask(blob(r, x, y, r.uniform(1.4, 3.2), r.uniform(1.2, 2.2), 6, .3)), col, seed+99+int(k), 2, .2, .5)
    return c.done()

# --- 磚：崩掉一角，裡面顏色比較鮮、比較亮；沒有放射狀的裂痕 -------------------------
CORE, MORTAR = np.array((.585, .365, .28)), np.array((.50, .47, .43))
def brick_bullet(seed, rad, lean):
    c, r = Cell(), random.Random(seed)
    # 敲掉磚的一個角：兩邊是磚本來的直邊，斜的那邊是斷口；彈頭的坑在角落裡，不在正中間
    way = 1 if lean > 0 else -1; X = lambda u: CX+way*u*rad; Y = lambda v: CY+v*rad
    m = mask([(X(-1), Y(-1.1)), (X(1.7), Y(-1.1)), (X(1.25), Y(-.55)), (X(.6), Y(-.4+r.uniform(-.2, .2))), (X(.35), Y(.35)), (X(-.2), Y(.5+r.uniform(-.1, .4))), (X(-.45), Y(1.5)), (X(-1), Y(1.8))])
    pit(c, m, CORE, seed, 3.4, .24, .8); d = mask(blob(r, X(-.35), Y(-.45), rad*.5, rad*.44, 7, .3))*m; c.put(CORE*.32, d, .95); c.put(INK, d*soft(1-shift(d, .6, .9), .3), .8)
    bits(c, r, CORE, 4, rad*3, rad*1.9); return c.done()
def brick_big(seed, rx, ry):
    """一塊磚的角整個崩掉，下面那塊只缺一點；中間的灰縫跟著掉了一段，斷口高低不平。"""
    c, r = Cell(), random.Random(seed); lo, way = CY+ry*.22, r.choice((-1, 1)); X = lambda u: CX+way*u*rx+r.uniform(-.8, .8); Y = lambda v: CY+v*ry+r.uniform(-.7, .7)
    seam = mask([(X(-.62), lo-1), (X(.98), lo-1), (X(.8), lo+2.6), (X(-.3), lo+2.6)]); c.put(np.clip(MORTAR*.62*(1+.45*facets(seed+2, 2.2))[..., None], 0, 1), seam); c.put(INK, seam*soft(1-shift(seam, .4, 1.4), .3), .75)
    down = mask([(X(-.05), lo+2.2), (X(.78), lo+2.2), (X(.62), Y(.62)), (X(.38), Y(.7)), (X(.22), Y(.96)), (X(.04), Y(.6))]); pit(c, down, CORE*.95, seed+4, 4, .24, .9)
    up = mask([(X(-.9), lo-.8), (X(-.72), Y(-.12)), (X(-.42), Y(-.22)), (X(-.3), Y(-.62)), (X(.02), Y(-.7)), (X(.2), Y(-1)), (X(.95), Y(-.96)), (X(1.0), lo-.8)]); pit(c, up, CORE, seed, 6.5, .26, 1.3)
    deep = mask([(X(.1), lo-.8), (X(.2), Y(-.3)), (X(.45), Y(-.42)), (X(.6), Y(-.72)), (X(.98), Y(-.7)), (X(.98), lo-.8)]); pit(c, deep, CORE*.66, seed+9, 4, .3, 1.1)
    bits(c, r, CORE, 8, rx*1.35, rx*.95); return c.done()

# --- 磁磚：釉面直直地裂開，掉下來的是有直邊的一片，後面是水泥底 --------------------
WHITE, BED = np.array((.86, .855, .82)), np.array((.40, .385, .36))
def straight(c, a, b, width=.55): m = mask(line=[a, b], width=width); c.put(WHITE, shift(m, .5, .6), .55); c.put(INK*1.4, m, .9)
def tile_bullet(seed, rad):
    c, r = Cell(), random.Random(seed); a = r.uniform(-.5, .5)
    for turn, long in ((a, r.uniform(17, 26)), (a+r.uniform(2.3, 3.6), r.uniform(9, 20))): straight(c, (CX, CY), (CX+long*math.cos(turn), CY+min(20, long)*math.sin(turn)))
    m = mask(blob(r, CX, CY, rad*1.5, rad*1.35, 7, .22)); c.put(WHITE*(1+.1*facets(seed, 3))[..., None]*.96, m); c.put(INK, np.clip(m-shift(m, .7, .9), 0, 1), .5)
    d = mask(blob(r, CX, CY, rad*.82, rad*.76, 8, .16)); c.put(BED*.45, d); c.put(INK*.5, d*soft(1-shift(d, .8, 1.2), .3), .9); return c.done()
def tile_big(seed, rx, ry):
    """一片磁磚的一角掉了：兩邊是磁磚本來的直邊，另一邊是斷開的斜口。"""
    c, r = Cell(), random.Random(seed); way = r.choice((-1, 1)); X = lambda u: CX+way*u*rx
    ring = [(X(-1), CY-ry), (X(.95), CY-ry), (X(.7), CY-ry*r.uniform(.2, .4)), (X(.28), CY-ry*r.uniform(-.05, .15)), (X(.08), CY+ry*r.uniform(.5, .62)), (X(-.5), CY+ry*r.uniform(.72, .85)), (X(-1), CY+ry)]
    straight(c, ring[2], (X(1.45), CY+ry*r.uniform(.1, .5))); straight(c, ring[4], (X(.5), CY+ry*1.25)); straight(c, ring[3], (X(1.05), CY+ry*.95), .4)
    m = mask(ring); c.put(WHITE*.95, mask([(x+way*(1.1+r.uniform(0, 1.3) if 1 < i < 6 else 0), y+(.9+r.uniform(0, 1.2) if 1 < i < 6 else 0)) for i, (x, y) in enumerate(ring)]))
    lines = 1+.22*np.sin((yy*.95+xx*.28)*1.75); c.put(np.clip(BED*lines[..., None]*(1+.16*noise(seed, 3, 3))[..., None], 0, 1), m)                                  # 水泥底上抹刀的紋路
    c.put(INK, m*soft(1-shift(m, 1.6, 2.2), .4), .8); c.put(WHITE*.7, np.clip(m-shift(m, -.6, -.7), 0, 1), .5)
    x, y = ring[4]; bit = mask([(x-way*12, y-7), (x-way*3, y-5.5), (x-way*2, y-.6), (x-way*8, y+.6)]); c.put(INK, shift(bit, .9, 1.2)*m, .7); c.put(WHITE*.86, bit*m); return c.done()            # 還黏著的一小塊

# --- 薄木板（柵欄、棧板、桌面）：順著木紋裂開，邊緣掉一小截 ------------------------
def split(seed, long):
    c, r = Cell(), random.Random(seed); n = 15; y0 = CY+r.uniform(-1, 1); x0 = CX-long/2; mid = r.uniform(.38, .62)
    path = [(x0+long*i/n, y0+2.2*math.sin(i*.5+seed)+r.uniform(-.7, .7)) for i in range(n+1)]; swell = [max(0, 1-abs(i/n-mid)/(.62 if i/n < mid else .5))**1.3 for i in range(n+1)]
    open_ = mask([(x, y-3.6*k-.2) for (x, y), k in zip(path, swell)]+[(x, y+2.6*k+.2) for (x, y), k in reversed(list(zip(path, swell)))])
    peel = mask([(x+r.uniform(-1, 1), y-k*r.uniform(4.2, 9)-.3) for (x, y), k in zip(path, swell)]+[(x, y+k*r.uniform(3.4, 7)+.3) for (x, y), k in reversed(list(zip(path, swell)))])
    c.put(INK, soft(peel, .5), .6); c.put(wood(RAW), peel); f = noise(seed+3, 24, .9); c.put(wood(PALE), peel*np.clip(f*7, 0, 1), .85); c.put(INK*2, peel*np.clip((-f-.2)*8, 0, 1), .7)
    c.put(PALE*1.1, np.clip(peel-shift(peel, 0, -.6), 0, 1), .55); c.put(INK*.5, open_); c.put(PALE, np.clip(shift(open_, 0, .7)-open_, 0, 1), .7)
    for side in (-1, 1): crack(c, r, CX+side*long*.3, y0+r.uniform(2, 5)*r.choice((-1, 1)), side, r.uniform(10, 18), 1.0)
    return c.done()
def bite(seed, wide, deep):
    """上緣掉一小截：回傳畫面和要挖空的範圍。圖的上緣就是板子的邊。"""
    c, r = Cell(), random.Random(seed); n = 9; xs = [CX-wide/2+wide*i/n for i in range(n+1)]; low = [0]+[deep*r.uniform(.45, 1)*(1 if 1 < i < n-1 else .6) for i in range(1, n)]+[0]
    hole = mask([(xs[0], -2)]+[p for i in range(n+1) for p in ((xs[i]-r.uniform(.2, 1.6), low[i]), (xs[i]+r.uniform(.4, 1.8), low[i]*r.uniform(.72, 1)))]+[(xs[-1], -2)])
    peel = mask([(xs[0]-r.uniform(5, 12), -2)]+[(xs[i]+r.uniform(-1, 1)*3, low[i]+r.uniform(1.6, 7)) for i in range(n+1)]+[(xs[-1]+r.uniform(5, 12), -2)])
    f = noise(seed+3, 24, .9); c.put(INK, soft(peel, .4), .6); c.put(wood(RAW), peel); c.put(wood(PALE), peel*np.clip(f*7, 0, 1), .85); c.put(INK*2, peel*np.clip((-f-.2)*8, 0, 1), .7)
    for side in (-1, 1): crack(c, r, CX+side*wide*.4, deep*.7+r.uniform(0, 3), side, r.uniform(12, 22), 1.1)
    c.put(INK, np.clip(soft(hole, .45)*1.6-hole, 0, 1)*peel, .55); gone = Cell(); gone.put(np.ones(3), hole); return c.done(), gone.done()
def cells():
    a, b = bite(3, 34, 15), bite(8, 22, 20)
    return [
        [card_bullet(1, 4.6), card_bullet(2, 4.1), card_bullet(3, 5.0), card_bullet(4, 4.4), card_torn(5, 27, 13), card_torn(9, 22, 14), card_cut(7, 78, -.22, 3.0), card_cut(8, 60, .3, 2.7)],
        [stone_bullet(1, 4.4), stone_bullet(2, 3.8), stone_bullet(3, 5.0), stone_bullet(4, 4.2), stone_big(5, 30, 17), stone_big(6, 24, 18), scrape(7, 70, -.3, 1.5, GREY, (-.2, .23), 3), scrape(8, 52, .34, 1.3, GREY, (.1,), 3)],
        [brick_bullet(1, 5.6, .1), brick_bullet(2, 4.8, -.2), brick_bullet(3, 6.0, .25), brick_bullet(4, 5.0, 0), brick_big(5, 32, 19), brick_big(6, 25, 18), scrape(7, 72, -.3, 1.8, CORE, (-.24, .05, .28), 3), scrape(8, 54, .36, 1.6, CORE, (-.1, .22), 4)],
        [tile_bullet(1, 4.4), tile_bullet(2, 3.8), tile_bullet(3, 4.8), tile_bullet(4, 4.0), tile_big(5, 28, 17), tile_big(6, 21, 16), scrape(7, 62, -.3, 1.0, WHITE, (-.15, .2), 4), scrape(8, 48, .32, .9, WHITE, (.05,), 3)],
        [split(5, 62), split(6, 48), a[0], b[0], cut(5, 60, .1, 1.7), cut(8, 46, -.12, 1.5), a[1], b[1]]]
