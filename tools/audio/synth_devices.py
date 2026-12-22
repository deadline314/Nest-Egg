"""程式合成的電子與機械聲（NE-576）：燈管與霓虹、能量武器、伺服、電話、警報。產生到 assets_src/raw/audio/synth_devices/。

用法：python tools/audio/synth_devices.py [--out 資料夾] [--only 名稱 ...] [--list] [--register]

這些聲音在現實裡就是電流、馬達和繼電器，所以照發聲的原理做：市電是 60 Hz，燈管與變壓器的嗡聲落在 120 Hz 的倍數；
馬達是轉速加齒輪的倍頻；電弧是稀疏的脈衝；開關一定先有接點的喀，再有後面的電流。零件與確定性的做法同 synth_hits.py。
迴圈（*_loop）用整數週期與環狀噪音做，頭尾本來就接得起來。
"""
import argparse
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_hits as base  # noqa: E402
from synth_hits import SR, band_noise, bitcrush, click, crackle, env, finish, highpass, jitter, lowpass, modes, place, sweep, t_axis  # noqa: E402

OUT = base.ROOT / "assets_src" / "raw" / "audio" / "synth_devices"
PACK = "synth_devices"


# ---- 零件 ----

def ring_noise(r, seconds: float, low: float, high: float, slope: float = 0.0) -> np.ndarray:
    """頭尾相接的帶通噪音：在頻域填隨機相位；slope 是每八度的分貝。響度對齊到 RMS 1。"""
    n = int(seconds * SR)
    hz = np.fft.rfftfreq(n, 1 / SR)
    gain = np.zeros_like(hz)
    inside = (hz >= low) & (hz <= high)
    gain[inside] = 10 ** (slope * np.log2(hz[inside] / low) / 20)
    edge = np.clip(np.minimum((hz - low) / (low * 0.3), (high - hz) / (high * 0.15)), 0, 1)
    x = np.fft.irfft(gain * edge * np.exp(1j * r.uniform(0, 2 * np.pi, len(hz))), n)
    return x / np.sqrt(np.mean(x ** 2))


def drift(r, seconds: float, hz: float, depth: float) -> np.ndarray:
    """頭尾相接的緩慢起伏，平均 1。"""
    return 1.0 + depth * np.clip(ring_noise(r, seconds, 1.0 / seconds, hz) / 2.0, -1.0, 1.0)


def tones(r, seconds: float, base_hz: float, amps, cents: float = 0.0) -> np.ndarray:
    """一組諧波；頻率貼到整數週期，迴圈才接得起來。"""
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for k, a in enumerate(amps, 1):
        hz = round(base_hz * k * 2 ** (r.uniform(-cents, cents) / 1200) * seconds) / seconds
        out += a * np.sin(2 * np.pi * hz * t + r.uniform(0, 2 * np.pi))
    return out


def ring_arcs(r, seconds: float, per_second: float, low: float, high: float) -> np.ndarray:
    """頭尾相接的稀疏電弧，每一下強弱不同。"""
    n = int(seconds * SR)
    out = np.zeros(n)
    for _ in range(int(seconds * per_second)):
        one = band_noise(r, 0.012, low, high, jitter(r, 0.002, 0.5), 0.0001) * r.uniform(0.3, 1.0)
        at = r.integers(0, n)
        out[(at + np.arange(len(one))) % n] += one
    return out


def whine(seconds: float, curve: np.ndarray, amps, attack: float = 0.004) -> np.ndarray:
    """轉速照 curve（Hz，每個取樣一個值）走的馬達聲。"""
    phase = 2 * np.pi * np.cumsum(curve) / SR
    x = sum(a * np.sin(k * phase) for k, a in enumerate(amps, 1))
    return x * np.minimum(1.0, t_axis(seconds)[: len(x)] / attack)


def glide(seconds: float, f0: float, f1: float, power: float = 1.0) -> np.ndarray:
    p = np.linspace(0.0, 1.0, int(seconds * SR)) ** power
    return f0 * (f1 / f0) ** p


def relay(r, weight: float = 1.0) -> np.ndarray:
    """繼電器或接點：接觸的硬點、簧片的短共振，隔 6 毫秒再彈一下。"""
    body = modes(r, 0.05, [jitter(r, f, 0.05) for f in (820 / weight, 1650 / weight, 3100, 4700)], [0.009, 0.007, 0.004, 0.003], [1.0, 0.8, 0.5, 0.25])
    return place(0.06, (click(r, 0.003, 1200), 0.0, 1.0), (body, 0.0, 0.5), (click(r, 0.002, 2000), jitter(r, 0.006, 0.3), 0.4))


