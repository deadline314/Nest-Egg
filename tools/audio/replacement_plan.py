"""全面更換音效的盤點與進度（NE-576）：每個音效位置原本用什麼、哪裡不合適、打算怎麼換、換完量到什麼。

資料在 assets_src/audio/replacement.json（判斷是人寫的，量測由工具填），文件 design/16-audio/REPLACEMENT.md 由這裡產生，不要手改。

用法：
  python tools/audio/replacement_plan.py build                產生文件
  python tools/audio/replacement_plan.py measure <音效 id>…    換好之後：量現在的聲音，填進「換成」
  python tools/audio/replacement_plan.py check                 檢查：每個位置都有紀錄、換過的寫了理由與比過的素材、量測和現在的檔案一致
"""
from __future__ import annotations

import hashlib
import json
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "assets_src" / "audio" / "replacement.json"
DOC = ROOT / "design" / "16-audio" / "REPLACEMENT.md"
DOMAINS = [("WPN", "武器"), ("HIT", "命中"), ("CHR", "角色"), ("MOV", "移動"), ("ENV", "機關"), ("UIS", "介面"), ("AMB", "環境音")]
MIN_COMPARED = 3


def read(path: str) -> dict:
    return json.loads((ROOT / path).read_text(encoding="utf-8"))


def measure_file(path: Path) -> tuple[float, float, float, float]:
    """長度（秒）、最大瞬時響度（LUFS-M）、頻譜重心（Hz）、到達三成峰值的時間（毫秒）；一次 ffmpeg 解碼加量測。"""
    graph = f"[0:a]aformat=channel_layouts=mono,aresample={lib.SR},asplit[a][b];[b]adelay=500,apad=pad_dur=0.5,ebur128[c]"
    run = subprocess.run(["ffmpeg", "-nostats", "-v", "info", "-i", str(path), "-filter_complex", graph,
                          "-map", "[a]", "-f", "f32le", "-", "-map", "[c]", "-f", "null", "-"], capture_output=True)
    x = np.frombuffer(run.stdout, dtype=np.float32)
    if run.returncode != 0 or not len(x):
        raise SystemExit(f"讀不了 {path}：{run.stderr.decode('utf-8', 'replace')[-300:]}")
    loud = [float(v) for v in re.findall(r"M:\s*(-?\d+(?:\.\d+)?)", run.stderr.decode("utf-8", "replace"))]
    power = np.abs(np.fft.rfft(x)) ** 2
    hz = np.fft.rfftfreq(len(x), 1 / lib.SR)
    peak = np.abs(x).max()
    return len(x) / lib.SR, max(loud or [-70.0]), float((power * hz).sum() / (power.sum() + 1e-12)), float(np.argmax(np.abs(x) > peak * 0.3)) / lib.SR * 1000


