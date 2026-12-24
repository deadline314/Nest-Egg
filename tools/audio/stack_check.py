"""很多聲音同時響會不會糊成一團或破音：照遊戲的規則離線混一段再量，不開遊戲（NE-628）。

照 autoload/sfx.gd 的規則：32 個發聲位、同一個音效 25 毫秒內不重播、滿了就搶優先級不高於自己而且最快播完的、
槍聲收尾（choke_ms）、聲音事件的發聲上限（limit）與壓低（duck）；匯流排音量與低通同 game_level.py；最後過 Master 限幅器（-1 dBFS）。
情境寫在 SCENES：每一列是 誰、聲音、呼叫端分貝、開槍時間。敵人開槍一律是 enemy.gd 的 -10。

用法：python tools/audio/stack_check.py [--wav 資料夾] [--selftest]
印出：同時幾個聲音、丟掉與被搶的次數、限幅器前的峰值、限幅器壓掉多少、整段最大瞬時響度，以及玩家槍聲比同時的其他聲音高多少。
"""
import json
import random
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402
from game_level import EVENTS, ROOT, GameLevel  # noqa: E402

VOICES, SAME_SOUND_GAP, CEILING_DB = 32, 0.025, -1.0
SECONDS = 8.0
MUSIC = "audio/music/%s.ogg"


