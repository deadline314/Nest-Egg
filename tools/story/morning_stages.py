"""早上版的過場舞台（BG-118）：沿用夜景舞台的格局、家具、物件與演員站位，只換背景畫、天色和畫裡暖燈的分量。

早上版的畫由 tools/assets/build_morning_stages.py 從夜景的畫推出來（窗外換成雨天的灰白天光）。
"""
SCENES = "res://art/environment/scenes/"
MORNING_ART = {
    "pawnshop_front.webp": "pawnshop_front_morning.webp",
    "pawnshop_kitchen_contacts.png": "pawnshop_kitchen_morning.webp",
    "rooftop.webp": "rooftop_morning.webp",
}
OVERCAST_TOP = "#8f979f"
OVERCAST_BOTTOM = "#a9b0b7"
LAMP_SHARE = 0.45  # 室內吊燈的暖光留著，但不是主光
RAIN_COLOR = "#b4bcc6"  # 白天的雨是灰白的細線，不是夜裡的藍


def _morning(layer: dict, outdoor: bool) -> dict | None:
    path = layer.get("path", "")
    name = path.removeprefix(SCENES)
    if path.startswith(SCENES) and name in MORNING_ART:
        return {**layer, "path": SCENES + MORNING_ART[name], "glow": False}
    if layer["kind"] == "gradient":
        return {**layer, "top": OVERCAST_TOP, "bottom": OVERCAST_BOTTOM}
    if layer["kind"] == "glow" and not layer.get("id"):
        # 沒名字的大片暖光是畫裡的主燈：天台的是夜裡發亮的塔（早上霧裡看不到），室內的是吊燈（減半）。
        if outdoor:
            return None
        return {**layer, "alpha": round(float(layer.get("alpha", 1.0)) * LAMP_SHARE, 3)}
    if layer["kind"] == "rain" and not layer.get("id"):  # 有名字的是水龍頭之類的水，不是天氣
        return {**layer, "color": RAIN_COLOR}
    return layer


def layers(night: tuple | list, *, outdoor: bool = False) -> tuple[dict, ...]:
    """夜景舞台的圖層換成早上的；格局、家具、物件、演員用的圖層原樣留著。"""
    out = tuple(m for m in (_morning(dict(layer), outdoor) for layer in night) if m is not None)
    missing = [name for name in MORNING_ART if any(l.get("path") == SCENES + name for l in out)]
    assert not missing, f"morning_stages: 還有夜景的畫沒換到：{missing}"
    return out


def stage(night: dict, *, outdoor: bool = False) -> dict:
    """整個舞台定義（dict）的早上版。"""
    return {**night, "layers": list(layers(night["layers"], outdoor=outdoor))}


if __name__ == "__main__":
    night = [{"kind": "gradient", "top": "#000", "bottom": "#111"},
             {"kind": "sprite", "path": SCENES + "rooftop.webp"},
             {"kind": "glow", "pos": [0, 0], "radius": 9, "color": "#fff"},
             {"kind": "glow", "id": "stove_heat", "pos": [0, 0], "radius": 9, "color": "#fff"},
             {"kind": "rain"}]
    day = layers(night, outdoor=True)
    assert [l["kind"] for l in day] == ["gradient", "sprite", "glow", "rain"], day
    assert day[1]["path"].endswith("rooftop_morning.webp") and day[2]["id"] == "stove_heat"
    assert layers(night)[2]["alpha"] == LAMP_SHARE
    print("ok")