def clunk(r, weight: float = 1.0) -> np.ndarray:
    """斷路器、匣體卡榫：比繼電器重的一下，有鐵殼。"""
    shell = modes(r, 0.16, [jitter(r, f / weight, 0.04) for f in (310, 540, 870, 1430, 2300)], [0.035, 0.028, 0.02, 0.012, 0.008], [1.0, 0.8, 0.6, 0.4, 0.25])
    return place(0.18, (click(r, 0.004, 900), 0.0, 0.9), (sweep(0.09, 190 / weight, 80 / weight, 0.025), 0.0, 0.9), (shell, 0.001, 0.45))


def horn(x: np.ndarray, low: float, high: float, drive: float) -> np.ndarray:
    """老舊的小喇叭：窄頻加失真。"""
    x = lowpass(highpass(x, low, 2), high, 3)
    return lowpass(np.tanh(x / (np.max(np.abs(x)) or 1.0) * drive), high, 2)


# ---- 迴圈 ----

def lamp_loop(r, n):
    """日光燈：120 Hz 的安定器嗡聲與諧波，燈管的細嘶聲跟著電流一明一暗，偶爾一下劈啪。"""
    s = 8.0
    t = t_axis(s)
    gate = np.abs(np.sin(2 * np.pi * 60 * t)) ** 3
    return tones(r, s, 120, [1.0, 0.55, 0.42, 0.2, 0.24, 0.1, 0.12]) * drift(r, s, 0.8, 0.12) + 0.32 * ring_noise(r, s, 1800, 5200, -3) * gate + 0.5 * ring_arcs(r, s, 0.9, 1500, 6000)


def neon_loop(r, n):
    """霓虹燈管：變壓器的 120 Hz 帶很多諧波，亮度不穩時整個抖一下，接頭有零星電弧。"""
    s = 9.0
    dip = 1.0 - 0.55 * np.clip(ring_noise(r, s, 0.2, 5.0) - 1.4, 0, 1)
    buzz = tones(r, s, 120, [0.7 / (1 + 0.32 * k) * (1.0 if k % 2 == 0 else 0.55) for k in range(18)])
    return buzz * dip + 0.16 * ring_noise(r, s, 2500, 6500, -3) * dip + 1.1 * ring_arcs(r, s, 3.0, 1800, 7000)


def rotor_loop(r, n):
    """四顆小旋翼：槳葉頻率各差一點，懸停時慢慢互相追，加上風切。"""
    s = 8.0
    out = sum(tones(r, s, hz, [1.0, 0.7, 0.5, 0.36, 0.24, 0.16, 0.1]) * drift(r, s, 1.6, 0.3) for hz in (186.0, 191.5, 197.0, 203.5))
    t = t_axis(s)
    return out * 0.35 + 0.5 * ring_noise(r, s, 700, 4200, -4) * (1.0 + 0.3 * np.sin(2 * np.pi * 191.5 * t)) * drift(r, s, 1.2, 0.2)


def blade_loop(r, n):
    """熱能長刀：線圈的低嗡，刀身把空氣烤出來的熱氣聲慢慢翻動。"""
    s = 6.0
    return tones(r, s, 90, [1.0, 0.7, 0.35, 0.3, 0.12, 0.1]) * drift(r, s, 1.0, 0.15) + 0.75 * ring_noise(r, s, 900, 3200, -3) * drift(r, s, 3.0, 0.45)


def dagger_loop(r, n):
    """單分子匕首：極細的高頻弦鳴，幾條音靠得很近，慢慢拍動。"""
    s = 6.0
    ring = sum(tones(r, s, hz, [1.0, 0.0, 0.12]) * drift(r, s, 1.5, 0.5) for hz in (1460.0, 1463.5, 2210.0, 2216.0))
    return ring * 0.4 + 0.12 * ring_noise(r, s, 1500, 5000, -4)


def glaive_loop(r, n):
    """離子戰戟：平穩的離子嘶聲疊在 120 Hz 電流上，每秒一兩個小電弧。"""
    s = 6.0
    t = t_axis(s)
    return 0.8 * ring_noise(r, s, 1600, 6000, -3) * (0.75 + 0.25 * np.sin(2 * np.pi * 120 * t)) + tones(r, s, 120, [0.7, 0.5, 0.4, 0.3, 0.2]) + 1.3 * ring_arcs(r, s, 1.6, 2000, 7000)


