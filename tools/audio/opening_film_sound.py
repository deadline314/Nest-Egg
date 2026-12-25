"""開場動畫的聲音（ST-89）：把音效庫的聲音照鏡頭時間混成一條，輸出 audio/film/opening.ogg。

鏡頭長度讀 data/films/opening.json，所以改了某一鏡的長度，後面的聲音會自己跟著移；鏡頭裡面的秒數對的是 shot_*.gd。
用法（在專案根目錄）：python tools/audio/opening_film_sound.py [--video 無聲影片 --out 配好音的影片]
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402
from ab_report import momentary_max  # noqa: E402
from game_level import GameLevel  # noqa: E402

FILM = Path("data/films/opening.json")
OUT = Path("audio/film/opening.ogg")
LOUDEST = -17.0      # 最響的那一刻（槍聲、落水）的瞬時響度
PEAK = 0.84
STRIDE, STEP_TIME, START, STAND, SLOW = 108.0, 1.02, -250.0, 1140.0, 1.6   # shot_carry.gd、carry_rig.gd


def walk_landings() -> list:
    """灰衣人每一步踩進水裡的秒數；最後一步是慢慢放下去的，不算。"""
    steps = (STAND - START) / STRIDE
    until = steps * STEP_TIME - SLOW * 0.5
    return [k * STEP_TIME for k in range(1, int(steps)) if k * STEP_TIME <= until]


def events() -> list:
    """[鏡頭, 鏡頭裡第幾秒, 音效, 分貝, 左右（-1～1）, 低通 Hz 或 0, （只取前幾秒）]"""
    out = [["fall", 0.0, "film_fall", 0, 0, 0]]
    # 追逐：送件的人在鏡頭前，步子近；兩個收帳人在左後方。
    out += [["chase", 0.31 * k, "step_wet", -7 - 2 * (k % 2), 0.25, 0] for k in range(18)]
    out += [["chase", 0.26 * k + 0.06, "step_concrete", -15 - 3 * (k % 2), -0.6, 2600] for k in range(1, 21)]
    out += [["leap", 0.26 * k, "step_concrete", -13 + k, -0.4, 3500] for k in range(5)]
    out += [["leap", 0.06, "jump", -5, 0.0, 0], ["leap", 0.10, "brush_cloth", -4, 0.1, 0],
            ["leap", 1.15, "shot_enemy", 0, -0.35, 0], ["leap", 1.75, "shot_enemy", -1, -0.35, 0]]
    # 抓到牆邊，三次滑動，手放開。
    out += [["slip", 0.14, "janus_glass_slap", 5, 0, 0], ["slip", 0.14, "mat_wet", -2, 0, 0], ["slip", 0.92, "yong_glass_wipe", -3, 0, 0],
            ["slip", 1.70, "yong_glass_wipe", -1, 0, 0], ["slip", 2.32, "yong_glass_wipe", 1, 0, 0], ["slip", 2.60, "brush_cloth", -2, 0, 0]]
    out += [["sink", 0.0, "film_sink", 6, 0, 0]]
    out += [["sink", at, "low_health", db, 0, 700] for at, db in ((1.0, -4), (2.1, -5), (3.4, -8), (5.0, -12))]
    # 扛人：從左邊走進來。麵攤的人在他經過的時候停下筷子，過去了才接著吃。
    for k, at in enumerate(walk_landings()):
        x = START + STRIDE * at / STEP_TIME
        out.append(["carry", at, "film_wade_step", min(0, -10 + 2 * k), float(np.clip((x - 960.0) / 960.0, -0.8, 0.8)) * 0.7, 0])
    out += [["carry", at, "film_stall_bowl", 3, -0.45, 0] for at in (0.7, 2.2, 3.4, 9.6, 11.3, 12.7)]
    # 電話亭：燈管跳兩下才亮。
    out += [["booth", 1.05, "lamp_buzz", -8, 0, 0, 0.09], ["booth", 1.42, "lamp_buzz", -4, 0, 0, 0.12], ["booth", 1.60, "lamp_buzz", -5, 0, 0, 0.7], ["wake", 0.97, "film_gasp", 0, 0, 0],
            ["wake", 1.85, "radio_on", -2, 0.3, 3000]]
    out += [["slot", 0.35 + 2.35 / 9.0 * k, "film_print", 5, 0, 0] for k in range(9)]
    out += [["slot", 4.7, "foley_paper", -10, 0.1, 0], ["slot", 5.45, "yong_page_pick", 2, 0.1, 0]]
    out += [["stall", at, "film_stall_bowl", db, pan, 0] for at, db, pan in ((0.25, 4, -0.5), (2.9, 1, 0.5), (4.55, 3, -0.5), (6.75, 2, 0.4), (8.9, 3, -0.4))]
    out += [["drift", 3.85, "film_slip_lift", 4, 0.2, 0], ["pocket", 0.2, "yong_page_keep", 2, 0, 0]]
    # 屋頂的槍聲隔著一條巷子，悶而遠；她往上跳，片名出來時遠處有雷。
    out += [["up", 0.55, "shot_enemy", -5, 0, 1500], ["up", 0.92, "shot_enemy", -6, 0, 1500], ["up", 1.86, "jump", -2, -0.2, 0],
            ["up", 1.92, "brush_cloth", 0, -0.1, 0], ["up", 4.0, "thunder_far", 2, 0, 0]]
    return out


# 一直響的底：{音效: [[鏡頭, 鏡頭裡第幾秒, 分貝]…]}，兩點之間直線變化，第一點之前、最後一點之後沒有聲音。
BEDS = {
    "amb_rain": [["fall", 9.5, -50], ["fall", 12.0, -9], ["leap", 0.0, -9], ["leap", 0.7, -19], ["slip", 0.0, -14], ["slip", 3.2, -12], ["sink", 0.0, -14],
                 ["sink", 0.25, -60], ["sink", 7.4, -60], ["carry", 0.8, -14], ["carry", 12.4, -14], ["carry", 13.8, -34], ["booth", 0.9, -34], ["booth", 1.8, -24],
                 ["wake", 0.0, -34], ["wake", 0.3, -50], ["wake", 0.95, -50], ["wake", 2.6, -28], ["slot", 6.2, -28], ["stall", 0.4, -19], ["stall", 9.4, -17], ["drift", 1.0, -7],
                 ["read", 0.0, -8], ["read", 1.0, -11], ["receipt", 1.0, -14], ["receipt", 4.6, -14], ["pocket", 0.4, -8], ["up", 0.0, -8], ["up", 7.4, -8], ["end", 0.9, -50]],
    "amb_rain_canopy": [["carry", 0.0, -40], ["carry", 1.5, -4], ["carry", 6.0, 0], ["carry", 12.0, -4], ["carry", 13.8, -40], ["stall", -0.1, -40], ["stall", 0.5, 1], ["stall", 9.2, 0], ["drift", 0.4, -40]],
    "amb_rain_window": [["booth", 1.0, -40], ["booth", 2.6, -10], ["wake", 0.0, -14], ["wake", 0.3, -34], ["wake", 0.95, -40], ["wake", 1.4, -20], ["wake", 3.0, -5], ["slot", 6.0, -5], ["stall", 0.1, -40]],
    "prop_loop_neon": [["booth", 1.6, -40], ["booth", 1.7, -16], ["wake", 0.0, -20], ["wake", 0.9, -30], ["wake", 2.0, -19], ["slot", 5.8, -20], ["stall", 0.0, -40]],
    "ch2_radio_static": [["wake", 1.85, -30], ["wake", 2.0, -15], ["slot", 4.3, -18], ["slot", 4.8, -40]],
    "amb_wind": [["leap", 0.0, -40], ["leap", 0.6, -12], ["leap", 2.8, -8], ["slip", 0.2, -24], ["slip", 2.6, -18], ["slip", 3.3, -8], ["sink", 0.1, -50],
                 ["up", 1.8, -40], ["up", 2.3, -9], ["up", 4.0, -14], ["up", 7.4, -22], ["end", 0.9, -50]],
}


def low(x: np.ndarray, hz: float) -> np.ndarray:
    return signal.sosfilt(signal.butter(2, hz, "low", fs=lib.SR, output="sos"), x) if hz else x


def mix(film: dict) -> tuple:
    starts, at = {}, 0.0
    for shot in film["shots"]:
        starts[shot["id"]] = at
        at += shot["seconds"]
    starts["end"] = at
    level = GameLevel()
    track = np.zeros((int((at + 1.0) * lib.SR), 2), np.float64)
    used, turn = set(), {}

    def files(sid: str) -> list:
        used.update(level.bank[sid]["files"])
        return level.bank[sid]["files"]

    def put(second: float, x: np.ndarray, pan: float) -> None:
        begin = max(0, int(second * lib.SR))
        x = x[:len(track) - begin]
        side = (pan + 1.0) * np.pi / 4.0
        track[begin:begin + len(x)] += np.outer(x, [np.cos(side) * 2 ** 0.5, np.sin(side) * 2 ** 0.5])

    for shot, second, name, db, pan, lowpass, *cut in events():
        for sid, gain, delay, _pitch in level.layers(name, db):
            choice = files(sid)
            turn[sid] = turn.get(sid, -1) + 1
            x = lib.decode(Path(choice[turn[sid] % len(choice)].replace("res://", ""))) * lib.from_db(gain + level.bus_gain(sid, None)[0])
            if cut:
                x = x[:int(cut[0] * lib.SR)]
                tail = min(len(x), int(0.6 * cut[0] * lib.SR))
                x[len(x) - tail:] *= np.linspace(1.0, 0.0, tail)
            put(starts[shot] + second + delay, low(x, lowpass), pan)
    for sid, keys in BEDS.items():
        x = lib.decode(Path(files(sid)[0].replace("res://", "")))
        times = [starts[shot] + second for shot, second, _ in keys]
        assert times == sorted(times), f"{sid} 的時間沒有照順序"
        begin, count = int(times[0] * lib.SR), int((times[-1] - times[0]) * lib.SR)
        clock = np.arange(count) / lib.SR + times[0]
        gain = lib.from_db(1.0) ** (np.interp(clock, times, [db for _, _, db in keys]) + float(level.bank[sid].get("volume_db", 0.0)) + level.bus_gain(sid, "Ambience")[0])
        looped = np.tile(x, (count + len(x)) // len(x) + 2)
        # 左右各取錄音的不同段，雨才有寬度。
        track[begin:begin + count] += np.stack([looped[:count], looped[len(x) // 3:len(x) // 3 + count]], 1) * gain[:, None]
    track *= lib.from_db(LOUDEST - momentary_max(track.mean(1).astype(np.float32)))
    knee, size = PEAK * 0.75, np.abs(track)
    track = np.where(size <= knee, track, np.sign(track) * (knee + (PEAK - knee) * np.tanh((size - knee) / (PEAK - knee))))
    return track.astype(np.float32), sorted(used), starts


def main() -> None:
    args = argparse.ArgumentParser()
    args.add_argument("--video")
    args.add_argument("--out")
    args = args.parse_args()
    track, used, starts = mix(json.loads(FILM.read_text(encoding="utf-8")))
    raw = ["ffmpeg", "-y", "-v", "error"] + (["-i", args.video] if args.video else []) + ["-f", "f32le", "-ar", str(lib.SR), "-ac", "2", "-i", "-"]
    if args.video:
        tail = ["-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", "-shortest", args.out]
    else:
        OUT.parent.mkdir(exist_ok=True)
        tail = ["-c:a", "libvorbis", "-q:a", "4", str(OUT)]
        text = FILM.read_text(encoding="utf-8")
        head, rest = text.split(' "bar":', 1)
        head = "\n".join(line for line in head.split("\n") if not line.startswith(' "sound_from"'))
        FILM.write_text(head + ' "sound_from": %s,\n "bar":' % json.dumps(used) + rest, encoding="utf-8", newline="\n")
    subprocess.run(raw + tail, input=track.tobytes(), check=True)
    mono = track.mean(1)
    for shot, at in starts.items():
        half = lib.SR // 2
        part = mono[int(at * lib.SR):]
        span = next((s["seconds"] for s in json.loads(FILM.read_text(encoding="utf-8"))["shots"] if s["id"] == shot), 1.0)
        print(f"{shot:8}{at:6.1f}", " ".join("%d" % (20 * np.log10(np.sqrt(np.mean(part[i * half:(i + 1) * half] ** 2)) + 1e-6)) for i in range(int(span * 2))))


if __name__ == "__main__":
    main()
