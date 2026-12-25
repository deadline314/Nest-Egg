"""依 assets_src/audio/pipeline.json 把原始 CC0 素材加工成遊戲用的音訊檔（NE-155）。

用法：python tools/audio/build_audio.py [--only ID ...] [--force] [--check] [--report]
  --only    只重建指定的音效 id／曲目 id（後面一定要給 id，不給會報錯，避免誤變成全部重做）；其他 id 的原始檔不在也沒關係，
            授權登記與快取只更新這幾個 id，少掉的變體會刪檔
  --force   不看建置快取，全部重新編碼（預設來源、參數、工具都沒變的輸出會略過，檔案位元組完全不動）
  --adopt   指紋對得上的輸出檔，就算位元組和快取記的不同也直接採用、不重做（換電腦或編碼器版本後只差編碼雜訊時用，之後仍是增量）
  --check   只檢查（來源檔存在、授權已登記、輸出規格），不寫任何檔案
  --report  列出每個輸出的時長、峰值、有聲 RMS
  --scratch DIR  試做：輸出寫到 DIR（不動 audio/、音效庫與授權登記），用來試聽或比對參數
  --pipeline FILE  改用另一份加工清單（搭配 --scratch 試做新分類）
  --metadata-only  依加工清單與已登記的正式輸出修正曲名／授權包，不需要原始素材、不編碼音訊

輸出：
  audio/sfx/<id>_<nn>.ogg        音效：單聲道 44.1 kHz，有聲部分 RMS 對齊 target_db，峰值不超過 -1 dBFS
  audio/music/<id>.ogg           音樂：立體聲 44.1 kHz，整合響度對齊 target_lufs
  data/audio/sound_bank.json     音效庫：只更新 files／pack，保留已調整的 volume_db、pitch、note
  data/audio/music.json          曲目：只同步成功建置曲目的 title／pack，保留 cue、關卡對應與音量
  assets_src/audio/LICENSES.json 授權登記：只列實際用到的素材包與檔案

加工全部是確定性的，同樣的輸入重跑得到同樣的輸出；原始檔放 assets_src/raw/audio/（fetch_audio.py 下載）。

增量建置（NE-197）：assets_src/audio/build_cache.json 記錄每個輸出檔的「指紋」（來源檔內容、加工參數、片段／疊層／加速倍率、audio_lib.py 與 ENGINE_VERSION）
與輸出檔本身的雜湊。指紋沒變、輸出檔也沒被動過就不重做，沒更動的 .ogg 在版本控制裡完全不會出現差異。
改了本檔的加工邏輯（render_*、expand_variant、pad_with_twins）要把 ENGINE_VERSION 加 1，所有輸出才會重做。
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audio_lib as lib  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
AUDIO_SRC = ROOT / "assets_src" / "audio"
RAW = ROOT / "assets_src" / "raw" / "audio"
PIPELINE = AUDIO_SRC / "pipeline.json"
MANIFEST = AUDIO_SRC / "manifest.json"
LICENSES = AUDIO_SRC / "LICENSES.json"
CACHE = AUDIO_SRC / "build_cache.json"
ENGINE_VERSION = 1
BANK = ROOT / "data" / "audio" / "sound_bank.json"
MUSIC_DATA = ROOT / "data" / "audio" / "music.json"
SFX_DIR = ROOT / "audio" / "sfx"
MUSIC_DIR = ROOT / "audio" / "music"
SFX_RES = "res://audio/sfx/"
MUSIC_RES = "res://audio/music/"


def sync_music_metadata(pipeline: dict, sources: dict, track_ids=None) -> int:
    """Update provenance only; preserve cues, maps, file paths and user tuning."""
    music = load_json(MUSIC_DATA)
    changed = 0
    for track_id in (pipeline.get("music", {}) if track_ids is None else track_ids):
        item = pipeline["music"][track_id]
        track = music.get("tracks", {}).get(track_id)
        if track is None:
            continue
        meta = sources[item["pack"]]
        if track.get("pack") != item["pack"] or track.get("title") != meta["title"]:
            track.update(pack=item["pack"], title=meta["title"])
            changed += 1
    if changed:
        MUSIC_DATA.write_text(json.dumps(music, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return changed


def repair_registered_music_metadata(pipeline: dict, sources: dict) -> int:
    """Repair metadata without raw downloads or re-encoding; verify shipped provenance first."""
    registry = load_json(LICENSES)
    music = load_json(MUSIC_DATA)
    for track_id, item in pipeline.get("music", {}).items():
        track = music.get("tracks", {}).get(track_id)
        if track is None:
            continue
        pack = item["pack"]
        record = registry.get(pack, {})
        if (not str(record.get("license", "")).startswith("CC0")
                or track.get("file") != MUSIC_RES + track_id + ".ogg"
                or track["file"] not in record.get("outputs", [])
                or item["file"] not in record.get("files_used", [])
                or not (ROOT / track["file"].removeprefix("res://")).is_file()):
            raise BuildError(f"{track_id}: shipped output is not registered to {pack}/{item['file']}")
    return sync_music_metadata(pipeline, sources)

SFX_DEFAULT = {"mode": "whole", "max_len": 3.0, "target_db": -16.0, "fade_in_ms": 1.0, "fade_out_ms": 20.0,
               "gain_db": 0.0, "rate": 1.0, "single": True, "stereo": False, "quality": 4.0}
MUSIC_DEFAULT = {"target_lufs": -18.0, "peak_db": -1.5, "quality": 4.0, "fade_in_ms": 0.0, "fade_out_ms": 0.0,
                 "loop_blend_ms": 0.0, "start": 0.0, "end": None}


class BuildError(Exception):
    pass


class BuildCache:
    """輸出檔指紋快取：指紋與輸出檔雜湊都對得上才算「沒更動」。scratch／check／force 模式不讀快取。"""

    def __init__(self, path: Path, read: bool, write: bool, adopt: bool = False):
        self.path = path
        self.adopt = adopt
        self.read = read
        self.write = write
        self.outputs: dict = {}
        self._sources: dict = {}
        self._tool = hashlib.sha1(str(ENGINE_VERSION).encode() + Path(lib.__file__).read_bytes()).hexdigest()
        if (read or write) and path.is_file():
            try:
                self.outputs = json.loads(path.read_text(encoding="utf-8")).get("outputs", {})
            except (OSError, ValueError) as error:
                print(f"WARN  建置快取讀不了，視為全部要重做：{path.relative_to(ROOT)}（{error}）", file=sys.stderr)

    def source_digest(self, path: Path) -> str:
        key = str(path)
        if key not in self._sources:
            self._sources[key] = hashlib.sha1(path.read_bytes()).hexdigest()
        return self._sources[key]

    def fingerprint(self, payload: dict) -> str:
        text = json.dumps({"tool": self._tool, **payload}, sort_keys=True, default=lambda o: o.item() if hasattr(o, "item") else str(o))
        return hashlib.sha1(text.encode("utf-8")).hexdigest()

    def job_payload(self, job: dict, speed: float | None = None) -> dict:
        layers = [{"src": self.source_digest(layer["path"]), "spec": layer["spec"], "delay_ms": layer["delay_ms"], "segment": layer["segment"]} for layer in job["layers"]]
        return {"layers": layers, "spec": job["spec"], "speed": speed}

    def fresh(self, out_path: Path, fp: str) -> bool:
        if not self.read:
            return False
        entry = self.outputs.get(out_path.relative_to(ROOT).as_posix())
        if entry is None or entry.get("fp") != fp or not out_path.is_file():
            return False
        if self.adopt:
            self.record(out_path, fp)
            return True
        return entry.get("sha1") == hashlib.sha1(out_path.read_bytes()).hexdigest()

    def record(self, out_path: Path, fp: str) -> None:
        if self.write:
            self.outputs[out_path.relative_to(ROOT).as_posix()] = {"fp": fp, "sha1": hashlib.sha1(out_path.read_bytes()).hexdigest()}

    def prune(self, keep: set) -> None:
        for key in [k for k in self.outputs if k not in keep]:
            del self.outputs[key]

    def save(self) -> None:
        if self.write:
            self.path.write_text(json.dumps({"version": 1, "outputs": dict(sorted(self.outputs.items()))}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def clip_origins(files) -> list:
    """擷取片段（clip_tool.py）的原檔：{片段檔名: 原素材包／原檔／起訖}，授權登記用。"""
    clips_path = AUDIO_SRC / "clips.json"
    by_file = {f'{c["id"]}.wav': c for c in load_json(clips_path).get("clips", [])} if clips_path.exists() else {}
    return [{"file": f, "pack": by_file[f]["parent_pack"], "source_file": by_file[f]["parent_file"], "start": by_file[f]["start"], "end": by_file[f]["end"]}
            for f in sorted(files) if f in by_file]


def license_registry(manifest: dict, used: dict) -> dict:
    """授權登記：每個用到的素材包、檔案與輸出。"""
    registry = {}
    for pack, info in sorted(used.items()):
        meta = manifest[pack]
        registry[pack] = {"title": meta["title"], "author": meta["author"], "license": meta["license"],
                          "page": meta["page"], "files_used": sorted(set(info["files"])), "outputs": sorted(set(info["outputs"]))}
        origins = clip_origins(registry[pack]["files_used"]) if meta.get("local") else []
        if origins:  # 擷取的片段：授權沿用原檔，登記每個用到的片段衍生自哪個素材包與檔案
            registry[pack]["derived_from"] = origins
    return registry


def all_uses(pipeline: dict, bank: dict) -> dict:
    """不讀原始檔，從加工清單與音效庫推出每個素材包用到的檔案與輸出（--only 更新授權登記用）。
    變體和輸出檔依序對應；split 與補變體讓輸出比變體多時，多的那幾個算在來源裡（split 是該檔，補變體是第一個變體）。"""
    used: dict = {}

    def note(pack: str, file: str, output: str) -> None:
        entry = used.setdefault(pack, {"files": [], "outputs": []})
        entry["files"].append(file)
        entry["outputs"].append(output)

    for sound_id, item in pipeline.get("sfx", {}).items():
        variants = item["variants"]
        outputs = bank["sounds"].get(sound_id, {}).get("files", [])
        if any(v.get("split") for v in variants):
            split = [v for v in variants if v.get("split")]
            if len(variants) != len(split) or len({v["pack"] for v in split}) != 1:
                raise BuildError(f"{sound_id}：split 混了不同素材包，請跑不帶 --only 的完整建置來更新授權登記")
            for v in split:
                for output in outputs:
                    note(v["pack"], v["file"], output)
            continue
        for n, output in enumerate(outputs):
            variant = variants[n] if n < len(variants) else variants[0]
            for layer in variant.get("layers", [variant]):
                note(layer["pack"], layer["file"], output)
    for track_id, item in pipeline.get("music", {}).items():
        note(item["pack"], item["file"], f"{MUSIC_RES}{track_id}.ogg")
    return used


def stale_outputs(folder: Path, sound_ids, wanted: set) -> list[Path]:
    """指定音效 id 底下、這次沒有再產生的舊檔（變體變少或不再做加速版）。"""
    pattern = re.compile(r"(.+)_\d{2}(?:_x\d+)?\.ogg")
    return [p for p in sorted(folder.glob("*.ogg")) if p.name not in wanted and (m := pattern.fullmatch(p.name)) and m.group(1) in sound_ids]


def source_path(manifest_dirs: dict, pack: str, file: str) -> Path:
    if pack not in manifest_dirs:
        raise BuildError(f"素材包「{pack}」不在 manifest.json")
    path = RAW / manifest_dirs[pack] / file
    if not path.is_file():
        raise BuildError(f"找不到原始檔：{path.relative_to(ROOT)}（先執行 tools/audio/fetch_audio.py --only {pack}）")
    return path


def spec_for(pipeline: dict, category: str, variant: dict) -> dict:
    spec = dict(SFX_DEFAULT)
    spec.update(pipeline.get("defaults", {}).get("sfx", {}).get(category, {}))
    spec.update({k: v for k, v in variant.items() if k not in ("pack", "file")})
    return spec


def power_loop_blend(x: np.ndarray, blend_ms: float) -> np.ndarray:
    """等功率交叉淡化的迴圈（BG-127）：雨、風、機械聲這類像雜訊的錄音，用 lib.loop_blend 的等增益直線淡化，
    接縫中段的響度會掉 3 分貝，每一圈都聽得到一下變小聲；改用正弦／餘弦淡化，兩段不相關時響度不變。
    只有 loop_curve: "power" 的變體走這裡，其他輸出的指紋與位元組不變（所以不動 audio_lib.py）。"""
    n = min(int(lib.SR * blend_ms / 1000.0), len(x) // 3)
    if n < 2:
        return x
    angle = np.linspace(0.0, np.pi / 2.0, n, dtype=np.float32)
    fade_in, fade_out = np.sin(angle), np.cos(angle)
    if x.ndim > 1:
        fade_in, fade_out = fade_in[:, None], fade_out[:, None]
    head = x[:n] * fade_in + x[-n:] * fade_out
    return np.concatenate([head, x[n:-n]]).astype(np.float32)


def render_sfx(path: Path, spec: dict, segment: tuple[int, int] | None = None) -> np.ndarray:
    stereo = bool(spec["stereo"])
    x = lib.decode(path, mono=not stereo)
    if segment is not None:
        x = x[segment[0]:segment[1]]
    if "start" in spec or "end" in spec:
        first = int(float(spec.get("start", 0.0)) * lib.SR)
        last = int(float(spec["end"]) * lib.SR) if spec.get("end") is not None else len(x)
        x = x[first:last]
    if spec["mode"] == "shot":
        start, end = lib.find_shot(x, max_len=float(spec["max_len"]), single=bool(spec["single"]))
        x = x[start:end]
    elif spec["mode"] == "loop":
        x = lib.trim_silence(x, threshold_db=-60.0, tail_ms=0.0)
    elif spec["mode"] == "raw":
        pass  # 完全照 start／end／max_len 取，不修剪靜音（低頻轟隆聲的尾巴很小聲，修剪會被誤切）
    else:
        x = lib.trim_silence(x)
    max_samples = int(float(spec["max_len"]) * lib.SR)
    if len(x) > max_samples:
        x = x[:max_samples]
    x = lib.change_rate(x, float(spec["rate"]))
    if spec.get("lowpass") or spec.get("highpass"):
        x = lib.filter_band(x, lowpass=spec.get("lowpass"), highpass=spec.get("highpass"))
    if spec["mode"] == "loop":
        blend_ms = float(spec.get("loop_blend_ms", 400.0))
        x = power_loop_blend(x, blend_ms) if spec.get("loop_curve") == "power" else lib.loop_blend(x, blend_ms=blend_ms)
    else:
        x = lib.fade(x, fade_in_ms=float(spec["fade_in_ms"]), fade_out_ms=float(spec["fade_out_ms"]))
    if float(spec.get("drive_db", 0.0)) > 0.0:
        x = soften_peaks(x, float(spec["drive_db"]))
    x = lib.normalize_rms(x, float(spec["target_db"]) + float(spec["gain_db"]))
    return x


def expand_variant(dirs: dict, pipeline: dict, category: str, variant: dict) -> list[dict]:
    """把一個變體定義展開成實際要輸出的工作：split 會把一個檔案裡的每一發各自輸出一份；layers 把多個來源疊成一個音效。"""
    if "layers" in variant:
        layers = []
        for layer in variant["layers"]:
            merged = {**{k: v for k, v in variant.items() if k not in ("layers", "drive_db", "wrap_ms")}, **layer}  # 外層的 drive_db、wrap_ms 只作用在混好的結果
            merged.pop("delay_ms", None)
            layers.append({"path": source_path(dirs, layer["pack"], layer["file"]), "pack": layer["pack"], "file": layer["file"],
                           "spec": spec_for(pipeline, category, {**merged, "mode": layer.get("mode", variant.get("mode", "shot"))}),
                           "delay_ms": float(layer.get("delay_ms", 0.0)), "segment": None})
        top = spec_for(pipeline, category, {k: v for k, v in variant.items() if k != "layers"})
        return [{"layers": layers, "spec": top}]
    path = source_path(dirs, variant["pack"], variant["file"])
    spec = spec_for(pipeline, category, variant)
    if variant.get("split"):
        segments = lib.shot_segments(lib.decode(path), max_len=float(spec["max_len"]))
        if not segments:
            raise BuildError(f"{variant['file']} 找不到任何一發聲音")
        picked = segments[: int(variant["split"])]
        return [{"layers": [{"path": path, "pack": variant["pack"], "file": variant["file"], "spec": {**spec, "mode": "whole"}, "delay_ms": 0.0, "segment": seg}], "spec": spec} for seg in picked]
    return [{"layers": [{"path": path, "pack": variant["pack"], "file": variant["file"], "spec": spec, "delay_ms": 0.0, "segment": None}], "spec": spec}]


TWIN_RATES = (0.93, 1.07, 0.88, 1.13)


def pad_with_twins(jobs: list, minimum: int) -> list:
    """音效至少要有 minimum 個變體（連射才不會重複）：不夠時，把第一個變體改變音高（rate）複製幾份補上，聽起來是同一把武器的不同發。"""
    if not jobs or len(jobs) >= minimum:
        return jobs
    padded = list(jobs)
    for n in range(minimum - len(jobs)):
        factor = TWIN_RATES[n % len(TWIN_RATES)]
        layers = [{**layer, "spec": {**layer["spec"], "rate": float(layer["spec"]["rate"]) * factor}} for layer in jobs[0]["layers"]]
        padded.append({"layers": layers, "spec": jobs[0]["spec"]})
    return padded


def soften_peaks(x: np.ndarray, drive_db: float) -> np.ndarray:
    """壓平尖峰：近距離錄的槍聲與撞擊只有前一兩毫秒特別高，不壓的話響度上不去。drive_db 越大壓得越多。
    只有寫了 drive_db 的變體走這裡，其他輸出的指紋與位元組不變。"""
    peak = float(np.abs(x).max()) if len(x) else 0.0
    if peak <= 0.0:
        return x
    k = lib.from_db(drive_db)
    return (np.tanh(x / peak * k) / np.tanh(k)).astype(np.float32)


TIP_KNEE_DB = 2.0


def flatten_tips(x: np.ndarray, peak_db) -> np.ndarray:
    """只把高過 peak_db 的尖峰壓到 peak_db 以下，低於它 2 dB 的取樣一個都不動，也不調整響度（NE-668）。
    用在要保留原本聲音、但尖峰會讓主匯流排限幅器一直動作的槍聲。只有寫了 peak_db 的變體走這裡。"""
    if peak_db is None:
        return x
    top, knee = lib.from_db(float(peak_db)), lib.from_db(float(peak_db) - TIP_KNEE_DB)
    size = np.abs(x)
    return np.where(size > knee, np.sign(x) * (knee + (top - knee) * np.tanh((size - knee) / (top - knee))), x).astype(np.float32)


def render_job(job: dict) -> np.ndarray:
    mix, spec = mix_layers(job), job["spec"]
    if len(job["layers"]) == 1:  # 只有一層時，那一層已經處理過
        return mix
    wrap_ms, drive_db = float(spec.get("wrap_ms", 0.0)), float(spec.get("drive_db", 0.0))
    if wrap_ms <= 0.0 and drive_db <= 0.0:
        return mix
    if wrap_ms > 0.0:  # 幾段錄音接成一圈：混好之後才把尾巴疊回開頭
        mix = power_loop_blend(mix, wrap_ms)
    if drive_db > 0.0:
        mix = soften_peaks(mix, drive_db)
    return lib.normalize_rms(mix, float(spec["target_db"]) + float(spec["gain_db"]))


def mix_layers(job: dict) -> np.ndarray:
    parts = []
    for layer in job["layers"]:
        x = render_sfx(layer["path"], layer["spec"], layer["segment"])
        parts.append((x, int(layer["delay_ms"] * lib.SR / 1000.0), layer["spec"]))
    if len(parts) == 1:
        return parts[0][0]
    length = max(delay + len(x) for x, delay, _ in parts)
    channels = parts[0][0].ndim
    mix = np.zeros(length if channels == 1 else (length, 2), dtype=np.float32)
    for x, delay, _ in parts:
        mix[delay:delay + len(x)] += x
    spec = job["spec"]
    return lib.normalize_rms(mix, float(spec["target_db"]) + float(spec["gain_db"]))


def render_music(path: Path, spec: dict) -> np.ndarray:
    x = lib.decode(path, mono=False)
    first = int(float(spec["start"]) * lib.SR)
    last = int(float(spec["end"]) * lib.SR) if spec["end"] is not None else len(x)
    x = x[first:last]
    if float(spec["loop_blend_ms"]) > 0:
        x = lib.loop_blend(x, blend_ms=float(spec["loop_blend_ms"]))
    if spec.get("enter"):
        # 迴圈從 start 之後的第幾秒開始放：檔案的頭尾是連續的，接點移到曲子中間最像的地方。
        x = np.roll(x, -int(float(spec["enter"]) * lib.SR), axis=0)
    x = lib.fade(x, fade_in_ms=float(spec["fade_in_ms"]), fade_out_ms=float(spec["fade_out_ms"]))
    return lib.normalize_lufs(x, float(spec["target_lufs"]), float(spec["peak_db"]))


def describe(x: np.ndarray) -> str:
    peak = lib.db(float(np.max(np.abs(x)))) if len(x) else -120.0
    return f"{len(x) / lib.SR:6.2f}s  peak {peak:6.1f} dBFS  rms {lib.active_rms_db(x):6.1f} dB"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", nargs="*", default=None)
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--adopt", action="store_true")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--report", action="store_true")
    parser.add_argument("--scratch", type=Path)
    parser.add_argument("--pipeline", type=Path, default=PIPELINE)
    parser.add_argument("--metadata-only", action="store_true", help="只修正已登記正式曲目的曲名與授權包，不重建音訊")
    args = parser.parse_args()
    if args.only is not None and not args.only:
        parser.error("--only 後面要給至少一個音效或曲目 id（要全部重做就不要加 --only）")
    args.only = args.only or []
    global SFX_DIR, MUSIC_DIR
    if args.scratch:
        SFX_DIR, MUSIC_DIR = args.scratch / "sfx", args.scratch / "music"

    pipeline = load_json(args.pipeline)
    manifest = {p["id"]: p for p in load_json(MANIFEST)["packs"]}
    if args.metadata_only:
        if args.only or args.check or args.scratch or args.force or args.adopt or args.report:
            parser.error("--metadata-only 不能與建置選項合用")
        try:
            count = repair_registered_music_metadata(pipeline, manifest)
        except (BuildError, OSError, ValueError, KeyError) as error:
            print(f"FAIL  music metadata: {error}", file=sys.stderr)
            return 1
        print(f"音樂來源資料：修正 {count} 首，音訊與增量快取不變")
        return 0
    dirs = {pid: p["dir"] for pid, p in manifest.items()}
    bank = load_json(BANK)
    used: dict = {}
    failures = 0
    writes_outputs = not (args.check or args.scratch)
    cache = BuildCache(CACHE, read=writes_outputs and not args.force, write=writes_outputs, adopt=args.adopt)
    rebuilt = skipped = 0

    def note_use(pack: str, file: str, output: str) -> None:
        entry = used.setdefault(pack, {"files": [], "outputs": []})
        if file not in entry["files"]:
            entry["files"].append(file)
        entry["outputs"].append(output)

    wanted_sfx, wanted_music = set(), set()
    built_music = []
    for sound_id, item in pipeline.get("sfx", {}).items():
        if args.only and sound_id not in args.only:
            continue
        outputs, packs = [], []
        speeds = [float(s) for s in item.get("speeds", [])]  # 加速變體的倍率（音高不變）；沒寫就不做
        speed_outputs: dict = {str(s): [] for s in speeds}
        try:
            jobs = [job for variant in item["variants"] for job in expand_variant(dirs, pipeline, item.get("category", ""), variant)]
            jobs = pad_with_twins(jobs, int(item.get("min_variants", 0)))
        except (BuildError, OSError, ValueError) as error:
            failures += 1
            print(f"FAIL  {sound_id}: {error}", file=sys.stderr)
            continue
        for n, job in enumerate(jobs, start=1):
            out_name = f"{sound_id}_{n:02d}.ogg"
            wanted_sfx.add(out_name)
            try:
                for layer in job["layers"]:
                    note_use(layer["pack"], layer["file"], SFX_RES + out_name)
                    packs.append(layer["pack"])
                outputs.append(SFX_RES + out_name)
                speed_names = {speed: f"{sound_id}_{n:02d}_x{int(round(speed * 100))}.ogg" for speed in speeds}
                for speed, speed_name in speed_names.items():
                    wanted_sfx.add(speed_name)
                    speed_outputs[str(speed)].append(SFX_RES + speed_name)
                base_path = SFX_DIR / out_name
                base_fp = cache.fingerprint(cache.job_payload(job))
                speed_fps = {speed: cache.fingerprint(cache.job_payload(job, speed)) for speed in speed_names}
                stale_speeds = [speed for speed in speed_names if not cache.fresh(SFX_DIR / speed_names[speed], speed_fps[speed])]
                stale = not cache.fresh(base_path, base_fp) or bool(stale_speeds)
                if not stale and not args.report:
                    skipped += 1
                    continue
                x = render_job(job)  # 加速變體從沒壓過尖峰的這份做，寫檔前才壓
                if len(x) < int(0.02 * lib.SR):
                    raise BuildError("加工後短於 20 ms，請檢查 mode／start／end")
                if args.report:
                    print(f"{out_name:44} {describe(x)}")
                rebuilt += 1 if stale else 0
                skipped += 0 if stale else 1
                if not args.check and stale:
                    lib.encode_ogg(flatten_tips(x, job["spec"].get("peak_db")), base_path, quality=float(job["spec"]["quality"]))
                    cache.record(base_path, base_fp)
                for speed, speed_name in speed_names.items():
                    if speed not in stale_speeds and not args.report:
                        continue
                    # 時間伸縮後響度對回原速的響度，起音保留。
                    faster = flatten_tips(lib.normalize_rms(lib.time_stretch(x, speed), lib.active_rms_db(x)), job["spec"].get("peak_db"))
                    if not args.check and speed in stale_speeds:
                        lib.encode_ogg(faster, SFX_DIR / speed_name, quality=float(job["spec"]["quality"]))
                        cache.record(SFX_DIR / speed_name, speed_fps[speed])
                    if args.report:
                        print(f"{speed_name:44} {describe(faster)}")
            except (BuildError, OSError, ValueError) as error:
                failures += 1
                print(f"FAIL  {sound_id} #{n}: {error}", file=sys.stderr)
        if outputs:
            entry = bank["sounds"].get(sound_id, {})
            entry["files"] = outputs
            unique = sorted(set(packs))
            entry["pack"] = unique[0] if len(unique) == 1 else unique
            for key in ("volume_db", "pitch", "note", "choke_ms"):
                if key in item and key not in entry:
                    entry[key] = item[key]
            if speed_outputs and all(len(files) == len(outputs) for files in speed_outputs.values()):
                entry["speed_files"] = {key: files for key, files in sorted(speed_outputs.items(), key=lambda pair: float(pair[0]))}
            else:
                entry.pop("speed_files", None)
            if item.get("category") == "ambience" or item.get("loop"):
                entry["loop"] = True
            else:
                entry.pop("loop", None)
            bank["sounds"][sound_id] = entry

    for track_id, item in pipeline.get("music", {}).items():
        if args.only and track_id not in args.only:
            continue
        out_name = f"{track_id}.ogg"
        wanted_music.add(out_name)
        try:
            src = source_path(dirs, item["pack"], item["file"])
            spec = dict(MUSIC_DEFAULT)
            spec.update(pipeline.get("defaults", {}).get("music", {}))
            spec.update({k: v for k, v in item.items() if k not in ("pack", "file")})
            note_use(item["pack"], item["file"], MUSIC_RES + out_name)
            fp = cache.fingerprint({"src": cache.source_digest(src), "spec": spec})
            stale = not cache.fresh(MUSIC_DIR / out_name, fp)
            if not stale and not args.report:
                skipped += 1
                built_music.append(track_id)
                continue
            x = render_music(src, spec)
            rebuilt += 1 if stale else 0
            skipped += 0 if stale else 1
            if not args.check and stale:
                lib.encode_ogg(x, MUSIC_DIR / out_name, quality=float(spec["quality"]))
                cache.record(MUSIC_DIR / out_name, fp)
            if args.report:
                print(f"{out_name:44} {describe(x)}  {lib.measure_lufs(x):.1f} LUFS")
            built_music.append(track_id)
        except (BuildError, OSError, ValueError) as error:
            failures += 1
            print(f"FAIL  {track_id}: {error}", file=sys.stderr)

    persist = not args.check and not args.scratch
    if args.check or args.only or args.scratch:
        print(f"檢查完成，{failures} 個失敗" if args.check else f"已重建指定項目，{failures} 個失敗")
        if args.check:
            return 1 if failures else 0
        if persist and not failures:
            for path in stale_outputs(SFX_DIR, args.only, wanted_sfx):
                path.unlink()
                path.with_name(path.name + ".import").unlink(missing_ok=True)
                cache.outputs.pop(path.relative_to(ROOT).as_posix(), None)
                print(f"刪除舊輸出 {path.relative_to(ROOT)}")
    else:
        # 清掉不再被 pipeline 引用的舊輸出與音效庫項目。
        for folder, wanted in ((SFX_DIR, wanted_sfx), (MUSIC_DIR, wanted_music)):
            if folder.is_dir():
                for stale in folder.glob("*.ogg"):
                    if stale.name not in wanted:
                        stale.unlink()
                        (stale.parent / (stale.name + ".import")).unlink(missing_ok=True)
                        print(f"刪除舊輸出 {stale.relative_to(ROOT)}")
        cache.prune({(folder / name).relative_to(ROOT).as_posix() for folder, wanted in ((SFX_DIR, wanted_sfx), (MUSIC_DIR, wanted_music)) for name in wanted})
        for sound_id in list(bank["sounds"]):
            files = bank["sounds"][sound_id].get("files", [])
            if sound_id not in pipeline.get("sfx", {}) and files and all(str(f).startswith(SFX_RES) for f in files):
                del bank["sounds"][sound_id]
                print(f"移除音效庫項目 {sound_id}（pipeline 已不再引用）")

    if persist:
        cache.save()
        BANK.write_text(json.dumps(bank, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        sync_music_metadata(pipeline, manifest, built_music)
        if not (args.only and failures):
            used = all_uses(pipeline, bank) if args.only else used
            LICENSES.write_text(json.dumps(license_registry(manifest, used), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    if not args.check:
        print(f"增量建置：重做 {rebuilt} 個、沒更動略過 {skipped} 個" + ("（--force）" if args.force else ""))
    print(f"完成：{len(wanted_sfx)} 個音效檔、{len(wanted_music)} 首曲目、{len(used)} 個素材包，{failures} 個失敗")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
