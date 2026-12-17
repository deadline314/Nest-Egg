"""遊戲裡實際播出來的響度：拿兩個聲音比大小時一律用這個量，不要量音檔本身。

一個聲音在遊戲裡的音量 = 呼叫端給的音量（例如玩家腳步 -24～-14、敵人發現玩家 -6）
  + 聲音事件的 volume_db 與每一層的 volume_db（volume_range 取中間）
  + 音效庫的 volume_db
  + 匯流排（音效庫的 bus 欄位，沒寫走 SFX；mix.json 的匯流排音量與低通；設定裡各匯流排的預設音量，例如環境音 0.8）。
主音量對所有聲音一樣，不算。每一層取第一個變體，音高取範圍中間，依 delay 疊起來再量。

用法：python tools/audio/game_level.py 名稱[@呼叫端分貝][:匯流排] ...
  例：python tools/audio/game_level.py step_concrete@-14 alert_humanoid@-6 telegraph_melee prop_loop_ac@-18.5:Ambience
印出每一個的「最大瞬時響度」（EBU R128 M，400 毫秒窗，比較持續的聲音用）與「100 毫秒最大 RMS」（60 Hz 高通後，比較短促的聲音用）。
python tools/audio/game_level.py --selftest 跑內建檢查。
"""
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
BANK = ROOT / "data" / "audio" / "sound_bank.json"
EVENTS = ROOT / "data" / "feel" / "sound_events.json"
MIX = ROOT / "data" / "audio" / "mix.json"
# 與 autoload/settings.gd 的 AUDIO_BUSES 預設值一致（主音量不算）。
BUS_DEFAULTS = {"SFX": 1.0, "Ambience": 0.8, "Music": 0.7, "Voice": 0.6, "UI": 1.0}


def _load(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


class GameLevel:
    def __init__(self) -> None:
        self.bank = _load(BANK)["sounds"]
        events = _load(EVENTS)
        self.events = events.get("events", events)
        self.mix = _load(MIX).get("buses", {})

    def layers(self, name: str, call_db: float = 0.0) -> list:
        """名稱（事件或音效）→ [(音效 id, 總增益 dB 不含匯流排, 延遲秒, 音高)]。"""
        event = self.events.get(name)
        if isinstance(event, dict) and isinstance(event.get("layers"), list):
            base = call_db + float(event.get("volume_db", 0.0))
            out = []
            for layer in event["layers"]:
                spread = layer.get("volume_range", [0.0, 0.0])
                pitch = layer.get("pitch", [1.0, 1.0])
                sid = str(layer["sounds"][0])
                gain = base + float(layer.get("volume_db", 0.0)) + (float(spread[0]) + float(spread[1])) / 2.0
                out.append((sid, gain + float(self.bank[sid].get("volume_db", 0.0)), float(layer.get("delay", 0.0)), (float(pitch[0]) + float(pitch[1])) / 2.0))
            return out
        if name not in self.bank:
            raise KeyError(f"{name} 不是聲音事件也不在音效庫裡")
        return [(name, call_db + float(self.bank[name].get("volume_db", 0.0)), 0.0, 1.0)]

    def bus_gain(self, sid: str, bus: str | None) -> tuple[float, float]:
        """(匯流排增益 dB, 低通 Hz 或 0)。bus 為 None 時用音效庫的 bus 欄位。"""
        name = bus or str(self.bank.get(sid, {}).get("bus", "SFX"))
        db, lowpass = 0.0, 0.0
        while name in self.mix:
            entry = self.mix[name]
            db += float(entry.get("volume_db", 0.0))
            lowpass = lowpass or float(entry.get("lowpass_hz", 0.0))
            name = str(entry.get("send", "SFX"))
        return db + 20.0 * np.log10(BUS_DEFAULTS.get(name, 1.0)), lowpass

    def render(self, name: str, call_db: float = 0.0, bus: str | None = None) -> np.ndarray:
        parts = []
        for sid, gain, delay, pitch in self.layers(name, call_db):
            x = lib.decode(ROOT / self.bank[sid]["files"][0].replace("res://", ""))
            if abs(pitch - 1.0) > 1e-3:
                x = np.interp(np.arange(0, len(x), pitch), np.arange(len(x)), x)
            bus_db, lowpass = self.bus_gain(sid, bus)
            if lowpass > 0.0:
                from scipy import signal
                x = signal.sosfilt(signal.butter(2, lowpass, "low", fs=lib.SR, output="sos"), x)
            parts.append((int(delay * lib.SR), x * lib.from_db(gain + bus_db)))
        out = np.zeros(max(start + len(x) for start, x in parts))
        for start, x in parts:
            out[start:start + len(x)] += x
        return out.astype(np.float32)


def short_rms_max(x: np.ndarray, window: float = 0.1) -> float:
    """短窗最大 RMS；先過 60 Hz 高通（近似響度量測的 K 加權），免得聽不到的低頻隆隆聲把數字灌大。"""
    from scipy import signal
    x = signal.sosfilt(signal.butter(2, 60.0, "high", fs=lib.SR, output="sos"), x)
    n = max(1, int(window * lib.SR))
    if len(x) <= n:
        return 20.0 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-9)
    return max(20.0 * np.log10(np.sqrt(np.mean(x[i:i + n] ** 2)) + 1e-9) for i in range(0, len(x) - n, n // 2))


def measure(level: GameLevel, spec: str) -> dict:
    from ab_report import momentary_max
    bus = None
    if ":" in spec:
        spec, bus = spec.split(":", 1)
    name, call = (spec.split("@", 1) + ["0"])[:2]
    x = level.render(name, float(call), bus)
    return {"spec": spec + (":" + bus if bus else ""), "lufs_m": round(momentary_max(x), 1), "rms_100ms": round(short_rms_max(x), 1)}


def _selftest() -> None:
    level = GameLevel()
    some_event = next(k for k, v in level.events.items() if isinstance(v, dict) and v.get("layers"))
    first = level.events[some_event]["layers"][0]
    sid = str(first["sounds"][0])
    expected = float(first.get("volume_db", 0.0)) + float(level.bank[sid].get("volume_db", 0.0)) - 6.0
    spread = first.get("volume_range", [0.0, 0.0])
    expected += (float(spread[0]) + float(spread[1])) / 2.0
    assert abs(level.layers(some_event, -6.0)[0][1] - expected) < 1e-6, "事件的層增益、音效庫音量與呼叫端音量都要算進去"
    assert abs(level.bus_gain(sid, "Ambience")[0] - 20.0 * np.log10(0.8)) < 1e-6, "環境音匯流排預設 0.8"
    enemy = next((k for k, v in level.bank.items() if v.get("bus") == "SFXEnemy"), None)
    if enemy:
        assert level.bus_gain(enemy, None)[1] > 0.0, "敵人匯流排的低通要算進去"
    print("game_level selftest ok")


def main() -> int:
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return 1
    if args == ["--selftest"]:
        _selftest()
        return 0
    level = GameLevel()
    for spec in args:
        m = measure(level, spec)
        print(f"{m['spec']:<44} M {m['lufs_m']:>6.1f}   100ms RMS {m['rms_100ms']:>6.1f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
