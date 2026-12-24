"""程式合成的櫃台小聲音（NE-562 早上的櫃台）：銅鈴、蓋章、東西在絨布上滑；ST-71 加上拉開木抽屜，產生到 assets_src/raw/audio/synth_foley/，再由 pipeline.json 加工。

用法：python tools/audio/synth_foley.py [--out 資料夾] [--list] [--register]

確定性：隨機數來自以名稱與變體編號固定的種子，同樣的參數重跑得到位元組相同的 WAV（44.1 kHz、16 位元、單聲道）。
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_hits as base  # noqa: E402  共用零件（包絡、濾波、模態、寫檔、素材目錄）

OUT = base.ROOT / "assets_src" / "raw" / "audio" / "synth_foley"
PACK = "synth_foley"
SR = base.SR


def shop_bell(r, n):
    """櫃台上的小銅鈴：一下清脆的叮，黃銅的不和諧泛音拖一點尾巴，第二下很輕的回彈。"""
    f0 = 2250.0 * base.jitter(r, 1.0, 0.01)
    ratios = [0.52, 1.0, 1.19, 1.51, 2.01, 2.66, 3.17]
    decays = [0.55, 0.42, 0.3, 0.22, 0.14, 0.09, 0.06]
    amps = [0.35, 1.0, 0.45, 0.35, 0.22, 0.12, 0.08]
    ding = base.modes(r, 1.1, [f0 * k for k in ratios], decays, amps, detune=0.003)
    rebound = base.modes(r, 0.6, [f0 * k for k in ratios[1:4]], [0.18, 0.12, 0.08], [0.25, 0.1, 0.08])
    strike = base.click(r, 0.003, 3500.0)
    return base.finish(base.place(1.1, (ding, 0.0, 1.0), (strike, 0.0, 0.5), (rebound, 0.085, 1.0)), fade_ms=40.0)


def ink_stamp(r, n):
    """木柄印章蓋在桌上的紙：悶的一下（木頭敲桌面）、紙被壓的一聲、橡膠印面離開時很輕的黏。"""
    thud = base.lowpass(base.band_noise(r, 0.12, 70.0, 420.0, 0.028), 380.0)
    knock = base.modes(r, 0.12, [430.0 * base.jitter(r, 1.0, 0.03), 960.0, 1720.0], [0.035, 0.022, 0.012], [1.0, 0.5, 0.25])
    slap = base.band_noise(r, 0.05, 1500.0, 7000.0, 0.01)
    peel = base.band_noise(r, 0.05, 2500.0, 9000.0, 0.012, attack=0.01)
    return base.finish(base.place(0.32, (thud, 0.0, 1.6), (knock, 0.0, 0.55), (slap, 0.002, 0.35), (peel, 0.17, 0.08)), drive=0.3, fade_ms=20.0)


def felt_slide(r, n):
    """東西在絨布墊上滑一小段：柔的摩擦聲，起頭輕、中間最滿、收得快，沒有刮的高音。"""
    seconds = 0.38
    t = base.t_axis(seconds)
    rub = r.standard_normal(len(t))
    rub = base.lowpass(base.highpass(rub, 250.0, 2), 2600.0, 3)
    swell = np.sin(np.pi * np.clip(t / seconds, 0, 1)) ** 1.5
    grain = 1.0 + 0.25 * base.lowpass(r.standard_normal(len(t)), 30.0, 1) * 8.0
    tail = base.modes(r, 0.08, [180.0, 410.0], [0.03, 0.02], [0.4, 0.2])
    return base.finish(base.place(seconds + 0.05, (rub * swell * grain, 0.0, 1.0), (tail, seconds - 0.04, 0.3)), fade_ms=30.0)


def drawer_pull(r, n):
    """拉開櫃台的木抽屜：卡榫鬆開的一下、木頭對木頭的乾澀摩擦（一頓一頓）、裡面的小東西滾動，拉到底輕輕一碰。"""
    seconds = 0.42 + 0.08 * n
    t = base.t_axis(seconds)
    rub = base.lowpass(base.highpass(r.standard_normal(len(t)), 140.0, 2), 1900.0, 3)
    chatter = 0.55 + 0.45 * np.abs(np.sin(2 * np.pi * (34.0 + 6.0 * n) * t))   # 木頭卡一下滑一下
    swell = np.clip(t / 0.05, 0, 1) * np.clip((seconds - t) / 0.06, 0, 1)
    release = base.modes(r, 0.06, [260.0 * base.jitter(r, 1.0, 0.04), 610.0], [0.025, 0.012], [1.0, 0.4])
    rattles = [(base.modes(r, 0.05, [2300.0 * base.jitter(r, 1.0, 0.15), 3900.0 * base.jitter(r, 1.0, 0.1)], [0.012, 0.008], [1.0, 0.5]),
                float(r.uniform(0.1, seconds - 0.08)), float(r.uniform(0.05, 0.12))) for _ in range(3 + n)]
    stop = base.modes(r, 0.14, [150.0 * base.jitter(r, 1.0, 0.05), 380.0, 820.0], [0.06, 0.035, 0.015], [1.0, 0.45, 0.2])
    return base.finish(base.place(seconds + 0.16, (release, 0.0, 0.5), (rub * chatter * swell, 0.02, 0.8), *rattles,
                                  (stop, seconds, 0.9)), fade_ms=30.0)


# 《借傘謠》的旋律（SCRIPT_CH01 5.3）：(大調音階上的半音, 拍數)，None 是換氣。前五個音 Do Re Mi Sol Mi 是全遊戲的主題。
UMBRELLA_SONG = [(0, 1), (2, 1), (4, 1), (7, 1), (4, 3), (None, 1), (2, 1), (4, 0.5), (2, 0.5), (0, 1), (-3, 1), (0, 3), (None, 1),
                 (0, 1), (2, 1), (4, 1), (7, 1), (9, 2), (7, 1.5), (None, 0.5), (4, 1), (2, 1.5), (0, 0.5), (2, 1), (0, 3), (None, 1)]
SONG_BEAT = 0.8
SONG_DO = 392.0


def borrowed_umbrella(r, n):
    """老廣播喇叭放的《借傘謠》：一支口琴慢慢吹，從號角喇叭出來，悶、窄、帶一點沙沙聲與屋頂間的回音；首尾相接可以一直循環。"""
    total = int(round(sum(beats for _, beats in UMBRELLA_SONG) * SONG_BEAT * SR))
    dry = np.zeros(total)
    at = 0.0
    for semitones, beats in UMBRELLA_SONG:
        seconds = beats * SONG_BEAT
        if semitones is not None:
            t = base.t_axis(seconds + 0.12)
            held = np.clip((t - 0.35) / 0.4, 0, 1)
            vibrato = 0.0045 * held * np.sin(2 * np.pi * 5.2 * t)
            scoop = -0.012 * np.exp(-t / 0.05)   # 吹進去的那一下音還沒到
            phase = 2 * np.pi * np.cumsum(SONG_DO * 2 ** (semitones / 12) * (1 + vibrato + scoop)) / SR
            reeds = sum(np.sin(phase * k * d + k) * a for k, a in enumerate([1.0, 0.75, 0.5, 0.36, 0.22, 0.14, 0.08], 1) for d in (1.0, 1.0035))
            breath = base.lowpass(base.highpass(r.standard_normal(len(t)), 900.0), 3500.0) * 0.12
            shape = np.clip(t / 0.06, 0, 1) * np.clip((seconds + 0.12 - t) / 0.16, 0, 1) * (1 + 0.1 * held * np.sin(2 * np.pi * 5.2 * t))
            index = (int(at * SR) + np.arange(len(t))) % total
            np.add.at(dry, index, (reeds + breath) * shape)
        at += seconds
    dry /= np.abs(dry).max()

    def around(x, fn):   # 首尾相接的濾波：前面墊上結尾，濾完再切掉
        pad = SR
        return fn(np.concatenate([x[-pad:], x]))[pad:]
    horn = around(np.tanh(dry * 1.6), lambda x: base.lowpass(base.highpass(x, 420.0, 3), 2300.0, 3))
    wet = horn + sum(np.roll(horn, int(d * SR)) * g for d, g in ((0.031, 0.25), (0.13, 0.22), (0.21, 0.16), (0.34, 0.1), (0.47, 0.06)))
    wet = around(wet, lambda x: base.lowpass(x, 2600.0))
    hiss = around(r.standard_normal(total), lambda x: base.lowpass(base.highpass(x, 700.0), 3000.0)) * 0.012
    out = wet / np.abs(wet).max() + hiss
    return out / np.abs(out).max() * 0.8


RECIPES = {
    "shop_bell": (1, shop_bell),
    "ink_stamp": (1, ink_stamp),
    "felt_slide": (1, felt_slide),
    "drawer_pull": (2, drawer_pull),
    "borrowed_umbrella": (1, borrowed_umbrella),
}


def render(name: str, n: int) -> np.ndarray:
    return RECIPES[name][1](base.rng_for("foley:" + name, n), n)


def file_name(name: str, n: int) -> str:
    return f"{name}_{n + 1:02d}.wav"


def build(out: Path) -> list[Path]:
    out.mkdir(parents=True, exist_ok=True)
    written = []
    for name, (count, _) in RECIPES.items():
        for n in range(count):
            path = out / file_name(name, n)
            base.write_wav(path, render(name, n))
            written.append(path)
    return written


def register() -> int:
    """登記進素材目錄（ITM 類，編號只增不改）。"""
    import json
    from clip_tool import dump_catalog
    doc = json.loads(base.CATALOG.read_text(encoding="utf-8"))
    assets = doc["assets"]
    known = {(a["pack"], a["file"]) for a in assets.values()}
    added = 0
    for name, (count, fn) in RECIPES.items():
        for n in range(count):
            file = file_name(name, n)
            if (PACK, file) in known:
                continue
            number = max(int(i.split("-")[1]) for i in assets if i.startswith("ITM-")) + 1
            assets[f"ITM-{number:04d}"] = {"pack": PACK, "file": file, "dur": round(len(render(name, n)) / SR, 2),
                                           "desc": "程式合成：" + fn.__doc__.strip().splitlines()[0]}
            added += 1
    if added:
        base.CATALOG.write_bytes(dump_catalog(doc).encode("utf-8"))
    return added


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--register", action="store_true", help="也把新檔登記進素材目錄 assets_src/audio/catalog.json")
    args = parser.parse_args()
    if args.list:
        for name, (count, fn) in RECIPES.items():
            print(f"{name:12s} x{count}  {fn.__doc__.strip().splitlines()[0]}")
        return 0
    written = build(args.out)
    print(f"寫入 {len(written)} 個檔到 {args.out}")
    if args.register:
        print(f"素材目錄新登記 {register()} 個")
    return 0


if __name__ == "__main__":
    sys.exit(main())
