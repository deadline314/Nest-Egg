"""synth_hits.py 的自我檢查：同樣的參數重跑位元組相同、每個檔有聲音且峰值不超過 -1 dBFS、起音在 15 毫秒內（受擊要立刻響）。

用法：python tools/audio/test_synth_hits.py
"""
import hashlib
import sys
import tempfile
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import synth_hits as synth  # noqa: E402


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
    print(f"ok：{len(first)} 個檔，重跑位元組相同，峰值與起音都在規格內")
    return 0


if __name__ == "__main__":
    sys.exit(main())
