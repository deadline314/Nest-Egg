"""S13「帳櫃開了，她卻沒有站起來」的舞台與演出（導演稿 design/13-story-v2/CH02_S13_DIRECTION.md；NE-507、NE-508）。

舞台（地面 y=296，演員縮放 1.9，凜約 111 高 ≈ 65 舞台像素／公尺），由左到右：
書架 → 帳桌 x218～380（桌上摺好的防水油布）→ 粉紅小房間 x400～500（鷺倒下時在她身後）→
裝卸機 x495～592（長臂樞紐在機身左上角，約胸口高；紅色斷電桿在左側板）→ 黑色牆柱 x591～611（沒有人在它後面）→
家屬出口鐵柵門 x612～698（拉開時滑到左邊靠著牆柱，鍊子勾在柱上的掛鉤）。通風窗在裝卸機上方，冷白的光斜落到鷺倒下的地方。

燈光（舞台檔 light_states）：on 兩盞吊燈與機器的燈亮著；off 斷電後只剩粉紅小房間、通風窗與桌上的電池檯燈；
door 再加上門外的冷藍光與雨。斷電那一下先閃一次再熄。

演員的層（layer，數字大的在前）：鷺 0、前搬運工 1、後搬運工 2、擔架 3（夾在演員之間的道具）、凜 4、阿勇 5、小薇 6、救護員 7。
擔架在搬運工與凜之間：搬運工托著的鷺在擔架後面一點（靠鏡頭的這一側放著擔架），凜扶側欄的手在擔架前面看得到。

搬運姿勢是 NPC 動畫器的姿勢（art/rigs/npc_animations.json）：鷺 lie（仰躺）、carried（被兩人托抱：上身靠在前面那人胸口、
臀部下垂、膝蓋彎在後面那人手臂上）；搬運工 squat（深蹲）→ half_squat（半蹲起身）；凜 kneel（空手單膝跪）。
"""
from __future__ import annotations

import struct
from pathlib import Path

from build_ch1_story import actor
from ledger_dispute_staging import DESK_TOP

ART = 'res://art/environment/scene_props/ch2_medic_transport/'
PREFIX = 'ch2_medic_transport__'
_ROOT = Path(__file__).resolve().parents[2]


def png_size(name: str) -> tuple[int, int]:
    """道具貼圖的實際像素大小（讀 PNG 檔頭）；重新產生貼圖時尺寸可能差幾個像素。"""
    data = (_ROOT / 'art/environment/scene_props/ch2_medic_transport' / (PREFIX + name + '.png')).read_bytes()[16:24]
    return struct.unpack('>II', data)


def src(name: str, ref: tuple[float, float], point: list[float]) -> list[float]:
    """在參考尺寸 ref 量的貼圖點，換算到目前貼圖的像素（貼圖等比例重新產生時接點不跑掉）。"""
    w, h = png_size(name)
    return [point[0] * w / ref[0], point[1] * h / ref[1]]
FLOOR = 296.0
SCALE = 1.9
M = 65.0  # 舞台像素／公尺（凜 1.7 公尺 ≈ 111）

# --- 道具 id --------------------------------------------------------------------------------------------
UMBRELLA = 'egret_broken_umbrella'
BAG = 'egret_equipment_bag'
KEY = 'medic_maintenance_key'
LOCK = 'medic_pause_lock'
PANEL = 'family_exit_panel'
CLOSED = 'egret_umbrella_closed'
TUCKED = 'egret_umbrella_tucked'
YELLOW = 'xiaowei_umbrella'
YELLOW_SCALE = .2
YELLOW_TIP = [27.0, 250.0]
YELLOW_HANDLE = [26.0, 45.0]
YELLOW_CROOK = [22.0, 12.0]    # 阿勇從上面接過去的地方
YELLOW_MASS = [27.0, 150.0]    # 收起的傘布中段：提著走時傘身晚半拍，停下再晃一下
DECK = 'transport_cot'
LEGS = 'transport_cot_legs'
LEGS_FOLDED = 'transport_cot_legs_folded'
STRAP_CHEST = 'transport_strap_chest'
STRAP_HIPS = 'transport_strap_hips'
TARP_FOLDED = 'tarp_folded'
TARP_DRAPED = 'tarp_draped'
LOADER = 'loader_body'
ARM = 'loader_arm'
LEVER = 'loader_lever'
CHAIN = 'exit_chain_hooked'

# --- S12 的維修側箱（S12 舞台 LEDGER_CONTROLS 也用這組位置）--------------------------------------------
BOX_SCALE = 58.0 / 480.0
BOX_POS = [508.0, 203.0]
LOCK_SCALE = .14
KEY_SCALE = .13
# S13 的側箱掛在裝卸機上方的牆上（裝卸機推到牆邊會擋住原本的位置）；暫停閂與鑰匙跟著一起移。
S13_BOX_POS = [512.0, 162.0]
LOCK_POINT = [S13_BOX_POS[0] + 23.0, S13_BOX_POS[1] + 26.0]

# --- 裝卸機（機身、長臂、斷電桿分開生成，NE-508）-------------------------------------------------------
LOADER_SCALE = 1.6 * M / 480.0
LOADER_POS = [495.0, FLOOR - 480.0 * LOADER_SCALE]
ARM_SCALE = 1.25 * M / png_size('loader_arm')[0]
ARM_PIVOT_SRC = src('loader_arm', (663, 96), [38.0, 51.0])
ARM_PIVOT = [LOADER_POS[0] + 50.0 * LOADER_SCALE, LOADER_POS[1] + 120.0 * LOADER_SCALE]
ARM_STOWED = -1.5707963
LEVER_SCALE = 0.5 * M / png_size('breaker_lever')[0]
LEVER_PIVOT_SRC = src('breaker_lever', (102, 33), [10.0, 16.0])
LEVER_PIVOT = [LOADER_POS[0] + 119.0 * LOADER_SCALE, LOADER_POS[1] + 272.0 * LOADER_SCALE]
LEVER_KNOB = src('breaker_lever', (102, 33), [88.0, 16.0])
LEVER_UP = -1.75
LEVER_DOWN = -2.3      # 拉向自己：從朝上轉到朝左上（tools/s13_contact_probe 量過手搆得到）
BEACON = [LOADER_POS[0] + 114.0 * LOADER_SCALE, LOADER_POS[1] + 33.0 * LOADER_SCALE]

# --- 鐵柵門（原出口門框與門板，移到牆柱右邊）-----------------------------------------------------------
DOOR_SCALE = 145.0 / 456.0
DOOR_POS = [612.0, FLOOR - 456 * DOOR_SCALE]
PANEL_POS = [DOOR_POS[0] + 32 * DOOR_SCALE, DOOR_POS[1] + 44 * DOOR_SCALE]
PANEL_GRIP = [104.5, 190.5]
PANEL_OPEN = [PANEL_POS[0] - 58.0, PANEL_POS[1]]
DOOR_INSIDE = [DOOR_POS[0] + 11.0, PANEL_POS[1], 64.0, FLOOR - PANEL_POS[1]]
CHAIN_SCALE = 0.55 * M / 165.0
CHAIN_POS = [603.0, 196.0]
CHAIN_GRIP = [8.5, 150.0]

# --- 通風窗與窗光 --------------------------------------------------------------------------------------
VENT_SCALE = 0.62 * M / 186.0
VENT_POS = [548.0, 142.0]   # 裝卸機上方；21:9 黑邊下近景也拍得到
SHAFT_POS = [391.0, 175.0]   # tools/assets/build_lights_off.py 印出的光束左上角

# --- 綁人的木椅（cut 路的阿勇）：椅背在左，座面高約 0.43 公尺 -------------------------------------------
CHAIR_SCALE = 0.95 * M / 285.0
CHAIR_POS = [170.0 - 85.0 * CHAIR_SCALE, FLOOR - 285.0 * CHAIR_SCALE]
CHAIR_SEAT = {'id': 'restraint_chair_seat', 'kind': 'seat',
              'rect': [round(CHAIR_POS[0] + 20.0 * CHAIR_SCALE, 1), round(CHAIR_POS[1] + 150.0 * CHAIR_SCALE, 1),
                       round(128.0 * CHAIR_SCALE, 1), round(FLOOR - CHAIR_POS[1] - 150.0 * CHAIR_SCALE, 1)],
              'back_x': round(CHAIR_POS[0] + 20.0 * CHAIR_SCALE, 1)}   # 椅背在座面左端（坐的人面向右）

# --- 防水油布 ------------------------------------------------------------------------------------------
TARP_F_SCALE = 0.62 * M / png_size('tarp_folded')[0]
TARP_F_POS = [236.0, DESK_TOP - png_size('tarp_folded')[1] * TARP_F_SCALE]
TARP_F_GRIP = src('tarp_folded', (129, 39), [64.0, 6.0])
TARP_F_MASS = src('tarp_folded', (129, 39), [64.0, 30.0])
# --- 攤在桌上的原帳：和油布並排，朝著站在右邊的凜 ---------------------------------------------------------
BOOK = 'open_ledger'
BOOK_SCALE = 0.5 * M / png_size('open_ledger')[0]
BOOK_POS = [277.0, DESK_TOP - png_size('open_ledger')[1] * BOOK_SCALE]
BOOK_HOLD = [48.0, 34.0]                       # 遠側的手按在左頁靠書背處（貼圖像素）
BOOK_LINE = ([106.0, 28.0], [76.0, 28.0])      # 近側的手指沿著右頁這一行，由外往書背讀
RIN_READ_X = 317.0                             # 兩隻手都搆得到帳頁、身體不擋住書（s13_contact_probe 量：可站 269～319）

