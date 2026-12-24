"""裝卸場打瞌睡的守衛（NE-530）：從專門畫的坐姿圖去背、低頭閉眼、縮短下巴，分成三片（領子後面、頭、身體）與一塊寫字板，
存到 art/figures/ch2_guard_asleep/。原圖像素照用，只補後頸、眼皮與下巴的外框線。
python art_src/characters/ch2_guard_asleep/build.py [--preview=<png>]"""
import json
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd
HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / 'art/figures/ch2_guard_asleep'
sys.path.insert(0, str(HERE.parents[2] / 'tools/assets'))
from depth_normals import depth_normal_map
ANGLE, SHIFT = 30.0, (0.0, 3.0)   # 頭往前低幾度
src = Image.open(HERE / 'seated.png').convert('RGB')
W, H = src.size
a = np.asarray(src).astype(float)
lum = a @ [.299, .587, .114]
sat = a.max(2) - a.min(2)
O = (80, 220)
def P(*pts): return [(O[0] + x / 5, O[1] + y / 5) for x, y in pts]
def poly(pts, s=4):
    m = Image.new('L', (W * s, H * s)); ImageDraw.Draw(m).polygon([(x * s, y * s) for x, y in pts], fill=255)
    return np.asarray(m.resize((W, H), Image.BOX)).astype(float) / 255
# 背景：從四周往裡淹，碰到外框線停；寫字板手描蓋掉
board = poly([(60, 1100), (60, 975), (187, 946), (194, 945.5), (230, 954), (268, 960), (300, 970), (327, 973.5), (337, 973), (420, 973), (420, 1100)])
free = (lum > 62) & (sat < 34)
free |= board > .5
hair = poly(P((118, 540), (150, 640), (185, 665), (225, 745), (245, 775), (600, 700), (600, 350), (140, 540)))   # 後腦的頭髮也是灰的，不能淹進去
free &= hair < .5
lab, n = nd.label(free)
edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
bg = np.isin(lab, list(edge))
for k in range(1, n + 1):     # 兩腿之間那一塊牆
    r = lab == k
    if not bg[r].any() and r.sum() > 1500 and lum[r].mean() > 180: bg |= r
# 地板影子：左下角衣襬外面那一塊
fg = ~bg & ~(poly([(60, 850), (93, 850), (104, 880), (118, 908), (150, 932), (190, 943), (260, 958), (300, 968), (300, 990), (60, 990)]) > .5)
lab, n = nd.label(fg); fg = lab == np.argmax(np.concatenate([[0], nd.sum(fg, lab, range(1, n + 1))]))
hole = nd.binary_fill_holes(fg) & ~fg; lab, n = nd.label(hole)
for k in range(1, n + 1):
    if (lab == k).sum() < 40 or lum[lab == k].mean() < 150: fg |= lab == k