def maul_loop(r, n):
    """液壓錘：泵浦低轉，齒輪的倍頻很輕，油壓在管子裡走。"""
    s = 6.0
    t = t_axis(s)
    stroke = 0.8 + 0.2 * np.sin(2 * np.pi * 8 * t)
    return tones(r, s, 48, [0.6, 1.0, 0.6, 0.45, 0.25, 0.3, 0.12, 0.14]) * stroke + 0.12 * tones(r, s, 432, [1.0, 0.4]) + 0.4 * ring_noise(r, s, 350, 1700, -4) * stroke


def whip_loop(r, n):
    """單分子鞭：繃緊的細線在抖，音不準、會打拍子。"""
    s = 6.0
    t = t_axis(s)
    shake = 0.65 + 0.35 * np.sin(2 * np.pi * 7 * t) * drift(r, s, 0.8, 0.3)
    return sum(a * tones(r, s, hz, [1.0, 0.35]) for hz, a in ((610.0, 1.0), (617.0, 0.8), (1684.0, 0.4), (3300.0, 0.18))) * shake + 0.15 * ring_noise(r, s, 1200, 4200, -3)


# ---- 敵人與警示 ----

def servo_charge(r, n):
    """出招預兆：關節馬達繃緊，轉速一路拉高，到頂卡住。"""
    s = 0.42
    f = jitter(r, 1.0, 0.03)
    w = whine(s, glide(s, 150 * f, 470 * f, 0.7), [1.0, 0.7, 0.75, 0.4, 0.45, 0.2, 0.22]) * np.linspace(0.45, 1.0, int(s * SR))
    gear = band_noise(r, s, 900, 3000, 9.0, 0.01) * np.linspace(0.2, 1.0, int(s * SR))
    return finish(place(0.5, (relay(r), 0.0, 0.8), (w, 0.0, 0.42), (gear, 0.0, 0.25), (clunk(r, 0.8), s - 0.015, 0.7)), 0.8, 10)


def barrel_pass(r, n):
    """機槍預轉：一根槍管轉過去的一下。遊戲會越播越密，所以單一聲要短，馬達只有一小段上揚。"""
    s = 0.11
    f = jitter(r, 1.0, 0.05)
    motor = whine(s, glide(s, 170 * f, 215 * f), [1.0, 0.8, 0.7, 0.45, 0.3, 0.2, 0.12], 0.012) * np.minimum(1, (s - t_axis(s)) / 0.05)
    tick = modes(r, 0.04, [jitter(r, x, 0.04) for x in (640, 1250, 2100, 3300)], [0.009, 0.006, 0.004, 0.003], [1.0, 0.8, 0.5, 0.25])
    return finish(place(0.12, (click(r, 0.002, 1500), 0.0, 0.4), (tick, 0.0, 0.5), (motor, 0.0, 0.4), (band_noise(r, s, 500, 2400, 0.04, 0.008), 0.0, 0.3)), 0.5, 12)


def panel_switch(r, n):
    """機台按鈕：按到底一下、彈簧推回來一下，後面是薄鐵箱。"""
    box = modes(r, 0.12, [jitter(r, f, 0.05) for f in (240, 415, 760, 1180)], [0.03, 0.024, 0.016, 0.01], [1.0, 0.7, 0.5, 0.3])
    return finish(place(0.26, (relay(r, 1.35), 0.0, 1.0), (sweep(0.05, 210, 110, 0.014), 0.0, 0.6), (box, 0.001, 0.22), (relay(r, 1.0), jitter(r, 0.105, 0.1), 0.45)), 0.2, 20)


def lock_charge(r, n):
    """狙擊瞄準：細的高頻充上去，斷掉，剩一個很短的點。瞄準時每 0.3 秒響一次，整段不能更長。"""
    s = 0.17
    f = jitter(r, 1.0, 0.02)
    w = whine(s, glide(s, 1150 * f, 2500 * f, 1.6), [1.0, 0.3, 0.12], 0.01) * np.linspace(0.3, 1.0, int(s * SR)) ** 1.5
    w[-int(0.004 * SR):] *= np.linspace(1, 0, int(0.004 * SR))
    return finish(place(0.27, (relay(r), 0.0, 0.35), (w, 0.0, 0.6), (sweep(0.05, 2500 * f, 2450 * f, 0.012), s + 0.04, 0.7)), 0.3)


