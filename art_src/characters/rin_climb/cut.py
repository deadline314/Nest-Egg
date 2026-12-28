"""爬梯子的背面零件：從核可的目標圖 target.png 切，不另外畫。
梯子很規則，算得出沒有人的背景，相減就是人。袖子和腿拉直成長條（沿著骨軸取樣），遊戲裡再沿著關節彎；
左右兩邊共用同一張：右袖＝左袖反過來，左腿＝右腿拿掉槍套再反過來。鐵手與槍套永遠在她的右邊。
用法：python cut.py <輸出資料夾>
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).parent
OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)
SOFT = 1.2   # 邊緣柔化


def person(im):
    H, W = im.shape[:2]
    f = im.astype(np.float32)
    plate = np.repeat(np.median(f[:, 196:204], axis=1)[:, None], W, 1)
    side = np.median(f[20:180], axis=0)[None]
    for a, b in ((0, 196), (598, W)):
        plate[:, a:b] = side[:, a:b]
    m = (np.abs(f - plate).max(2) > 20).astype(np.uint8)
    for x0, y0, x1, y1 in ((498, 618, 508, 652), (597, 640, 620, 660), (606, 628, 620, 660)):   # 直桿和橫桿的碎片
        m[y0:y1, x0:x1] = 0
    m[1284:1300, 296:385] = 0   # 左靴底下的影子
    m[1276:1300, 374:385] = 0
    _, lab, st, _ = cv2.connectedComponentsWithStats(m, connectivity=4)
    big = (lab == 1 + st[1:, 4].argmax()).astype(np.uint8)
    edge, _ = cv2.findContours(big, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
    out = np.zeros_like(m)
    cv2.drawContours(out, edge, -1, 1, -1)
    return out


def poly(shape, pts):
    m = np.zeros(shape, np.uint8)
    cv2.fillPoly(m, [np.array(pts, np.int32)], 1)
    return m


def save(name, bgr, alpha, pivot, box=None):
    a = cv2.GaussianBlur(alpha.astype(np.float32), (0, 0), SOFT) * alpha.astype(np.float32) ** 0.0
    a = np.clip((a - 0.35) / 0.5, 0, 1)
    ys, xs = np.nonzero(a > 0.01)
    x0, y0, x1, y1 = xs.min() - 2, ys.min() - 2, xs.max() + 3, ys.max() + 3
    x0, y0 = max(x0, 0), max(y0, 0)
    # 透明處也填上旁邊的顏色，縮小時邊緣才不會發灰
    solid = (alpha > 0).astype(np.uint8)
    near = cv2.erode(solid, np.ones((3, 3), np.uint8))
    _, idx = cv2.distanceTransformWithLabels(1 - near, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    yy, xx = np.nonzero(near)
    table = np.zeros((idx.max() + 1, 3), np.uint8)
    table[idx[yy, xx]] = bgr[yy, xx]
    full = np.where(near[..., None] > 0, bgr, table[idx])
    rgba = np.dstack([full, (a * 255).astype(np.uint8)])[y0:y1, x0:x1]
    cv2.imwrite(str(OUT / (name + '.png')), rgba)
    META[name] = {'size': [int(x1 - x0), int(y1 - y0)], 'pivot': [round(float(pivot[0] - x0), 1), round(float(pivot[1] - y0), 1)]}


def strip(bgr, alpha, line, half):
    """沿著折線取樣，拉成一張直的圖：上下是骨頭的方向，左右是粗細。"""
    pts = np.array(line, np.float32)
    seg = np.r_[0, np.cumsum(np.hypot(*np.diff(pts, axis=0).T))]
    n = int(seg[-1])
    t = np.arange(n, dtype=np.float32)
    c = np.stack([np.interp(t, seg, pts[:, 0]), np.interp(t, seg, pts[:, 1])], 1)
    c = np.stack([cv2.GaussianBlur(np.pad(c[:, k], 40, mode='reflect', reflect_type='odd')[None].astype(np.float32), (0, 0), 14)[0][40:-40] for k in (0, 1)], 1)
    d = np.gradient(c, axis=0)
    d /= np.hypot(d[:, 0], d[:, 1])[:, None]
    nrm = np.stack([d[:, 1], -d[:, 0]], 1)
    off = np.arange(-half, half + 1, dtype=np.float32)
    mx = (c[:, 0:1] + nrm[:, 0:1] * off[None]).astype(np.float32)
    my = (c[:, 1:2] + nrm[:, 1:2] * off[None]).astype(np.float32)
    return cv2.remap(bgr, mx, my, cv2.INTER_CUBIC), (cv2.remap(alpha.astype(np.float32), mx, my, cv2.INTER_LINEAR) > 0.5).astype(np.uint8)


def round_top(a, tall):
    """上端收圓：接在肩膀和髖裡面，轉到哪個角度都不會露出方角。"""
    a = a.copy()
    xs = np.nonzero(a[tall])[0]
    c, r = (xs[0] + xs[-1]) / 2, (xs[-1] - xs[0]) / 2 + 1
    y, x = np.mgrid[:tall, :a.shape[1]]
    a[:tall] = (((x - c) / r) ** 2 + ((tall - y) / tall) ** 2 <= 1).astype(np.uint8)
    return a


META = {}
im = cv2.imread(str(HERE / 'target.png'))
man = person(im)
S = man.shape
hsv = cv2.cvtColor(im, cv2.COLOR_BGR2HSV)

# --- 頭和馬尾：不是深藍色的那一塊 ---
area = poly(S, [(340, 300), (470, 300), (470, 470), (455, 640), (355, 640), (340, 470)])
navy = ((hsv[..., 0] > 105) & (hsv[..., 0] < 128) & (hsv[..., 1] > 70)).astype(np.uint8)
light = area & man & ((hsv[..., 2] > 130) | ((hsv[..., 0] > 140) & (hsv[..., 1] > 80))).astype(np.uint8)
light = cv2.morphologyEx(light, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8))
hair = cv2.dilate(light, np.ones((5, 5), np.uint8)) & man
hair |= poly(S, [(340, 300), (470, 300), (470, 452), (440, 476), (362, 476), (345, 452)]) & man
hair[:478] &= 1 - (navy[:478] & (np.arange(S[0])[:478, None] > 470))
_, lab, st, _ = cv2.connectedComponentsWithStats(hair)
hair = (lab == 1 + st[1:, 4].argmax()).astype(np.uint8)
save('head', im, hair, (408, 486))

# --- 上身：右半邊反過來當左半邊，馬尾底下補成外套 ---
mid = 398
body = im.copy()
hole = cv2.dilate(hair, np.ones((7, 7), np.uint8))
hole[:468] = 1
collar_y, hem_y = 478, 740
for y in range(collar_y, hem_y):   # 每一列用馬尾兩側的顏色接起來
    xs = np.nonzero(hole[y, 330:500])[0]
    if len(xs) and y > 505:
        a, b = xs.min() + 330 - 3, xs.max() + 330 + 3
        t = np.linspace(0, 1, b - a)[:, None]
        body[y, a:b] = body[y, a] * (1 - t) + body[y, b] * t
body[:512, 345:mid + 60] = np.where(hole[:512, 345:mid + 60, None] > 0, (62, 37, 32), body[:512, 345:mid + 60])
trunk = poly(S, [(mid, 486), (430, 484), (462, 474), (474, 486), (470, 508), (500, 524), (508, 560), (503, 620), (502, 690), (486, 742), (mid, 744)]) & cv2.dilate(man, np.ones((3, 3), np.uint8))
half = trunk.copy()
half[:, :mid] = 0
mirror = lambda a: cv2.warpAffine(a, np.float32([[-1, 0, 2 * mid], [0, 1, 0]]), (S[1], S[0]), flags=cv2.INTER_NEAREST)
both = half | mirror(half)
torso = np.where((np.arange(S[1])[None] < mid)[..., None], mirror(body), body)
cv2.polylines(torso, [np.array([(mid - 60, 492), (mid - 30, 486), (mid + 30, 486), (mid + 60, 492)], np.int32)], False, (18, 10, 10), 3)
both[728:] &= cv2.dilate(navy | mirror(navy), np.ones((3, 3), np.uint8))[728:]
both[736:] = 0
rim, _ = cv2.findContours(both, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
cv2.drawContours(torso, rim, -1, (18, 10, 10), 5)   # 手臂在身體前方（離鏡頭遠），肩膀的邊線要完整
save('torso', torso, both, (mid, 735))

# --- 骨盆：短褲到褲口的青色邊 ---
cyan = ((hsv[..., 0] > 80) & (hsv[..., 0] < 100) & (hsv[..., 1] > 120)).astype(np.uint8)
pel = poly(S, [(415, 715), (480, 715), (520, 760), (540, 830), (540, 862), (500, 885), (455, 899), (415, 899)]) & man
hmid = 415
half = pel.copy()
half[:, :hmid] = 0
flip = lambda a: cv2.warpAffine(a, np.float32([[-1, 0, 2 * hmid], [0, 1, 0]]), (S[1], S[0]), flags=cv2.INTER_NEAREST)
shorts = np.where((np.arange(S[1])[None] < hmid)[..., None], flip(im), im)
C = 16   # 反過來接的地方只留一條淡淡的線
t = np.linspace(0, 1, 2 * C)[None, :, None]
shorts[735:880, hmid - C:hmid + C] = shorts[735:880, hmid - C - 1][:, None] * (1 - t) + shorts[735:880, hmid + C][:, None] * t
line = shorts.copy()
cv2.line(line, (hmid, 772), (hmid, 886), (24, 17, 18), 3, cv2.LINE_AA)
shorts = cv2.addWeighted(shorts, 0.45, line, 0.55, 0)
both = half | flip(half)
both[:728] = 0
save('pelvis', shorts, both, (hmid, 738))

# --- 袖子（左，舉高的那隻）與兩隻前臂 ---
sleeve = poly(S, [(196, 318), (276, 318), (292, 400), (322, 468), (352, 484), (352, 560), (318, 580), (299, 592), (262, 540), (196, 380)]) & man & (1 - hair)
sleeve &= 1 - cv2.erode(poly(S, [(300, 595), (296, 570), (330, 600), (360, 600), (330, 575)]), np.ones((1, 1), np.uint8))
b, a = strip(im, sleeve, [(334, 552), (318, 525), (240, 385), (243, 324)], 56)
a[:70, :15] = 0   # 領口那邊帶進來的一小角
a = round_top(a, 46)
keep = strip(im, sleeve, [(334, 552), (318, 525), (240, 385), (243, 324)], 56)[1]
b[(a > 0) & (keep == 0)] = (74, 40, 38)
edge = a - cv2.erode(np.pad(a, 1), np.ones((5, 5), np.uint8))[1:-1, 1:-1]
edge[46:] = 0
b[edge > 0] = (14, 9, 10)
save('sleeve', b, a, (56, 0))
arm = poly(S, [(225, 180), (305, 180), (305, 235), (272, 340), (215, 340)]) & man & (1 - navy)
arm[322:] = 0
save('arm_skin', im, arm, (262, 210))
arm = poly(S, [(485, 398), (570, 398), (600, 556), (560, 556), (530, 520), (485, 450)]) & man & (1 - navy)
save('arm_metal', im, arm, (530, 427))

# --- 腿（右，打直的那隻）：大腿往上補進短褲底下 ---
leg = im.copy()
legm = poly(S, [(408, 860), (548, 860), (548, 1345), (440, 1345), (408, 900)]) & man
legm[:905] = 0
top = leg[906:908].mean(0)
for y in range(800, 907):
    leg[y] = top
    legm[y] = legm[908]
plain = leg.copy()
plainm = legm.copy()
TOP, END = 903, 1044   # 槍套拿掉：每一列照上下兩列同一個位置的顏色接起來，輪廓連成一條線
ends = [np.nonzero(legm[y])[0][[0, -1]].astype(float) for y in (TOP, END)]
ends[0][1] = 534
for y in range(TOP + 1, END):
    t = (y - TOP) / (END - TOP)
    l, r = ends[0] * (1 - t) + ends[1] * t
    xs = np.arange(int(l), int(r) + 1)
    u = (xs - l) / (r - l)
    rowat = lambda yy, e: np.stack([np.interp(e[0] + u * (e[1] - e[0]), np.arange(S[1]), leg[yy, :, k]) for k in range(3)], 1)
    plain[y, xs] = rowat(TOP - 1, ends[0]) * (1 - t) + rowat(END, ends[1]) * t
    plain[y, int(l):int(l) + 3] = plain[y, int(r) - 2:int(r) + 1] = (14, 9, 10)
    plainm[y] = 0
    plainm[y, xs] = 1
line = [(476, 806), (476, 860), (484, 1110), (486, 1330)]
for name, pic, m in (('leg_gun', leg, legm), ('leg', plain, plainm)):
    b, a = strip(pic, m, line, 76)
    a = round_top(a, 60)
    a[-12:] &= (np.abs(np.arange(a.shape[1]) - 76) < 27).astype(np.uint8)
    save(name, b, a, (76, 0))
boot = poly(S, [(425, 1322), (540, 1322), (540, 1535), (425, 1535)]) & man
boot[:1332] &= poly(S, [(450, 1322), (514, 1322), (514, 1340), (450, 1340)])[:1332]
save('boot', im, boot, (480, 1508))
# --- 發光的鞋底和褲邊：同色、同亮度，跟遊戲裡轉身的背面圖一樣 ---
for name, colour in (('boot', (145, 21, 219)), ('pelvis', (214, 213, 0))):
    pic = cv2.imread(str(OUT / f'{name}.png'), cv2.IMREAD_UNCHANGED).astype(int)
    blue, green, red, alpha = pic.transpose(2, 0, 1)
    lit = (alpha > 200) & ((red > 120) & (blue > 90) & (green < 90) if name == 'boot' else (green > 110) & (blue > 110) & (red < 100))
    cv2.imwrite(str(OUT / f'{name}_glow.png'), np.dstack([np.full(lit.shape, c, np.uint8) for c in colour] + [lit.astype(np.uint8) * 255]))
(OUT / 'cut.json').write_text(json.dumps(META, indent=1), encoding='utf-8')
