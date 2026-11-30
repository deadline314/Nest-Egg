"""程式合成的受擊音素材（BG-109）：產生到 assets_src/raw/audio/synth_hits/，再由 pipeline.json 疊上 CC0 素材加工。

用法：python tools/audio/synth_hits.py [--out 資料夾] [--only 名稱前綴 ...] [--list]

做法（業界常見的分層）：每個受擊聲拆成「瞬態」（1～15 毫秒的清脆起音，讓命中一聽就確定）、「本體」（材質：肉的低頻悶擊、
護甲板的短促模態、金屬的長共振、能量盾的劈啪）與「尾音」（只有重擊、擊殺才有）。這裡只做合成得好的部分：
瞬態、金屬與機械的模態共振、低頻撞擊、電弧劈啪、玩家義體受損的數位碎裂；肉身的濕潤質感交給錄音素材（疊層在 pipeline.json）。

確定性：所有隨機數來自以名稱與變體編號固定的種子，同樣的參數重跑得到位元組完全相同的 WAV（44.1 kHz、16 位元、單聲道）。
"""
import argparse
import hashlib
import sys
import wave
from pathlib import Path

import numpy as np
from scipy import signal

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets_src" / "raw" / "audio" / "synth_hits"
SR = 44100


# ---------------------------------------------------------------------------
# 基本零件
# ---------------------------------------------------------------------------

def rng_for(name: str, n: int) -> np.random.Generator:
    seed = int.from_bytes(hashlib.sha256(f"{name}#{n}".encode()).digest()[:8], "little")
    return np.random.default_rng(seed)


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def env(seconds: float, tau: float, attack: float = 0.0008) -> np.ndarray:
    """起音 attack 秒的線性上升，之後以時間常數 tau 秒指數衰減。"""
    t = t_axis(seconds)
    return np.minimum(1.0, t / max(attack, 1.0 / SR)) * np.exp(-t / tau)


def sweep(seconds: float, f0: float, f1: float, tau: float, attack: float = 0.0008, glide: float | None = None) -> np.ndarray:
    """指數滑音的正弦（低頻撞擊、雷射的下滑音）；glide 是滑音的時間常數（預設跟著 tau）。"""
    t = t_axis(seconds)
    g = glide if glide is not None else tau
    freq = f1 + (f0 - f1) * np.exp(-t / g)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    return np.sin(phase) * env(seconds, tau, attack)