def sensor_beep(r, n):
    """無人機感測器：工業蜂鳴片的單音，從塑膠殼裡傳出來，偏悶。快鎖定時 0.09 秒一次，所以很短。"""
    hz = (640.0, 720.0, 810.0)[n]
    t = t_axis(0.07)
    tone = np.sign(np.sin(2 * np.pi * hz * t)) * np.minimum(1, t / 0.002) * np.minimum(1, (0.07 - t) / 0.012)
    shell = modes(r, 0.12, [430, 980, 1900], [0.03, 0.02, 0.012], [1, 0.6, 0.3])
    return finish(place(0.15, (horn(tone, 350, 2300, 1.4), 0.0, 1.0), (shell, 0.0, 0.12), (shell, 0.068, 0.1)), 0.0, 20)


def two_tone_alarm(r, n):
    """老喇叭放出來的雙音警報：高、低、高、低，喇叭破了一點。"""
    parts = []
    for i in range(4):
        hz = 740.0 if i % 2 == 0 else 555.0
        t = t_axis(0.21)
        tone = (np.sin(2 * np.pi * hz * t) + 0.5 * np.sin(4 * np.pi * hz * t) + 0.35 * np.sin(6 * np.pi * hz * t)) * np.minimum(1, t / 0.004) * np.minimum(1, (0.21 - t) / 0.01)
        parts.append((tone, i * 0.21, 1.0))
    dry = horn(place(1.05, *parts), 420, 3200, 2.6)
    return finish(place(1.1, (dry, 0.0, 1.0), (lowpass(dry, 1800), 0.055, 0.28), (lowpass(dry, 1100), 0.13, 0.16)), 0.0, 60)


def shock(r, n):
    """電擊打進身體：先一下爆開，電弧跟著 120 Hz 抖，底下有一下悶震。"""
    s = 0.42
    t = t_axis(s)
    arc = crackle(r, s, 1700, 900, 6500, 0.13) * (0.45 + 0.55 * (np.sin(2 * np.pi * 120 * t) > 0))
    buzz = lowpass(np.sign(np.sin(2 * np.pi * jitter(r, 118, 0.05) * t)), 1500) * env(s, 0.11)
    return finish(place(s, (click(r, 0.006, 700), 0.0, 1.0), (arc, 0.0, 0.7), (buzz, 0.0, 0.38), (sweep(0.18, 160, 62, 0.05), 0.0, 0.8)), 1.0, 30)


def gas_ignite(r, n):
    """點火：壓電打火兩下，瓦斯「噗」地燒起來。"""
    s = 0.62
    whoomph = lowpass(band_noise(r, 0.5, 90, 900, 0.14, 0.03), 1100) + 0.9 * sweep(0.5, 120, 58, 0.1, 0.02)
    hiss = band_noise(r, 0.5, 1200, 4500, 0.16, 0.05)
    return finish(place(s, (relay(r, 0.7), 0.0, 0.7), (crackle(r, 0.03, 900, 2500, 8000, 0.01), 0.002, 0.5), (relay(r, 0.7), 0.075, 0.8), (whoomph, 0.1, 1.3), (hiss, 0.11, 0.3)), 0.5, 60)


# ---- 義體、機關、電話 ----

def body_overclock(r, n):
    """義體過載：馬達一路拉到高轉，血液衝上來的悶聲蓋過去。"""
    s = 0.7
    w = whine(s, glide(s, 95, 760, 0.6), [1.0, 0.6, 0.5, 0.3, 0.2]) * np.linspace(0.35, 1.0, int(s * SR)) * np.minimum(1, (s - t_axis(s)) / 0.09)
    air = band_noise(r, s, 500, 2600, 9.0, 0.3)
    return finish(place(0.95, (relay(r), 0.0, 0.6), (w, 0.0, 0.42), (air, 0.0, 0.2), (sweep(0.3, 130, 52, 0.09, 0.004), 0.55, 0.9), (sweep(0.2, 105, 50, 0.07, 0.004), 0.74, 0.5)), 0.7, 30)


def relay_ready(r, n):
    """能力就緒：繼電器扣上，電流亮起來一下就穩住。"""
    s = 0.36
    t = t_axis(s)
    glow = sum(a * np.sin(2 * np.pi * hz * t) for hz, a in ((240, 1.0), (480, 0.7), (720, 0.5), (1200, 0.18))) * np.minimum(1, t / 0.02) * np.exp(-t / 0.1)
    return finish(place(0.42, (relay(r), 0.0, 1.0), (glow, 0.012, 0.6)), 0.0, 40)