TARP_D_SCALE = 74.0 / 352.0   # 從肩蓋到膝（約 1.15 公尺）

# --- 擔架：床面＋腳架。腳架收起時是最低的位置（約 0.24 公尺，輪子著地），架高時腳架張開鎖住 -----------------
DECK_SCALE = 2.0 * M / 680.0
DECK_BOTTOM = 74.0      # 床框底（貼圖 y）
MATTRESS_TOP = 20.0     # 床墊面（貼圖 y）
DECK_PILLOW_X = 85.0    # 枕墊中心（貼圖 x）
DECK_LEFT_GRIP = [12.0, 55.0]
# 綁帶貼圖（tools/assets/cot_strap.py，左右並排）的縮放、底端（床墊下緣的貼圖 y）、每一條的 (id, 床面 x, 貼圖範圍)：高度＝從床墊下緣到她身體上緣
STRAP_SCALE = .225 / 4
STRAP_BOTTOM = 41.0
STRAPS = ((STRAP_CHEST, 258.0, [0, 0, 72, 356]), (STRAP_HIPS, 404.0, [72, 0, 72, 296]))
DECK_RIGHT_GRIP = [668.0, 55.0]
DECK_RAIL = [430.0, 12.0]
RAIL_BEHIND = -13.0        # 凜站在扶手點後面一點，手才在身前；站在正旁邊會往後仰
DECK_W = 680.0 * DECK_SCALE
LEGS_SCALE = 1.85 * M / png_size('cot_legs')[0]
LEGS_HEIGHT = png_size('cot_legs')[1] * LEGS_SCALE
FOLDED_SCALE = 1.85 * M / 553.0
FOLDED_HEIGHT = 72.0 * FOLDED_SCALE
DECK_LOW_Y = FLOOR - FOLDED_HEIGHT + 1.5 - DECK_BOTTOM * DECK_SCALE
DECK_HIGH_Y = FLOOR - LEGS_HEIGHT + 2.0 - DECK_BOTTOM * DECK_SCALE
DECK_CARRY_Y = 236.0 - DECK_LEFT_GRIP[1] * DECK_SCALE
EGRET_HIGH_Y = DECK_HIGH_Y + MATTRESS_TOP * DECK_SCALE

# --- 傘（收起的破傘：S14 電話亭還回來的是同一把）-------------------------------------------------------
CLOSED_SCALE = 27.58 * SCALE / 331.0
CLOSED_TIP = [51.0, 322.0]
CLOSED_HANDLE = [54.0, 50.0]
CLOSED_MIDDLE = [54.0, 178.0]
CLOSED_UPPER = [54.0, 150.0]     # 傘身中段偏上：跪著撿起斜靠的傘時手搆得穩
CLOSED_LEAN = 0.28
CLOSED_REST = [521.0, FLOOR]
CLOSED_DROPPED = [578.0, FLOOR]   # 被打倒時掉下、彈到擔架尾端外，傘尖著地斜靠在裝卸機前面（撿傘時凜不會被擔架擋住，NE-501）
CLOSED_DROP_LEAN = 0.04           # 幾乎直立：凜彎腰就握得到傘柄（0.3 太靠近她，手肘會折到肩膀上面）
# NE-531：開著的破傘只給電話亭與測試用；S13 用收起的那把。
UMBRELLA_SCALE = 0.198 * SCALE / 2.0
UMBRELLA_GRIP = [177.5, 170.0]

# --- 鷺與搬運的站位（量自 tools/s13_contact_probe：每個接觸都印出「演員站在哪個 x 範圍內手搆得到」，這裡取範圍中間）---
# 鷺的原點 x=505（站在這裡斷電桿上下兩個位置都搆得到）。仰躺時頭的中心 x≈444（頭頂朝左）、肩 458、臀 490、膝 515、腳 541。
# 托抱照急救的做法分三步：前面的跪在頭後先托腋下把她扶坐起來（膝蓋跟著彎起來），後面的才搆得到膝窩；兩人再一起起身。
EGRET_X = 500.0
# 長臂掃中胸口把她往後打退約 0.9 公尺：倒在裝卸機左邊的空地上、通風窗的光落地處（x 400～484），腿不在機身後面（ST-69 複審）
FALL_DX = -55.0
EGRET_LIE_X = EGRET_X + FALL_DX
HEAD_X = EGRET_LIE_X - 61.0
FEET_X = EGRET_LIE_X + 36.0     # 仰躺時靴尖（下面的量測：腳 541＝原點 +36）
PORTER_FRONT_X = HEAD_X - 6.0         # 跪在頭後、在鷺後面（頭靠在他胸口）：腋下 躺 428～448、坐起 411～479、抬起 419～488
PORTER_REAR_X = EGRET_LIE_X + 31.0   # 跪在腳端、在鷺前面：一手托膝窩（lie_hurt 可站 -3～+35，取靠腳那一端，不跪在她腿上）
# 凜跪坐在鷺的頭側、面向她，膝蓋在她的頭後面（凜在後面一層，不壓到她）。
# 遠側的手搭在她的肩上（從肩後搭上去，畫在她身體後面；可站 423～473），近側的機械手平常放在自己腿上，鷺抬手時才伸到她頭的上方讓她抓住（404～464）；
# 凜整個人在鷺後面一層，所以鷺的手包在凜的手腕外面（NE-501 重排）。
RIN_KNEEL_X = HEAD_X - 17.0
RIN_HELD = [HEAD_X + 16.0, 262.0]      # 被抓住的那隻手（掌心；腕根在左邊約 6，鷺搆得到）：舉在她頭的上方，她的手從肩膀抬起來斜斜伸上去
TORSO_SHOULDER_FAR = [200.0, 165.0]   # 軀幹貼圖上肩頭的位置（鷺在 505 時約在舞台 462, 276）
TORSO_ARMPIT = [150.0, 60.0]
TORSO_ARMPIT_BACK = [168.0, 34.0]   # 仰躺時另一側腋下（舞台約 449, 279）：跪在頭後的後手搆得到（423～450）
TORSO_SHOULDER_TOP = [200.0, 50.0]
TORSO_BELLY = [234.0, 295.0]   # 軀幹貼圖上大衣正面的肚子：倒地後遠側的手按在這裡
KNEE_HOLD = [130.0, 300.0]     # 仰躺時托在膝蓋上方的大腿下（舞台約 511, 276）：跪在膝旁的後手可站 509～534
DECK_UNDER_X = HEAD_X - DECK_PILLOW_X * DECK_SCALE      # 枕墊在頭下
DECK_SIDE_X = FEET_X + 30.0                                       # 先放在她腳邊（右邊）
TARP_PICK_X = 274.0            # 拿桌上油布時站的位置（可站 250～281；再遠手要伸直，放下來時上身會突然往後讓）
RIN_WATCH_X = 655.0            # 擔架放在腳邊時，凜退到開著的門口（門框兩根柱子 612～623、687～698 之間）看著，不被門框擋住
RIN_UMBRELLA_X = 594.0         # 在傘右邊彎腰、面向左握傘柄（可站 568～597），也在這裡遞傘（門框柱子在 612 起，馬尾在身後右邊）
RIN_RISE_HOLD = [588.0, 237.0]  # 握著傘起身時手停在站著搆得到的最低處（y 245 搆不到，手會跳回原本的姿勢）；傘尖約在 280，不碰地板
HANDOFF_POINT = [580.0, 206.0]  # 遞傘：凜站著把傘柄遞到兩人中間（凜可站 545～604），舉在胸前，台詞時傘整把看得到
HANDOFF_PORTER_X = 560.0        # 後面那人站在凜的左邊（擔架尾端）、面向右接傘身中段（可站 555～610）
CARRY_REAR = 8.0               # 後面那人站在右把手外側（擔架不從他身上穿過；提著可站 −27～+18、放到地上 +5～+17）
CARRY_HAND = 9.0               # 提著擔架時把手在搬運工原點的這一側（背手／前手都量過）
FRONT_LOW_GRIP = -27.0         # 跪著握低把手：前搬運工在把手左邊 27（頭不會湊到鷺的臉上；可站 400～430）、後搬運工在右邊 11
REAR_LOW_GRIP = 11.0           # 可站 560～573，取中間
FRONT_PUSH = -1.0              # 推高把手：前搬運工在把手左邊 1；後搬運工背手拉，在把手右邊 8.5
REAR_PULL = 8.5
FRONT_GRIP_X = DECK_UNDER_X + DECK_LEFT_GRIP[0] * DECK_SCALE + FRONT_LOW_GRIP    # 擔架在她身下時，跪著握低把手的位置
REAR_GRIP_X = DECK_UNDER_X + DECK_RIGHT_GRIP[0] * DECK_SCALE + REAR_LOW_GRIP
STRAP_FRONT_X = 470.0 + FALL_DX          # 站著扣胸前綁帶（架高的床面 x≈477）：可站 450～505
STRAP_REAR_X = 522.0 + FALL_DX           # 站著扣骨盆綁帶（x≈505，可站 472～525）：綁帶在身前一點，手肘不用折到背後
BAG_REAR_X = 550.0 + FALL_DX             # 往腳端退半步掛裝備袋（x≈535，可站 504～553）：不退的話袋子在他背後
STRAP_CHEST_POINT = [DECK_UNDER_X + 258.0 * DECK_SCALE, DECK_HIGH_Y + 26.0 * DECK_SCALE]
STRAP_HIPS_POINT = [DECK_UNDER_X + 404.0 * DECK_SCALE, DECK_HIGH_Y + 26.0 * DECK_SCALE]
BAG_POINT = [DECK_UNDER_X + 560.0 * DECK_SCALE, DECK_HIGH_Y + 40.0 * DECK_SCALE]
FRONT_STAND_X = DECK_UNDER_X + DECK_LEFT_GRIP[0] * DECK_SCALE + FRONT_PUSH   # 擔架架高時站在頭端握把手
TUCK_X = 512.0 + FALL_DX                 # 把傘塞進綁帶下：綁帶下的傘在擔架上 x≈504（可站約 473～522）
TUCK_POINT = [DECK_UNDER_X + 400.0 * DECK_SCALE, DECK_HIGH_Y + (MATTRESS_TOP + 4.0) * DECK_SCALE]
REAR_STAND_X = 568.0 + FALL_DX           # 站在腳端、面向她握右把手（可站 528～573）：上身直立，臉離她的靴子很遠；離床面尾端（558）一個身寬，擔架不橫過他
# 擔架上的人放在床墊面下多深（陷進床墊，床墊正面畫在演員前面、約 7.5 高）：照畫出來的輪廓量，
# 肩到小腿每一欄都貼住或壓進床墊（tools/s13_contact_probe.gd 的 LIE_CONTACT，s13 測試也檢查）
EGRET_SINK = 9.2
# 演員的層（過場最多 4 組）：前搬運工 0、凜 1、後搬運工 2、鷺 3；擔架與油布畫在演員前面（靠鏡頭）。
# 三個人都在她的另一側；伸過她身體的手臂用 part_layer 排到她前面。
LAYER = {'porter_front': 0, 'rin': 1, 'porter_rear': 2, 'egret': 3}
NEAR_ARM = ['arm_front_upper', 'arm_front_lower', 'hand_front']
# 站在擔架後面伸手過來扣帶子、塞傘：只有前臂與手在她前面，上臂與肩膀（外套）留在她後面（ST-69 複審：上身不能蓋住她的腿）
REACH_OVER = ['arm_front_lower', 'hand_front']
# 手掌的方向（舞台座標，0＝朝右、正＝往下轉）：手順著伸過去的方向，掌心才搆得到（手長也算進去）。
DOWN = 1.45
DOWN_LEFT = 1.7
WIDTHS = {'closed_umbrella': 109, 'yellow_umbrella': 56, 'stretcher': 545, 'restraint': 14, 'strap_over': 144, 'equipment_bag': 76, 'broken_umbrella': 364,
          'pause_box': 243, 'pause_lock': 56, 'maintenance_key': 36, 'exit_frame': 271, 'exit_panel': 206, 'exit_sill': 300,
          'loader_body': 450, 'loader_arm': png_size('loader_arm')[0], 'breaker_lever': png_size('breaker_lever')[0],
          'tarp_folded': png_size('tarp_folded')[0], 'open_ledger': png_size('open_ledger')[0], 'tarp_draped': 352,
          'cot_deck': 680, 'cot_legs': png_size('cot_legs')[0], 'cot_legs_folded': 553, 'vent_window': 172, 'chain_hook': 17, 'restraint_chair': 148}
