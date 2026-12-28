"""畫好的動畫的聲音（ST-89、ST-99）：把音效庫的聲音照鏡頭時間混成一條，輸出 audio/film/<名字>.ogg。

鏡頭長度讀 data/films/<名字>.json，所以改了某一鏡的長度，後面的聲音會自己跟著移。
每支動畫的聲音表在 film_cues/<名字>.py：
  events() 每一列是 [鏡頭, 鏡頭裡第幾秒, 音效, 分貝, 左右（-1～1）, 低通 Hz 或 0, （只取前幾秒）]
  BEDS 是一直響的底 {音效: [[鏡頭, 鏡頭裡第幾秒, 分貝]…]}，兩點之間直線變化，頭尾之外沒有聲音；鏡頭名 end 是片尾
  MUSIC（可以不寫）每一列是 [鏡頭, 鏡頭裡第幾秒, 音樂檔, 分貝, （從曲子的第幾秒, 到第幾秒, （淡入幾秒，不寫是 3, 幾倍速）)]；有寫範圍的，到了那一秒一下子收掉。
    音樂檔在 assets_src/raw 的，先跑 fetch_audio.py --only 素材包
  LOUDEST 是最響那一刻的瞬時響度；改寫 GAIN 就固定整條的增益（分貝），換掉幾個動作聲時雨聲才不會跟著變大變小
用法（在專案根目錄）：python tools/audio/film_sound.py [名字，預設 opening] [--video 無聲影片 --out 配好音的影片]
"""
import argparse
import importlib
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

PEAK = 0.84


def low(x: np.ndarray, hz: float) -> np.ndarray:
    return signal.sosfilt(signal.butter(2, hz, "low", fs=lib.SR, output="sos"), x) if hz else x


def mix(film: dict, cues) -> tuple:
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

    for shot, second, name, db, pan, lowpass, *cut in cues.events():
        for sid, gain, delay, _pitch in level.layers(name, db):
            choice = files(sid)
            turn[sid] = turn.get(sid, -1) + 1
            x = lib.decode(Path(choice[turn[sid] % len(choice)].replace("res://", ""))) * lib.from_db(gain + level.bus_gain(sid, None)[0])
            if cut:
                x = x[:int(cut[0] * lib.SR)]
                tail = min(len(x), int(0.6 * cut[0] * lib.SR))
                x[len(x) - tail:] *= np.linspace(1.0, 0.0, tail)
            put(starts[shot] + second + delay, low(x, lowpass), pan)
    for shot, second, path, db, *part in getattr(cues, "MUSIC", []):
        first, last, rise, rate = (*part, *(0.0, 1e6, 3.0, 1.0)[len(part):])
        x = lib.change_rate(lib.decode(Path(path))[int(first * lib.SR):int(last * lib.SR)], rate)
        if part:      # 從曲子中間切出來的一段：頭慢慢進來，尾一下子收掉
            clock = np.arange(len(x)) / lib.SR
            x = x * np.clip(clock / max(rise, 0.005), 0.0, 1.0) * np.clip((len(x) / lib.SR - clock) / 0.12, 0.0, 1.0)
        x = x * lib.from_db(db + level.mix.get("Music", {}).get("volume_db", 0.0))
        fade = np.clip((starts["end"] - starts[shot] - second - np.arange(len(x)) / lib.SR) / 0.5 + 0.35, 0.35, 1.0)   # 片尾小聲一點，接遊戲裡的戰鬥曲
        put(starts[shot] + second, x * fade, 0.0)
    for sid, keys in cues.BEDS.items():
        x = lib.decode(Path(files(sid)[0].replace("res://", "")))
        times = [starts[shot] + second for shot, second, _ in keys]
        assert times == sorted(times), f"{sid} 的時間沒有照順序"
        begin, count = int(times[0] * lib.SR), int((times[-1] - times[0]) * lib.SR)
        clock = np.arange(count) / lib.SR + times[0]
        gain = lib.from_db(1.0) ** (np.interp(clock, times, [db for _, _, db in keys]) + float(level.bank[sid].get("volume_db", 0.0)) + level.bus_gain(sid, "Ambience")[0])
        looped = np.tile(x, (count + len(x)) // len(x) + 2)
        # 左右各取錄音的不同段，雨才有寬度。
        track[begin:begin + count] += np.stack([looped[:count], looped[len(x) // 3:len(x) // 3 + count]], 1) * gain[:, None]
    gain = getattr(cues, "GAIN", None)
    if gain is None:
        gain = cues.LOUDEST - momentary_max(track.mean(1).astype(np.float32))
        print(f"GAIN = {gain:.3f}")
    track *= lib.from_db(gain)
    knee, size = PEAK * 0.75, np.abs(track)
    track = np.where(size <= knee, track, np.sign(track) * (knee + (PEAK - knee) * np.tanh((size - knee) / (PEAK - knee))))
    return track.astype(np.float32), sorted(used), starts


def main() -> None:
    args = argparse.ArgumentParser()
    args.add_argument("name", nargs="?", default="opening")
    args.add_argument("--video")
    args.add_argument("--out")
    args = args.parse_args()
    film, out = Path(f"data/films/{args.name}.json"), Path(f"audio/film/{args.name}.ogg")
    shots = json.loads(film.read_text(encoding="utf-8"))
    track, used, starts = mix(shots, importlib.import_module(f"film_cues.{args.name}"))
    raw = ["ffmpeg", "-y", "-v", "error"] + (["-i", args.video] if args.video else []) + ["-f", "f32le", "-ar", str(lib.SR), "-ac", "2", "-i", "-"]
    if args.video:
        tail = ["-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", "-shortest", args.out]
    else:
        out.parent.mkdir(exist_ok=True)
        tail = ["-c:a", "libvorbis", "-q:a", "4", str(out)]
        text = film.read_text(encoding="utf-8")
        head, rest = text.split(' "bar":', 1)
        head = "\n".join(line for line in head.split("\n") if not line.startswith(' "sound_from"'))
        film.write_text(head + ' "sound_from": %s,\n "bar":' % json.dumps(used) + rest, encoding="utf-8", newline="\n")
    subprocess.run(raw + tail, input=track.tobytes(), check=True)
    mono = track.mean(1)
    for shot, at in starts.items():
        half = lib.SR // 2
        part = mono[int(at * lib.SR):]
        span = next((s["seconds"] for s in shots["shots"] if s["id"] == shot), 1.0)
        print(f"{shot:13}{at:6.1f}", " ".join("%d" % (20 * np.log10(np.sqrt(np.mean(part[i * half:(i + 1) * half] ** 2)) + 1e-6)) for i in range(int(span * 2))))


if __name__ == "__main__":
    main()