fg &= ~((poly([(715, 915), (752, 915), (752, 935), (715, 935)]) > .5) & (lum > 120))
# 外框線邊緣的混色：照附近背景的亮度反推線佔了幾成，顏色換成線的深色
B = nd.maximum_filter(np.where(fg, 0, lum), 7)
band = nd.binary_dilation(fg, iterations=1) & (nd.distance_transform_edt(fg) <= 2.2)
grey = band & ((sat < 45) | ~fg)
alpha = fg.astype(float)
alpha[grey] = np.clip((B[grey] - lum[grey]) / np.maximum(B[grey] - 45, 20), 0, 1)
rgb = a.copy()
idx = nd.distance_transform_edt(~(fg & (lum < 48)), return_distances=False, return_indices=True)
part = grey & (alpha < .98)
rgb[part] = a[idx[0][part], idx[1][part]]
# 邊緣收順：不透明度抹開不到一格，外面先鋪線的顏色
far = ~fg; rgb[far] = a[idx[0][far], idx[1][far]]
soft = nd.gaussian_filter(alpha, .9); rim = nd.distance_transform_edt(fg) <= 2.5
alpha = np.where(rim, np.clip((soft - .5) * 1.7 + .5, 0, 1), alpha)
full = np.dstack([rgb, alpha * 255]).clip(0, 255).astype(np.uint8)
def cut(mask): o = full.copy(); o[..., 3] = (o[..., 3] * mask).astype(np.uint8); return Image.fromarray(o)
# 近側領子以上是頭；遠側領子與襯衫在頭後面
above = poly(P((-200, -200), (1300, -200), (1300, 960), (722, 957), (712, 984), (640, 957), (470, 875), (350, 818), (250, 773), (236, 764), (222, 748), (180, 690), (-200, 690)))
head = cut(above)
torso = cut(1 - above)
near_collar = 1 - poly(P((-300, -300), (1400, -300), (1400, 1500), (860, 1500), (846, 1290), (822, 1252), (690, 1190), (764, 1030), (712, 984), (470, 875), (250, 775), (110, 748), (-300, 740)))
front = cut((1 - above) * near_collar)
# 眼皮：蓋掉眼睛，畫一條往下彎的閉眼線
S = 6
hd = head.resize((W * S, H * S), Image.LANCZOS); d = ImageDraw.Draw(hd)
def Q(*pts): return [(x * S, y * S) for x, y in P(*pts)]
skin = tuple(int(v) for v in np.median(a[326:333, 200:206].reshape(-1, 3), 0)) + (255,)
patch = Image.new('L', hd.size); ImageDraw.Draw(patch).polygon(Q((684, 478), (740, 458), (778, 455), (783, 500), (778, 545), (755, 556), (700, 520), (680, 500)), fill=255)
patch = patch.filter(ImageFilter.GaussianBlur(5)); hd.paste(Image.new('RGBA', hd.size, skin), (0, 0), patch)
d = ImageDraw.Draw(hd)
def curve(p, w, col):
    t = np.linspace(0, 1, 40); p = np.array(Q(*p)); b = ((1 - t)**2)[:, None] * p[0] + (2 * t * (1 - t))[:, None] * p[1] + (t**2)[:, None] * p[2]
    for i, (x, y) in enumerate(b):
        r = w * S / 5 * (.45 + .55 * np.sin(np.pi * t[i])) / 2; d.ellipse((x - r, y - r, x + r, y + r), fill=col)
dark = (38, 30, 30, 255); fold = (122, 92, 76, 255)
curve([(697, 497), (738, 528), (783, 512)], 8, dark)
curve([(694, 478), (738, 480), (782, 474)], 4, fold)
curve([(712, 530), (742, 548), (768, 540)], 4, fold)
curve([(697, 497), (688, 500), (678, 510)], 4, dark)
# 下巴：嘴以下縮短，邊緣在放大的圖上收順，再描一圈外框線
box = (int((O[0] + 470 / 5) * S), int((O[1] + 742 / 5) * S), int((O[0] + 960 / 5) * S), int((O[1] + 1000 / 5) * S))
chin = np.asarray(hd.crop(box)).astype(float)
ch_h, ch_w = chin.shape[:2]
yy = np.arange(ch_h) * 1.42; low = np.clip(yy.astype(int), 0, ch_h - 1); chin = np.where((yy < ch_h)[:, None, None], chin[low], 0)
ch_a = nd.gaussian_filter(chin[..., 3] / 255, 4.5); ch_a[:14] = chin[:14, :, 3] / 255
solid = ch_a > .5; inside = nd.distance_transform_edt(np.pad(solid, ((40, 40), (40, 40)), mode='edge'))[40:-40, 40:-40]
idx = nd.distance_transform_edt(chin[..., 3] < 250, return_distances=False, return_indices=True)
ch_rgb = chin[idx[0], idx[1], :3]
yx = np.mgrid[:ch_h, :ch_w]; jaw = np.clip((yx[1] - 200) / 60, 0, 1) * np.clip((yx[0] - 4) / 16, 0, 1)   # 只描前面，脖子那側藏在領子裡
ink = np.clip((6.5 - inside) / 2, 0, 1) * jaw
ch_rgb = ch_rgb * (1 - ink[..., None]) + np.array([30, 26, 28.0]) * ink[..., None]
edge_a = np.clip((ch_a - .5) * 6 + .5, 0, 1)
arr = np.array(hd); arr[box[1]:box[3], box[0]:box[2]] = np.dstack([ch_rgb, edge_a * 255]).clip(0, 255).astype(np.uint8)
hd = Image.fromarray(arr)
head = hd.resize((W, H), Image.LANCZOS)
PIVOT = P((330, 830))[0]
# 預乘再轉，邊才不會滲出背景色
h = np.asarray(head).astype(float); pre = h.copy(); pre[..., :3] *= h[..., 3:] / 255
ch = [Image.fromarray(pre[..., i].astype(np.float32)).rotate(-ANGLE, Image.BICUBIC, center=PIVOT, translate=SHIFT) for i in range(4)]
r = np.dstack([np.asarray(c) for c in ch]); al = r[..., 3:].clip(0, 255); r[..., :3] = np.where(al > 1, r[..., :3] * 255 / np.maximum(al, 1), 0)
head = Image.fromarray(np.dstack([r[..., :3], al]).clip(0, 255).astype(np.uint8))
# 低頭以後露出來的後頸：膚色、靠後一道暗面、外框線
def spin(pts):
    t = np.radians(ANGLE); o = []
    for x, y in P(*pts):
        dx, dy = x - PIVOT[0], y - PIVOT[1]; o.append((PIVOT[0] + dx * np.cos(t) - dy * np.sin(t) + SHIFT[0], PIVOT[1] + dx * np.sin(t) + dy * np.cos(t) + SHIFT[1]))
    return o
