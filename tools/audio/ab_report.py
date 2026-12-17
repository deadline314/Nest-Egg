"""新舊音效對照圖（BG-109）：每一組畫舊與新的波形、頻譜，並列出長度、響度、峰值、頻譜重心。

用法：python tools/audio/ab_report.py <對照設定.json> --out <圖.png> [--title 標題]

對照設定是一個清單，每一項 {"label": 名稱, "old": [層...], "new": [層...]}；層是 [音效 id 或聲音事件名稱, 分貝]（事件會展開成它的每一層，含層的音量）（可加第三個值：匯流排的低通 Hz）（遊戲裡那一層的音量增減，
例如聲音事件的 volume_db 加上呼叫端的音量），舊的層從 tools/sound_lab/compare/<folder>/ 讀（index.json 記檔案與當時音效庫的音量），
新的層從 data/audio/sound_bank.json 讀。每一層取第一個變體，依各自的音量疊成遊戲裡實際響的那一聲再量。
響度列兩種：「有聲部分的 RMS」（加工工具用的尺）與「最大瞬時響度」（EBU R128 的 M，400 毫秒窗、K 加權，比較接近人耳，
低頻多的聲音 RMS 一樣時聽起來比較小，所以新舊對齊看這一個）；頻譜重心是整段的能量加權平均頻率。這些只說明數字，聽感要人聽。
"""
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
BANK = ROOT / "data" / "audio" / "sound_bank.json"
COMPARE = ROOT / "tools" / "sound_lab" / "compare"
OLD_COLOR, NEW_COLOR = (150, 150, 160), (64, 200, 230)
W, ROW_H, LEFT = 1240, 150, 290


def font(size: int) -> ImageFont.ImageFont:
    for name in ("C:/Windows/Fonts/msjh.ttc", "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"):
        if Path(name).exists():
            return ImageFont.truetype(name, size)
    return ImageFont.load_default()


def mix(layers: list, lookup) -> np.ndarray:
    parts = []
    for layer in layers:
        sound_id, gain_db = layer[0], layer[1]
        path, bank_db = lookup(sound_id)
        x = lib.decode(path) * lib.from_db(bank_db + float(gain_db))
        if len(layer) > 2 and float(layer[2]) > 0:  # 第三個值：走的匯流排有低通（Hz），量測時一起套
            x = lib.filter_band(x, lowpass=float(layer[2]))
        parts.append(x)
    if not parts:
        return np.zeros(1, dtype=np.float32)
    out = np.zeros(max(len(p) for p in parts), dtype=np.float32)
    for p in parts:
        out[: len(p)] += p
    return out


def momentary_max(x: np.ndarray) -> float:
    """最大瞬時響度（LUFS，EBU R128 的 M）：前後補 0.5 秒靜音讓 400 毫秒的窗量得到短促的聲音。"""
    pad = np.zeros(int(0.5 * lib.SR), dtype=np.float32)
    data = np.concatenate([pad, x.astype(np.float32), pad])
    cmd = ["ffmpeg", "-nostats", "-v", "info", "-f", "f32le", "-ar", str(lib.SR), "-ac", "1", "-i", "-", "-filter_complex", "ebur128", "-f", "null", "-"]
    err = subprocess.run(cmd, input=data.tobytes(), capture_output=True).stderr.decode("utf-8", "replace")
    values = [float(v) for v in re.findall(r"M:\s*(-?\d+(?:\.\d+)?)", err)]
    return max(values) if values else -70.0


def stats(x: np.ndarray) -> dict:
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x)))) if len(x) > 8 else np.zeros(2)
    freqs = np.fft.rfftfreq(max(len(x), 2), 1.0 / lib.SR)[: len(spec)]
    loud = np.max(np.abs(x)) > 1e-6
    return {"dur": len(x) / lib.SR if loud else 0.0, "rms": lib.active_rms_db(x) if loud else -120.0,
            "peak": lib.db(float(np.max(np.abs(x)))) if loud else -120.0, "lufs_m": momentary_max(x) if loud else -70.0,
            "centroid": float((spec * freqs).sum() / (spec.sum() + 1e-12)) if loud else 0.0, "spec": spec, "freqs": freqs}


def draw_wave(d: ImageDraw.ImageDraw, x: np.ndarray, box: tuple, color: tuple, seconds: float) -> None:
    x0, y0, x1, y1 = box
    mid, half = (y0 + y1) / 2, (y1 - y0) / 2
    width = x1 - x0
    n = int(seconds * lib.SR)
    for px in range(width):
        a, b = int(px / width * n), int((px + 1) / width * n)
        if a >= len(x):
            break
        seg = x[a:min(b, len(x))]
        if len(seg):
            d.line([(x0 + px, mid - float(seg.max()) * half), (x0 + px, mid - float(seg.min()) * half)], fill=color)