SUPPORT = {'pause_box': '帳房右側實牆支架', 'pause_lock': '牆上隔離箱暫停閂', 'maintenance_key': '醫護掌心/制服腰袋',
           'restraint': '擔架床框的固定束帶', 'strap_over': '擔架側欄上的固定扣', 'equipment_bag': '擔架側框的掛鉤', 'exit_panel': '固定門框內滑門導軌',
           'loader_body': '四個實心輪落在帳房地板 y296', 'loader_arm': '機身左上角的軸座', 'breaker_lever': '機身左側板的斷電桿槽',
           'tarp_folded': '帳桌桌面 y237', 'open_ledger': '帳桌桌面 y237', 'cot_legs': '四個腳輪落在地板 y296', 'cot_legs_folded': '四個腳輪落在地板 y296', 'chain_hook': '牆柱上的掛鉤',
           'vent_window': '右牆高處的窗框', 'restraint_chair': '四隻椅腳落在地板 y296'}


def point(pos, p, scale):
    return [pos[i] + p[i] * scale for i in range(2)]


def sprite(name, prop_id, pos, scale, *, visible=True, front=False, **extra):
    if name in SUPPORT and 'support' not in extra:
        extra['support'] = SUPPORT[name]
    return dict(kind='sprite', id=prop_id, path=ART + PREFIX + name + '.png', pos=pos, scale=scale, source_width=WIDTHS[name],
                filter='linear', glow=False, visible=visible, depth='front' if front else 'back', lighting='physical', **extra)


def layers():
    """S13 專用的佈景（疊在帳房背景之上）。"""
    return (
        # 熄燈版背景（吊燈熄掉之後；用 light_states 淡入）
        dict(kind='sprite', id='lights_off_bg', path='res://art/environment/scenes/yong_hideout_lights_off.webp',
             pos=[-64, -36.0], scale=0.5, filter='linear', source_width=1536, alpha=0.0),
        # 門外：雨夜巷子的冷藍（鐵柵門後面），雨一直在下
        dict(kind='rect', id='door_outside', rect=DOOR_INSIDE, color='#0a1320'),
        dict(kind='glow', id='door_glow', pos=[655, 236], radius=70, color='#7aa6e8', intensity=0.9, additive=True, alpha=0.0),
        dict(kind='rain', id='door_rain', area=DOOR_INSIDE, count=46, opacity=0.42, wind=-0.08, alpha=0.45),
        # 門口落在人身上的雨（站在門檻上時打在臉上）
        dict(kind='rain', id='door_rain_front', area=DOOR_INSIDE, count=16, opacity=0.3, wind=-0.08, depth='front', alpha=0.0),
        # 通風窗、雨打在窗上、斜落的冷白光與光裡的塵
        sprite('vent_window', 'vent_window', VENT_POS, VENT_SCALE, modulate='#b49a9a'),
        dict(kind='rain', id='vent_rain', area=[VENT_POS[0] + 2, VENT_POS[1] + 2, 36, 36], count=18, opacity=0.4, wind=-0.05),
        dict(kind='sprite', id='vent_shaft', path=ART + PREFIX + 'vent_shaft.png', pos=SHAFT_POS, scale=0.25,
             filter='linear', source_width=792, glow=False, additive=True, lighting='emission', alpha=0.35),
        dict(kind='motes', id='shaft_motes', count=14, color='#dfe8ff', opacity=0.32, area=[405, 186, 170, 104], drift=[-2, 3], size=1.2),
        # S12 的維修側箱與暫停閂、鑰匙（keep 才用）
        sprite('pause_box', 'medic_side_box', S13_BOX_POS, BOX_SCALE),
        sprite('pause_lock', LOCK, [LOCK_POINT[0] - 28.5 * LOCK_SCALE, LOCK_POINT[1] - 8.5 * LOCK_SCALE], LOCK_SCALE, visible=False, front=True),
        sprite('maintenance_key', KEY, [LOCK_POINT[0], LOCK_POINT[1] + 20], KEY_SCALE, visible=False, front=True),
        # 家屬出口：門框在前、門板在後；拉開後鍊子勾在牆柱的掛鉤
        sprite('exit_panel', PANEL, PANEL_POS, DOOR_SCALE),
        sprite('chain_hook', CHAIN, CHAIN_POS, CHAIN_SCALE, visible=False, front=True),
        sprite('exit_frame', 'family_exit_frame', DOOR_POS, DOOR_SCALE, front=True),
        sprite('exit_sill', 'family_exit_sill', [DOOR_POS[0], FLOOR], 86.0 / 300.0, front=True),
        # 裝卸機：整組靠後牆、畫在演員後面（長臂與斷電桿在前時，紅色握把會橫過躺著的鷺與搬運工，NE-501）；琥珀警示燈閃著
        sprite('loader_body', LOADER, LOADER_POS, LOADER_SCALE),
        dict(kind='glow', id='loader_beacon', pos=BEACON, radius=24, color='#ffa232', intensity=1.0, additive=True, alpha=0.85,
             pulse=1.4, pulse_depth=0.85),
        sprite('loader_arm', ARM, ARM_PIVOT, ARM_SCALE, pivot=ARM_PIVOT_SRC, angle=ARM_STOWED),
        sprite('breaker_lever', LEVER, LEVER_PIVOT, LEVER_SCALE, pivot=LEVER_PIVOT_SRC, angle=LEVER_UP),
        # 桌上的防水油布；蓋在鷺身上的那一塊（從肩到膝，臉露在外）
        sprite('tarp_folded', TARP_FOLDED, TARP_F_POS, TARP_F_SCALE),
        sprite('open_ledger', BOOK, BOOK_POS, BOOK_SCALE, modulate='#c9b795'),
        sprite('tarp_draped', TARP_DRAPED, [HEAD_X + 6.0, FLOOR - 90.0 * TARP_D_SCALE], TARP_D_SCALE, visible=False,
               front=True, support='蓋在仰躺的鷺身上，布角落在地板 y296'),
        # cut 路綁阿勇的木椅（在演員後面）
        sprite('restraint_chair', 'restraint_chair', CHAIR_POS, CHAIR_SCALE, visible=False),
        # 擔架：床面在鷺與後搬運工之間；腳架掛在床面下（收起／張開兩種，換的那一下有卡榫聲）
        # surface：床墊面在床面位置下方幾像素；躺在上面的演員（rests_on）由場景稽核量到這裡，床面升降時跟著走
        sprite('cot_deck', DECK, [DECK_SIDE_X, DECK_LOW_Y], DECK_SCALE, visible=False, front=True, surface=round(MATTRESS_TOP * DECK_SCALE, 2),
               support='提著時在兩名搬運工的掌心；放下時在收起的腳架上；架高時在張開的腳架上'),
        sprite('cot_legs_folded', LEGS_FOLDED, [0, 0], FOLDED_SCALE, visible=False, front=True, parent_prop=DECK,
               anchor=[340.0, DECK_BOTTOM - 1.5 / DECK_SCALE], pivot=[276.5, 0.0]),
        sprite('cot_legs', LEGS, [0, 0], LEGS_SCALE, visible=False, front=True, parent_prop=DECK,
               anchor=[340.0, DECK_BOTTOM - 2.0 / DECK_SCALE], pivot=[png_size('cot_legs')[0] * 0.5, 0.0]),
        sprite('equipment_bag', BAG, [0, 0], .2, visible=False, front=True, parent_prop=DECK, anchor=[560.0, 40.0]),
        sprite('closed_umbrella', TUCKED, [0, 0], CLOSED_SCALE, visible=False, front=True, parent_prop=DECK, anchor=[400.0, MATTRESS_TOP + 10.0],
               pivot=CLOSED_MIDDLE, angle=-1.55, support='塞在擔架綁帶下，貼著鷺的身側'),
        # 綁帶：從側欄往上繞過她的身體（側面看是一條從床墊邊到身體上緣的帶子），壓在塞進去的傘上面；上端往另一側彎過去
        *(sprite('strap_over', strap, [0, 0], STRAP_SCALE, visible=False, front=True, parent_prop=DECK, anchor=[x, STRAP_BOTTOM],
                 pivot=[36.0, float(region[3])], region=region) for strap, x, region in STRAPS),
        # 鷺的傘：開場拿在她手上，被打倒時掉下、斜靠在裝卸機旁
        sprite('closed_umbrella', CLOSED, CLOSED_REST, CLOSED_SCALE, visible=False, pivot=CLOSED_TIP, support='鷺的手；掉下後傘尖著地斜靠在裝卸機左側'),
        # 小薇的黃色小傘（ST-84）：台詞講到它，她手上就要有它
        sprite('yellow_umbrella', YELLOW, [0, 0], YELLOW_SCALE, visible=False, pivot=YELLOW_TIP, support='小薇的手，傘尖點在地上；keep 路交給阿勇'),
        # 舊稿保留：S14 電話亭與測試的開傘
        sprite('broken_umbrella', UMBRELLA, [550, FLOOR - 247.5 * UMBRELLA_SCALE], UMBRELLA_SCALE, visible=False, front=True),
    )