def breaker_off(r, n):
    """停電：斷路器跳開，變壓器的嗡聲往下掉，風扇自己慢慢停。"""
    s = 1.5
    k = np.exp(-t_axis(s) / 0.55)
    hum = whine(s, 120 * (0.3 + 0.7 * k), [1.0, 0.7, 0.55, 0.3, 0.3, 0.15]) * k
    fan = band_noise(r, s, 250, 1800, 0.42, 0.001) * (0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(26 * k) / SR))
    return finish(place(1.7, (clunk(r, 1.1), 0.0, 1.1), (hum, 0.01, 0.4), (fan, 0.01, 0.35), (relay(r, 1.3), 0.21, 0.3)), 0.4, 150)


def breaker_on(r, n):
    """復電：開關扳上去，變壓器起振，隔一下燈管跟著亮。"""
    s = 1.15
    t = t_axis(s)
    rise = 1.0 - np.exp(-t / 0.09)
    hum = sum(a * np.sin(2 * np.pi * 120 * k * t) for k, a in enumerate((1.0, 0.7, 0.55, 0.3, 0.3, 0.12), 1)) * rise * np.exp(-t / 0.42)
    fan = band_noise(r, s, 250, 1700, 9.0, 0.6) * np.exp(-t / 0.7)
    flick = crackle(r, 0.07, 700, 1800, 6500, 0.03)
    return finish(place(1.3, (clunk(r), 0.0, 1.1), (hum, 0.015, 0.36), (fan, 0.02, 0.22), (relay(r, 0.8), 0.3, 0.35), (flick, 0.31, 0.3), (flick, 0.43, 0.2)), 0.4, 150)


def pulse_wave(r, n):
    """電磁脈衝：線圈放電的一下爆裂，低頻推出去，周圍的電器劈啪跳。"""
    s = 1.1
    tail = crackle(r, 0.9, 420, 1200, 6000, 0.26)
    push = sweep(0.7, 170, 38, 0.2, 0.002, 0.09)
    drop = lowpass(bitcrush(whine(0.45, glide(0.45, 900, 110, 0.6), [1, 0.5, 0.3]) * np.exp(-t_axis(0.45) / 0.14), 5, 12), 3200)
    return finish(place(s, (click(r, 0.008, 500), 0.0, 1.1), (band_noise(r, 0.12, 300, 5000, 0.03), 0.0, 0.6), (push, 0.0, 1.0), (drop, 0.01, 0.35), (tail, 0.05, 0.6)), 1.0, 120)


def pay_phone_key(r, n):
    """投幣電話按鍵：彈簧鍵按到底，話筒裡一個短雙音。撥號時 0.09 秒一顆，所以不留尾巴。"""
    s = 0.062
    low, high = ((697, 1209), (770, 1336), (852, 1477))[n]
    t = t_axis(s)
    tone = (np.sin(2 * np.pi * low * t) + 0.8 * np.sin(2 * np.pi * high * t)) * np.minimum(1, t / 0.003) * np.minimum(1, (s - t) / 0.006)
    return finish(place(0.13, (relay(r, 1.2), 0.0, 1.0), (horn(tone, 350, 2600, 1.6), 0.018, 0.5), (relay(r, 0.9), 0.086, 0.3)), 0.0, 12)


def handset_murmur(r, n):
    """話筒裡的錄音：窄頻的線路聲，裡面有人說了兩三個音，聽不出內容。0.26 秒後就掛電話，不能更長。"""
    from scipy import signal
    s = 0.27
    t = t_axis(s)
    pitch = 122 * (1 + 0.12 * np.interp(t, np.linspace(0, s, 4), r.uniform(-1, 1, 4)))
    voice = lowpass(np.sign(np.sin(2 * np.pi * np.cumsum(pitch) / SR)), 900, 1)
    syllable = sum(g * np.exp(-((t - at) / 0.032) ** 2) for at, g in ((0.055, 0.8), (0.135, 1.0), (0.215, 0.65)))
    formant = sum(signal.sosfilt(signal.butter(2, [f * 0.85, f * 1.15], btype="bandpass", fs=SR, output="sos"), voice) * g for f, g in ((480, 1.0), (1050, 0.6), (2100, 0.25)))
    return finish(place(s, (relay(r, 0.9), 0.0, 0.5), (horn(formant * syllable, 380, 2500, 1.8), 0.0, 0.7), (band_noise(r, s, 400, 2600, 9.0, 0.01), 0.0, 0.06)), 0.0, 25)


# ---- 能量武器 ----