nape = spin([(205, 690)])[0]; base = P((186, 800))[0]
mid = ((nape[0] + base[0]) / 2 - 4, (nape[1] + base[1]) / 2 - 1)
t = np.linspace(0, 1, 30)[:, None]; back = (1 - t)**2 * np.array(nape) + 2 * t * (1 - t) * np.array(mid) + t**2 * np.array(base)
neck = Image.new('RGBA', (W * S, H * S)); nd_ = ImageDraw.Draw(neck)
sc = lambda q: [(x * S, y * S) for x, y in q]
nd_.polygon(sc(list(map(tuple, back)) + P((400, 930), (700, 990)) + spin([(600, 850), (450, 700)])), fill=skin[:3] + (255,))
shade = [(x + 5.5, y) for x, y in back]
nd_.polygon(sc(list(map(tuple, back)) + shade[::-1]), fill=(124, 92, 76, 255))
nd_.line(sc(map(tuple, back)), fill=(24, 22, 26, 255), width=int(1.5 * S))
neck = neck.resize((W, H), Image.LANCZOS)
neck.alpha_composite(head)
# 寫字板：被衣襬蓋住的那個角補齊，壓扁成放在地上的角度
board_im = Image.new('RGBA', (W * 4, H * 4)); bd = ImageDraw.Draw(board_im); q4 = lambda pts: [(x * 4, y * 4) for x, y in pts]
bd.polygon(q4([(81, 982), (194, 931), (347, 982), (234, 1036)]), fill=(38, 38, 44, 255)); bd.polygon(q4([(104, 979), (194, 939), (325, 981), (229, 1022)]), fill=(190, 184, 176, 255))
board_im = board_im.resize((W, H), Image.LANCZOS)
seen = poly([(80, 982), (187, 946), (194, 945.5), (230, 954), (268, 960), (300, 970), (327, 975), (348, 981), (348, 986), (235, 1038), (80, 986)])
seen *= np.asarray(board_im)[..., 3] / 255.0
real = Image.fromarray(np.dstack([a, seen * 255]).clip(0, 255).astype(np.uint8)); board_im.alpha_composite(real)

# 畫面的腳下：整張往後轉幾度讓臀部和腳跟落在同一條地面線上，再換成每世界像素 20 圖像素
LEAN, SOURCE_PX, PX, HIP = 6.6, 23.6, 20, (232.0, 968.0)
def place(im):
    pre = np.asarray(im).astype(float); pre[..., :3] *= pre[..., 3:] / 255
    size = (round((W + 120) * PX / SOURCE_PX), round((H + 40) * PX / SOURCE_PX)); k = SOURCE_PX / PX
    c, s_ = np.cos(np.radians(LEAN)), np.sin(np.radians(LEAN)); ox, oy = HIP[0] + 60, HIP[1]
    m = (c * k, -s_ * k, HIP[0] - (c * ox - s_ * oy), s_ * k, c * k, HIP[1] - (s_ * ox + c * oy))
    ch = [np.asarray(Image.fromarray(pre[..., i].astype(np.float32)).transform(size, Image.AFFINE, m, Image.BICUBIC)) for i in range(4)]
    o = np.dstack(ch); al = o[..., 3:].clip(0, 255); o[..., :3] = np.where(al > 1, o[..., :3] * 255 / np.maximum(al, 1), 0); o[..., 3:] = al
    return Image.fromarray(o.clip(0, 255).astype(np.uint8))