LIGHT_STATES = {
    # 開場：兩盞吊燈、綠檯燈、粉紅小房間、裝卸機的琥珀燈；門關著，門外的雨透過鐵柵看得到一點。
    'on': {'ambient': '#8a5c52', 'lights': [1.0, 1.0, 0.6, 0.0, 0.4],
           'layers': {'lights_off_bg': 0.0, 'lamp_glow': 1.0, 'loader_beacon': 0.85, 'vent_shaft': 0.3, 'door_glow': 0.0, 'door_rain': 0.45}},
    # 斷電那一下的閃：吊燈半亮
    'flicker': {'ambient': '#6a4a48', 'lights': [0.5, 1.0, 0.8, 0.0, 0.7],
                'layers': {'lights_off_bg': 0.55, 'lamp_glow': 0.4, 'loader_beacon': 0.2, 'vent_shaft': 0.7}},
    # 熄燈：只剩粉紅小房間、通風窗的冷光、電池檯燈
    'off': {'ambient': '#3f3036', 'lights': [0.0, 1.0, 1.6, 0.0, 1.0],
            'layers': {'lights_off_bg': 1.0, 'lamp_glow': 0.0, 'loader_beacon': 0.0, 'vent_shaft': 0.85, 'door_glow': 0.0, 'door_rain': 0.45}},
    # 鐵柵門拉開：門外的冷藍光和雨一起進來
    'door': {'ambient': '#3f3640', 'lights': [0.0, 1.0, 1.6, 1.0, 1.0],
             'layers': {'lights_off_bg': 1.0, 'lamp_glow': 0.0, 'loader_beacon': 0.0, 'vent_shaft': 0.85, 'door_glow': 0.55, 'door_rain': 1.0,
                        'door_rain_front': 1.0}},
}


# --- 指令小工具 ----------------------------------------------------------------------------------------
def hand_point(kind):
    # 綁定開手掌的既有不透明中心，不生成或疊加新手。
    points = {'ch2_greycoat': [75.5, 48.5], 'ch2_medic': [43.5, 47.5], 'rin': [96.5, 37.5], 'yong': [70.5, 40.5], 'xiaowei': [42.0, 24.5]}   # yong：手掌正中（hand.png 139×82）
    return points[kind]


def carry(who, kind, load, *, hand='front', time=.6, wait=True):
    """提著東西：手垂在身側跟著肩膀走（NE-585）。load 是重量，0 很輕、1 很重。"""
    return dict(do='reach', id=who, hand=hand, space='carry', load=load, time=time, wait=wait) | (dict(contact=hand_point(kind)) if kind else {})


def reach(who, kind, *, to=None, hand='front', prop=None, target_actor=None, part=None, time=.45, wait=True, release=False, angle=0.0, **extra):
    result = dict(do='reach', id=who, hand=hand, time=time, wait=wait, **extra)
    if release:
        result['release'] = True
        return result
    if kind:
        result.update(contact=hand_point(kind))
    result['angle'] = angle
    if to is not None:
        result['to'] = to
    if prop is not None:
        result.update(space='prop', prop=prop)
    if target_actor is not None:
        result.update(space='part', target_actor=target_actor, part=part)
    return result


REASONS = {
    'lie': ('鷺被裝卸機的長臂打中後倒在地上，與玩家 HP/死亡 UI 無關。', '仰躺：背、臀、腳跟貼著帳房地板 y296（或擔架墊面）。'),
    'lie_hurt': ('鷺被裝卸機的長臂打中後倒在地上，一膝微彎、頭偏一側、一手按著肚子。', '仰躺：背、臀、靴跟貼著帳房地板 y296，彎起的那條腿腳掌踩地。'),
    'lie_pillow': ('鷺仰躺在擔架上，頭枕在枕墊。', '背、臀、腿陷進擔架床墊，頭在枕墊上。'),
    'carried': ('兩名搬運工用肢體托抱把鷺抬離地面約一個手掌。', '上身由前面那人穿過腋下的雙臂與胸口撐著，膝窩掛在後面那人的手臂上。'),
    'kneel': ('凜在鷺的左肩旁單膝跪下看傷。', '前腳掌與後膝、後腳尖都在地板 y296，不跨過鷺。'),
    'low_kneel': ('單膝跪低、上身前傾，手才碰得到地上的人或擔架。', '前腳掌、後膝與後腳尖都在地板 y296。'),
    'kneel_both': ('跪坐在倒地的人身旁，俯身照看她，不跨過她。', '兩膝與腳背都在地板 y296，臀部坐在腳跟上。'),
    'squat': ('搬運工蹲低，準備托起或放下傷者。', '兩腳踩實地板 y296。'),
    'half_squat': ('兩人同一拍起身到半蹲，把鷺托離地面。', '兩腳踩實地板 y296，膝蓋彎著承重。'),
    'stoop': ('彎腰拿低處的東西或蓋布。', '兩腳踩實地板 y296。'),
    'sit': ('阿勇被固定帶綁在帳桌左邊的椅子上。', '臀部在椅面，兩腳踩在地板 y296。'),
}


def pose(who, name, **extra):
    step = dict(do='pose', id=who, pose=name, **extra)
    if name in REASONS:
        step.setdefault('pose_reason', REASONS[name][0])
        step.setdefault('pose_support', REASONS[name][1])
    return step


def move(who, to, time=1.0, *, pose='walk', then='idle', wait=True, reason=None, support=None, rests_on=None, facing=None):
    step = dict(do='move', id=who, to=to, time=time, pose=pose, then=then, wait=wait)
    if facing is not None:
        step['facing'] = facing   # 往後倒、被打退：身體不轉向移動方向
    if rests_on:
        step['rests_on'] = rests_on   # 躺在哪個舞台物件上（遮擋檢查量身體離它多遠，NE-551）
    held = then if then in REASONS else pose if pose in REASONS else None
    if held:
        step.update(pose_reason=reason or REASONS[held][0], pose_support=support or REASONS[held][1])
    return step


def lights(state, time=0.0):
    return dict(do='fx', kind='lights', state=state, time=time)


def sfx(sound, volume=0.0):
    return dict(do='sfx', id=sound, volume=volume, jitter=0)


def wait(t):
    return dict(do='wait', time=t)


def camera(x, y, zoom, time=0.0, wait_for=False):
    return dict(do='camera', pos=[x, y], zoom=zoom, time=time, wait=wait_for)


def show(prop_id, visible=True):
    return dict(do='prop_visible', id=prop_id, visible=visible)


def prop_to(prop_id, to=None, angle=None, time=0.0, wait_for=False, ease=None):
    step = dict(do='prop_move', id=prop_id, time=time, wait=wait_for)
    if ease:
        step['ease'] = ease
    if to is not None:
        step['to'] = [round(to[0], 2), round(to[1], 2)]
    if angle is not None:
        step['angle'] = angle
    return step