def rail_shot(r, n):
    """軌道砲：電容放電的爆裂，彈體擦過導軌的金屬撕裂，空氣合起來的一下低頻。"""
    f = jitter(r, 1.0, 0.04)
    tear = band_noise(r, 0.22, 1100 * f, 5200, 0.05) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * np.cumsum(glide(0.22, 520, 140)) / SR)))
    rail = modes(r, 0.6, [f * x for x in (412, 688, 1130, 1790, 2640)], [0.16, 0.13, 0.09, 0.06, 0.04], [1.0, 0.8, 0.5, 0.35, 0.2])
    air = band_noise(r, 0.6, 180, 1400, 0.14, 0.004)
    return finish(place(0.85, (click(r, 0.006, 600), 0.0, 1.3), (tear, 0.001, 0.9), (sweep(0.4, 210 * f, 44, 0.1, 0.001, 0.035), 0.0, 1.2), (rail, 0.004, 0.2), (air, 0.03, 0.45), (crackle(r, 0.35, 260, 1500, 6000, 0.1), 0.08, 0.35)), 1.6, 90)


def cutter_shot(r, n):
    """雷射：光束點著的一下，燒灼聲跟著電流抖，馬上收掉；沒有往下滑的「啾」。"""
    s = 0.36
    t = t_axis(s)
    f = jitter(r, 1.0, 0.04)
    pulse = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 94 * f * t))
    body = np.minimum(1, t / 0.002) * np.exp(-t / 0.11)
    burn = highpass(r.standard_normal(len(t)), 1300, 2)
    burn = lowpass(burn, 5200, 2) * pulse * body
    core = lowpass(np.sign(np.sin(2 * np.pi * 188 * f * t)) + 0.6 * np.sign(np.sin(2 * np.pi * 283 * f * t)), 1900) * body
    return finish(place(0.44, (click(r, 0.004, 900), 0.0, 1.0), (burn, 0.0, 0.5), (core, 0.0, 0.42), (sweep(0.12, 150, 70, 0.035), 0.0, 0.7), (relay(r, 0.8), 0.3, 0.12)), 1.0, 60)


def cell_out(r, n):
    """能量匣退出：卡榫解開，殘壓洩掉，匣子滑出來。"""
    vent = band_noise(r, 0.2, 1200, 5200, 0.05, 0.004)
    rub = band_noise(r, 0.12, 500, 2400, 0.06, 0.03)
    return finish(place(0.36, (clunk(r, 0.75), 0.0, 1.0), (vent, 0.03, 0.4), (rub, 0.14, 0.35), (relay(r), 0.25, 0.35)), 0.3, 25)


def cell_in(r, n):
    """能量匣推入：滑進去，卡到底，接點通電嗡一下。"""
    rub = band_noise(r, 0.07, 500, 2400, 0.06, 0.015)
    t = t_axis(0.2)
    hum = lowpass(np.sign(np.sin(2 * np.pi * 120 * t)), 1300) * np.minimum(1, t / 0.008) * np.exp(-t / 0.05)
    return finish(place(0.34, (relay(r, 1.1), 0.0, 0.4), (rub, 0.0, 0.4), (clunk(r, 0.9), 0.055, 1.2), (hum, 0.075, 0.2), (crackle(r, 0.04, 700, 2000, 7000, 0.015), 0.07, 0.35)), 0.3, 30)


def cell_charge(r, n):
    """能量匣充滿：電容往上充，到頂時接點扣上。"""
    s = 0.3
    w = whine(s, glide(s, 230, 920, 0.8), [1.0, 0.45, 0.3, 0.12]) * np.linspace(0.25, 1.0, int(s * SR))
    w[-int(0.01 * SR):] *= np.linspace(1, 0, int(0.01 * SR))
    return finish(place(0.4, (relay(r), 0.0, 0.75), (w, 0.0, 0.33), (relay(r, 0.9), s, 1.0)), 0.3, 15)


def dead_trigger(r, n):
    """沒電：扳機的接點扣到底，繼電器跳一下又放開，沒有電流。"""
    return finish(place(0.15, (relay(r, 1.15), 0.0, 1.0), (relay(r, 0.8), jitter(r, 0.062, 0.12), 0.5)), 0.0, 10)


def energy_wake(r, n):
    """拿出能量武器：機匣扣好，線圈低低地醒過來。"""
    s = 0.36
    t = t_axis(s)
    w = whine(s, glide(s, 85, 150, 0.5), [1.0, 0.8, 0.6, 0.4, 0.3, 0.2], 0.03) * np.exp(-t / 0.14)
    return finish(place(0.42, (clunk(r, 0.85), 0.0, 1.0), (w, 0.03, 0.4), (relay(r), 0.11, 0.35)), 0.3, 50)


# ---- 近戰武器的動力層（疊在錄音上用）；揮砍聲在出手那一刻播，所以頂點都在 40 毫秒內 ----