def band_noise(r: np.random.Generator, seconds: float, low: float, high: float, tau: float, attack: float = 0.0005) -> np.ndarray:
    x = r.standard_normal(int(seconds * SR))
    sos = signal.butter(4, [low, min(high, SR * 0.45)], btype="bandpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x) * env(seconds, tau, attack)


def lowpass(x: np.ndarray, hz: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(signal.butter(order, hz, btype="lowpass", fs=SR, output="sos"), x)


def highpass(x: np.ndarray, hz: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(signal.butter(order, hz, btype="highpass", fs=SR, output="sos"), x)


def click(r: np.random.Generator, seconds: float = 0.004, low: float = 1500.0) -> np.ndarray:
    """1～3 毫秒的硬瞬態：高通過的短噪音。"""
    x = r.standard_normal(int(seconds * SR)) * env(seconds, seconds / 4.0, 0.0002)
    return highpass(x, low, 2)


def modes(r: np.random.Generator, seconds: float, freqs, decays, amps, detune: float = 0.004) -> np.ndarray:
    """模態共振（金屬、護甲板、鈴聲）：一組各自衰減的正弦，每個模態再配一個微微失諧的雙生，產生金屬的拍頻。"""
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for f, d, a in zip(freqs, decays, amps):
        phase = r.uniform(0, 2 * np.pi)
        twin = f * (1.0 + r.uniform(-detune, detune))
        out += a * (np.sin(2 * np.pi * f * t + phase) + 0.6 * np.sin(2 * np.pi * twin * t + phase * 0.7)) * np.exp(-t / d)
    return out * np.minimum(1.0, t / 0.0004)


def crackle(r: np.random.Generator, seconds: float, density: float, low: float, high: float, tau: float) -> np.ndarray:
    """電弧的劈啪：稀疏的隨機脈衝經帶通，整體指數衰減。"""
    n = int(seconds * SR)
    x = np.zeros(n)
    hits = r.random(n) < density / SR
    x[hits] = r.choice([-1.0, 1.0], hits.sum()) * r.uniform(0.4, 1.0, hits.sum())
    sos = signal.butter(2, [low, min(high, SR * 0.45)], btype="bandpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x) * env(seconds, tau, 0.0005) * 6.0


def bitcrush(x: np.ndarray, hold: int, levels: int) -> np.ndarray:
    """數位碎裂：取樣保持（降取樣）加量化；玩家義體受損的招牌質感。"""
    held = np.repeat(x[::hold], hold)[: len(x)]
    return np.round(held * levels) / levels


def place(length: float, *parts) -> np.ndarray:
    """把 (訊號, 起始秒數, 增益) 疊到同一條長度 length 秒的軌上。"""
    out = np.zeros(int(length * SR))
    for x, at, gain in parts:
        start = int(at * SR)
        end = min(len(out), start + len(x))
        out[start:end] += gain * x[: end - start]
    return out


def finish(x: np.ndarray, drive: float = 0.0, fade_ms: float = 6.0) -> np.ndarray:
    """收尾：可選的軟飽和（增加厚度）、去直流、尾端淡出、峰值對齊 -1 dBFS（響度另由 build_audio 對齊）。"""
    if drive > 0.0:
        x = np.tanh(x * (1.0 + drive)) / np.tanh(1.0 + drive)
    x = highpass(x, 25.0, 1)
    fade = min(len(x), int(fade_ms * SR / 1000.0))
    if fade > 0:
        x[-fade:] *= np.linspace(1.0, 0.0, fade)
    peak = float(np.max(np.abs(x))) or 1.0
    return x / peak * (10 ** (-1.0 / 20.0))


def jitter(r: np.random.Generator, value: float, amount: float) -> float:
    return value * (1.0 + r.uniform(-amount, amount))


# ---------------------------------------------------------------------------
# 聲音配方：名稱 → (變體數, 產生函式(r, n))
# ---------------------------------------------------------------------------

def bullet_snap(r, n):
    """子彈命中的瞬態：2.5～7 kHz 的短噪音加硬點擊，60 毫秒內結束。疊在材質聲上，讓每一發命中都清脆可辨。"""
    return finish(place(0.07,
                        (click(r, 0.003, 2500), 0.0, 1.0),
                        (band_noise(r, 0.05, jitter(r, 2600, 0.15), jitter(r, 7000, 0.1), jitter(r, 0.006, 0.25)), 0.0005, 0.9),
                        (sweep(0.03, jitter(r, 260, 0.1), 120, 0.009), 0.0, 0.25)), drive=0.6)


def flesh_thump(r, n):
    """肉身的低頻悶擊：150 Hz 滑到 55 Hz 的正弦加 900 Hz 以下的噪音，濕潤的表層交給錄音素材。"""
    return finish(place(0.16,
                        (sweep(0.16, jitter(r, 150, 0.12), jitter(r, 55, 0.1), jitter(r, 0.045, 0.2), glide=0.02), 0.0, 1.0),
                        (lowpass(band_noise(r, 0.08, 120, 1800, 0.022), 900), 0.0, 0.7)), drive=1.2)


def armor_plate(r, n):
    """護甲板（賽博保全的聚合物與金屬複合護甲）：短促的板材模態，衰減 30～70 毫秒，聽起來是「打在硬殼上」而不是空心金屬。"""
    k = jitter(r, 1.0, 0.08)
    freqs = [610 * k, 1030 * k, 1490 * k, 2380 * k, 3170 * k]
    decays = [jitter(r, d, 0.2) for d in (0.07, 0.05, 0.04, 0.03, 0.022)]
    return finish(place(0.16,
                        (click(r, 0.003, 1800), 0.0, 0.9),
                        (modes(r, 0.16, freqs, decays, [1.0, 0.8, 0.55, 0.4, 0.25], 0.006), 0.0, 0.7),
                        (sweep(0.1, 180, 80, 0.03), 0.0, 0.55)), drive=0.8)


def metal_ring(r, n):
    """機械與金屬外殼：不和諧的金屬模態，衰減 120～260 毫秒，帶拍頻；無人機、砲台被打的「鏘」。"""
    k = jitter(r, 1.0, 0.1)
    freqs = [1180 * k, 1870 * k, 2740 * k, 3990 * k, 5230 * k]
    decays = [jitter(r, d, 0.2) for d in (0.26, 0.2, 0.15, 0.12, 0.09)]
    return finish(place(0.3,
                        (click(r, 0.002, 3000), 0.0, 1.0),
                        (modes(r, 0.3, freqs, decays, [0.7, 1.0, 0.7, 0.45, 0.3]), 0.0, 0.55)), fade_ms=20)


def energy_crackle(r, n):
    """能量盾與電子設備：電弧劈啪加一聲從 2.4 kHz 往下滑的電子音，加 120 Hz 的短嗡。"""
    return finish(place(0.14,
                        (crackle(r, 0.12, jitter(r, 900, 0.2), 1800, 9000, 0.035), 0.0, 1.0),
                        (sweep(0.08, jitter(r, 2400, 0.12), 700, 0.03, glide=0.025), 0.0, 0.4),
                        (sweep(0.1, 120, 110, 0.03), 0.0, 0.35)), drive=0.5, fade_ms=12)


def laser_burn(r, n):
    """雷射命中：3～9 kHz 的嘶聲以 110 Hz 調變（燒灼的滋滋），加一聲短的下滑電子音；不帶低頻，和子彈分得開。"""
    hiss = band_noise(r, 0.12, 3000, 9000, jitter(r, 0.04, 0.2))
    am = 0.55 + 0.45 * np.sin(2 * np.pi * jitter(r, 110, 0.1) * t_axis(0.12))
    return finish(place(0.12,
                        (click(r, 0.002, 4000), 0.0, 0.6),
                        (hiss * am, 0.0, 1.0),
                        (sweep(0.06, jitter(r, 1800, 0.1), 500, 0.025, glide=0.02), 0.0, 0.45)), fade_ms=10)


def rail_crack(r, n):
    """磁軌槍命中：全頻的爆裂瞬態、90→38 Hz 的次低頻轟、加一條很小聲的高頻金屬嗡（電磁餘韻）。重而短，不拖長。"""
    return finish(place(0.32,
                        (click(r, 0.004, 900), 0.0, 1.0),
                        (band_noise(r, 0.05, 400, 9000, 0.012), 0.0, 0.9),
                        (sweep(0.32, jitter(r, 90, 0.08), 38, 0.11, glide=0.05), 0.0, 1.0),
                        (sweep(0.25, jitter(r, 5200, 0.05), 3800, 0.09, glide=0.15), 0.004, 0.08)), drive=1.5, fade_ms=30)


def crit_ping(r, n):
    """打中弱點：明亮的兩三個不和諧泛音，140 毫秒內收掉；頻段高於所有命中聲，疊上去也聽得出來。"""
    k = jitter(r, 1.0, 0.02)
    return finish(place(0.18,
                        (click(r, 0.002, 5000), 0.0, 0.5),
                        (modes(r, 0.18, [2093 * k, 3136 * k, 4420 * k], [0.12, 0.09, 0.06], [1.0, 0.7, 0.35], 0.002), 0.0, 1.0)), fade_ms=20)


def kill_drop(r, n):
    """擊殺確認：「結束」的句點，比命中低沉——110→42 Hz 的次低頻下沉加中頻的碎裂，有短尾音；和命中的清脆瞬態完全不同頻段。"""
    crunch = lowpass(band_noise(r, 0.12, 300, 5000, jitter(r, 0.035, 0.2)), 2400)
    return finish(place(0.34,
                        (click(r, 0.003, 1200), 0.0, 0.6),
                        (crunch, 0.0, 0.9),
                        (sweep(0.34, jitter(r, 110, 0.06), 42, 0.12, glide=0.06), 0.0, 1.0)), drive=1.6, fade_ms=40)


def servo_glitch(r, n):
    """機械敵人受傷：伺服馬達的短促卡頓（180～260 Hz 的方波斷成 3～5 截）加繼電器的喀，代替原本的法術音。"""
    seconds = 0.17
    t = t_axis(seconds)
    f = jitter(r, 220, 0.18)
    buzz = signal.square(2 * np.pi * f * t) * 0.6 + signal.sawtooth(2 * np.pi * f * 1.5 * t) * 0.4
    gate = np.zeros_like(t)
    pieces = int(r.integers(3, 6))
    edges = np.sort(r.uniform(0.0, seconds * 0.85, pieces * 2))
    for a, b in zip(edges[::2], edges[1::2]):
        gate[int(a * SR):int(b * SR)] = 1.0
    gate = lowpass(gate, 400, 1)
    body = lowpass(buzz * gate, 3200) * env(seconds, 0.09, 0.001)
    return finish(place(seconds,
                        (click(r, 0.003, 2000), 0.0, 0.8),
                        (body, 0.004, 0.9),
                        (band_noise(r, seconds, 1500, 6000, 0.05), 0.0, 0.25)), drive=0.4, fade_ms=12)


def shield_deflect(r, n):
    """敵人的能量護盾擋下一發：低沉的「嗡」（220→140 Hz 帶快速顫音）加短劈啪，聽得出是護盾吃掉、不是打到身體。"""
    seconds = 0.18
    t = t_axis(seconds)
    vib = 1.0 + 0.04 * np.sin(2 * np.pi * 32 * t)
    freq = (140 + 80 * np.exp(-t / 0.03)) * vib
    wub = np.sin(2 * np.pi * np.cumsum(freq) / SR) * env(seconds, 0.06, 0.001)
    return finish(place(seconds,
                        (wub, 0.0, 1.0),
                        (crackle(r, 0.1, 600, 2000, 8000, 0.03), 0.0, 0.6),
                        (click(r, 0.002, 3000), 0.0, 0.4)), drive=0.6, fade_ms=15)


def shield_pop(r, n):
    """敵人的能量護盾被打破：上滑的充能音一閃，接著明亮的碎裂與次低頻，0.4 秒內結束。"""
    k = jitter(r, 1.0, 0.04)
    return finish(place(0.42,
                        (sweep(0.04, 300, 1800, 0.05, glide=0.02), 0.0, 0.35),
                        (band_noise(r, 0.2, 2000, 10000, 0.05), 0.03, 0.8),
                        (modes(r, 0.35, [3100 * k, 4370 * k, 5820 * k], [0.12, 0.09, 0.07], [1.0, 0.7, 0.5], 0.01), 0.03, 0.5),
                        (sweep(0.3, 120, 45, 0.1), 0.03, 0.9)), drive=0.8, fade_ms=40)


def player_hit(r, n):
    """玩家被打中（輕）：胸口的低頻悶擊（比敵人的肉聲更低、更近）加義體受損的數位碎裂（1～3 kHz 降取樣噪音）。
    這層數位碎裂只有玩家受傷才有，閉著眼睛也知道「是我被打」。"""
    glitch = bitcrush(band_noise(r, 0.06, 900, 3200, 0.02), int(r.integers(6, 10)), 6)
    return finish(place(0.2,
                        (sweep(0.2, jitter(r, 120, 0.08), 48, 0.06, glide=0.025), 0.0, 1.0),
                        (lowpass(band_noise(r, 0.08, 80, 1200, 0.025), 700), 0.0, 0.6),
                        (glitch, 0.006, 0.5),
                        (click(r, 0.003, 1500), 0.0, 0.35)), drive=1.4, fade_ms=20)


def player_hit_heavy(r, n):
    """玩家被打中（重）：更低更長的悶擊（95→35 Hz）、更重的數位碎裂（兩截），尾端一點低頻轟；響度與輕的一樣，靠音色區分輕重。"""
    hold = int(r.integers(8, 13))
    glitch = bitcrush(band_noise(r, 0.12, 700, 3000, 0.04), hold, 5)
    gate = (np.sin(2 * np.pi * jitter(r, 22, 0.1) * t_axis(0.12)) > -0.3).astype(float)
    return finish(place(0.36,
                        (sweep(0.36, jitter(r, 95, 0.06), 35, 0.12, glide=0.04), 0.0, 1.0),
                        (lowpass(band_noise(r, 0.12, 60, 1500, 0.04), 900), 0.0, 0.75),
                        (glitch * lowpass(gate, 200, 1), 0.008, 0.6),
                        (click(r, 0.004, 1000), 0.0, 0.45)), drive=2.0, fade_ms=40)


def low_health(r, n):
    """進入低血量（只響一次，不循環）：兩下心跳（撲通），很低、悶，和介面上的心跳閃爍同步。"""
    def beat(scale):
        return lowpass(sweep(0.16, 62 * scale, 42 * scale, 0.05, attack=0.004, glide=0.04), 180, 2)
    return finish(place(0.62, (beat(1.0), 0.0, 1.0), (beat(0.9), 0.27, 0.75)), drive=0.6, fade_ms=60)


def guard_block(r, n):
    """玩家的能量格擋擋下一擊：短的「鏘嗡」——兩個中頻模態快速收掉、低頻的頂一下、細碎的電弧；比命中更亮，但比完美格擋鈍。"""
    k = jitter(r, 1.0, 0.05)
    return finish(place(0.2,
                        (click(r, 0.002, 2500), 0.0, 0.7),
                        (modes(r, 0.2, [1320 * k, 2110 * k, 3050 * k], [0.06, 0.045, 0.03], [1.0, 0.7, 0.4], 0.008), 0.0, 0.8),
                        (sweep(0.12, 160, 90, 0.035), 0.0, 0.7),
                        (crackle(r, 0.08, 500, 2500, 8000, 0.025), 0.0, 0.35)), drive=0.7, fade_ms=15)


def parry_ring(r, n):
    """完美格擋：清亮的「鏘——」，高頻泛音持續 0.35 秒，加一道向上掃的氣流；是整組裡最明亮、最「好聽」的一聲（獎勵）。"""
    k = jitter(r, 1.0, 0.015)
    t = t_axis(0.12)
    swish = band_noise(r, 0.12, 1500, 9000, 0.05, attack=0.01) * (0.5 + 0.5 * np.sin(np.pi * t / 0.12))
    return finish(place(0.5,
                        (click(r, 0.002, 4000), 0.0, 0.8),
                        (modes(r, 0.5, [2637 * k, 3951 * k, 5274 * k, 7040 * k], [0.32, 0.24, 0.16, 0.1], [1.0, 0.65, 0.45, 0.2], 0.0015), 0.0, 0.9),
                        (swish, 0.0, 0.35),
                        (sweep(0.1, 200, 120, 0.03), 0.0, 0.4)), fade_ms=60)


def guard_shatter(r, n):
    """玩家破防：能量格擋碎掉——下墜的電子音（900→120 Hz）、碎裂、次低頻，0.6 秒；聽起來是「防線垮了」。"""
    k = jitter(r, 1.0, 0.04)
    return finish(place(0.6,
                        (click(r, 0.004, 1200), 0.0, 0.8),
                        (band_noise(r, 0.25, 1800, 10000, 0.07), 0.0, 0.7),
                        (modes(r, 0.4, [2900 * k, 4100 * k, 5600 * k], [0.14, 0.1, 0.08], [1.0, 0.7, 0.5], 0.012), 0.0, 0.45),
                        (sweep(0.45, 900, 120, 0.15, glide=0.12), 0.0, 0.35),
                        (sweep(0.5, 110, 38, 0.16, glide=0.06), 0.0, 1.0)), drive=1.2, fade_ms=60)


def melee_weight(r, n):
    """近戰重招命中的重量層：85→36 Hz 的次低頻撞擊加 600 Hz 以下的悶響，尾音約 0.3 秒；只疊在重招上，讓重的比輕的沉、長。"""
    return finish(place(0.42,
                        (sweep(0.42, jitter(r, 85, 0.08), 36, 0.13, attack=0.0015, glide=0.05), 0.0, 1.0),
                        (lowpass(band_noise(r, 0.16, 50, 900, 0.05), 600), 0.0, 0.55),
                        (click(r, 0.003, 800), 0.0, 0.25)), drive=1.4, fade_ms=50)


RECIPES = {
    "bullet_snap": (5, bullet_snap),
    "flesh_thump": (5, flesh_thump),
    "armor_plate": (5, armor_plate),
    "metal_ring": (5, metal_ring),
    "energy_crackle": (4, energy_crackle),
    "laser_burn": (4, laser_burn),
    "rail_crack": (3, rail_crack),
    "crit_ping": (3, crit_ping),
    "kill_drop": (4, kill_drop),
    "servo_glitch": (4, servo_glitch),
    "shield_deflect": (3, shield_deflect),
    "shield_pop": (2, shield_pop),
    "player_hit": (5, player_hit),
    "player_hit_heavy": (3, player_hit_heavy),
    "low_health": (1, low_health),
    "guard_block": (4, guard_block),
    "parry_ring": (3, parry_ring),
    "guard_shatter": (2, guard_shatter),
    "melee_weight": (3, melee_weight),
}


def render(name: str, n: int) -> np.ndarray:
    return RECIPES[name][1](rng_for(name, n), n)


def write_wav(path: Path, x: np.ndarray) -> None:
    data = (np.clip(x, -1.0, 1.0) * 32767.0).round().astype("<i2").tobytes()
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)


def file_name(name: str, n: int) -> str:
    return f"{name}_{n + 1:02d}.wav"


def build(out: Path, only: list[str] | None = None) -> list[Path]:
    out.mkdir(parents=True, exist_ok=True)
    written = []
    for name, (count, _) in RECIPES.items():
        if only and not any(name.startswith(p) for p in only):
            continue
        for n in range(count):
            path = out / file_name(name, n)
            write_wav(path, render(name, n))
            written.append(path)
    return written


PACK = "synth_hits"
CATALOG = ROOT / "assets_src" / "audio" / "catalog.json"
# 素材目錄的分類（實驗室的備選清單依分類挑）：電與能量、機械，其餘都是撞擊。
CATEGORY = {"energy_crackle": "ELC", "laser_burn": "ELC", "shield_deflect": "ELC", "shield_pop": "ELC", "servo_glitch": "MEC"}


def register() -> int:
    """把合成素材登記進素材目錄（編號只增不改，已登記的檔不動），位置清單與實驗室的備選才查得到它們。回傳新登記的數量。"""
    import json
    doc = json.loads(CATALOG.read_text(encoding="utf-8"))
    assets = doc["assets"]
    known = {(a["pack"], a["file"]) for a in assets.values()}
    added = 0
    for name, (count, fn) in RECIPES.items():
        prefix = CATEGORY.get(name, "IMP")
        for n in range(count):
            file = file_name(name, n)
            if (PACK, file) in known:
                continue
            number = max(int(i.split("-")[1]) for i in assets if i.startswith(prefix + "-")) + 1
            assets[f"{prefix}-{number:04d}"] = {"pack": PACK, "file": file, "dur": round(len(render(name, n)) / SR, 2),
                                                "desc": "程式合成：" + fn.__doc__.strip().splitlines()[0]}
            added += 1
    if added:
        from clip_tool import dump_catalog  # 與其他工具同一種排版（編號排序），版本控制的差異才乾淨
        CATALOG.write_bytes(dump_catalog(doc).encode("utf-8"))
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
            print(f"{name:18s} x{count}  {fn.__doc__.strip().splitlines()[0]}")
        return 0
    written = build(args.out, args.only)
    print(f"寫入 {len(written)} 個檔到 {args.out}")
    if args.register:
        print(f"素材目錄新登記 {register()} 個")
    return 0


if __name__ == "__main__":
    sys.exit(main())
