"""Scene 6.03 staging under the relay canopy and on the isolated booth feed."""

from ch6_pawnshop_night import COUNTER_DONE
from ch6_relay_water import POWERED

MET = "ch6_su_studio_met"
TRIAL = "ch6_trial_broadcast_confirmed"
YARD_SU = "su_canopy"
BOOTH_SU = "su_booth"
HAT_SU = "su_hat"          # 同一個位置，陪老K坐過以後的蘇：手上拿著帽子（NE-574）
MONITOR = "trial_monitor"
BOOTH_SU_X = 22
# 她面向調音台與門口，手上捏著帽身、帽舌朝外；手固定的人不轉身。
HAT_HELD = dict(facing=-1, bystander=True, offset_x=8.0, hand_rests=[dict(
    hand="front", at=[-8.0, -31.0], angle=1.5708, contact=[75.5, 40.0], grip=[41, 16], texture_scale=0.17,   # 圖匯入時縮成一半（64 像素寬），這裡用縮過的像素
    texture="res://art/environment/scene_props/ch6_su_hat/ch6_su_hat__cap.png")])

OBJECTS = (
    ("ⓢ", YARD_SU, "蘇", "broadcast_outside", 53, 19,
     ("問蘇錄音室的事", "Ask Wake about the recording booth", "蘇に録音室のことを聞く")),
    ("ⓣ", BOOTH_SU, "蘇", "recording_booth", BOOTH_SU_X, 19,
     ("和蘇試音", "Do a sound check with Wake", "蘇と音を試す")),
    ("ⓗ", HAT_SU, "蘇", "recording_booth", BOOTH_SU_X - 1, 19,
     ("和蘇說話", "Talk to Wake", "蘇と話す")),
    ("ⓜ", MONITOR, "試音稿", "recording_booth", 18, 19,
     ("看試音稿", "Read the sound check script", "音を試す原稿を読む")),
)
PEOPLE = {
    YARD_SU: dict(spawn_requires_flag=POWERED, spawn_unless_flag=MET),
    BOOTH_SU: dict(spawn_requires_flag=MET, spawn_unless_flag=COUNTER_DONE),
    HAT_SU: dict(spawn_requires_flag=COUNTER_DONE, **HAT_HELD),
}


def extend_canopy(room):
    room.ceiling(49, 54, 14)
    room.zone(49, "ch6_studio_light", blend=5)
    # 雨棚下的白燈（「亮著白燈的錄音室雨棚」）：照原款寫明、發光壓低，不過曝（NE-462）。
    # BG-123：燈原本在門口（52），蘇站在 53、正好在光錐外，說話時只剩輪廓；燈移到蘇的頭上，光落在她的臉與門口。
    room.fixed_lamps({(53, 15): "cage_worklight"}, glow=0.45)
    room.features["landmark"] = "水位尺、前庭泵房與亮著白燈的錄音室雨棚。"


def extend_booth(room):
    room.zone(0, "ch6_studio_light", blend=5)
    room.grid.put(13, 13, ".")
    # BG-123：吊燈原本在 24 欄（吸音板上方），蘇站在 22 欄、在光錐外，說話時臉是暗的；吊燈移到她頭上。
    room.grid.put(24, 13, ".")
    room.lamp(BOOTH_SU_X, 13)
    room.prop("recording_booth__glass_window", 8, y=15, support="wall")
    room.prop("recording_booth__foam_panels", 24, y=17, support="wall")
    console = dict(y=18, dy=-10, support="prop",
                   support_id="recording_booth__mixing_console", support_x=17, support_dy=4)
    room.prop("recording_booth__recording_desk_lamp", 17, dx=6, **console)
    room.prop("recording_booth__script_sheets", 18, dx=2, **console)
    room.prop("recording_booth__desk_microphone", 20, **console)
    room.features["landmark"] = "隔音窗、試音稿與麥克風。"
