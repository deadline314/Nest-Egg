"""Scene 6.04's booth contact and local control-room composition."""

from pathlib import Path
import json
import struct

OBJECT = "control_link"
STAGE = "ch6_lamp_control_room"
OBJECTS = (
    ("ⓛ", OBJECT, "控制室連線", "recording_booth", 29, 19,
     ("看控制室的線路", "Look at the control room lines", "制御室の回線を見る")),
)
ART = "art/environment/scene_props/control_room"
ALERT = (233, 143, 175, 122)  # 螢幕牆原圖上的紅色警示螢幕 [x, y, 寬, 高]


def extend_booth(room):
    room.prop("control_room__sos_panel", 29, y=16, dy=8, support="wall")


def write_stage(root: Path):
    def sprite(name, pos, scale, **options):
        art = f"{ART}/control_room__{name}.png"
        with (root / art).open("rb") as stream:
            header = stream.read(24)
        if header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
            raise ValueError(f"{art}: expected PNG stage art")
        width = struct.unpack(">I", header[16:20])[0]
        return dict(kind="sprite", path=f"res://{art}", pos=pos, scale=scale, filter="linear",
                    source_width=width, glow=False, **options)

    # BG-120：畫好的控制室後牆（qwen 管線 lamp_control_room）：兩條螺栓鎖在牆上的橫軌、天花板的線槽與燈條、
    # 右邊的配電箱。螢幕牆跨兩條橫軌、地圖掛在上面那條，求救面板蓋在配電箱的位置，看得出都鎖在牆上。
    # 螢幕自己發光（baked，不吃環境光），外殼和控制台照實際的光。螢幕是房間唯一的光：青色從螢幕牆打到牆與天花板，紅色警示一明一暗打在控制台上（stage_lighting.json）。
    room = 640 / 1536
    wall = [60, 50]  # 螢幕牆左上角；縮放 0.5，原圖 637×414
    alert = [wall[0] + 320 * .5, wall[1] + 205 * .5]  # 中間警示螢幕的中心
    panel = [580, 114]  # 求救面板左上角；縮放 0.35，紅燈在原圖 (60, 60)、綠燈 (61, 140)
    lamp = dict(kind="glow", id="call_alarm_lamp", pos=[panel[0] + 60 * .35, panel[1] + 60 * .35], radius=18,
                color="#ff3b30", intensity=1.1, pulse=1.1, pulse_depth=1.0, visible=False)
    layers = [
        dict(kind="gradient", top="#0b111f", bottom="#172738", parallax=0.0),
        dict(kind="sprite", path="res://art/environment/scenes/lamp_control_room.webp", pos=[0, 0], scale=room,
             source_width=1536, filter="linear", glow=False),
        dict(kind="glow", pos=[wall[0] + 159, wall[1] + 40], radius=260, color="#2f8fb0", intensity=.32, stretch=[1.4, .8]),
        dict(kind="glow", pos=alert, radius=150, color="#ff3434", intensity=.22, pulse=.8, pulse_depth=.5),
        sprite("monitor_wall_stage", wall, .5, id="noisy_display", modulate="#7d8794", lighting="baked"),
        sprite("monitor_wall_stage", wall, .5, id="clear_display", modulate="#9db6c2", visible=False, lighting="baked"),
        # 警示螢幕自己一層，不跟著雜訊／清晰兩種狀態變暗
        sprite("monitor_wall_stage", [wall[0] + ALERT[0] * .5, wall[1] + ALERT[1] * .5], .5, region=list(ALERT),
               modulate="#d2c4c4", lighting="baked"),
        dict(kind="glow", pos=alert, radius=58, color="#ff3030", intensity=.2, pulse=.8, pulse_depth=.6),
        sprite("relay_map_display", [384, 58], .3, id="relay_dim", modulate="#526575", lighting="baked"),
        sprite("relay_map_display", [384, 58], .3, id="relay_active", modulate="#8fadbd", visible=False, lighting="baked"),
        # 控制台的按鍵壓一階，不和警示搶（鮮豔小色塊多半在這裡）
        sprite("comm_console", [87, 188], .83, lighting="physical", modulate="#a9b0bc"),
        # 面板一直鎖在牆上，來電時只有燈亮起來（紅燈一閃一閃、綠燈常亮）
        sprite("sos_panel_stage", panel, .35, id="call_alarm"),
        # 小螢幕上聽筒下面那行字
        dict(kind="writing", id="call_label", text="求救來電", ja="助けを求める電話", en="HELP CALL", align="center", size=3.4, width=11.6,
             color="#201e26", pos=[round(panel[0] + 60 * .35, 2), round(panel[1] + 118.6 * .35, 2)]),
        lamp,
        dict(lamp, id="call_alarm_ready", pos=[panel[0] + 61 * .35, panel[1] + 140 * .35], radius=10,
             color="#3ddc84", intensity=.7, pulse=0.0),
    ]
    stage = {"camera": {"pos": [320, 180], "zoom": 1.0}, "floor": 335, "layers": layers}
    path = root / f"data/cutscene/stages/{STAGE}.json"
    path.write_text(json.dumps(stage, ensure_ascii=False, indent=1) + "\n", encoding="utf8", newline="\n")
