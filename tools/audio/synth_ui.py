"""程式合成的介面音效（BG-110）：一個腳本產生整套，產生到 assets_src/raw/audio/synth_ui/，再由 pipeline.json 加工。

用法：python tools/audio/synth_ui.py [--out 資料夾] [--only 名稱前綴 ...] [--list] [--register]

整套是同一個家族：同一個主音（A5 = 880 Hz，音程用純律的 1、9/8、5/4、3/2、2）、同一種音色（正弦本體＋一點二次泛音＋
1 毫秒的數位點擊＋很輕的降取樣顆粒），起音都在 2 毫秒內。頻率越高、越常響的聲音越短越輕：游標 25 毫秒、確認 90 毫秒、
通知最長 0.3 秒（不比介面規範最長的動態 0.30 秒長，進場聲不拖在畫面後面）。確認往上、返回往下；不能用是兩下低沉的悶響（不刺耳）；通知依重要性分三級（一聲、兩聲、三聲加數位閃爍）。

確定性：隨機數來自以名稱與變體編號固定的種子，同樣的參數重跑得到位元組相同的 WAV（44.1 kHz、16 位元、單聲道）。
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_hits as base  # noqa: E402  共用零件（包絡、濾波、點擊、降取樣、寫檔、素材目錄登記）

ROOT = base.ROOT
OUT = ROOT / "assets_src" / "raw" / "audio" / "synth_ui"
SR = base.SR
ROOT_HZ = 880.0
# 純律音程：家族裡所有音高都從這幾個比例來，整套聽起來是同一個調。
UNISON, SECOND, THIRD, FIFTH, OCTAVE = 1.0, 9 / 8, 5 / 4, 3 / 2, 2.0


def tone(seconds: float, hz: float, tau: float, attack: float = 0.001, glide_to: float | None = None, bright: float = 0.25) -> np.ndarray:
    """家族的基本音色：正弦本體加 bright 比例的二次泛音，可滑音。"""
    t = base.t_axis(seconds)
    if glide_to is None:
        freq = np.full_like(t, hz)
    else:
        freq = glide_to + (hz - glide_to) * np.exp(-t / max(seconds * 0.35, 1e-3))
    phase = 2 * np.pi * np.cumsum(freq) / SR
    body = np.sin(phase) + bright * np.sin(2 * phase + 0.3)
    return body * base.env(seconds, tau, attack)


def tick(r, seconds: float = 0.003, low: float = 3000.0) -> np.ndarray:
    return base.click(r, seconds, low)


def grain(r, seconds: float, low: float, high: float, tau: float) -> np.ndarray:
    """很輕的數位顆粒：帶通噪音降取樣，給整套一點賽博的質地。"""
    return base.bitcrush(base.band_noise(r, seconds, low, high, tau), 4, 10)


def notes(r, pitches, gap: float, each: float, tau: float, bright: float = 0.25, gain_step: float = 0.0) -> np.ndarray:
    """依序幾個音（每個前面一個小點擊），間隔 gap 秒。"""
    total = gap * (len(pitches) - 1) + each
    parts = []
    for i, ratio in enumerate(pitches):
        parts.append((tone(each, ROOT_HZ * ratio * base.jitter(r, 1.0, 0.002), tau, bright=bright), i * gap, 1.0 + gain_step * i))
        parts.append((tick(r, 0.002, 4000), i * gap, 0.25))
    return base.place(total, *parts)


def finish(x: np.ndarray, fade_ms: float = 4.0) -> np.ndarray:
    """收尾（同 synth_hits）。極短的點補靜音到 30 毫秒：加工工具不收短於 20 毫秒的檔，聽得到的部分仍然很短。"""
    return base.finish(x, drive=0.2, fade_ms=fade_ms)


# ---------------------------------------------------------------------------
# 配方
# ---------------------------------------------------------------------------

def focus(r, n):
    """游標移到另一個選項：25 毫秒的高音短點，最常響、最輕；三個變體只差一點點音高，連續移動不單調也不搶戲。"""
    ratio = [OCTAVE, OCTAVE * 1.015, OCTAVE * 0.985][n]
    return finish(base.place(0.03, (tone(0.03, ROOT_HZ * ratio, 0.006, 0.0006, bright=0.1), 0.0, 1.0), (tick(r, 0.0015, 5000), 0.0, 0.2)), 3)


def confirm(r, n):
    """確認：主音往上到五度的兩個音（90 毫秒），乾淨、肯定。"""
    return finish(notes(r, [UNISON, FIFTH], 0.04, 0.06, 0.02), 8)


def back(r, n):
    """返回／取消：從五度往下到主音（80 毫秒），和確認同音色、方向相反，比確認小一點、暗一點。"""
    return finish(notes(r, [FIFTH * 0.5, UNISON * 0.5], 0.035, 0.05, 0.016, bright=0.1), 8)


def deny(r, n):
    """不能用：低八度的兩下悶響（不刺耳的「嗯嗯」），沒有高頻；讓人知道「這個不行」但不像警報。"""
    def thud(hz):
        return base.lowpass(tone(0.07, hz, 0.025, 0.002, bright=0.5), 900)
    return finish(base.place(0.16, (thud(ROOT_HZ * 0.25 * THIRD), 0.0, 1.0), (thud(ROOT_HZ * 0.25), 0.075, 0.9)), 10)


def panel_open(r, n):
    """開面板：向上的濾波掃頻（數位的「刷」）加一聲主音，180 毫秒（不超過面板的動態 0.18 秒）。"""
    sweep = base.sweep(0.12, 400, 2600, 0.06, attack=0.008, glide=0.045) * 0.5
    air = grain(r, 0.12, 2000, 9000, 0.04)
    return finish(base.place(0.18, (sweep, 0.0, 0.6), (air, 0.0, 0.35), (tone(0.08, ROOT_HZ * FIFTH, 0.025), 0.08, 0.6)), 25)


def panel_close(r, n):
    """關面板：向下的掃頻，比開的短（140 毫秒）、尾端收進主音的低八度。"""
    sweep = base.sweep(0.13, 2200, 380, 0.06, attack=0.004, glide=0.05) * 0.5
    air = grain(r, 0.1, 1500, 7000, 0.04)
    return finish(base.place(0.15, (sweep, 0.0, 0.6), (air, 0.0, 0.3), (tone(0.06, ROOT_HZ * 0.5, 0.02), 0.06, 0.45)), 20)


def tab(r, n):
    """切換分頁：短促的雙點擊加一個三度的短音（60 毫秒），像換了一頁資料。"""
    return finish(base.place(0.07, (base.lowpass(tick(r, 0.002, 1500), 5000), 0.0, 1.6), (base.lowpass(tick(r, 0.002, 1500), 5000), 0.018, 1.0),
                             (tone(0.05, ROOT_HZ * THIRD * (1.0 + 0.02 * n), 0.014), 0.012, 0.8)), 6)


def toggle_on(r, n):
    """開關打開：兩個上行的短點（主音 → 八度）。"""
    return finish(notes(r, [UNISON, OCTAVE], 0.025, 0.035, 0.01, bright=0.15), 5)


def toggle_off(r, n):
    """開關關掉：兩個下行的短點（八度 → 主音）。"""
    return finish(notes(r, [OCTAVE, UNISON], 0.025, 0.035, 0.01, bright=0.15), 5)


def slider(r, n):
    """滑桿每一格：15 毫秒的細點；四個變體依序略高，拖動時聽得出往上或往下。"""
    ratio = [UNISON, SECOND, THIRD, FIFTH][n] * 2.0
    return finish(base.place(0.03, (tone(0.018, ROOT_HZ * ratio, 0.004, 0.0005, bright=0.0), 0.0, 1.0)), 2)


def value_tick(r, n):
    """數值跳動（金錢、彈藥、經驗數字滾動）：12 毫秒的極短點，連續觸發由發聲上限擋住；三個變體輪流。"""
    return finish(base.place(0.03, (tick(r, 0.0012, 6000), 0.0, 0.6), (tone(0.012, ROOT_HZ * OCTAVE * [1.0, 1.06, 0.97][n], 0.003, 0.0004, bright=0.0), 0.0, 0.8)), 2)


def notify_low(r, n):
    """一般提示（低重要性）：一聲柔和的五度鐘音，0.3 秒。"""
    return finish(base.place(0.3, (tone(0.3, ROOT_HZ * FIFTH, 0.07, 0.003, bright=0.12), 0.0, 1.0), (tick(r, 0.002, 4000), 0.0, 0.15)), 50)


def notify(r, n):
    """通知（一般）：主音、五度兩聲，0.3 秒；比低重要性的多一聲。"""
    return finish(base.place(0.3, (notes(r, [UNISON, FIFTH], 0.08, 0.22, 0.06, bright=0.15), 0.0, 1.0)), 50)


def notify_high(r, n):
    """重要通知：主音、三度、五度三聲上行，最後一聲疊一點數位閃爍，0.3 秒；整套裡最醒目，但不比戰鬥聲大。"""
    x = notes(r, [UNISON, THIRD, FIFTH], 0.055, 0.19, 0.06, bright=0.2, gain_step=0.1)
    return finish(base.place(0.3, (x, 0.0, 1.0), (grain(r, 0.14, 3000, 10000, 0.045), 0.11, 0.25)), 50)


def quest_update(r, n):
    """任務更新：資料串流的快速琶音（主音、二度、三度、五度、八度）加收尾長音，0.3 秒。"""
    run = notes(r, [UNISON, SECOND, THIRD, FIFTH], 0.025, 0.04, 0.012, bright=0.1)
    return finish(base.place(0.3, (run, 0.0, 0.7), (tone(0.2, ROOT_HZ * OCTAVE, 0.06, 0.004, bright=0.12), 0.1, 0.9),
                             (grain(r, 0.1, 2500, 9000, 0.035), 0.0, 0.2)), 50)


def pickup(r, n):
    """拾取物品：上行的三度加八度短亮音（0.15 秒），比確認亮、比通知短。"""
    return finish(notes(r, [THIRD, OCTAVE * SECOND], 0.045, 0.1, 0.03, bright=0.2), 15)


def weapon_switch(r, n):
    """換武器（介面）：數位的「喀」加很短的伺服滑音，0.12 秒；兩個變體。"""
    servo = tone(0.1, 300 * (1.0 + 0.08 * n), 0.035, 0.002, glide_to=520, bright=0.6)
    return finish(base.place(0.12, (base.lowpass(tick(r, 0.003, 900), 4000), 0.0, 0.9), (base.lowpass(servo, 2500), 0.01, 0.7),
                             (base.lowpass(tick(r, 0.002, 1200), 4000), 0.07, 0.4)), 10)


def save(r, n):
    """存檔：一串很快的資料寫入點（8 下、越來越輕），最後一聲主音確認，0.3 秒。"""
    parts = [(tick(r, 0.0015, 5000), i * 0.018, 0.5 * (1.0 - i / 10)) for i in range(8)]
    parts.append((tone(0.16, ROOT_HZ * FIFTH, 0.05, 0.003, bright=0.12), 0.14, 0.9))
    return finish(base.place(0.3, *parts), 50)


def type_char(r, n):
    """文字逐字出現（不是角色說話，是系統文字、終端機）：8 毫秒的細點，四個變體輪流。"""
    return finish(base.place(0.03, (base.lowpass(tick(r, 0.0012, 1800 + 200 * n), 6000), 0.0, 0.7),
                             (tone(0.01, ROOT_HZ * OCTAVE * [1.0, 1.04, 0.96, 1.08][n], 0.0025, 0.0003, bright=0.0), 0.0, 0.6)), 1)


RECIPES = {
    "focus": (3, focus),
    "confirm": (1, confirm),
    "back": (1, back),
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
    "pickup": (2, pickup),
    "weapon_switch": (2, weapon_switch),
    "save": (1, save),
    "type_char": (4, type_char),
}


def render(name: str, n: int) -> np.ndarray:
    return RECIPES[name][1](base.rng_for("ui:" + name, n), n)


def file_name(name: str, n: int) -> str:
    return f"ui_{name}_{n + 1:02d}.wav"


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
            if ("synth_ui", file) in known:  # 已登記：編號不變，配方改了就更新時長與說明
                entry = assets[known[("synth_ui", file)]]
                if entry["dur"] != dur or entry.get("desc") != desc:
                    entry.update(dur=dur, desc=desc)
                    changed += 1
                continue
            number = max(int(i.split("-")[1]) for i in assets if i.startswith("UIS-")) + 1
            assets[f"UIS-{number:04d}"] = {"pack": "synth_ui", "file": file, "dur": dur, "desc": desc}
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