class Desk:
    def __init__(self, seed: int = 7) -> None:
        self.level, self.rng, self.cache = GameLevel(), random.Random(seed), {}
        self.events = json.loads(EVENTS.read_text(encoding="utf-8"))["events"]
        self.voices: list[dict] = []  # 播過的全部；正在響的由 end 判斷
        self.last_sound, self.limits, self.turn, self.ducks = {}, {}, {}, []
        self.stats = {"played": 0, "too_close": 0, "dropped": 0, "stolen": 0, "player_cut": 0, "peak_voices": 0}

    def _load(self, sid: str, lowpass: float) -> np.ndarray:
        files = self.level.bank[sid]["files"]
        n = self.turn[sid] = (self.turn.get(sid, -1) + 1) % len(files)
        key = (files[n], lowpass)
        if key not in self.cache:
            x = lib.decode(ROOT / files[n].replace("res://", ""))
            self.cache[key] = lib.filter_band(x, lowpass=lowpass) if lowpass else x
        return self.cache[key]

    def _allowed(self, key: str, limit: dict | None, t: float) -> bool:
        if not limit:
            return True
        recent = [u for u in self.limits.get(key, []) if t - u < float(limit["window"])]
        self.limits[key] = recent + ([t] if len(recent) < int(limit["count"]) else [])
        return len(recent) < int(limit["count"])

    def play(self, t: float, name: str, db: float, who: str, bus: str | None = None) -> None:
        event = self.events.get(name)
        if event is None:
            return self._voice(t, name, db, 1.0 + self.rng.uniform(-0.06, 0.06), 0, who, bus)
        if not self._allowed(name, event.get("limit"), t):
            return
        if event.get("duck"):
            self.ducks.append((t, float(event["duck"]["db"]), float(event["duck"]["time"]), int(event.get("priority", 0))))
        for n, layer in enumerate(event["layers"]):
            if self._allowed(f"{name}:{n}", layer.get("limit"), t):
                spread, pitch = layer.get("volume_range", [0, 0]), layer.get("pitch", [1, 1])
                gain = db + float(event.get("volume_db", 0)) + float(layer.get("volume_db", 0)) + self.rng.uniform(*spread)
                self._voice(t + float(layer.get("delay", 0)), str(layer["sounds"][0]), gain, self.rng.uniform(*pitch), int(event.get("priority", 0)), who, bus)

    def _voice(self, t: float, sid: str, db: float, pitch: float, priority: int, who: str, bus: str | None) -> None:
        if t - self.last_sound.get(sid, -9.0) < SAME_SOUND_GAP:
            self.stats["too_close"] += 1
            return
        bus_db, lowpass = self.level.bus_gain(sid, bus)
        x = self._load(sid, lowpass)
        x = np.interp(np.arange(0, len(x), pitch), np.arange(len(x)), x)
        choke = float(self.level.bank[sid].get("choke_ms", 0) or 0) / 1000.0
        live = [v for v in self.voices if v["t"] <= t < v["end"]]
        if choke:
            for v in live:
                if v["sid"] == sid:
                    v["end"], v["fade"] = min(v["end"], t + choke), choke
        if len(live) >= VOICES:
            weaker = [v for v in live if v["priority"] <= priority]
            if not weaker:
                self.stats["dropped"] += 1
                return
            victim = min(weaker, key=lambda v: v["end"])
            left = victim["end"] - t
            victim["end"], victim["fade"] = t, 0.002
            self.stats["stolen"] += 1
            self.stats["player_cut"] += int(victim["who"] == "player" and left > 0.1)
            live.remove(victim)
        self.last_sound[sid] = t
        gain = db + float(self.level.bank[sid].get("volume_db", 0) or 0) + bus_db
        self.voices.append({"t": t, "end": t + len(x) / lib.SR, "x": x * lib.from_db(gain), "sid": sid, "priority": priority, "who": who, "fade": 0.0})
        self.stats["played"] += 1
        self.stats["peak_voices"] = max(self.stats["peak_voices"], len(live) + 1)

    def render(self, who: str | None = None) -> np.ndarray:
        out = np.zeros(int((SECONDS + 1.0) * lib.SR))
        for v in self.voices:
            if who is not None and v["who"] != who:
                continue
            start = int(v["t"] * lib.SR)
            x = v["x"][: max(0, min(int((v["end"] - v["t"]) * lib.SR), len(out) - start))].copy()
            fade = min(len(x), int(v["fade"] * lib.SR))
            if fade:
                x[-fade:] *= np.linspace(1.0, 0.0, fade)
            for t, db, hold, priority in self.ducks:
                if v["priority"] < priority and v["t"] < t + hold + 0.2 and t < v["end"]:
                    a, b, c = (np.clip(int((u - v["t"]) * lib.SR), 0, len(x)) for u in (t, t + hold, t + hold + 0.2))
                    x[a:b] *= lib.from_db(db)
                    x[b:c] *= np.geomspace(lib.from_db(db), 1.0, max(1, c - b))[: c - b] if c > b else 1.0
            out[start:start + len(x)] += x
        return out

    def bed(self, path: str, db: float) -> np.ndarray:
        x = lib.decode(ROOT / path)
        return np.tile(x, int(np.ceil((SECONDS + 1.0) * lib.SR / len(x))))[: int((SECONDS + 1.0) * lib.SR)] * lib.from_db(db)

    def ambience(self, sid: str, db: float) -> np.ndarray:
        entry = self.level.bank[sid]
        return self.bed(entry["files"][0].replace("res://", ""), db + float(entry.get("volume_db", 0)) + self.level.bus_gain(sid, "Ambience")[0])


