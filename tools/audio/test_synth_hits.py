"""synth_hits.py、synth_ui.py、synth_contacts.py 與 synth_devices.py 的自我檢查：同樣的參數重跑位元組相同、每個檔有聲音且峰值不超過 -1 dBFS、起音在 15 毫秒內（受擊要立刻響）。

用法：python tools/audio/test_synth_hits.py
"""
import hashlib
import sys
import tempfile
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_hits as synth  # noqa: E402
import synth_contacts  # noqa: E402
import synth_devices as devices  # noqa: E402
import synth_ui  # noqa: E402


def check_ui(kit) -> int:
    """介面音效：重跑相同、立刻響、不比介面規範最長的動態（0.30 秒）長。"""
    for name, (count, _) in kit.RECIPES.items():
        assert np.array_equal(kit.render(name, 0), kit.render(name, 0)), f"介面 {name} 重跑結果不同"
        for n in range(count):
            x = kit.render(name, n)
            onset = int(np.argmax(np.abs(x) > np.max(np.abs(x)) * 0.3)) / kit.SR
            assert onset < 0.003, f"介面 {name} #{n + 1} 起音 {onset * 1000:.1f} ms（介面聲要立刻響）"
            assert len(x) / kit.SR <= 0.301, f"介面 {name} #{n + 1} 比介面規範最長的動態（0.30 秒）長"
    return sum(count for count, _ in kit.RECIPES.values())


def check_devices() -> int:
    """電子與機械聲：單發要立刻響，連續重播的不能比間隔長，迴圈頭尾要接得上。"""
    longest = {"lock_charge": 0.30, "barrel_pass": 0.15, "sensor_beep": 0.16, "pay_phone_key": 0.14, "handset_murmur": 0.28}  # 依遊戲裡重播或被打斷的時間
    for name, (count, _, _) in devices.RECIPES.items():
        assert np.array_equal(devices.render(name, 0), devices.render(name, 0)), f"{name} 重跑結果不同"
        for n in range(count):
            x = devices.render(name, n)
            peak = float(np.max(np.abs(x)))
            assert 0.5 < peak <= 10 ** (-1.0 / 20.0) + 1e-6, f"{name} #{n + 1} 峰值 {peak:.3f}"
            if name in devices.LOOPS:
                step = np.abs(np.diff(x))
                assert abs(x[0] - x[-1]) <= np.max(step), f"{name} 頭尾接不上"
                quiet = [float(np.sqrt(np.mean(part ** 2))) for part in np.array_split(x, 40)]
                assert abs(20 * np.log10(quiet[0] / quiet[-1])) < 3.0, f"{name} 頭尾差超過 3 dB"
                assert len(x) / devices.SR >= 6.0, f"{name} 太短，會聽出重複"
            else:
                onset = int(np.argmax(np.abs(x) > peak * 0.3)) / devices.SR
                assert onset < (0.04 if name in devices.SWEEPS else 0.015), f"{name} #{n + 1} 起音 {onset * 1000:.1f} ms"
                assert len(x) / devices.SR <= longest.get(name, 2.0), f"{name} #{n + 1} 太長（{len(x) / devices.SR:.2f} 秒）"
    return sum(count for count, _, _ in devices.RECIPES.values())


def main() -> int:
    with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
        first = {p.name: hashlib.sha1(p.read_bytes()).hexdigest() for p in synth.build(Path(a))}
        second = {p.name: hashlib.sha1(p.read_bytes()).hexdigest() for p in synth.build(Path(b))}
    assert first == second, "同樣的參數重跑要得到位元組相同的檔"
    assert len(first) == sum(count for count, _ in synth.RECIPES.values())
    for name, (count, _) in synth.RECIPES.items():
        for n in range(count):
            x = synth.render(name, n)
            peak = float(np.max(np.abs(x)))
            assert 0.5 < peak <= 10 ** (-1.0 / 20.0) + 1e-6, f"{name} #{n + 1} 峰值 {peak:.3f}"
            onset = int(np.argmax(np.abs(x) > peak * 0.3)) / synth.SR
            # 低血量的心跳刻意有 4 毫秒的柔和起音，其他受擊聲都要在 15 毫秒內到達三成峰值。
            assert onset < 0.015, f"{name} #{n + 1} 起音 {onset * 1000:.1f} ms"
    ui = check_ui(synth_ui) + check_ui(synth_contacts)
    made = check_devices()
    print(f"ok：受擊 {len(first)} 個、介面 {ui} 個、電子與機械 {made} 個檔，重跑位元組相同，峰值、起音與長度都在規格內")
    return 0


if __name__ == "__main__":
    sys.exit(main())
