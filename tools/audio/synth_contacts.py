"""程式合成的實體觸點介面音效（NE-576）：產生到 assets_src/raw/audio/synth_contacts/，再由 pipeline.json 加工。
上一套純音的在 synth_ui.py，留著當備選。

用法：python tools/audio/synth_contacts.py [--out 資料夾] [--only 名稱前綴 ...] [--list] [--register]

整套是同一台舊終端機：每個操作先有一下實體觸點，材質都是同一塊塑膠鍵帽加薄鐵片，短、沒有明顯的音高；
只有需要玩家停下來看的（確認、通知、任務）才在後面加一點機器的低音（110 Hz 的倍數，從小喇叭出來）。起音都在 3 毫秒內。
越常響的越短越輕：游標、滑桿、數值、逐字在 30 毫秒內；進場類不比介面規範的動態長（0.18、0.30 秒）。
按下比放開重，打開由輕到重、關上由重到輕；不能用是卡住的兩下悶響；通知依重要性是一聲、兩聲、三聲。

確定性：隨機數來自以名稱與變體編號固定的種子，同樣的參數重跑得到位元組相同的 WAV（44.1 kHz、16 位元、單聲道）。
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_hits as base  # noqa: E402  共用零件（包絡、濾波、點擊、降取樣、寫檔、素材目錄登記）

ROOT = base.ROOT
PACK = "synth_contacts"
OUT = ROOT / "assets_src" / "raw" / "audio" / PACK
SR = base.SR
HUM_HZ = 110.0


def contact(r, weight: float = 1.0, sharp: float = 1.0, ring: float = 1.0) -> np.ndarray:
    """實體觸點：硬的接觸加鍵帽與薄鐵片很短的共振；weight 越大越低沉，sharp 是接觸的亮度，ring 是餘響長度。"""
    freqs = [base.jitter(r, hz / weight, 0.05) for hz in (520, 910, 1480, 2350, 3600)]
    body = base.modes(r, 0.05, freqs, [d * ring for d in (0.007, 0.006, 0.0045, 0.003, 0.002)], [0.8, 1.0, 0.7, 0.4, 0.2 * sharp], detune=0.02)
    snap = base.lowpass(base.click(r, 0.003, 900 / weight), 5500)
    return base.place(0.05, (snap, 0.0, 0.8 * sharp), (body, 0.0, 0.4))


def machine(seconds: float, ratio: float, tau: float, grit: float = 0.5) -> np.ndarray:
    """機器的低音：小喇叭放出來的 110 Hz 倍數，帶一點方波的粗糙。"""
    t = base.t_axis(seconds)
    phase = 2 * np.pi * HUM_HZ * ratio * t
    x = np.sin(phase) + 0.5 * np.sin(2 * phase) + grit * 0.35 * np.sign(np.sin(phase))
    return base.lowpass(base.highpass(x, 170, 1), 1500) * base.env(seconds, tau, 0.003)


def slide(r, seconds: float, low: float, high: float, rising: bool) -> np.ndarray:
    """薄金屬滑動：滾珠一格一格過去的摩擦聲，由輕到重或反過來。"""
    t = base.t_axis(seconds)
    shape = (t / seconds) if rising else (1.0 - t / seconds)
    rollers = 0.6 + 0.4 * np.abs(np.sin(np.pi * 85 * t)) ** 2
    return base.band_noise(r, seconds, low, high, 9.0, 0.002) * (0.25 + 0.75 * shape) * rollers


def finish(x: np.ndarray, fade_ms: float = 4.0) -> np.ndarray:
    """收尾（同 synth_hits）。極短的點補靜音到 30 毫秒：加工工具不收短於 20 毫秒的檔，聽得到的部分仍然很短。"""
    return base.finish(x, drive=0.2, fade_ms=fade_ms)


# ---------------------------------------------------------------------------
# 配方
# ---------------------------------------------------------------------------

def focus(r, n):
    """游標移到另一個選項：很輕的一下觸點，30 毫秒內；四個變體，連續移動不會一直是同一個聲音。"""
    return finish(base.place(0.03, (contact(r, [0.9, 0.97, 0.85, 1.03][n], 0.6, 0.6), 0.0, 1.0)), 6)


def confirm(r, n):
    """確認：觸點按到底，後面一點機器的低音；兩個變體。"""
    return finish(base.place(0.1, (contact(r, 1.25, 1.0, 1.2), 0.0, 1.0), (machine(0.09, 3.0, 0.024), 0.006, 0.3)), 10)


def back(r, n):
    """返回／取消：同一個觸點放開，比確認輕，沒有低音；兩個變體。"""
    return finish(base.place(0.08, (contact(r, 1.0, 0.7, 0.8), 0.0, 0.7), (contact(r, 1.45, 0.5), 0.022, 0.55)), 10)


def deny(r, n):
    """不能用：按鍵卡住的兩下悶響，沒有高頻。"""
    def stuck(gain):
        return base.lowpass(contact(r, 2.2, 0.8, 1.6), 1100) * gain + 0.5 * gain * base.sweep(0.05, 170, 105, 0.016)
    return finish(base.place(0.16, (stuck(1.0), 0.0, 1.0), (stuck(0.85), 0.08, 1.0)), 10)


def panel_open(r, n):
    """開面板：卡榫鬆開，薄金屬滑出來，到底輕輕一扣；180 毫秒，和面板的動態一樣長。"""
    return finish(base.place(0.18, (contact(r, 1.0, 0.8), 0.0, 0.7), (slide(r, 0.12, 700, 3800, True), 0.006, 0.4), (contact(r, 1.3), 0.125, 0.8), (machine(0.05, 2.0, 0.018), 0.128, 0.2)), 18)


def panel_close(r, n):
    """關面板：薄金屬收回去，扣上；比打開短，結尾低一點。"""
    return finish(base.place(0.15, (contact(r, 0.95, 0.6), 0.0, 0.5), (slide(r, 0.085, 600, 3000, False), 0.003, 0.4), (contact(r, 1.6, 0.8, 1.2), 0.088, 0.9)), 15)


def tab(r, n):
    """切換分頁：棘輪翻一格的兩下；三個變體。"""
    return finish(base.place(0.07, (contact(r, 0.95, 0.8, 0.7), 0.0, 0.6), (contact(r, 1.2, 0.9), [0.017, 0.019, 0.015][n], 1.0)), 8)


def toggle_on(r, n):
    """開關打開：小撥桿扳上，先輕後重。"""
    return finish(base.place(0.07, (contact(r, 0.85, 0.7, 0.7), 0.0, 0.55), (contact(r, 1.15, 1.0), 0.02, 1.0)), 8)


def toggle_off(r, n):
    """開關關掉：小撥桿扳下，先重後輕，低一點。"""
    return finish(base.place(0.07, (contact(r, 1.4, 0.9), 0.0, 1.0), (contact(r, 1.1, 0.5, 0.7), 0.022, 0.4)), 8)


def slider(r, n):
    """滑桿每一格：旋鈕的細格；四個變體依序亮一點，拖動時聽得出往上或往下。"""
    return finish(base.place(0.03, (contact(r, [0.86, 0.79, 0.73, 0.67][n], 0.4, 0.45), 0.0, 1.0)), 6)


def value_tick(r, n):
    """數值跳動：計數輪轉一格，比滑桿更輕更短；三個變體。"""
    return finish(base.place(0.03, (contact(r, [0.68, 0.72, 0.64][n], 0.5, 0.35), 0.0, 1.0)), 8)


def notify_low(r, n):
    """一般提示：機器的一聲低音，前面一下很輕的觸點。"""
    return finish(base.place(0.26, (contact(r, 1.1, 0.5), 0.0, 0.3), (machine(0.25, 3.0, 0.06, 0.2), 0.0, 1.0)), 50)


def notify(r, n):
    """通知：同一個低音兩聲。"""
    return finish(base.place(0.3, (contact(r, 1.1, 0.6), 0.0, 0.3), (machine(0.1, 3.0, 0.035, 0.4), 0.0, 1.0), (machine(0.18, 3.0, 0.05, 0.4), 0.11, 0.9)), 50)


def notify_high(r, n):
    """重要通知：更低、更粗的三聲，間隔短。"""
    beat = machine(0.075, 2.0, 0.04, 1.0)
    parts = [(beat, i * 0.082, 1.0) for i in range(3)] + [(contact(r, 1.4), i * 0.082, 0.45) for i in range(3)]
    return finish(base.place(0.3, *parts), 40)


def quest_update(r, n):
    """任務更新：紙帶印出一行，切一下，最後一聲低音。"""
    parts = []
    at = 0.0
    while at < 0.135:
        parts.append((base.lowpass(base.band_noise(r, 0.012, 900, 4200, 0.0025, 0.0003), 4200), at, r.uniform(0.55, 1.0)))
        at += base.jitter(r, 0.0098, 0.12)
    return finish(base.place(0.3, *parts, (contact(r, 1.3), 0.155, 1.0), (machine(0.14, 3.0, 0.04, 0.3), 0.158, 0.45)), 40)


def pickup(r, n):
    """拾取物品：東西落進腰包，布料一下、扣件一下；三個變體。"""
    cloth = base.lowpass(base.band_noise(r, 0.07, 300, 2600, 0.02, 0.0006), 2600)
    return finish(base.place(0.14, (cloth, 0.0, 0.7), (contact(r, 1.5, 0.7, 1.3), 0.0, 0.8), (contact(r, [1.0, 0.92, 1.08][n], 0.9), [0.06, 0.066, 0.055][n], 0.8)), 15)


def weapon_switch(r, n):
    """武器欄切換：槍機輕碰一下，金屬比其他介面聲重；三個變體。"""
    metal = base.modes(r, 0.06, [base.jitter(r, hz, 0.04) for hz in (640, 1130, 1870, 2900)], [0.016, 0.012, 0.008, 0.005], [1.0, 0.8, 0.5, 0.3])
    return finish(base.place(0.12, (contact(r, 1.2), 0.0, 0.8), (metal, 0.0, 0.25), (contact(r, 1.5, 0.9), [0.052, 0.047, 0.058][n], 1.0), (metal, [0.052, 0.047, 0.058][n], 0.3)), 14)


def save(r, n):
    """存檔：老磁碟的讀寫頭走幾格，最後扣一下。"""
    parts = [(base.lowpass(contact(r, 1.9, 0.6, 0.8), 2200), at, gain) for at, gain in ((0.0, 0.8), (0.026, 0.6), (0.052, 0.65), (0.1, 0.75), (0.126, 0.55))]
    return finish(base.place(0.27, *parts, (contact(r, 1.3), 0.19, 1.0), (machine(0.07, 2.0, 0.02), 0.192, 0.25)), 20)


def type_char(r, n):
    """系統文字逐字出現：終端機的鍵帽，極輕；四個變體。"""
    return finish(base.place(0.03, (contact(r, [1.0, 1.08, 0.93, 1.15][n], 0.35, 0.4), 0.0, 1.0)), 10)


RECIPES = {
    "focus": (4, focus),
    "confirm": (2, confirm),
    "back": (2, back),
    "deny": (1, deny),
    "panel_open": (1, panel_open),
    "panel_close": (1, panel_close),
    "tab": (3, tab),
    "toggle_on": (1, toggle_on),
    "toggle_off": (1, toggle_off),
    "slider": (4, slider),
    "value_tick": (3, value_tick),
    "notify_low": (1, notify_low),
    "notify": (1, notify),
    "notify_high": (1, notify_high),
    "quest_update": (1, quest_update),
    "pickup": (3, pickup),
    "weapon_switch": (3, weapon_switch),
    "save": (1, save),
    "type_char": (4, type_char),
}


def render(name: str, n: int) -> np.ndarray:
    return RECIPES[name][1](base.rng_for("contacts:" + name, n), n)


def file_name(name: str, n: int) -> str:
    return f"key_{name}_{n + 1:02d}.wav"


def build(out: Path, only: list[str] | None = None) -> list[Path]:
    out.mkdir(parents=True, exist_ok=True)
    written = []
    for name, (count, _) in RECIPES.items():
        if only and not any(name.startswith(p) for p in only):
            continue
        for n in range(count):
            path = out / file_name(name, n)
            base.write_wav(path, render(name, n))
            written.append(path)
    return written


def register() -> int:
    """登記進素材目錄（UIS 類，編號只增不改）。"""
    import json
    from clip_tool import dump_catalog
    doc = json.loads(base.CATALOG.read_text(encoding="utf-8"))
    assets = doc["assets"]
    known = {(a["pack"], a["file"]): aid for aid, a in assets.items()}
    added = changed = 0
    for name, (count, fn) in RECIPES.items():
        for n in range(count):
            file = file_name(name, n)
            dur = round(len(render(name, n)) / SR, 3)
            desc = "程式合成：" + fn.__doc__.strip().splitlines()[0]
            if (PACK, file) in known:  # 已登記：編號不變，配方改了就更新時長與說明
                entry = assets[known[(PACK, file)]]
                if entry["dur"] != dur or entry.get("desc") != desc:
                    entry.update(dur=dur, desc=desc)
                    changed += 1
                continue
            number = max(int(i.split("-")[1]) for i in assets if i.startswith("UIS-")) + 1
            assets[f"UIS-{number:04d}"] = {"pack": PACK, "file": file, "dur": dur, "desc": desc}
            added += 1
    if added or changed:
        base.CATALOG.write_bytes(dump_catalog(doc).encode("utf-8"))
    return added


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--only", nargs="*")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--register", action="store_true", help="也把新檔登記進素材目錄 assets_src/audio/catalog.json")
    args = parser.parse_args()
    if args.list:
        for name, (count, fn) in RECIPES.items():
            print(f"{name:14s} x{count}  {fn.__doc__.strip().splitlines()[0]}")
        return 0
    written = build(args.out, args.only)
    print(f"寫入 {len(written)} 個檔到 {args.out}")
    if args.register:
        print(f"素材目錄新登記 {register()} 個")
    return 0


if __name__ == "__main__":
    sys.exit(main())
