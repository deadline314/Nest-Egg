"""過場舞台的資料模型：舞台、演員，以及背景、地面延伸、關卡擺設三種圖層（各章的舞台檔共用）。

擺設的大小讀自它的 PropData（data/environment/scene_props/<場景>/<id>.tres），乘上舞台的演員縮放，和關卡裡的比例一致。
"""
from __future__ import annotations

import re
import struct
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCENE_ART = "res://art/environment/scenes/%s.webp"
PROP_ART = "res://art/environment/scene_props/%s/%s.png"
PROP_DATA = ROOT / "data/environment/scene_props"
STAGE_DATA = ROOT / "data/cutscene/stages"
_SIZE = re.compile(r"^size\s*=\s*Vector2\(\s*([-\d.]+)\s*,\s*([-\d.]+)\s*\)", re.M)   # 行首：不要抓到 steam_wisp_size


def _res_path(path: str) -> Path:
    return ROOT / path.removeprefix("res://")


def _prop_file(scene: str, prop_id: str) -> Path:
    """擺設的資料檔；id 沒有場景名（crates_stack）的是共用擺設。"""
    folder = PROP_DATA / scene if "__" in prop_id else ROOT / "data/environment/props"
    return folder / f"{prop_id}.tres"


def prop_size(scene: str, prop_id: str) -> tuple[float, float]:
    """擺設的世界大小（PropData.size）；檔案缺了或格式不對就直接報錯，指出是哪個擺設。"""
    path = _prop_file(scene, prop_id)
    match = _SIZE.search(path.read_text(encoding="utf-8")) if path.exists() else None
    if not match:
        raise ValueError(f"讀不到擺設 {prop_id} 的大小（{path}）")
    return float(match.group(1)), float(match.group(2))


def png_width(path: Path) -> int:
    """PNG 貼圖的寬（讀檔頭的 IHDR，不依賴影像套件；CI 的劇本檢查沒有安裝 Pillow）。"""
    with path.open("rb") as handle:
        header = handle.read(24)
    if len(header) < 24 or header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        raise ValueError(f"{path} 不是有效的 PNG，讀不到寬度")
    return struct.unpack(">I", header[16:20])[0]


def standing_shot(floor: float, x: float, zoom: float) -> tuple[float, float, float]:
    """站著的人從頭到腳都在畫面裡的鏡頭（x, y, 縮放）：腳底落在對話框上緣（畫面 229.7，CutsceneChecker.FEET_MAX_SCREEN_Y 再留 3 像素）。"""
    return x, round(floor - 49.7 / zoom, 1), zoom


def background(scene: str, modulate: str | None = None) -> dict:
    layer = {"kind": "sprite", "path": SCENE_ART % scene, "pos": [-64, -36.0], "scale": 0.5, "filter": "linear", "source_width": 1536}
    if modulate:
        layer["modulate"] = modulate
    return layer


def floor_extension(scene: str, modulate: str | None = None, start_row: int | None = None) -> dict:
    """背景下緣再往下補一段地面（背景最下面 200 列上下翻轉，tools/assets/build_stage_floor_extension.py）：
    鏡頭要讓腳底在對話框之上，遠景常拍到背景圖底下，補上之後上下黑邊才等高。放在 background() 之後。
    start_row：背景最下面是一條平塗的帶子時，延伸圖從背景的這一列開始蓋（建圖時用同一個 --continue-from）。"""
    top = -36.0 + (432.0 if start_row is None else start_row * 0.5)
    layer = {"kind": "sprite", "path": f"res://art/environment/scenes/{scene}_floor_ext.png", "pos": [-64, top],
             "scale": 0.5, "filter": "linear", "source_width": 1536}
    if modulate:
        layer["modulate"] = modulate
    return layer


def prop_art(scene: str, prop_id: str) -> str:
    """擺設用的貼圖（PropData.texture）：同一張圖可以是好幾件擺設（街上和店裡的招牌）。沒寫就照 id 找。"""
    path = _prop_file(scene, prop_id)
    match = re.search(r'^texture = "([^"]+)"', path.read_text(encoding="utf-8"), re.M) if path.exists() else None
    return match[1] if match else PROP_ART % (scene, prop_id)


