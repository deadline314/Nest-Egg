#!/usr/bin/env python3
"""第二章「鷺」的區域地圖產生器（ST-19）：輸出 data/levels/ch2_*.tres、ch2_*_map.json、環境主題與人物資料。

沿用第一章產生器的工具（區域格子、出入口、人物與主題的輸出、可通行檢查），只換章節前綴與本章的內容。
落地計畫見 design/13-story-v2/CH02_IMPLEMENTATION.md，劇本見 design/13-story-v2/SCRIPT_CH02.md。
敵人由戰鬥 Session 配置（NE-265、NE-266）：戰鬥區與成員都在 COMBAT_ZONES 一張表，整批調整只改這裡。
用法：python3 tools/level/build_ch2.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
sys.dont_write_bytecode = True
import build_ch1 as kit  # noqa: E402

# 第二章的主光、近前景、中景與地面剖面（BG-77）：寫地圖時依區域 id 併進頂層資料。
# 港區街道沒有中景（BG-124 混合版）：後緣是防潮矮牆、對面的樓在水道另一邊，街上沒有靠得住的牆；凜用得到的三面牆前已經手擺成組。
DEPTH_EXTRA = {"harbor_street": {"near_foreground": [{"anchor": "bottom", "base": ["railing"], "rise": 13, "from": 0, "to": 39}, {"anchor": "bottom", "base": ["railing"], "rise": 13, "from": 47, "to": 64}], "ground_section": {"style": "mains", "start": 14, "min_level": 0.18, "fade_depth": 260, "fade": 0.6, "under_deck": 1.0, "lip_shadow": 0.7}}, "market": {"near_foreground": [{"anchor": "bottom", "base": ["railing"], "rise": 13, "from": 0, "to": 140}], "ground_section": {"style": "masonry", "start": 14, "min_level": 0.18, "fade_depth": 260, "fade": 0.6, "under_deck": 1.0, "lip_shadow": 0.7}}, "market_gate": {"near_foreground": [{"anchor": "bottom", "base": ["railing"], "rise": 13, "from": 0, "to": 120}], "ground_section": {"style": "masonry", "start": 14, "min_level": 0.18, "fade_depth": 260, "fade": 0.6, "under_deck": 1.0, "lip_shadow": 0.7}}, "loading": {"key_light": {"x": 90, "y": 20, "color": [1.0, 0.66, 0.3], "energy": 0.45, "light_radius": 500, "halo_radius": 170, "halo_alpha": 0.3, "front_wash": 0.04, "shafts": {"count": 3, "angle": 20, "length": 260, "width": 18, "spread": 120}, "occlusion": [0.15, 0.6], "period": 46}, "ground_section": {"style": "mains", "start": 14, "min_level": 0.18, "fade_depth": 260, "fade": 0.6, "under_deck": 0.0, "lip_shadow": 0.7}}, "ledger_office": {"key_light": {"source": "lamp", "x": 34, "y": 7, "color": [1.0, 0.66, 0.3], "energy": 1.3, "light_radius": 360, "halo_radius": 60, "halo_alpha": 0.3, "front_wash": 0.04, "shafts": {"count": 0}, "occlusion": [0.1, 0.4], "period": 60}, "ground_section": {"style": "interior", "start": 14, "min_level": 0.2, "fade_depth": 260, "fade": 0.5, "lip_shadow": 0.0}}}

kit.PREFIX = 'ch2'
kit.CHAPTER = 'ch2_heron'
AREA = kit.AREA
H = kit.H
Area = kit.Area
ROOF_PRACTICE = '⑨'

# ---------------------------------------------------------------------------
# 人物與可調查物件：字元 -> 資料檔（台詞由劇本的分派場景依進度挑選，見 tools/story/ch2_source.py）
# ---------------------------------------------------------------------------
NPC_CHARS = {
    'ⓞ': 'ch2_old_k', 'Ⓡ': 'ch2_radio', 'ⓔ': 'ch2_egret', 'Ⓖ': 'ch2_patroller', 'Ⓥ': 'ch2_vig', 'ⓐ': 'ch2_ali_market',
    'Ⓦ': 'ch2_rent_window', 'Ⓑ': 'ch2_banyan', 'Ⓝ': 'ch2_notice_screen', 'ⓗ': 'ch2_hawker', 'Ⓐ': 'ch2_ali_home',
    'ⓛ': 'ch2_collection_book', 'ⓧ': 'ch2_guard', 'ⓙ': 'ch2_sc1_lever', 'ⓓ': 'ch2_drying_desk', 'ⓘ': 'ch2_isolation_diagram',
    'ⓨ': 'ch2_ledger_door', 'ⓜ': 'ch2_ledger_cabinet', 'ⓟ': 'ch2_xiaowei', 'ⓣ': 'ch2_terminal', 'ⓢ': 'ch2_ali_lounge',
    'ⓠ': 'ch2_guest_entry', '㊍': 'ch2_home_meal',
    'Ⓔ': 'ch2_egret_booth',
    '⚐': 'ch2_ledger_guard', '⚑': 'ch2_ledger_guard_b', '⚒': 'ch2_notched_desk',
}
# 人物可交談；調查目標可選擇有固定骨架的外觀。既有配角的外觀缺口列在 NE-267。
P, O = 0, 1
# 錢付了、收據拿了，後面的話卻沒聽完 (舊版按 Esc 會整串略過)：從阿梨的邀請接下去，不再問一次要不要付。
PAID_NOT_CLOSED = ('ch2_t_s06_invite', 0, 0, {'requires_flag': 'ch2_evidence_receipt', 'unless_flag': 'ch2_market_contact_done'})
NPCS = {
    'ch2_old_k': dict(name='老K', speaker='old_k', rig='old_k', rig_before_flag='ch2_brief_done', rig_before='old_k/wet', loop='wipe_hands', facing=1, prompt='{interact} 和老K說話',
                      talks=[('ch2_dispatch_old_k', 0)]),
    'ch2_home_meal': dict(name='留給妳的飯', speaker='label', kind=O, prompt='{interact} 坐下來吃飯', talks=[('ch2_dispatch_home_meal', 0)],
                          spawn_requires_flag='ch2_morning_settled', spawn_unless_flag='ch2_home_meal_eaten'),
    'ch2_radio': dict(name='工作檯的收音機', speaker='label', kind=O, prompt='{interact} 看看工作檯的收音機', talks=[('ch2_dispatch_radio', 0)]),
    'ch2_egret': dict(name='鷺', speaker='egret', rig='egret', loop='yawn', facing=-1, prompt='{interact} 和鷺說話',
                      talks=[('ch2_dispatch_egret', 0),
                             ('ch2_t_slip_sell', 0, 0, {'requires_flag': 'ch2_slip_for_egret', 'requires_held_item': 'ch2_paid_slip', 'after_scene': 'ch2_t_s03_rain'})]),   # 那張單子拿給她（NE-614）
    'ch2_patroller': dict(name='巡帳員', speaker='patroller', rig='ch2_patroller', loop='glance', facing=-1, prompt='{interact} 拿查核證給巡帳員看',
                          talks=[('ch2_dispatch_patroller', 0)]),
    'ch2_vig': dict(name='利息', speaker='vig', rig='vig', loop='tablet', facing=-1, prompt='{interact} 和利息說話',
                    talks=[('ch2_dispatch_vig', 0), PAID_NOT_CLOSED,
                           # 帶著那張單子去問他（NE-614）；接在後面，不動他原本的分流
                           ('ch2_t_slip_vig', 0, 0, {'requires_flag': 'ch2_market_contact_done', 'unless_flag': 'ch2_slip_vig_seen', 'after_scene': 'ch2_t_slip_keep'})]),
    'ch2_ali_market': dict(name='阿梨', speaker='ali', rig='ali', loop='read_note', facing=1, prompt='{interact} 和阿梨說話',
                           talks=[('ch2_dispatch_ali_market', 0), PAID_NOT_CLOSED], spawn_unless_flag='ch2_audit_submitted'),
    'ch2_rent_window': dict(name='租攤窗口', speaker='window_clerk', kind=O, rig='ch2_window_clerk', pose='sit', loop='look_down', facing=-1,
                            offset_x=7, window=(-18.7, -47.1, 30.6, 17.1), window_rise=3.4, prompt='{interact} 到租攤窗口查合約', talks=[('ch2_dispatch_rent_window', 0)]),
    'ch2_banyan': dict(name='榕伯', speaker='banyan', rig='banyan', loop='stir', facing=1, pause_work_near_player=True, prompt='{interact} 和榕伯說話',
                       talks=[('ch2_dispatch_banyan', 0)]),
    'ch2_notice_screen': dict(name='公告屏', speaker='label', kind=O, prompt='{interact} 看公告屏', talks=[('ch2_dispatch_notice', 0)]),
    'ch2_hawker': dict(name='小販', speaker='hawker', rig='ch2_hawker', loop='sort_gear', facing=-1, prompt='{interact} 和小販說話',
                       talks=[('ch2_dispatch_hawker', 0)]),
    'ch2_ali_home': dict(name='阿梨', speaker='ali', rig='ali', loop='stir', facing=-1, prompt='{interact} 敲門找阿梨',
                         talks=[('ch2_dispatch_ali_home', 0), ('ch2_t_s07_resume_wash', 0, 0, {
                             'requires_flag': 'ch2_ali_home_visit', 'unless_flag': 'sq1_soup_practice_done',
                         })]),
    'ch2_collection_book': dict(name='代收簿', speaker='label', kind=O, prompt='{interact} 翻裝卸間的代收簿', talks=[('ch2_dispatch_collection_book', 0)]),
    'ch2_guard': dict(name='靠著牆的守衛', speaker='label', kind=O, rig='ch2_patroller', pose='rest', figure='ch2_guard_asleep',
                      prompt='{interact} 看靠著牆的守衛', talks=[('ch2_dispatch_guard', 0)]),
    'ch2_sc1_lever': dict(name='橋梯拉桿', speaker='label', kind=O, prompt='{interact} 放下通往代收處的橋梯', talks=[('ch2_dispatch_sc1', 0)]),
    'ch2_drying_desk': dict(name='乾燥作業桌', speaker='label', kind=O, prompt='{interact} 看晾著的單子', talks=[('ch2_dispatch_reconcile', 0)]),
    'ch2_isolation_diagram': dict(name='隔離箱示意圖', speaker='label', kind=O, prompt='{interact} 看隔離箱示意圖', talks=[('ch2_dispatch_diagram', 0)]),
    'ch2_ledger_door': dict(name='帳房的門', speaker='label', kind=O, prompt='{interact} 進帳房找阿勇', talks=[('ch2_dispatch_ledger_door', 0)]),
    'ch2_ledger_cabinet': dict(name='帳櫃', speaker='label', kind=O, prompt='{interact} 打開帳櫃', talks=[('ch2_dispatch_cabinet', 0),
                               ('ch2_t_slip_yong_after', 0, 0, {'requires_flag': 'ch2_slip_returned', 'after_scene': 'ch2_t_s13_fall', 'once': True})]),
    'ch2_xiaowei': dict(name='小薇', speaker='xiaowei', rig='xiaowei', pose='sit', loop='glance', facing=1, prompt='{interact} 和小薇說話',
                        talks=[('ch2_dispatch_xiaowei', 0)], spawn_unless_flag='ch2_yong_subdued'),
    'ch2_terminal': dict(name='公用委託終端', speaker='terminal', kind=O, prompt='{interact} 在委託終端上傳證據', talks=[('ch2_dispatch_terminal', 0)]),
    'ch2_ali_lounge': dict(name='阿梨', speaker='ali', rig='ali', loop='wipe_hands', facing=-1, prompt='{interact} 和阿梨說話',
                           talks=[('ch2_dispatch_ali_lounge', 0)], spawn_requires_flag='ch2_audit_submitted'),
    'ch2_guest_entry': dict(name='客人簿', speaker='label', kind=O, prompt='{interact} 看阿梨今晚的工作',
                            talks=[('ch2_dispatch_guest_entry', 0, 0, {'resume_scene': 'ch2_t_s21_close'})],
                            spawn_requires_flag='ch2_audit_submitted'),
    'ch2_egret_booth': dict(name='鷺', speaker='egret', rig='egret', loop='yawn', facing=-1, prompt='{interact} 和鷺說話',
                            talks=[('ch2_dispatch_egret_booth', 0)], spawn_requires_flag='ch2_egret_transport_done', spawn_unless_flag='ch2_audit_submitted'),
    # 帳房門口聊天的兩個人與他們放便當的那張桌子（NE-607）：只說阿勇平常的事，沒聽到也打得過。
    'ch2_ledger_guard': dict(name='帳房門口的人', speaker='ledger_guard', rig='ch2_patroller', loop='glance', facing=1, prompt='', talks=[],
                             bystander=True, spawn_unless_flag='ch2_yong_subdued'),
    'ch2_ledger_guard_b': dict(name='帳房門口的年輕人', speaker='ledger_guard_b', rig='resident', loop='yawn', facing=-1, prompt='', talks=[],
                               bystander=True, start_phase=1.7, spawn_unless_flag='ch2_yong_subdued'),
    'ch2_notched_desk': dict(name='砸壞的桌子', speaker='label', kind=O, prompt='{interact} 看桌上那道溝', talks=[('ch2_dispatch_notched_desk', 0)]),
}

# ---------------------------------------------------------------------------
# 出入口：字元 -> 設定（欄位同第一章）。目標區域留空＝鎖死的門。
# ---------------------------------------------------------------------------
PORTALS = {
    # 當舖（早上）
    'F': dict(id='pawn_front', to=AREA('harbor_street'), target='street_home', mode=0, prompt='{interact} 出門', style='door', w=32, h=68,
              requires='ch2_brief_done', locked='鷺在屋頂茶座等你。'),
    'S': dict(id='pawn_stairs', to=AREA('rooftop'), target='roof_stairs', mode=0, prompt='{interact} 上屋頂', style='ladder', w=20, h=152,
              requires='ch2_morning_settled', locked='昨晚的報酬還沒跟老K對完。'),
    'K': dict(id='pawn_basement', to='', target='', mode=0, prompt='{interact} 地下室', locked='地下室的門鎖著，老K說裡面在漏水。', style='hidden', w=32, h=48),
    # 屋頂
    'T': dict(id='roof_stairs', to=AREA('pawnshop'), target='pawn_stairs', mode=0, prompt='{interact} 下樓', style='hidden', w=24, h=44),
    # 港區街道（安全街段）
    'h': dict(id='street_home', to=AREA('pawnshop'), target='pawn_front', mode=0, prompt='{interact} 回當舖', style='door', w=38, h=68),   # 和第一章街道的當舖門一樣大（BG-124）
    'm': dict(id='street_market', to=AREA('market_gate'), target='gate_street', mode=0, prompt='{interact} 去市集', style='road', w=28, h=44),
    # 市集入口
    'Ⅰ': dict(id='gate_street', to=AREA('harbor_street'), target='street_market', mode=0, prompt='{interact} 回港區街道', style='road', w=28, h=44),
    'Ⅱ': dict(id='gate_market', to=AREA('market'), target='market_gate', mode=0, prompt='{interact} 進公眾攤道', style='road', w=28, h=44,
              requires='ch2_brief_done', locked='公眾攤道要查核證，鷺在當舖屋頂等你。'),
    'Ⅲ': dict(id='gate_lounge', to=AREA('lounge_front'), target='lounge_gate', mode=0, prompt='{interact} 去復原館', style='road', w=28, h=44),
    'Ⅳ': dict(id='gate_family', to=AREA('ledger_office'), target='office_family', mode=0, prompt='{interact} 走家屬出口回帳房', style='door', w=28, h=56,
              requires='ch2_egret_transport_done', locked='家屬出口從帳房那一側鎖著。'),
    # 公眾攤道與代收處
    'Ⅴ': dict(id='market_gate', to=AREA('market_gate'), target='gate_market', mode=0, prompt='{interact} 回市集入口', style='road', w=28, h=44),
    'Ⅵ': dict(id='market_stairs', to=AREA('ali_home'), target='home_stairs', mode=0, prompt='{interact} 走後樓外梯', style='door'),
    'Ⅶ': dict(id='market_cargo', to=AREA('loading'), target='loading_market', mode=0, prompt='{interact} 去雨棚背面的貨道', style='road', w=28, h=44,
              requires='ch2_market_contact_done', locked='先去代收處問這筆代收款。'),
    'Ⅷ': dict(id='market_sc1', to=AREA('loading'), target='loading_sc1', mode=0, prompt='{interact} 走橋梯捷徑到裝卸間', style='door',
              requires='ch2_sc1_open', locked='橋梯收在上面，要從裝卸間那一側放下來。'),
    # 榕伯的拉門（NE-614）：把單子還給他才走得過去，直接到裝卸間，不必經過貨道。開在租攤窗口右邊那面有牆的樓（NE-638）。
    '㊋': dict(id='market_banyan', to=AREA('loading'), target='loading_banyan', mode=0, prompt='{interact} 從榕伯的拉門去裝卸間', style='door', w=28, h=56,
              requires='ch2_slip_returned', locked='榕伯的拉門關著。'),
    '㊌': dict(id='loading_banyan', to=AREA('market'), target='market_banyan', mode=0, prompt='{interact} 回榕伯的攤子', style='door', w=28, h=56,
              requires='ch2_slip_returned', locked='拉門從另一邊關著。'),
    # 阿梨的小廚房
    'Ⅸ': dict(id='home_stairs', to=AREA('market'), target='market_stairs', mode=0, prompt='{interact} 下後樓外梯', style='door', w=24, h=56),
    # 雨棚背面與裝卸間
    'Ⅹ': dict(id='loading_market', to=AREA('market'), target='market_cargo', mode=0, prompt='{interact} 回公眾攤道', style='road', w=28, h=44),
    'Ⅺ': dict(id='loading_sc1', to=AREA('market'), target='market_sc1', mode=0, prompt='{interact} 走橋梯回代收處', style='hidden', w=32, h=56,
              requires='ch2_sc1_open', locked='橋梯還收著，旁邊的拉桿可以放下來。'),
    'Ⅻ': dict(id='loading_ledger', to=AREA('ledger_front'), target='front_loading', mode=0, prompt='{interact} 進北棟貨門', style='door', w=28, h=56,
              requires='ch2_market_reconciled', locked='先拿到今天的代收簿。'),
    # 帳房前室
    'ⅰ': dict(id='front_loading', to=AREA('loading'), target='loading_ledger', mode=0, prompt='{interact} 回裝卸間', style='door', w=28, h=56),
    'ⅱ': dict(id='front_office', to=AREA('ledger_office'), target='office_front', mode=0, prompt='{interact} 進二樓帳房', style='door', w=28, h=56,
              requires='ch2_yong_intro_seen', locked='先敲門找阿勇。'),
    # 二樓帳房
    'ⅲ': dict(id='office_front', to=AREA('ledger_front'), target='front_office', mode=0, prompt='{interact} 回前室', style='door', w=28, h=56),
    'ⅳ': dict(id='office_family', to=AREA('market_gate'), target='gate_family', mode=0, prompt='{interact} 走家屬出口到市集電話亭', style='door', w=28, h=56,
              requires='ch2_egret_transport_done', locked='先撐開家屬出口。',
              look='old_iron'),   # 和過場舞台 S13 同一扇舊鐵門（NE-638）
    # 阿梨小廚房的後窗（NE-299）：和公眾攤道雨棚上層的「market_roof」互通
    '⇥': dict(id='home_roof', to=AREA('market'), target='market_roof', mode=0, prompt='{interact} 從後窗爬到雨棚上', style='door', w=24, h=44),
    # 復原館外
    'ⅴ': dict(id='lounge_gate', to=AREA('market_gate'), target='gate_lounge', mode=0, prompt='{interact} 回市集入口', style='road', w=28, h=44),
    '↰': dict(id='lounge_service_market', to=AREA('market'), target='market_service_lounge', mode=0,
              prompt='{interact} 從員工通道回雨棚上層', locked="先去委託終端把證據傳出去。",
              requires='ch2_audit_submitted', style='door', w=32, h=68),
}

THEMES = {
    # 第二章室外用灰藍的霧天（BG-77）：和第一章的紫色雨夜在縮圖上分得開。
    # 區域 -> (地形材質, 立面清單, 室內牆面貼圖, 鏤空機率, 天空, 道具資料夾)
    'pawnshop': ('concrete', ['shopfront', 'brick_block'], 'brick', 0.0, 'sky_haze', ['pawnshop_front', 'pawnshop_kitchen', 'basement_door', 'harbor_street', 'radio_workbench', 'anchor_phone_booth']),
    'rooftop': ('rooftop', ['apartment', 'brick_block'], None, 0.22, 'sky_haze', ['rooftop']),
    'harbor_street': ('asphalt', ['shopfront', 'apartment', 'shutter_block'], None, 0.22, 'sky_misty_dawn', ['harbor_street', 'anchor_phone_booth', 'pawnshop_front', 'flood_street']),
    'market_gate': ('asphalt', ['market_stall'], None, 0.22, 'sky_haze', ['neon_market', 'anchor_phone_booth', 'harbor_street', 'rain_chase_alley', 'night_harbor']),
    'market': ('asphalt', ['market_stall'], None, 0.22, 'sky_haze', ['neon_market', 'harbor_street', 'accounting_lobby', 'rooftop']),
    'ali_home': ('concrete', ['apartment'], 'brick', 0.0, 'sky_storm_steel', ['ali_kitchen', 'rain_chase_alley']),
    'loading': ('concrete', ['warehouse', 'shutter_block'], None, 0.22, 'sky_storm_steel', ['dock_warehouse', 'neon_market', 'harbor_street', 'night_harbor']),
    'ledger_front': ('concrete', ['warehouse'], 'dark_brick', 0.0, 'sky_storm_steel', ['yong_hideout', 'accounting_lobby', 'anchor_phone_booth', 'gate_hall', 'harbor_street', 'nursing_ward']),   # 和帳房同一棟：暗紅磚（NE-462）
    'ledger_office': ('concrete', ['warehouse'], 'dark_brick', 0.0, 'sky_storm_steel', ['yong_hideout', 'ch2_medic_transport', 'revival_room']),   # 暗紅磚牆對齊 S13 舞台（NE-462）
    'lounge_front': ('asphalt', ['facility_wall', 'shutter_block'], None, 0.0, 'sky_storm_steel', ['clinic', 'revival_lounge', 'guest_book_room', 'factory_office']),
}

# 劇情接點：進場劇情與機關頻道。
STORY = {
    'pawnshop': dict(intro='ch2_s01_morning', home_meals={'ch2_home_meal_eaten': True}),
    'ali_home': dict(health_rewards={'ch2.sq1_soup': 2}),
    # 阿勇頭目戰（NE-265）制伏時啟動這個頻道，關卡寫入制伏旗標；帳櫃與小薇的劇情讀這個旗標。
    'ledger_office': dict(durable=True, done={'ch2_yong_down': 'ch2_yong_subdued', 'ch2_yong_isolation': 'yong_link_isolated'},
                          done_extra={'ch2_yong_isolation': ['yong_link_revoked']}),
}

# 本章的敵人（NE-266）：字元 -> (資料檔, 設計資料裡的名稱)。押運手與票據投手是本章才有的收帳人身份；阿勇是頭目（NE-265）。
ENEMIES = {
    '♞': ('res://data/enemies/ch2_escort.tres', '押運手'),
    '♜': ('res://data/enemies/ch2_bill_thrower.tres', '票據投手'),
    '♚': ('res://data/enemies/yong.tres', '阿勇'),
    '☏': ('res://data/enemies/collector_caller.tres', '收帳人·聯絡員'),   # NE-476；☎ 在第五章是電話亭
}

# 戰鬥區與成員（戰鬥 Session 配置，NE-266）：區域 -> [(名稱, x0, x1, 用途, [(欄, 字元)])]。
# 每場同屏最多三名普通敵人；地面的敵人看不到上層的繞道（高度差超過他們的視線），照劇本可以繞過。
# 阿勇一個人打（NE-607 起沒有小弟）：桌子與帳櫃是他的，見 data/bosses/yong.json。
COMBAT_ZONES = {
    # 聯絡員第一次出現（NE-452）：單獨一隻、前面有貨箱可以躲著打斷他回報；沒打斷就叫來原本站在這裡的兩名押運手。
    'market_gate': [('入口聯絡員', 30, 48, '聯絡員第一次出現：躲到貨箱後打斷回報，或先處理他；也可從上層公眾攤道繞過', [(44, '☏')]),
                    ('入口第二通電話', 56, 80, '押運手擋在前面，後面的聯絡員在報人；可從上層公眾攤道繞過', [(60, '♞'), (76, '☏')])],
    'loading': [('下層貨道一', 24, 44, '可從雨棚上層繞過', [(30, '♜'), (40, '♞')]),
                ('下層貨道二', 60, 80, '可從電線橋繞過', [(64, '♞'), (72, '♞'), (78, '♜')])],
    'ledger_office': [('阿勇', 8, 58, '頭目戰（NE-265）；小薇的隔間不是戰區', [(40, '♚')])],
}


# ---------------------------------------------------------------------------
# 區域
# ---------------------------------------------------------------------------

def build_pawnshop():
    """H1 當舖，隔天早上：老K在櫃台結算（S01），工作檯的收音機可以修（S02），樓梯上屋頂找鷺。"""
    a = Area('pawnshop', '當舖（早上）', 112, 20, indoor=True)
    kit.pawnshop_shell(a, lot=kit.PAWNSHOP_LOT_DAY, basement_door='basement_door__locked_iron_door_unlit')
    kit.dress_pawnshop_lot(a, 'anchor_phone_booth__gutter_downpipe', 'anchor_phone_booth__trash_bags',
                           'harbor_street__steam_manhole', 'anchor_phone_booth__leaning_bicycle')
    a.stand(40, 'P')
    a.stand(43, 'K')
    a.stand(50, 'ⓞ')
    a.stand(53, '⚖')   # 早上的櫃台（NE-562）：收銀機那張櫃台前，老K與收音機之間
    a.stand(56, 'V')
    a.stand(61, 'Ⓡ')
    # 凜修的那台收音機（BG-40）：拆開的收音機放在自己的小檯上，緊挨著工作檯，互動點就在它旁邊；
    # 修東西用的工具板由共用的當舖外殼掛在旁邊的改裝工作檯上方（NE-462），這裡只放坐著修的木凳。
    a.prop('radio_workbench__worn_stool', 57)
    a.prop('pawnshop_front__wet_footprints', 32, dy=0.9, react='morning_wet_floor')   # 老K從後院繞回來踩的，鐵門前面沒有另一排（ST-97）
    a.prop('radio_workbench__radio_open_bench', 59)
    a.stand(74, 'F')
    a.stand(91, '㊍')
    a.stand(108, 'S')
    a.features = {'landmark': '櫃台與工作檯（x=50～61）：早上的結算與收音機都在這裡'}
    return a


def build_rooftop():
    """H7 屋頂茶座：鷺坐在破傘下（S03、S04、S22）。"""
    a = Area('rooftop', '屋頂茶座', 72, 18)
    kit.rooftop_shell(a)
    a.fixed_lamps({(41, 12): 'tripod_flood', (66, 12): 'bulkhead_wall'}, existing=True)   # 茶座旁的工作燈，不會是壞燈（BG-124）
    a.stand(4, 'T')
    a.stand(5, 'P')
    a.stand(12, ROOF_PRACTICE)
    a.stand(40, 'ⓔ')
    a.features = {'landmark': '破傘下的茶座（x=38）：雨量屏在遠處亮著'}
    # 和第一章同一個屋頂（BG-124）：後緣一道到腰的女兒牆，對街的樓退到牆後、一樓沉在牆下。黃昏的雨裡對街的窗是這區的顏色，
    # 所以不放第一章那面沒有窗的防火牆，每棟多露一層窗；樓梯間後面的天空與水箱房照第一章。
    a.buildings = [(0, 'roof_across_brick', '000', ['135', '513', '351', '135'], '000'),
                   (12, 'street_parapet', '00', [], '00'),
                   (20, 'roof_across_apartment', '0', ['1', '2', '1', '3'], '0'),
                   (24, 'roof_across_brick', '00', ['35', '13', '51', '35'], '00'),
                   (32, 'roof_across_apartment', '0', ['4', '2', '1', '2'], '0'),
                   (36, 'roof_across_apartment', '00', ['44', '21', '12', '30'], '00'),
                   (44, 'roof_across_apartment', '00', ['44', '12', '21', '12'], '00'),
                   (52, 'street_brick', '01', [], '10'),   # 水箱房：門、站在冷氣機座上那段開一扇小窗與落水管，通風帽在窗那段的壓頂上
                   (60, 'roof_across_brick', '000', ['315', '153', '531'], '000')]
    # 樓梯間後面那段女兒牆不留一整片素面磚（BG-124）：冷氣機旁接一個電箱，地上一扇採光窗蓋。
    a.prop('rooftop__cut_cable_box', 17, dx=4)
    a.prop('rooftop__skylight_hatch', 19)
    return a


def _build_harbor_street_v1():
    """H5 安全街段：當舖前門到市集入口，中間是 B1 電話亭。"""
    a = Area('harbor_street', '港區街道（白天）', 64, 20)
    a.stand(3, 'h')
    a.stand(6, 'P')
    a.stand(30, 'C')
    a.stand(61, 'm')
    a.prop('harbor_street__umbrella_vending', 10, dx=9)   # 雨棚兩根柱子中間，人躲雨的地方（BG-149）
    a.prop('harbor_street__fish_cart', 18)
    # 直式霓虹招牌拿掉（NE-462）：立在人行道上像柱子，這段立面矮，掛不上六格高的招牌（第一章街道同理）。
    a.prop('anchor_phone_booth__news_rack', 37)
    a.prop('harbor_street__parked_scooter', 46)
    a.prop('harbor_street__steam_manhole', 52)
    a.prop('harbor_street__restore_queue_sign', 57)
    # 戶外街燈約 4 公尺高（地面上 8 格，同第一章街道，BG-36）。
    # 第 14 欄那支拿掉（BG-149）：燈頭插在雨棚裡；魚攤靠食堂牆上那盞。
    a.lamp(34, 12)
    a.lamp(54, 12)
    a.zone(0, 'alley_calm')
    a.features = {'landmark': 'B1 電話亭（x=30）'}
    return a


def _build_market_gate_v1():
    """H12a 市集入口：巡帳員看證（S05），地面兩個戰鬥區可從上層公眾攤道繞過；B3 電話亭；往復原館、家屬出口。"""
    a = Area('market_gate', '市集入口', 120, 20)
    a.combat = True
    a.stand(2, 'Ⅰ')
    a.stand(5, 'P')
    a.stand(18, 'Ⓖ')
    a.prop('neon_market__cut_lock_gate', 22)
    # 上層公眾攤道：x=26～80，第 15 列；兩端有階梯平台上下（跳 3～4 格）
    a.platform(24, 26, 17)
    a.platform(27, 80, 14)
    a.platform(81, 83, 17)
    a.prop('neon_market__tv_stack_stall', 35)
    a.prop('rain_chase_alley__pallet_pile', 53, y=19)   # 收掉的攤子留下的棧板和菜籃（BG-140）
    a.prop('neon_market__produce_stall', 62)
    a.stand(50, 'c', row=13)
    a.trigger(88, 'ch2_b_booth_b3')
    a.stand(92, 'C')
    a.prop('anchor_phone_booth__restore_arrow_sign', 90)   # 箭頭朝右，指著亭子
    a.prop('night_harbor__harbor_bench_wet', 93, dx=11.5)   # 亭邊的候位長椅：鷺在這裡醒來（S14 的過場演在這裡，NE-575）
    a.stand(96, 'Ⓔ')   # 鷺在 B3 電話亭醒來（S14），搬送完成後才出現
    a.stand(101, 'Ⅲ')   # 對著矮牆中間的巷口（BG-165）
    a.stand(108, 'Ⅳ')
    a.stand(117, 'Ⅱ')
    a.prop('harbor_street__tide_gauge', 112)
    # 戶外街燈約 4 公尺高（BG-36）：地面上的燈在第 12 列，上層攤道（第 14 列）上的燈在第 9 列。
    for x in (12, 86, 106):
        a.lamp(x, 12)
    for x in (30, 42, 66):
        a.lamp(x, 9)
    # 巡帳員旁邊的台階下多一盞低燈，入口第一個戰區的敵人輪廓才不會沒進夜色。
    a.lamp(22, 15)
    a.zone(0, 'market_day_rain')
    a.features = {'loop': '上層公眾攤道（x=24～83，第 14 列）：可以完全繞過地面兩個戰鬥區',
                  'landmark': '市場的水位尺（x=112）', 'reward': '公眾攤道中段的信用點（x=50）',
                  'secret': '無', 'vertical': '地面與攤道兩層'}
    return a


MARKET_LAMPS = (14, 34, 54, 74, 94, 114, 132)
# 市集兩區（公眾攤道、市集入口）自己的背景層（NE-462 室外背景試點）：保留遠景的城市與中景的港區建築，
# 拿掉近處那層電線桿剪影（它疊在攤子那排立面上，整條街看起來像一排柱子）。
MARKET_BACKDROP = [("far_skyline", 0.12, 300.0, 2560), ("mid_buildings", 0.26, 320.0, 2560)]


def _build_market_v1():
    """H12b 公眾攤道：代收處（S06）、租攤視窗（證據 A）、榕伯涼茶攤、公告屏、小販；後樓外梯到阿梨家，往後面的貨道。"""
    a = Area('market', '公眾攤道', 140, 20)
    a.stand(2, 'Ⅴ')
    a.stand(5, 'P')
    # 代收處：利息在收款臺後、阿梨在臺前
    a.prop('neon_market__debt_desk', 28)
    a.stand(30, 'Ⓥ')
    a.stand(25, 'ⓐ')
    a.prop('neon_market__permit_board', 38)
    # 租攤視窗
    a.prop('neon_market__rent_window', 52, dx=5)   # 租攤視窗本身（BG-41）：半拉下的鐵捲窗、收據插、號碼牌
    a.stand(53, 'Ⓦ')
    a.prop('accounting_lobby__contract_stand', 56)
    # 榕伯的涼茶攤
    a.prop('neon_market__tea_urn', 73, dx=-4)
    a.stand(72, 'Ⓑ')
    a.stand(58, '㊋')   # 榕伯的拉門（NE-614）：攤子後面是貨物和捲門，門要開在牆上（NE-638）
    # 傘桶拿掉（NE-462）：傘桶是當舖門口禾的規矩，只留在當舖；中景也不再隨機撒傘架與魚車。
    # 公告屏與小販
    a.prop('neon_market__speech_screen', 90)
    a.stand(90, 'Ⓝ')
    a.stand(101, 'ⓗ')
    a.prop('neon_market__produce_stall', 101)
    # 後樓外梯（上到三樓小廚房）與橋梯捷徑（從裝卸間放下）
    a.prop('neon_market__ad_pillar', 112)
    a.stand(116, 'Ⅵ')
    a.stand(124, 'Ⅷ')
    a.stand(137, 'Ⅶ')
    for x in MARKET_LAMPS:
        a.lamp(x, 12)  # 戶外街燈約 4 公尺高（BG-36）
    a.zone(0, 'market_day_rain')
    a.features = {'landmark': '公告屏（x=90）：沈望的週年演說', 'shortcut': '橋梯捷徑（x=124）：從裝卸間放下後直通'}
    return a


def build_ali_home():
    """H21 阿梨的三樓小廚房：一張桌、一口湯鍋、洗碗池（S07），零戰鬥。"""
    a = Area('ali_home', '阿梨的小廚房', 48, 20, indoor=True)
    a.ceiling(1, 46, 10)
    a.stand(3, 'Ⅸ')
    a.stand(6, 'P')
    # 這間廚房自己的東西（BG-38）：門口補過的油紙傘、洗碗池與晾碗架（凜在這裡洗碗）、一張小桌、
    # 湯鍋（阿梨站在爐子旁）、小冰箱；牆上是調味料架、晾著圍裙的窗與手寫食譜。
    # 洗碗池挨著湯爐（ST-19，2026-11-06）：凜在爐邊和阿梨說完，走幾步就到水槽洗碗，不用穿過整間廚房。
    a.prop('ali_kitchen__patched_umbrella', 9)
    a.prop('ali_kitchen__small_table', 14)
    a.prop('ali_kitchen__window_apron', 21, y=17, support='wall')
    a.prop('ali_kitchen__sink_drying_rack', 26)
    a.prop('ali_kitchen__spice_shelf', 27, y=15, support='wall')
    a.prop('ali_kitchen__soup_stove', 30)
    a.stand(32, 'Ⓐ')
    a.prop('ali_kitchen__small_fridge', 36)
    a.prop('ali_kitchen__recipe_notes', 38, y=16, dx=2, support='wall')   # 冰箱旁邊，伸手就看得到（BG-124）
    a.prop('shop_shelf', 41)   # 她替街坊備著的乾貨與罐頭（BG-124）
    a.prop('rain_chase_alley__wet_laundry', 13, y=15, dx=2, support='wall')   # 屋裡拉一條繩子晾衣服：外面一直下雨（BG-124）
    for x in (12, 26, 40):
        a.lamp(x, 11)
    # 廚房用一般的鐵罩燈泡（BG-124）：輪到的款式是路燈頭和粉紅霓虹管，都不是家裡的燈。
    a.fixed_lamps({(x, 11): 'tin_shade_bulb' for x in (12, 26, 40)}, existing=True)
    a.stand(45, '⇥')   # 後窗：爬出去就是公眾攤道的雨棚上層（NE-299）
    a.zone(0, 'residential')
    a.features = {'landmark': '門口那把補過的油紙傘（x=9）', 'loop': '後窗通到公眾攤道的雨棚上層'}
    return a


def _build_loading_v1():
    """H12c 雨棚背面：下層貨道與雨棚上層成環，剪斷的電線橋（S09），裝卸間代收簿（證據 C），乾燥作業桌對帳（S10），北棟貨門。"""
    a = Area('loading', '雨棚背面與裝卸間', 150, 20)
    a.combat = True
    a.stand(2, 'Ⅹ')
    a.stand(5, 'P')
    # 雨棚上層：x=14～96，第 13 列；中段是剪斷電線的橋
    a.platform(10, 12, 17)
    a.platform(13, 96, 13)
    a.platform(97, 99, 17)
    a.prop('harbor_street__pole_wire_knot', 52)
    a.trigger(46, 'ch2_s09_wire')
    # 下層貨道（戰鬥區）
    a.prop('dock_warehouse__wrapped_pallets', 36)
    a.prop('dock_warehouse__float_drum_crate', 68)
    a.prop('dock_warehouse__wrapped_pallets', 81, y=19, dx=6.4)
    a.stand(84, 'ⓧ')
    # 橋梯拉桿（SC1）與捷徑口
    a.stand(92, 'ⓙ', row=12)
    # 拉桿箱立在雨棚上層、互動點旁；橋梯摺起來立在出入口，捷徑開通後換成放下的樣子（BG-41）。
    a.prop('dock_warehouse__bridge_lever', 93, y=12, react='bridge_lever')
    a.prop('dock_warehouse__bridge_ladder_up', 100, react='bridge_ladder')
    a.stand(100, 'Ⅺ')
    # 裝卸間
    a.ceiling(104, 148, 10)
    a.block(104, 104, 10, 16)
    a.stand(108, '㊌')   # 榕伯那扇拉門的另一頭（NE-614）
    a.stand(112, 'ⓛ')
    a.prop('dock_warehouse__collection_book_stand', 112, dx=1)   # 代收簿攤開在簽收檯上（BG-41）
    a.prop('dock_warehouse__open_container', 120)
    a.stand(128, 'ⓓ')
    a.prop('dock_warehouse__drying_desk', 127, dx=1)             # 乾燥作業桌：線上晾著紙、上面一盞烘燈（BG-41）
    a.stand(134, 'c')
    a.trigger(135, 'ch2_s09_hawker')
    a.stand(146, 'Ⅻ')
    # 雨棚上層的燈照棚頂，下層貨道另掛棚下燈（棚頂第 13 列擋住上方的光）。
    for x in (30, 70):
        a.lamp(x, 9)
    for x in (20, 40, 60, 80):
        a.lamp(x, 15)
    for x in (110, 124, 140):
        a.lamp(x, 11)
    # 雨棚背面沿用市集的燈色（貨運區的燈有三成是壞的，下層貨道會暗到看不見地面邊緣）；裝卸間用整排亮著的機庫燈。
    a.zone(0, 'market')
    a.zone(104, 'hangar', 6)
    a.features = {'loop': '下層貨道與雨棚上層（x=10～99）成環', 'shortcut': '橋梯捷徑 SC1（x=92 拉桿、x=100 梯口）回代收處',
                  'secret': '乾燥盒的信用點（x=134）', 'landmark': '剪斷電線的橋（x=46～52）', 'vertical': '地面與雨棚兩層'}
    return a


def build_ledger_front():
    """H13 前室：電話亭、隔離箱示意圖、帳房的門（S11 登場）。"""
    a = Area('ledger_front', '北棟二樓前室', 64, 20, indoor=True)
    a.ceiling(1, 62, 10)
    a.stand(3, 'ⅰ')
    a.stand(6, 'P')
    a.stand(16, 'C')
    # 門口的兩個人靠著阿勇砸壞的那張桌子吃便當、聊天（NE-607）。
    a.prop('yong_hideout__notched_desk', 22)
    a.stand(19, '⚐')
    a.stand(25, '⚑')
    a.stand(23, '⚒')
    a.trigger(8, 'ch2_b_yong_guards_debt')
    a.trigger(21, 'ch2_b_yong_guards_plate')
    # 示意圖貼在牆上，旁邊就是它畫的那個隔離箱（BG-42）。
    a.prop('yong_hideout__isolation_diagram', 27, y=17, dx=12, support='wall')
    a.stand(28, 'ⓘ')
    a.prop('yong_hideout__isolation_box', 31)
    a.prop('yong_hideout__money_sacks', 35, dx=6)
    a.stand(46, 'ⓨ')
    # 來還錢的人在這裡等門開（BG-140）：裂了的塑膠椅、沒喝完的咖啡，門邊是他們帶來的傘。
    a.prop('gate_hall__waiting_bench', 40, dx=8)
    a.prop('harbor_street__umbrella_stand', 50, dx=2)
    a.prop('common__door_intercom', 50, y=17, dx=5, support='wall')   # 帳房門邊的對講機，小燈一直亮著（ST-90）
    a.map_extra = {**getattr(a, 'map_extra', {}), 'street_acts': ['res://data/street_acts/ch2_cord_out.json']}   # 對講機沒關，聽得到裡面兩個人講話
    a.prop('gate_hall__notice_board', 42, y=16, support='wall')   # 椅子上方貼著誰欠多少的名單（BG-124）
    # 還不出錢的人拿來抵債、還沒清點的家當（BG-124）：連輪椅都收。
    a.prop('anchor_phone_booth__leaning_bicycle', 8)
    a.prop('nursing_ward__folded_wheelchair', 12, dx=8)
    a.stand(52, 'ⅱ')
    # 帳房門右邊的裂縫牆（NE-452）：後面是一個小暗櫃，不擋主線。裡面放什麼由故事線決定，地圖只先放信用點。
    a.block(56, 56, 10, 16)
    a.put(56, 19, 'X')
    # 暗櫃裡沒寄出的公告（故事線 ST-64，可以看的物件）；字元只在這裡用，在這裡登記。
    kit.RES['♤'] = 'res://data/npcs/ch2_unsent_notices.tres'
    a.put(59, 19, '♤')
    # 故事小擺設（畫面線 BG-80，scene_props/common；位置照 tools/scenarios/story_props_scenario.gd 的 PLACEMENTS）
    a.prop('common__unsent_dunning_letters', 60, dx=2, ground=True)
    a.stand(61, 'q')
    for x in (12, 22, 31, 46, 59):   # 第 22 欄照著門口那張砸壞的桌子（NE-607）
        a.lamp(x, 11)
    # 桌子、隔離箱與等候椅上方這三盞要亮著（BG-124）：原本輪到快壞的，右半間整片黑。
    a.fixed_lamps({(22, 11): 'tube_batten', (31, 11): 'cage_worklight', (46, 11): 'cage_worklight'}, existing=True)
    a.zone(0, 'warehouse_interior')
    a.features = {'landmark': '隔離箱示意圖（x=28）：主箱永久解除、側箱只能暫停',
                  'secret': '帳房門右邊，裂縫牆後的暗櫃（x=57～62）'}
    return a


def build_ledger_office():
    """H13 二樓帳房：戰區（兩層可繞鐵棍）、小薇在後方高臺的玻璃隔間、帳櫃、家屬出口。頭目戰由 NE-265 製作。"""
    a = Area('ledger_office', '二樓帳房', 72, 20, indoor=True)
    a.combat = True
    a.ceiling(1, 70, 6)
    a.stand(3, 'ⅲ')
    a.stand(6, 'P')
    # 兩層：中段平台可繞過鐵棍（第 15 列）
    a.platform(18, 30, 15)
    a.platform(40, 52, 15)
    # 小薇的玻璃隔間：後方高臺（第 10 列），玻璃與戰區分開；靠戰區那一側整面封住（第 57 欄），子彈與爆炸進不去（NE-265）
    a.block(58, 69, 11, 11)
    a.block(57, 57, 6, 10)
    a.stand(63, 'ⓟ', row=10)
    a.prop('yong_hideout__xiaowei_bed', 64, y=10)
    a.prop('yong_hideout__toy_corner', 60, y=10)
    a.prop('yong_hideout__xiaowei_chair_umbrella', 62, y=10, dx=6, react='xiaowei_umbrella')
    a.prop('yong_hideout__banker_desk', 12)
    # 債務簿牆是落地的書櫃（有底座與梯子）：原本掛在牆上離地五格，像浮在半空；改成站在兩座平台之間的地上（NE-462）。
    a.prop('yong_hideout__ledger_wall', 34)
    a.prop('yong_hideout__teller_cage', 31)   # 站在兩座平台之間的地上、帳簿牆旁邊：阿勇第二段要搬它，不能在平台上（NE-607）
    a.stand(54, 'ⓜ')
    a.prop('yong_hideout__ledger_cabinet', 53, dx=10)   # 帳櫃（BG-42）：玻璃門後一排排帳冊
    a.prop('yong_hideout__pendant_bulbs', 25, support='ceiling', ceiling_row=6)   # 和第 34 欄的燈分開（BG-124）
    # 對齊過場舞台（S13，鷺倒下那場，NE-462）：家屬出口前停著那台黃色裝卸機，牆上一扇通風窗；
    # 小薇的房間是粉紅色的小房間（房裡一盞暖紅燈）；牆是紅磚（主題）。
    a.prop('revival_room__vitals_monitor', 66, y=19)   # 阿勇背後那條線接的終端，在他最後守的位置後面（NE-650）
    a.prop('ch2_medic_transport__loader_body', 62, y=19)   # 寫明站在地上（頭上是小薇的房間）
    a.prop('ch2_medic_transport__vent_window', 59, y=14, support='wall')
    a.map_extra = getattr(a, 'map_extra', {})
    for (x, y), fixture in {(65, 7): 'led_lantern', (62, 14): 'cage_worklight'}.items():   # 小薇房裡的暖紅燈、裝卸機上方的工作燈
        a.lamp(x, y)
        a.map_extra.setdefault('lamp_fixtures', {})[f'{x},{y}'] = fixture
    a.stand(68, 'ⅳ')
    for x in (14, 34, 50):
        a.lamp(x, 7)
    a.fixed_lamps({(54, 12): 'bulkhead_wall'}, glow=0.7, energy=1.1, radius=0.9)   # 帳櫃上方的壁燈（BG-140）：上層平台擋住天花板的燈
    a.zone(0, 'ledger_office_interior')
    a.features = {'arena': '阿勇戰區（x=8～58），兩層平台繞鐵棍', 'landmark': '帳櫃（x=54）', 'vertical': '地面與中段平台兩層',
                  'loop': '家屬出口（x=68）搬送後通到市集電話亭', 'reward': '帳櫃裡的原帳與索引'}
    return a


def build_lounge_front():
    """H10 復原館外：公用委託終端（S15）、休息桌（S16）、客人簿入口（S17；客人簿是阿梨視角的演出，見劇本 S17～S21）。"""
    a = Area('lounge_front', '復原館外', 56, 20)
    a.stand(2, 'ⅴ')
    a.stand(5, 'P')
    a.ceiling(10, 54, 4)
    a.stand(16, 'ⓣ')
    a.prop('revival_lounge__commission_terminal', 16, dx=-1)   # 公用委託終端（BG-42）
    a.prop('revival_lounge__round_table_stools', 30)
    a.stand(33, 'ⓢ')
    a.stand(44, 'ⓠ')
    a.stand(53, '↰')
    # 客人簿（BG-40）：攤開的客人簿放在矮桌上，旁邊一盞落地紙燈，互動點就在桌前。
    a.prop('guest_book_room__paper_floor_lamp', 47)  # 先排，椅子畫在燈桿前面
    a.prop('guest_book_room__guest_book_table', 43)
    a.prop('revival_lounge__booth_sofa', 48)
    a.lamp(16, 14)
    a.lamp(34, 14)
    # 有頂的門廊（BG-124）：牆是完整的，看得到雨的地方是兩扇窗；燈是牆上的彎管燈，不是立在屋裡的路燈。
    a.fixed_lamps({(16, 14): 'gooseneck_sign', (34, 14): 'gooseneck_sign'}, existing=True)
    a.prop('factory_office__blinds_rain_window', 26, y=15, support='wall')
    a.prop('factory_office__blinds_rain_window', 38, y=15, support='wall')
    a.prop('revival_lounge__hat_coat_rack', 28)   # 醒來的人把外套掛在寄放架旁
    a.prop('revival_lounge__corner_plant_string_lights', 40)
    a.prop('revival_lounge__neon_glass_sign', 49, y=15, dx=8, support='wall')   # 門邊的霓虹酒杯：裡面是酒吧
    a.buildings = [(0, 'street_dock', '324', ['012'], '010')]   # 門廊外面那一截是隔壁的倉庫，正常大小
    # 醒來的人的寄放架（故事線 ST-65 送湯小委託，可以看的物件）；字元只在這裡用，在這裡登記。
    kit.RES['♡'] = 'res://data/npcs/ch2_soup_cubby.tres'
    a.put(24, 19, '♡')
    # 寄放架與湯壺（畫面線 BG-81，scene_props/common；位置照 tools/scenarios/story_props_scenario.gd 的 PLACEMENTS）：
    # 湯壺放在第二格，熱湯送到（sq8_soup_delivered）才出現。
    a.prop('common__name_cubby_shelf', 23, dx=8, ground=True)
    a.prop('common__soup_flask_note', 23, dx=18.5, dy=-18, ground=True, support='prop', support_id='common__name_cubby_shelf',
           support_x=23, support_dy=9, react='soup_flask_delivered')
    a.zone(0, 'lounge_front')
    a.features = {'landmark': '委託終端（x=16）', 'loop': '送出查核資料後，可從東側員工通道回到公眾攤道上層'}
    return a


# NE-299：港街、市集入口、公眾攤道與裝卸場改成上下層互通（data/levels/ch2_layout_v2.json）。
# 原內容整批下移 16 格，保留所有內容 ID 與舊檔格位映射；新的雨棚門只連接本來就能到的區域，
# 往貨道上層的門和原貨道一樣要先問過代收處（ch2_market_contact_done）。
def build_harbor_street():
    a = kit._v2_area(_build_harbor_street_v1())
    # 白天的街坊（故事線 ST-60）：第 12 欄凜和夜班工人的早晨氣泡；工人在魚攤旁、報架、發傳單的人。
    # 字元只在這一區用（第一章街道的 Ⓕ 是另一位），不放進各章共用的 RES。
    kit.RES.update({'Ⓚ': 'res://data/npcs/ch2_street_worker.tres', 'Ⓙ': 'res://data/npcs/ch2_street_news.tres',
                    'Ⓕ': 'res://data/npcs/ch2_street_flyer.tres'})
    a.trigger(12, 'ch2_b_street_morning')
    a.put(17, 35, 'Ⓚ')
    a.put(37, 35, 'Ⓙ')
    a.put(55, 35, 'Ⓕ')
    # 混合版（BG-124）：凜進得去、劇情用得到的地方是正常大小的街屋，各佔需要的寬度——當舖（門在第 3 欄）、
    # 食堂（魚車停在門左邊的空牆前）、電話亭後面的巷口；其他照原本的公寓、店面、鐵捲門街屋，退到街道後緣
    # 一道到腰的防潮矮牆後面，一樓沉在牆下，只露出上面兩層的窗，上面照修前露出天空。
    a.buildings = [(0, 'street_shop', '10', ['01'], '01'),                  # 當舖：門在第 3 欄，右邊是櫥窗，樓上是家
                   (8, 'across_shutter_block', '00', ['03', '21'], '00'),
                   (16, 'street_market', '10', [], '01'),                    # 食堂：魚車停在門左邊的空牆前；平房，上面看得到天空
                   (24, 'roof_across_apartment', '0', ['1', '0'], '0'),
                   (28, 'street_wall', '0', [], '0'),                        # 電話亭後面的巷口
                   (32, 'roof_across_apartment', '00', ['12', '30'], '00'),
                   (40, 'street_shop', '13', ['20'], '01'),                  # 有石階的住家：街坊搬冰箱上樓的地方（ST-90）
                   (48, 'across_shutter_block', '00', ['03', '12'], '00'),
                   (56, 'roof_across_apartment', '00', ['21', '03'], '00')]
    # 兩個人抬冰箱上門階（ST-90）：下午再經過，冰箱搬走了，石階缺了一角。
    a.prop('common__house_entry', 41, y=35, react='fridge_step')
    a.map_extra = {**getattr(a, 'map_extra', {}), 'street_acts': ['res://data/street_acts/ch2_fridge.json']}
    # 粉紅的亮窗只放在最上面一層（霧最濃的地方），亮度才和修前的窗一樣，不比修前亮。
    # 正常大小的牆前成組（BG-124）：當舖門上掛招牌、門邊傘架；食堂門左邊停第一章那台棚子高過頭的魚車
    # （原本那台小魚車只到凜的胸口）；巷口的電話亭站在矮牆前面。
    a.props = [p for p in a.props if p['id'] != 'harbor_street__fish_cart']
    a.prop('harbor_street__fish_cart_street', 15)
    a.prop('pawnshop_front__pawn_sign_street', 3, y=30, dx=10, support='wall')   # 掛在門框上方、整塊在畫面裡
    a.prop('harbor_street__umbrella_stand', 5, dx=2)
    a.prop('flood_street__sandbag_wall', 21, y=35)   # 低街一下雨就淹，沙包長年堆在後門前（BG-140）
    a.daytime = True   # 遠方的巨塔用白天的灰藍，不是夜裡的黑（BG-149）
    a.fixed_lamps({(20, 30): 'gooseneck_sign'}, by_day=True)   # 食堂門邊的壁燈照著魚攤（BG-149）；巷口那截上面沒有屋頂的落水管拿掉
    a.features.update(loop='雨棚上層連到市集入口的上層攤道', vertical='街面與雨棚兩層',
                      reward='雨棚上方第 15 列信用點：空中再躍')
    return a


def build_market_gate():
    a = kit._v2_area(_build_market_gate_v1())
    a.backdrop = MARKET_BACKDROP
    a.daytime = True
    # 斷電纜（NE-405）。
    a.put(40, 35, MECH_LIVE_CABLE)
    a.put(65, 35, MECH_LIVE_CABLE_QUIET)   # 「射斷電纜」只在第一條（第 40 欄）講一次（NE-462）
    a.prop('crates_stack', 57, y=35)   # 菜攤的周轉箱（BG-149：自動撒的中景拿掉，會站到雨棚頂上）
    # 雨棚頂的雨水從柱子旁的落水管排下來（BG-149）：打破會積一灘水，旁邊就是斷電纜。
    a.prop('anchor_phone_booth__gutter_downpipe', 42, y=35, dx=-3)
    a.prop('anchor_phone_booth__gutter_downpipe', 67, y=35, dx=-6, flip=True)
    # 攤子開著就有燈：掛在雨棚底下，鐵籠的兩盞打不破。
    a.fixed_lamps({(36, 31): 'cage_worklight', (74, 31): 'cage_worklight'}, by_day=True)
    a.fixed_lamps({(52, 31): 'led_lantern', (62, 31): 'led_lantern'}, energy=0.55, radius=0.6, by_day=True)   # 紅燈籠只染攤子，不染整面牆
    a.put(38, 35, 'x')   # 聯絡員前面的貨箱（掩護）；打破會掉一點零錢
    # 不被記名（NE-583）：看到第一個聯絡員之前先說他在做什麼；第二個聯絡員前面有一只丟得出去的木箱。
    a.trigger(27, 'ch2_b_caller_seen')
    a.put(72, 35, '%')   # 押運手登場時推車從第 73 欄推到第 62 欄（NE-660），他身邊不放箱子
    # 家屬出口開在帳房那棟紅磚樓的後牆上（BG-143）：帳房裡面也是暗紅磚；原本門框立在遠處的店屋前面。
    # 攤子後面的店屋同公眾攤道，正常大小（BG-154）；巡帳員守的柵門後面是收起來的攤子，戰鬥的地方不放亮眼的檯面。
    a.buildings = [(0, 'street_flat', '60', ['03'], '01'), (8, 'street_stall', '0145', ['0123'], '0101'), (24, 'street_stall', '2345', [], '0101'),
                   (40, 'street_flat', '536', ['304'], '011'), (52, 'street_stall', '4501', ['2301'], '0101'), (68, 'street_stall', '23', [], '01'),
                   (76, 'street_flat', '04', ['32'], '10'), (84, 'street_stall', '45', ['01'], '01'), (92, 'street_wall', '103', [], '000'),
                   (104, 'street_brick', '133', ['010'], '011'), (116, 'street_wall', '1', [], '0')]
    a.features.update(loop='上層攤道往左接回港區街道的雨棚', reward='上層攤道上方第 21 列信用點：空中再躍',
                      vertical='地面、上層攤道與高處三層')
    return a


def build_market():
    a = kit._v2_area(_build_market_v1())
    a.backdrop = MARKET_BACKDROP
    a.daytime = True
    a.downpipes = range(8, 113, 8)   # 每兩家店中間一根（NE-638）
    a.prop('rooftop__stairwell_hut', 125, y=23, dx=-1)
    # 三扇門都開在正常大小的樓上（BG-143）：阿梨家那棟窄樓從地面蓋過雨棚，後樓外梯的門在一樓、後窗的門在雨棚那一層；
    # 旁邊矮一截的老公寓頂著雨棚，橋梯的門開在它的一樓。其他攤子後面照舊是隔著霧的店屋。
    # 攤子後面的店屋是凜用得到的大小（BG-154）：布棚高過頭、檯面到腰。原本那排縮小的店屋布棚只到胸口，真人攤販站在前面像娃娃屋。
    # 0-1 菜攤、2-3 魚攤、4-5 收起來的南北貨攤；代收處、租攤窗口、公告屏前面排捲門拉下的攤子，不和前面的東西搶。
    a.buildings = [(0, 'street_stall', '0123', ['0123'], '0101'), (16, 'street_flat', '83', ['30'], '10'),
                   (24, 'street_stall', '45', [], '01'), (32, 'street_stall', '2301', ['2301'], '0101'), (48, 'street_stall', '45', [], '01'),
                   (56, 'street_flat', '55', ['23'], '12'), (64, 'street_stall', '0145', ['0123'], '0101'), (80, 'street_stall', '2301', [], '0101'),
                   (96, 'street_stall', '4523', ['2301'], '0101'),
                   (112, 'street_slate', '13', ['01', '22', '01'], '01'),
                   (120, 'street_flat', '356', ['045'], '011'), (132, 'street_stall', '23', [], '01')]
    # 跟著收帳人走一圈（NE-587）：每一攤旁邊都能爬回雨棚上。
    # 攤子上面的西半段雨棚離地九格，跟的人和被跟的人才能一起放進近一點的畫面。
    for x, low, high in ((62, 33, 30), (80, 33, 30), (106, 32, 28)):
        a.platform(x, x + 3, low)
        a.platform(x + 4, x + 7, high)
    # 雨棚不再一路平走（NE-663）：中間一段墊高兩格，再過去塌了三格，要趁雨聲大的時候跳過去；掉下去剛好落在兩攤之間的矮棚。
    a.grid.fill(58, 61, 27, 27, '.')
    a.platform(57, 62, 25)
    a.grid.fill(81, 83, 27, 27, '.')
    a.level_options = {'collector_round': 'res://data/collector_round/market.json', 'unarmed': 'true'}
    # 市集的街燈照過場舞台換成紅燈籠（NE-462：舞台是一串串紅燈籠下的攤子）；燈在第二版版面裡的新位置照格子找。
    a.map_extra = getattr(a, 'map_extra', {})
    for y, row in enumerate(a.grid.rows()):
        for x, char in enumerate(row):
            if char == '*' and x in MARKET_LAMPS:
                a.map_extra.setdefault('lamp_fixtures', {})[f'{x},{y}'] = 'led_lantern'
    assert len(a.map_extra.get('lamp_fixtures', {})) == len(MARKET_LAMPS), 'market: street lamps moved'
    a.map_extra['street_acts'] = ['res://data/street_acts/ch2_one_credit_over.json']
    a.prop('trash_can', 62, y=35)
    a.prop('crates_stack', 107, y=35)   # 菜攤的周轉箱（BG-149：自動撒的中景拿掉，會站到雨棚頂上）
    # 代收處、涼茶攤、公告屏旁這三盞是攤子開的（BG-149），白天也亮；其他路燈白天照樣熄一部分。
    a.fixed_lamps({(34, 28): 'led_lantern', (74, 28): 'led_lantern', (94, 28): 'led_lantern'}, existing=True, by_day=True)
    a.features.update(loop='雨棚上層連到阿梨家的後窗，也接到貨道上層（問過代收處後開放）。提交查核後可從員工通道往復原館',
                      reward='公告屏上方第 15 列信用點：空中再躍', vertical='攤道地面與雨棚兩層',
                      rest='阿梨的小廚房在回環上，零戰鬥')
    return a


def build_loading():
    a = kit._v2_area(_build_loading_v1())
    # 裝卸間（第 104 欄起，有天花板的室內）原本沒有室內牆，背後一片黑；換成倉庫的機庫牆（NE-462）。
    a.interior_zones = [(0, None), (104, 'hangar_wall')]
    a.hole_zones = [(0, 0.22), (104, 0.0)]   # 裝卸間的牆是完整的室內牆，不鏤空
    # 門簾凹室（NE-426）、吊掛貨箱（NE-405）、可射暗的燈（NE-399）。一路沒被看到，帳房門口就少一個人（data/named_watch/ch2.json，NE-613）。
    # 這裡留下的東西（BG-140）：棚下晾著港邊收來的漁網；裝卸間裡一台電池被拆走的堆高機、垂著的吊鏈。
    a.prop('night_harbor__fishing_nets_pile', 23, y=35)
    a.prop('dock_warehouse__hoist_chain', 117, y=26)
    a.prop('forklift', 137, y=35)
    # 貨道背後是市集後面的倉庫與鐵捲門，正常大小（BG-124）：原本的立面門只到凜的腰。棟與棟之間是矮牆，看得到天空。
    a.buildings = [(0, 'street_brick', '331', ['022'], '110'), (12, 'street_wall', '1', [], '0'),
                   (16, 'street_dock', '01234', ['02110'], '00101'), (36, 'street_wall', '02', [], '00'),
                   (44, 'street_depot', '01245', ['01101'], '01112'), (64, 'street_wall', '1', [], '0'),
                   (68, 'street_dock', '30124', ['10211'], '01001'), (88, 'street_wall', '2', [], '1'),
                   (92, 'street_slate', '133', ['022'], '011')]
    # 自動撒的中景拿掉，貨自己擺（BG-124）：油桶靠在鐵捲門旁，等收的貨箱在拉門邊；裝卸間左邊是代收處的貨架。
    a.prop('barrels', 47, y=35)
    a.prop('crates_stack', 76, y=35)
    a.prop('trash_can', 27, y=35)
    a.prop('dock_warehouse__pallet_rack', 105, y=35)
    a.fixed_lamps({(94, 31): 'cage_worklight'})   # 雨棚東端底下原本一片黑，看不到路往裝卸間接（BG-124）
    a.fixed_lamps({(110, 27): 'tube_batten'}, existing=True)   # 簽收檯頭上這一盞要亮著（BG-140）：代收簿攤在這裡
    a.fixed_lamps({(60, 31): 'led_lantern'}, existing=True)   # 輪到霓虹管的那一盞：貨道上沒有店，用工作燈
    a.put(7, 35, MECH_HIDING_SPOT)
    a.put(73, 35, MECH_SUSPENDED_CRATE)
    # 第二章的霰彈槍（玩法線 NE-433）：雨棚背面入口的收帳人槍櫃（畫面線 BG-88），門簾凹室右邊、一開始就在；
    # 放在入口，裝卸區前段的押運手是它第一個用武之地。字元只在這裡用（MAP_GLYPHS.md）。
    kit.RES['⇉'] = 'res://data/weapon_grants/ch2_shotgun.tres'
    a.put(12, 35, '⇉')
    a.level_options = {'shootable_lamps': 'true', 'collector_round': 'res://data/collector_round/loading.json'}
    a.features.update(loop='下層貨道、雨棚上層與公眾攤道雨棚成環', reward='電線橋上方第 20 列信用點：空中再躍',
                      vertical='地面、雨棚與高處三層')
    return a


def route_checks(a):
    """各區的明確路線快照（只是格子近似，不代替真玩家輸入）。"""
    start = next(((x, y) for y in range(a.h) for x in range(a.w) if a.grid.at(x, y) == 'P'), None)
    normal = kit.RouteState('normal')
    late = kit.RouteState('air_jump_bound', jump_tiles=10)
    scenarios = {
        'harbor_street': [(normal, [('booth', (30, 35)), ('market', (61, 35)), ('upper', (61, 23))], [('reward', (27, 15))]),
                          (late, [('reward', (27, 15))], [])],
        'market_gate': [(normal, [('patroller', (18, 35)), ('upper', (3, 25)), ('booth', (92, 35)), ('market', (117, 35))],
                         [('reward', (47, 21))]),
                        (late, [('reward', (47, 21))], [])],
        'market': [(normal, [('vig', (30, 35)), ('roof', (116, 23)), ('canopy', (136, 23)), ('cargo', (137, 35)), ('service', (128, 23))],
                    [('reward', (89, 15))]),
                   (late, [('reward', (89, 15))], [])],
        'loading': [(normal, [('canopy', (14, 28)), ('lever', (92, 28)), ('ledger', (146, 35))], [('reward', (61, 20))]),
                    (late, [('reward', (61, 20))], [])],
    }
    problems = []
    for state, goals, forbidden in scenarios.get(a.id, []):
        problems += kit.reachable(a, start, goals, state=state)
        for target in forbidden:
            if not kit.reachable(a, start, [target], state=state):
                problems.append(f'{a.id}/{state.name}: {target[0]} 不該用普通跳躍就到得了')
    return problems


# 和第一章共用空間的區域沿用第一章審過的擺設位置（scenery_placement.json 的 overrides）。
PLACEMENT_IDS = {'pawnshop': 'ch1_pawnshop', 'rooftop': 'ch1_rooftop'}

AREAS = (build_pawnshop, build_rooftop, build_harbor_street, build_market_gate, build_market, build_ali_home, build_loading,
         build_ledger_front, build_ledger_office, build_lounge_front)


# 玩法線的機關（字元在每一章同義，見 design/22-living-scenes/MAP_GLYPHS.md）。
MECH_LIVE_CABLE = 'φ'
MECH_SUSPENDED_CRATE = '!'
MECH_HIDING_SPOT = '⦀'
MECH_LIVE_CABLE_QUIET = 'ϕ'   # 不掛提示的斷電纜：同一區第二條以後用（NE-462）
MECHANISMS = {MECH_LIVE_CABLE: 'res://data/props/live_cable.tres', MECH_SUSPENDED_CRATE: 'res://data/props/suspended_crate_low.tres',
              MECH_HIDING_SPOT: 'res://data/props/hiding_spot.tres', MECH_LIVE_CABLE_QUIET: 'res://data/props/live_cable_quiet.tres'}


def configure():
    """把第一章的工具切到第二章：人物、出入口、主題與劇情接點都換成本章的，字元不和第一章的資源衝突。"""
    clash = sorted(c for c in NPC_CHARS if c in kit.RES or c in PORTALS or c in kit.TRAINING)
    clash += sorted(c for c in PORTALS if c in kit.RES)
    clash += sorted(c for c in ENEMIES if c in kit.RES or c in NPC_CHARS or c in PORTALS)
    if any(ROOF_PRACTICE in entries for entries in (kit.RES, kit.TRAINING, NPC_CHARS, PORTALS, ENEMIES)):
        clash.append(ROOF_PRACTICE)
    if clash:
        raise SystemExit(f'第二章的字元和既有資源衝突：{clash}')
    for char, ident in NPC_CHARS.items():
        kit.RES[char] = f'res://data/npcs/{ident}.tres'
    for char, (path, name) in ENEMIES.items():
        kit.RES[char] = path
        kit.ENEMY_NAMES[char] = name
    kit.RES[ROOF_PRACTICE] = 'res://data/props/ch2_roof_combo_target.tres'
    kit.RES.update(MECHANISMS)
    kit.PORTALS = PORTALS
    kit.NPCS = {ident: {**{'rig': '', 'loop': '', 'facing': 1}, **spec} for ident, spec in NPCS.items()}
    kit.THEMES = THEMES
    kit.STORY = STORY
    kit.placement_id = lambda ident: PLACEMENT_IDS.get(ident, f'ch2_{ident}')


def main():
    configure()
    areas = [build() for build in AREAS]
    for a in areas:
        for name, x0, x1, _use, members in COMBAT_ZONES.get(a.id, []):
            a.encounter(name, x0, x1, members)
    problems = []
    for a in areas:
        problems += a.check()
        start = next(((x, y) for y in range(a.h) for x in range(a.w) if a.grid.at(x, y) == 'P'), None)
        goals = [(a.grid.at(x, y), (x, y)) for y in range(a.h) for x in range(a.w)
                 if a.grid.at(x, y) in set(kit.RES) | set(PORTALS) | {'C'}]
        problems += route_checks(a) if hasattr(a, 'legacy_layout') else kit.reachable(a, start, goals)
    if problems:
        print('\n'.join(problems))
        sys.exit(1)
    kit.write_npc_files()
    kit.write_design(areas)
    for a in areas:
        extra = kit._map_extra(a)
        extra.update(DEPTH_EXTRA.get(a.id, {}))
        if a.id in ('harbor_street', 'market_gate', 'market'):
            # 平地街道：雨棚底下就是街，不是高架橋下的空洞；橋下的霧會變成天空裡一塊褐色方塊（BG-149）
            extra['ground_section'] = {k: v for k, v in extra['ground_section'].items() if k != 'under_deck'}
        a.grid.write(a.id, (kit.LEVEL_DIR, f'ch2_{a.id}_map.json'), extra)
    by_id = {a.id: a for a in areas}
    kit.write_level(by_id['pawnshop'], show_card=True, scenery_reacts='true')
    for ident in ('rooftop', 'harbor_street', 'market_gate', 'market', 'ali_home', 'loading', 'ledger_front', 'ledger_office',
                  'lounge_front'):
        # 屋頂的章末接第三章的週日早上（當舖）。
        extra = {'complete_on_flag': '&"ch2_heron_closed"', 'next_level': '"res://data/levels/ch3_pawnshop.tres"'} if ident == 'rooftop' else {}
        extra.update(getattr(by_id[ident], 'level_options', {}))
        extra['scenery_reacts'] = 'true'   # 整章的擺設打起來都有反應（BG-124）
        kit.write_level(by_id[ident], **extra)


if __name__ == '__main__':
    main()
