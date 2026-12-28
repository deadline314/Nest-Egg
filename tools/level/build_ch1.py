#!/usr/bin/env python3
"""第一章「傘」的區域地圖產生器（ST-6）：輸出 data/levels/ch1_*.tres、ch1_*_map.json、環境主題、機關與音樂對應。

設計見 design/13-story-v2/CH01_LEVEL.md。地圖檔是可直接手改的資料，這個腳本是「設計稿」：
大幅調整版面後重新執行，並在輸出前檢查玩家站得住、出入口與道具落在地面上、主要路徑跳得過去。
用法：python3 tools/level/build_ch1.py
"""
import json
import copy
import math
import re
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from scenery_placement import prepare_props
from npc_prompt_translations import localized_prompt
from area_name_translations import AREA_NAMES
from portal_translations import localized_lock, localized_prompt as localized_portal_prompt
from encounter_translations import localized as localized_encounter_text
from level_kit import Grid, RouteState, PLAYER_JUMP_TILES, HEADROOM  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
LEVEL_DIR = os.path.join(ROOT, 'data', 'levels')
THEME_DIR = os.path.join(ROOT, 'data', 'environment', 'themes')
PROP_DIR = os.path.join(ROOT, 'data', 'props')
H = 24
TILE = 16

# ---------------------------------------------------------------------------
# 資源登記：legend 字元 -> 資源路徑。字元在全章通用，同一字元在不同區域代表同一種東西。
# ---------------------------------------------------------------------------
RES = {
    '⒧': 'res://data/npcs/ch1_ledger_box.tres',
    # 敵人
    'g': 'res://data/enemies/sweeper.tres',
    'k': 'res://data/enemies/collector_gunner.tres',
    'b': 'res://data/enemies/collector_brute.tres',
    'd': 'res://data/enemies/drone.tres',
    'w': 'res://data/enemies/watchdog.tres',
    'V': 'res://data/shops/ch1_pawn.tres',      # 老K的櫃台（買補給、典當、改裝）
    'n': 'res://data/npcs/ch1_old_k.tres',      # 場景人物（ST-12）：老K、鷺、阿梨（復原館、麵攤各一份）
    'E': 'res://data/npcs/ch1_egret.tres',
    'Y': 'res://data/npcs/ch1_ali_lounge.tres',
    'Q': 'res://data/npcs/ch1_ali_stall.tres',
    # 可調查的物件（ST-9）：交接櫃、當舖四件舊物的標籤、電話亭旁的耳機通訊；台詞在劇本的分派場景
    '⌑': 'res://data/npcs/ch1_handoff_cabinet.tres',
    'ⓦ': 'res://data/npcs/ch1_label_watch.tres',
    'ⓖ': 'res://data/npcs/ch1_label_guitar.tres',
    'ⓡ': 'res://data/npcs/ch1_label_raincoat.tres',
    'ⓕ': 'res://data/npcs/ch1_label_fare.tres',
    '⒰': 'res://data/npcs/ch1_umbrella_stand.tres',
    '⒟': 'res://data/npcs/ch1_duty_roster.tres',
    'ⓥ': 'res://data/npcs/ch1_lamp_voice.tres',
    # 序章（ST-16）：試貨區的老K、住宅目錄與復原服務單；訓練站見 TRAINING
    'ⓚ': 'res://data/npcs/ch1_old_k_prologue.tres',
    'ⓑ': 'res://data/npcs/ch1_old_k_backyard.tres',
    'ⓒ': 'res://data/npcs/ch1_old_k_counter.tres',
    'Ⓒ': 'res://data/npcs/ch1_prologue_catalog.tres',
    'Ⓢ': 'res://data/npcs/ch1_prologue_service_sheet.tres',
    'z': 'res://data/enemies/ch1_inspector.tres',  # 迷你頭目：收帳人·督察（傷會留著）；B 是引擎保留的頭目戰場字元
    # 道具
    'i': 'res://data/consumables/med_injector.tres',
    'e': 'res://data/consumables/shield_cell.tres',
    'c': 'res://data/props/credits_small.tres',
    'q': 'res://data/props/credits_large.tres',
    'u': 'res://data/weapons/melee/melee_dagger.tres',
    'f': 'res://data/story_items/doc_echo_flyer.tres',
    'o': 'res://data/story_items/doc_collection_notice.tres',
    'l': 'res://data/story_items/doc_dike_log.tres',
    'p': 'res://data/story_items/doc_rain_news.tres',
    't': 'res://data/story_items/doc_pawn_stub.tres',
    'y': 'res://data/story_items/ch1_data_disk.tres',
    # 可破壞物與機關
    'x': 'res://data/props/ch1_crate.tres',
    'X': 'res://data/props/ch1_secret_wall.tres',
    # 玩法線的機關（字元在每一章同義）。
    'σ': 'res://data/props/steam_valve.tres',
    '♨': 'res://data/props/steam_leak.tres',
    '♬': 'res://data/story_items/ch1_soup_ticket.tres',
    '⛒': 'res://data/props/ch1_market_roadblock.tres',
    '⛉': 'res://data/npcs/ch1_guard_cabinet.tres',
    '‼': 'res://data/props/suspended_crate_quiet.tres',
    '⁇': 'res://data/props/suspended_crate_brittle.tres',
    '┅': 'res://data/props/crumbling_walkway.tres',
    'A': 'res://data/props/ch1_switch_a.tres',
    'a': 'res://data/props/ch1_gate_a.tres',
    'R': 'res://data/props/ch1_switch_b.tres',
    'r': 'res://data/props/ch1_gate_b.tres',
    's': 'res://data/props/ch1_gate_c.tres',
    'v': 'res://data/props/ch1_gate_watchdog.tres',
    'W': 'res://data/props/ch1_flood_pit.tres',
    # 場地投擲物（NE-254）：撿起來丟；油桶被打中或丟中會燒引信爆炸。字元避開引擎保留字（# = ^ | ~ P C H B * & 與數字）
    'D': 'res://data/throwables/fuel_barrel.tres',
    '%': 'res://data/throwables/crate_small.tres',
    'I': 'res://data/throwables/pipe.tres',
    '@': 'res://data/throwables/concrete_chunk.tres',
    # 小遊戲（NE-562）：資料在 data/minigames/。
    '⚖': 'res://data/minigames/ch2_pawnshop_appraisal.tres',
}

# 出入口：字元 -> (id, 目標區域, 目標出入口, 模式, 提示, 鎖住提示, 外觀, 寬, 高)
# 模式 0＝互動、1＝走進就切換。目標區域留空＝鎖死的門。
# 輸出檔名的章節前綴：第二章的產生器（build_ch2.py）沿用這份工具時改成 'ch2'。
PREFIX = 'ch1'
AREA = lambda name: f'res://data/levels/{PREFIX}_{name}.tres'  # noqa: E731
PORTALS = {
    # 當舖
    'F': dict(id='pawn_front', to=AREA('street'), target='street_home', mode=0, prompt='{interact} 出門', style='door', w=32, h=68,   # 和第四章起同一扇前門一樣高，人過得去（NE-575）
              requires='ch1_shop_open', locked='老K還在等你。', farewell='ch1_b_street_in'),   # 換好鞋底的電池才出門（NE-637）；推門時老K問帶傘了嗎
    'S': dict(id='pawn_stairs', to=AREA('rooftop'), target='roof_stairs', mode=0, prompt='{interact} 上屋頂', style='ladder', w=20, h=152,
              requires='ch1_dinner_done', locked='老K在等你吃晚飯。'),
    # 後空地通巷底的後門：開場從巷子回來走這裡（NE-637），右邊三格就是店面的門洞，不用經過訓練靶。
    # 只進不出：開場的屋頂只走一次，之後（包括天亮那一版）後巷淹了水。
    '⇱': dict(id='pawn_back', to='', target='', mode=0, prompt='{interact} 後門', locked='後巷淹水了，走不過去。', style='door', w=38, h=68),
    # 後空地的練習場：想練才去（NE-637）。
    '⇲': dict(id='opening_yard', to=AREA('pawnshop'), target='pawn_back', mode=0, prompt='{interact} 回當舖', style='door', w=38, h=68,
              requires='ch1_ticket_found', locked='先看看箱子裡還剩什麼。'),
    '⇥': dict(id='prologue_exit', to=AREA('pawnshop'), target='pawn_range', mode=0, prompt='{interact} 回當舖', style='door', w=38, h=68,
              requires='ch1_shop_open', locked='器材還沒試完。'),
    '⇤': dict(id='pawn_range', to=AREA('prologue'), target='prologue_exit', mode=0, prompt='{interact} 去試新收的靶', style='door', w=38, h=68,
              requires='ch1_shop_open', locked='老K還在等你。'),
    # 鐵門的圖就是擺設 basement_door__locked_iron_door，出入口只留互動範圍，不再疊一個門框。
    'K': dict(id='pawn_basement', to='', target='', mode=0, prompt='{interact} 地下室', locked='地下室正在漏水，請別開門。', style='hidden', w=32, h=48),
    # 屋頂
    'T': dict(id='roof_stairs', to=AREA('pawnshop'), target='pawn_stairs', mode=0, prompt='{interact} 下樓', style='hidden', w=24, h=44),
    # 街道
    'h': dict(id='street_home', to=AREA('pawnshop'), target='pawn_front', mode=0, prompt='{interact} 回當舖', style='door', w=38, h=68),
    'j': dict(id='street_booth', to=AREA('booth_alley'), target='booth_street', mode=0, prompt='{interact} 電話亭巷', style='road', w=28, h=44),
    'N': dict(id='street_warehouse', to=AREA('warehouse'), target='wh_street', mode=0, prompt='{interact} 碼頭倉庫', style='door', w=32, h=68,
              requires='ch1_heard_brief', locked='先去屋頂找鷺。'),
    # 電話亭巷
    'J': dict(id='booth_street', to=AREA('street'), target='street_booth', mode=1, prompt='', style='road', w=20, h=44),
    # 倉庫
    'O': dict(id='wh_street', to=AREA('street'), target='street_warehouse', mode=0, prompt='{interact} 回街道', style='door', w=28, h=48),
    'U': dict(id='wh_vault', to=AREA('vault'), target='vault_prev', mode=0, prompt='{interact} 去倉庫深處', style='door', w=32, h=68),
    # 倉庫深處（保險庫與上層走道）
    'M': dict(id='vault_prev', to=AREA('warehouse'), target='wh_vault', mode=0, prompt='{interact} 回倉庫', style='door', w=32, h=68),
    'L': dict(id='wh_upper', to=AREA('handoff'), target='handoff_arrival', mode=0, prompt='{interact} 走上層通道去館外交接櫃', style='door',
              requires='ledger_disk_obtained', locked='盤還在保險箱裡。'),
    # 復原館外的交接櫃
    '↳': dict(id='handoff_arrival', to=AREA('vault'), target='wh_upper', mode=0, prompt='{interact} 回倉庫上層', style='door', w=32, h=68),
    '↦': dict(id='handoff_lounge', to=AREA('lounge'), target='lounge_handoff', mode=0, prompt='{interact} 進復原館', style='door', w=28, h=72,
              requires='ch1_handoff_done', locked='先去藍燈的櫃子交盤。'),
    # 復原館
    '↩': dict(id='lounge_handoff', to=AREA('handoff'), target='handoff_lounge', mode=0, prompt='{interact} 回館外交接櫃', style='door', w=24, h=72),
    'G': dict(id='lounge_exit', to=AREA('stall'), target='', mode=0, prompt='{interact} 去麵攤', style='door', w=32, h=68,
              requires='ch1_lounge_evening_done', locked='阿梨還有話跟你說。'),
    # 宵夜麵攤
    'Z': dict(id='stall_home', to=AREA('pawnshop_dawn'), target='pawn_front', mode=0, prompt='{interact} 回當舖', style='door', preview='ch1_c14_home',
              requires='ch1_supper_done', locked='先跟阿梨談好今晚的事。'),
}

# 序章訓練站（TrainingData）：字元 -> (檔名, 種類, 提示, 前置旗標, 完成旗標, 完成場景, 範圍, 高度, 額外欄位)
# 種類：0 走到、1 子彈打靶、2 近戰打靶、3 訓練器（格擋）、4 衝刺穿線。提示都是一句完整的話，按鍵依玩家設定顯示。
TRAINING = {
    '①': ('ch1_training_workbench', 0, '走到工作桌前。', '', 'ch1_prologue_bench_done', 'ch1_p02_talk', (20, 40), 8, {}),
    '②': ('ch1_training_platform', 0, '{jump} 跳上搬貨台', 'ch1_prologue_bench_done', 'ch1_prologue_jump_done', 'ch1_p02_tool', (24, 10), 8, {}),
    '③': ('ch1_training_range', 0, '走到後面的射擊線。', 'ch1_prologue_jump_done', 'ch1_prologue_range_reached', 'ch1_p03_range', (20, 48), 8, {}),
    '◎': ('ch1_training_target', 1, '{shoot} 打低處的靶', 'ch1_prologue_range_reached', 'ch1_prologue_shot_done', 'ch1_p03_hit', (22, 60), 56, {}),
    '◉': ('ch1_training_target_high', 1, '{jump} 跳上平台，打上面的靶', 'ch1_prologue_shot_done', 'ch1_prologue_high_shot_done', 'ch1_p03_high', (22, 60), 56, {}),
    '④': ('ch1_training_area', 0, '走到訓練器前面。', 'ability_block', 'ch1_prologue_trainer_reached', 'ch1_p04_intro', (20, 48), 8, {}),
    'Ⓓ': ('ch1_training_dummy', 2, '{melee} 打橡膠靶', 'ch1_prologue_trainer_reached', 'ch1_prologue_melee_done', 'ch1_p04_melee', (26, 56), 52, {}),
    'Ⓣ': ('ch1_training_trainer', 3, '{block} 亮燈時格擋', 'ch1_prologue_melee_done', 'ch1_prologue_guard_done', 'ch1_p04_guard', (52, 56), 52,
          {'fail_scene': 'ch1_p04_fall', 'fail_flag': 'ch1_prologue_fall_shown', 'fail_repeat_text': '機器停了，可以重新開始。',
           'localized_fail_repeat_text': {'en': 'The machine stopped. You can start again.', 'ja': '機械が止まった。もう一度始められる。'}}),
    'Ⓛ': ('ch1_training_dash', 4, '{dash} 衝過訓練線', 'ch1_prologue_shot_done', 'ch1_prologue_dash_done', 'ch1_p04_dash', (8, 56), 56, {}),
}

TRAINING_PROMPTS = {
    '走到工作桌前。': {'en': 'Walk up to the workbench.', 'ja': '作業台の前へ行く。'},
    '{jump} 跳上搬貨台': {'en': '{jump} Jump onto the loading platform', 'ja': '{jump} 荷台に跳び乗る'},
    '走到後面的射擊線。': {'en': 'Walk to the firing line in back.', 'ja': '奥の射撃線へ行く。'},
    '{shoot} 打低處的靶': {'en': '{shoot} Shoot the low target', 'ja': '{shoot} 低い的を撃つ'},
    '{jump} 跳上平台，打上面的靶': {'en': '{jump} Jump on the platform and shoot the high target', 'ja': '{jump} 足場に跳び乗って、上の的を撃つ'},
    '走到訓練器前面。': {'en': 'Walk up to the training machine.', 'ja': '練習台の前へ行く。'},
    '{melee} 打橡膠靶': {'en': '{melee} Hit the rubber dummy', 'ja': '{melee} ゴムの的を殴る'},
    '{block} 亮燈時格擋': {'en': '{block} Block when the light comes on', 'ja': '{block} ランプがついたらガード'},
    '{dash} 衝過訓練線': {'en': '{dash} Dash across the line', 'ja': '{dash} ダッシュで線を越える'},
}


# 只有貼圖、沒有材質檔的內牆：一個世界像素畫幾點。沒列的是 4（鋼板與橋墩，一塊 1.4～1.9 公尺）。
BARE_WALL_SCALE = {'basement_brick': 8, 'gray_brick': 8}


def material_scale(ident):
    """內牆貼圖一個世界像素畫幾點：材質檔的 texture_scale；牆上一塊磚才會是真的磚的大小。"""
    path = os.path.join(ROOT, 'data', 'environment', 'materials', f'{ident}.tres')
    if not os.path.exists(path):
        return BARE_WALL_SCALE.get(ident, 4)
    with open(path, encoding='utf-8') as handle:
        return int(re.search(r'^texture_scale = (\d+)', handle.read(), re.M)[1])


def write_training_files():
    for glyph, (name, kind, prompt, requires, done, scene, reach, height, extra) in TRAINING.items():
        w = TresWriter('TrainingData', 'res://data/scripts/training_data.gd')
        body = [f'script = ExtResource("{w.script_id}")', f'id = &"{name}"', f'kind = {kind}', f'prompt = {json.dumps(prompt, ensure_ascii=False)}',
                f'prompt_translations = Dictionary[String, String]({json.dumps(TRAINING_PROMPTS[prompt], ensure_ascii=False)})']
        if requires:
            body.append(f'requires_flag = &"{requires}"')
        body += [f'done_flag = &"{done}"', f'done_scene = &"{scene}"']
        for key in ('fail_scene', 'fail_flag'):
            if key in extra:
                body.append(f'{key} = &"{extra[key]}"')
        if 'fail_repeat_text' in extra:
            body.append(f'fail_repeat_text = {json.dumps(extra["fail_repeat_text"], ensure_ascii=False)}')
            body.append(f'localized_fail_repeat_text = Dictionary[String, String]({json.dumps(extra["localized_fail_repeat_text"], ensure_ascii=False)})')
        body += [f'reach = Vector2({reach[0]}, {reach[1]})', f'height = {height}.0']
        with open(os.path.join(PROP_DIR, f'{name}.tres'), 'w', encoding='utf-8', newline='\n') as f:
            f.write(w.render(body))
        RES[glyph] = f'res://data/props/{name}.tres'


# 鎖場遭遇用的動態字元（每個遭遇一個範圍字元、一個閘門字元）：希臘字母，不會和其他字元衝突。
DYN_POOL = list('αβγδεζηθικλμνξοπρστυφχψω')
DYN_RES = {}          # 字元 -> 資源路徑（輸出 legend 時用）
ENEMY_NAMES = {'g': '清掃兵', 'k': '收帳人槍手', 'b': '打手', 'd': '無人機', 'w': '看門狗', 'z': '督察', 'Ⓖ': '清掃兵'}
MAX_MEMBERS = 4        # 單場成員上限
MAX_ALIVE = 6          # 成員加一波增援的同屏上限
ENCOUNTER_DIR = os.path.join(ROOT, 'data', 'props')

CHAPTER = 'ch1_kasa'
# Original source widths (BG-17), not imported GPU texture widths. Preserve the
# authored world geometry when the import policy halves the raster resolution.
# 冷灰的暴雨城（BG-140）：同一張構圖，顏色換成鋼灰、窗光大半熄掉。改成冷硬色調的區域用這一組，其他區還沒走過，維持原本的。
BACKDROP = [("far_skyline_steel", 0.12, 300.0, 2560), ("mid_buildings_steel", 0.26, 320.0, 2560), ("near_foreground", 0.5, 360.0, 1280)]
SKY_SOURCE_WIDTH = 4096


# 本身就是走道的一格（會塌的走道，NE-420）：不檢查腳下有沒有地面。
WALKWAY_TILES = ('┅',)