# --- 前置：阿勇的結果與取帳 ----------------------------------------------------------------------------
FALL_POSE = 'lie_hurt'   # 一膝微彎、頭偏一側（stand>lie_hurt，ST-69 複審）
# lie_hurt 的骨盆比 lie 往後 4.6（骨架單位）：坐倒時骨盆落到腳跟後面、再往後躺，不往前滑；倒地的落點補回來，身體仍躺在 EGRET_LIE_X
FALL_ROOT_X = EGRET_LIE_X + (12.6 - 8.0) * SCALE
CUT_ROUTE = {'flag': 'yong_link_choice', 'equals': 'cut'}
UMBRELLA_HANDOFF = [474.0, FLOOR - 68.0]   # 阿勇跨半步到 452、小薇在 490，兩人中間（s13_contact_probe 量過都搆得到）
YONG_CHAIR_X = 172.0   # 面向右坐：臀部後緣靠到椅背（座面左端 x≈156，seat_contact_scan 量）
CHAIR = 'restraint_chair'


def xiaowei_holds_umbrella(x):
    """小薇一手扶著自己的小傘，傘尖點在地上。x 是她站的位置，面向左。"""
    return (prop_to(YELLOW, [x - 10.0, FLOOR - 1.0], angle=0.0), show(YELLOW), wait(.05),
            reach('xiaowei', 'xiaowei', prop=YELLOW, to=YELLOW_HANDLE, time=0, angle=.9),
            dict(do='prop_hold', id=YELLOW, actor='xiaowei', hand='front', point=YELLOW_HANDLE, follow_rotation=False))


def xiaowei_gives_umbrella():
    """keep 路，「傘給你拿」之後：她把傘往前遞，阿勇轉過來接住彎彎的傘柄，提在身側。"""
    return (
        reach('xiaowei', 'xiaowei', to=UMBRELLA_HANDOFF, time=.5, angle=.3),
        move('yong', [452.0, FLOOR], .5), dict(do='face', id='yong', dir=1),
        reach('yong', 'yong', prop=YELLOW, to=YELLOW_CROOK, time=.45, angle=.6),
        dict(do='prop_release', id=YELLOW), reach('xiaowei', 'xiaowei', release=True, time=.35, wait=False),
        dict(do='prop_hold', id=YELLOW, actor='yong', hand='front', point=YELLOW_CROOK, hang=YELLOW_MASS),
        carry('yong', 'yong', .05, time=.5),
    )


def medic_opening(*, keep):
    """救護員（keep 才有暫停閂與鑰匙的動作）與鷺登場；開場燈光。"""
    steps = [lights('on'), *(() if keep else (show(CHAIR),)),
             {**actor('medic', 'ch2_medic', 652, FLOOR, facing=-1, scale=SCALE, speaker='medic', weapon=''), 'layer': 0},
             {**actor('egret', 'egret/transport', 372, FLOOR, facing=1, scale=SCALE, speaker='egret', weapon=''), 'layer': LAYER['egret']},
             *xiaowei_holds_umbrella(490.0 if keep else 430.0), reveal(.8)]
    if keep:
        lock_grip = [28.5, 8.5]
        key_grip = [8.5, 12.5]  # 原鑰匙環的實心金屬邊，不取透明環心或齒尖。
        steps += [
            move('medic', [LOCK_POINT[0] + 14, FLOOR], 1.4),
            dict(do='face', id='medic', dir=-1),
            prop_to(LOCK, [LOCK_POINT[0] - 6 - lock_grip[0] * LOCK_SCALE, LOCK_POINT[1] + 8 - lock_grip[1] * LOCK_SCALE]),
            show(LOCK),
            reach('medic', 'ch2_medic', prop=LOCK, to=lock_grip),
            dict(do='prop_hold', id=LOCK, actor='medic', hand='front', point=lock_grip, follow_rotation=False),
            reach('medic', 'ch2_medic', to=LOCK_POINT), dict(do='prop_release', id=LOCK),
            sfx('mat_metal', -14), wait(.25),
            prop_to(KEY, [LOCK_POINT[0] - key_grip[0] * KEY_SCALE, LOCK_POINT[1] - key_grip[1] * KEY_SCALE]),
            show(KEY), reach('medic', 'ch2_medic', prop=KEY, to=key_grip),
            dict(do='prop_hold', id=KEY, actor='medic', hand='front', point=key_grip, follow_rotation=True),
            reach('medic', 'ch2_medic', to=LOCK_POINT, angle=1.5707963267948966, time=.3), wait(.2),
            reach('medic', 'ch2_medic', to=LOCK_POINT, angle=0, time=.3),
            reach('medic', 'ch2_medic', target_actor='medic', part='pelvis', to=[150.5, 40.5]),
            show(KEY, False), dict(do='prop_release', id=KEY),
            reach('medic', 'ch2_medic', release=True),
            move('medic', [652, FLOOR], 1.2), dict(do='face', id='medic', dir=-1),
        ]
    return tuple(steps)


def _open_gate(who, kind, walk=.6, hand='front'):
    """拉開鐵柵門：手握門板、滑到左邊靠著牆柱。"""
    return (move(who, [PANEL_POS[0] + PANEL_GRIP[0] * DOOR_SCALE + 10, FLOOR], walk), dict(do='face', id=who, dir=-1),
            reach(who, kind, hand=hand, prop=PANEL, to=PANEL_GRIP, time=.35),
            sfx('gate', -10),
            prop_to(PANEL, PANEL_OPEN, time=.8),
            move(who, [PANEL_OPEN[0] + PANEL_GRIP[0] * DOOR_SCALE + 8, FLOOR], .8, pose='walk'),
            reach(who, kind, hand=hand, release=True, time=.3))


def escort_steps(route):
    """小薇從家屬出口走出去：鷺站在原地攤手讓路，救護員開門後先出去，小薇跟著走，誰都不用穿過誰。
    keep：阿勇跟到門口停下看她走遠（取帳那句他在門口回頭講）。cut：阿勇綁在椅子上，整場都在。"""
    leaving = 3.6 if route == 'keep' else 4.4   # 小薇腿短：走到畫面外要這麼久，不能用趕的
    steps = [
        dict(do='gesture', id='egret', name='open_palm'),
        # 救護員拉開鐵柵門，先走出去等她
        *_open_gate('medic', 'ch2_medic'),
        move('medic', [MEDIC_OUTSIDE_X, FLOOR], 1.7, wait=False), wait(.7),
        # 傘比她的手到地面還長，走路要稍微提著；她起步才轉身，位置會跟著左右對調，所以寫轉身前的那一側
        *(() if route == 'keep' else (reach('xiaowei', 'xiaowei', to=[-11.0, -46.0], space='actor', angle=.9, time=.4, wait=False),)),
        move('xiaowei', [722, FLOOR], leaving, wait=False),
    ]
    if route == 'keep':
        steps.append(move('yong', [YONG_GATE_X, FLOOR], 3.0, wait=False))   # 取帳那一段從這裡接著講
    steps += [wait(leaving), *(() if route == 'keep' else (dict(do='prop_release', id=YELLOW), show(YELLOW, False))),
              dict(do='remove', id='xiaowei'), dict(do='remove', id='medic'),
              # 鍊子沒勾住：門板自己彈回去關上
              prop_to(PANEL, PANEL_POS, time=.35, wait_for=True), sfx('gate', -6)]
    if route == 'keep':
        steps += [dict(do='face', id='yong', dir=1), wait(.6)]
    return tuple(steps)


def egret_holds_umbrella(x):
    """鷺垂手提著收起的傘（傘尖朝下、離地一點）：先把傘放到手邊，手扣上傘柄再拿著。
    用靠鏡頭的手：遠側的手垂著時整隻被身體擋住，看不出傘是誰拿的（NE-531）。"""
    return (prop_to(CLOSED, [x - 2.5, FLOOR - 23.0], angle=0.0), show(CLOSED), wait(.12),
            reach('egret', '', prop=CLOSED, to=CLOSED_HANDLE, time=0, angle=DOWN),
            dict(do='prop_hold', id=CLOSED, actor='egret', hand='front', point=CLOSED_HANDLE, hang=CLOSED_MIDDLE),
            carry('egret', '', .05, time=0))


KEEP_ROUTE = {'not': CUT_ROUTE}
YONG_GATE_X = 568.0   # keep 路：阿勇站在裝卸機右端、牆柱前面（牆柱 x591～611 後面不站人），面向凜
# 取帳那段兩路都有阿勇這個演員（劇本分支只能放移動、轉身、道具與音效，不能各放一個演員）：
# 開場站在畫面左緣外（鏡頭 372／1.38 看得到 x140～604），cut 路就一直在那裡（綁在畫面外的椅子上，只出聲）；
# keep 路在開場淡入時移到門邊，講完那句自己出門，走到門外畫面右緣外。
YONG_OFFSTAGE_X = 60.0
YONG_OUTSIDE_X = 722.0
MEDIC_OUTSIDE_X = 740.0   # 門外、畫面右緣外：比小薇走到的地方再過去一點


def _staging_branch(when, steps):
    """只放走位、轉身、伸手、道具與音效的劇本分支。move 的 then 和劇本「接下一段」同名，分支裡不能帶；
    then 是 idle 時本來就是預設，直接拿掉。"""
    return dict(do='branch', when=when, steps=[
        {k: v for k, v in step.items() if not (k == 'then' and v == 'idle')} for step in steps])


