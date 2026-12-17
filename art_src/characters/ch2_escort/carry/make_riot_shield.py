"""NE-475：把原生立繪 raw/riot_shield_s47501.png 轉成押運手密度的零件來源（carry/riot_shield.png、_glow.png、.json）。
cut_layers.py 的 carry_over 會把它們放進 art/characters/ch2_escort/parts。純 CPU，可重跑（同輸入同輸出）。
- 去掉 alpha < 16 的背景雜點，取不透明範圍裁切
- 縮到押運手的貼圖密度：盾高 22 世界像素 × (1 / 0.03935) ≈ 559 貼圖像素（LANCZOS，k < 1 的降採樣：原圖約 1300 像素高，遊戲裡最多顯示約 70 像素高）
- 支點在握把：寬度四分之一、高度中間的橫帶上（和鎮暴員的盾同一個位置）
- 發光層：只取兩條黃色反光膠帶（亮、飽和、偏黃）"""
import json
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).parent
SRC = HERE / "raw" / "riot_shield_s47501.png"
TEX_SCALE = 0.03935
HEIGHT_WP = 22.0


def main() -> None:
    im = np.asarray(Image.open(SRC).convert("RGBA")).copy()
    im[im[..., 3] < 16] = 0
    ys, xs = np.nonzero(im[..., 3])
    im = im[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h = round(HEIGHT_WP / TEX_SCALE)
    w = round(im.shape[1] * h / im.shape[0])
    # 預乘 alpha 再縮，透明邊不帶背景色。
    f = im.astype(np.float64) / 255.0
    f[..., :3] *= f[..., 3:4]
    small = np.asarray(Image.fromarray((f * 255).round().astype(np.uint8), "RGBA").resize((w, h), Image.LANCZOS)).astype(np.float64)
    a = small[..., 3:4]
    rgb = np.where(a > 0, small[..., :3] * 255.0 / np.maximum(a, 1), 0)
    out = np.dstack([rgb, a]).clip(0, 255).round().astype(np.uint8)
    out[out[..., 3] < 8] = 0
    Image.fromarray(out, "RGBA").save(HERE / "riot_shield.png")
    r, g, b = (out[..., i].astype(int) for i in range(3))
    tape = (r > 150) & (g > 120) & (b < 110) & (r - b > 90) & (abs(r - g) < 70) & (out[..., 3] > 200)
    glow = np.zeros_like(out)
    glow[tape] = out[tape]
    Image.fromarray(glow, "RGBA").save(HERE / "riot_shield_glow.png")
    # 握把在橫帶上：找寬度方向中段的橫帶不好量，直接用高度中間（原圖橫帶在 0.50～0.55 之間）。
    meta = {"size": [w, h], "pivot": [round(w * 0.25), round(h * 0.52)], "factor": 1,
            "use": {"name": "riot_shield", "bone": "hand_back", "z": 12, "offset": [3, 0], "carried_shield": True},
            "source": str(SRC.relative_to(HERE.parents[3])).replace("\\", "/"), "tape_pixels": int(tape.sum())}
    (HERE / "riot_shield.json").write_text(json.dumps(meta, ensure_ascii=False) + "\n", encoding="utf-8")
    print(meta)


if __name__ == "__main__":
    main()
