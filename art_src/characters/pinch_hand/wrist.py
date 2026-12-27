"""帳本的手：手腕往左接一小段前臂，越往袖口越寬，最後淡掉，接到骨架自己的前臂。"""
from PIL import Image, ImageDraw
import numpy as np
D = 'art_src/characters/pinch_hand/fine/'
S = 4
for n in ('ledger_hand', 'ledger_fingers'):
    im = Image.open(D + n + '.png').convert('RGBA')
    a = np.array(im)
    light, dark = a[307, 172, :3].copy(), a[330, 172, :3].copy()
    for y in range(296, 303):                     # 手腕上緣那條橫線拿掉一段，不然像切口
        for x in range(164, 180):
            if a[y, x, :3].sum() < 200 and a[y, x, 3] and (n == 'ledger_fingers' or y > 299):
                a[y, x, :3] = light
    im = Image.fromarray(a)
    w, h = im.size
    big = Image.new('RGBA', (w * S, h * S)); d = ImageDraw.Draw(big)
    p = lambda pts: [(x * S, y * S) for x, y in pts]
    top = [(172, 301), (160, 299.5), (148, 297.5), (134, 296)]
    bot = [(134, 344), (148, 341.5), (160, 338.5), (172, 337.5)]
    d.polygon(p(top + bot), fill=(*light, 255))
    d.polygon(p([(172, 313), (160, 318), (148, 324), (134, 329)] + bot), fill=(*dark, 255))
    d.line(p(top[::-1]), fill=(26, 16, 14, 255), width=5); d.line(p(bot), fill=(26, 16, 14, 255), width=6)
    stub = np.array(big.resize((w, h), Image.LANCZOS)).astype(float)
    fade = np.clip((np.arange(w) - 136) / 14.0, 0, 1)
    stub[..., 3] *= fade[None, :]
    out = Image.fromarray(stub.astype('uint8'))
    if n == 'ledger_hand':                        # 在帳本後面看不到的上緣照樣在帳本前面：手托著書
        base = im.copy(); base.alpha_composite(out); hand = im.crop((169, 0, w, h)); base.paste(hand, (169, 0), hand); im = base
    else:
        out.alpha_composite(im); im = out
    im.save(D + n + '.png')
o = Image.new('RGB', (1600, 600), (60, 120, 60))
for k, n in enumerate(('ledger_hand', 'ledger_fingers')):
    c = Image.open(D + n + '.png').crop((110, 250, 310, 400)).resize((800, 600)); o.paste(c, (k * 800, 0), c)
o.save('D:/NestEggScratch/umbrella/l.png')