def limiter(x: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """硬限幅：起音即時、100 毫秒放開（接近 AudioEffectHardLimiter 的預設）；回傳（結果, 每 1 毫秒壓掉的 dB）。"""
    n = lib.SR // 1000
    peak = np.abs(x[: len(x) // n * n]).reshape(-1, n).max(1)
    need = np.minimum(0.0, CEILING_DB - 20 * np.log10(peak + 1e-9))
    cut, now = np.zeros_like(need), 0.0
    for i, w in enumerate(need):
        now = cut[i] = min(w, now + 0.1)
    return x[: len(cut) * n] * 10.0 ** (np.repeat(cut, n) / 20.0), cut


def gunfight(desk: Desk, enemies: int, together: bool, player: str = "shot_smg", gap: float = 1 / 12) -> None:
    """enemies 個開槍的敵人：六成一般槍手（每 1.8 秒一發）、兩成連射精英（1.2 秒）、兩成重裝機槍（越射越快到每 0.08 秒）。together：全部同一刻開始。"""
    calls = []
    for n in range(enemies):
        first = 0.5 if together else desk.rng.uniform(0.3, 2.0)
        t = first
        while t < SECONDS:
            if n % 5 == 4:  # 重裝機槍：連射 2 秒、散熱 2.2 秒
                calls.append((t, "shot_enemy_heavy", -10.0, "enemy"))
                into = (t - first) % 4.2
                t = t + 0.34 - 0.13 * into if into < 1.95 else t - into + 4.2
            else:
                calls.append((t, "shot_enemy", -10.0, "enemy"))
                t += 1.2 if n % 5 == 3 else 1.8
    t = 1.0
    while t < SECONDS:
        calls += [(t, player, 0.0, "player"), (t + 0.12, "impact_bullet", -2.0, "hits"), (t + 0.12, desk.rng.choice(["mat_flesh", "mat_armor"]), -4.0, "hits")]
        t += gap if int(t * 1.2) % 3 else 0.6
    calls += [(u, "player_hurt", -2.0, "player_hurt") for u in (2.7, 4.6, 6.4)] + [(u, "kill_enemy", 0.0, "hits") for u in (3.4, 5.2, 7.0)]
    for t, name, db, who in sorted(calls):
        desk.play(round(t * 60) / 60, name, db, who)


SCENES = {
    "三個敵人": dict(enemies=3, together=False),
    "十個敵人，各開各的": dict(enemies=10, together=False),
    "十個敵人，同一刻開槍": dict(enemies=10, together=True),
}


def measure(name: str, wav: Path | None = None) -> dict:
    from ab_report import momentary_max
    desk = Desk()
    gunfight(desk, **SCENES[name])
    beds = desk.ambience("amb_rain", -6.0) + desk.ambience("amb_rain_heavy", -6.0) + desk.bed(MUSIC % "combat_alleys", desk.level.bus_gain("", "Music")[0])
    mix = desk.render() + beds
    out, cut = limiter(mix)
    others = desk.render("enemy") + beds
    gaps = []
    for v in desk.voices:  # 玩家每一槍的前 60 毫秒，比同一刻的敵人槍聲、雨、配樂高多少
        if v["who"] == "player":
            a, b = int(v["t"] * lib.SR), int((v["t"] + 0.06) * lib.SR)
            own = v["x"][: b - a]
            gaps.append(20 * np.log10(np.sqrt(np.mean(own ** 2)) / (np.sqrt(np.mean(others[a:b] ** 2)) + 1e-9)))
    if wav is not None:
        lib.encode_ogg(out.astype(np.float32), wav / f"stack_{list(SCENES).index(name)}.ogg")
    return desk.stats | {
        "peak_db": round(20 * np.log10(np.abs(mix).max()), 1),
        "limited_ms": int((cut < -0.1).sum()),
        "limited_max_db": round(float(cut.min()), 1),
        "lufs_m": round(momentary_max(out.astype(np.float32)), 1),
        "beds_lufs_m": round(momentary_max(beds.astype(np.float32)), 1),
        "player_over_rest_db": [round(float(np.percentile(gaps, p)), 1) for p in (10, 50)],
    }


def _selftest() -> None:
    desk = Desk()
    desk.play(0.0, "shot_enemy", -10.0, "enemy")
    desk.play(0.01, "shot_enemy", -10.0, "enemy")
    assert desk.stats["too_close"] == 1 and desk.stats["played"] == 1, "同一個音效 25 毫秒內只響一次"
    for n in range(VOICES + 8):
        desk.voices.append({"t": 0.0, "end": 5.0, "x": np.zeros(10), "sid": "x", "priority": 5, "who": "x", "fade": 0.0})
    desk.play(1.0, "shot_enemy", -10.0, "enemy")
    assert desk.stats["dropped"] == 1, "發聲位滿了又搶不到就丟掉"
    out, cut = limiter(np.full(lib.SR, 2.0))
    assert np.abs(out).max() <= lib.from_db(CEILING_DB) + 1e-6 and cut.min() < -6.0, "超過的要壓到 -1 dBFS"
    print("stack_check selftest ok")


def main() -> int:
    if "--selftest" in sys.argv:
        _selftest()
        return 0
    wav = Path(sys.argv[sys.argv.index("--wav") + 1]) if "--wav" in sys.argv else None
    for name in SCENES:
        print(name, json.dumps(measure(name, wav), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