to_world = lambda x, y: [round((x - (HIP[0] + 60) * PX / SOURCE_PX) / PX, 3), round((y - HIP[1] * PX / SOURCE_PX) / PX, 3)]
def turned(pt):
    c, s_ = np.cos(np.radians(-LEAN)), np.sin(np.radians(-LEAN)); dx, dy = pt[0] - HIP[0], pt[1] - HIP[1]
    return [round((dx * c - dy * s_) / SOURCE_PX, 3), round((dx * s_ + dy * c) / SOURCE_PX, 3)]
OUT.mkdir(parents=True, exist_ok=True); parts = []; stack = Image.new('RGBA', place(torso).size)
board_small = board_im.crop((78, 928, 350, 1040)); board_small = board_small.resize((round(272 * PX / SOURCE_PX), round(112 * .32 * PX / SOURCE_PX)), Image.LANCZOS)
# 遠側的領子：只留頭後面看得到的那一塊，其餘和身體是同一片
full, near = np.asarray(torso), np.asarray(front)
gap = poly([(215, 372), (292, 392), (300, 440), (236, 470), (205, 450)]) > .5
far = full.copy(); far[~nd.binary_dilation(gap, iterations=3)] = 0
body = np.where(gap[..., None], near, full)
for name, im in (('collar', place(Image.fromarray(far))), ('head', place(neck)), ('body', place(Image.fromarray(body))), ('clipboard', board_small)):
    if name != 'clipboard': stack.alpha_composite(im)
    box = im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox(); box = (max(box[0] - 2, 0), max(box[1] - 2, 0), min(box[2] + 2, im.width), min(box[3] + 2, im.height))
    cut_im = im.crop(box); cut_im.save(OUT / f'{name}.png'); Image.fromarray((depth_normal_map(np.asarray(cut_im).astype(np.float32) / 255) * 255).round().astype(np.uint8)).save(OUT / f'{name}_n.png')
    parts.append({'file': name, 'at': to_world(box[0], box[1]) if name != 'clipboard' else [6.0, -0.75], 'size': [round(cut_im.width / PX, 3), round(cut_im.height / PX, 3)]})
parts[1]['turns_at'] = turned(PIVOT); parts[2]['breathes'] = True; parts[3]['still'] = True
# 原點往前移，背剛好靠在原點後方 7.1 像素的貨箱邊
move = -7.1 - parts[2]['at'][0]; back = -7.1
for part in parts:
    part['at'][0] = round(part['at'][0] + move, 3)
parts[1]['turns_at'][0] = round(parts[1]['turns_at'][0] + move, 3)
(OUT / 'figure.json').write_text(json.dumps({
    'description': '專門畫的坐姿圖，分片疊起來，只做呼吸與點頭（StillFigure）。單位是世界像素，原點在地面、背的前方 7.1。由 art_src/characters/ch2_guard_asleep/build.py 產生。',
    'top': -parts[1]['at'][1], 'back': back, 'front': round(back + parts[2]['size'][0], 3),
    'breath': {'seconds': 4.6, 'rise': 0.42, 'from_y': turned((150, 830))[1], 'to_y': turned((150, 470))[1], 'from_x': 11.3, 'to_x': 5.3},
    'nod': {'every': [7.0, 12.0], 'degrees': 5.0}, 'parts': parts}, ensure_ascii=False, indent=1) + '\n', encoding='utf8', newline='\n')
for arg in sys.argv[1:]:
    if arg.startswith('--preview='):
        g = Image.new('RGBA', stack.size, (96, 100, 108, 255)); g.alpha_composite(stack); o = to_world(0, 0)
        g.alpha_composite(board_small, (round((6.0 - o[0]) * PX), round((-0.75 - o[1]) * PX))); ImageDraw.Draw(g).line([(0, -o[1] * PX), (g.width, -o[1] * PX)], fill=(255, 210, 60)); g.convert('RGB').save(arg[10:])