def reveal(time):
    """人和手上的東西都擺好了才亮起來：段落在 ch2_source 標 dark=True，畫面從全黑開始（NE-530）。"""
    return dict(do='fade', to=0.0, time=time)


def rin_reads(hand_at, time=0.0):
    """凜站在帳桌前低頭看原帳：遠側的手按著頁角，近側的手指停在讀到的那一行。"""
    return (pose('rin', 'read'),
            reach('rin', 'rin', hand='back', prop=BOOK, to=BOOK_HOLD, time=time, angle=0.9),
            reach('rin', 'rin', prop=BOOK, to=hand_at, time=time, angle=0.9))


def cabinet_opening():
    """取帳：凜在帳桌前背對房間翻帳；鷺拿著傘走向裝卸機，觀眾看得到、凜看不到。
    cut 路的阿勇綁在畫面左緣外的椅子上，取帳那句從畫面外說。keep 路的阿勇還站在門邊（ST-69：不先走開再回來講話），
    講完那句才自己拉開鐵柵門出去（cabinet_keep_exit）。演員的安排見 YONG_OFFSTAGE_X。"""
    return (
        lights('on'),
        camera(372, 262, 1.38),
        _staging_branch(KEEP_ROUTE, [
            move('yong', [YONG_GATE_X, FLOOR], .05, pose='idle', wait=False),
            prop_to(YELLOW, [YONG_GATE_X - 1.0, FLOOR - 10.0], angle=0.0), show(YELLOW), wait(.3),
            reach('yong', 'yong', prop=YELLOW, to=YELLOW_CROOK, time=0, angle=DOWN),
            dict(do='prop_hold', id=YELLOW, actor='yong', hand='front', point=YELLOW_CROOK, hang=YELLOW_MASS),
            carry('yong', 'yong', .05, time=0)]),
        *rin_reads(BOOK_LINE[0]),
        *egret_holds_umbrella(420.0),
        reveal(.25),
        reach('rin', 'rin', prop=BOOK, to=BOOK_LINE[1], time=1.6, angle=0.9, wait=False),
    )


def cabinet_keep_exit():
    """keep 路：阿勇講完取帳那句，轉身拉開鐵柵門出去，門板彈回關上（下一段的門是關著的）。"""
    return (_staging_branch(KEEP_ROUTE, [
        wait(.4), *_open_gate('yong', 'yong', walk=1.3, hand='back'),
        move('yong', [YONG_OUTSIDE_X, FLOOR], 1.6),
        prop_to(PANEL, PANEL_POS, time=.35, wait_for=True), sfx('gate', -6), wait(.3)]),)


def cabinet_walk():
    """第二句之前：鷺從房間另一頭走到裝卸機旁。"""
    return (move('egret', [EGRET_X, FLOOR], 3.2, wait=False),)


# --- 主體：s13_fall ------------------------------------------------------------------------------------
LEVER_GRIP = LEVER_KNOB


def fall_opening():
    """拍 1～4：拉下斷電桿、長臂反彈掃中她、倒下、熄燈；凜轉身跑過來，在她頭頂外側雙膝跪下，一手扶肩、一手伸到胸口上方。"""
    return (
        lights('on'),
        *egret_holds_umbrella(EGRET_X),
        *rin_reads(BOOK_LINE[1]),
        camera(455 + FALL_DX * .5, 262, 1.36),
        reveal(.25), wait(.9),
        # 拍 1：近側的手提著傘、遠側的手往前拉下紅色斷電桿；嗡聲停半拍，長臂的煞車放開往回彈，掃中她的胸口
        reach('egret', '', hand='back', prop=LEVER, to=LEVER_GRIP, time=.55, angle=0.5),
        wait(.25),
        prop_to(LEVER, angle=LEVER_DOWN, time=.32, wait_for=True), sfx('switch', -4),
        # 拉到底就放手（長臂反彈前的半拍），被打中時手已經離開桿子：倒下時手不會還追著桿頭搆
        reach('egret', '', hand='back', release=True, time=.3, wait=False),
        wait(.45),
        sfx('mat_metal', -2),
        prop_to(ARM, angle=-3.2, time=.2, wait_for=True),
        sfx('melee_hit_heavy', -6), dict(do='fx', kind='shake', strength=2.5, time=.25),
        dict(do='prop_release', id=CLOSED), reach('egret', '', release=True, time=.2, wait=False),
        prop_to(CLOSED, CLOSED_DROPPED, angle=CLOSED_DROP_LEAN, time=.45),
        # 拍 2：被打退兩步、膝軟、坐倒再仰躺（stand>lie 的分段倒地：失衡、重心下降、軀幹落地、四肢跟隨）；
        # 長臂回彈到直立，晃兩下停住；吊燈和機器的燈先閃一下再熄
        move('egret', [FALL_ROOT_X, FLOOR], .44, pose=FALL_POSE, then=FALL_POSE, wait=False, facing=1,
             reason='被長臂打中胸口往後倒，落在裝卸機左邊的空地上。', support='背、臀、腳跟落在帳房地板 y296，在通風窗的光裡。'),
        # 凜聽到撞擊聲：手離開帳頁、抬頭，再轉過來
        reach('rin', '', release=True, time=.25, wait=False), reach('rin', '', hand='back', release=True, time=.25, wait=False),
        pose('rin', 'idle'),
        prop_to(ARM, angle=-1.25, time=.32, wait_for=True), dict(do='face', id='rin', dir=1),
        prop_to(ARM, angle=-1.72, time=.3, wait_for=True),
        prop_to(ARM, angle=ARM_STOWED, time=.35),
        sfx('power_down', -4), lights('flicker', .06), wait(.12), lights('on', .05), wait(.1), lights('off', .25),
        # 四肢跟著落定：遠側的手慢慢按到肚子上，近側的手留在身側
        reach('egret', '', hand='back', target_actor='egret', part='torso', to=TORSO_BELLY, time=.9, wait=False, angle=DOWN),
        wait(1.4),
        # 拍 3：凜轉身，跑三步，在鷺的頭頂外側雙膝跪下，身體朝右；鏡頭慢推到兩人的低角度近景
        # 往前一步看清楚，再跑過去
        move('rin', [RIN_READ_X + 14.0, FLOOR], .55, pose='walk'), wait(.3),
        camera(436 + FALL_DX, 271, 2.05, time=2.8),
        move('rin', [RIN_KNEEL_X, FLOOR], 1.05, pose='run', then='kneel_both',
             reason='跪坐在倒地的鷺頭側照看她，不跨過她。', support='雙膝與腳背都在帳房地板 y296，臀部坐在腳跟上。'),
        sfx('step_wood', -10),
        wait(1.3),   # 雙膝跪的過渡約 1 秒：跪穩了再伸手
        # 拍 4：遠側的手搭在她的肩頭（從肩後搭上去，不碰胸口）；近側的機械手放在自己腿上，等鷺抬手才迎上去（NE-585）
        reach('rin', 'rin', hand='back', target_actor='egret', part='torso', to=TORSO_SHOULDER_FAR, time=.8, angle=DOWN), wait(.4),
    )


def fall_grip():
    """拍 5：鷺從肩膀抬起前手，凜伸手迎上去，她抓住凜的手腕，輕輕拍兩下（第二句台詞之前）。"""
    # 抓在凜近側那隻手的腕根：hand 貼圖的腕關節在 (10, 36)
    wrist = [14.0, 36.0]
    pat = [30.0, 30.0]
    return (
        reach('rin', 'rin', to=RIN_HELD, time=.7, angle=0.0, wait=False),
        reach('egret', '', target_actor='rin', part='hand_front', to=wrist, time=.95, angle=-1.6),
        wait(.35),
        reach('egret', '', target_actor='rin', part='hand_front', to=pat, time=.2, angle=-1.6),
        reach('egret', '', target_actor='rin', part='hand_front', to=wrist, time=.2, angle=-1.6),
        reach('egret', '', target_actor='rin', part='hand_front', to=pat, time=.2, angle=-1.6),
        reach('egret', '', target_actor='rin', part='hand_front', to=wrist, time=.2, angle=-1.6),
    )


def fall_silence():
    """拍 6：鷺的手從凜的手腕上滑下來，落在地上；凜不動。只有雨，停四秒（鏡頭極慢地推近她的臉）。"""
    return (
        reach('egret', '', release=True, time=1.0, wait=False), wait(1.0),
        reach('rin', 'rin', release=True, time=1.4, wait=False),
        camera(430 + FALL_DX, 273, 2.25, time=4.4),
        wait(4.0),
    )