def draw_spectrum(d: ImageDraw.ImageDraw, s: dict, box: tuple, color: tuple) -> None:
    x0, y0, x1, y1 = box
    if s["dur"] == 0.0:
        return
    edges = np.geomspace(40, 16000, 80)
    level = []
    for lo, hi in zip(edges[:-1], edges[1:]):
        band = s["spec"][(s["freqs"] >= lo) & (s["freqs"] < hi)]
        level.append(lib.db(float(np.sqrt((band ** 2).mean()))) if len(band) else -120.0)
    level = np.array(level) - max(level)
    pts = [(x0 + i / (len(level) - 1) * (x1 - x0), y0 + min(1.0, -v / 60.0) * (y1 - y0)) for i, v in enumerate(level)]
    d.line(pts, fill=color, width=2)
    cx = x0 + np.log(max(s["centroid"], 40) / 40) / np.log(16000 / 40) * (x1 - x0)
    d.line([(cx, y0), (cx, y1)], fill=color, width=1)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("config", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--title", default="新舊對照")
    parser.add_argument("--json", type=Path, help="另存每組的數字（新舊對齊與票上的表用）")
    args = parser.parse_args()
    cfg = json.loads(args.config.read_text(encoding="utf-8"))
    # folder 為 null：舊的也從音效庫讀（只改音量、不換檔的調整，舊的層用當時的音量增減表示）。
    folder = COMPARE / cfg["folder"] if cfg.get("folder", "hit_old") else None
    index = json.loads((folder / "index.json").read_text(encoding="utf-8")) if folder else {}
    bank = json.loads(BANK.read_text(encoding="utf-8"))["sounds"]

    def old_lookup(sid):
        if folder is None:
            return new_lookup(sid)
        entry = index[sid]
        return folder / entry["files"][0], float(entry.get("volume_db", 0.0))

    def new_lookup(sid):
        entry = bank[sid]
        return ROOT / entry["files"][0].replace("res://", ""), float(entry.get("volume_db", 0.0))

    # 新的層寫聲音事件名稱時，展開成事件的每一層（層的 volume_db、volume_range 中間值都算進去），層上的分貝當作呼叫端的音量；
    # 量的是遊戲裡實際播出來的大小，不是音檔本身（見 game_level.py）。
    from game_level import GameLevel
    level = GameLevel()

    def expand(layers: list) -> list:
        out = []
        for layer in layers:
            if layer[0] in level.events:
                for sid, gain, _delay, _pitch in level.layers(layer[0], float(layer[1])):
                    out.append([sid, gain - float(bank[sid].get("volume_db", 0.0))] + list(layer[2:]))
            else:
                out.append(layer)
        return out

    rows = [{**row, "new": expand(row.get("new", [])), "old": expand(row.get("old", [])) if folder is None else row.get("old", [])} for row in cfg["rows"]]
    img = Image.new("RGB", (W, 70 + ROW_H * len(rows)), (18, 20, 26))
    d = ImageDraw.Draw(img)
    f_big, f, f_small = font(22), font(15), font(12)
    d.text((16, 12), args.title, font=f_big, fill=(235, 235, 240))
    d.text((16, 44), "灰＝舊　青＝新｜波形 0～0.8 秒｜頻譜 40 Hz～16 kHz（相對最大值，豎線是頻譜重心）｜響度含音效庫與事件的音量；瞬時＝EBU R128 最大瞬時響度", font=f_small, fill=(170, 170, 180))
    wave_box_w, spec_w = 360, 300
    numbers = []
    for i, row in enumerate(rows):
        top = 70 + i * ROW_H
        d.line([(0, top), (W, top)], fill=(45, 48, 58))
        old, new = stats(mix(row.get("old", []), old_lookup)), stats(mix(row.get("new", []), new_lookup))
        d.text((16, top + 10), row["label"], font=f, fill=(235, 235, 240))
        numbers.append({"label": row["label"], **{k: {m: round(float(s[m]), 2) for m in ("dur", "lufs_m", "rms", "peak", "centroid")} for k, s in (("old", old), ("new", new))}})
        for k, (name, s, color) in enumerate((("舊", old, OLD_COLOR), ("新", new, NEW_COLOR))):
            text = "（舊版沒有）" if s["dur"] == 0.0 else f'{s["dur"]:.2f} 秒  瞬時 {s["lufs_m"]:.1f} LUFS  RMS {s["rms"]:.1f}  峰 {s["peak"]:.1f}  重心 {s["centroid"] / 1000:.1f} kHz'
            d.text((16, top + 40 + k * 22), f"{name}：{text}", font=f_small, fill=color)
        wy0, wy1 = top + 10, top + ROW_H - 10
        half = (wy1 - wy0 - 6) // 2
        draw_wave(d, mix(row.get("old", []), old_lookup), (LEFT + 160, wy0, LEFT + 160 + wave_box_w, wy0 + half), OLD_COLOR, 0.8)
        draw_wave(d, mix(row.get("new", []), new_lookup), (LEFT + 160, wy0 + half + 6, LEFT + 160 + wave_box_w, wy1), NEW_COLOR, 0.8)
        sx = LEFT + 160 + wave_box_w + 30
        d.rectangle([sx, wy0, sx + spec_w, wy1], outline=(45, 48, 58))
        draw_spectrum(d, old, (sx, wy0, sx + spec_w, wy1), OLD_COLOR)
        draw_spectrum(d, new, (sx, wy0, sx + spec_w, wy1), NEW_COLOR)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    img.convert("P", palette=Image.ADAPTIVE, colors=64).save(args.out, optimize=True)
    print(f"寫入 {args.out}（{args.out.stat().st_size // 1024} KB）")
    if args.json:
        args.json.write_bytes((json.dumps(numbers, ensure_ascii=False, indent=1) + "\n").encode())
    return 0


if __name__ == "__main__":
    sys.exit(main())