def passing(s: float, top: float, tail: float) -> np.ndarray:
    """東西從面前掃過去的音量：很快到頂，再收掉。"""
    t = t_axis(s)
    return np.minimum(1.0, t / top) ** 1.5 * np.exp(-np.maximum(0.0, t - top) / tail)


def heat_sweep(r, n):
    """熱能刀掃過：被烤熱的空氣翻動，帶一點火星。後兩個是重斬，更低更長。"""
    heavy = n >= 2
    s = 0.46 if heavy else 0.3
    air = band_noise(r, s, 320 if heavy else 450, 2100 if heavy else 2800, 9.0) * (0.7 + 0.3 * lowpass(r.standard_normal(int(s * SR)), 45) * 8)
    return finish(place(s, (air * passing(s, 0.035, 0.12 if heavy else 0.075), 0.0, 1.0), (crackle(r, s, 160, 1800, 6000, 0.12), 0.02, 0.18)), 0.4, 60)


def arc_sweep(r, n):
    """離子戟掃過：電弧跟著 120 Hz 抖，掃到面前最亮。後兩個是重斬，頂點炸一下。"""
    heavy = n >= 2
    s = 0.5 if heavy else 0.3
    t = t_axis(s)
    arc = crackle(r, s, 2200, 700, 4800, 9.0) * (0.5 + 0.5 * (np.sin(2 * np.pi * 120 * t) > 0)) * passing(s, 0.04, 0.1 if heavy else 0.06)
    buzz = lowpass(np.sign(np.sin(2 * np.pi * jitter(r, 118, 0.05) * t)), 1100) * passing(s, 0.04, 0.12 if heavy else 0.07)
    parts = [(arc, 0.0, 0.9), (buzz, 0.0, 0.4)]
    if heavy:
        parts += [(click(r, 0.006, 700), 0.03, 0.9), (sweep(0.25, 130, 55, 0.07), 0.03, 0.9)]
    return finish(place(s, *parts), 0.6, 60)


def oil_ram(r, n):
    """液壓推動：閥門打開，油壓把錘頭推出去。後兩個是重招，更低更長。"""
    heavy = n >= 2
    s = 0.5 if heavy else 0.34
    oil = band_noise(r, s, 130, 950, 9.0) * passing(s, 0.03, 0.14 if heavy else 0.09)
    return finish(place(s, (clunk(r, 0.7 if heavy else 0.85), 0.0, 0.7), (oil, 0.0, 1.0), (sweep(s, 88 if heavy else 105, 44, 0.16 if heavy else 0.1, 0.01), 0.0, 1.0),
                        (band_noise(r, 0.12, 1400, 4200, 0.03, 0.004), s * 0.45, 0.16)), 0.5, 60)


def line_snap(r, n):
    """單分子線甩到底：線尾超過音速的一下脆響，後面跟著很短的街道回聲。"""
    crack = band_noise(r, 0.05, 900, 6000, 0.006, 0.0002) + 0.6 * click(r, 0.05, 1500)
    return finish(place(0.2, (crack, 0.0, 1.0), (lowpass(crack, 2600), 0.038, 0.22), (lowpass(crack, 1600), 0.081, 0.12)), 0.8, 40)


LOOPS = {"lamp_loop": lamp_loop, "neon_loop": neon_loop, "rotor_loop": rotor_loop, "blade_loop": blade_loop,
         "dagger_loop": dagger_loop, "glaive_loop": glaive_loop, "maul_loop": maul_loop, "whip_loop": whip_loop}
def ricochet(r, n):
    """跳彈：彈頭擦過硬物的一下脆響，變形的彈頭翻滾著飛走，嗡鳴一路往下掉。"""
    s = 0.34 + 0.03 * n
    t = t_axis(s)
    f = 900 + (2300 + 260 * n) * np.exp(-t / (0.16 + 0.02 * n))
    tumble = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(np.linspace(62 + 7 * n, 34, len(t))) / SR)
    whirr = (np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.35 * np.sin(2 * np.pi * np.cumsum(f * 2.03) / SR)) * tumble * np.exp(-t / 0.13)
    air = band_noise(r, s, 1200, 5000, 7.0) * tumble * np.exp(-t / 0.1)
    return finish(place(s, (click(r, 0.004, 1500), 0.0, 1.0), (whirr, 0.004, 0.34), (air, 0.004, 0.16)), 0.4, 60)