def fall_clear():
    """拍 7 之後～14 前半：凜蓋布、開門；灰衣人提著收折的擔架進來、放在她腳邊；兩人就位托住她，淡出；
    淡入時她已躺在擔架上、兩人握著頭尾的把手；綁帶與裝備袋；凜跪下撿起鷺的傘，起身。"""
    deck_side = [DECK_SIDE_X, DECK_LOW_Y]
    raised = [DECK_UNDER_X, DECK_HIGH_Y]
    carry_x = DECK_SIDE_X
    return (
        # 凜放開肩膀，看向門口；鏡頭先拉開，她再站起來
        reach('rin', 'rin', hand='back', release=True, time=.5), camera(442 + FALL_DX * .5, 262, 1.3, time=1.2), wait(.6),
        pose('rin', 'idle'), wait(.6),
        # 拍 8：到帳桌拿防水油布，回來從肩蓋到膝（臉露在外）
        # 站在油布右邊（油布在桌上 x 236～276）拿：站在它前面時，桌上的油布會疊在她的肩上（NE-551）；桌面在她腰的高度，不用彎腰
        move('rin', [TARP_PICK_X, FLOOR], 2.1),
        dict(do='face', id='rin', dir=-1), wait(.3),
        reach('rin', 'rin', prop=TARP_FOLDED, to=TARP_F_GRIP, time=.4, angle=3.14),
        dict(do='prop_hold', id=TARP_FOLDED, actor='rin', hand='front', point=TARP_F_GRIP, hang=TARP_F_MASS),
        carry('rin', 'rin', .3, wait=False), wait(.45),   # 手放下，油布提在身側（不舉在胸前）
        # 從她的頭頂外側蓋布（布在 x 450～524、她的頭在 432～455）：站在布的範圍裡時鋪在地上的布會蓋掉腳，站在頭旁會踩到她的頭
        move('rin', [HEAD_X - 26.0, FLOOR], 2.0),
        pose('rin', 'stoop'), wait(.5),
        dict(do='prop_release', id=TARP_FOLDED), show(TARP_FOLDED, False), reach('rin', 'rin', release=True, time=.3, wait=False),
        show(TARP_DRAPED), sfx('step_dirt', -18), wait(.7),
        pose('rin', 'idle'), wait(.4),
        # 走到鐵柵門，拉開，把鍊子勾到牆柱的掛鉤；門外的冷光和雨聲進來
        camera(470, 262, 1.4, time=2.0),
        move('rin', [PANEL_POS[0] + PANEL_GRIP[0] * DOOR_SCALE + 20, FLOOR], 2.0),
        dict(do='face', id='rin', dir=-1),
        reach('rin', 'rin', prop=PANEL, to=PANEL_GRIP, time=.35),
        sfx('gate', -8), prop_to(PANEL, PANEL_OPEN, time=.9),
        lights('door', 1.2),
        move('rin', [PANEL_OPEN[0] + PANEL_GRIP[0] * DOOR_SCALE + 15, FLOOR], .9),  # 退開一點，掛鍊子時手才伸得出去
        reach('rin', 'rin', release=True, time=.25),
        reach('rin', 'rin', to=[CHAIN_POS[0] + 2, CHAIN_POS[1] + 6], time=.4),
        show(CHAIN), sfx('rattle', -10), wait(.3),
        reach('rin', 'rin', release=True, time=.35),
        # 在裝卸機與門框之間等他們進來（556 會和放下擔架左端的前面那人疊在一起，NE-551）
        move('rin', [592.0, FLOOR], .8), dict(do='face', id='rin', dir=1),
        # 拍 9：兩個灰衣人從門外的光裡走進來，提著收折的擔架；看了凜一眼，點頭，不說話
        prop_to(DECK, [730.0 + CARRY_HAND - DECK_LEFT_GRIP[0] * DECK_SCALE, DECK_CARRY_Y]), show(DECK), show(LEGS_FOLDED),
        {**actor('porter_front', 'ch2_greycoat/transport', 730, FLOOR, facing=-1, scale=SCALE, speaker='', weapon=''), 'layer': LAYER['porter_front'], 'hands_still': True},
        {**actor('porter_rear', 'ch2_medic/transport', 730.0 + CARRY_HAND + (DECK_RIGHT_GRIP[0] - DECK_LEFT_GRIP[0]) * DECK_SCALE + CARRY_REAR, FLOOR, facing=-1, scale=SCALE * .96, speaker='', weapon=''), 'layer': LAYER['porter_rear'], 'hands_still': True},
        camera(475, 262, 1.4, time=1.6),   # 背景右緣在 x=704：鏡頭右緣不超過它
        reach('porter_front', 'ch2_greycoat', hand='back', prop=DECK, to=DECK_LEFT_GRIP, time=0, angle=1.4),
        reach('porter_rear', 'ch2_medic', prop=DECK, to=DECK_RIGHT_GRIP, time=0, angle=DOWN_LEFT),
        sfx('step_wet', -12),
        # 擔架由舞台和兩人同速移動、手扣在把手上（和推出門時一樣）：掛在手上的話會畫到凜與門框後面，放手那一下又跳到前面
        prop_to(DECK, [carry_x, DECK_CARRY_Y], time=3.0, ease='linear'),
        move('porter_front', [carry_x + DECK_LEFT_GRIP[0] * DECK_SCALE - CARRY_HAND, FLOOR], 3.0, wait=False),
        move('porter_rear', [carry_x + DECK_RIGHT_GRIP[0] * DECK_SCALE + CARRY_REAR, FLOOR], 3.0),
        dict(do='gesture', id='porter_front', name='nod'), wait(.4),
        # cut 路：畫面左緣外綁在椅子上的阿勇動了一下，椅子響一聲（導演稿 3.3 的替代做法）
        dict(do='branch', when=CUT_ROUTE, steps=[sfx('step_wood', -12), wait(.8)], else_steps=[wait(.8)]),
        # 拍 10：擔架低放（腳架收著，輪子著地），放在她腳邊
        # 兩人一邊跪下一邊把擔架放低，手扣在把手上跟著它往下
        pose('porter_front', 'low_kneel'), pose('porter_rear', 'low_kneel'),
        prop_to(DECK, deck_side, time=1.3, wait_for=False), wait(.85),
        # 前面那人背對擔架跪下，手往身後只搆得到這麼低：快著地時先鬆手
        reach('porter_front', 'ch2_greycoat', hand='back', release=True, time=.5, wait=False), wait(.75),
        reach('porter_rear', 'ch2_medic', release=True, time=.5),
        sfx('latch_bolt', -14), wait(.2),
        # 放下後直接起身走開（站起來時還在擔架的範圍裡，腳會被收起的擔架擋住）
        # 前面那人掀開油布摺好，放在一旁
        # 站在她頭頂外側與靴尖外側，不站在她身上（ST-69 複審）
        move('porter_front', [HEAD_X - 36.0, FLOOR], 1.8, wait=False),
        move('porter_rear', [FEET_X + 24.0, FLOOR], 1.8),   # 她的靴尖與收起的擔架之間
        move('rin', [RIN_WATCH_X, FLOOR], 1.4, wait=False),   # 後面那人走開，凜才往門口退（同時走會在門口撞在一起）
        dict(do='face', id='porter_front', dir=1), pose('porter_front', 'stoop'), wait(.5),
        show(TARP_DRAPED, False), prop_to(TARP_FOLDED, [HEAD_X - 70.0, FLOOR - png_size('tarp_folded')[1] * TARP_F_SCALE]), show(TARP_FOLDED),
        reach('egret', '', hand='back', release=True, time=.5, wait=False),   # 要托起她了：按在肚子上的手放回身側
        sfx('step_dirt', -18), pose('porter_front', 'idle'), wait(.3),
        # 拍 11：兩人就位——前面的跪在她頭後，近側手臂從腋下穿過去、後手托在另一側腋下；後面的跪在膝旁，一手托進膝窩下；
        # 凜退到擔架腳端外看著。前面的點兩次頭。抬起與放下不演（NE-501）：淡出（本段唯一一次），
        # 淡入時擔架已推到她身下、她仰躺在床墊上，兩人跪在頭尾兩端握著低把手。
        camera(504 + FALL_DX * .5, 264, 1.6, time=1.3),   # 前搬運工到擔架腳端外的凜都在畫面裡（x 304～704）
        move('porter_rear', [PORTER_REAR_X, FLOOR], .8, wait=False),   # 從靴尖往前一步，跪到膝旁
        move('porter_front', [PORTER_FRONT_X, FLOOR], 1.1), dict(do='face', id='porter_front', dir=1),
        dict(do='face', id='porter_rear', dir=-1), dict(do='face', id='rin', dir=-1),
        pose('porter_front', 'low_kneel'), pose('porter_rear', 'low_kneel'), wait(1.35),
        # 他跪在她頭後（在她後面一層），近側的手臂從她的腋下穿過來：這隻手臂要畫在她前面，才看得出是托著
        dict(do='part_layer', id='porter_front', parts=NEAR_ARM, over='egret'),
        dict(do='part_layer', id='porter_rear', parts=REACH_OVER, over='egret'),   # 扣綁帶、掛袋子的手都伸過她身上，掛完袋子才收回
        reach('porter_front', 'ch2_greycoat', target_actor='egret', part='torso', to=TORSO_ARMPIT, time=.6, wait=False, angle=DOWN),
        reach('porter_front', 'ch2_greycoat', hand='back', target_actor='egret', part='torso', to=TORSO_ARMPIT_BACK, time=.6, angle=DOWN),
        reach('porter_rear', 'ch2_medic', target_actor='egret', part='leg_front_upper', to=KNEE_HOLD, time=.6, angle=DOWN_LEFT),
        wait(.4),
        dict(do='gesture', id='porter_front', name='nod'), wait(.55), dict(do='gesture', id='porter_front', name='nod'), wait(.45),
        dict(do='fade', to=1.0, time=.45),
        # 黑畫面裡：放手；擔架推到她身下並架高（腳架張開），她仰躺在床墊上（陷進床墊 EGRET_SINK）；兩人起身站在頭尾兩端握把手
        dict(do='part_layer', id='porter_front', parts=NEAR_ARM, over=''),
        reach('porter_front', 'ch2_greycoat', release=True, time=0, wait=False), reach('porter_front', 'ch2_greycoat', hand='back', release=True, time=0, wait=False),
        reach('porter_rear', 'ch2_medic', release=True, time=0, wait=False), wait(.1),
        prop_to(DECK, raised, time=0), show(LEGS_FOLDED, False), show(LEGS),
        move('egret', [EGRET_LIE_X, EGRET_HIGH_Y + EGRET_SINK], .05, pose='lie_pillow', then='lie_pillow', facing=1,
             reason='鷺仰躺在架高的擔架床墊上，頭枕在枕墊。', support='背、臀、腿陷進擔架床墊（床墊正面畫在她前面），頭在枕墊上。', rests_on=DECK),
        pose('porter_front', 'idle'), pose('porter_rear', 'idle'), wait(1.2),   # 跪姿起身要一秒多，在黑幕裡做完
        move('porter_front', [FRONT_STAND_X, FLOOR], .05, pose='idle', then='idle', wait=False),
        move('porter_rear', [REAR_STAND_X, FLOOR], .05, pose='idle', then='idle'),
        dict(do='face', id='porter_front', dir=1), dict(do='face', id='porter_rear', dir=-1), wait(.15),
        reach('porter_front', 'ch2_greycoat', prop=DECK, to=DECK_LEFT_GRIP, time=.15, wait=False, angle=0.6),
        reach('porter_rear', 'ch2_medic', prop=DECK, to=DECK_RIGHT_GRIP, time=.15, angle=DOWN),
        wait(.2),
        dict(do='fade', to=0.0, time=.6),
        wait(1.1),
        # 拍 12～13：放開把手，站著扣綁帶（擔架在腰的高度）：前面的扣胸前，扣完回到頭端；後面的扣骨盆、掛裝備袋
        reach('porter_front', 'ch2_greycoat', release=True, time=.4, wait=False), reach('porter_rear', 'ch2_medic', release=True, time=.4),
        camera(470, 266, 1.6, time=1.0),
        move('porter_front', [STRAP_FRONT_X, FLOOR], .7), dict(do='face', id='porter_front', dir=1),
        reach('porter_front', 'ch2_greycoat', to=STRAP_CHEST_POINT, time=.45, angle=1.0),
        show(STRAP_CHEST), sfx('latch_bolt', -14), wait(.3),
        reach('porter_front', 'ch2_greycoat', release=True, time=.35),   # 手收回來才轉身走開：伸著手轉身，手會一格換到另一邊
        move('porter_front', [FRONT_STAND_X, FLOOR], .6, wait=False),
        move('porter_rear', [STRAP_REAR_X, FLOOR], .6), dict(do='face', id='porter_rear', dir=-1), dict(do='face', id='porter_front', dir=1),
        reach('porter_rear', 'ch2_medic', to=STRAP_HIPS_POINT, time=.45, angle=1.0),
        show(STRAP_HIPS), sfx('latch_bolt', -14), wait(.3),
        reach('porter_rear', 'ch2_medic', release=True, time=.3),
        move('porter_rear', [BAG_REAR_X, FLOOR], .6, facing=-1),   # 面向她退半步
        reach('porter_rear', 'ch2_medic', to=BAG_POINT, time=.4, angle=1.0),
        show(BAG), wait(.3),
        reach('porter_rear', 'ch2_medic', release=True, time=.35),
        # 扣完直起身，站在擔架另一側（手收回來，整個人都在鷺後面），不擋到在擔架尾端撿傘的凜的臉
        dict(do='part_layer', id='porter_rear', parts=NEAR_ARM, over=''),
        # 凜從門口走到傘的右邊（傘尖著地、幾乎直立靠在裝卸機前），彎腰握住傘柄
        move('rin', [RIN_UMBRELLA_X, FLOOR], .9), dict(do='face', id='rin', dir=-1),
        pose('rin', 'stoop'), wait(.6),
        reach('rin', 'rin', prop=CLOSED, to=CLOSED_HANDLE, time=.45, angle=1.38),
        dict(do='prop_hold', id=CLOSED, actor='rin', hand='front', point=CLOSED_HANDLE, follow_rotation=False),
        wait(.5),
        # 握著傘直起身；站穩後低頭看斷掉的傘骨
        pose('rin', 'idle'),
        reach('rin', 'rin', to=RIN_RISE_HOLD, time=.6, angle=1.6), wait(.6),
        # 拍 14：後面那人走過來，凜把傘舉到胸前遞過去（台詞在這裡）
        move('porter_rear', [HANDOFF_PORTER_X, FLOOR], 1.4), dict(do='face', id='porter_rear', dir=1),
        dict(do='face', id='rin', dir=-1),
        reach('rin', 'rin', to=HANDOFF_POINT, time=.5, angle=1.38),
    )