def prop_layer(scene: str, prop_id: str, x: float, floor: float, scale: float, *, front: bool = False, glow: bool = False,
               canvas: int | None = None) -> dict:
    """關卡擺設貼在舞台上：左緣 x、底邊落在 floor；縮放＝演員縮放 × 世界寬 ÷ 貼圖寬（StageFitAudit 依此核對）。
    canvas：貼圖換成更細的解析度之後，座標仍照原本的寬。"""
    width, height = prop_size(scene, prop_id)
    path = prop_art(scene, prop_id)
    tex_w = canvas or png_width(_res_path(path))
    layer = {"kind": "sprite", "path": path, "pos": [round(x, 1), round(floor - height * scale, 1)],
             "scale": round(scale * width / tex_w, 4), "filter": "linear", "source_width": tex_w}
    if glow:
        layer["glow"] = True
    if front:
        layer["depth"] = "front"
    return layer


@dataclass(frozen=True)
class Cast:
    """一位演員：id、骨架種類、位置、面向；可選姿勢要附上原因與支撐（劇本檢查要求每個非站姿都說清楚）。"""
    ident: str
    x: float
    facing: int
    kind: str = ""
    floor: float | None = None
    pose: str | None = None
    pose_reason: str | None = None
    pose_support: str | None = None
    scale: float | None = None   # 沒給就用舞台的演員縮放（同一舞台身高不同的人才另外給）
    ground: float | None = None  # 可走動的另一條地面線。坐姿起點另用 floor。
    layer: int | None = None     # 演員圖層組（數字大的在前）；沒給照登場順序
    seat_sag: float | None = None  # 坐姿的下沉（tools/seat_contact_scan --solve 量出，臀部落在座面上）
    breath: str | None = None      # 指定呼吸方式（art/rigs/body_model.json 的 breath.styles：tense、winded、hurt…）；沒給由姿勢與表情決定
    hands_still: bool = False      # True：說話時也不比手勢，只點頭（手上有事或很重的戲）


@dataclass(frozen=True)
class Stage:
    ident: str
    floor: float
    scale: float
    shot: tuple[float, float, float]
    layers: tuple[dict, ...]
    furniture: tuple[dict, ...] = ()
    floors: tuple[float, ...] = ()
    light_states: tuple[tuple[str, dict], ...] = ()  # 舞台燈光狀態（fx kind=lights 切換，NE-508）
    loop: str = ""  # 這個地方一直有的聲音（data/audio/prop_loops.json 的種類）

    def definition(self) -> dict:
        data = {"camera": {"pos": list(self.shot[:2]), "zoom": self.shot[2]}, "floor": self.floor,
                "layers": [dict(layer) for layer in self.layers]}
        if self.loop:
            data["loop"] = self.loop
        if self.light_states:
            data["light_states"] = {name: dict(state) for name, state in self.light_states}
        if self.floors:
            data["floors"] = list(self.floors)
        if self.furniture:
            data["furniture"] = [dict(item) for item in self.furniture]
        return data

    def frame(self, cast: tuple[Cast, ...], opening: bool = False) -> list[dict]:
        """段落開頭的舞台與演員；接續的段落只用很短的淡入，畫面不跳。"""
        from build_ch1_story import actor as stage_actor, stage as stage_scene   # 晚點才引入：第一章的產生器自己也用這裡的舞台

        x, y, zoom = self.shot
        steps = [stage_scene(self.ident, x=x, y=y, zoom=zoom, fade_in=0.8 if opening else 0.25, feet=self.floor)]
        for member in cast:
            kind = member.kind or member.ident
            ground = self.floor if member.floor is None else member.floor
            scale = self.scale if member.scale is None else member.scale
            step = stage_actor(member.ident, kind, member.x, ground, facing=member.facing, scale=scale,
                               speaker=kind, pose=member.pose, weapon="", pose_reason=member.pose_reason,
                               pose_support=member.pose_support)
            if member.ground is not None:
                step["ground"] = member.ground
            if member.layer is not None:
                step["layer"] = member.layer
            if member.seat_sag is not None:
                step["seat_sag"] = member.seat_sag
            if member.breath is not None:
                step["breath"] = member.breath
            if member.hands_still:
                step["hands_still"] = True
            steps.append(step)
        return steps
