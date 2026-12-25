#!/usr/bin/env python3
"""檔案櫃倒下時滑出來的抽屜（NE-662）：抽屜口裡面、抽屜側板、撒在地上的紙，從櫃子原圖的顏色畫出來。
抽屜的面板和卷宗直接用櫃子原圖的那一塊，位置寫在 data/environment/prop_impacts.json 的 drawers。
用法：python tools/assets/cabinet_drawers.py（畫完跑 texture_import.py 再匯入）"""
import json, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
ROOT = Path(__file__).resolve().parents[2]; S = 6
def noise(w, h, seed, sx, sy):
    a = np.random.default_rng(seed).random((int(h/sy)+2, int(w/sx)+2)); return np.asarray(Image.fromarray((a*255).astype('uint8')).resize((w, h), Image.BICUBIC))/255-.5
def main():
    for name, entry in json.loads((ROOT/'data/environment/prop_impacts.json').read_text('utf8'))['drawers'].items():
        scene = name.split('__')[0]; base = Image.open(ROOT/f'art/environment/scene_props/{scene}/{name}.png').convert('RGBA'); w, h = base.size
        side_w, extra = entry['side_width'], entry['papers']['rect']
        sheet = Image.new('RGBA', (max(w+side_w, extra[0]+extra[2])*S, h*S)); d = ImageDraw.Draw(sheet)
        for i, one in enumerate(entry['parts']):
            x, y, bw, bh = one['front']; fx, fy, fw, fh = one['files']; steel = np.asarray(base.convert('RGB').crop((x+4, y+bh-22, x+24, y+bh-6))).reshape(-1, 3).mean(0)
            # 抽屜口：深色，靠上有陰影，兩邊各一條滑軌
            d.rectangle([(x-2)*S, (fy-2)*S, (x+bw+2)*S, (y+bh+1)*S], fill=(5, 9, 9, 255))
            for k in range(8): d.rectangle([(x+2+k)*S, (fy+k)*S, (x+bw-2-k)*S, (y+bh-2-k)*S], fill=tuple(int(5+k*c) for c in (1.0, 1.7, 1.6))+(255,))
            for gx in (x, x+bw-4): d.rectangle([gx*S, (y+bh*.45)*S, (gx+4)*S, (y+bh*.45+7)*S], fill=(62, 74, 76, 255), outline=(6, 9, 10, 255), width=S//2); d.line([(gx*S, (y+bh*.45+2)*S), ((gx+4)*S, (y+bh*.45+2)*S)], fill=(128, 144, 146, 255), width=S//2)
            # 側板：素鋼，比面板亮一點，中間一條滑軌，靠櫃子那頭暗
            tile = np.zeros((bh*S, side_w*S, 3)); u = np.linspace(0, 1, side_w*S)[None, :, None]
            tile[:] = (steel*.55+steel.mean()*.45)*1.15+np.array((9, 9, 10)); tile *= .5+.62*u; tile *= (1+.35*noise(side_w*S, bh*S, i+3, 9*S, 1.2*S))[..., None]
            plate = Image.fromarray(tile.clip(0, 255).astype('uint8')); p = ImageDraw.Draw(plate); m = int(bh*.45)*S
            p.rectangle([0, m, side_w*S, m+9*S], fill=(74, 86, 88)); p.rectangle([0, m, side_w*S, m+S], fill=(142, 156, 158)); p.rectangle([0, m+4*S, side_w*S, m+5*S], fill=(20, 25, 27)); p.rectangle([0, m+8*S, side_w*S, m+9*S], fill=(12, 16, 17))
            p.rectangle([0, 0, side_w*S, 2*S], fill=(116, 136, 132)); p.rectangle([0, bh*S-2*S, side_w*S, bh*S], fill=(8, 12, 12)); p.rectangle([0, 2*S, side_w*S, 3*S], fill=(12, 18, 18))
            sheet.paste(plate, (w*S, y*S))
        # 撒在地上的紙：側面看過去很扁的幾張，和一個掉出來的卷宗
        r = random.Random(7); px, py, pw, ph = extra; sheet.paste((0, 0, 0, 0), [px*S, py*S, (px+pw)*S, (py+ph)*S])
        for k, (cx, long, lift, tone) in enumerate(((.17, 25, 4, (150, 148, 138)), (.81, 24, 5, (160, 158, 147)), (.50, 38, 12, (150, 100, 38)), (.52, 30, 9, (184, 182, 171)), (.36, 26, 5, (196, 194, 183)))):
            x0 = px+pw*cx-long/2; y0 = py+ph-1-(k % 3); t = r.uniform(4, 8); bend = r.uniform(-1, 1.6)
            quad = [(x0, y0), (x0+t, y0-lift), (x0+long*.55+t, y0-lift-bend), (x0+long+t*.6, y0-lift+.6), (x0+long-t*.4, y0+.2), (x0+long*.5, y0-bend*.4)]
            d.polygon([(a*S, (b+1.1)*S) for a, b in quad], fill=(8, 9, 10, 255)); d.polygon([(a*S, b*S) for a, b in quad], fill=tone+(255,), outline=(26, 24, 22, 255), width=S//2)
        sheet.resize((sheet.width//S, sheet.height//S), Image.BOX).save(ROOT/entry['picture'].removeprefix('res://')); print(name, sheet.width//S, h)
if __name__ == '__main__': main()