class Plan:
    def __init__(self) -> None:
        self.slots = [s for s in read("data/audio/slots.json")["slots"] if s["kind"] != "music"]
        self.bank = read("data/audio/sound_bank.json")["sounds"]
        self.assets = read("assets_src/audio/catalog.json")["assets"]
        self.data = json.loads(DATA.read_text(encoding="utf-8")) if DATA.exists() else {"_說明": "見 tools/audio/replacement_plan.py", "slots": {}}
        self.entries = self.data["slots"]

    def files(self, slot: dict) -> list[Path]:
        return [ROOT / f.replace("res://", "") for f in self.bank[slot["target"]]["files"]]

    def snapshot(self, slots: list[dict]) -> dict[str, dict]:
        """每個位置現在的素材與量測（多個變體取平均，起音取最慢的）。"""
        paths = sorted({p for s in slots for p in self.files(s)})
        with ThreadPoolExecutor(8) as pool:
            values = dict(zip(paths, pool.map(measure_file, paths)))
        out = {}
        for slot in slots:
            rows = [values[p] for p in self.files(slot)]
            mean = np.mean(rows, axis=0)
            out[slot["id"]] = {"assets": slot["current"], "files": len(rows), "sec": round(float(mean[0]), 2), "lufs": round(float(mean[1]), 1),
                               "hz": int(round(mean[2])), "onset_ms": int(round(max(r[3] for r in rows))), "md5": self.digest(slot)}
        return out

    def digest(self, slot: dict) -> str:
        return hashlib.md5(b"".join(p.read_bytes() for p in self.files(slot))).hexdigest()[:12]

    def save(self) -> None:
        self.data["slots"] = dict(sorted(self.entries.items()))
        DATA.write_text(json.dumps(self.data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")

    def source(self, asset_id: str) -> str:
        asset = self.assets.get(asset_id, {})
        origin = self.assets.get(asset.get("parent", ""), asset)
        name = origin.get("desc") or Path(origin.get("file", "")).stem
        name = re.split(r"[（(：,\[]", name.removeprefix("程式合成："))[0].strip()[:36].replace("|", "／")
        return f"{asset_id} {name}".strip()

    def used(self, state: dict) -> str:
        names = list(dict.fromkeys(self.source(a) for a in state["assets"]))
        more = f"，另 {len(names) - 2} 個" if len(names) > 2 else ""
        return f"{'、'.join(names[:2])}{more}<br>{state['files']} 個，{state['sec']} 秒，{state['lufs']} LUFS，{state['hz']} Hz，起音 {state['onset_ms']} 毫秒"

    def document(self) -> str:
        done = sum("after" in e or "kept" in e for e in self.entries.values())
        lines = ["# 全面更換音效：盤點與進度（NE-576）", "",
                 "由 `python tools/audio/replacement_plan.py build` 產生，不要手改；判斷寫在 `assets_src/audio/replacement.json`。", "",
                 f"213 個音效位置，已處理 {done} 個。22 個音樂位置不在這次範圍。" if len(self.slots) == 213 else f"{len(self.slots)} 個音效位置，已處理 {done} 個。", "",
                 "「不合適的地方」依素材來源、遊戲裡的動作和量測寫成，沒有人聽過，聽感以使用者在實驗室的標記為準。",
                 "響度是最大瞬時響度（LUFS-M），量的是音檔本身；頻率是頻譜重心；起音是到達三成峰值的時間，多個變體取最慢的。", ""]
        for code, title in DOMAINS:
            slots = [s for s in self.slots if s["domain"] == code]
            lines += [f"## {title}（{len(slots)}）", "", "| 位置 | 遊戲裡的動作 | 原本 | 不合適的地方 | 要換成 | 結果 |", "|---|---|---|---|---|---|"]
            for slot in slots:
                entry = self.entries[slot["id"]]
                result = "未換"
                if "after" in entry:
                    result = f"{self.used(entry['after'])}<br>{entry['why']}（比過 {'、'.join(entry['compared'])}）"
                elif "kept" in entry:
                    result = f"保留原音：{entry['kept']}（比過 {'、'.join(entry['compared'])}）"
                lines.append(f"| {slot['id']} {slot['name']} | {slot['where']} | {self.used(entry['before']) if 'before' in entry else '（沒有聲音）'} | {entry['issue']} | {entry['plan']} | {result} |")
            lines.append("")
        return "\n".join(lines)

    def problems(self) -> list[str]:
        out = [f"{s['id']}：沒有盤點紀錄" for s in self.slots if s["id"] not in self.entries]
        for slot in self.slots:
            entry = self.entries.get(slot["id"])
            if entry is None:
                continue
            # 原本就沒有聲音的位置（new）沒有「原本」可記，但一定要做好才算有。
            needed = ("after", "issue", "plan") if entry.get("new") else ("before", "issue", "plan")
            out += [f"{slot['id']}：缺 {key}" for key in needed if not entry.get(key)]
            finished = "after" in entry or "kept" in entry
            if finished and len(entry.get("compared", [])) < MIN_COMPARED:
                out.append(f"{slot['id']}：比過的素材不到 {MIN_COMPARED} 個")
            if "after" in entry and not entry.get("why"):
                out.append(f"{slot['id']}：換了卻沒寫理由")
            state = entry.get("after") or entry.get("before") or {}
            if state.get("md5") != self.digest(slot):
                out.append(f"{slot['id']}：聲音已經變了，重跑 measure {slot['target']}")
        if not out and DOC.read_text(encoding="utf-8") != self.document():
            out.append("REPLACEMENT.md 不是最新的，重跑 build")
        return out


def main() -> int:
    if len(sys.argv) < 2 or sys.argv[1] not in ("build", "measure", "check"):
        print(__doc__)
        return 2
    plan = Plan()
    if sys.argv[1] == "check":
        problems = plan.problems()
        print("\n".join(problems) or f"{len(plan.slots)} 個位置的盤點都對得上")
        return 1 if problems else 0
    if sys.argv[1] == "measure":
        wanted = set(sys.argv[2:])
        chosen = [s for s in plan.slots if s["target"] in wanted]
        missing = wanted - {s["target"] for s in chosen}
        if missing or not chosen:
            raise SystemExit("不是音效位置：" + "、".join(sorted(missing)))
        for slot_id, state in plan.snapshot(chosen).items():
            plan.entries[slot_id]["after"] = state
        plan.save()
    DOC.write_text(plan.document(), encoding="utf-8", newline="\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