class Area:
    """一個區域：格子網格加上道具清單、提示牌、光影與出入口。"""

    def __init__(self, ident, name, width, ground, *, height=H, **options):
        self.id = ident
        self.name = name
        self.w = width
        self.grid = Grid(width, height)
        if type(ground) is not int or not 0 < ground < height:
            raise ValueError(f'{ident}: ground {ground!r} outside 1..{height - 1}')
        self.h = height
        self.ground = ground
        self.route_gates = []
        self.route_supports = []
        self.props = []
        self.hints = []
        self.chars = set()
        self.zones = []          # (起點欄, 過渡欄, 光影 id)
        self.material_zones = []  # optional (起點欄, 材質 id)，其餘主題內容保持
        self.regions = []        # 材質覆蓋區（貨櫃…）
        self.slopes = []         # 斜坡（BG-164）
        self.stands = []         # 站得上去的東西是什麼（BG-163）
        self.triggers = []       # (欄, 場景 id)：地圖上的 & 劇情觸發點
        self.encounters = []     # 遭遇紀錄（設計報告與檢查用，見 encounter）
        self.combat = False      # 戰鬥區：要有迴圈／獎勵／秘密／地標／垂直空間（features）
        self.features = {}       # 例如 {'loop': '高路', 'secret': '裂縫牆', ...}
        self.group = ident       # 同一組的區域（一個地點切成幾張地圖）合起來要有完整的特色（迴圈、秘密…）
        self.options = options
        g = self.grid
        g.fill(0, 0, 0, self.h - 1, '#')
        g.fill(width - 1, width - 1, 0, self.h - 1, '#')
        g.fill(1, width - 2, ground, self.h - 1, '#')

    # --- 格子 -------------------------------------------------------------
    def block(self, x0, x1, y0, y1, c='#'):
        self.grid.fill(x0, x1, y0, y1, c)

    def clear(self, x0, x1, y0, y1):
        self.grid.fill(x0, x1, y0, y1, '.')

    def platform(self, x0, x1, y, kind="", why="", posts=()):
        """站得上去的一段。kind＝它是什麼（data/environment/stands.json）、why＝為什麼在這裡、posts＝落地柱在哪幾欄（BG-163）。"""
        self.grid.fill(x0, x1, y, y, '=')
        if kind:
            assert why, f'{self.id}: ({x0},{y}) 的 {kind} 沒寫為什麼在這裡'
            self.stands.append({'x0': x0, 'x1': x1, 'y': y, 'kind': kind, 'why': why} | ({'posts': list(posts)} if posts else {}))

    def bulk(self, x0, x1, y0, y1, kind, why, posts=()):
        """整塊實心、擋住路只能從底下鑽過去的東西（BG-163）：抽油煙機箱、架高的鐵櫃。"""
        self.grid.fill(x0, x1, y0, y1, '#')
        self.stands.append({'x0': x0, 'x1': x1, 'y': y0, 'kind': kind, 'why': why} | ({'posts': list(posts)} if posts else {}))

    def slope(self, x0, x1, y0, y1, why, kind="", posts=()):
        """斜坡（BG-164）：從 x0 欄左邊、第 y0 列的地面，走到 x1 欄右邊、第 y1 列的地面。why＝為什麼在這裡。
        斜線以下整格填實、以上清空；剩下那塊斜面由遊戲補。
        寫了 kind（stands.json 的種類）就是懸空的：只有上面踩得住，底下走得過去，格子不動（BG-167）。"""
        assert why and abs(y1 - y0) <= (x1 - x0 + 1) * 0.6, f'{self.id}: 斜坡 {x0}-{x1} 太陡或沒寫為什麼'
        if kind:
            self.slopes.append({'x0': x0, 'x1': x1, 'y0': y0, 'y1': y1, 'kind': kind, 'why': why} | ({'posts': list(posts)} if posts else {}))
            return
        for x in range(x0, x1 + 1):
            ends = [y0 + (y1 - y0) * (x - x0 + side) / (x1 - x0 + 1) for side in (0, 1)]
            top = math.ceil(max(ends) - 1e-6)
            self.grid.fill(x, x, min(y0, y1), top - 1, '.')
            self.grid.fill(x, x, top, max(y0, y1), '#')
        self.slopes.append({'x0': x0, 'x1': x1, 'y0': y0, 'y1': y1, 'why': why})

    def ceiling(self, x0, x1, rows):
        """室內屋頂：最上方 rows 列實心（有屋頂的欄＝室內，沒有雨、背牆畫成室內牆面）。"""
        self.grid.fill(x0, x1, 0, rows - 1, '#')

    def put(self, x, y, c):
        assert self.grid.at(x, y) in ('.', 'P'), f'{self.id}: ({x},{y}) 已有 {self.grid.at(x, y)!r}，放不下 {c!r}'
        self.grid.put(x, y, c)
        self.chars.add(c)

    def stand(self, x, c, row=None):
        """放在地面上（腳底在地面列的上方一格）。row 指定站立的列。"""
        self.put(x, (self.ground - 1) if row is None else row, c)

    def trigger(self, x, scene, row=None):
        """& 劇情觸發點：玩家由左往右越過時播放 scene（每輪一次）。只看欄；row 是標記放哪一列（那一欄的地面是實心時指定）。"""
        self.triggers.append((x, scene))
        self.stand(x, '&', row=row)

    def encounter(self, name, x0, x1, members, reinforcements=(), lock=False, slug='', gate_h=10, floor_row=None,
                  start_text='', clear_text='', start_scene='', max_lock=90.0):
        """一場遭遇（ST-11）。members：[(欄, 字元)] 或 [(欄, 字元, 列)]（站在平台上或飛行時指定列），放在 x0～x1 之間。
        lock 為舊版的波次區參數：保留 x0、x1 門位供舊地圖相容，正式普通遭遇不封路。
        波次區成員與增援（reinforcements：字元清單）全倒才算完成；設計輸出分開記錄 wave_zone 與 lock。
        floor_row：閘門與範圍字元站的列（預設地面上一列）。成員必須剛好是範圍內的所有敵人（check 會數）。"""
        placed = []
        for m in members:
            x, c = m[0], m[1]
            row = m[2] if len(m) > 2 else None
            assert x0 <= x <= x1, f'{self.id}/{name}: 成員 {c!r} 在 {x} 超出範圍 {x0}～{x1}'
            if row is None:
                self.stand(x, c)
            else:
                self.put(x, row, c)
            placed.append(c)
        record = {'name': name, 'x0': x0, 'x1': x1, 'lock': lock, 'members': placed, 'reinforcements': list(reinforcements)}
        if lock:
            assert (x1 - x0) % 2 == 0, f'{self.id}/{name}: 鎖場範圍的寬度要是奇數格（x0、x1 相差偶數）'
            for other in self.encounters:
                if other['lock'] and not (x1 < other['x0'] or x0 > other['x1']):
                    raise AssertionError(f'{self.id}/{name}: 鎖場範圍和 {other["name"]} 重疊')
            zone_char, gate_char = DYN_POOL.pop(0), DYN_POOL.pop(0)
            row = (self.ground - 1) if floor_row is None else floor_row
            self.put((x0 + x1) // 2, row, zone_char)
            self.put(x0, row, gate_char)
            self.put(x1, row, gate_char)
            assert slug.isascii() and slug, f'{self.id}/{name}: 鎖場需要英文代號 slug（資料檔名用）'
            key = f'{self.id}_{slug}'
            DYN_RES[zone_char] = f'res://data/props/{PREFIX}_enc_{key}.tres'
            DYN_RES[gate_char] = f'res://data/props/{PREFIX}_arena_{key}.tres'
            record.update(zone_char=zone_char, gate_char=gate_char, key=key, gate_h=gate_h, start_text=start_text, clear_text=clear_text,
                          start_scene=start_scene, max_lock=max_lock)
        self.encounters.append(record)

    def region(self, x0, x1, y0, y1, material, stairs=False):
        """stairs=True：這一塊是樓梯，露在上面的每一階蓋一條踏面（BG-163）。"""
        self.regions.append({"x0": x0, "x1": x1, "y0": y0, "y1": y1, "material": material} | ({"stairs": True} if stairs else {}))

    def lamp(self, x, y):
        self.grid.put(x, y, '*')

    def fixed_lamps(self, lamps, glow=1.0, energy=1.0, existing=False, color=None, flag=None, wall_shadow=True, emergency=False, radius=1.0, by_day=False):
        """補光用的燈（NE-462）：{(欄, 列): 燈具 id}。燈具寫進地圖（lamp_fixtures），遊戲裡不會是壞燈、不佔輪流換款的序號；
        glow／energy 小於 1 時壓低燈具的發光與光量（燈離鏡頭近、會過曝的時候）。existing＝那一格已經有燈，只指定款式。
        wall_shadow=False：這盞燈不投牆上的影子（裝在牆上、緊貼走道的燈，影子離人很遠又放得很大）。
        radius 小於 1：只照一小塊。燈的成本照面積算，補光只要照到那件東西（BG-140）。
        emergency=True：電池式緊急照明，所在位置有電時不亮、斷電才亮（NE-563）。"""
        for (x, y), fixture in lamps.items():
            if not existing:
                assert self.grid.at(x, y) == '.', f'{self.id}: lamp cell {x},{y} is {self.grid.at(x, y)!r}'
                self.lamp(x, y)
            else:
                assert self.grid.at(x, y) == '*', f'{self.id}: no lamp at {x},{y} to restyle (cell is {self.grid.at(x, y)!r})'
            self.map_extra = getattr(self, 'map_extra', {})
            spec = fixture if glow >= 1.0 and energy >= 1.0 and color is None and flag is None and wall_shadow and not emergency \
                else {'fixture': fixture, 'glow': glow, 'energy': energy}
            if radius < 1.0:
                spec = {'fixture': fixture, 'glow': glow, 'energy': energy, 'radius': radius} if isinstance(spec, str) else {**spec, 'radius': radius}
            if emergency:
                spec['emergency'] = True
            if by_day:   # 攤子自己開的燈，白天也亮（BG-149）
                spec = {**(spec if isinstance(spec, dict) else {'fixture': fixture, 'glow': glow, 'energy': energy}), 'by_day': True}
            if not wall_shadow:
                spec['wall_shadow'] = False
            if color is not None:
                spec['color'] = color   # 只在沒有光影區段的地方用（區段裡照區段的燈色）
            if flag is not None:
                spec['flag'] = flag     # 劇情旗標成立前燈是熄的
            self.map_extra.setdefault('lamp_fixtures', {})[f'{x},{y}'] = spec

    def hint(self, x, text, row=None):
        self.hints.append(text)
        self.put(x, (self.ground - 1) if row is None else row, str(len(self.hints)))

    def prop(self, ident, x, **kw):
        entry = {"id": ident, "x": x}
        entry.update(kw)
        if 'y' not in kw and 'ground' not in kw:
            entry['ground'] = True
        self.props.append(entry)

    def zone(self, start, profile, blend=12):
        self.zones.append((start, blend, profile))

    def _route_region(self, collection, name, rect, condition):
        if not isinstance(name, str) or not name:
            raise ValueError(f'{self.id}: route region needs a name')
        if len(condition) != 1 or next(iter(condition)) not in ('flag', 'mechanism', 'ability'):
            raise ValueError(f'{self.id}/{name}: specify exactly one flag, mechanism or ability')
        ident = next(iter(condition.values()))
        if not isinstance(ident, str) or not ident:
            raise ValueError(f'{self.id}/{name}: condition id must be nonempty')
        if len(rect) != 4:
            raise ValueError(f'{self.id}/{name}: expected x0,x1,y0,y1 rectangle')
        self.grid.rect(*rect)
        if any(r['name'] == name for r in self.route_gates + self.route_supports):
            raise ValueError(f'{self.id}/{name}: duplicate route region')
        collection.append({'name': name, 'rect': tuple(rect), 'condition': dict(condition)})

    def route_gate(self, name, rect, **condition):
        """An explicit closed gate occupies rect until its named fact is true."""
        self._route_region(self.route_gates, name, rect, condition)

    def route_platform(self, name, rect, **condition):
        """Support such as a raised raft exists only in the given mechanism state."""
        self._route_region(self.route_supports, name, rect, condition)

    # --- 檢查 -------------------------------------------------------------
    def solid_below(self, x, y):
        """格子 (x, y) 底下是不是站得住（實心或單向平台）。"""
        return y + 1 < self.h and self.grid.at(x, y + 1) in ('#', '=')

    def check(self, flying=('d',)):
        problems = []
        g = self.grid
        legend_chars = set(RES) | set(PORTALS) | set(DYN_RES)
        for y in range(self.h):
            for x in range(self.w):
                c = g.at(x, y)
                if c in ('P', 'C') or c in legend_chars or c.isdigit():
                    if c in flying or c in WALKWAY_TILES:
                        continue
                    if not self.solid_below(x, y):
                        problems.append(f'{self.id}: {c!r} 在 ({x},{y}) 腳下沒有地面')
                    elif y >= HEADROOM and any(g.at(x, y - k) == '#' for k in range(1, HEADROOM)) and c not in ('X', 'Ẋ'):
                        problems.append(f'{self.id}: {c!r} 在 ({x},{y}) 頭上沒有淨空')
        problems += self.check_encounters()
        return problems

    def check_encounters(self):
        """遭遇規則（design/13-story-v2/CH01_PACING_V2.md §5）：成員上限、同屏上限、鎖場範圍內的敵人剛好是成員。"""
        problems = []
        g = self.grid
        enemy_chars = set(ENEMY_NAMES)
        for e in self.encounters:
            if len(e['members']) > MAX_MEMBERS:
                problems.append(f'{self.id}/{e["name"]}: 成員 {len(e["members"])} 個，超過上限 {MAX_MEMBERS}')
            if len(e['members']) + len(e['reinforcements']) > MAX_ALIVE:
                problems.append(f'{self.id}/{e["name"]}: 成員加增援 {len(e["members"]) + len(e["reinforcements"])} 個，超過同屏上限 {MAX_ALIVE}')
            inside = sorted(g.at(x, y) for y in range(self.h) for x in range(e['x0'], e['x1'] + 1) if g.at(x, y) in enemy_chars)
            if e['lock'] and inside != sorted(e['members']):
                problems.append(f'{self.id}/{e["name"]}: 鎖場範圍內的敵人 {inside} 和宣告的成員 {sorted(e["members"])} 不一致')
            if not e['lock']:
                for other in self.encounters:
                    if other['lock'] and other['x0'] <= e['x0'] <= other['x1']:
                        problems.append(f'{self.id}/{e["name"]}: 開放遭遇落在鎖場 {other["name"]} 的範圍裡')
        return problems


def ramp_cells(area):
    """懸空的斜面（BG-167）每一欄踩在哪一格：算站在中間那個高度。"""
    return {(x, int(ramp['y0'] + (ramp['y1'] - ramp['y0']) * (x - ramp['x0'] + 0.5) / (ramp['x1'] - ramp['x0'] + 1)))
            for ramp in area.slopes if 'kind' in ramp for x in range(ramp['x0'], ramp['x1'] + 1)}


def reachable(area, start, targets, open_chars=('a', 'r', 's', 'v'), *, state=None):
    """簡化的平台可達性：從起點出發，能走、能跳（上 5 格、橫 7 格內）、能落下。回傳到不了的目標清單。
    不傳 state 的舊幾何檢查視閘門已開、水坑已滿，不能用來證明進度鎖。
    傳 RouteState 時只使用明示的門/支撐與移動界線；不自動開門或補浮橋。"""
    if state is not None:
        return _state_reachable(area, start, targets, state)
    if area.route_gates or area.route_supports:
        raise ValueError(f'{area.id}: declared route conditions require an explicit RouteState')
    g = area.grid

    def cell(x, y):
        if x < 0 or x >= area.w or y < 0 or y >= area.h:
            return '#'
        return g.at(x, y)

    def solid(x, y):
        return cell(x, y) == '#'

    pits = [(x, y) for x in range(area.w) for y in range(area.h) if cell(x, y) == 'W']
    raft = set()
    if pits:
        px = pits[0][0]
        for x in range(px - 5, px + 6):
            raft.add((x, 17))
    raft |= ramp_cells(area)

    def support(x, y):
        return solid(x, y + 1) or cell(x, y + 1) == '=' or (x, y + 1) in raft

    def free(x, y):
        return all(not solid(x, y - k) for k in range(HEADROOM))

    def land(x, y):
        # 從 (x, y) 往下落到第一個有支撐的位置；落出地圖回傳 None
        while y < area.h - 1 and not support(x, y):
            y += 1
        return (x, y) if y < area.h - 1 and free(x, y) else None

    seen = {start}
    stack = [start]
    while stack:
        x, y = stack.pop()
        for dx in range(-7, 8):
            nx = x + dx
            if nx < 1 or nx >= area.w - 1:
                continue
            for dy in range(-PLAYER_JUMP_TILES, 1):
                ty = y + dy
                if ty < 0 or solid(nx, ty) or not free(nx, ty):
                    continue
                if abs(dx) > 1 and dy == 0 and any(solid(x + (1 if dx > 0 else -1) * k, y) for k in range(1, abs(dx))):
                    continue
                if dy < 0 and any(solid(x, y - k) for k in range(1, -dy + 1)):
                    continue
                if support(nx, ty):
                    node = (nx, ty)
                elif dy == 0 and abs(dx) <= 1:
                    node = land(nx, ty)
                else:
                    node = land(nx, ty)
                if node and node not in seen:
                    seen.add(node)
                    stack.append(node)
    missing = []
    for c, (tx, ty) in targets:
        near = any((tx + ax, ty + ay) in seen for ax in (-1, 0, 1) for ay in (-1, 0, 1))
        if not near:
            missing.append(f'{area.id}: {c!r} 在 ({tx},{ty}) 到不了')
    return missing


def _state_reachable(area, start, targets, state):
    """Grid-route approximation using explicit barriers/support and nodes (x,y).

    Rise, horizontal clearance and landing are checked along each candidate move;
    this deliberately does not claim to simulate dash/air-jump timing or lifts.
    """
    if not isinstance(state, RouteState):
        raise ValueError(f'{area.id}: expected RouteState')
    blocked, supports = set(), ramp_cells(area)
    for records, cells, enabled in ((area.route_gates, blocked, False), (area.route_supports, supports, True)):
        for record in records:
            try:
                allowed = state.allows(record['condition'])
            except ValueError as error:
                raise ValueError(f'{area.id}/{record["name"]}: {error}') from error
            if allowed == enabled:
                x0, x1, y0, y1 = record['rect']
                cells.update((x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1))

    def inside(x, y):
        return 0 <= x < area.w and 0 <= y < area.h

    def solid(x, y):
        return not inside(x, y) or area.grid.at(x, y) == '#' or (x, y) in blocked

    def free(x, y):
        return all(not solid(x, y - k) for k in range(HEADROOM))

    def support(x, y):
        return solid(x, y + 1) or area.grid.at(x, y + 1) == '=' or (x, y + 1) in supports

    def land(x, y):
        while y < area.h - 1:
            if not free(x, y):
                return None
            if support(x, y):
                return x, y
            y += 1
        return None

    if start is None or len(start) != 2 or not inside(*start) or not free(*start) or not support(*start):
        raise ValueError(f'{area.id}/{state.name}: invalid standing start {start!r}')
    for name, point in targets:
        if len(point) != 2 or not inside(*point):
            raise ValueError(f'{area.id}/{state.name}: target {name!r} outside bounds: {point!r}')
    seen, pending = {tuple(start)}, [tuple(start)]
    jump = min(state.jump_tiles, area.h)
    span = min(state.jump_span, area.w)
    while pending:
        x, y = pending.pop()
        # The player can drop through one-way platforms; solid floors stay solid.
        below = (x, y + 1)
        if area.grid.at(*below) == '=' or below in supports:
            dropped = land(x, y + 2)
            if dropped is not None and dropped not in seen:
                seen.add(dropped)
                pending.append(dropped)
        for nx in range(max(1, x - span), min(area.w - 1, x + span + 1)):
            direction = 1 if nx >= x else -1
            for ty in range(max(HEADROOM - 1, y - jump), y + 1):
                if not all(free(x, yy) for yy in range(ty, y + 1)):
                    continue
                if not all(free(xx, ty) for xx in range(x, nx + direction, direction)):
                    continue
                node = land(nx, ty)
                if node is not None and node not in seen:
                    seen.add(node)
                    pending.append(node)
    return [f'{area.id}/{state.name}: {name!r} 在 ({x},{y}) 到不了'
            for name, (x, y) in targets
            if not any((x + dx, y + dy) in seen for dx in (-1, 0, 1) for dy in (-1, 0, 1))]


def write_tres_value(v):
    return json.dumps(v, ensure_ascii=False)


class TresWriter:
    """最小的 .tres 文字輸出：收集 ext_resource 與 sub_resource，最後組成檔案。"""

    def __init__(self, script_class, script_path):
        self.script_class = script_class
        self.exts = {}        # 路徑 -> (id, type)
        self.subs = []
        self.script_id = self.ext(script_path, 'Script')

    def ext(self, path, kind='Resource'):
        if path not in self.exts:
            base = os.path.basename(path).split('.')[0]
            self.exts[path] = (f'{len(self.exts) + 1}_{base}', kind)
        return self.exts[path][0]

    def sub(self, body_lines):
        sid = f'Resource_{len(self.subs)}'
        self.subs.append((sid, body_lines))
        return sid

    def render(self, resource_lines):
        total = len(self.exts) + len(self.subs) + 1
        out = [f'[gd_resource type="Resource" script_class="{self.script_class}" load_steps={total} format=3]', '']
        for path, (ident, kind) in self.exts.items():
            out.append(f'[ext_resource type="{kind}" path="{path}" id="{ident}"]')
        out.append('')
        for sid, body in self.subs:
            out.append(f'[sub_resource type="Resource" id="{sid}"]')
            out.extend(body)
            out.append('')
        out.append('[resource]')
        out.extend(resource_lines)
        return '\n'.join(out) + '\n'


# ---------------------------------------------------------------------------
# 機關與可破壞物的資料（只在檔案不存在時建立，之後可直接在編輯器調整）
# ---------------------------------------------------------------------------

def write_data_files():
    os.makedirs(PROP_DIR, exist_ok=True)
    files = {
        'ch1_crate.tres': ('BreakableData', 'res://data/scripts/breakable_data.gd', [
            'id = &"ch1_crate"', 'display_name = "貨箱"', 'look = 0', 'hint = "可以打破貨箱。"', 'max_health = 3',
            'size_tiles = Vector2i(2, 2)', 'color = Color(0.45, 0.4, 0.34, 1.0)', 'credit_drop = 10']),
        'ch1_secret_wall.tres': ('BreakableData', 'res://data/scripts/breakable_data.gd', [
            'id = &"ch1_secret_wall"', 'display_name = "裂縫牆"', 'look = 3', 'hint = "可以打破有裂縫的牆。"', 'max_health = 5',
            'size_tiles = Vector2i(1, 3)', 'color = Color(0.3, 0.34, 0.4, 1.0)']),
        # 街道的裂縫牆嵌在地面剖面的冷灰石牆裡：照自己的顏色砌塊，不取被剖面蓋住的地形貼圖（BG-124）。
        'ch1_street_secret_wall.tres': ('BreakableData', 'res://data/scripts/breakable_data.gd', [
            'id = &"ch1_street_secret_wall"', 'display_name = "裂縫牆"', 'look = 3', 'hint = "可以打破有裂縫的牆。"', 'max_health = 5',
            'size_tiles = Vector2i(1, 3)', 'color = Color(0.25, 0.27, 0.3, 1.0)', 'own_color = true']),
        'ch1_switch_a.tres': ('MechanismData', 'res://data/scripts/mechanism_data.gd', [
            'id = &"ch1_switch_a"', 'kind = 2', 'display_name = "閘 A 的拉桿"', 'hint = "{interact} 拉動鐵門旁的拉桿"',
            'color = Color(0.35, 0.88, 1, 1)', 'channel = &"flood_a"']),
        'ch1_gate_a.tres': ('MechanismData', 'res://data/scripts/mechanism_data.gd', [
            'id = &"ch1_gate_a"', 'kind = 1', 'display_name = "閘 A"', 'hint = "開關就在閘門旁邊。"',
            'color = Color(0.35, 0.88, 1, 1)', 'channel = &"flood_a"', 'size_tiles = Vector2i(1, 13)']),
        'ch1_switch_b.tres': ('MechanismData', 'res://data/scripts/mechanism_data.gd', [
            'id = &"ch1_switch_b"', 'kind = 2', 'display_name = "閘 B 的拉桿"', 'hint = "{interact} 拉動平台上的拉桿"',
            'color = Color(1, 0.76, 0.29, 1)', 'channel = &"flood_b"']),
        'ch1_gate_b.tres': ('MechanismData', 'res://data/scripts/mechanism_data.gd', [
            'id = &"ch1_gate_b"', 'kind = 1', 'display_name = "閘 B"', 'hint = "開關在高處的平台上。"',
            'color = Color(1, 0.76, 0.29, 1)', 'channel = &"flood_b"', 'size_tiles = Vector2i(1, 13)']),
        'ch1_gate_c.tres': ('MechanismData', 'res://data/scripts/mechanism_data.gd', [
            'id = &"ch1_gate_c"', 'kind = 1', 'display_name = "閘 C"', 'hint = "踏板在坑底。"',
            'color = Color(1, 0.35, 0.3, 1)', 'channel = &"flood_c"', 'size_tiles = Vector2i(1, 13)']),
        'ch1_gate_watchdog.tres': ('MechanismData', 'res://data/scripts/mechanism_data.gd', [
            'id = &"ch1_gate_watchdog"', 'kind = 1', 'display_name = "隔牆"', 'hint = "隔牆由看門狗守著。"',
            'color = Color(1, 0.55, 0.2, 1)', 'channel = &"watchdog_gate"', 'size_tiles = Vector2i(1, 13)']),
        'ch1_flood_pit.tres': ('MechanismData', 'res://data/scripts/mechanism_data.gd', [
            'id = &"ch1_flood_pit"', 'kind = 4', 'display_name = "水坑"', 'color = Color(0.35, 0.88, 1, 1)',
            'channel = &"flood_c"', 'size_tiles = Vector2i(11, 6)', 'rise_time = 1.8']),
    }
    for name, (cls, script, lines) in files.items():
        path = os.path.join(PROP_DIR, name)
        if os.path.exists(path):
            continue
        w = TresWriter(cls, script)
        body = [f'script = ExtResource("{w.script_id}")'] + lines
        with open(path, 'w', encoding='utf-8', newline='\n') as f:
            f.write(w.render(body))
        print('wrote', path)


# ---------------------------------------------------------------------------
# 區域設計
# ---------------------------------------------------------------------------

# 當舖後空地背後的鄰樓（BG-124）：預設是夜裡的紅磚（第一、五章）；白天的章節（第二到四章）照修前的配色用灰藍灰泥夾一棟紅磚，和白天灰色的街景一致。
PAWNSHOP_LOT_NIGHT = [(0, 'street_brick', '33', ['20'], '01'),
                      (8, 'street_brick', '213', ['212'], '010'),
                      (20, 'street_brick', '333', ['020'], '101')]
PAWNSHOP_LOT_DAY = [(0, 'street_slate', '33', [], '01'),      # 白天的鄰樓都是平房：上面露出修前就看得到的天空
                    (8, 'street_brick', '023', [], '010'),   # 後門＋卸貨鐵捲門：這一區的焦點
                    (20, 'street_slate', '3', [], '1'),
                    (24, 'street_wall', '00', [], '00')]      # 舊輪胎與後門上面是一段矮牆，露出天空


def dress_pawnshop_lot(a, wall_mover, touch_near, ground_mover, touch_far):
    """白天章節的後空地（BG-124）：焦點是鄰樓的後門與卸貨鐵捲門，後門上方的門燈（立面自帶、真的會照到門和地）；
    牆邊一件自己會動的（第 16 欄）、鐵捲門前一件碰到會動的（第 12 欄）、矮牆前一件自己會動的（第 28 欄）、
    灰泥牆前一件碰到會動的（第 21 欄）。排法三章一樣，部件各章用自己有的。"""
    for x, piece in ((16, wall_mover), (12, touch_near), (28, ground_mover), (21, touch_far)):
        a.prop(piece, x, y=a.ground - 1)   # 第 12～17 欄頭上有單向平台：明寫站在地面


def pawnshop_shell(a, lot=None, basement_door='basement_door__locked_iron_door', basement_react=None):
    """當舖的牆、門洞、擺設與燈（第一章晚上與第二章早上共用同一個空間）。人物、出入口與提示由各章自己放。
    basement_door：地下室的鐵門；門縫亮不亮是兩件擺設（_unlit 不亮，ST-97），basement_react 讓它照旗標換。"""
    # 店面的天花板壓低到第 13 列（NE-462，對齊過場舞台低矮、貨架頂到天花板的店）；廚房維持第 10 列（上屋頂的樓梯照這個高度）。
    a.ceiling(31, 78, 13)
    a.ceiling(79, 110, 10)
    # 室內牆面跟著過場舞台：後空地是鄰樓的紅磚，店面是深色木牆板，廚房是綠漆木牆板（NE-462）。
    a.interior_zones = [(0, 'brick'), (31, 'wood_panel'), (79, 'kitchen_green_panel')]
    a.block(31, 31, 10, 16)       # 後空地與店面之間（高 3 格的門洞）
    a.block(79, 79, 10, 16)       # 店面與廚房之間
    # 店面（NE-462 重做，對齊過場舞台 ch1_pawnshop_front）：深色木牆、兩側到頂的押品架、中間一條長木櫃台與黃銅收銀機，前門在右。
    # 進門左手的押品牆貼滿手寫標籤（懷錶、雨衣都在架上，船錢罐擺在牆頂），中間是鎖著的地下室門與牆上的舊樂器，
    # 櫃台上掛老K的規矩「什麼都收，不收命」；右邊是改槍工作檯（上方掛工具板）、另一面押品架、接漏水的桶與寄物箱，
    # 傘桶在櫃台與前門之間、往前門的路上（禾的規矩：借傘不用還）。
    a.prop('pawnshop_front__tag_wall', 33)
    a.prop('pawnshop_front__fare_jar', 37, dy=-100, support='prop', support_id='pawnshop_front__tag_wall', support_x=33)
    # 地下室的鐵門在櫃台左端的後牆（對齊過場舞台；第一章結尾老K從廚房走回店面，從這扇門下去）。
    a.prop(basement_door, 42, **({'react': basement_react} if basement_react else {}))
    a.prop('pawnshop_front__wall_instruments', 46, y=16, support='wall')
    a.prop('pawnshop_front__counter_register', 52)
    a.prop('pawnshop_front__locked_ledger_box', 53, dy=-36)
    a.prop('pawnshop_front__pawn_sign', 53, y=14, dx=-3, support='wall')
    a.prop('pawnshop_front__arms_workbench', 61)
    a.prop('radio_workbench__pegboard_tools', 62, y=15, support='wall')   # 工作檯上方的工具板：一看就是改槍的角落
    a.prop('pawnshop_front__tag_wall', 66, flip=True)   # 右側的押品架（舞台兩側都是到頂的貨架）
    a.prop('pawnshop_front__leak_bucket', 67)
    a.prop('pawnshop_front__crate_pile', 71)
    a.prop('harbor_street__umbrella_stand', 69)   # 櫃台與前門之間、往前門的路上（對齊過場舞台，凜走向前門會經過）；離前門五格，互動範圍才不重疊
    # 燈跟著要看的東西（NE-462）：押品牆、收押櫃台、工作檯與前門；中間留暗，焦點才跳得出來。
    for x in (36, 54, 62, 73):
        a.lamp(x, 13)
    a.platform(12, 17, 16)
    # 後空地（NE-462）：店後老K試當進來的槍的地方（序章的射擊線就在這裡）。左端是沙包擋彈牆（可以打破的貨箱擺在它前面），
    # 右邊一疊舊輪胎；擋彈牆上方與後門上各一盞壁燈，夜裡看得到院子與單向平台。第一到五章都用這個空間，各章沒有在後空地放自己的東西。
    a.prop('pawnshop_front__range_backstop', 3)
    # 後空地背後的鄰樓一棟一棟排（BG-114/BG-124）：原本紅磚的顏色與暖黃窗光，一棟一種窗；擋彈牆後面是空牆，
    # 單向平台背後一扇鐵捲門和一扇鐵窗，樓上只有一戶亮著燈；舊輪胎與後門那一段是安靜的磚牆。
    a.buildings = list(lot if lot is not None else PAWNSHOP_LOT_NIGHT)
    a.prop('pawnshop_front__tire_stack', 24)
    a.map_extra = getattr(a, 'map_extra', {})
    for x, y in ((3, 14), (29, 15)):   # 擋彈牆上方一盞、後門上一盞
        a.lamp(x, y)
        a.map_extra.setdefault('lamp_fixtures', {})[f'{x},{y}'] = 'bulkhead_wall'
    a.prop('pawnshop_kitchen__dish_cabinet', 81)
    a.prop('pawnshop_kitchen__water_urn', 83)
    a.prop('pawnshop_kitchen__dining_table', 90)
    a.prop('pawnshop_kitchen__lunch_left_for_today', 91, dy=-25)
    a.prop('pawnshop_kitchen__hanging_pans', 94, y=15)
    a.prop('pawnshop_kitchen__paper_shade_lamp', 91, y=11)   # 餐桌正上方；吊燈挪到碗櫃上面，不再疊在紙罩裡（BG-148）
    a.prop('common__soot', 97, y=17, dy=13, dx=4, support='wall')
    a.prop('pawnshop_kitchen__kettle_stove', 98)
    a.prop('pawnshop_kitchen__old_fridge', 102)
    a.prop('pawnshop_kitchen__tear_off_calendar', 100, y=16)
    # 牆上有人住的樣子（BG-140）：水缸上方是兩個人每天用的碗筷；餐桌後面的窗臺養著切剩的蔥；爐子上方的牆是多年燻黑的。
    a.prop('pawnshop_kitchen__bowl_shelf', 83, y=15, dx=-10, dy=8, support='wall')
    a.prop('pawnshop_kitchen__scallion_window', 90, y=16, dx=14, support='wall')
    for x in (82, 98, 106):
        a.lamp(x, 11)
    a.zone(0, 'rooftop')
    a.zone(30, 'pawnshop_warm', 6)


def build_pawnshop():
    """當舖由左到右：後空地（教學）→ 店面 → 廚房（晚飯、樓梯）。玩家從店面開始，教學之後一路往右走到屋頂。"""
    a = Area('pawnshop', '當舖', 112, 20, indoor=True)
    pawnshop_shell(a)
    # 店面
    a.stand(40, 'P')
    # 老K留著的四件舊物：架上的懷錶與雨衣、牆上的吉他、門邊的船錢罐，各自一張標籤（可選支線）。
    a.stand(34, 'ⓦ')
    a.stand(36, 'ⓡ')
    a.stand(48, 'ⓖ')
    a.stand(38, 'ⓕ')
    a.stand(43, 'K')
    a.stand(56, 'V')
    a.stand(53, '⒧')
    a.stand(71, 't')
    a.stand(67, 'c')
    a.stand(74, 'F')
    a.stand(69, '⒰')
    # 後空地（教學）x=1～30
    # BG-22：移動、跳、射擊、近戰、格擋、衝刺都在序章練過；後空地只留序章沒教的換彈與落下平台。
    # NE-462：換彈與落下平台不立看板（資訊減法 NE-510）：信用點放在單向平台正下方，站在平台上看得到、值得跳下去拿。
    a.stand(5, 'x')
    a.stand(9, 'x')
    a.stand(15, 'c')
    a.stand(28, '⇱')
    a.stand(21, '⇤')
    # 廚房 x=80～110：晚飯在入口，樓梯在最右
    a.trigger(82, 'ch1_b_dinner')
    a.stand(86, 'n')
    # 找老K、上屋頂找鷺由任務列與人物的互動提示帶路，不另立告示牌（BG-22）。
    a.stand(108, 'S')
    a.features = {'landmark': '當舖招牌與櫃台收銀機（x=52～64）：進門就看得到', 'reward': '兩處信用點（x=15 後空地的單向平台下、x=67 店面）'}
    return a


# 屋頂層後面的樓（BG-124）：凜站的這一層後緣是一道到腰的紅磚女兒牆，對街的樓退到牆後、一樓沉在牆下，樓與樓之間露出天空。
# 第二章屋頂茶座是同一個屋頂，照這一排另外排（build_ch2 的 build_rooftop）。
ROOFTOP_BUILDINGS = [(0, 'roof_across_brick', '000', ['135', '513', '351'], '000'),
                     (12, 'street_parapet', '00', [], '00'),            # 樓梯間的小屋後面露出天空
                     (20, 'roof_across_apartment', '0', ['1', '2', '1'], '0'),
                     (24, 'roof_across_brick', '00', ['66', '66', '66'], '00'),   # 對街一面沒有窗的磚造防火牆：繩捲掛鉤後面留一段安靜
                     (32, 'roof_across_apartment', '0', ['4', '2', '1', '2'], '0'),
                     (36, 'roof_across_apartment', '00', ['44', '21', '12'], '00'),   # 水塔前面是對街老公寓的上兩層（修前就是這樣）
                     (44, 'roof_across_apartment', '00', ['44', '12', '21', '12'], '00'),
                     (52, 'street_brick', '03', [], '01'),               # 水箱房：門高跟凜用得到的一樣
                     (60, 'roof_across_brick', '000', ['315', '153'], '000')]


def rooftop_shell(a):
    """屋頂的縫、冷氣機、擺設與燈（第一章與第二章共用）。"""
    a.clear(29, 31, 18, 21)        # 縫：寬 3 格、深 4 格，掉下去爬得上來
    a.block(14, 16, 16, 17)         # 冷氣機
    a.block(56, 58, 16, 17)
    a.prop('rooftop__stairwell_hut', 1)
    a.prop('rooftop__rusty_water_tank', 44)
    a.prop('rooftop__antenna_forest', 64)
    a.prop('rooftop__dish_pair', 9)
    # 雨水桶接樓梯間屋頂的落水管（BG-124）：原本單獨站在屋頂中段，桶子上面那截管子沒有接到任何東西。
    a.prop('rooftop__rain_collecting_barrel', 6, dx=5)
    a.prop('rooftop__torn_umbrella_tea', 37, dx=6)
    # 擺設總檢（NE-462，對齊過場舞台 ch1_rooftop）：舞台中間有一條曬衣繩，關卡補上（本機生成，深色工作衫與白毛巾）；
    # 折疊椅放在茶座左邊、不被柱子擋住，和破傘、兩杯茶湊成有人常在這裡坐的一角。
    a.prop('rooftop__folding_chairs_boxes', 34)
    a.prop('rooftop__clothesline', 48)
    a.lamp(12, 12)
    a.lamp(41, 12)
    a.lamp(66, 12)
    a.zone(0, 'rooftop')


def _build_rooftop_v1():
    a = Area('rooftop', '屋頂', 72, 18)
    rooftop_shell(a)
    a.stand(3, 'T')
    a.stand(5, 'P')
    a.stand(20, 'c')
    a.stand(62, 'c')
    a.trigger(34, 'ch1_b_roof')
    a.stand(54, 'E')
    a.features = {'landmark': '生鏽的水塔（x=44）：整個屋頂都看得到', 'reward': '兩處信用點（x=20 鷺的位置旁、x=62 天線叢前）'}
    return a


def _build_street_v1():
    """港區街道（ST-11 重設計）：市集口（安全）→ 掩護教學 → 格擋 → 鎖場「街心」→ 近戰與高路 → 空襲 → 鎖場「路障」（迷你頭目）→ 裂縫牆秘密房 → 倉庫門。
    逐場遭遇與設計理由見 design/13-story-v2/CH01_PACING_V2.md §3.1。"""
    a = Area('street', '港區街道', 208, 20)
    a.combat = True
    a.features = {
        'loop': '高路：從 x=122 的階梯平台上屋頂帶（列 10），沿路到 x=146 跳下回到街上',
        'reward': '屋頂帶上的大額信用點（x=139）：從街上就看得到，要繞階梯才拿得到',
        'secret': '路障高台東側牆面的裂縫牆（第二版 x=182，NE-458）：打破牆，高台裡的小房間有大額信用點',
        'landmark': '重生看板（x=102，整條街都看得到）',
        'vertical': '地面、平台、屋頂帶三層',
    }
    a.stand(4, 'P')
    a.stand(6, 'h')
    # 市集口（安全區）
    a.stand(22, 'f')
    a.stand(34, 'j')
    # 重要通訊會暫停移動，放在攀跳前的安全平地。
    a.trigger(40, 'ch1_g06_lamp')
    # 掩護教學（x=49～70）
    a.block(58, 59, 18, 19)
    a.encounter('接觸', 62, 70, [(66, 'g')])
    # 高台（x=72～86）：抬頭瞄準
    a.block(72, 73, 17, 19)
    a.platform(76, 81, 16)
    a.encounter('高台', 76, 86, [(78, 'g', 15)])
    # 格擋（x=84～90）
    a.trigger(82, 'ch1_g06_tip_slide')
    a.block(88, 88, 18, 19)
    a.encounter('格擋', 89, 90, [(90, 'k')])
    # 鎖場「街心」（x=92～118）：兩層平台與一架無人機，增援一名槍手
    a.platform(98, 103, 16)
    a.platform(106, 111, 13)
    a.block(113, 114, 18, 19)
    a.encounter('街心', 92, 118, [(98, 'g'), (111, 'g'), (104, 'd', 9)], reinforcements=['k'], lock=True, slug='plaza', gate_h=9,
                start_text='廣場有收帳人。', start_scene='ch1_k_plaza')
    a.stand(121, 'i')
    # 近戰與高路（x=122～147）
    a.trigger(120, 'ch1_g06_tip_blade')
    a.hint(123, '{melee} 終結頭上有青色菱形的敵人')
    a.block(127, 128, 18, 19)
    a.encounter('近戰', 124, 140, [(133, 'b')])
    a.platform(122, 125, 16)
    a.platform(127, 130, 13)
    a.platform(132, 146, 10)
    a.stand(139, 'q', row=9)
    a.encounter('高路', 141, 146, [(143, 'g', 9)])
    # 空襲（x=142～150）
    a.encounter('空襲', 147, 150, [(148, 'd', 13)])
    # 鎖場「路障」（x=152～182）＝迷你頭目：督察、兩名槍手；增援一名清掃兵
    a.trigger(149, 'ch1_g06_tip_collector')
    a.block(160, 161, 17, 19)
    a.platform(164, 169, 15)
    a.block(171, 172, 18, 19)
    a.platform(175, 179, 15)
    a.encounter('路障', 152, 182, [(168, 'z'), (166, 'k', 14), (177, 'k', 14)], reinforcements=['g'], lock=True, slug='blockade', gate_h=9,
                start_text='前面有收帳人在搜人。', start_scene='ch1_k_blockade')
    a.stand(185, 'o')
    a.stand(184, 'c')
    # 碼頭路（x=183～207）：裂縫牆的秘密房與倉庫的門。第二版版面（ch1_layout_v2.json）把秘密房挖進路障高台的東側牆面
    # （x=176～181、第 49～51 列），裂縫牆在高台牆面 x=182，信用點在房裡 x=179（NE-458）。
    a.block(187, 199, 16, 19)
    a.clear(187, 193, 17, 19)
    a.put(187, 19, 'X')
    a.stand(191, 'q', row=19)
    a.stand(203, 'c')
    a.stand(204, 'N')
    a.trigger(183, 'ch1_g06_clear')
    a.encounter('出口伏擊', 183, 187, [(184, 'd', 14)])
    a.stand(188, 'e')
    # 場地投擲物（NE-254）：街心的油桶在兩層平台之間，引敵人靠近再射爆；路障前備好鐵管、箱子與另一個油桶。
    a.stand(95, '%')
    a.stand(96, '%')
    a.stand(104, 'D')
    a.stand(155, 'I')
    a.stand(157, '%')
    a.stand(165, 'D')
    # 道具：背景立面
    # 直式霓虹招牌拿掉（NE-462）：這段街的立面只有三、四格高，掛不上六格高的招牌；立在人行道上像柱子，第 178 欄那塊還擋在路障的戰鬥線上。
    # 這條街（NE-462 重做）：當舖到碼頭倉庫的主路，白天是市集口、夜裡漲水；住的是碼頭工人、擺攤的、付不起房租的人，收帳人在這裡巡、貼通知單。
    # 每段一個焦點：一出當舖就是被收帳人鍊住、貼滿通知單的攤子（在街燈下，先讓玩家看到收帳人做了什麼）；中段是聊天的兩位街坊與復原排隊牌，
    # 往裡是收攤前的魚販推車（自己有燈）；沒有燈的擺設放在街燈下，暗處的東西一眼認不出來。
    # 戰鬥段一畫面最多兩件：電線桿、重生看板（地標）、冒蒸汽的人孔、排水線的水位尺（每晚漲水），路障上是收帳人的收帳桌；碼頭路倉庫門口一座拖上岸修的浮標燈（自己有燈；錨試過，暗處只剩一團輪廓）。
    a.prop('harbor_street__chained_stall', 14)
    a.prop('harbor_street__restore_queue_sign', 23)
    a.prop('harbor_street__fish_cart_street', 39)   # 等比放大到棚子高過頭（BG-124），寬到門邊為止
    a.prop('harbor_street__pole_wire_knot', 54)
    a.prop('harbor_street__rebirth_billboard', 102, y=8)
    a.prop('harbor_street__steam_manhole', 112)   # 食堂櫃台前面
    a.prop('harbor_street__tide_gauge', 144)
    a.prop('neon_market__debt_desk', 172)
    a.prop('night_harbor__buoy_lamp', 200)
    # The first combat tutorial's existing lamp is supported by the pole at 54.
    # Its old row-8 position sat above the pole and barely lit the player's body.
    a.lamp(54, 12)
    # 街燈的高度約 4 公尺（主角身高的兩倍多）：第 8 列的桿子有主角的三倍高，使用者覺得太高（BG-36）。
    for x in (11, 31, 78, 104, 126, 150, 176, 201):
        a.lamp(x, 12)
    a.zone(0, 'street_market')
    a.zone(172, 'street_market_creature', 4)
    a.zone(181, 'street_harbor', 14)
    a.material_zones = [(0, 'asphalt'), (76, 'street_asphalt'), (82, 'asphalt'),
                        (98, 'street_asphalt_platform'), (104, 'asphalt'),
                        (122, 'street_asphalt'), (126, 'asphalt'),
                        (164, 'street_asphalt'), (170, 'asphalt')]
    return a


def build_booth_alley():
    a = Area('booth_alley', '電話亭巷', 56, 20)
    a.stand(4, 'J')
    a.stand(6, 'P')
    a.stand(26, 'C')
    a.stand(29, 'ⓥ')
    a.hint(22, '{interact} 在電話亭備份')
    a.stand(18, 'c')
    a.stand(44, 'c')
    a.stand(36, 'p')
    a.prop('anchor_phone_booth__shutter_graffiti', 8)
    a.prop('anchor_phone_booth__trash_bags', 13)
    a.prop('anchor_phone_booth__news_rack', 34)
    # 擺設總檢（NE-462）：巷尾的備份狀態燈箱自己亮（它是燈箱），腳踏車靠在它旁邊才看得到；指示牌指向巷尾的復原室。
    a.prop('anchor_phone_booth__leaning_bicycle', 46)
    a.prop('anchor_phone_booth__restore_arrow_sign', 48)
    a.prop('anchor_phone_booth__backup_kiosk', 51)
    # Keep the whole 66 px poster below the visible facade, not in the sky.
    a.prop('anchor_phone_booth__poster_wall', 28, y=19)
    # 路燈只留電話亭那一盞（BG-148）：原本五格內立了兩根；落水管接到屋簷，水才有地方來。
    a.prop('anchor_phone_booth__gutter_downpipe', 20)
    for y in (13, 14):
        a.prop('pipe_vertical', 20, y=y, dx=6, dy=4, support='wall')
    a.lamp(26, 11)
    a.zone(0, 'alley_calm')  # 安全的小巷：和街道同一片夜色，但光較平、沒有閃電
    # 一棟一棟排好的樓（BG-114）：巷子是街道那幾棟樓的背面，用街道同一套牆（原本的捲門牆與公寓牆的零件與顏色）。
    # 後門、捲門、排水管與空牆為主，亮窗只在樓上住戶集中一組；棟與棟之間是矮牆，上面露出天空。
    a.buildings = [(0, 'street_market', '015', ['202', '010'], '012'),  # 巷口的公寓背面：後門、信箱，樓上一戶亮著燈
                   (12, 'street_wall', '00', [], '00'),                  # 垃圾袋靠著矮牆，上面看得到天空
                   (20, 'street_flat', '344', ['030'], '010'),          # 排水管旁的小窗；電話亭與海報背後是空牆，樓上一戶亮著燈
                   (32, 'street_wall', '0', [], '0'),                   # 報架前的矮牆
                   (36, 'street_market', '458', ['000'], '011'),        # 打烊的店：捲門，腳踏車靠在旁邊的空牆
                   (48, 'street_flat', '40', ['21'], '01')]             # 巷尾的復原室：備份亭旁的門，樓上住戶亮著燈
    # 巷尾那段不只是一面牆（BG-124）：捲門上方一盞真的照到牆與地的鵝頸燈、店家丟在捲門前的垃圾袋（走過會被碰動）、
    # 隔壁窗下的冷氣機組（指示燈在閃），其餘留白。落水管只有第 20 欄那一根：這一段已經有它和閃爍的路燈兩個會動的。
    a.prop('anchor_phone_booth__trash_bags', 38)
    a.prop('rain_chase_alley__ac_stack', 42)
    a.fixed_lamps({(38, 14): 'gooseneck_sign'}, glow=0.7, energy=0.45)   # 巷子的夜色要留著：燈只照亮捲門前那一片
    a.features = {'landmark': '備份亭與復原箭頭（x=48～51）：巷子盡頭發光的電話亭', 'reward': '兩處信用點（x=18、x=44）'}
    return a


def build_warehouse_full():
    """碼頭倉庫整張（ST-11 重設計；ST-14 切成前後兩個區域，見 build_warehouse_pair）：前廳（看門狗＝迷你頭目 A）→ 閘門廳（機關與水坑）→ 保險箱（鎖場，迷你頭目 B）→ 上層走道（鎖場）。
    逐場遭遇與設計理由見 design/13-story-v2/CH01_PACING_V2.md §3.2。"""
    a = Area('warehouse', '碼頭倉庫', 244, 17, indoor=True)
    a.combat = True
    a.features = {
        'loop': '保險箱旁的階梯平台（x=168～181）：上去走上層走道，也可以從平台跳回下層走道',
        'reward': '貨櫃堆頂的醫療針（x=24）：前廳一進來就看得到，要爬貨櫃，上面有槍手守著',
        'secret': '下層走道盡頭的裂縫牆（x=234）：打破牆進去有大額信用點',
        'landmark': '吊車鏈條與探照燈（前廳，x=11～34）',
        'vertical': '地面、貨櫃頂、上層走道三層',
    }
    a.ceiling(1, 242, 4)
    # 前廳（看門狗廳）x=1～72
    a.stand(3, 'O')
    a.stand(4, 'P')
    # 頭目前的電話亭（NE-461）：進門就在旁邊。死在看門狗手上從這裡醒來，走過已清空的前廳約 4 秒就看得到牠睡在狗屋；
    # 離牠 53 格（醒來距離 16 格）。第 5 欄是離貨櫃頂槍手剛好 18 格的位置，再往右就違反「電話亭周圍 18 格不放敵人」。
    a.stand(5, 'C')
    a.trigger(10, 'ch1_g07_dog')
    a.stand(9, 'i')
    a.block(14, 19, 14, 16)       # 貨櫃（掩護與平台）
    a.region(14, 19, 14, 16, 'container_red')
    a.block(22, 25, 12, 16)
    a.region(22, 25, 12, 16, 'container_blue')
    a.block(46, 49, 14, 16)
    a.region(46, 49, 14, 16, 'container_green')
    a.encounter('貨櫃頂', 20, 26, [(23, 'k', 11)])
    a.stand(24, 'i', row=11)
    a.encounter('前廳左', 28, 34, [(30, 'g')])
    a.encounter('前廳右', 36, 42, [(38, 'g')])
    a.encounter('吊車下', 44, 50, [(47, 'k', 13)])
    a.encounter('看門狗', 52, 60, [(58, 'w')])      # 迷你頭目 A：不鎖場，傷會留著（NE-253：鍊子地盤的左緣剛好在貨櫃右邊）
    a.stand(28, 'c')
    a.stand(66, 'c')
    a.stand(68, 'c')
    a.stand(73, 'v')
    a.prop('dock_warehouse__watchdog_dock', 58)
    # 場地投擲物（NE-254）：看門狗地盤兩側各一個油桶（丟進地盤或趁牠撲過來時射爆），閘門廳前有鐵管、箱子與高處的水泥塊。
    a.stand(56, 'D')
    a.stand(61, 'D')
    a.stand(41, 'I')   # 這三件在現在的地圖搬到第 34～36 欄，讓開看門狗的鐵門（ch1_layout_v2.json 的 legacy_layout，NE-606）
    a.stand(43, '%')
    a.stand(44, '%')
    a.put(46, 13, '@')
    a.prop('dock_warehouse__hoist_chain', 34, y=9)
    a.prop('dock_warehouse__searchlight_post', 11)
    # 擺設總檢（NE-462）：棧板移到門口探照燈下（等著進倉的貨；原本在鐵管與箱子後面，和投擲物搶眼）；
    # 警示燈移出第 52～56 欄的保留區，放在看門狗地盤的右緣、隔牆前。
    a.prop('dock_warehouse__wrapped_pallets', 8)
    a.prop('dock_warehouse__rotating_beacon', 65)
    # 閘門廳 x=74～160
    a.stand(77, 'C')
    a.stand(83, 'A')
    a.stand(84, 'l')
    a.stand(90, 'a')
    a.encounter('開關守衛', 93, 96, [(95, 'b')])
    a.stand(108, 'D')   # NE-254：閘門廳的油桶與箱子，給後面兩名清掃兵
    a.stand(110, '%')
    a.block(97, 99, 14, 16)
    a.region(97, 99, 14, 16, 'container_rust')
    a.block(101, 103, 12, 16)
    a.region(101, 103, 12, 16, 'container_red')
    a.platform(105, 110, 11)
    a.put(107, 10, 'R')
    a.encounter('高處無人機', 98, 110, [(108, 'd', 6)])
    a.stand(112, 'r')
    a.stand(113, 'c')
    a.encounter('坑前', 114, 116, [(114, 'b'), (116, 'k')])
    a.trigger(117, 'ch1_g10_pit')
    a.trigger(119, 'ch1_g10_pit2')
    # 水坑：寬 11（x=118～128）、深 6（列 17～22），坑底在第 23 列
    a.clear(118, 128, 17, 22)
    a.stand(123, 'W', row=22)
    a.encounter('坑上', 119, 128, [(123, 'd', 7)])
    a.stand(133, 's')
    a.trigger(135, 'ch1_g10_cross')
    a.prop('dock_warehouse__floor_switch_plate', 121, y=22, dx=-3)
    a.prop('dock_warehouse__water_pump', 86, react='pump_case_service')
    # The same glyph belongs to different actors in later chapters.
    DYN_RES['ⓟ'] = 'res://data/npcs/ch1_pump_service.tres'
    a.stand(86, 'ⓟ')
    a.prop('dock_warehouse__float_drum_crate', 106, y=10)
    a.encounter('坑對岸', 134, 140, [(137, 'g'), (140, 'g')])
    # 保險箱 x=142～166：鎖場，迷你頭目 B（督察），資料盤在裡面
    a.block(150, 151, 14, 16)
    a.platform(158, 163, 13)
    a.encounter('保險箱守衛', 142, 166, [(157, 'z'), (148, 'k')], reinforcements=['b'], lock=True, slug='vault', gate_h=13,
                start_text='有人守著保險箱。', start_scene='ch1_k_vault')
    a.stand(160, 'y')
    a.stand(146, 'c')
    a.stand(167, 'i')
    a.trigger(168, 'ch1_g10_disk')
    a.prop('dock_warehouse__open_container', 143)
    # 倉庫深處原本只有一個貨櫃：補上倉庫自己的物件（棧板、警示燈、探照燈），都貼地、放在戰鬥落點之外。
    a.prop('dock_warehouse__wrapped_pallets', 153)
    # 上層走道：階梯平台通往右側的高處走道
    a.platform(168, 171, 14)
    a.platform(173, 176, 12)
    a.platform(178, 181, 10)
    # 大廳地面多三名守衛（BG-154）：街道減下來的敵人移到這裡，原本整個大廳只有一架無人機。
    a.encounter('階梯', 169, 181, [(172, 'd', 9), (170, 'g', 16), (174, 'g', 16), (180, 'k', 16)])
    a.block(183, 238, 9, 10)
    a.block(239, 242, 9, 10)
    a.put(240, 8, 'L')
    a.stand(190, 'c', row=8)
    a.encounter('上層走道', 185, 235, [(192, 'g', 8), (204, 'g', 8), (216, 'k', 8), (210, 'd', 6)], reinforcements=['k'], lock=True, slug='walkway',
                gate_h=5, floor_row=8, start_text='走道有守衛。', start_scene='ch1_k_walkway')
    # 下層走道（走道下面）：秘密房
    a.stand(210, 'c', row=16)
    a.stand(200, 'i', row=16)
    a.block(234, 241, 11, 16)
    a.clear(234, 240, 14, 16)
    a.put(234, 16, 'X')
    a.stand(238, 'q', row=16)
    for x in (12, 40, 66, 90, 118, 146, 172, 200, 226):
        a.lamp(x, 5)
    a.zone(0, 'warehouse_interior')
    return a


def slice_area(full, ident, name, x0, x1, pad_left, pad_right):
    """把一張做好的地圖切出 [x0, x1) 欄成新的區域（ST-14）：兩側各補 pad 欄空地與外牆，格子、道具、提示牌（重新編號）、觸發點、遭遇、
    材質區與光影一起搬過去。切在機關與遭遇範圍之外（切到的東西會被 assert 擋下）。"""
    if not (0 <= x0 < x1 <= full.w) or any(type(v) is not int or v < 0 for v in (pad_left, pad_right)):
        raise ValueError(f'{full.id}: invalid slice {x0!r}..{x1!r}, pads {pad_left!r},{pad_right!r}')
    width = pad_left + (x1 - x0) + pad_right
    a = Area(ident, name, width, full.ground, height=full.h, **full.options)
    a.combat = full.combat
    a.group = full.group
    a.ceiling(1, width - 2, 4)
    shift = pad_left - x0
    for x in range(x0, x1):
        nx = x + shift
        if nx <= 0 or nx >= width - 1:
            continue
        for y in range(full.h):
            c = full.grid.at(x, y)
            if c.isdigit():
                a.hints.append(full.hints[int(c) - 1])
                c = str(len(a.hints))
            if c != a.grid.at(nx, y):
                a.grid.put(nx, y, c)
            if c in RES or c in DYN_RES or c in PORTALS or c in ('P',):
                a.chars.add(c)
    for e in full.encounters:
        inside = x0 <= e['x0'] and e['x1'] < x1
        outside = e['x1'] < x0 or e['x0'] >= x1
        assert inside or outside, f'{full.id}/{e["name"]}: 遭遇被切在 {x0}～{x1} 的邊界上'
        if inside:
            moved = dict(e)
            moved['x0'] += shift
            moved['x1'] += shift
            a.encounters.append(moved)
    for p in full.props:
        if x0 <= p['x'] < x1:
            moved = dict(p)
            moved['x'] += shift
            a.props.append(moved)
    for r in full.regions:
        if r['x0'] >= x0 and r['x1'] < x1:
            a.regions.append(dict(r, x0=r['x0'] + shift, x1=r['x1'] + shift))
        else:
            assert r['x1'] < x0 or r['x0'] >= x1, f'{full.id}: 材質區 {r} 被切在邊界上'
    a.triggers = [(x + shift, scene) for x, scene in full.triggers if x0 <= x < x1]
    for collection, add in ((full.route_gates, a.route_gate), (full.route_supports, a.route_platform)):
        for region in collection:
            rx0, rx1, ry0, ry1 = region['rect']
            if x0 <= rx0 and rx1 < x1:
                add(region['name'], (rx0 + shift, rx1 + shift, ry0, ry1), **region['condition'])
            elif not (rx1 < x0 or rx0 >= x1):
                raise ValueError(f'{full.id}/{region["name"]}: route region cut by slice {x0}..{x1}')
    return a


def _build_warehouse_pair_v1():
    """倉庫切成兩個區域：前半「碼頭倉庫」（前廳、閘門廳、水坑與坑對岸，切在保險箱鎖場之前）與後半「倉庫深處」（保險箱、階梯、上層走道）。
    水坑與它的閘門在同一張地圖裡（機關頻道不跨區域）。後半的開頭留 22 欄空地、一個存檔點，前半的結尾留 24 欄，鎖場與敵人離出入口都在 18 格以上。"""
    full = build_warehouse_full()
    cut = 142
    front = slice_area(full, 'warehouse', '碼頭倉庫', 0, cut, 0, 24)
    back = slice_area(full, 'vault', '倉庫深處', cut, 244, 22, 0)
    front.zone(0, 'warehouse_quay')
    front.zone(19, 'warehouse_interior', blend=10)
    back.zone(0, 'warehouse_interior')
    front.stand(front.w - 4, 'U')
    back.stand(3, 'M')
    back.stand(4, 'P')
    back.stand(7, 'C')
    front.features = {
        'reward': full.features['reward'],
        'landmark': full.features['landmark'],
        'vertical': '地面、貨櫃頂兩層',
    }
    back.features = {
        'loop': full.features['loop'],
        'secret': full.features['secret'],
        'vertical': '地面、階梯平台、上層走道三層',
    }
    return front, back


def build_lounge():
    a = Area('lounge', '復原館', 56, 20, indoor=True)
    a.ceiling(1, 54, 10)
    a.stand(2, '↩')
    a.stand(4, 'P')
    a.stand(52, 'G')
    a.trigger(12, 'ch1_b_lounge')
    a.stand(30, 'Y')
    a.prop('revival_lounge__booth_sofa', 6)
    a.prop('revival_lounge__round_table_stools', 14)
    a.prop('revival_lounge__jukebox', 21)
    a.prop('revival_lounge__bar_counter', 27)
    a.prop('revival_lounge__bottle_wall_shelf', 28, y=14)
    a.prop('revival_lounge__menu_board', 38, y=14)
    a.prop('revival_lounge__corner_plant_string_lights', 40)
    a.prop('revival_lounge__hat_coat_rack', 46)
    # 六項第 3 項（BG-124）：每個畫面寬一件自己會動、一件碰到會動。進門的座位旁一台冒熱氣的餐車（給休息的人吃），
    # 吧台另一頭多一組圓桌凳（凳子被撞到會晃）。
    a.prop('revival_lounge__meal_cart', 18)   # 推在圓桌旁邊（BG-148）：原本跟桌子疊在一起
    a.prop('revival_lounge__round_table_stools', 35)
    a.prop('revival_lounge__neon_glass_sign', 18, y=13)
    # 燈一盞照一組座位（BG-148）：卡座、點唱機、右邊的圓桌、出口；原本霓虹杯掛在吊燈正下方、菜單上壓著燈管、出口是一盞警示紅燈。
    a.fixed_lamps({(8, 11): 'tin_shade_bulb', (22, 11): 'tin_shade_bulb', (35, 11): 'tin_shade_bulb'})
    a.fixed_lamps({(50, 13): 'bulkhead_wall'}, energy=1.1)
    # 兩扇臨街的窗：外面在下雨，才看得出這是街邊的店，不是倉庫。
    for x in (14, 43):
        a.prop('factory_office__blinds_rain_window', x, y=15, support='wall')
    a.zone(0, 'lounge_safe')  # 復原館是安全區：亮級，進來明顯比街上亮
    # 聊完阿梨脫下圍裙，帶玩家走到門口、先出門（NE-687）；麵攤那邊她在門外等，接著一起走到攤子。
    a.map_extra = {**getattr(a, 'map_extra', {}), 'walk_along': dict(npc='res://data/npcs/ch1_ali_lounge.tres', after='ch1_lounge_evening_done',
                   unless='ch1_ali_walked_out', to=51, speed=50, call='ch1_b_walk_wait',
                   say=['ch1_b_walk_ask_ordered', 'ch1_b_walk_ask_none'], out='ch1_ali_walked_out', off=['apron'])}
    return a


def build_prologue():
    """序章：雨港門口 → 店裡的工作桌與搬貨台 → 店後射擊線 → 訓練器 → 回櫃台聽服務說明、收尾，從門回店裡吃晚飯。
    沒有敵人、沒有坑；訓練失誤只會停機，不會死亡。"""
    a = Area('prologue', '巢蛋當舖・試貨', 120, 20, indoor=True)
    a.ceiling(13, 118, 10)
    a.block(13, 13, 10, 16)       # 店門（高 3 格的門洞）
    a.block(42, 42, 10, 16)       # 店面與後面試貨區之間
    # 牆和第一章的當舖一樣（NE-462）：店面是深色木牆板，後面的試貨區是鄰樓的紅磚。
    a.interior_zones = [(0, 'brick'), (12, 'wood_panel'), (44, 'brick')]   # 牆面一塊 4 格，分界要落在 4 的倍數
    a.stand(3, 'P')
    a.prop('harbor_street__umbrella_stand', 9)
    # 店面：目錄、工作桌、搬貨台
    a.prop('pawnshop_front__tag_shelf', 19)
    a.stand(20, 'Ⓒ')
    a.prop('pawnshop_front__arms_workbench', 26, dx=-8)   # 桌角離開右邊的搬貨台
    a.stand(24, '①')
    a.block(29, 32, 18, 19)       # 兩格高的搬貨台（真的要跳上去）
    a.put(30, 17, '②')
    a.stand(34, 'Ⓢ')
    a.stand(37, 'ⓚ')
    a.stand(38, 'ⓒ')
    a.stand(40, '⇥')
    # 後面試貨區：射擊線、低靶與平台上的高靶
    a.stand(46, '③')
    a.stand(60, '◎')
    a.platform(63, 67, 15)
    a.stand(68, 'ⓑ')
    a.put(65, 14, '◉')
    # 漏水桶放在射擊線外（NE-462：原本在試貨桌與擋彈牆之間，子彈會從桶上飛過）。
    a.prop('pawnshop_front__leak_bucket', 43)
    # 射擊線的佈置（BG-20）：每件都對得上「老K在店後試當進來的槍」——試貨桌在射擊線、舊靶紙掛牆、
    # 擋彈牆在低靶後面；全部在主角站位之後或牆上，不擋瞄準。
    a.prop('floor_marking', 45)
    a.prop('pawnshop_front__range_bench', 49, dx=2)   # 桌面在凜的腰（0.55 身高）；擺在第 48 欄的牆柱右邊，靶紙架掛在桌子上方
    a.prop('pawnshop_front__used_targets', 50, y=16, support='wall')
    a.prop('pawnshop_front__used_targets', 51, y=16, dx=3, dy=2, support='wall', flip=True)
    a.prop('pawnshop_front__range_backstop', 60)
    # 訓練器區：橡膠靶、訓練器、衝刺線
    a.stand(72, '④')
    a.stand(79, 'Ⓓ')
    a.stand(90, 'Ⓣ')
    a.stand(103, 'Ⓛ')
    a.prop('pawnshop_front__range_tally_board', 74, y=14, support='wall')
    a.prop('pawnshop_front__tire_stack', 82)
    a.prop('pawnshop_front__trainer_power_cart', 94)
    a.prop('floor_marking', 101)
    a.prop('pawnshop_front__crate_pile', 112)
    # 六項第 3 項（BG-124）：店裡與試貨區每個畫面寬一件自己會動、一件碰到會動——
    # 工作桌上收音機的燈（閃）、櫃台邊掛外套的衣帽架與試貨區的長凳、靶架（碰到會動），後門邊一個傘桶。
    # 每一站本來就有吊燈，旁邊多掛的四顆燈泡拿掉了（BG-148）：電線沒接到天花板，懸在半空。
    a.prop('radio_workbench__cassette_deck', 27, dx=-8, dy=-19, support='prop', support_id='pawnshop_front__arms_workbench', support_x=26, support_dy=12)
    a.prop('revival_lounge__hat_coat_rack', 33, dx=4)   # 站在混凝土台旁的地上，不站在台上
    a.prop('pawnshop_front__range_bench', 68, dx=8)   # 老K身邊；離開第 72 欄的牆柱
    a.prop('pawnshop_front__used_targets', 86, y=16, support='wall')
    a.prop('harbor_street__umbrella_stand', 106)
    # 讓試貨區一眼看得出是當舖後面試槍的地方（BG-124）：射擊線邊一座擺著待試槍的槍架，
    # 訓練器那頭一個鎖著收進來還沒試的槍的櫃子。紅磚牆不加水管：兩頭只能斷在牆中間，還會壓到牆上掛的東西。
    a.prop('weapon_racks__guard_rack', 53)
    a.prop('weapon_racks__collector_cabinet', 97)
    # 成組（BG-124）：老K試槍的那一站，腳邊一桶掃起來的彈殼；試貨場盡頭的雜物角，牆上一台抽走火藥煙的換氣扇（會轉），
    # 下面是寄物箱堆與輪胎。衝刺線那一段（第 99～108 欄）留空。
    a.prop('pawnshop_front__casing_bucket', 66, y=19, dx=8)   # 地面這一列寫明：第 66 欄上方有高靶平台，不寫會被放到平台上
    a.prop('pawnshop_front__range_exhaust_fan', 112, y=14, support='wall')   # 0.7 身高、約 1.2 公尺的牆扇，和倉庫那台大的同一張圖
    a.prop('pawnshop_front__tire_stack', 115)
    # 燈跟著要看的東西走：每一站上方一盞（射擊線、靶與擋彈牆、橡膠靶、訓練器、衝刺線）。原本橡膠靶落在兩盞燈
    # 中間最暗的地方，只剩一塊黑影；一盞燈放在橡膠靶與訓練器中間則兩邊都照不亮。
    for x in (24, 36, 49, 60, 79, 91, 106):
        a.lamp(x, 11)
    a.zone(0, 'rooftop')
    a.zone(13, 'pawnshop_warm', 6)
    # 門外那一截是隔壁的磚樓，正常大小（BG-154）：原本是縮小的樓，門只到凜的腰。
    a.buildings = [(0, 'street_brick', '213', ['102'], '010')]
    a.features = {'landmark': '工作桌與搬貨台（x=24～32）：進門就看得到', 'reward': '沒有獎勵；序章只練操作'}
    return a


# 開場屋頂後面與底下的樓（NE-637）：兩棟屋頂後緣是到腰的女兒牆，牆後是對街的樓；巷子裡看到的是後面那條街的樓，比屋頂矮，缺口才露得出天空。
# 巷底四面都是樓的背面，盡頭是當舖的後牆，和街上那一面同一套牆。
OPENING_ROOF_BUILDINGS = [(0, 'roof_edge_brick', '000', [], '000'),
                          (12, 'roof_edge_brick_across', '00', ['51', '35'], '00'),
                          (20, 'roof_edge_brick', '0', [], '0'),
                          (24, 'roof_edge_brick_flats', '00', ['42', '11', '24'], '00'),
                          (32, 'roof_edge_brick', '000', [], '000'),
                          (44, 'roof_edge_brick_across', '00', ['66', '61'], '00'),
                          (52, 'street_tower', '34', ['20', '13'], '10'),
                          (60, 'roof_edge_slate_across', '00', ['16', '66'], '00'),
                          (68, 'roof_edge_slate', '000', [], '000'),
                          (80, 'roof_edge_slate_flats', '000', ['214', '121'], '000'),
                          (92, 'roof_edge_slate', '000', [], '000'),
                          (104, 'street_slate', '313', ['202', '022', '200'], '101'),
                          (116, 'street_wall', '1', [], '0'),
                          (120, 'street_brick', '32', ['20', '02'], '10'),
                          (128, 'street_wall', '0', [], '0'),
                          (132, 'street_shop', '321', ['210'], '012'),
                          (144, 'street_wall', '1', [], '0')]


def build_opening_roof():
    """開場後的屋頂（NE-637，design/28-opening-and-unlocks 第 3 節）：收帳人在屋頂找掉進巷子的箱子，凜從另一頭跑上來。
    晾衣服的屋頂（跑、跳過冷氣管、上機房）→ 跳過很寬的巷子 → 打掉照著巷子的工作燈、打倒守在那裡的收帳人
    → 沿外牆的踏板下到巷底 → 箱子卡在排水口，撿起唯一沒濕的湯票 → 從後門進當舖。
    掉進巷子不會死：底下只有淺水，左邊外牆的踏板爬得回來；對面牆上伸出來的支架接得住差一點的人。"""
    a = Area('opening_roof', '港區屋頂', 148, 42, height=48)
    roof, far_roof, yard = 24, 27, 42
    a.block(1, 51, roof, yard - 1)
    a.clear(2, 50, roof + 2, yard - 1)           # 樓板兩格厚，下面留空：露出這棟樓自己的窗（人進不去，兩側是牆）
    a.block(16, 18, roof - 2, roof - 1)          # 冷氣管：一定要跳
    a.block(33, 43, roof - 4, roof - 1)          # 高一階的機房
    a.platform(29, 31, roof - 2)
    # 巷子（第 52～57 欄）寬六格：預設裝備的跑速每秒 128 像素，跳得到的起跳範圍約兩格，再早就落在支架上，早一點起跳會落在對面牆外的支架上（那個人的手就是從這裡滑掉的）。
    a.platform(57, 59, far_roof + 3)
    for x0, x1, y in ((54, 55, 39), (52, 53, 36), (54, 55, 32), (52, 53, 28)):
        a.platform(x0, x1, y)
    a.block(60, 103, far_roof, yard - 1)
    a.platform(58, 59, far_roof)                 # 屋簷往巷子伸出兩格；不是實心，後面那條街的樓才會蓋在巷底而不是屋頂上
    a.clear(61, 102, far_roof + 2, yard - 1)
    a.block(83, 86, far_roof - 2, far_roof - 1)
    for x0, x1, y in ((104, 108, 31), (111, 114, 35), (106, 109, 38)):
        a.platform(x0, x1, y)
    a.material_zones = [(0, 'rooftop'), (104, 'asphalt')]
    a.buildings = list(OPENING_ROOF_BUILDINGS)
    a.backdrop = BACKDROP[:2]                    # 港邊欄杆的近前景不屬於屋頂
    a.region(16, 18, roof - 2, roof - 1, 'maintenance_wall')
    a.region(33, 43, roof - 4, roof - 1, 'poured_concrete')
    a.region(83, 86, far_roof - 2, far_roof - 1, 'maintenance_wall')
    a.region(51, 51, roof + 2, yard - 1, 'dark_brick')
    a.region(60, 60, far_roof + 2, yard - 1, 'concrete')
    a.region(103, 103, far_roof + 2, yard - 1, 'concrete')

    # 晾衣服的屋頂：住戶的東西。
    a.prop('common__stairwell_hut_shut', 1, y=roof - 1)   # 這一間不能進：門釘死、沒有燈（BG-165）
    a.prop('rooftop__rain_collecting_barrel', 8, y=roof - 1)
    a.prop('rooftop__clothesline', 10, y=roof - 1)
    a.prop('broadcast_roof__exhaust_vent', 16, y=roof - 3)   # 冷氣管的出風口
    a.prop('rooftop__skylight_hatch', 21, y=roof - 1)
    a.prop('rooftop__rusty_water_tank', 25, y=roof - 1, dx=4)
    a.prop('rooftop__dish_pair', 35, y=roof - 5)
    a.prop('rooftop__cut_cable_box', 41, y=roof - 5)
    a.prop('common__crushed_boxes', 47, y=roof - 1)     # 送件的人跑過去時撞散的紙箱
    # 巷子裡：左邊外牆是住戶的冷氣，水面漂著他掉的東西。
    a.prop('rain_chase_alley__pallet_pile', 57, y=yard - 1, dx=-2)
    a.prop('puddle', 53, y=yard - 1)
    # 收帳人守著的屋頂：工作燈朝巷子照，椅子和紙箱是他們搬上來的。
    a.prop('rooftop__folding_chairs_boxes', 68, y=far_roof - 1)
    a.prop('rooftop__antenna_forest', 74, y=far_roof - 1)
    a.prop('broadcast_roof__exhaust_vent', 83, y=far_roof - 3)
    a.prop('rooftop__rusty_water_tank', 90, y=far_roof - 1)
    a.prop('rooftop__rope_coil_hook', 99, y=far_roof - 1)
    # 巷底
    a.prop('rain_chase_alley__ac_stack', 115, y=yard - 1)
    a.prop('rain_chase_alley__wet_laundry', 105, y=35, support='wall')
    a.prop('rain_chase_alley__alley_dumpster', 119, y=yard - 1)
    a.prop('puddle', 124, y=yard - 1)
    a.prop('common__crushed_boxes', 127, y=yard - 1)    # 泡爛的送件箱，卡在排水口
    a.prop('harbor_street__steam_manhole', 130, y=yard - 1)
    a.prop('anchor_phone_booth__trash_bags', 133, y=yard - 1)
    a.prop('pawnshop_front__tire_stack', 143, y=yard - 1)

    a.fixed_lamps({(7, 18): 'bulkhead_wall', (101, 22): 'bulkhead_wall', (123, 36): 'gooseneck_sign', (139, 36): 'bulkhead_wall'}, energy=0.9)
    a.fixed_lamps({(42, 18): 'obstruction_beacon'}, glow=0.5, energy=0.5)
    a.fixed_lamps({(62, 24): 'tripod_flood'})   # 收帳人的燈，打得壞
    a.stand(9, 'P', row=roof - 1)
    a.encounter('屋頂守衛', 72, 86, [(79, 'k', far_roof - 1)])
    a.put(38, roof - 5, 'c')
    a.stand(140, '⇲', row=yard - 1)
    a.stand(128, '♬', row=yard - 1)
    # 台詞（故事線定稿）：巷子邊一句、上了對面屋頂一句；爬到巷底聽得到街上的廣播。湯票那句撿起來時自己播。
    a.trigger(45, 'ch1_o_gap', row=roof - 1)
    a.trigger(64, 'ch1_o_lamp', row=far_roof - 1)
    a.trigger(108, 'ch1_p01_announce')
    a.zone(0, 'rooftop')
    # 巷底那兩段是地基，屋頂的樓板才是鋼樑；月光從巷子上方照下來，兩邊屋頂的擺設才看得出輪廓。
    masonry = {'style': 'masonry', 'start': 14, 'min_level': 0.2, 'fade_depth': 150, 'fade': 0.6, 'lip_shadow': 0.7}
    a.map_extra |= {'ground_section': [masonry], 'foreground_row': yard,
                    'key_light': DEPTH_EXTRA['rooftop']['key_light'] | {'x': 56, 'y': 8, 'energy': 0.5, 'light_radius': 900}}
    a.features = {'landmark': '對面屋頂上收帳人的工作燈（x=62）：一上屋頂就看得到', 'vertical': '兩棟屋頂、機房頂與巷底',
                  'loop': '掉進巷子可以從左邊外牆的踏板爬回屋頂', 'reward': '機房頂的信用點（x=38）'}
    return a


def build_handoff():
    """復原館外：倉庫上層通道出來的雨棚下，藍燈交接櫃收盤吐回執，旁邊就是復原館的門。"""
    a = Area('handoff', '復原館外交接櫃', 48, 20)
    a.stand(4, 'P')
    a.stand(6, '↳')
    a.trigger(10, 'ch1_b_handoff')
    a.trigger(12, 'ch1_g11_handoff_walk')   # 交完盤才成立：條件到了就從這裡接著播（NE-686）
    a.stand(18, '⌑')
    # 交接櫃跟著交盤的進度換樣子（NE-240）：藍燈等收件 → 收到盤、吐出回執 → 回執被拿走後亮綠燈。
    a.prop('handoff__commission_cabinet', 18, react='handoff_cabinet')
    a.stand(44, '↦')
    a.ceiling(14, 46, 4)
    a.lamp(12, 14)   # 白燈照走過來的路；櫃子由自己的藍燈照，不被正上方的白燈洗淡（NE-686）
    # 雨棚外露天的那一段（BG-114/BG-124）：原本的牆畫滿亂竄的電路線與彩色小窗，改成一棟深色的窄樓，一扇鐵籠窗、一根水管。
    a.buildings = [(0, 'street_tower', '4534', ['1401'], '0120')]   # 第二格是通回倉庫上層的巷道，盡頭有燈（BG-165）
    # 復原館門口（BG-20）：原本櫃子到門之間 26 格全空，也看不出那扇門是復原館。候診椅、排隊牌與牆牌
    # 都是復原館自己的東西；門邊補一盞燈，門才不會消失在暗處。
    a.prop('clinic__waiting_chairs', 25)
    a.prop('clinic__quote_plaque', 26, y=14, support='wall')
    a.prop('harbor_street__restore_queue_sign', 39)
    # 傘桶拿掉（NE-462）：傘桶是當舖門口禾留下的規矩，到處都放就不特別了；這裡也在暗處看不見。
    a.fixed_lamps({(31, 13): 'bulkhead_wall', (41, 13): 'bulkhead_wall'}, energy=1.3)   # 屋簷下的壁燈（BG-148）：原本立了一根街上的路燈桿
    a.zone(0, 'market')
    a.features = {'landmark': '藍燈交接櫃（x=18）：雨棚下唯一亮著的櫃子，旁邊是復原館的門'}
    return a


def build_stall():
    a = Area('stall', '宵夜麵攤', 48, 20)
    a.stand(4, 'P')
    a.stand(44, 'Z')
    a.stand(20, 'Q')
    # 雨棚上的路（地圖線 NE-450）：凳子堆旁踩上矮雨棚，再上出口頂上的鐵皮棚，盡頭是野貓藏東西的角落；
    # 從棚子右端落回巷口。章末連續三區都是平地對話，這裡給一段可以爬的路。
    a.platform(30, 35, 16)
    a.platform(37, 44, 13)
    a.stand(43, 'q', row=12)
    # 鐵皮棚上的貓碗（故事線 ST-62，可以看的物件）；字元只在麵攤用，在這裡登記。
    RES['♥'] = 'res://data/npcs/ch1_stall_cat_bowl.tres'
    a.put(41, 12, '♥')
    # 故事小擺設（畫面線 BG-80，scene_props/common；位置照 tools/scenarios/story_props_scenario.gd 的 PLACEMENTS）
    a.prop('common__chipped_bowl', 41, y=12)
    a.prop('dawn_noodle_stall__ali_noodle_cart', 18)
    # 矮桌貼著攤車左邊、貓窩在攤車右邊（NE-687）：過場就在這裡演，背景是這一區照下來的，桌子、攤車、人的相對位置要一樣。
    a.prop('dawn_noodle_stall__noodle_bowls_table', 15, dx=8, react='noodle_meal')
    a.prop('dawn_noodle_stall__stool_stack', 32, y=19)   # 頭上有雨棚：寫明站在地上
    # 燈籠掛在攤車屋簷的左端底下（NE-462）：原本在第 22 欄、懸空擋住鍋子與鍋上的熱氣；過場舞台的燈籠也在鍋子左邊。
    a.prop('dawn_noodle_stall__hanging_lantern', 18, y=17, dx=2, dy=-8, support='hang_prop', support_id='dawn_noodle_stall__ali_noodle_cart', support_x=18, support_dy=0)
    # 小燈串釘在攤車與雨棚之間的牆上（BG-113）：這一段原本只有一片暗牆，燈串在風裡晃、跳起來碰到會盪，也照亮底下的貓。
    a.prop('dawn_noodle_stall__dawn_string_lights', 20, y=14, dx=-4, dy=14, support='wall')
    # 貓窩挨著攤車取暖（BG-113，原本在右端暗處看不見貓），上面有燈串的光。
    a.prop('dawn_noodle_stall__cat_box_bed', 23)
    a.prop('dawn_noodle_stall__shop_shutter_dawn', 4)
    # 麵攤背後的樓一棟一棟排（BG-114/BG-124，和街道同一套牆）：打烊的店側門亮著門燈、樓上兩扇暗窗；貓窩上面一段矮牆露出天空；
    # 攤車與矮桌背後是一棟只有樓上一戶亮燈的公寓（燈串釘在它的牆上）；雨棚背後是窄樓與一層的平房，上面看得到天空。
    a.buildings = [(0, 'street_flat', '04', ['00'], '01'),   # 打烊的店側門的門燈照在巷口地上
                   (8, 'street_wall', '0', [], '0'),
                   (12, 'street_market', '85885', ['02010'], '01201'),   # 燈串整條釘得到牆（右端到第 30 欄）
                   (32, 'street_tower', '4', [], '2'),
                   (36, 'street_flat', '344', [], '010')]
    a.lamp(20, 12)
    # 巷口那扇門上一盞壓暗的鵝頸燈（BG-124）：雨棚下那段牆原本只靠彩色小窗撐亮度，現在是門燈照在門、牆與地上。
    a.fixed_lamps({(44, 15): 'gooseneck_sign'}, glow=0.7, energy=0.45)
    a.map_extra = {**getattr(a, 'map_extra', {}), 'walk_along': dict(npc='res://data/npcs/ch1_ali_stall.tres', after='ch1_lounge_evening_done',
                   unless='ch1_supper_done', **{'from': 7}, to=20, through='ch1_ali_walked_out', speed=50, call='ch1_b_walk_wait_road',
                   say=['ch1_b_walk_answer_ordered', 'ch1_b_walk_answer_none'], off=['apron'])}
    a.zone(0, 'alley_calm')  # 露天的麵攤：和街道同一片夜色（一般級），亮的是攤車自己的燈
    return a


# ---------------------------------------------------------------------------
# 場景人物（ST-12）：地圖上說話的人。台詞在劇本（build_ch1_story.py）：玩家靠近按互動鍵才說的是 dialogue 場景，到達時冒的是氣泡。
# ---------------------------------------------------------------------------
NPC_DIR = os.path.join(ROOT, 'data', 'npcs')
# 走近時的短反應（NE-240）：不開口、不鎖操作，只用身體。清單越後面越優先（符合條件的最後一個勝出）。
# 欄位對應 NpcReaction：gesture（art/rigs/npc_animations.json 的 gestures）、max_talks（0＝初見）、min_talks（1＝回訪）、
# min_deaths（凜死過之後）、requires_flag／unless_flag、once。
REACTIONS = {
    # 老K：初見抬頭招呼；吃過晚飯後點個頭；回訪時揮手要她別杵著；凜死過之後揉後頸（擔心又說不出口）
    'ch1_old_k': [dict(gesture='greet', max_talks=0), dict(gesture='nod', requires_flag='ch1_dinner_done'),
                  dict(gesture='dismiss', min_talks=1),
                  dict(gesture='dismiss', requires_flag='ch1_ledger_checked', once=True),
                  dict(gesture='rub_neck', min_deaths=1)],
    # 鷺（站在屋頂門邊；背後沒有東西可靠，不用靠姿）：初見只點頭；交代完差事後抬下巴示意「還不去」；回訪時揉眼（夜班累）
    'ch1_egret': [dict(gesture='nod', max_talks=0), dict(gesture='rub_eyes', min_talks=1),
                  dict(gesture='chin_up', requires_flag='ch1_heard_brief')],
    # 阿梨（復原館）：初見看一下錶（還在值班）；認識之後點頭；凜死過之後手按胸口
    'ch1_ali_lounge': [dict(gesture='check_watch', max_talks=0), dict(gesture='nod', requires_flag='ch1_met_ali'),
                       dict(gesture='self', min_deaths=1)],
    # 阿梨（麵攤）：認出凜就揮手；給過地址之後點頭；凜死過之後手按胸口
    'ch1_ali_stall': [dict(gesture='wave_hi', requires_flag='ch1_met_ali'), dict(gesture='nod', requires_flag='knows_ali_address'),
                      dict(gesture='self', min_deaths=1)],
}
NPCS = {
    'ch1_ledger_box': dict(name='帳冊箱', speaker='label', rig='', loop='', facing=1, kind=1,
                         prompt='{interact} 看帳冊箱的鎖', talks=[('ch1_dispatch_ledger_box', 0)], spawn_unless_flag='ch1_supper_done'),
    'ch1_pump_service': dict(name='抽水機外殼', speaker='label', rig='', loop='', facing=1, kind=1,
                           prompt='{interact} 看抽水機的外殼', talks=[('ch1_dispatch_pump_service', 0)], spawn_requires_flag='watchdog_defeated', spawn_unless_flag='ch1_pump_case_reset'),
    'ch1_old_k': dict(name='老K', speaker='old_k', rig='old_k', loop='wipe_hands', facing=-1, prompt='{interact} 和老K說話',
                      talks=[('ch1_t_oldk_1', 0), ('ch1_t_oldk_2', 1), ('ch1_t_oldk_d1', 1, 1), ('ch1_t_oldk_d4', 1, 4),
                             ('ch1_o_try_first', 0, 0, dict(requires_flag='ability_dash', unless_flag='ch1_shop_open')),
                             ('ch1_o_ask_cart', 0, 0, dict(requires_flag='ch1_opening_done', unless_flag='ch1_prologue_exit')),
                             ('ch1_t_rec_shelf_empty', 0, 0, dict(requires_flag='ch1_recorder_with_guard', once=True)),   # 錄音機給了守衛（NE-612）：架子空了，只說一次
                             ('ch1_b_dinner_food', 0, 0, dict(requires_flag='ch1_prologue_exit', unless_flag='ch1_dinner_done'))]),   # 還沒吃晚飯：找他說話就坐下來吃（NE-683）
    'ch1_egret': dict(name='鷺', speaker='egret', rig='egret', loop='yawn', facing=-1, prompt='{interact} 問鷺今晚的工作',
                      talks=[('ch1_dispatch_brief', 0)]),
    # 阿梨說完今晚的話就收店去門外麵攤：館內與麵攤不會同時有兩個阿梨。
    'ch1_ali_lounge': dict(name='阿梨', speaker='ali', rig='ali', loop='wipe_hands', facing=-1, prompt='{interact} 和阿梨說話',
                           talks=[('ch1_dispatch_ali_lounge', 0)], spawn_unless_flag='ch1_ali_walked_out', keep_talking_flag='ch1_met_ali', light_gain=1.4),
    'ch1_ali_stall': dict(name='阿梨', speaker='ali', rig='ali', loop='stir', facing=-1, prompt='{interact} 和阿梨說話',
                          talks=[('ch1_dispatch_ali_stall', 0)], spawn_requires_flag='ch1_lounge_evening_done', light_gain=1.4),
    # 物件（kind=1）：玩家按互動鍵讀或使用，台詞由分派場景依進度挑選。
    'ch1_handoff_cabinet': dict(name='委託交接櫃', speaker='terminal', rig='', loop='', facing=1, kind=1,
                                prompt='{interact} 打開委託交接櫃', talks=[('ch1_dispatch_cabinet', 0)]),
    'ch1_label_watch': dict(name='懷錶的標籤', speaker='label', rig='', loop='', facing=1, kind=1, prompt='{interact} 讀懷錶的標籤',
                            talks=[('ch1_dispatch_label_watch', 0)]),
    'ch1_label_guitar': dict(name='吉他的標籤', speaker='label', rig='', loop='', facing=1, kind=1, prompt='{interact} 讀吉他的標籤',
                             talks=[('ch1_dispatch_label_guitar', 0)]),
    'ch1_label_raincoat': dict(name='雨衣的標籤', speaker='label', rig='', loop='', facing=1, kind=1, prompt='{interact} 讀雨衣的標籤',
                               talks=[('ch1_dispatch_label_raincoat', 0)]),
    'ch1_label_fare': dict(name='船錢罐的標籤', speaker='label', rig='', loop='', facing=1, kind=1, prompt='{interact} 讀船錢罐的標籤',
                           talks=[('ch1_dispatch_label_fare', 0)]),
    'ch1_umbrella_stand': dict(name='傘桶', speaker='label', rig='', loop='', facing=1, kind=1, prompt='{interact} 看傘桶',
                               talks=[('ch1_t_umbrella_stand', 0), ('ch1_t_umbrella_stand_revisit', 1)]),
    'ch1_guard_cabinet': dict(name='守衛櫃', speaker='note', rig='', loop='', facing=1, kind=1, prompt='{interact} 拿護板',
                              talks=[('ch1_o_guard_note', 0)], spawn_unless_flag='ability_block'),
    'ch1_duty_roster': dict(name='值班表', speaker='label', rig='', loop='', facing=1, kind=1, prompt='{interact} 看值班表',
                            talks=[('ch1_t_duty_roster', 0)]),
    # 序章：老K在店後的櫃台邊等你試完；住宅目錄與服務單是自願閱讀的紙本。
    'ch1_old_k_prologue': dict(name='老K', speaker='old_k', rig='old_k', loop='wipe_hands', facing=1, prompt='{interact} 和老K說話',
                               talks=[('ch1_dispatch_prologue_old_k', 0)], spawn_unless_flag='ch1_prologue_jump_done'),
    # 老K的站位跟著練習走（旗標由訓練站當場寫入，淡入淡出換位）：拿到工具後到店後的白線外看試貨，
    # P03～P04 的話是邊練邊說的氣泡；試完衝刺回櫃台說明服務單、收尾。
    'ch1_old_k_backyard': dict(name='老K', speaker='old_k', rig='old_k', loop='wipe_hands', facing=-1, prompt='{interact} 和老K說話',
                               talks=[('ch1_p_k_backyard', 0)], spawn_requires_flag='ch1_prologue_jump_done', spawn_unless_flag='ch1_prologue_dash_done'),
    'ch1_old_k_counter': dict(name='老K', speaker='old_k', rig='old_k', loop='wipe_hands', facing=1, prompt='{interact} 和老K說話',
                              talks=[('ch1_dispatch_prologue_old_k', 0)], spawn_requires_flag='ch1_prologue_dash_done'),
    'ch1_prologue_catalog': dict(name='住宅目錄', speaker='note', rig='', loop='', facing=1, kind=1, prompt='{interact} 翻開住宅目錄',
                                 talks=[('ch1_p02_catalog', 0)]),
    'ch1_prologue_service_sheet': dict(name='復原服務單', speaker='note', rig='', loop='', facing=1, kind=1, prompt='{interact} 讀公共復原服務單',
                                       talks=[('ch1_p05_sheet', 0)]),
    # 聽過電話亭的錄音後，才能在亭邊用耳機問燈那個聲音的事（可選支線）。
    'ch1_lamp_voice': dict(name='耳機通訊', speaker='lamp', rig='', loop='', facing=1, kind=1, prompt='{interact} 用耳機問燈那段錄音',
                           talks=[('ch1_dispatch_voice', 0)], spawn_requires_flag='ch1_recording_heard'),
}


def _bystander_lines(w, n):
    """排隊、等人的路人（NE-568）：手上的東西、起始拍子、站位微調；沒有這些欄位的人不多寫任何一行。"""
    lines = ['bystander = true'] if n.get('bystander') else []
    if n.get('hand_rests'):
        script = w.ext('res://data/scripts/npc_hand_rest.gd', 'Script')
        rests = []
        for rest in n['hand_rests']:
            body = [f'script = ExtResource("{script}")', f'hand = &"{rest["hand"]}"', 'at = Vector2(%g, %g)' % tuple(rest['at'])]
            if rest.get('angle'):
                body.append(f'angle = {rest["angle"]:.6g}')
            if 'contact' in rest:
                body.append('contact = Vector2(%g, %g)' % tuple(rest['contact']))
            if 'texture' in rest:
                texture = w.ext(rest['texture'], 'Texture2D')
                body += [f'texture = ExtResource("{texture}")', 'grip = Vector2(%g, %g)' % tuple(rest['grip']),
                         f'texture_scale = {rest["texture_scale"]:g}']
            if 'region' in rest:
                body.append('region = Rect2(%g, %g, %g, %g)' % tuple(rest['region']))
            rests.append(w.sub(body))
        lines.append(f'hand_rests = Array[ExtResource("{script}")]([' + ', '.join(f'SubResource("{x}")' for x in rests) + '])')
    if n.get('hand_rests_flag'):
        lines.append(f'hand_rests_flag = &"{n["hand_rests_flag"]}"')
    if n.get('hand_rests_loop'):
        lines.append(f'hand_rests_loop = &"{n["hand_rests_loop"]}"')
    if n.get('expression'):
        lines.append(f'expression = &"{n["expression"]}"')
    for field in ('start_phase', 'offset_x', 'enter_from_x', 'duck_offset_x', 'window_rise'):
        if n.get(field):
            lines.append(f'{field} = {n[field]:g}')
    if n.get('window'):
        lines.append('window = Rect2(%g, %g, %g, %g)' % tuple(n['window']))
    return lines


def write_npc_files():
    os.makedirs(NPC_DIR, exist_ok=True)
    for ident, n in NPCS.items():
        w = TresWriter('NpcData', 'res://data/scripts/npc_data.gd')
        talk_script = w.ext('res://data/scripts/npc_talk.gd', 'Script')
        subs = []
        for talk in n['talks']:
            scene, min_talks = talk[0], talk[1]
            min_deaths = talk[2] if len(talk) > 2 else 0
            body = [f'script = ExtResource("{talk_script}")', f'scene = &"{scene}"']
            if len(talk) > 3 and 'resume_scene' in talk[3]:
                body.append(f'resume_scene = &"{talk[3]["resume_scene"]}"')   # 中途離開後回來時從這一場接著播
            if min_talks:
                body.append(f'min_talks = {min_talks}')
            if min_deaths:
                body.append(f'min_deaths = {min_deaths}')
            if len(talk) > 3:
                for key in ('requires_flag', 'unless_flag', 'requires_held_item', 'after_scene'):
                    if key in talk[3]:
                        body.append(f'{key} = &"{talk[3][key]}"')
                if talk[3].get('once'):
                    body.append('once = true')
            subs.append(w.sub(body))
        reaction_subs = []
        reaction_script = w.ext('res://data/scripts/npc_reaction.gd', 'Script') if REACTIONS.get(ident) else None
        for r in REACTIONS.get(ident, []):
            body = [f'script = ExtResource("{reaction_script}")', f'gesture = &"{r["gesture"]}"']
            for key in ('max_talks', 'min_talks', 'min_deaths'):
                if key in r:
                    body.append(f'{key} = {r[key]}')
            for key in ('requires_flag', 'unless_flag'):
                if key in r:
                    body.append(f'{key} = &"{r[key]}"')
            if r.get('once'):
                body.append('once = true')
            reaction_subs.append(w.sub(body))
        lines = [f'script = ExtResource("{w.script_id}")', f'id = &"{ident}"', f'display_name = {json.dumps(n["name"], ensure_ascii=False)}',
                 f'speaker = "{n["speaker"]}"', f'rig_id = "{n["rig"]}"']
        if n.get('figure'):  # 專門畫的坐姿圖，代替骨架
            lines.append(f'figure = "{n["figure"]}"')
        if n.get('kind'):
            lines.append(f'kind = {n["kind"]}')
        for field in ('spawn_requires_flag', 'spawn_unless_flag', 'keep_talking_flag'):
            if n.get(field):
                lines.append(f'{field} = &"{n[field]}"')
        if n.get('start_locked_locally'):
            lines.append('start_locked_locally = true')
        if n.get('pose'):
            lines.append(f'pose = &"{n["pose"]}"')
        if n.get('pose_before_flag'):  # 旗標寫入前用 pose_before（ST-21：守門人被扶坐下之前站著）
            lines += [f'pose_before_flag = &"{n["pose_before_flag"]}"', f'pose_before = &"{n["pose_before"]}"']
        if n.get('rig_before_flag'):  # 旗標寫入前用 rig_before（ST-97：早上褲管還是濕的）
            lines += [f'rig_before_flag = &"{n["rig_before_flag"]}"', f'rig_before = "{n["rig_before"]}"']
        if n.get('light_gain'):  # 衣服和牆同一個灰的人，身上的光加亮一點
            lines.append(f'light_gain = {n["light_gain"]}')
        if n.get('pause_work_near_player'):
            lines.append('pause_work_near_player = true')
        lines += [f'loop = &"{n["loop"]}"', f'facing = {n["facing"]}', f'prompt = {json.dumps(n["prompt"], ensure_ascii=False)}']
        translations = localized_prompt(n["prompt"])
        if translations:
            lines.append(f'localized_prompts = Dictionary[String, String]({json.dumps(translations, ensure_ascii=False)})')
        lines.append(f'talks = Array[ExtResource("{talk_script}")]([' + ', '.join(f'SubResource("{x}")' for x in subs) + '])')
        if reaction_subs:
            lines.append(f'reactions = Array[ExtResource("{reaction_script}")]([' + ', '.join(f'SubResource("{x}")' for x in reaction_subs) + '])')
        lines += _bystander_lines(w, n)
        with open(os.path.join(NPC_DIR, f'{ident}.tres'), 'w', encoding='utf-8', newline='\n') as f:
            f.write(w.render(lines))


# ---------------------------------------------------------------------------
# 鎖場遭遇的資料檔與設計報告
# ---------------------------------------------------------------------------

def write_encounter_files(areas):
    """每個鎖場兩個資料檔：範圍（ENCOUNTER）與競技場閘門（GATE，arena_gate）。每次重新產生，不手改。"""
    os.makedirs(ENCOUNTER_DIR, exist_ok=True)
    for a in areas:
        for e in a.encounters:
            if not e['lock']:
                continue
            channel = f'arena_{e["key"]}'
            w = TresWriter('MechanismData', 'res://data/scripts/mechanism_data.gd')
            width = e['x1'] - e['x0'] + 1
            lines = [f'script = ExtResource("{w.script_id}")', f'id = &"{PREFIX}_enc_{e["key"]}"', 'kind = 5',
                     f'display_name = {json.dumps("遭遇：" + e["name"], ensure_ascii=False)}', *_localized_line('localized_names', "遭遇：" + e["name"]),
                     f'channel = &"{channel}"',
                     f'size_tiles = Vector2i({width}, {e["gate_h"]})', f'max_lock_seconds = {float(e["max_lock"])}']
            if e['reinforcements']:
                enemy_script = w.ext('res://data/scripts/enemy_data.gd', 'Script')
                refs = ', '.join(f'ExtResource("{w.ext(RES[c])}")' for c in e['reinforcements'])
                lines.append(f'reinforcements = Array[ExtResource("{enemy_script}")]([{refs}])')
            if e['start_text']:
                lines.append(f'start_text = {json.dumps(e["start_text"], ensure_ascii=False)}')
                lines += _localized_line('localized_start_text', e['start_text'])
            if e['clear_text']:
                lines.append(f'clear_text = {json.dumps(e["clear_text"], ensure_ascii=False)}')
                lines += _localized_line('localized_clear_text', e['clear_text'])
            if e['start_scene']:
                lines.append(f'start_scene = &"{e["start_scene"]}"')
            with open(os.path.join(ENCOUNTER_DIR, f'{PREFIX}_enc_{e["key"]}.tres'), 'w', encoding='utf-8', newline='\n') as f:
                f.write(w.render(lines))
            g = TresWriter('MechanismData', 'res://data/scripts/mechanism_data.gd')
            glines = [f'script = ExtResource("{g.script_id}")', f'id = &"{PREFIX}_arena_{e["key"]}"', 'kind = 1',
                      f'display_name = "競技場閘門"', *_localized_line('localized_names', '競技場閘門'), 'hint = ""', 'color = Color(1, 0.35, 0.3, 1)', f'channel = &"{channel}"',
                      f'size_tiles = Vector2i(1, {e["gate_h"]})', 'arena_gate = true']
            with open(os.path.join(ENCOUNTER_DIR, f'{PREFIX}_arena_{e["key"]}.tres'), 'w', encoding='utf-8', newline='\n') as f:
                f.write(g.render(glines))


def _localized_line(field, text):
    """遭遇與閘門文字的日英文（tools/level/encounter_translations.py）；還沒有翻譯就不寫。"""
    tr = localized_encounter_text(text)
    return [f'{field} = Dictionary[String, String]({json.dumps(tr, ensure_ascii=False)})'] if tr else []


# 教學曲線（引入 → 練習 → 組合 → 考驗）：每個戰鬥技巧在哪四場遭遇出現，依路線順序（街道在倉庫之前、同區依位置）。
# 名稱要和 encounter() 的名稱一致；一章只引入四個新技巧（移動、射擊、衝刺、近戰的基本操作在當舖教學場）。
CURVE = {
    '掩護射擊': {'intro': ('street', '接觸'), 'practice': ('street', '高台'), 'combine': ('street', '街心'), 'test': ('street', '路障')},
    '格擋與衝刺': {'intro': ('street', '格擋'), 'practice': ('street', '街心'), 'combine': ('street', '路障'), 'test': ('vault', '保險箱守衛')},
    '近戰終結': {'intro': ('street', '近戰'), 'practice': ('warehouse', '開關守衛'), 'combine': ('warehouse', '坑前'), 'test': ('vault', '保險箱守衛')},
    '空中與高處': {'intro': ('street', '空襲'), 'practice': ('warehouse', '高處無人機'), 'combine': ('vault', '階梯'), 'test': ('vault', '上層走道')},
}


def write_design(areas):
    """設計資料：每區的戰鬥區標記、特色（迴圈、獎勵、秘密、地標、垂直空間）與遭遇清單，測試與報告讀它。"""
    data = {'areas': {}, 'curve': {name: {stage: list(where) for stage, where in stages.items()} for name, stages in CURVE.items()}}
    for a in areas:
        data['areas'][a.id] = {
            'combat': a.combat, 'group': a.group, 'features': a.features,
            'encounters': [{'name': e['name'], 'lock': False, 'wave_zone': e['lock'], 'x0': e['x0'], 'x1': e['x1'], 'members': [ENEMY_NAMES[c] for c in e['members']],
                            'reinforcements': [ENEMY_NAMES[c] for c in e['reinforcements']]} for e in a.encounters],
        }
    with open(os.path.join(LEVEL_DIR, f'{PREFIX}_design.json'), 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write('\n')


def render_overview(areas, out_dir):
    """一頁式地圖圖解（設計文件用）：每格 6 像素，實心、平台、敵人、鎖場閘門、獎勵、出入口與電話亭用不同顏色，鎖場範圍畫框。"""
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        print('沒有 Pillow，略過地圖圖解')
        return
    cell = 6
    font = ImageFont.truetype(os.path.join(ROOT, 'art', 'fonts', 'Cubic_11.ttf'), 11)
    colors = {'#': (70, 76, 90), '=': (120, 170, 200), 'P': (80, 220, 120), 'C': (60, 200, 255), 'X': (200, 150, 60)}
    enemy_color = (235, 70, 70)
    boss_color = (255, 40, 200)
    for a in areas:
        if not a.combat:
            continue
        w, h = a.w * cell, a.h * cell + 28
        img = Image.new('RGB', (w, h), (18, 20, 28))
        d = ImageDraw.Draw(img)
        for y in range(a.h):
            for x in range(a.w):
                c = a.grid.at(x, y)
                box = (x * cell, y * cell + 14, x * cell + cell - 1, y * cell + 14 + cell - 1)
                if c in colors:
                    d.rectangle(box, fill=colors[c])
                elif c in ('w', 'z'):
                    d.rectangle(box, fill=boss_color)
                elif c in ENEMY_NAMES:
                    d.rectangle(box, fill=enemy_color)
                elif c in DYN_RES and DYN_RES[c].find('_arena_') >= 0:
                    d.rectangle(box, fill=(255, 160, 40))
                elif c in ('q', 'c', 'i', 'e', 'y', 'o', 'f', 'l', 'p', 't'):
                    d.rectangle(box, fill=(250, 220, 60))
                elif c in PORTALS:
                    d.rectangle(box, fill=(180, 120, 255))
        for e in a.encounters:
            if e['lock']:
                d.rectangle((e['x0'] * cell, 14, e['x1'] * cell + cell - 1, 14 + a.h * cell), outline=(255, 160, 40))
                d.text((e['x0'] * cell + 3, 1), e['name'], fill=(255, 190, 90), font=font)
        d.text((2, a.h * cell + 16), f'{a.id}  紅＝敵人 洋紅＝迷你頭目 橘＝競技場閘門／鎖場框 黃＝獎勵 紫＝出入口 藍＝電話亭 青＝平台', fill=(190, 200, 220), font=font)
        os.makedirs(out_dir, exist_ok=True)
        img.save(os.path.join(out_dir, f'ST-11-map-{a.id}.png'))
        print('wrote', os.path.join(out_dir, f'ST-11-map-{a.id}.png'))


def report(areas):
    total = waves = 0
    for a in areas:
        for e in a.encounters:
            total += 1
            waves += 1 if e['lock'] else 0
    print(f'遭遇 {total} 場，其中波次區 {waves} 場；普通路線不鎖場')
    for a in areas:
        print(f'  {a.id}: {a.w}x{a.h} 格')
        if a.encounters:
            print(f'  {a.id}: ' + '、'.join(f'{e["name"]}{"（波）" if e["lock"] else ""}' for e in a.encounters))


# ---------------------------------------------------------------------------
# 輸出
# ---------------------------------------------------------------------------

THEMES = {
    # 區域 -> (地形材質, 立面清單, 室內牆面貼圖, 鏤空機率, 天空, 道具資料夾)
    'pawnshop': ('concrete', ['shopfront', 'brick_block'], 'brick', 0.0, 'sky_storm_steel', ['pawnshop_front', 'pawnshop_kitchen', 'basement_door', 'harbor_street', 'radio_workbench']),
    'rooftop': ('rooftop', ['apartment', 'brick_block'], None, 0.22, 'sky_storm_steel', ['rooftop']),
    'opening_roof': ('rooftop', ['apartment', 'brick_block'], None, 0.22, 'sky_storm_steel', ['rooftop', 'rain_chase_alley', 'harbor_street', 'anchor_phone_booth', 'dawn_noodle_stall', 'pawnshop_front', 'broadcast_roof']),
    'street': ('asphalt', ['shopfront', 'apartment', 'shutter_block'], None, 0.22, 'sky_storm_steel', ['harbor_street', 'neon_market', 'night_harbor', 'pawnshop_front', 'rooftop', 'dawn_noodle_stall', 'door_parts']),
    'booth_alley': ('asphalt', ['shutter_block', 'apartment'], None, 0.22, 'sky_storm_steel', ['anchor_phone_booth', 'rain_chase_alley']),
    'warehouse': ('concrete', ['warehouse'], 'hangar_wall', 0.0, 'sky_storm_steel', ['dock_warehouse', 'abandoned_factory', 'mezzanine', 'sluice_hall', 'door_parts', 'weapon_racks']),
    'vault': ('concrete', ['warehouse'], 'hangar_wall', 0.0, 'sky_storm_steel', ['dock_warehouse', 'abandoned_factory', 'mezzanine', 'sluice_hall', 'factory_office']),
    'lounge': ('facility_floor', ['facility_wall'], 'lounge_wall', 0.0, 'sky_storm_steel', ['revival_lounge', 'factory_office']),   # 牆照過場舞台：暖色木牆（NE-462）
    'prologue': ('prologue_concrete', ['shopfront', 'brick_block'], 'brick', 0.0, 'sky_storm_steel', ['pawnshop_front', 'pawnshop_kitchen', 'harbor_street', 'radio_workbench', 'revival_lounge', 'weapon_racks']),
    'handoff': ('asphalt', ['facility_wall', 'shutter_block'], None, 0.0, 'sky_storm_steel', ['clinic', 'revival_lounge', 'harbor_street', 'handoff']),
    'stall': ('asphalt', ['shopfront', 'shutter_block'], None, 0.22, 'sky_misty_dawn', ['dawn_noodle_stall']),
}
SCENE_PROPS = 'res://data/environment/scene_props/%s'

def write_theme(area, theme_key):
    material, facades, interior, holes, sky, prop_scenes = THEMES[theme_key]
    w = TresWriter('EnvironmentTheme', 'res://data/scripts/environment_theme.gd')
    zone_script = w.ext('res://data/scripts/env_zone.gd', 'Script')
    layer_script = w.ext('res://data/scripts/backdrop_layer.gd', 'Script')
    # Preserve resource registration/order for themes without local zones.
    w.ext(f'res://data/environment/materials/{material}.tres')
    facade_refs = ', '.join(f'ExtResource("{w.ext(f"res://data/environment/facades/{f}.tres")}")' for f in facades)
    facade_script = w.ext('res://data/scripts/facade_data.gd', 'Script')
    zones = []
    # 室內牆面可以分段（area.interior_zones：[(起點欄, 材質), ...]，NE-462：當舖店面木牆、廚房綠漆木牆）；
    # 地形材質的分段與室內牆的分段合併成同一組區段。
    surfaces = list(area.material_zones or [(0, material)])
    walls = list(getattr(area, 'interior_zones', None) or [(0, interior)])
    # 鏤空機率也可以分段（area.hole_zones：[(起點欄, 機率), ...]，NE-462：裝卸間的室內牆不鏤空）；沒寫就整區用主題的值。
    hole_table = list(getattr(area, 'hole_zones', None) or [(0, holes)])
    starts = sorted({s for s, _ in surfaces} | {s for s, _ in walls} | {s for s, _ in hole_table})
    pick = lambda table, at: [value for start, value in table if start <= at][-1] if any(start <= at for start, _ in table) else table[0][1]
    for start in starts:
        surface, wall, zone_holes = pick(surfaces, start), pick(walls, start), pick(hole_table, start)
        surface_ref = w.ext(f'res://data/environment/materials/{surface}.tres')
        body = [f'script = ExtResource("{zone_script}")', f'from_tile = {start}', f'material = ExtResource("{surface_ref}")',
                f'facades = Array[ExtResource("{facade_script}")]([{facade_refs}])']
        if wall:
            # 內牆貼圖的縮放就是材質自己的 texture_scale，磚和板才會是畫的時候定的大小；區域要別的大小再自己寫 area.interior_scale（BG-124、BG-140）。
            scale = getattr(area, 'interior_scale', None) or material_scale(wall)
            body += [f'interior = "res://art/environment/materials/{wall}_body.png"', f'interior_scale = {scale}']
        body += [f'hole_chance = {zone_holes}', f'label = "{area.name}"']
        if not getattr(area, 'pillars', True):
            body.append('pillars = false')
        zones.append(w.sub(body))
    # 照設計排好的樓（area.buildings，BG-114）：[(起點欄, 立面, 一樓, [二樓, 三樓, ...], 屋簷)]，每一層是一串模組編號，例如 '102'。
    buildings = []
    if getattr(area, 'buildings', None):
        building_script = w.ext('res://data/scripts/facade_building.gd', 'Script')
        row = lambda digits: 'PackedInt32Array(%s)' % ', '.join(digits)
        for start, facade, ground, floors, cap, *below in area.buildings:
            facade_ref = w.ext(f'res://data/environment/facades/{facade}.tres')
            buildings.append(w.sub([f'script = ExtResource("{building_script}")', f'from_tile = {start}', f'facade = ExtResource("{facade_ref}")',
                                    f'ground = {row(ground)}', f'floors = Array[PackedInt32Array]([{", ".join(row(f) for f in floors)}])', f'cap = {row(cap)}'] + [f'below = {index}' for index in below]))   # below：樓梯底下看得到的牆用哪一張
    layers = []
    # 一區可以有自己的背景層（area.backdrop，NE-462 室外背景試點：公眾攤道拿掉遠處的電線桿剪影），沒寫就用共用的三層。
    # 自己畫完整的天空與遠景（area.open_sky，NE-708）：[(貼圖, {欄位: 值}), ...]，第一張是天空，其餘由遠到近；不用共用的樓和程式畫的巨塔。
    open_sky = getattr(area, 'open_sky', None) or []
    painted = [w.sub([f'script = ExtResource("{layer_script}")', f'texture = "res://art/environment/backdrop/{tex}.webp"', 'haze = 0.0']
                     + [f'{key} = {value}' for key, value in fields.items()]) for tex, fields in open_sky]
    layers += painted[1:]
    for tex, scroll, bottom, source_width in () if open_sky else (getattr(area, 'backdrop', None) or BACKDROP):
        ext = 'png' if tex == 'near_foreground' else 'webp'
        extra = ['tint = Color(1.3, 1.3, 1.4, 1)', 'texture_scale = 4'] if ext == 'webp' else []
        # 這一層前面的冷霧（area.backdrop_haze，{貼圖: 濃度 0～1}，BG-140）：前一排的輪廓從亮起來的霧前面浮出來。沒寫就依遠近自動。
        if tex in getattr(area, 'backdrop_haze', {}):
            extra.append(f'haze = {area.backdrop_haze[tex]}')
        layers.append(w.sub([f'script = ExtResource("{layer_script}")', f'texture = "res://art/environment/backdrop/{tex}.{ext}"'] + extra +
                            [f'scroll_scale = {scroll}', f'bottom_y = {bottom}', f'source_width = {source_width}']))
    # 遠景裡的單一地標（area.landmarks，BG-138）：夾在中景與近前景之間，[(貼圖, 畫面 x, 底邊 y, 捲動比例, 縮小倍率, 原圖寬)]；最後多寫一個 True＝站在中景後面，樓擋住它的底。
    for tex, x, bottom, scroll, shrink, source_width, *behind in getattr(area, 'landmarks', None) or []:
        layers.insert(1 if behind else 2, w.sub([f'script = ExtResource("{layer_script}")', f'texture = "{tex}"', 'landmark = true', f'landmark_x = {x}', 'haze = 0.0',
                                f'scroll_scale = {scroll}', f'bottom_y = {bottom}', f'texture_scale = {shrink}', f'source_width = {source_width}',
                                'tint = Color(1.5, 1.5, 1.8, 1)', 'glow_intensity = 1.4']))
    sky_sub = painted[0] if open_sky else w.sub([f'script = ExtResource("{layer_script}")', f'texture = "res://art/environment/backdrop/{sky}.webp"', 'scroll_scale = 0.03',
                     'bottom_y = 300.0', 'texture_scale = 2', 'tint = Color(1.38, 1.4, 1.44, 1)', f'source_width = {SKY_SOURCE_WIDTH}',
                     'drift = -3.0'])   # 天空緩慢往左飄（每秒像素）
    dirs = ', '.join(json.dumps(SCENE_PROPS % s) for s in prop_scenes)
    res = [f'script = ExtResource("{w.script_id}")',
           'zones = Array[ExtResource("%s")]([%s])' % (zone_script, ', '.join(f'SubResource("{zone}")' for zone in zones)),
           'backdrop = Array[ExtResource("%s")]([%s])' % (layer_script, ', '.join(f'SubResource("{x}")' for x in layers)),
           f'sky = SubResource("{sky_sub}")',
           f'extra_prop_dirs = PackedStringArray({dirs})']
    if buildings:
        res.append('buildings = Array[ExtResource("%s")]([%s])' % (building_script, ', '.join(f'SubResource("{x}")' for x in buildings)))
    if getattr(area, 'clear_fronts', None):
        res.append('clear_fronts = Array[Vector2i]([%s])' % ', '.join('Vector2i(%d, %d)' % span for span in area.clear_fronts))
    if getattr(area, 'downpipes', None):   # 店面交界的落水管（格）
        res.append(f'downpipes = PackedInt32Array({", ".join(map(str, area.downpipes))})')
    if open_sky:
        res.append('open_sky = true')
    if getattr(area, 'daytime', False):
        res.append('daytime = true')   # 白天的室外：遠方巨塔用白天的樣子（NE-462）
    if getattr(area, 'facade_ambient', None):
        r, g, b, a = area.facade_ambient
        res.append(f'facade_ambient = Color({r}, {g}, {b}, {a})')   # 很暗的室外：立面自己的冷色環境光（NE-462）
    path = os.path.join(THEME_DIR, f'{PREFIX}_{area.id}.tres')
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write(w.render(res))
    return f'res://data/environment/themes/{PREFIX}_{area.id}.tres'


# 每個區域的劇情接點：進場過場、機關頻道播放的場景（劇本在 tools/story/build_ch1_story.py 產生）
# done／cleared：真實機關頻道啟動或解除時寫入的劇情旗標（任務目標與後續對話都讀它，不由場景代替世界事件）。
STORY = {
    'opening_roof': dict(intro='ch1_o_film'),   # 開新遊戲先看開場動畫，最後一格淡掉就是她站的屋頂（ST-89）
    'street': dict(durable=True, cleared={'arena_street_blockade': 'ch1_street_route_open'}),
    'warehouse': dict(durable=True, channels={'watchdog_gate': 'ch1_c11_watchdog'},
                      done={'watchdog_gate': 'watchdog_defeated', 'flood_c': 'ch1_flood_gate_open'}),
    'pawnshop': dict(home_meals={'ch1_dinner_done': True}),   # 吃完晚飯，桌上那份就收掉（NE-683）
    'pawnshop_dawn': dict(intro='ch1_c14_home', home_meals={'ch1_dinner_done': True}),
}


DOOR_MIN = (32, 68)   # 畫出來的門：凜站著 58 像素，門要比人高一個頭、比肩寬


def write_portal(w, p):
    """一扇門的資料（PORTALS 的一筆）；later 是某個旗標成立後改用的內容，只寫和原本不同的欄位，加上 flag。"""
    portal_script = w.ext('res://data/scripts/portal_data.gd', 'Script')
    body = [f'script = ExtResource("{portal_script}")', f'id = &"{p["id"]}"']
    if p['to']:
        body.append(f'target_level = "{p["to"]}"')
        if p.get('target'):
            body.append(f'target_portal = &"{p["target"]}"')
    if p.get('local_replay'):
        body.append(f'local_replay = "{p["local_replay"]}"')
    if p.get('requires'):
        body.append(f'requires_flag = &"{p["requires"]}"')
    if p.get('farewell'):
        body.append(f'farewell_scene = &"{p["farewell"]}"')
    if p.get('hidden_until_open'):
        body.append('hidden_until_open = true')
    if p.get('shut'):
        body.append(f'shut_channel = &"{p["shut"]}"')
    if p.get('locked'):
        body.append(f'locked_text = "{p["locked"]}"')
        translations = localized_lock(p["locked"])
        if translations:
            body.append(f'localized_locked_text = Dictionary[String, String]({json.dumps(translations, ensure_ascii=False)})')
    if p['mode']:
        body.append(f'mode = {p["mode"]}')
    if p.get('prompt'):
        body.append(f'prompt = "{p["prompt"]}"')
        translations = localized_portal_prompt(p["prompt"])
        if translations:
            body.append(f'localized_prompts = Dictionary[String, String]({json.dumps(translations, ensure_ascii=False)})')
    if p.get('preview'):
        body.append(f'cinematic_preview_scene = &"{p["preview"]}"')
    width, height = p.get('w'), p.get('h')
    if p.get('style', 'door') == 'door':
        width, height = max(width or 0, DOOR_MIN[0]), max(height or 0, DOOR_MIN[1])
    if width:
        body.append(f'width = {width}')
    if height:
        body.append(f'height = {height}')
    body.append(f'style = "{p.get("style", "door")}"')
    if p.get('look'):
        body.append(f'look = &"{p["look"]}"')
    if p.get('later'):
        later = p['later']
        follow = write_portal(w, {**p, 'later': None, **later})
        body += [f'later_flag = &"{later["flag"]}"', f'later = SubResource("{follow}")']
    return w.sub(body)


def write_level(area, theme_key=None, level_id=None, map_name=None, persist=True, lighting_events=(), **opts):
    """輸出一個區域的地圖、環境主題與 LevelData。level_id／map_name 不同於區域 id 時共用地圖（天亮的當舖）。"""
    level_id = level_id or area.id
    map_name = map_name or area.id
    theme_path = write_theme(area, theme_key or area.id) if opts.pop('theme', True) else opts.pop('theme_path')
    w = TresWriter('LevelData', 'res://data/scripts/level_data.gd')
    legend = []
    used = sorted(area.chars | {c for c in PORTALS if c in area.chars} | set(opts.pop('extra_chars', '')))
    res = {**RES, **getattr(area, 'res_overrides', {})}   # 這一區自己的版本（例如街道的裂縫牆）
    for c in used:
        if c in res:
            legend.append(f'"{c}": ExtResource("{w.ext(res[c])}")')
        elif c in DYN_RES:
            legend.append(f'"{c}": ExtResource("{w.ext(DYN_RES[c])}")')
        elif c in PORTALS:
            sid = write_portal(w, PORTALS[c])
            legend.append(f'"{c}": SubResource("{sid}")')
    zone_script = w.ext('res://data/scripts/lighting_zone.gd', 'Script')
    zone_ids = []
    for start, blend, profile in area.zones:
        prof = w.ext(f'res://data/lighting/{profile}.tres')
        zone_ids.append(w.sub([f'script = ExtResource("{zone_script}")', f'start_tile = {start}', f'blend_tiles = {blend}', f'profile = ExtResource("{prof}")']))
    theme = w.ext(theme_path)
    traversal = opts.pop('traversal_resource', '')
    lamp_search = opts.pop('lamp_search', '')
    meal_round = opts.pop('meal_round', '')
    collector_round = opts.pop('collector_round', '')
    display_name = opts.pop("display_name", area.name)
    res = [f'script = ExtResource("{w.script_id}")', f'id = &"{PREFIX}_{level_id}"', f'display_name = {json.dumps(display_name, ensure_ascii=False)}',
           'tile_size = 16', f'height = {area.h}',
           'legend = Dictionary[String, Resource]({\n' + ',\n'.join(legend) + '\n})' if legend else 'legend = Dictionary[String, Resource]({})',
           'hints = PackedStringArray(' + ', '.join(json.dumps(h, ensure_ascii=False) for h in area.hints) + ')',
           f'chapter = &"{CHAPTER}"',
           f'persistent_world = {"true" if persist else "false"}',
           f'show_chapter_card = {"true" if opts.pop("show_card", False) else "false"}',
           f'environment = ExtResource("{theme}")',
           f'layout_path = "res://data/levels/{PREFIX}_{map_name}_map.json"',
           'lighting_zones = Array[ExtResource("%s")]([%s])' % (zone_script, ', '.join(f'SubResource("{z}")' for z in zone_ids))]
    if traversal:
        res.append(f'traversal_trial = ExtResource("{w.ext(traversal)}")')
    if lamp_search:
        res.append(f'lamp_search = "{lamp_search}"')
    if meal_round:
        res.append(f'meal_round = "{meal_round}"')
    if collector_round:
        res.append(f'collector_round = "{collector_round}"')
    if lighting_events:
        event_script = w.ext('res://data/scripts/lighting_event.gd', 'Script')
        events = []
        for ident, start, end, profile, condition in lighting_events:
            event_profile = w.ext(f'res://data/lighting/{profile}.tres')
            events.append(w.sub([f'script = ExtResource("{event_script}")', f'id = &"{ident}"',
                                 f'start_tile = {start}', f'end_tile = {end}',
                                 f'profile = ExtResource("{event_profile}")', f'requires_flag = &"{condition}"']))
        res.append(f'lighting_events = Array[ExtResource("{event_script}")]([' + ', '.join(f'SubResource("{event}")' for event in events) + '])')
    localized = AREA_NAMES.get(display_name)
    if localized:
        res.insert(3, f'localized_names = Dictionary[String, String]({json.dumps(localized, ensure_ascii=False)})')
    story = STORY.get(level_id, {})
    if story.get('health_rewards'):
        rewards = ', '.join(f'&{json.dumps(key)}: {amount}' for key, amount in story['health_rewards'].items())
        res.append('story_health_rewards = Dictionary[StringName, int]({' + rewards + '})')
    if story.get('home_meals'):
        res.append('home_meals = Dictionary[StringName, bool]({' + ', '.join(f'&"{flag}": {str(clears).lower()}' for flag, clears in story['home_meals'].items()) + '})')
    if story.get('durable', False):
        res.append('durable_channel_results = true')
    if story.get('intro'):
        res.append(f'intro_scene = &"{story["intro"]}"')
    if story.get('channels'):
        res.append('channel_scenes = Dictionary[StringName, StringName]({' + ', '.join(f'&"{k}": &"{v}"' for k, v in story['channels'].items()) + '})')
    for key, field in (('done', 'channel_done_flags'), ('cleared', 'channel_cleared_flags')):
        if story.get(key):
            res.append(f'{field} = Dictionary[StringName, StringName](' + '{' + ', '.join(f'&"{k}": &"{v}"' for k, v in story[key].items()) + '})')
    for key, field in (('done_extra', 'channel_done_extra_flags'), ('cleared_extra', 'channel_cleared_extra_flags')):
        if story.get(key):
            entries = ', '.join('&' + json.dumps(channel) + ': PackedStringArray(' + ', '.join(json.dumps(flag) for flag in flags) + ')' for channel, flags in story[key].items())
            res.append(f'{field} = Dictionary[StringName, PackedStringArray](' + '{' + entries + '})')
    triggers = [scene for _, scene in sorted(area.triggers)]
    # 天亮的當舖與當舖共用地圖：& 標記還在，晚飯場景已經看過，不會重播。
    res.append('story_triggers = PackedStringArray(' + ', '.join(json.dumps(t) for t in triggers) + ')')
    # 謎題房（NE-473）：area.puzzle_rooms 是 data/puzzles/ 底下的資源路徑。
    puzzle_rooms = getattr(area, 'puzzle_rooms', [])
    if puzzle_rooms:
        script = w.ext('res://data/scripts/puzzle_room_data.gd', 'Script')
        refs = ', '.join(f'ExtResource("{w.ext(path)}")' for path in puzzle_rooms)
        res.append(f'puzzle_rooms = Array[ExtResource("{script}")]([{refs}])')
    opts.setdefault('death_credit_cap', 250)
    for key, value in opts.items():
        res.append(f'{key} = {value}')
    path = os.path.join(LEVEL_DIR, f'{PREFIX}_{level_id}.tres')
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        f.write(w.render(res))
    print('wrote', path)



# NE298 authored room data: these wrappers preserve original content identities.
# The chapter-two/three builders use the common shell, not these chapter-one rooms.
def _retired_gate_glyphs(area):
    """Read the existing gate owner contract; live combat gates are not removed."""
    retired = set()
    for encounter in area.encounters:
        if not encounter.get('gate_char'):
            continue
        path = os.path.join(ENCOUNTER_DIR, f'{PREFIX}_arena_{encounter["key"]}.tres')
        with open(path, encoding='utf8') as source:
            text = source.read()
        lock = re.search(r'^lock_combat_area\s*=\s*(.+)$', text, re.MULTILINE)
        if (re.search(r'^kind\s*=\s*1\s*$', text, re.MULTILINE)
                and re.search(r'^arena_gate\s*=\s*true\s*$', text, re.MULTILINE)
                and (lock is None or lock.group(1).strip() == 'false')):
            retired.add(encounter['gate_char'])
    return retired


def placement_id(area_id):
    """Scenery placement key for an area; chapter builders override this hook."""
    return area_id


def _v2_area(old):
    path = os.path.join(LEVEL_DIR, f'{PREFIX}_layout_v2.json')
    with open(path, encoding='utf-8') as source:
        authored = json.load(source)
    if not isinstance(authored, dict) or authored.get('version') != 2 or not isinstance(authored.get('areas'), dict) or old.id not in authored['areas']:
        raise ValueError(f'{path}/{old.id}: missing layout revision 2')
    spec = authored['areas'][old.id]
    if not isinstance(spec, dict) or not isinstance(spec.get('geometry'), dict):
        raise ValueError(f'{path}/{old.id}: expected an authored geometry object')
    legacy = copy.deepcopy(spec.get('legacy_layout'))
    if not isinstance(legacy, dict) or set(legacy) != {'revision', 'cell_offset', 'cells'} or not isinstance(legacy['cell_offset'], list) or len(legacy['cell_offset']) != 2 or not isinstance(legacy['cells'], dict) or len(legacy['cells']) > 4096:
        raise ValueError(f'{path}/{old.id}/legacy_layout: expected revision, offset and bounded cell mapping')
    dx, dy = legacy['cell_offset']
    if type(legacy['revision']) is not int or legacy['revision'] != 1 or type(dx) is not int or type(dy) is not int:
        raise ValueError(f'{path}/{old.id}/legacy_layout: invalid revision/offset')
    area = Area(old.id, old.name, old.w, old.ground + dy, height=spec['height'], **old.options)
    for key, point in legacy['cells'].items():
        parts = key.split(',')
        if len(parts) != 2 or not all(part.isdigit() for part in parts):
            raise ValueError(f'{path}/{old.id}/cells/{key}: invalid old cell')
        x, y = map(int, parts)
        if key != f'{x},{y}' or not 0 <= x < old.w or not 0 <= y < old.h or old.grid.at(x, y) in '.#=':
            raise ValueError(f'{path}/{old.id}/cells/{key}: no original content at this cell')
        if not isinstance(point, list) or len(point) != 2:
            raise ValueError(f'{path}/{old.id}/cells/{key}: expected two integer coordinates')
        area.grid._point(*point)
    area.hints = list(old.hints)
    area.triggers = list(old.triggers)
    area.encounters = copy.deepcopy(old.encounters)
    area.zones = list(old.zones)
    area.material_zones = list(old.material_zones)
    area.regions = [dict(r, y0=r['y0'] + dy, y1=r['y1'] + dy) for r in old.regions]
    area.props = copy.deepcopy(old.props)
    area.legacy_props = prepare_props(old.props, placement_id(old.id))
    area.prop_floors = dict(spec.get('prop_floors', {}))
    area.prop_overrides = copy.deepcopy(spec.get('prop_overrides', {}))
    for prop in area.props:
        if 'y' in prop:
            prop['y'] += dy
        if 'ceiling_row' in prop:
            prop['ceiling_row'] += dy
    area.combat, area.group = old.combat, old.group
    area.features = dict(old.features)
    area.legacy_layout = legacy
    retired_gates = _retired_gate_glyphs(old)
    area.retired_gate_glyphs = retired_gates
    area.capability_targets = copy.deepcopy(spec.get('capability_targets', {}))
    area.legacy_rows = old.grid.rows()
    geometry = spec['geometry']
    if not geometry.get('reset_geometry', False):
        for y, row in enumerate(area.legacy_rows):
            for x, char in enumerate(row):
                area.grid.put(x + dx, y + dy, char if char in '.#=' else '.')
    if geometry.get('fill_upper', 0):
        area.block(0, area.w - 1, 0, geometry['fill_upper'] - 1)
    for rect in geometry.get('clear', []):
        area.clear(*rect)
    for rect in geometry.get('blocks', []):
        area.block(*rect)
    for x0, x1, y in geometry.get('platforms', []):
        area.platform(x0, x1, y)

    def standing_row(x, preferred):
        candidates = [y for y in range(HEADROOM - 1, area.h - 1)
                      if area.grid.at(x, y + 1) in '#='
                      and all(area.grid.at(x, y - k) not in '#=' for k in range(HEADROOM))]
        if not candidates:
            raise ValueError(f'{old.id}: no standing row for marker at x={x}')
        return min(candidates, key=lambda y: abs(y - preferred))

    for y, row in enumerate(area.legacy_rows):
        for x, char in enumerate(row):
            if char in '.#=':
                continue
            if char in retired_gates:
                # Keep old-cell migration metadata and resource files, but the
                # new room no longer places a hidden, noncolliding legacy door.
                continue
            key = f'{x},{y}'
            nx, ny = legacy['cells'].get(key, [x + dx, y + dy])
            if key not in legacy['cells'] and (char.isdigit() or char in '&H'):
                ny = standing_row(nx, ny)
            elif char == '*' and area.grid.at(nx, ny) in '#=':
                ny = max(2, standing_row(nx, ny) - 4)
            area.grid._point(nx, ny)
            if area.grid.at(nx, ny) != '.':
                raise ValueError(f'{old.id}/{key}/{char}: new cell ({nx},{ny}) occupied by {area.grid.at(nx, ny)!r}')
            area.put(nx, ny, char)
            if [nx, ny] != [x + dx, y + dy]:
                legacy['cells'][key] = [nx, ny]
    # Authored additions that did not exist in revision 1 (new pickups and signs).
    for x, y, char in spec.get('markers', []):
        if char in PORTALS or char.isdigit():
            raise ValueError(f'{path}/{old.id}/markers: {char!r} is not a plain content marker')
        area.put(x, y, char)
    for x, text, row in spec.get('hints', []):
        area.hint(x, text, row=row)
    glyphs = {'vault_street':'↞', 'street_vault':'↠', 'street_roof':'↟', 'roof_maintenance':'↧'}
    for portal in spec['portals']:
        char = portal.get('glyph') or glyphs[portal['id']]
        if char in PORTALS and PORTALS[char]['id'] != portal['id']:
            raise ValueError(f'{path}/{old.id}/portals/{portal["id"]}: glyph {char!r} already used by {PORTALS[char]["id"]}')
        PORTALS[char] = dict(id=portal['id'], to='res://data/levels/' + portal['target_level'] + '.tres',
                            target=portal['target_portal'], requires=portal['requires_flag'], mode=0,
                            prompt=portal.get('prompt', '{interact} 走維修通道'),
                            locked=portal.get('locked', '先拿到倉庫的資料盤。' if portal['requires_flag'] else ''),
                            style=portal.get('style', 'door'), w=portal.get('w', 24), h=portal.get('h', 56))
        area.put(*portal['cell'], char)
    return area


def build_rooftop():
    area = _v2_area(_build_rooftop_v1())
    next(p for p in area.props if p['id'] == 'rooftop__dish_pair')['x'] = 18   # 收訊碟移到前面沒有踏板柱子擋住的地方（BG-148）
    # 會塌的走道（NE-420，玩法線的示範）：三段踏板與一格會塌的走道。
    for x0, x1, y in ((9, 11, 47), (14, 15, 44), (30, 32, 44)):
        area.platform(x0, x1, y)
    area.put(16, 44, '┅')
    # 第一次「要衝刺才過得去」（NE-462，UI 線轉交：衝刺原本只靠看板的字教）。屋頂中段半空一小截維修架，上面一包信用點，
    # 從屋頂地面看得到：從地面跳搆不到（高 8 格，跳躍約 5.4 格），從右邊往上的維修平台（第 54 欄起、第 45 列）或左邊會塌的
    # 走道（第 32 欄、第 44 列）跳過去也差一截，要跳起來再空中衝刺才到得了（tools 的衝刺探針實測，數字寫在票上）。
    # 沒過去只是掉回屋頂地面，不會卡住；不放字。
    area.platform(42, 43, 42)
    area.put(43, 41, 'c')
    # 維修架上一盞小小的紅色警示燈（高處的維修點本來就會有；也讓玩家注意到這截架子）。燈具寫明、壓低，不閃。
    area.fixed_lamps({(42, 41): "obstruction_beacon"}, glow=0.5, energy=0.5)
    # 茶座旁的工作燈寫明款式：這一格照區域的供電會擲成壞燈，茶座整個看不見（BG-124）。
    area.fixed_lamps({(41, 44): "tripod_flood", (66, 44): "bulkhead_wall"}, existing=True)
    # 場景檢查：這包信用點要空中衝刺才到得了（一般跳躍到不了、加上衝刺的水平距離到得了），不是放錯位置。
    area.capability_targets = dict(getattr(area, 'capability_targets', {}) or {}, **{'43,41': {'ability': 'dash'}})
    # 信用點的新位置寫在 ch1_layout_v2.json 的 legacy_layout（"20,17" → [31, 43]），存檔裡撿過的記錄才對得上。
    area.features.update(loop='維修階梯接街道上層；資料盤取得後雙向開放', vertical='屋頂地面與維修出口兩層')
    # 整理（BG-114）：中景不再隨機撒木箱、油桶、垃圾桶，手擺的屋頂擺設各有位置；欄杆只留屋頂盡頭臨空的那一段（第 60～72 欄），上緣的吊纜留兩三條。
    # 屋頂層只放屋頂該有、凜用得到大小的東西（BG-124）：原本背後貼著她腳下地面線的是縮小版的紅磚樓（店面、布棚、門只到小腿到腰）。
    # 現在凜站的這一層後緣是一道到腰的紅磚女兒牆；原本那些縮小的樓退到牆後，讀成隔一條街的樓：一樓的小店與門沉在女兒牆下面看不到，
    # 只露出上面幾層（原本的老公寓與磚造舊樓的窗），樓與樓之間露出天空。屋頂上只有盡頭一間凜用得到大小的紅磚水箱房，門上一盞燈。
    # 對街的公寓最下面一層是素面磚（被女兒牆擋住的樓層），窗從凜的頭頂以上才開始，不會像貼地的兩層小樓。
    # 維修出口的門開在樓梯間小屋上，架子接到右邊的牆（BG-143）：原本只有一扇門框立在半空，後面是天空。
    area.prop('rooftop__stairwell_hut', 63, y=31, dx=2)
    area.buildings = list(ROOFTOP_BUILDINGS)   # 第二章的屋頂茶座是同一個屋頂，共用這一排
    return area


def build_street():
    area = _v2_area(_build_street_v1())
    area.put(160, 36, 'σ')   # 蒸汽閥（NE-398）：路障前的掩護
    # 安全段的兩位街坊（故事線 ST-59）：走到第 27 欄時聊起天，人站在第 29、32 欄。
    # 字元只在第一章的街道用（第三章的 Ⓦ 是等候臺），所以不放進各章共用的 RES，在這裡才登記。
    RES.update({'Ⓕ': 'res://data/npcs/ch1_street_flyer.tres', 'Ⓦ': 'res://data/npcs/ch1_street_worker.tres', 'Ⓖ': 'res://data/enemies/ch1_supper_guard.tres'})
    # 街道的裂縫牆是自己的版本（照地面剖面的冷灰石牆配色）：地圖字元用 Ẋ，不和保險庫的 X（ch1_secret_wall）同一個字元指兩種東西。
    for y in range(area.grid.h):
        for x in range(area.grid.w):
            if area.grid.at(x, y) == 'X':
                area.grid.put(x, y, 'Ẋ')
                area.chars.add('Ẋ')
    area.chars.discard('X')
    area.res_overrides = {'Ẋ': 'res://data/props/ch1_street_secret_wall.tres'}
    area.trigger(27, 'ch1_b_street_chatter')
    # 破掉的蒸汽管擋在往市集高台的路上（NE-637）：滑步第一次真的用得到的地方。
    area.put(44, 51, '♨')
    # 高街和低街之間的兩座鋼樓梯（BG-163）：住在這裡的人每天走的路。樓梯口靠著擋土牆，街面不擋，亮著的櫥窗前面也不擋；
    # 往回走到中間的平台，折返再上去。踩著下段往上跳就能抄到上段，比走完兩段快。
    area.slope(45, 61, 42, 52, '從街上走到平台的下段。每天上下班的人走的樓梯', kind='steel_stair', posts=(53,))
    area.platform(42, 44, 42, 'steel_landing', '折返的地方，剛好在食堂屋頂旁邊', posts=(42, 44))
    area.slope(45, 63, 42, 32, '從平台接到上面那條街', kind='steel_stair', posts=(53, 62))
    area.slope(138, 149, 45, 52, '從低街走到平台的下段。漲水時要從這裡撤到高處', kind='steel_stair', posts=(142,))
    area.platform(136, 137, 45, 'steel_landing', '折返的地方，靠著公寓的側牆', posts=(137,))
    area.slope(138, 151, 45, 37, '從平台接到路障高台', kind='steel_stair', posts=(142, 150))
    # 快的路走屋頂：從高街跳到公寓的屋頂，再落到右邊樓梯的上段，不用下到低街。
    area.platform(132, 139, 41, 'roof_edge', '公寓自己的屋頂')
    # 收帳人封住的路口：兩棟樓之間的天橋底下放下一扇鐵捲門，聽完鷺的工作才會打開（NE-637）。第一趟走到這裡就知道菜車為什麼沒來。
    area.platform(77, 85, 24)
    area.put(81, 31, '⛒')
    area.trigger(77, 'ch1_o_blocked', row=31)
    area.put(36, 51, 'Ⓕ')   # 巷口右邊、食堂門旁：左邊停菜車、車尾搬菜（NE-681）
    area.put(31, 51, 'Ⓦ')   # 站在巷口左邊，不擋住巷子（BG-165）
    # 剪電線用的匕首留在低街盡頭的樓梯底下（NE-637）：過了第一個拿刀的收帳人（第 133 欄）才走得到，不會比熱刃早拿到。
    area.put(140, 51, 'u')
    # 一棟一棟排好的樓（BG-114，規則見 design/22-living-scenes/VISUAL_CLUTTER.md）：原本三套牆的零件與顏色，一棟一種窗、一種窗距、一種窗光；
    # 亮窗集中成一組，棟與棟之間是一段矮牆，上面露出天際線。模組編號見 assets_src/pipeline/facades.json 的 street_*。
    # 和主角踩同一條地面線的樓是她用得到的大小（BG-124）：門兩公尺、窗台到腰、布棚高過頭。
    area.buildings = [(0, 'street_shop', '012', ['012'], '012'),   # 當舖：鐵窗櫥窗、掛招牌的門口、樓上是家裡的燈
                      (12, 'street_depot', '45', [], '02'),        # 停業的店：平房，鐵捲門前是被鍊住的攤子；右邊屋簷垮了一角，露出鋼筋與天際線
                      (20, 'street_flat', '012', ['045'], '012'),  # 公寓：只有一樓雜貨店開著燈，街坊在門口聊天；樓上沒有人住
                      (32, 'street_wall', '3', [], '0'),           # 電話亭巷口：看得到裡面，盡頭有燈（BG-165）
                      (36, 'street_market', '01', ['20'], '01'),                # 食堂：魚車停在門與櫃台之間的空牆前
                      (44, 'street_market', '67', [], '20'),                    # 櫃台對著第一段踏板；平房，上面看得到天空
                      (52, 'street_wall', '1', [], '0'),                        # 電線桿後面
                      (56, 'street_tower', '64', [], '20'),     # 左邊鋼樓梯後面的窄樓：樓梯下段經過的那一格沒有窗
                      # 市集高台
                      (64, 'street_flat', '65', [], '01'),                      # 平房，上面看得到天際線
                      (72, 'street_flat', '346', ['504'], '120'),
                      (84, 'street_wall', '0', [], '0'),
                      (88, 'street_tower', '012', ['214', '421', '142'], '102'),       # 開著燈的小店；樓上全暗
                      (100, 'street_flat', '568', [], '104'),                   # 重生看板後面留一面空牆，看板才讀得清楚；牆的右上角垮掉
                      (112, 'street_market', '23', [], '21'),                  # 冒蒸汽的人孔旁的櫃台；平房，後面看得到天際線
                      # 低街
                      (120, 'street_tower', '340', ['241', '124'], '012'),   # 低街的高樓，從市集高台的邊緣看得到上面幾層；整棟停電
                      (132, 'street_flat', '03', ['03'], '20'),                # 樓上住戶留一盞燈
                      (140, 'street_wall', '02', [], '01'),                     # 潮位尺後面是防潮矮牆，漲水沖開一個缺口
                      # 路障高台
                      (148, 'street_flat', '712', [], '301'),                   # 低街的盡頭是灰泥牆平房，一樓開著燈的小店（原本這段就是一排亮著的店面），上面露天空
                      (160, 'street_tower', '34', ['21'], '12'),
                      (168, 'street_wall', '1', [], '0'),
                      (172, 'street_flat', '653', [], '101'),                   # 收帳桌背後是空牆
                      # 碼頭
                      (184, 'street_wall', '4', [], '0'),                      # 往市集的巷口：收帳人用鐵網門鎖起來了（BG-165）
                      (188, 'street_dock', '456', [], '010'),                  # 這一章要去的倉庫：推開的大滑門（第 194～200 欄，裡面亮著、隔一道鐵網，ST-90），平房，上面露天空
                      (200, 'street_dock', '32', ['21'], '01')]                 # 倉庫辦公室在二樓，加班的燈還亮著，入口的門上一盞燈；左邊碼頭上面看得到天空
    area.clear_fronts = [(37, 63), (91, 108), (110, 119)]   # 魚車到左邊樓梯、小店與重生看板、食堂櫃台前面不立走道的柱子
    area.prop('pawnshop_front__pawn_sign_street', 4, y=46, dx=5, dy=9, support='wall')  # 當舖的招牌掛在門楣上方
    area.prop('harbor_street__umbrella_stand', 8, y=51, dx=2)                    # 門邊的傘架，走過會晃
    # 每個畫面寬至少一件自己會動的東西（BG-124），只用現成的：公寓外牆垂下的電線、小店門口吊著的燈泡，風一吹就晃。
    area.prop('clothesline', 74, y=31, dx=8)                                         # 市集高台二樓住戶晾的衣服；右邊的牆面留空，再過去是矮牆前的棚子
    # 封死的門前面不掛燈，亮著的門才進得去（BG-165）。
    area.prop('pawnshop_front__hanging_bulb', 100, y=27, dy=-1, support='wall')       # 小店旁邊那堆貨的上面
    area.prop('pawnshop_front__hanging_bulb', 137, y=46, dy=-8, dx=-2, support='wall')  # 右邊樓梯的平台底下
    area.prop('harbor_street__pole_wire_knot', 148, y=51)                            # 低街盡頭的電線桿，電線在這裡打結
    area.prop('harbor_street__fallen_awning', 65, y=31, dx=-8)                       # 倒掉的攤子留下的雨棚，一邊的架子斷了
    # 每件東西說得出是誰放的（BG-147）：
    # 發傳單那一家的棚子收在公寓門口，平常沒開燈（她被趕走以後才再點起來的那條線，見 design/27-one-loop/DESIGN.md 第 7 節）；
    # 市集高台那座架在兩棟樓中間的矮牆前，是她白天擺東西的地方，打架時人會從底下經過。店家自己有雨棚，棚子不立在店門前。
    area.prop('harbor_street__tin_shelter', 18, y=51, dx=2)
    area.prop('dawn_noodle_stall__stool_stack', 19, y=51, dx=8)
    area.prop('harbor_street__tin_shelter', 84, y=31, dx=-8)
    # 裂縫牆這個角落只留兩個看點（BG-157）：第一眼是裂牆，第二眼是往右的路。歪電線桿、垃圾桶、冒煙的麵桌、近前景的欄杆都拿掉了，不要再往第 183～190 欄加東西。
    # 倉庫後門：守衛自己的小門，夜裡拉下鐵捲門，看得出她進不去（BG-165）；底下的縫透出裡面的燈（ST-90）。
    area.prop('door_parts__steel_frame', 191, y=51, support='wall')
    area.prop('door_parts__shutter', 191, y=51, dx=5, support='wall')
    # 大滑門裡面關著看門狗：狗和前面的鐵網由 data/street_acts/ch1_dog_wound_up.json 擺。
    # 吃麵的守衛（NE-682）：自己找這張桌子坐下，被驚動才站起來。桌子靠著後門，和門共用一片雨遮；再往右離倉庫的出入口太近，她一出來就會被看到，
    # 再往左就擠到裂牆（BG-157）。護盾電池（ch1_layout_v2.json 的 188,19）讓開一格，站著撿不會撞到他。
    area.prop('dawn_noodle_stall__noodle_bowls_table', 188, y=51, dx=5)
    area.prop('harbor_street__tin_eave', 188, y=46, dx=2, support='wall')
    area.encounter('後門吃麵', 189, 189, [(189, 'Ⓖ', 51)])
    # 門裡面有兩個守衛在聊天（NE-606），走過門口聽得到；人不出現。聊到一半鑰匙掉了，兩個人都不敢出聲（ST-90）。
    # 路上的小戲寫在 data/street_acts，走掉回頭再看得到一次。門縫的燈也在那裡。
    # 低的地方排不掉的水，都在電線桿與看板的底下：電打下來會傳過去（BG-146）。
    for x, row in ((51, 51), (99, 31), (108, 31), (145, 51)):
        area.prop('puddle', x, y=row)
    # 高處往倉庫維修道的門開在樓梯間上（BG-140）：原本只有一扇門框立在半空，後面是天空。門畫在擺設裡，出入口不另外畫門。
    area.prop('rooftop__stairwell_hut', 118, y=15)
    area.prop('rooftop__stairwell_hut', 43, y=15, dx=2)    # 往屋頂維修道的門也一樣（BG-143）
    # 夜裡霧色比天空亮，立面霧只加一點（BG-69）。
    area.map_extra = {'facade_haze': 0.1, 'midground': {'pieces': ['vending_machine', 'trash_can', 'crates_stack', 'barrels'], 'from': 36, 'to': 206,
                                                                                # 中景（BG-69）：一件一個理由（BG-114）
                                                                                'at': [['vending_machine', 60.4, 51], ['trash_can', 71.6, 31], ['trash_can', 152]]}}   # 近前景不放（ST-90）：碼頭那一段前面是後門的門縫和狗窗，要看得到
    area.map_extra['street_acts'] = [f'res://data/street_acts/{act}.json' for act in ('ch1_canteen_boots', 'ch1_dropped_keys', 'ch1_dog_wound_up', 'ch1_truck_stopped', 'ch1_truck_search', 'ch1_veg_truck')]
    area.map_extra['voices'] = [{'cell': [191, 51], 'speaker': 'wh_guard'}, {'cell': [192, 51], 'speaker': 'wh_guard_b'}]
    # 路障高台裡的秘密房（NE-458）：挖空的實心地形畫室內牆，不透出街景（畫面線 BG-85 的 interior_backs）。
    area.map_extra['interior_backs'] = [[176, 181, 49, 51]]
    # 裂縫牆後的小房間有人躲過，留下一盞燈（BG-140）：燈就掛在牆背後，光從裂縫透出來（BG-157）。
    area.fixed_lamps({(181, 49): 'cage_worklight'}, glow=0.4, energy=0.45)
    # 牆外正上方一盞壁燈照著裂縫（BG-157）：這個角落最亮的就是裂牆，也照亮旁邊那條窄牆。
    area.fixed_lamps({(183, 46): 'bulkhead_wall'}, glow=0.5, energy=0.75)
    # 路障高台這一大塊實心牆在鏡頭裡占半個畫面（BG-157）：看得到石塊與水管，不是一片死黑。
    # 整條街同一個亮度：分段調亮會在地面下留一條直的明暗分界（BG-156）。
    area.map_extra['ground_section'] = {'style': 'masonry', 'start': 14, 'fade': 0.6, 'under_deck': 1.0, 'lip_shadow': 0.7, 'piles': [56, 104], 'pipes': 0.5,
                                        'min_level': 0.19, 'fade_depth': 165,
                                        'face': 'res://art/environment/walls/quay_face.webp'}   # 往上走的兩面高牆是碼頭的擋土牆，不是一片死黑
    # 一段路一種燈（BG-114）：住家這段是牆上的鵝頸燈，低街是招牌的粉紅燈管，收帳人的路障掛紅燈籠；電線桿上維持原本的路燈。燈色照區段的，不動。
    # 重生看板的燈裝在看板上方的牆上，看板前面不立桿子。
    area.fixed_lamps({(11, 44): 'gooseneck_sign', (31, 44): 'gooseneck_sign', (54, 44): 'street_head',
                      (126, 44): 'neon_tube_bracket', (150, 44): 'street_head', (176, 32): 'led_lantern', (201, 44): 'bulkhead_wall'}, existing=True)
    # 清掃兵的衣服和這面灰泥牆一樣淺：燈壓低，牆暗下來他才跳得出來（BG-158）。
    area.fixed_lamps({(78, 27): 'gooseneck_sign'}, glow=0.7, energy=0.35, existing=True)
    # 其餘的燈都打得壞；每一段路留一盞打不壞的（BG-147）：市政路燈是鋼殼的（54、150），看板旁的燈桿與倉庫門邊是防水的籠燈（109、201）。
    area.fixed_lamps({(109, 27): 'bulkhead_wall'}, energy=0.8, wall_shadow=False)
    # 左邊樓梯的樓梯口在電線桿的燈外面，矮房子的牆上留一盞（右邊那座在電線桿底下）。
    area.fixed_lamps({(62, 47): 'bulkhead_wall'}, glow=0.5, energy=0.6, wall_shadow=False)
    # 倒掉的攤子還沒拆完，拆工留下一支工作燈（BG-140）。
    area.fixed_lamps({(69, 27): 'tripod_flood'}, glow=0.5, energy=0.6)
    # 吃麵的守衛頭上一盞小燈，只照桌子這一塊（BG-158）；最亮的還是左邊的裂牆。
    area.fixed_lamps({(189, 47): 'bulkhead_wall'}, glow=0.5, energy=0.5, radius=0.5, wall_shadow=False)
    # 街後面的工業區冷光：遠樓、中景樓前面各一層霧，缺角的屋簷、鋼架與歪掉的電線桿才從背景浮出來（BG-140）。
    # 不要近處那層電線桿剪影（BG-157）：它的十字桿和街上的電線桿、燈疊在一起，每個畫面都多一根搶眼的桿子。
    area.backdrop = BACKDROP[:2]
    area.backdrop_haze = {'far_skyline_steel': 0.62, 'mid_buildings_steel': 0.4}
    # 看板上方的燈裝在牆上、緊貼走道：主角站在燈旁時影子會被推到看板右邊、放大成一團，這盞不投牆上的影子（BG-124）。
    # 往上一格（BG-154）：燈罩原本壓在看板那張臉的額頭上。
    area.grid.put(104, 27, '.')
    area.fixed_lamps({(104, 26): 'gooseneck_sign'}, wall_shadow=False)
    area.features.update(loop='資料盤取得後，維修高路連屋頂與倉庫深處',
                         vertical='低處街口、市集高臺、排水線與路障高路',
                         reward='市集上方第23列信用點：取得空中再躍後回訪', landmark='上方維修管線與下方排水口')
    return area


def pipe_ends(area, runs, low_row, top_row=None):
    """沿牆兩條橫管的兩頭各接一段直管往上轉出畫面，不斷在牆中間（BG-124）。runs 是 (起欄, 終欄)；
    終欄寫 None 表示那頭本來就收進別的東西後面（倉庫的直立輸送道），不再接直管。直管下緣對齊下面那條橫管。
    top_row 是天花板或樓板底下的第一列，直管一路接到那裡（BG-154：直管太短，頂端還是斷在牆中間）。"""
    width, tall = 6.7, 4   # pipe_vertical 的寬（像素）與高（格）
    rows = [low_row]
    while top_row is not None and rows[-1] - tall + 1 > top_row:
        rows.append(max(rows[-1] - tall, top_row + tall - 1))
    for start, end in runs:
        for row in rows:
            area.prop('pipe_vertical', start, y=row, support='wall')
            if end is not None:
                area.prop('pipe_vertical', end - 1, y=row, dx=16 - width, support='wall')


def build_warehouse_pair():
    front, back = _build_warehouse_pair_v1()
    front, back = _v2_area(front), _v2_area(back)
    # 吊掛貨箱，砸到地上就散掉（NE-606）：留在原地的話，左邊那個會占住拉鐵門的位置，右邊那個會擋住看門狗繞橫梁的路。
    front.put(37, 48, '⁇')   # 開關守衛頭上（NE-397）。不掛提示（NE-462、NE-606）
    front.put(52, 48, '⁇')   # 綠貨櫃和橫梁之間：看門狗打鬥時最常站的地方（實測中位數在第 53 欄）
    # 保留（地圖線）：倉庫第 52～56 欄的地面不要放東西擋住，看門狗要從這裡繞橫梁。
    # 蒸汽閥（地圖線 NE-450）：保險箱平台上，槍手與督察之間；射開後蒸汽牆擋住督察那一側的子彈。
    back.put(31, 28, 'σ')
    # 第一章的步槍（玩法線 NE-433）：倉庫深處入口、檢查點右邊；看門狗倒下（watchdog_defeated）後才出現。
    # 字元只在這裡用（MAP_GLYPHS.md）；之後每章一把，各用自己的字元。
    RES['⇶'] = 'res://data/weapon_grants/ch1_rifle.tres'
    back.put(10, 48, '⇶')
    # 六項第 3 項（BG-124）：每個畫面寬一件自己會動、一件碰到會動。貨與搬運：地上一落一落包膜的棧板（走過膜會被帶動），
    # 閘門邊與大廳裡的旋轉警示燈，平台底下垂著吊鏈。第 52～56 欄（看門狗的吊掛貨箱）照舊不放。
    # 一個區域只留四落、位置各有理由（BG-140）：進貨口、水泵旁、輸送道、堆高機旁。
    for i, x in enumerate((29, 80, 108, 150)):
        front.prop('dock_warehouse__wrapped_pallets', x, flip=i % 2 == 1)
    front.prop('dock_warehouse__hoist_chain', 28, y=36)
    # 進場短片（NE-638，data/area_films/ch1_warehouse.json）：天車把這個貨櫃從門口甩到這裡砸下來。它本來就擺在這裡，短片只是演它怎麼來的；
    # 軌道從門口走到貨櫃上面，捲揚機停在它正上方，斷掉的吊具還躺在它頂上。貨櫃在後排，走道照樣通。
    for i in range(4):
        x = 16 + i * 206
        front.prop('dock_warehouse__crane_rail', x // 16, y=36, dx=x % 16, support='ceiling')
    front.prop('dock_warehouse__closed_container', 34, y=48)
    front.prop('dock_warehouse__crane_trolley', 38, y=36, dx=7.2, dy=14, support='hang_prop', support_id='dock_warehouse__crane_rail', support_x=39, support_dy=10)
    front.prop('dock_warehouse__sling_lying', 33, y=43, dx=10.5, dy=10, support='prop', support_id='dock_warehouse__closed_container', support_x=34, support_dy=11)
    for x in (88, 140):   # 警示燈只立在會動的東西旁邊（BG-140）：水泵與第一道閘門、第三道閘門；看門狗的狗屋旁另有一盞
        front.prop('dock_warehouse__rotating_beacon', x)
    # 倉庫深處（BG-148）：貨板三落各有去處——門口等著送走、剛從橘色貨櫃卸下來、小龍門吊正要吊起來的那一落。
    for x, flip in ((14, True), (78, False), (86, True)):
        back.prop('dock_warehouse__wrapped_pallets', x, flip=flip)
    back.prop('factory_office__safe_closed', 39, y=28, dx=13.5, react='vault_safe')   # 劇情說的保險箱：資料盤收在裡面，拿到的那一刻門才開
    back.prop('forklift', 57, y=48)                             # 停在貨櫃門口前，正在卸貨
    back.prop('dock_warehouse__hoist_chain', 30, y=30)    # 保險箱平台底下
    back.prop('dock_warehouse__rotating_beacon', 112, y=48)   # 儲物間的閘門要動之前先亮
    # 倉庫是貨與搬運的地方（BG-124）：牆不再是一整片同樣的板子——高處開氣窗（外面在下雨、會閃電）、沿牆走水管、
    # 立柱漆著淹水刻度；貨靠牆堆（棧板、箱、桶、貨櫃），搬運的設備停在貨旁（手推車、堆高機、吊鉤、門式吊車、輸送帶）。
    # 全部在背景層，不動碰撞與打鬥的動線。
    for x in (20, 76, 128):
        front.prop('window_rain', x, y=40, support='wall')   # 站在地上抬頭看得到（畫面只有約 11 列高）
    for x in (60, 64, 68, 100, 104, 108, 148, 152, 156):
        for y in (39, 40):
            front.prop('pipe_horizontal', x, y=y, support='wall')
    pipe_ends(front, ((60, 72), (100, None)), 40, top_row=36)
    pipe_ends(front, ((148, 160),), 40, top_row=18)   # 第 100 段右端收進輸送道後面
    for x in (27, 162):
        front.prop('sluice_hall__pillar_stencil', x)
    # 守衛的一角（BG-147）：看門狗吃電，配電箱就立在狗屋旁邊，門板凹了一塊（牠撞的）；後門旁邊一張摺疊桌，守衛背對著門坐。
    # 進門就讀得到的值班表（NE-606）；哨子那條路過關後，後門裡面有人聊天。
    front.prop('dock_warehouse__duty_roster', 12, y=45, dx=4, support='wall')
    front.put(12, 48, '⒟')
    # 守衛櫃（NE-637）：進門第一件看到的東西，裡面掛著前臂護板；原本這裡的棧板拿掉。
    front.props = [p for p in front.props if (p['id'], p['x']) != ('dock_warehouse__wrapped_pallets', 8)]
    front.prop('weapon_racks__guard_cabinet', 7, y=48, react='guard_cabinet')
    front.put(8, 48, '⛉')
    front.map_extra = getattr(front, 'map_extra', {})
    front.map_extra['voices'] = [{'cell': [70, 48], 'speaker': 'wh_guard'}, {'cell': [71, 48], 'speaker': 'wh_guard_b'}]
    # 看門狗的場地（NE-606）：放低的吊車橫梁在底座與貨櫃之間，她跳得上去，狗從上面撲、從底下鑽，鍊子就繞住它。
    # 底座往右搬五格，兩邊才都有落地的空間；狗的出生格不動，存檔裡打倒過的記錄才對得上（牠自己走到底座，見 data/bosses/watchdog.json）。
    next(p for p in front.props if p['id'] == 'dock_warehouse__watchdog_dock')['x'] = 63
    front.prop('dock_warehouse__crane_beam', 55, y=36, support='ceiling')
    front.prop('dock_warehouse__dog_power_box', 65, y=48, dx=6)
    front.prop('dock_warehouse__guard_table', 67, y=48, dx=-12)
    front.prop('dock_warehouse__guard_chair', 68, y=48, dx=6)
    front.prop('door_parts__steel_frame', 70, y=48, support='wall')
    front.prop('door_parts__shutter', 70, y=48, dx=5, support='wall')
    front.prop('mezzanine__abandoned_cart', 112)
    front.prop('forklift', 143)
    front.prop('abandoned_factory__hook_chain', 126, y=36, support='ceiling')   # 卸貨坑上方的吊鉤
    front.prop('mezzanine__exhaust_fan', 120, y=41, dx=4, support='wall')   # 工作燈右邊高牆上的換氣扇（會轉），被燈照到；燈左邊那片亮牆留著（BG-124）
    back.prop('dock_warehouse__closed_container', 97, y=48)
    # 入口到堆高機那條長走道兩旁的貨架：貨櫃卸下來的貨先上架（BG-148）
    back.prop('dock_warehouse__pallet_rack', 22, y=48)
    back.prop('dock_warehouse__pallet_rack', 35, y=48)
    back.prop('dock_warehouse__pallet_rack', 41, y=48, dx=1.5, flip=True)   # 兩格共用中間的柱子
    back.prop('crates_stack', 31)
    back.prop('barrels', 36)
    back.prop('gantry_crane', 82)
    back.prop('abandoned_factory__power_panel', 44, support='wall', dy=-15)   # 掛在牆上、手搆得到的高度；站在地上像一扇門（BG-144）
    back.prop('sluice_hall__maintenance_locker', 18)
    # 上層走道與中段平台也是一個畫面寬：各要一件會動、一件碰得到的（避開敵人出生點）
    back.prop('dock_warehouse__wrapped_pallets', 106, y=12)               # 走道東段堆上來的貨
    back.prop('dock_warehouse__wrapped_pallets', 93, y=12, flip=True)
    # 走道東段成組（BG-124）：棧板旁停一台載著工具箱的推車，牆上貼著貨單；鎖場的西段（第 79～88 欄）留空。
    back.prop('mezzanine__abandoned_cart', 90, y=12, flip=True)   # 從錢幣右邊開始，把手藏在棧板後面
    back.prop('common__taped_duty_roster', 92, y=9, dx=4, support='wall')
    # 隔開爬梯與大廳的那一片（第 57 欄）是吊在天花板下、放到一半的防水鋼閘（BG-154）：原本是一條素色的牆憑空停在半空。
    back.region(57, 57, 15, 32, 'container_rust')
    back.prop('dock_warehouse__hoist_chain', 57, y=4, dx=2, support='ceiling')
    back.prop('dock_warehouse__hoist_chain', 56, y=14, dx=18, support='hang_prop', support_id='dock_warehouse__hoist_chain', support_x=57, support_dy=80)
    back.prop('mezzanine__hanging_cables', 112, y=4, support='ceiling')    # 走道兩段之間的缺口上方，不壓到門燈
    back.prop('mezzanine__hanging_cables', 49, y=22, support='ceiling')    # 垂到頭頂，走過會擦到
    front.prop('mezzanine__hanging_cables', 108, y=36, support='ceiling')  # 開關平台頭上，走過會擦到
    # 管線都接得到東西（BG-148）：上層走道天花板下的消防主管從隔牆一路接到右邊外牆；保險箱旁那個蒸氣閥的管子從地面一路上來。
    for x in range(58, 122, 4):
        back.prop('facility_pipes', x, y=4)
    for y in (48, 44, 40, 36, 32):
        back.prop('pipe_vertical', 32, y=y, dx=5, support='wall')
    front.features.update(vertical='保留水位閘門，通過後爬升至貨道頂部')
    # 補光（NE-462）：四處暗到看不見牆與地形輪廓的地方，各放一盞說得通的燈（燈具照倉庫的燈風格挑：吊燈、日光燈、工作燈、壁燈、警示燈），
    # 亮度和其他燈一樣，不調整區的亮度。前廳第 40 欄的吊燈是壞的（燈風格的壞燈機率），綠色貨櫃上留一盞工人的燈；
    # 水坑右岸一盞；往深處的攀爬段兩側牆上各一盞（站位與平台邊緣要看得見）。第 52～56 欄保留給吊掛貨箱，不放。
    # 位置避開燈風格的壞燈（壞不壞由位置決定）；燈具寫明，不讓相鄰的燈輪流換款換到昏暗的警示燈。
    added_lamps = {(48, 43): 'cage_worklight', (131, 45): 'bulkhead_wall', (139, 26): 'bulkhead_wall', (151, 39): 'bulkhead_wall', (163, 23): 'bulkhead_wall'}
    for (x, y) in added_lamps:
        assert front.grid.at(x, y) == '.', f'warehouse: lamp cell {x},{y} is {front.grid.at(x, y)!r}'
        front.lamp(x, y)
    front.map_extra = getattr(front, 'map_extra', {})
    front.map_extra['lamp_fixtures'] = {f'{x},{y}': fixture for (x, y), fixture in added_lamps.items()}
    # 每一段留一盞打不壞的（BG-147）：水泵上方的籠燈；守衛的後門上一盞壁燈，桌子、配電箱和門才看得見；中段架子旁一盞，水管與電纜才打得到；上鎖的電話亭旁一盞，原本是一塊全黑的長方形（BG-154）。
    front.fixed_lamps({(87, 37): 'cage_worklight'}, existing=True)
    front.fixed_lamps({(71, 42): 'bulkhead_wall', (79, 43): 'bulkhead_wall', (105, 41): 'bulkhead_wall'}, energy=0.8, wall_shadow=False)
    # 打手穿深色衣服：背後的牆各一盞壁燈，他站在亮的牆前面（BG-158）。
    front.fixed_lamps({(94, 42): 'bulkhead_wall', (115, 41): 'bulkhead_wall'}, energy=0.8, radius=0.7, wall_shadow=False)
    back.features.update(loop='上層維修門回港區街道；原交接出口仍保留', vertical='入口、資料盤平台、上層走道')
    # 補光（NE-462）：倉庫深處的燈都在第 37 列，資料盤所在的保險箱平台（第 29 列）與上層走道（第 13 列，鎖場）照不到：
    # 保險箱天花板下一盞日光燈、走道後牆三盞壁燈；燈具寫明、不壞不閃（見 Level._lamp_fixture_overrides）。
    # 保險箱平台往上層走道爬的那一段（第 46～66 欄、第 13～28 列）兩邊的燈都照不到，站位與平台邊緣看不見（BG-124）：隔牆兩側的牆上各補一盞。
    CLIMB_LAMP = {'fixture': 'bulkhead_wall', 'glow': 0.8, 'energy': 0.6, 'wall_shadow': False}   # 壓暗；貼著隔牆，不投放大的牆影
    vault_lamps = {(36, 22): 'tube_batten', (76, 7): 'gooseneck_sign', (97, 7): 'bulkhead_wall', (117, 7): 'bulkhead_wall', (56, 16): CLIMB_LAMP, (62, 15): dict(CLIMB_LAMP, fixture='gooseneck_sign'),
                   (107, 9): {'fixture': 'gooseneck_sign', 'glow': 0.8, 'energy': 1.0, 'radius': 0.6, 'wall_shadow': False}}   # 走道西段堆貨處的工作燈：光池縮小，貨的頂面照亮、往下漸暗
    for (x, y) in vault_lamps:
        assert back.grid.at(x, y) == '.', f'vault: lamp cell {x},{y} is {back.grid.at(x, y)!r}'
        back.lamp(x, y)
    back.map_extra = getattr(back, 'map_extra', {})
    back.map_extra['lamp_fixtures'] = {f'{x},{y}': fixture for (x, y), fixture in vault_lamps.items()}
    for name, x, y, channel in [('watchdog',73,48,'watchdog_gate'),('gate_a',90,48,'flood_a'),
                                ('gate_b',112,48,'flood_b'),('gate_c',133,48,'flood_c')]:
        front.route_gate(name, (x,x,y-9,y), mechanism=channel)
    front.route_platform('flood_raft', (118,128,49,49), mechanism='flood_c')
    # 隔牆後的電話亭（B2，閘門廳入口）在看門狗倒下前沒通電（NE-461）：第一次死亡登記最近的亭子時不會挑到頭目後面那座。
    gate_x = 73
    front.map_extra = getattr(front, 'map_extra', {})
    front.map_extra['locked_checkpoints'] = [{'cell': [x, y], 'flag': 'watchdog_defeated'}
                                             for y in range(front.h) for x in range(gate_x + 1, front.w) if front.grid.at(x, y) == 'C']
    assert front.map_extra['locked_checkpoints'], 'warehouse: the gate-hall booth behind the watchdog partition is missing'
    _vault_cache_puzzle(back)
    return front, back


def _vault_cache_puzzle(back):
    """第一個謎題房（玩法線 NE-473）：倉庫深處地面大廳的東端，不在主線上（主線走階梯上資料盤與上層走道）。
    儲物間的開關在離地 7 格的平台上（徒手最多跳 5.5 格），要先射斷吊鏈讓貨箱落地、踩著貨箱（2 格）跳上去；
    拉下開關，平台底下儲物間的閘門打開，裡面是一支醫療針。平台頭上蓋一層樓板，從上層走道或資料盤後的
    窄台跳下來只會落在樓板上，碰不到開關。拿到資料盤後的空中再躍搆得到平台，算另一種解法。"""
    RES.update({'⚘': 'res://data/story_items/ch1_dock_hook.tres', '⊶': 'res://data/props/puzzle_vault_lever.tres', '⊷': 'res://data/props/puzzle_vault_gate.tres'})
    for (x, y) in ((x, y) for y in (36, 37, 38, 39, 40, 41, 42) for x in range(104, 123)):
        assert back.grid.at(x, y) in ('.', '*'), f'vault puzzle: cell {x},{y} is {back.grid.at(x, y)!r}'
    back.block(104, 122, 36, 36)        # 樓板：擋住從上面跳下來的路
    back.block(113, 122, 42, 42)        # 開關平台（同時是儲物間的天花板）
    back.put(116, 41, '⊶')              # 儲物間開關
    back.put(113, 48, '⊷')              # 儲物間閘門（6 格高，封住平台底下）
    back.put(119, 48, 'i')              # 儲物間裡的醫療針（不放信用點：第一章收支比例已經算好；護盾電池全章只放一個，NE-473）
    back.put(121, 48, '⚘')              # 夜班工人被倉庫扣下來的手鉤（NE-613）
    back.put(110, 48, '‼')              # 吊在樓板下的貨箱：落地後當墊腳
    back.puzzle_rooms = ['res://data/puzzles/ch1_vault_cache.tres']
    # 樓板正下方原本就有一盞燈（第 106 欄）：寫明燈具、不壞不閃，吊著的貨箱和平台才看得清楚。
    back.fixed_lamps({(106, 37): 'tube_batten', (52, 37): 'bulkhead_wall', (80, 37): 'gooseneck_sign'}, existing=True)   # 大廳中段留一盞打不壞的（BG-148）
    # 貨架上方與貨櫃旁各一盞小的（BG-154）：大廳的燈隔 26 格，走到貨架前面仍然看不出架上放什麼。
    back.fixed_lamps({(43, 42): 'bulkhead_wall', (93, 42): 'bulkhead_wall'}, glow=0.8, energy=0.7, radius=0.7, wall_shadow=False)
    back.lamp(66, 37)   # 堆高機上方那盞快壞了，滋滋響；兩旁的燈是好的（BG-148）


def _v2_route_checks(area):
    """Named geometric snapshots; actual Player/portal usage is tested separately."""
    start = next(( (x,y) for y in range(area.h) for x in range(area.w) if area.grid.at(x,y) == 'P'), None)
    scenarios = {
        'street': [('before_disk', RouteState('before_disk'), [('warehouse',(204,51))], []),
                   ('after_disk_grid_bound', RouteState('after_disk_grid_bound', flags={'ledger_disk_obtained':True}, jump_tiles=10),
                    [('vault_loop',(121,15)),('roof_loop',(46,15)),('reward',(100,23))], [])],
        'rooftop': [('brief', RouteState('brief'), [('egret',(54,49)),('maintenance',(66,31))], [])],
        'warehouse': [
            ('watchdog', RouteState('watchdog', mechanisms={'watchdog_gate':False,'flood_a':False,'flood_b':False,'flood_c':False}), [('watchdog',(58,48))], [('exit',(162,16))]),
            ('dry', RouteState('dry', mechanisms={'watchdog_gate':True,'flood_a':True,'flood_b':True,'flood_c':False}), [('plate',(123,54))], [('exit',(162,16))]),
            ('flooded', RouteState('flooded', mechanisms={'watchdog_gate':True,'flood_a':True,'flood_b':True,'flood_c':True}), [('exit',(162,16))], [])],
        'vault': [('before_disk', RouteState('before_disk'), [('disk',(40,28)),('handoff',(120,12)),
                                                           ('street_loop',(116,12)),('secret',(118,28))],
                   [('puzzle_lever',(116,41))])],   # 儲物間開關（NE-473）：不踩貨箱上不去
    }
    problems = []
    for name, state, goals, forbidden in scenarios[area.id]:
        problems += reachable(area, start, goals, state=state)
        for target in forbidden:
            if not reachable(area, start, [target], state=state):
                problems.append(f'{area.id}/{name}: forbidden target {target[0]} is reachable')
    return problems


# 第一章的主光、近前景、中景與地面剖面（BG-75、BG-76）：在本檔 main() 寫地圖時依區域 id 併進頂層資料（不放進 _map_extra，第二章共用它）。
DEPTH_EXTRA = {"booth_alley": {"key_light": {"source": "lamp", "x": 26, "y": 11, "color": [0.84, 0.9, 1.0], "energy": 0.6, "light_radius": 300, "halo_radius": 48, "halo_alpha": 0.35, "front_wash": 0.03, "shafts": {"count": 1, "angle": 0, "length": 120, "width": 20, "spread": 0}, "occlusion": [0.05, 0.3], "period": 40}, "near_foreground": [{"anchor": "top", "pieces": ["cables"], "above": 175, "spacing": [360, 520], "from": 0, "to": 56}], "ground_section": {"style": "masonry", "start": 14, "min_level": 0.26, "fade_depth": 260, "under_deck": 1.0, "fade": 0.6, "piles": [56, 104], "pipes": 0.6}}, "street": {"key_light": {"source": "lamp", "x": 104, "y": 26, "color": [0.78, 0.9, 1.0], "energy": 0.45, "light_radius": 320, "halo_radius": 56, "halo_alpha": 0.3, "front_wash": 0.03, "shafts": {"count": 0}, "occlusion": [0.05, 0.3], "period": 36}}, "pawnshop": {"ground_section": [{"style": "masonry", "start": 14, "min_level": 0.26, "fade_depth": 260, "under_deck": 1.0, "fade": 0.6, "piles": [56, 104], "pipes": 0.4, "from": 0, "to": 34}, {"style": "interior", "start": 14, "min_level": 0.22, "fade_depth": 260, "fade": 0.5, "from": 34, "to": 112, "lip_shadow": 0.85}]}, "rooftop": {"key_light": {"source": "moon", "x": 20, "y": 30, "color": [0.62, 0.74, 1.0], "energy": 0.35, "light_radius": 520, "halo_radius": 200, "halo_alpha": 0.18, "front_wash": 0.02, "shafts": {"count": 2, "angle": 22, "length": 300, "width": 14, "spread": 140}, "occlusion": [0.35, 0.8], "period": 50}, "near_foreground": [{"anchor": "bottom", "base": ["railing"], "deck_base": ["curb_bollards", "deck_beam"], "rise": 13, "from": 60, "to": 72}, {"anchor": "top", "pieces": ["cables"], "above": 175, "spacing": [360, 520], "from": 0, "to": 72}], "ground_section": {"style": "steel", "start": 14, "min_level": 0.16, "fade_depth": 260, "under_deck": 1.0, "fade": 0.6, "piles": [56, 104], "pipes": 0.5}}, "warehouse": {"key_light": {"source": "lamp", "x": 118, "y": 37, "color": [0.8, 0.9, 1.0], "energy": 0.5, "light_radius": 360, "halo_radius": 60, "halo_alpha": 0.35, "front_wash": 0.03, "shafts": {"count": 1, "angle": 6, "length": 150, "width": 22, "spread": 0}, "occlusion": [0.1, 0.4], "period": 45}, "midground": {"pieces": ["crates_stack", "barrels"], "spacing": [80, 200], "from": 2, "to": 164}, "ground_section": {"style": "mains", "start": 14, "min_level": 0.18, "fade_depth": 260, "fade": 0.6, "piles": [56, 104], "pipes": 0.6}}}


def _check_ground_props(area, props):
    """「站在地上」的擺設在遊戲裡站到那一欄最上面的可站面；頭上有平台時會被抬到平台上。"""
    problems = []
    for prop in props:
        if not prop.get('ground', False):
            continue
        x = int(prop['x'])
        top = next((y for y in range(area.h) if area.grid.at(x, y) in '#='), None)
        if top is not None and area.grid.at(x, top) == '=' and any(area.grid.at(x, y) == '#' for y in range(top + 1, area.h)):
            problems.append(f'{area.id}/{prop["id"]}（x={x}）：頭上第 {top} 列有平台，「站在地上」會被放到平台上；改寫 y=地面上一列')
    if problems:
        raise SystemExit('\n'.join(problems))


# 走道下面是什麼，看地區（BG-140；自己寫 ground_section 的區域在那裡寫 style）：低窪的港邊與工廠是粗水管，天穹的設施與醫療區是線槽，其他照預設（老街是石塊、室內是樓板、高處是鋼構）。
GROUND_STYLES = {
    'mains': ('ch3_pump', 'ch4_factory_approach', 'ch4_factory_cleaning', 'ch4_factory_loading', 'ch4_factory_work',
              'ch5_harbor_street', 'ch5_gray_path', 'ch6_rain_chase_alley'),
    'conduit': ('ch3_gate_hall', 'ch3_office_hall', 'ch3_showroom', 'ch3_mezzanine', 'ch4_factory_relay', 'ch4_ward_lamp_bay', 'ch4_ward_reception',
                'ch6_recording_booth', 'ch6_ward_reception'),
}


# 室內牆上留下的東西（BG-140）：這間房用過什麼、壞過什麼。x 是左邊那一欄，y 是底邊那一列；同一間房不放兩個一樣的。
# 切斷的電管（conduit_cut）是從天花板下來的，y 寫天花板底下第一列（BG-124）。
WALL_PARTS = {
    'ch2_ledger_office': (('mark_lockers', 21, 19), ('notice_frame', 8, 14), ('vent_loose', 50, 11)),   # 帳冊櫃搬走了
    'ch3_clinic': (('mark_screen', 69, 15), ('conduit_cut', 90, 10)),   # 夾層診所的監看螢幕與儀器被收走
    'ch3_gate_hall': (('seep', 48, 19),),
    'ch4_factory_cleaning': (('conduit_cut', 70, 4), ('vent_loose', 27, 12)),   # 清掃機停用後拆走
    'ch4_factory_loading': (('mark_lockers', 75, 19), ('notice_frame', 21, 15)),   # 裝卸工的置物櫃
    'ch4_factory_work': (('vent_loose', 76, 12),),
    'ch4_factory_office': (('mark_screen', 8, 15),),
    'ch4_factory_relay': (('conduit_cut', 73, 4),),   # 接線廊被剪斷的主線
    'ch4_factory_safety': (('mark_lockers', 8, 19),),   # 安全帽與防護具的櫃子
    'ch4_ward_lamp_bay': (('conduit_cut', 29, 6),),
    'ch4_ward_reception': (('mark_screen', 9, 13),),   # 叫號螢幕
    'ch6_ward_reception': (('mark_screen', 9, 13),),   # 同一個櫃檯
}


def _local_ground_section(section, level_id):
    style = next((name for name, levels in GROUND_STYLES.items() if level_id in levels), None)
    return section if style is None or not isinstance(section, dict) else section | {'style': style}


def _default_ground_section(area):
    """沒有自己寫地面剖面的區域（BG-140）：走道下面往下變暗，不是整片和走道一樣亮的重複地磚。"""
    if area.id == 'pawnshop':
        return DEPTH_EXTRA['pawnshop']['ground_section']   # 每一章都是同一間店
    if 'roof' in area.id:
        return DEPTH_EXTRA['rooftop']['ground_section'] | {'lip_shadow': 0.7}
    if area.options.get('indoor'):
        return {'style': 'interior', 'start': 14, 'min_level': 0.15, 'fade_depth': 260, 'fade': 0.5, 'lip_shadow': 0.7}
    return {'style': 'masonry', 'start': 14, 'min_level': 0.18, 'fade_depth': 260, 'fade': 0.6, 'under_deck': 1.0, 'lip_shadow': 0.7}


def _map_extra(area):
    props = prepare_props(area.props, placement_id(area.id))
    props += [{'id': f'common__{part}', 'x': x, 'support': 'ceiling', 'ceiling_row': y, 'y': y} if part == 'conduit_cut' else {'id': f'common__{part}', 'x': x, 'y': y, 'support': 'wall'}
              for part, x, y in WALL_PARTS.get(f'{PREFIX}_{area.id}', ())]
    if not hasattr(area, 'legacy_layout'):
        _check_ground_props(area, props)
    if hasattr(area, 'legacy_layout'):
        # In a tall room, the first platform from above is not necessarily this
        # ground prop's floor. Select an authored solid floor and store its row.
        contacts_path = os.path.join(ROOT, 'data/environment/scenery_contacts.json')
        with open(contacts_path, encoding='utf-8') as source:
            contacts = json.load(source)
        for prop in props:
            source_key = f'{prop["id"]}:{prop["x"]}'
            prop.update(area.prop_overrides.get(source_key, {}))
            if prop.get('support') == 'ceiling':
                # 轉換後才加的擺設（BG-124）本來就是新座標，沒有舊版可對。
                original = next((p for p in area.legacy_props if p['id'] == prop['id'] and p['x'] == prop['x']), None)
                if original is not None and 'ceiling_row' in original:
                    prop['ceiling_row'] = original['ceiling_row'] + area.legacy_layout['cell_offset'][1]
                elif original is None and 'y' in prop:
                    prop['ceiling_row'] = prop['y']   # 寫明的是天花板或平台底下第一個空列
            if not prop.get('ground', False):
                continue
            ident = prop['id']
            folder = ident.split('__', 1)[0]
            path = os.path.join(ROOT, 'data/environment/scene_props', folder, ident + '.tres') if '__' in ident \
                else os.path.join(ROOT, 'data/environment/props', ident + '.tres')   # 共用擺設沒有資料夾前綴
            with open(path, encoding='utf-8') as source:
                text = source.read()
            match = re.search(r'^size\s*=\s*Vector2\(([^,]+),\s*([^\)]+)\)', text, re.MULTILINE)
            if not match:
                raise ValueError(f'{path}: missing PropData size')
            width, height = map(float, match.groups())
            center = min(area.w - 1, max(0, int(prop['x']) + int(width / TILE * 0.5)))
            floor = area.prop_floors.get(source_key, area.grid.surface(center))
            if floor is None:
                raise ValueError(f'{area.id}/{ident}: no solid floor at x={center}')
            prop['ground'] = False
            prop['y'] = floor - 1
            prop['dy'] = prop.get('dy', 0) + height * float(contacts.get(ident, {}).get('bottom_margin', 0))
    extra = {'props': props}
    if area.regions:
        extra['regions'] = area.regions
    if area.slopes:
        extra['slopes'] = area.slopes
    if area.stands:
        extra['stands'] = area.stands
    if hasattr(area, 'legacy_layout'):
        extra.update(layout_revision=2, legacy_layout=area.legacy_layout)
        if area.capability_targets:
            extra['capability_targets'] = area.capability_targets
    extra['ground_section'] = _default_ground_section(area)
    # 其他頂層資料（例如主光 key_light，BG-67）原樣寫進地圖。
    extra.update(getattr(area, 'map_extra', {}))
    extra['ground_section'] = _local_ground_section(extra['ground_section'], f'{PREFIX}_{area.id}')
    return extra


def main():
    write_data_files()
    write_training_files()
    os.makedirs(LEVEL_DIR, exist_ok=True)
    os.makedirs(THEME_DIR, exist_ok=True)
    areas = [build_opening_roof(), build_prologue(), build_pawnshop(), build_rooftop(), build_street(), build_booth_alley(), *build_warehouse_pair(), build_handoff(), build_lounge(), build_stall()]
    problems = []
    for a in areas:
        problems += a.check()
        start = next(((x, y) for y in range(a.h) for x in range(a.w) if a.grid.at(x, y) == 'P'), None)
        goals = [(a.grid.at(x, y), (x, y)) for y in range(a.h) for x in range(a.w)
                 if a.grid.at(x, y) in set(RES) | set(PORTALS) | {'C'} and a.grid.at(x, y) not in ('d', 'a', 'r', 's', 'v', 'W', 'X', 'Ẋ')]
        problems += _v2_route_checks(a) if hasattr(a, 'legacy_layout') else reachable(a, start, goals)
    if problems:
        print('\n'.join(problems))
        sys.exit(1)
    write_npc_files()
    write_encounter_files(areas)
    write_design(areas)
    report(areas)
    if '--render' in sys.argv:
        render_overview(areas, os.path.join(ROOT, 'pm', 'ST', 'images'))
    for a in areas:
        extra = _map_extra(a)
        extra.update(DEPTH_EXTRA.get(a.id, {}))  # 只給第一章自己的區域（第二章也有 pawnshop、rooftop）
        a.grid.write(a.id, (LEVEL_DIR, f'{PREFIX}_{a.id}_map.json'), extra)
    by_id = {a.id: a for a in areas}
    write_level(by_id['prologue'], scenery_reacts='true', display_name='巢蛋當舖（試貨）')
    write_level(by_id['opening_roof'], scenery_reacts='true', skip_portal='&"opening_yard"',
                skip_flags='PackedStringArray("ch1_prologue_skipped", "ch1_prologue_exit", "ch1_opening_done", "ability_dash")', skip_label='"略過序章"',
                skip_note='"直接回店裡吃晚飯，操作說明在暫停選單。"',
                skip_label_i18n='Dictionary[String, String]({"ja": "序章をスキップ", "en": "Skip prologue"})',
                skip_note_i18n='Dictionary[String, String]({"ja": "このまま店に戻って夕飯を食べる。操作説明はポーズ画面にある。", "en": "Go straight back to the shop for dinner. The controls are in the pause menu."})')
    write_level(by_id['pawnshop'], scenery_reacts='true', show_card=True, display_name='當舖')
    write_level(by_id['rooftop'], scenery_reacts='true')
    write_level(by_id['street'], scenery_reacts='true')
    write_level(by_id['booth_alley'], scenery_reacts='true')
    write_level(by_id['warehouse'], restrained_view_columns='Vector2i(3, 19)', scenery_reacts='true')
    write_level(by_id['vault'], scenery_reacts='true')
    write_level(by_id['handoff'], scenery_reacts='true')
    write_level(by_id['lounge'], scenery_reacts='true')
    write_level(by_id['stall'], scenery_reacts='true')
    # 天亮的當舖：同一張地圖，換光影與進場後結束本章。
    dawn = build_pawnshop()
    dawn.id = 'pawnshop'
    dawn.zones = [(0, 12, 'mezzanine_gray')]
    write_level(dawn, level_id='pawnshop_dawn', map_name='pawnshop', theme=False, theme_path='res://data/environment/themes/ch1_pawnshop.tres',
                display_name='當舖（天亮）', complete_after_intro='true',
                # 第一章章末卡之後接第二章的早上（ST-19）；只收錄到第一章的版本由發行設定在這裡結算（NE-232）。
                next_level='"res://data/levels/ch2_pawnshop.tres"')


if __name__ == '__main__':
    main()