def power_drop(r, n):
    """機體斷電：接點跳開，馬達的轉速往下掉，帶著鐵殼一起抖到停。"""
    s = 0.6 + 0.05 * n
    t = t_axis(s)
    f = 70 + (330 + 45 * n) * np.exp(-t / 0.17)
    spin = whine(s, f, (1.0, 0.6, 0.45, 0.25)) * np.exp(-t / 0.24) * (0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(np.linspace(34, 9, len(t))) / SR))
    return finish(place(s, (relay(r), 0.0, 0.9), (spin, 0.004, 0.6), (crackle(r, s, 45, 1500, 5000, 0.2), 0.02, 0.2)), 0.8, 90)


SWEEPS = {"heat_sweep", "arc_sweep", "oil_ram"}  # 從面前掃過去的聲音：頂點在 40 毫秒內，不是一碰就響
# 名稱 → (變體數, 函式, 素材分類)
RECIPES = {**{k: (1, f, "ELC") for k, f in LOOPS.items()}, "rotor_loop": (1, rotor_loop, "MEC"), "maul_loop": (1, maul_loop, "MEC"),
           "servo_charge": (3, servo_charge, "MEC"), "barrel_pass": (4, barrel_pass, "MEC"), "panel_switch": (3, panel_switch, "MEC"),
           "lock_charge": (3, lock_charge, "ELC"), "sensor_beep": (3, sensor_beep, "ELC"),
           "two_tone_alarm": (1, two_tone_alarm, "ELC"), "shock": (4, shock, "ELC"), "gas_ignite": (3, gas_ignite, "ELC"),
           "body_overclock": (1, body_overclock, "ELC"), "relay_ready": (2, relay_ready, "ELC"), "breaker_off": (1, breaker_off, "ELC"),
           "breaker_on": (1, breaker_on, "ELC"), "pulse_wave": (2, pulse_wave, "ELC"), "pay_phone_key": (3, pay_phone_key, "ELC"),
           "handset_murmur": (2, handset_murmur, "ELC"), "rail_shot": (3, rail_shot, "ELC"), "cutter_shot": (4, cutter_shot, "ELC"),
           "cell_out": (2, cell_out, "RLD"), "cell_in": (2, cell_in, "RLD"), "cell_charge": (2, cell_charge, "RLD"),
           "dead_trigger": (3, dead_trigger, "RLD"), "energy_wake": (2, energy_wake, "RLD"),
           "heat_sweep": (4, heat_sweep, "MLE"), "arc_sweep": (4, arc_sweep, "MLE"), "oil_ram": (4, oil_ram, "MLE"), "line_snap": (3, line_snap, "MLE"),
           "ricochet": (4, ricochet, "IMP"), "power_drop": (3, power_drop, "MEC")}


def render(name: str, n: int) -> np.ndarray:
    x = RECIPES[name][1](base.rng_for("devices:" + name, n), n)
    # 迴圈不能淡出，只對齊峰值；其他的在配方裡已經收尾。
    return x / np.max(np.abs(x)) * 10 ** (-1.0 / 20.0) if name in LOOPS else x


def build(out: Path, only: list[str] | None = None) -> list[Path]:
    out.mkdir(parents=True, exist_ok=True)
    written = []
    for name, (count, _, _) in RECIPES.items():
        if only and name not in only:
            continue
        for n in range(count):
            path = out / base.file_name(name, n)
            base.write_wav(path, render(name, n))
            written.append(path)
    return written


def register() -> int:
    """登記進素材目錄（編號只增不改）。"""
    import json
    from clip_tool import dump_catalog
    doc = json.loads(base.CATALOG.read_text(encoding="utf-8"))
    assets = doc["assets"]
    known = {(a["pack"], a["file"]) for a in assets.values()}
    added = 0
    for name, (count, fn, prefix) in RECIPES.items():
        for n in range(count):
            file = base.file_name(name, n)
            if (PACK, file) in known:
                continue
            number = max(int(i.split("-")[1]) for i in assets if i.startswith(prefix + "-")) + 1
            assets[f"{prefix}-{number:04d}"] = {"pack": PACK, "file": file, "dur": round(len(render(name, n)) / SR, 2),
                                                "desc": "程式合成：" + fn.__doc__.strip().splitlines()[0]}
            added += 1
    if added:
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
        for name, (count, fn, _) in RECIPES.items():
            print(f"{name:16s} x{count}  {fn.__doc__.strip().splitlines()[0]}")
        return 0
    print(f"寫入 {len(build(args.out, args.only))} 個檔到 {args.out}")
    if args.register:
        print(f"素材目錄新登記 {register()} 個")
    return 0


if __name__ == "__main__":
    sys.exit(main())
