#!/usr/bin/env python3
"""角色說話的量測與頻譜圖（NE-540，design/23-dialogue-voice）。

讀 tools/voice_render.gd 寫出的 WAV 與 voices.json，每個角色量：
- 基頻：每 40 毫秒一格用自相關找週期，取有聲格的中位數（Hz）；
- 音域：有聲格基頻的第 5～95 百分位差（半音）；
- 速度：每秒幾個音節（能量包絡的起音數 ÷ 有聲時間）；
- 頻譜重心（Hz）。
再算每兩個角色的距離（基頻半音差＋頻譜重心差／100 Hz＋速度差＋氣聲差×20＋音域差×0.5），列出最接近的幾對；畫一張每個角色一列的頻譜圖。
耳機（通訊）的句子在量之前套 350～3200 Hz 帶通，和遊戲裡的濾波一樣。

  python tools/audio/voice_report.py <資料夾> --png <圖> [--json <結果>]
"""
from __future__ import annotations

import argparse
import json
import sys
import wave
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import signal

RATE = 22050


def load(path: Path) -> np.ndarray:
    with wave.open(str(path)) as w:
        data = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32767.0
        return data


def radio(x: np.ndarray) -> np.ndarray:
    sos = signal.butter(4, [350, 3200], btype="bandpass", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def pitch_track(x: np.ndarray) -> np.ndarray:
    frame, hop = int(0.04 * RATE), int(0.01 * RATE)
    lo, hi = int(RATE / 420), int(RATE / 65)
    rms_floor = np.sqrt(np.mean(x ** 2)) * 0.5
    out = []
    for start in range(0, len(x) - frame, hop):
        seg = x[start:start + frame]
        if np.sqrt(np.mean(seg ** 2)) < rms_floor:
            continue
        seg = seg - seg.mean()
        ac = np.correlate(seg, seg, mode="full")[frame - 1:]
        if ac[0] <= 0:
            continue
        ac = ac / ac[0]
        lag = lo + int(np.argmax(ac[lo:hi]))
        if ac[lag] > 0.45:
            out.append(RATE / lag)
    return np.array(out)


def syllable_rate(x: np.ndarray) -> float:
    """整句（第一個到最後一個起音）每秒幾個音節，含句中的停頓。"""
    env = np.convolve(np.abs(x), np.ones(int(0.012 * RATE)) / int(0.012 * RATE), mode="same")
    env = env[:: int(0.005 * RATE)]
    above = env > env.max() * 0.18
    starts = np.flatnonzero(above[1:] & ~above[:-1])
    if len(starts) < 2:
        return 0.0
    return (len(starts) - 1) / max((starts[-1] - starts[0]) * 0.005, 0.2)


def flatness(x: np.ndarray) -> float:
    """1～5 kHz 的頻譜平坦度（0 純音～1 噪音）：氣聲、沙啞的指標。"""
    spectrum = np.abs(np.fft.rfft(x)) + 1e-9
    freqs = np.fft.rfftfreq(len(x), 1 / RATE)
    band = spectrum[(freqs > 1000) & (freqs < 5000)]
    return float(np.exp(np.mean(np.log(band))) / np.mean(band))


def centroid(x: np.ndarray) -> float:
    spectrum = np.abs(np.fft.rfft(x))
    freqs = np.fft.rfftfreq(len(x), 1 / RATE)
    return float((spectrum * freqs).sum() / max(spectrum.sum(), 1e-9))


def font(size: int):
    for name in ("msjh.ttc", "msyh.ttc", "NotoSansCJK-Regular.ttc", "arial.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def spectrogram_image(x: np.ndarray, width: int, height: int) -> Image.Image:
    f, _t, s = signal.spectrogram(x, fs=RATE, nperseg=512, noverlap=448)
    s = s[f <= 5000]
    db = 10 * np.log10(s + 1e-10)
    db = np.clip((db - (db.max() - 60)) / 60, 0, 1)
    img = Image.fromarray((np.flipud(db) * 255).astype(np.uint8), "L").resize((width, height))
    return Image.merge("RGB", (img.point(lambda v: v * 0.55), img.point(lambda v: v * 0.95), img))


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("--png", required=True)
    parser.add_argument("--json")
    args = parser.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    folder = Path(args.folder)
    meta = json.loads((folder / "voices.json").read_text(encoding="utf-8"))
    per: dict[str, dict] = {}
    for item in meta:
        dry = load(folder / item["file"])
        x = radio(dry) if item["radio"] else dry
        entry = per.setdefault(item["speaker"], {"pitches": [], "rates": [], "centroids": [], "flatness": [], "audio": [], "meta": item})
        # 音高量濾波前的聲音（帶通會濾掉基頻、造成八度誤判）；音色量玩家聽到的。
        entry["pitches"].extend(pitch_track(dry).tolist())
        entry["flatness"].append(flatness(x))
        entry["rates"].append(syllable_rate(x))
        entry["centroids"].append(centroid(x))
        entry["audio"].append(x)
    results = {}
    for speaker, entry in per.items():
        p = np.array(entry["pitches"]) if entry["pitches"] else np.array([0.0])
        lo, hi = np.percentile(p, 5), np.percentile(p, 95)
        results[speaker] = {
            "f0_set": entry["meta"]["f0"], "f0_measured": round(float(np.median(p)), 1),
            "range_semitones": round(float(12 * np.log2(max(hi, 1) / max(lo, 1))), 1),
            "syllables_per_second": round(float(np.mean(entry["rates"])), 2),
            "centroid_hz": round(float(np.mean(entry["centroids"])), 0), "radio": entry["meta"]["radio"],
            "flatness": round(float(np.mean(entry["flatness"])), 3),
        }
    names = list(results)
    pairs = []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            ra, rb = results[a], results[b]
            d = abs(12 * np.log2(ra["f0_measured"] / rb["f0_measured"])) + abs(ra["centroid_hz"] - rb["centroid_hz"]) / 100 \
                + abs(ra["syllables_per_second"] - rb["syllables_per_second"]) + abs(ra["flatness"] - rb["flatness"]) * 20                 + abs(ra["range_semitones"] - rb["range_semitones"]) * 0.5
            pairs.append((round(float(d), 2), a, b))
    pairs.sort()
    print("角色\t設定基頻\t量到基頻\t音域(半音)\t音節/秒\t頻譜重心\t平坦度")
    for speaker, r in results.items():
        print(f"{speaker}\t{r['f0_set']:.0f}\t{r['f0_measured']:.0f}\t{r['range_semitones']}\t{r['syllables_per_second']}\t{r['centroid_hz']:.0f}\t{r['flatness']}{'（耳機）' if r['radio'] else ''}")
    print("最接近的五對：" + "；".join(f"{a}／{b} {d}" for d, a, b in pairs[:5]))
    # 頻譜圖：每個角色一列，第一句。
    row_h, label_w, spec_w = 64, 300, 520
    sheet = Image.new("RGB", (label_w + spec_w, row_h * len(per) + 24), (10, 14, 20))
    draw = ImageDraw.Draw(sheet)
    small = font(13)
    draw.text((8, 4), "角色說話：第一句的頻譜（0～5 kHz）與量測（基頻 Hz／音域 半音／音節每秒）", fill=(150, 200, 220), font=small)
    for k, (speaker, entry) in enumerate(per.items()):
        y = 24 + k * row_h
        r = results[speaker]
        sheet.paste(spectrogram_image(entry["audio"][0], spec_w, row_h - 6), (label_w, y + 3))
        draw.text((8, y + 6), f"{speaker}{'（耳機）' if r['radio'] else ''}", fill=(230, 240, 250), font=font(15))
        draw.text((8, y + 30), f"基頻 {r['f0_measured']:.0f}（設定 {r['f0_set']:.0f}）　音域 {r['range_semitones']}　{r['syllables_per_second']}/秒", fill=(170, 185, 200), font=small)
    sheet.save(args.png, optimize=True)
    if args.json:
        Path(args.json).write_text(json.dumps({"voices": results, "closest_pairs": pairs[:10]}, ensure_ascii=False, indent=1), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