def transport_tail():
    """拍 14 後半～17：灰衣人接過傘塞進綁帶下；握住頭尾把手（擔架淡入時已架高）；推出門；凜扶著側欄跟到門檻，停下，放下手，雨打在她半邊臉上。"""
    out_x = DECK_UNDER_X + 330.0
    sill_x = DOOR_POS[0] + 30.0 - DECK_W
    return (
        reach('porter_rear', 'ch2_medic', prop=CLOSED, to=CLOSED_MIDDLE, time=.45, angle=0.63),
        dict(do='prop_release', id=CLOSED), reach('rin', 'rin', release=True, time=.35, wait=False),
        dict(do='prop_hold', id=CLOSED, actor='porter_rear', hand='front', point=CLOSED_MIDDLE, follow_rotation=False),
        carry('porter_rear', 'ch2_medic', .05, time=.4, wait=False),
        dict(do='gesture', id='porter_rear', name='nod'), wait(.5),
        # 走到擔架中段，把傘塞進綁帶下（擔架已經架高，站著就搆得到）
        dict(do='face', id='porter_rear', dir=-1), move('porter_rear', [TUCK_X, FLOOR], 1.4), dict(do='face', id='porter_rear', dir=-1),
        dict(do='part_layer', id='porter_rear', parts=REACH_OVER, over='egret'),   # 塞傘的手從她身上伸過來
        reach('porter_rear', 'ch2_medic', to=TUCK_POINT, time=.45, angle=1.0),
        dict(do='prop_release', id=CLOSED), show(CLOSED, False), show(TUCKED), reach('porter_rear', 'ch2_medic', release=True, time=.3),
        dict(do='part_layer', id='porter_rear', parts=NEAR_ARM, over=''),
        sfx('latch_bolt', -18),
        # 拍 15：兩人握住頭尾的把手；後面那人轉身在前面拉，凜走到擔架另一側
        reach('porter_front', 'ch2_greycoat', prop=DECK, to=DECK_LEFT_GRIP, time=.3, wait=False, angle=0.6),
        move('porter_rear', [DECK_UNDER_X + DECK_RIGHT_GRIP[0] * DECK_SCALE + REAR_PULL, FLOOR], .8, wait=False),
        move('rin', [DECK_UNDER_X + DECK_RAIL[0] * DECK_SCALE + RAIL_BEHIND, FLOOR], 1.8),   # 用走的，不要衝
        dict(do='face', id='porter_rear', dir=1), dict(do='face', id='rin', dir=1),
        # 拍 16：推向門口；凜一手扶著側欄
        reach('porter_rear', 'ch2_medic', hand='back', prop=DECK, to=DECK_RIGHT_GRIP, time=.3, angle=2.6),
        reach('rin', 'rin', prop=DECK, to=DECK_RAIL, time=.4, angle=0.9),
        camera(504, 264, 1.6, time=3.0),
        *_push(DECK_UNDER_X, sill_x, 3.2),
        # 輪子壓過門檻：顛一下
        prop_to(DECK, [sill_x, DECK_HIGH_Y - 2.0], time=.1, wait_for=True), sfx('mat_metal', -14),
        prop_to(DECK, [sill_x, DECK_HIGH_Y], time=.12, wait_for=True),
        # 拍 17：擔架出了門，進到雨裡；凜停在門檻上，扶側欄的手空了，放下
        reach('rin', 'rin', release=True, time=1.1, wait=False),
        *_push(sill_x, out_x, 2.6, rin=False),
        dict(do='remove', id='egret'), dict(do='remove', id='porter_front'), dict(do='remove', id='porter_rear'),
        show(DECK, False), show(LEGS, False), show(STRAP_CHEST, False), show(STRAP_HIPS, False), show(BAG, False), show(TUCKED, False),
        move('rin', [646.0, FLOOR], .9),
        camera(510, 265, 1.65, time=2.2),
        wait(2.4), sfx('amb_rain_light', -8), wait(1.8),
    )


def _push(from_x, to_x, time, *, rin=True):
    """擔架、躺在上面的鷺、推拉的兩人（與扶側欄的凜）一起往右移。"""
    dx = to_x - from_x
    steps = [prop_to(DECK, [to_x, DECK_HIGH_Y], time=time, ease='linear'),
             move('egret', [EGRET_LIE_X + (from_x - DECK_UNDER_X) + dx, EGRET_HIGH_Y + EGRET_SINK], time, pose='lie_pillow', then='lie_pillow', facing=1, wait=False, rests_on=DECK),
             move('porter_front', [to_x + DECK_LEFT_GRIP[0] * DECK_SCALE + FRONT_PUSH, FLOOR], time, wait=False),
             move('porter_rear', [to_x + DECK_RIGHT_GRIP[0] * DECK_SCALE + REAR_PULL, FLOOR], time, wait=not rin)]
    if rin:
        steps.append(move('rin', [to_x + DECK_RAIL[0] * DECK_SCALE + RAIL_BEHIND, FLOOR], time))
    return tuple(steps)
