#!/usr/bin/env python3
"""第三章「晴岸」的區域地圖產生器（ST-21）：輸出 data/levels/ch3_*.tres、ch3_*_map.json、環境主題與人物資料。

沿用第一章產生器的工具（區域格子、出入口、人物與主題的輸出、可通行檢查），只換章節前綴與本章的內容；寫法同第二章。
落地計畫見 design/13-story-v2/CH03_IMPLEMENTATION.md，劇本見 design/13-story-v2/SCRIPT_CH03.md。
敵人與守門人戰由戰鬥 Session 配置：這裡只標出戰鬥區與繞道、守門人停機的機關頻道，不放敵人。
用法：python3 tools/level/build_ch3.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
sys.dont_write_bytecode = True
import build_ch1 as kit  # noqa: E402

kit.PREFIX = 'ch3'
kit.CHAPTER = 'ch3_clearwater'
AREA = kit.AREA
H = kit.H
Area = kit.Area
MAINTENANCE_CREDIT = '¢'
# 玩法線的機關（字元在每一章同義）。
DECOY_RADIO = 'ψ'
DECOY_RADIO_QUIET = 'ϛ'   # 不掛提示的收音機：「射中收音機」只在泵室那一台講一次（NE-462）
LIVE_CABLE = 'φ'
STEAM_VALVE = 'σ'
LATCH_DOOR = '⊓'
SECRET_WALL = 'X'
# 從地板接到天花板、3 格寬的裂縫隔牆（NE-458）：像一道封住通道的牆，不是走道中間的一小塊或一根細柱。
TALL_SECRET_WALL = '▦'
# 升降梯（NE-460）：站上去自動上下往返；第三章廣場的維修升降台第一次出現。
MAINTENANCE_LIFT = '⇕'
# 夾層的斷電停梯謎題房（NE-563）：維修升降梯、射得到的電箱、備品櫃的開關與櫃門。
STOREROOM_LIFT = '⇳'
STOREROOM_BREAKER = '⌁'
STOREROOM_CABINET = '⊞'
STOREROOM_CABINET_DOOR = '⧈'
STOREROOM_DOOR = '⧉'
MECHANISMS = {DECOY_RADIO: 'res://data/props/decoy_radio.tres', DECOY_RADIO_QUIET: 'res://data/props/decoy_radio_quiet.tres', LIVE_CABLE: 'res://data/props/live_cable.tres',
              STEAM_VALVE: 'res://data/props/steam_valve.tres', LATCH_DOOR: 'res://data/props/latch_door.tres',
              TALL_SECRET_WALL: 'res://data/props/ch3_clinic_cracked_partition.tres',
              MAINTENANCE_LIFT: 'res://data/props/lift_plaza.tres',
              STOREROOM_LIFT: 'res://data/props/mezz_storeroom_lift.tres', STOREROOM_BREAKER: 'res://data/props/mezz_storeroom_breaker.tres',
              STOREROOM_CABINET: 'res://data/props/mezz_storeroom_cabinet.tres',
              STOREROOM_CABINET_DOOR: 'res://data/props/mezz_storeroom_cabinet_door.tres',
              STOREROOM_DOOR: 'res://data/props/mezz_storeroom_door.tres'}

# ---------------------------------------------------------------------------
# 人物與可調查物件：字元 -> 資料檔（台詞由劇本的分派場景依進度挑選，見 tools/story/ch3_source.py）
# ---------------------------------------------------------------------------
NPC_CHARS = {
    'ⓞ': 'ch3_old_k', 'Ⓜ': 'ch3_old_k_kitchen', 'ⓜ': 'ch3_unsigned_record', 'Ⓡ': 'ch3_shop_radio',
    'Ⓗ': 'ch3_control_box', 'Ⓘ': 'ch3_water_gauge', 'ⓢ': 'ch3_outer_ladder',
    'Ⓙ': 'ch3_drain_wheel', 'Ⓚ': 'ch3_branch_panel',
    'ⓝ': 'ch3_notice_terminal',
    'ⓩ': 'ch3_zhi', 'ⓟ': 'ch3_public_report', 'ⓔ': 'ch3_zhi_round', 'ⓓ': 'ch3_deposit_drawer',
    'ⓖ​': None,  # 佔位（不使用）：避免日後誤用同形字元
    'Ⓖ': 'ch3_scanner_gate', 'ⓙ': 'ch3_gatekeeper',
    'Ⓟ': 'ch3_light_spot', 'Ⓠ': 'ch3_telescope',
    'ⓛ': 'ch3_lin', 'Ⓐ': 'ch3_window_morning', 'Ⓑ': 'ch3_window_quiet', 'Ⓤ': 'ch3_window_late',
    'ⓧ': 'ch3_petition_box', 'Ⓦ': 'ch3_waiting_bench',
    # ST-61：廣場與泵室的街坊與告示，兩處秘密空間的紙條。
    '㊍': 'ch3_lunch_plate', 'Ⓝ': 'ch3_plaza_nurse', 'Ⓧ': 'ch3_plaza_notice', 'Ⓨ': 'ch3_pump_locker', 'Ⓩ': 'ch3_clinic_cups', 'Ⓥ': 'ch3_office_vent',
    # NE-608：候診的兩個人與便當盒、小抄在診所，作息表在門禁大廳入口。
    '⚐': 'ch3_waiter', '⚑': 'ch3_waiter_b', '⚒': 'ch3_jia_lunchbox', '⚓': 'ch3_jia_note', '⚔': 'ch3_jia_roster',
    '☘': 'ch3_lost_badge',   # 小委託：卡在泵室上橋的識別證（ST-65）
}

# 人物（kind 0）有骨架外觀；物件（kind 1）只有互動提示。
P, O = 0, 1
NPCS = {
    'ch3_old_k': dict(name='老K', speaker='old_k', rig='old_k', loop='wipe_hands', facing=1, prompt='{interact} 和老K說話',
                      talks=[('ch3_dispatch_old_k', 0)], spawn_unless_flag='ch3_trade_overheard'),
    'ch3_old_k_kitchen': dict(name='老K', speaker='old_k', rig='old_k', loop='stir', facing=-1, prompt='{interact} 和老K吃飯',
                              talks=[('ch3_dispatch_supper', 0),
                                     # 飯後把便當盒拿給他看（NE-614）
                                     ('ch3_t_lunchbox_offer', 0, 0, {'requires_flag': 'ch3_home_supper_done', 'after_scene': 'ch3_t_lunchbox_keep', 'unless_flag': 'ch3_lunchbox_pawn_asked', 'requires_held_item': 'ch3_iron_lunchbox'})],
                              spawn_requires_flag='ch3_trade_overheard'),
    'ch3_unsigned_record': dict(name='未署名的記錄', speaker='label', kind=O, prompt='{interact} 翻貨架上的未署名記錄',
                                talks=[('ch3_dispatch_m3', 0)], spawn_requires_flag='m3_available'),
    'ch3_shop_radio': dict(name='店內的通訊器', speaker='label', kind=O, prompt='{interact} 接店內的通訊', talks=[('ch3_dispatch_call', 0)]),
    'ch3_control_box': dict(name='貨梯控制箱', speaker='label', kind=O, prompt='{interact} 看貨梯控制箱', talks=[('ch3_dispatch_control_box', 0)]),
    'ch3_water_gauge': dict(name='集水槽水尺', speaker='label', kind=O, prompt='{interact} 看集水槽的水尺', talks=[('ch3_dispatch_gauge', 0)]),
    'ch3_outer_ladder': dict(name='廣場外梯', speaker='label', kind=O, prompt='{interact} 放下通往泵室的外梯', talks=[('ch3_dispatch_ladder', 0)]),
    'ch3_drain_wheel': dict(name='排水輪', speaker='label', kind=O, prompt='{interact} 轉動排水輪', talks=[('ch3_dispatch_wheel', 0)]),
    'ch3_branch_panel': dict(name='泵室配電盤', speaker='label', kind=O, prompt='{interact} 打開泵室配電盤', talks=[('ch3_dispatch_panel', 0)]),
    'ch3_notice_terminal': dict(name='公共通知終端', speaker='label', kind=O, prompt='{interact} 看公共通知', talks=[('ch3_dispatch_notice', 0)]),
    'ch3_zhi': dict(name='芷姐', speaker='zhi', rig='zhi', loop='read_note', facing=-1, prompt='{interact} 和芷姐說話',
                    talks=[('ch3_dispatch_zhi', 0)], spawn_unless_flag='ch3_meal_cart'),
    # 送午飯時陪凜走工作廊（NE-588）：凜走近門邊、看不到櫃檯時才換過來，送完也留在走廊。
    'ch3_zhi_round': dict(name='芷姐', speaker='zhi', rig='zhi', loop='glance', facing=1, prompt='{interact} 和芷姐說話',
                          talks=[('ch3_dispatch_zhi', 0)], spawn_requires_flag='ch3_meal_cart'),
    'ch3_public_report': dict(name='公開報表', speaker='label', kind=O, prompt='{interact} 看桌上的公開報表', talks=[('ch3_dispatch_report', 0)]),
    'ch3_lunch_plate': dict(name='桌上的飯菜', speaker='label', kind=O, prompt='{interact} 看桌上的飯菜', talks=[('ch3_dispatch_lunch_plate', 0)]),
    'ch3_deposit_drawer': dict(name='寄存櫃', speaker='label', kind=O, prompt='{interact} 打開寄存櫃', talks=[('ch3_dispatch_drawer', 0)]),
    'ch3_scanner_gate': dict(name='門禁閘', speaker='label', kind=O, prompt='{interact} 掃夾層證', talks=[('ch3_dispatch_gate', 0)]),
    'ch3_gatekeeper': dict(name='守門人', speaker='janus', rig='janus', pose='sit', loop='glance', facing=1, prompt='{interact} 看看守門人',
                           pose_before_flag='ch3_janus_aftercare_done', pose_before='idle',  # 停機後先站在櫃檯旁，凜扶他坐下才坐到凳子上
                           talks=[('ch3_dispatch_gatekeeper', 0),
                                  ('ch3_t_lunchbox_after', 0, 0, {'requires_flag': 'ch3_lunchbox_returned', 'after_scene': 'ch3_t_c12_meal', 'once': True})],
                           spawn_requires_flag='ch3_janus_disabled',
                           # 凜把芷姐留的那碗粥放到他手上之後，他一直捧著（NE-588）。
                           hand_rests_flag='ch3_jia_fed', hand_rests=[
                               dict(hand='front', at=[8.2, -27.5], angle=-0.25, texture='res://art/minigames/meal_round/bowl_full.png', grip=[34, 36], texture_scale=0.074),
                               dict(hand='back', at=[10.2, -28], angle=-0.5)], hand_rests_loop='look_down'),
    'ch3_light_spot': dict(name='地上的光斑', speaker='label', kind=O, prompt='{interact} 停在光裡', talks=[('ch3_dispatch_light', 0)]),
    'ch3_telescope': dict(name='觀景框', speaker='label', kind=O, prompt='{interact} 從觀景框看遠處', talks=[('ch3_dispatch_telescope', 0)]),
    'ch3_lin': dict(name='林小姐', speaker='lin', rig='lin', loop='read_note', facing=-1, prompt='{interact} 和林小姐說話',
                    talks=[('ch3_dispatch_lin', 0)]),
    'ch3_window_morning': dict(name='A 晨窗', speaker='label', kind=O, prompt='{interact} 量 A 晨窗', talks=[('ch3_dispatch_room_morning', 0)]),
    'ch3_window_quiet': dict(name='B 靜窗', speaker='label', kind=O, prompt='{interact} 量 B 靜窗', talks=[('ch3_dispatch_room_quiet', 0)]),
    'ch3_window_late': dict(name='C 晚窗', speaker='label', kind=O, prompt='{interact} 量 C 晚窗', talks=[('ch3_dispatch_room_late', 0)]),
    'ch3_petition_box': dict(name='公文取件格', speaker='label', kind=O, prompt='{interact} 拿異議的收件回執', talks=[('ch3_dispatch_petition', 0)]),
    'ch3_waiting_bench': dict(name='等候臺', speaker='label', kind=O, prompt='{interact} 在等候臺停一下', talks=[('ch3_dispatch_bench', 0)]),
    'ch3_plaza_nurse': dict(name='早班護理員', speaker='shift_nurse', rig='nurse', loop='glance', facing=-1, prompt='{interact} 和早班護理員說話',
                            talks=[('ch3_dispatch_plaza_nurse', 0), ('ch3_dispatch_plaza_nurse_again', 1)]),
    'ch3_plaza_notice': dict(name='廣場公告欄', speaker='label', kind=O, prompt='{interact} 看廣場公告欄', talks=[('ch3_dispatch_plaza_notice', 0)]),
    'ch3_pump_locker': dict(name='值班櫃', speaker='label', kind=O, prompt='{interact} 看值班櫃上的紙', talks=[('ch3_dispatch_pump_locker', 0)]),
    'ch3_clinic_cups': dict(name='舊備品櫃', speaker='label', kind=O, prompt='{interact} 打開舊備品櫃', talks=[('ch3_dispatch_clinic_cups', 0)]),
    'ch3_lost_badge': dict(name='卡在欄杆邊的識別證', speaker='label', kind=O, prompt='{interact} 撿起識別證', talks=[('ch3_dispatch_lost_badge', 0)],
                           spawn_requires_flag='sq9_badge_asked', spawn_unless_flag='sq9_badge_found'),
    'ch3_waiter': dict(name='候診的人', speaker='clinic_waiter', rig='resident', loop='glance', facing=1, prompt='', talks=[],
                       bystander=True, spawn_unless_flag='ch3_janus_disabled'),
    'ch3_waiter_b': dict(name='旁邊的候診人', speaker='clinic_waiter_b', rig='resident', loop='yawn', facing=-1, prompt='', talks=[],
                         bystander=True, start_phase=1.7, spawn_unless_flag='ch3_janus_disabled'),
    'ch3_jia_lunchbox': dict(name='櫃子上的便當盒', speaker='label', kind=O, prompt='{interact} 拿櫃子上的便當盒', talks=[('ch3_dispatch_jia_lunchbox', 0)],
                             spawn_unless_flag='ch3_lunchbox_taken'),
    'ch3_jia_note': dict(name='牆上的小抄', speaker='label', kind=O, prompt='{interact} 拿下牆上的紙條', talks=[('ch3_dispatch_jia_note', 0)], spawn_unless_flag='ch3_608_note_taken'),
    'ch3_jia_roster': dict(name='守門人的作息表', speaker='label', kind=O, prompt='{interact} 看牆上的作息表', talks=[('ch3_dispatch_jia_roster', 0)]),
    'ch3_office_vent': dict(name='空調維修口', speaker='label', kind=O, prompt='{interact} 看維修口的工作單', talks=[('ch3_dispatch_office_vent', 0)]),
}

# ---------------------------------------------------------------------------
# 出入口：字元 -> 設定（欄位同第一章）。目標區域留空＝鎖死的門。
# ---------------------------------------------------------------------------
PORTALS = {
    # 當舖
    'F': dict(id='pawn_front', to=AREA('plaza'), target='plaza_street', mode=0, prompt='{interact} 出門去廣場貨梯', style='door', w=32, h=68,
              requires='ch3_departure_done', locked='跟老K說一聲再出門。'),
    'K': dict(id='pawn_basement', to='', target='', mode=0, prompt='{interact} 地下室', locked='地下室的門鎖著，老K說裡面在漏水。', style='hidden', w=32, h=48),
    # 廣場貨梯
    'h': dict(id='plaza_street', to=AREA('pawnshop'), target='pawn_front', mode=0, prompt='{interact} 回當舖', style='door'),
    'Ⅰ': dict(id='plaza_pump', to=AREA('pump'), target='pump_plaza', mode=0, prompt='{interact} 走下路到泵室', style='road', w=28, h=44),
    'L': dict(id='plaza_lift', to=AREA('mezzanine'), target='mezz_lift', mode=0, prompt='{interact} 搭貨梯上夾層', style='hidden', w=32, h=56,
              requires='ch3_freight_ready', locked='先到泵室把水排掉。'),
    'Ⅴ': dict(id='plaza_ladder', to=AREA('pump'), target='pump_ladder', mode=0, prompt='{interact} 走外梯到泵室上橋', style='hidden', w=24, h=56,
              requires='ch3_outer_ladder_down', locked='外梯還收著，先接通貨梯。'),
    # 泵室
    'Ⅱ': dict(id='pump_plaza', to=AREA('plaza'), target='plaza_pump', mode=0, prompt='{interact} 回廣場', style='road', w=28, h=44),
    'Ⅵ': dict(id='pump_ladder', to=AREA('plaza'), target='plaza_ladder', mode=0, prompt='{interact} 走外梯回廣場貨梯', style='door',
              requires='ch3_outer_ladder_down', locked='外梯要從廣場控制箱旁放下。'),
    # 夾層通道
    'Ⅲ': dict(id='mezz_lift', to=AREA('plaza'), target='plaza_lift', mode=0, prompt='{interact} 搭貨梯回廣場', style='door', w=32, h=56),
    'Ⅳ': dict(id='mezz_clinic', to=AREA('clinic'), target='clinic_mezz', mode=0, prompt='{interact} 進夾層診所', style='door'),
    'Ⅶ': dict(id='mezz_care', to=AREA('gate_hall'), target='gate_care', mode=0, prompt='{interact} 走護理通道外段到門禁大廳', style='door',
              requires='ch3_care_passage_open', locked='護理通道的外門從門禁大廳那一側鎖著。'),
    # 夾層診所
    'm': dict(id='clinic_mezz', to=AREA('mezzanine'), target='mezz_clinic', mode=0, prompt='{interact} 回夾層通道', style='door'),
    'ⅰ': dict(id='clinic_gate', to=AREA('gate_hall'), target='gate_clinic', mode=0, prompt='{interact} 去門禁大廳', style='door',
              requires='ch3_report_reconciled', locked='先幫芷姐把午飯送完。'),
    # 門禁大廳
    'ⅱ': dict(id='gate_clinic', to=AREA('clinic'), target='clinic_gate', mode=0, prompt='{interact} 回診所櫃檯', style='door'),
    'Ⅷ': dict(id='gate_care', to=AREA('mezzanine'), target='mezz_care', mode=0, prompt='{interact} 走護理通道外段回夾層', style='door',
              requires='ch3_care_passage_open', locked='先讓門禁工作架停下來。'),
    'ⅲ': dict(id='gate_lift', to=AREA('glass_edge'), target='edge_lift', mode=0, prompt='{interact} 搭邊緣電梯上去', style='door', w=32, h=56,
              requires='ch3_janus_aftercare_done', locked='門禁工作架還擋著邊緣電梯，先讓守門人停下來。'),
    # 玻璃邊緣
    'Ⅸ': dict(id='edge_lift', to=AREA('gate_hall'), target='gate_lift', mode=0, prompt='{interact} 搭邊緣電梯下去', style='door', w=32, h=56),
    'ⅳ': dict(id='edge_homes', to='', target='', mode=0, prompt='{interact} 住宅內區', style='door',
              locked='進住宅內區要正式參觀證。'),
    'ⅴ': dict(id='edge_show', to=AREA('showroom'), target='show_edge', mode=0, prompt='{interact} 進晴岸展示接待', style='door'),
    'ⅵ': dict(id='edge_hall', to=AREA('office_hall'), target='hall_edge', mode=0, prompt='{interact} 走候梯迴廊', style='door'),
    # 晴岸樣品房
    'Ⅹ': dict(id='show_edge', to=AREA('glass_edge'), target='edge_show', mode=0, prompt='{interact} 回玻璃邊緣', style='door'),
    'ⅶ': dict(id='show_hall', to=AREA('office_hall'), target='hall_show', mode=0, prompt='{interact} 去候梯迴廊拿回執', style='door',
              requires='ch3_clearwater_tour_done', locked='先到接待桌登記看房。'),
    # 天穹辦公接待廊
    'Ⅺ': dict(id='hall_show', to=AREA('showroom'), target='show_hall', mode=0, prompt='{interact} 回樣品房', style='door'),
    'Ⅻ': dict(id='hall_edge', to=AREA('glass_edge'), target='edge_hall', mode=0, prompt='{interact} 沿候梯迴廊回玻璃邊緣', style='door'),
    'ⅷ': dict(id='hall_office', to='', target='', mode=0, prompt='{interact} 辦公內門', style='door',
              locked='進辦公區要有職員證。'),
}

THEMES = {
    # 區域 -> (地形材質, 立面清單, 室內牆面貼圖, 鏤空機率, 天空, 道具資料夾)
    'pawnshop': ('concrete', ['shopfront', 'brick_block'], 'brick', 0.0, 'sky_haze', ['pawnshop_front', 'pawnshop_kitchen', 'basement_door', 'harbor_street', 'radio_workbench', 'anchor_phone_booth', 'sunlit_district']),
    # 廣場的背景（NE-462 室外背景第二區）：白天小雨的港區廣場自己的立面（公家辦事處、倉庫、騎樓），照公眾攤道的做法。
    'plaza': ('plaza_asphalt', ['plaza_square'], None, 0.0, 'sky_haze', ['harbor_plaza', 'sluice_hall', 'harbor_street']),
    'pump': ('concrete', ['warehouse'], 'hangar_wall', 0.0, 'sky_storm', ['sluice_hall', 'control_room', 'mezzanine']),
    'mezzanine': ('steel_plate', ['facility_wall'], 'maintenance_wall', 0.0, 'sky_storm_steel', ['mezzanine', 'anchor_phone_booth', 'clinic', 'basement_door']),
    'clinic': ('facility_floor', ['facility_wall'], 'hightech_wall', 0.0, 'sky_storm_steel', ['clinic', 'nursing_ward', 'control_room', 'revival_room']),
    'gate_hall': ('facility_floor', ['facility_wall'], 'hightech_wall', 0.0, 'sky_storm_steel', ['gate_hall', 'clinic', 'anchor_phone_booth']),
    # 玻璃邊緣以上是日照區：晴天的天空、玻璃帷幕的牆面，雨只在玻璃外面（關卡 rain=false）。
    'glass_edge': ('facility_floor', ['glass_tower'], None, 0.0, 'sky_blue_clouds', ['sunlit_district', 'clearwater', 'anchor_phone_booth']),
    'showroom': ('facility_floor', ['glass_tower'], 'glass_curtain', 0.0, 'sky_blue_clouds', ['clearwater', 'sunlit_district']),
    'office_hall': ('facility_floor', ['glass_tower'], 'glass_curtain', 0.0, 'sky_blue_clouds', ['tianqiong_corridor', 'accounting_lobby', 'clearwater']),
}

# 劇情接點：進場劇情與機關頻道。
STORY = {
    'pawnshop': dict(home_meals={'ch3_breakfast_heard': False, 'ch3_home_supper_done': False}),   # 早飯、晚飯都補滿生命（NE-683）；桌上那份有紙牌要看，不收
    # 備品櫃拉開（NE-563）：備品室的燈之後一直亮著。
    'mezzanine': dict(intro='ch3_c03_arrive', done={'mezz_storeroom_cabinet': 'ch3_mezz_storeroom_open'}),
    'glass_edge': dict(intro='ch3_c13_arrive'),
    # 守門人戰由戰鬥組製作：門禁裝置停機（拔掉維修插銷）時啟動這個頻道，關卡寫入停機旗標；之後守門人坐回櫃檯（C12）。
    'gate_hall': dict(durable=True, done={'ch3_janus_down': 'ch3_janus_disabled'}),
}

# 本章的敵人（NE-272、NE-271）：字元 -> 敵人資料 id。章節名單與跨章規則見 data/combat/chapter_rosters.json（NE-97）。
ENEMY_CHARS = {'Ж': 'pump_inspector', 'Ш': 'insulation_inspector', 'Ю': 'janus'}
ENEMY_DISPLAY = {'Ж': '抽水巡檢器', 'Ш': '絕緣巡檢器', 'Ю': '守門人'}
# 掛在吊軌下（不站地面）的敵人字元：可通行檢查不要求腳下有地。
HANGING = ('Ш',)

# 戰鬥區（交給戰鬥 Session 配置）：區域 -> [(名稱, x0, x1, 用途)]。這裡只寫進設計資料，敵人由 ENCOUNTERS 放。
COMBAT_ZONES = {
    'pump': [('下槽抽水巡檢器', 18, 36, '短戰，可沿乾燥上橋繞過'), ('下槽絕緣巡檢器', 48, 70, '短戰，可沿乾燥上橋繞過')],
    'mezzanine': [('維修帶雙巡檢器', 40, 56, '可從照護步道繞過，門診不混戰')],
    'gate_hall': [('守門人／JANUS', 18, 62, '頭目戰：只打外部盾架、掃描臂與通訊器，人物是保護區')],
}

# 戰鬥區裡的敵人（NE-272）：區域 -> {戰鬥區名稱: [(欄, 字元) 或 (欄, 字元, 列)]}。每場同屏最多三個、近戰與遠距最多各一；
# 每種第一次出現時左側五格內沒有別種敵人。數量是第三章的正式配置，整批調整改這裡再重跑產生器。
ENCOUNTERS = {
    'pump': {
        '下槽抽水巡檢器': [(28, 'Ж')],                    # 第一次見到地面亮線：只有一台
        # 吊軌掛在上橋底下（第 15 列）、集水槽上方；一台在水裡巡，第一次推電源就看得到水會電人，右岸等下一波（NE-706）。
        '下槽絕緣巡檢器': [(50, 'Ж', 22), (55, 'Ш', 15)],
    },
    'mezzanine': {
        '維修帶雙巡檢器': [(46, 'Ш', 16), (52, 'Ж')],    # 吊軌在照護步道底下；走步道就能繞過
    },
    # 守門人（NE-271）站在櫃檯與柱後短上臺之間；登場劇情（C10）看過、玩家走近才醒，增援由他的通訊器叫來。
    'gate_hall': {
        '守門人／JANUS': [(36, 'Ю')],
    },
}


# ---------------------------------------------------------------------------
# 區域
# ---------------------------------------------------------------------------

def build_pawnshop():
    """H1 當舖與 H2 廚房：早上在櫃台吃早飯出門（C00），傍晚回廚房吃留飯（C22），店內通訊接鷺（C23）。"""
    a = Area('pawnshop', '當舖（週日）', 112, 20, indoor=True)
    kit.pawnshop_shell(a, lot=kit.PAWNSHOP_LOT_DAY, basement_door='basement_door__locked_iron_door_unlit')
    a.prop('pawnshop_front__oil_stain', 45, dx=-3, dy=1)
    a.prop('pawnshop_front__kerosene_can', 45)   # 廚房的爐子燒柴，店裡沒有東西要燒煤油（ST-97）
    kit.dress_pawnshop_lot(a, 'anchor_phone_booth__gutter_downpipe', 'anchor_phone_booth__leaning_bicycle',
                           'sunlit_district__flower_planters', 'anchor_phone_booth__trash_bags')
    a.stand(36, 'ⓜ')
    a.stand(40, 'P')
    a.stand(43, 'K')
    a.stand(50, 'ⓞ')
    a.stand(56, 'V')   # 櫃台照常買補給、典當、改裝：第三章拿到的雷射只有這裡和下一章能改
    a.stand(66, 'Ⓡ')
    a.stand(74, 'F')
    a.stand(90, '㊍')   # 餐桌上那盤「今天的」飯菜（擺設在 pawnshop_shell 第 91 欄）
    a.stand(93, 'Ⓜ')
    a.features = {'landmark': '櫃台與廚房的飯桌（x=50、x=93）：出門前與回家後的兩頓飯'}
    return a


def _build_plaza_v1():
    """H14 廣場貨梯：控制箱與水尺（C01），貨梯接通後叫車廂（C02），外梯捷徑通泵室上橋，高架維修盒是探索獎勵。"""
    a = Area('plaza', '廣場貨梯', 96, 20)
    a.stand(3, 'h')
    a.stand(6, 'P')
    a.prop('harbor_plaza__loudspeaker_pole', 18, dx=4)   # 立在站台柱子與長椅之間，桿子和四個喇叭都看得到（BG-140）
    a.prop('harbor_plaza__plaza_benches', 20)
    a.stand(21, 'Ⓝ')   # 等貨梯的早班護理員（ST-61）
    a.prop('harbor_plaza__notice_board_plaza', 26)
    a.stand(26, 'Ⓧ')   # 廣場公告欄（ST-61）
    a.stand(32, 'Ⓘ')
    a.prop('sluice_hall__water_level_gauge_tower', 34)
    # 貨梯、控制箱與外梯（BG-43）：貨梯車廂就是出入口的樣子，控制箱與車廂的燈跟著通電、可搭乘的進度換色；
    # 外梯放下之前是收在導軌頂端的樣子。
    a.prop('harbor_plaza__lift_control_box', 40, dx=4, react='lift_control_box')
    a.stand(40, 'Ⓗ')
    a.prop('harbor_plaza__freight_lift', 47, dx=3, react='freight_lift')
    a.stand(48, 'L')
    a.stand(56, 'ⓢ')
    a.prop('harbor_plaza__outer_ladder_up', 60, y=16, dx=3, dy=3, support='wall', react='plaza_outer_ladder')
    a.stand(60, 'Ⅴ')
    # 高架維修盒：搭貨梯旁的維修升降台上去（NE-460，在 build_plaza 放）。原本是一塊跳上去的貨架，換成升降台。
    a.platform(73, 77, 14)
    a.hint(74, '維修盒還泡在水裡。', row=13)
    a.stand(75, MAINTENANCE_CREDIT, row=13)
    a.prop('harbor_plaza__queue_barriers', 82)
    a.stand(93, 'Ⅰ')
    for x in (10, 28, 66, 86):
        a.lamp(x, 12)  # 戶外街燈約 4 公尺高（BG-36）
    a.zone(0, 'plaza_day_rain')   # 劇本是白天小雨（STORY_CONSTRAINTS.md 第 90 行），原本是洋紅霓虹的夜配色
    a.features = {'landmark': '貨梯纜輪與導軌（x=48）', 'reward': '高架維修盒（x=75，第 13 列）',
                  'shortcut': '外梯 SC5（x=60）接通後直達泵室上橋'}
    return a


def _build_pump_v1():
    """泵室：乾燥上橋轉排水輪（C02），下槽的乾地配電盤關支路、接主路；下槽兩場短戰都能從上橋繞過，背面工具櫃有一個秘密盒。"""
    a = Area('pump', '集水槽與泵室', 80, 20, indoor=True)
    a.ceiling(1, 78, 6)
    a.combat = True
    a.stand(3, 'Ⅱ')
    a.stand(6, 'P')
    # 乾燥上橋（第 13 列）：從入口跳上，橫跨整座集水槽，到右端接外梯
    a.platform(8, 10, 17)
    a.platform(11, 77, 13)
    a.stand(30, 'Ⓙ', row=12)
    a.stand(50, '☘', row=12)   # 護理員掉的識別證（ST-65，問過她才出現）
    a.prop('sluice_hall__drain_wheel', 29, y=12, dx=11, react='drain_wheel')   # 排水輪在上橋上、互動點旁（BG-44）
    a.prop('sluice_hall__release_console', 24)
    a.prop('sluice_hall__hydraulic_piston', 46)
    a.stand(64, 'Ⓚ')
    a.prop('sluice_hall__branch_panel_closed', 63, y=17, dx=13, support='wall', react='pump_branch_panel')   # 配電盤掛牆，關支路後換成打開的樣子（BG-44）
    a.prop('control_room__cable_bundle_floor', 60)
    a.stand(74, MAINTENANCE_CREDIT)   # 下槽背面工具櫃的維修備料；格位是存檔的 key，不要搬（test_collectibles）
    a.prop('sluice_hall__maintenance_locker', 74, y=19, dx=-9)
    a.prop('mezzanine__drip_basin', 70)
    a.stand(72, 'Ⓨ')   # 值班櫃上的值班表（ST-61）
    a.stand(76, 'Ⅵ', row=12)
    for x in (14, 34, 54, 70):
        a.lamp(x, 8)
    a.zone(0, 'pump_room')
    a.features = {'loop': '乾燥上橋（第 13 列）與下槽成環', 'secret': '下槽背面的工具櫃（x=74）',
                  'landmark': '排水輪（x=30，上橋上）', 'vertical': '上橋與下槽兩層', 'shortcut': '外梯 SC5（x=76）回廣場'}
    return a


def _build_mezzanine_v1():
    """M1 夾層通道：貨梯口、B5 電話亭（可登記復原點）、公共通知終端（C03 可選），往右是診所的公開入口；維修帶一場可繞的短戰。"""
    a = Area('mezzanine', '夾層通道', 80, 20, indoor=True)
    a.ceiling(1, 78, 8)
    a.combat = True
    a.stand(3, 'Ⅲ')
    a.stand(7, 'P')
    a.prop('mezzanine__pipe_manifold', 14, y=19)   # 落地的閥門柱，底座要踩在地板上（BG-124）
    a.prop('common__wall_speaker', 18, y=14, support='wall')   # 走廊的喇叭，底下的牆留給靠著等的人（ST-90）
    a.stand(22, 'C')
    a.stand(32, 'ⓝ')
    a.prop('mezzanine__notice_terminal', 32)   # 公共通知終端（BG-44）
    # 照護步道：維修帶上方的平臺，可以繞過巡檢器
    a.platform(38, 40, 17)
    a.platform(41, 58, 14)
    a.platform(59, 61, 17)
    a.prop('mezzanine__hanging_cables', 48, support='ceiling', ceiling_row=8)
    a.prop('basement_door__fuse_box', 46, y=17, support='wall')   # 維修層還在用的舊電箱，蓋子早就關不上（BG-140）
    a.prop('mezzanine__exhaust_fan', 52, support='ceiling', ceiling_row=8)
    a.stand(66, 'Ⅶ')
    a.prop('clinic__public_rate_poster', 70, y=15, support='wall')
    a.stand(76, 'Ⅳ')
    for x in (12, 31, 46, 64, 74):   # 第 28 欄是升降梯的電箱，它的電線管往上接天花板
        a.lamp(x, 9)
    a.material_zones = [(0, 'mezzanine_steel_plate'), (20, 'steel_plate')]
    a.zone(0, 'transfer')
    a.features = {'loop': '照護步道（第 14 列）與維修帶成環', 'landmark': 'B5 電話亭（x=22）與朝內的診所招牌',
                  'secret': '公共通知終端的父女狀態（x=32，可選）', 'vertical': '維修帶與照護步道兩層',
                  'shortcut': '護理通道外段 SC6（x=66）回門禁大廳'}
    return a


# 沒有要打的東西，槍收著：診所只有最後那面裂開的牆要打，門禁大廳等工作架停下來以後。
UNARMED = {'clinic': {'unarmed': 'true', 'unarmed_to': '1500.0'}, 'gate_hall': {'unarmed': 'true', 'unarmed_after': '&"ch3_janus_disabled"'}}


def build_clinic():
    """M5a 公開櫃檯與閱覽桌、M5b 核閱工作廊：芷姐（C04）、公開報表（C05）、送午飯（C05～C08，NE-588）、寄存櫃（C09）。"""
    a = Area('clinic', '夾層診所', 104, 20, indoor=True)
    a.ceiling(1, 102, 10)
    a.stand(3, 'm')
    a.stand(6, 'P')
    a.prop('clinic__fern_pot', 9)
    a.prop('clinic__report_cabinet', 13, dx=2)   # 第 12 欄是柱子
    a.prop('clinic__lunchbox', 13, dx=2, dy=-57, support='prop', support_id='clinic__report_cabinet', support_x=13, react='lunchbox_taken')
    a.stand(13, '⚒')   # 櫃子上的便當盒（NE-608）
    a.prop('clinic__water_dispenser', 15, dx=2)
    a.prop('clinic__waiting_chairs', 18)
    a.stand(16, '⚐')
    a.stand(20, '⚑')
    a.trigger(11, 'ch3_608_overheard_noon')
    a.prop('common__register_note', 30, y=16, support='wall', react='gate_note_taken')   # 守門人的小抄，撿走就沒有了（NE-608）
    a.stand(30, '⚓')
    a.stand(24, 'ⓩ')
    a.prop('clinic__reception_window', 26)
    a.prop('clinic__queue_number_display', 22, y=12, support='wall')
    a.stand(34, 'ⓟ')
    a.prop('clinic__reading_desk', 36, dx=2)   # 閱覽桌：桌上攤著公開報表（BG-45）
    # 復原設備是全診所最新的東西（BG-140）：控制台與監視器都還開著，旁邊沒有給人坐的地方。工作廊的牆留給遞餐窗，移到這一側。
    a.prop('revival_room__vitals_monitor', 39, dx=11)   # 和控制台併成一組，不擋在掛號窗口前面（BG-140）
    a.prop('control_room__whiteboard_notes', 40, y=14, support='wall')
    a.prop('revival_room__restore_control_panel', 41, dx=6)
    # 核閱工作廊：內側回門（x=47）是一道門閂門（NE-456），從工作廊那一側閂著。第一次過去要踩矮台上到
    # 天花板下的窗前維修道、從門頂越過；到了工作廊拉開門閂，之後在櫃檯和工作廊之間來回就是平地近路。
    # 維修道正對著雨窗：診所裡只有這裡看得到外面的雨。
    a.platform(43, 45, 17)
    a.platform(46, 52, 14)
    a.grid.put(47, 14, '.')
    a.put(47, 19, LATCH_DOOR)
    a.prop('nursing_ward__rain_window_wide', 49, y=13, dy=2, support='wall')   # 窗頂貼著天花板、窗台在維修道後面
    # 遞餐窗、推車與燈由 data/meal_round/clinic.json 擺（NE-588）；寄存櫃佔掉其中一扇窗的位置。
    a.stand(49, 'ⓔ')
    a.stand(75, 'ⓓ')
    a.prop('nursing_ward__bedside_locker', 75)
    a.stand(92, 'ⅰ')
    # 往門禁大廳的門右邊：一面有裂縫的隔牆，後面是舊的備品間（NE-419）。不擋主線，打破才看得到。
    # 隔牆整面從地板接到天花板、3 格寬（第 95～97 欄，NE-458），讀起來是封住備品間的牆；備品間在第 98～102 欄。
    a.put(96, 19, TALL_SECRET_WALL)
    a.prop('nursing_ward__bedside_locker', 99)
    # 故事小擺設（畫面線 BG-80，scene_props/common；位置照 tools/scenarios/story_props_scenario.gd 的 PLACEMENTS）
    a.prop('common__numbered_thermos_cups', 99, dx=5.5, dy=-23, ground=True, support='prop',
           support_id='nursing_ward__bedside_locker', support_x=99, support_dy=10)
    a.stand(101, 'q')
    a.stand(99, 'Ⓩ')   # 備品間的舊備品櫃（ST-61）
    for x in (10, 22, 39, 56, 72, 88, 100):   # 第 39 欄照著白板與復原設備，原本掛在柱子上、照不到
        a.lamp(x, 11)
    a.fixed_lamps({(39, 11): 'tube_batten'}, glow=0.6, energy=0.8, existing=True)
    a.zone(0, 'clinic_ward')
    a.features = {'loop': '公開櫃檯與核閱工作廊之間的內側回門（x=47，門閂門）：先從窗前維修道越過，拉開門閂後是平地近路',
                  'vertical': '地面與窗前維修道（第 14 列）兩層', 'landmark': '芷姐的公開櫃檯（x=24）',
                  'secret': '往門禁大廳的門右邊，裂縫隔牆後的備品間（x=97～102）；寄存櫃第三個抽屜的錄音（x=75，可選）'}
    return a


def build_gate_hall():
    """M5c 門禁大廳：B6 安全前室、門禁閘（C10）、守門人戰區、扶守門人坐回櫃檯（C12）、SC6 護理通道與邊緣電梯。"""
    a = Area('gate_hall', '門禁大廳', 72, 20, indoor=True)
    a.ceiling(1, 70, 8)
    a.combat = True
    a.stand(3, 'ⅱ')
    a.stand(6, 'P')
    a.stand(10, 'C')
    # 門禁大廳自己的東西（BG-39）：排隊的紅龍柱引到門禁閘，閘後是檢查桌與換證機；守門人的櫃台後面是崗亭。
    # 崗亭放在右側平台後面，不擋守門人站的位置。
    a.prop('gate_hall__work_schedule', 7, y=15, support='wall')   # 作息表（NE-608）
    a.stand(7, '⚔')
    a.prop('gate_hall__queue_stanchions', 12)
    a.prop('gate_hall__scanner_gate', 17)
    a.stand(18, 'Ⓖ')
    a.prop('gate_hall__pass_kiosk', 21)
    a.prop('gate_hall__inspection_table', 23)
    a.prop('gate_hall__notice_board', 26, y=16, dy=8, support='wall')   # 第 24 欄是柱子
    a.prop('clinic__gatekeeper_desk', 30)
    a.prop('gate_hall__desk_stool', 32, dx=3)   # 守門人停機後坐的凳子（ST-21 C12）：坐姿的骨盆落在凳面上，不坐在空中
    a.stand(32, 'ⓙ')
    a.prop('gate_hall__guard_booth', 52, dx=6)   # 門在第 58 欄，崗亭守在它左邊（BG-124）
    a.prop('gate_hall__waiting_bench', 61)
    # 柱後的短上臺：繞盾架的側路
    a.platform(40, 42, 17)
    a.platform(43, 50, 15)
    a.prop('gate_hall__camera_mast', 56, y=11, support='wall')
    a.stand(58, 'Ⅷ')
    a.stand(68, 'ⅲ')
    # 門禁大廳的天花燈（NE-462）：設施的燈風格有四成是壞的，五盞壞了兩盞、剩下的是昏暗的款式，大廳整片黑。
    # 大廳是有人值班的地方，燈具寫明（日光燈與燈板），不會是壞的。
    a.fixed_lamps({(12, 9): 'led_panel', (26, 9): 'tube_batten', (40, 9): 'led_panel', (54, 9): 'tube_batten', (64, 9): 'led_panel'})
    a.zone(0, 'facility')
    a.features = {'loop': '柱後的短上臺（x=43～50）繞到盾架背面', 'landmark': '守門人的櫃檯（x=30）',
                  'secret': 'B6 安全前室的電話亭（x=10）', 'vertical': '大廳與短上臺', 'shortcut': '護理通道外段 SC6（x=58）回夾層'}
    return a


# 玻璃邊緣中段的吊掛步道（NE-708）：第 40～99 欄底下是雲，掉下去就死。後面的門都往右移這麼多欄。
WALK = 60
SKYWALK_PIERS = ((56, 61), (77, 82))
# 每一片玻璃橋面 (起、迄、列)：第一段沒有風，第二段頂著風走，第三段風向會換。
SKYWALK_DECKS = ((43, 46, 20), (50, 52, 20), (65, 67, 19), (71, 73, 20), (86, 88, 19), (92, 95, 20))


def _skywalk(a):
    """玻璃帷幕樓之間的吊掛步道：兩座橋墩、三段斷掉的玻璃橋面，鋼索吊在橋墩的桅杆上。每段兩頭都有電話亭，走近就自動備份。"""
    a.grid.fill(40, 39 + WALK, 20, 23, '.')
    for x0, x1 in SKYWALK_PIERS:
        a.grid.fill(x0, x1, 20, 23, '#')
    for x0, x1, y in SKYWALK_DECKS:
        a.platform(x0, x1, y, 'glass_walk', '吊在桅杆上的玻璃橋面，中間斷了幾片')
    for x in (57, 78, 41 + WALK):
        a.stand(x, 'C')


def build_glass_edge():
    """S1 玻璃邊緣：第一次看見陽光（C13）、地上的光斑、觀景框的白傘遠景（C14）、住宅內區的門（關著）、展示接待與候梯迴廊。"""
    a = Area('glass_edge', '玻璃邊緣', 72 + WALK, 20)
    a.stand(3, 'Ⅸ')
    a.stand(6, 'P')
    a.stand(12, 'C')
    a.stand(20, 'Ⓟ')
    a.prop('sun_patch', 18, dx=12)                          # 地上的光斑：一道真的會照亮人的日光（BG-45）
    a.stand(30, 'Ⓠ')
    a.prop('sunlit_district__viewing_frame', 29, dx=12)     # 觀景框（BG-45）
    a.prop('sunlit_district__street_tree_planter', 24)
    a.prop('sunlit_district__flower_planters', 36)
    a.stand(44 + WALK, 'ⅳ')
    a.prop('sunlit_district__white_bench', 51 + WALK, dx=7)
    a.prop('sunlit_district__street_clock', 42 + WALK)
    a.stand(60 + WALK, 'ⅴ')
    a.stand(68 + WALK, 'ⅵ')
    _skywalk(a)
    for x in (16, 38, 66 + WALK):
        a.lamp(x, 7)
    a.zone(0, 'sunlit_edge')
    # 主光（BG-67）：立面上方偏左的午後太陽，光柱往右下斜照到地上的光斑一帶。其他區段照這份當樣板。
    # 天空、五座塔和兩排雲是照這裡畫的（NE-708）；太陽在步道左邊，進場短片一路看著同一顆（NE-638）。
    tower = lambda name, x, bottom, scroll, shrink, width, tint: ('glass_edge_tower_' + name, {
        'landmark': 'true', 'landmark_x': x, 'bottom_y': bottom, 'scroll_scale': scroll, 'texture_scale': shrink, 'source_width': width, 'tint': f'Color({tint}, 1)'})
    bank = lambda name, bottom, scroll, drift, tint: ('glass_edge_bank_' + name, {
        'bottom_y': bottom, 'scroll_scale': scroll, 'texture_scale': 4, 'source_width': 2560, 'drift': drift, 'tint': f'Color({tint}, 1)'})
    a.open_sky = [
        ('glass_edge_sky', {'landmark_x': 51.0, 'bottom_y': 290.7, 'scroll_scale': 0.03, 'texture_scale': 3, 'source_width': 2048, 'tint': 'Color(1.02, 1.12, 1.3, 1)'}),
        tower('mast', 250.0, 232.0, 0.05, 8, 180, '1.2, 1.16, 1.2'),
        tower('lean', 150.0, 238.0, 0.09, 6, 276, '1.1, 1.14, 1.26'),
        tower('twin', 372.0, 240.0, 0.12, 5, 240, '1.05, 1.14, 1.34'),
        bank('mid', 280.0, 0.15, 0.8, '1.06, 1.14, 1.3'),
        tower('cooling', 540.0, 252.0, 0.2, 4, 224, '1.02, 1.12, 1.34'),
        tower('slender', 262.0, 262.0, 0.24, 4, 284, '1.0, 1.12, 1.34'),
        bank('near', 306.0, 0.3, 1.6, '1.02, 1.14, 1.36')]
    a.map_extra = {'fixture_tint': [1.0, 0.76, 0.55], 'key_light': {
        'x': 17, 'y': 12, 'color': [1.0, 0.68, 0.4], 'energy': 0.8, 'light_radius': 700,
        'halo_radius': 320, 'halo_alpha': 0.16, 'front_wash': 0.08,
        'shafts': {'count': 6, 'angle': 34, 'length': 360, 'width': 30, 'spread': 300},
        'occlusion': [0.12, 0.88], 'period': 48},
        # 近前景（BG-68）：走道外緣的花台、矮籬與玫瑰叢（只露出小腿高），上緣垂下的枝葉與燈籠串。
        # 地面剖面（BG-72）：走道下方往下變暗，看得到橋面樑、基樁與管線。
        'ground_section': {'start': 14, 'fade': 0.7, 'piles': [56, 104], 'pipes': 0.5},
        # 中景（BG-69、BG-71）：靠牆的回收桶、行道樹花台、咖啡棚、販賣機、貨箱、管線、油桶（深色為主），由 Midground 依規則排位置。
        'midground': {'pieces': ['sunlit_district__street_tree_planter', 'sunlit_district__cafe_awning_set', 'vending_machine'], 'at': [['sunlit_district__cafe_awning_set', 46.3 + WALK], ['vending_machine', 56.4 + WALK], ['sunlit_district__street_tree_planter', 62.6 + WALK]], 'spacing': [50, 120], 'from': 2, 'to': 70 + WALK},
        'near_foreground': [
            *({'anchor': 'bottom', 'base': ['planter_edge'], 'pieces': ['rose_bush', 'planters'], 'rise': 14, 'spacing': [30, 120], 'scale': [0.6, 1.15], 'from': x0, 'to': x1} for x0, x1 in ((0, 39), (40 + WALK, 72 + WALK))),
            {'anchor': 'top', 'pieces': ['foliage'], 'above': 175, 'spacing': [40, 120], 'from': 4, 'to': 22},
            *({'anchor': 'top', 'pieces': ['lanterns'], 'above': 175, 'spacing': [110, 260], 'from': x0, 'to': x1} for x0, x1 in ((24, 38), (42 + WALK, 72 + WALK)))]}
    # 四扇玻璃門開在正常大小的玻璃帷幕樓上（BG-143）：邊緣電梯、住宅內區、展示接待與候梯迴廊各在自己的樓裡，中間照舊露出遠處的樓。
    # 第 16～40 欄只有一道到腰的矮牆（BG-124）：第一次看見陽光的地方，後面是整片天空與天際線。
    a.buildings = [(0, 'street_glass', '0110', [], '0100'), (16, 'street_parapet', '000000', [], '000000'), (40, 'street_open', '0' * (WALK // 4), [], '0' * (WALK // 4)), (40 + WALK, 'street_glass', '1010', [], '0100'), (56 + WALK, 'street_glass', '1010', [], '0100')]
    a.features = {'landmark': '地上的光斑（x=20）與觀景框（x=30）', 'secret': '觀景框的塔頂花園遠景（可選）'}
    return a


def build_showroom():
    """S2 晴岸樣品房：林小姐的接待桌（C15、C17），三扇展示窗 A 晨、B 靜、C 晚（C16），往候梯迴廊取回執。"""
    a = Area('showroom', '晴岸樣品房', 80, 20, indoor=True)
    a.ceiling(1, 78, 8)
    a.stand(3, 'Ⅹ')
    a.stand(6, 'P')
    a.prop('clearwater__brochure_rack', 10)
    a.stand(16, 'ⓛ')
    a.prop('clearwater__reception_desk', 18)
    a.prop('clearwater__tall_floor_plant', 24)
    a.stand(32, 'Ⓐ')
    a.prop('clearwater__window_chair', 35)
    a.prop('clearwater__sun_chart_notes', 32, y=16, support='wall')   # 站著看得到的高度
    a.stand(46, 'Ⓑ')
    a.prop('clearwater__model_bed', 39, dx=6)   # 靜窗這一間是臥室：床、白簾和放雨聲的機器（BG-124）
    a.prop('clearwater__white_curtains', 45, y=16, support='wall')   # 掛到人的高度，不在燈底下曝成一片白
    a.prop('clearwater__rain_sound_machine', 50, y=19)   # 頭上有矮台：寫明站在地板上
    # 靜窗與晚窗之間是樣品屋的內門（門閂門，NE-456），從晚窗那一側閂著；看房只要一扇窗，晚窗是可選的。
    # 想看晚窗就踩矮台上到遮陽簾的維修道，從門頂越過；看完晚窗拉開門閂，回接待桌是平地。
    a.platform(49, 51, 17)
    a.platform(52, 58, 14)
    a.grid.put(53, 14, '.')
    a.put(53, 19, LATCH_DOOR)
    a.stand(60, 'Ⓤ')
    a.prop('clearwater__sill_with_coin', 60, y=19, support='wall', react='showroom_late_shade')  # 整扇窗連著下面的牆，底邊在地板
    a.prop('clearwater__plain_wall_clock', 57, y=12, support='wall')
    a.prop('sunlit_district__glass_balcony', 65)   # 照原尺寸搭的樣品陽台（BG-124）：門比人高、椅面到膝蓋（BG-155）
    a.stand(76, 'ⅶ')
    for x in (12, 34, 42, 61, 73):
        a.lamp(x, 9)
    a.zone(0, 'showroom_day')
    a.zone(42, 'showroom_quiet', blend=6)
    a.zone(55, 'showroom_day', blend=6)
    a.features = {'loop': '三間樣品房圍著接待桌（x=16～62）；靜窗與晚窗之間的內門（x=53，門閂門）先從遮陽簾維修道越過，拉開後回接待桌是平地',
                  'vertical': '地面與遮陽簾維修道（第 14 列）兩層', 'landmark': '接待桌（x=18）', 'secret': '三扇窗的完整比較（可選）'}
    return a


def build_office_hall():
    """S3 天穹辦公接待廊：公文取件格（C18）、等候臺（C19、C20），辦公內門關著，候梯迴廊接回玻璃邊緣。"""
    a = Area('office_hall', '天穹辦公接待廊', 64, 20, indoor=True)
    a.ceiling(1, 62, 8)
    FLOOR_ROW = 19  # 地面擺設寫明站在地板上：維修廊在頭上，「站在地上」會被算成站在維修廊上
    a.stand(3, 'Ⅺ')
    a.stand(6, 'P')
    a.stand(14, 'ⓧ')
    a.prop('tianqiong_corridor__petition_box', 13, y=FLOOR_ROW)   # 公文取件格（BG-45）
    a.stand(28, 'Ⓦ')
    # 擺設改用天穹接待廊這一包（BG-40）：過場舞台用的就是這個地方的背景，可走的關卡要是同一個樣子。
    # 等候臺是走廊長凳；辦公內門旁是會議室的玻璃牆，直接裁自過場那張畫（BG-150）；牆上是巨幅畫像與燈條。
    a.prop('tianqiong_corridor__portrait_frame', 21, y=12, support='wall')
    a.prop('tianqiong_corridor__sleek_bench', 26, y=FLOOR_ROW)
    a.stand(36, 'ⅷ')
    a.prop('tianqiong_corridor__frosted_partition', 38, y=FLOOR_ROW)
    # 牆面燈條拿掉（NE-462）：橫跨柱子、亮成一條過曝的白線；這一廊的天花燈已經夠亮。
    a.prop('tianqiong_corridor__cloud_sculpture', 46, y=FLOOR_ROW)
    a.prop('tianqiong_corridor__modern_planter', 51, y=FLOOR_ROW)
    a.prop('tianqiong_corridor__water_cooler', 56, y=FLOOR_ROW)
    a.stand(60, 'Ⅻ')
    # 空調維修廊（NE-419）：迴廊右段踩矮台上到天花板下的維修廊，往左走過等候臺上方，盡頭有一包信用點
    # （從地面看得到，要繞上去才拿得到），再從左端落回取件格旁。玻璃邊緣是光影樣板，平台改放在這裡。
    a.platform(48, 52, 17)
    a.platform(16, 46, 14)
    # 門閂門（玩法線 NE-430 的示範）：第 32 欄一道 6 格高的門，門頂穿過維修廊（那一格空出來）；
    # 左端多一排踏板接上維修廊，從上面繞到門閂那一側拉開，回程就是近路。
    a.platform(11, 13, 17)
    a.grid.put(32, 14, '.')
    a.put(32, 19, LATCH_DOOR)
    # 故事小擺設（畫面線 BG-80，scene_props/common；位置照 tools/scenarios/story_props_scenario.gd 的 PLACEMENTS）
    a.prop('common__ac_service_hatch', 24, y=12, support='wall')
    a.stand(18, 'q', row=13)
    a.stand(24, 'Ⓥ', row=13)   # 維修廊的空調維修口（ST-61）
    # 接待廊的燈（NE-462）：原本有兩盞是保全用的投光燈，斜斜一大片光掃過玻璃牆（泛光太強，接待廊也不會用投光燈）；
    # 四盞都寫明是天花燈板。
    a.fixed_lamps({(x, 9): 'led_panel' for x in (10, 24, 40, 54)})
    a.zone(0, 'reception_white')
    a.features = {'landmark': '辦公內門與等候臺（x=28～36）', 'vertical': '迴廊地面與天花板下的空調維修廊兩層',
                  'secret': '維修廊左端的信用點（x=18，從右段的矮台繞上去）', 'loop': '維修廊從右段上去、左端落回取件格旁'}
    return a


# NE-300：廣場、泵室與夾層改成看得出上下關係的立體交通（data/levels/ch3_layout_v2.json）。
# 原內容整批下移 16 格，保留內容 ID 與舊檔格位映射；新的維修豎井和貨梯同一個條件（ch3_freight_ready）。
LAYOUT_DY = 16
# 泵室的集水槽範圍（欄，含頭尾；NE-459）。
SUMP_X0, SUMP_X1 = 40, 61
SUMP_BANK = 6   # 兩邊斜坡各幾欄，和 data/area_films/ch3_pump.json 的 bank 一致


def build_plaza():
    a = kit._v2_area(_build_plaza_v1())
    a.backdrop = [("far_skyline", 0.12, 300.0, 2560), ("mid_buildings", 0.26, 320.0, 2560)]   # 不要近處的電線桿剪影（NE-462）
    a.daytime = True
    # 維修升降台（NE-460，升降梯第一次出現）：廣場沒有敵人，站上去就會帶你上去，頂端跨一步到維修盒的平台。
    # 升降台停在底端時和地面齊平，台底下是兩格深的空槽（第 69～71 欄）：從地面走過去就只踩在台上，才帶得走人；
    # 台面底下若是實心，腳下踩的是那塊實心，升降台會自己升上去。台在上面時槽是空的，掉進去跳得出來。
    a.clear(69, 71, 36, 37)
    a.put(70, 35, MAINTENANCE_LIFT)
    # 公告欄旁的路燈往右移兩格，桿子不壓在公告上（BG-140）。
    a.grid.put(28, 28, '.')
    a.lamp(30, 28)
    # 路線檢查不會模擬升降梯：把升降台整段行程宣告成「升降梯在動時站得上去」的支撐。
    a.route_platform('maintenance_lift', (69, 71, 29, 35), mechanism='plaza_maintenance_lift')
    # 回當舖的貨梯門開在一棟正常大小的水泥機房上（BG-143）：原本門框立在遠處的樓前面，後面沒有牆。
    # 廣場三面都換成正常大小（BG-124）：左邊的海堤矮牆讓出天際線，中間是貨梯的機房，收起來的外梯掛在泵房的屋頂邊，右邊是出廣場的樓。
    a.buildings = [(0, 'street_dock', '32', ['01'], '01'), (8, 'street_wall', '11011101', [], '00000000'), (40, 'street_dock', '4232', ['1021'], '0100'),
                   (56, 'street_dock', '242', [], '001'), (68, 'street_wall', '1101', [], '0000'), (84, 'street_tower', '343', ['320'], '010')]
    a.features.update(vertical='廣場地面、纜輪維修道與高處三層', reward='纜輪上方第 15 列信用點：空中再躍',
                      loop='纜輪維修道從左側踏台上去、越過貨梯後落到高架維修盒')
    return a


def build_pump():
    a = kit._v2_area(_build_pump_v1())
    a.trigger(7, "ch3_b_c02_upper_route")
    a.put(37, 35, DECOY_RADIO)   # 誘餌收音機（NE-406）：引開下槽的巡檢，再從上橋繞過
    # 第三章的維修切割光束（玩法線 NE-433）：上橋的維修推車，乾的那一層，排水前就拿得到。字元只在這裡用（MAP_GLYPHS.md）。
    kit.RES['⚘'] = 'res://data/story_items/ch3_blue_slippers.tres'
    kit.RES['⥤'] = 'res://data/weapon_grants/ch3_laser.tres'
    a.put(40, 28, '⥤')
    # 排水輪與油壓柱的電從這裡出來（BG-140）——泵室的總配電盤，指示燈還亮著，
    # 有一扇門被拆走、線是後來補接的；旁邊地上那束電纜就是從它底下拉出去的。錶燈自己照亮盤面，不另外裝燈。
    a.prop('sluice_hall__main_switchboard', 61, y=15, dx=5)   # 維修門與豎井之間（BG-144：管線廊縮短，後半段的空走廊封掉了）
    # 故事小擺設（畫面線 BG-80，scene_props/common；位置照 tools/scenarios/story_props_scenario.gd 的 PLACEMENTS）
    a.prop('common__taped_duty_roster', 74, y=35, dx=2, dy=-40, support='prop',
           support_id='sluice_hall__maintenance_locker', support_x=74, support_dy=17)
    # 卡在上橋欄杆邊的識別證（畫面線 BG-81）：問過護理員（sq9_badge_asked）才出現，撿起（sq9_badge_found）就不見。
    a.prop('common__staff_badge', 50, y=28, dx=4, dy=0, support='wall', react='staff_badge_found')
    # 集水槽（NE-459，劇本 C02 第 137～145 行）：下槽中段挖下去三列（x=40～61），排水前整槽是水、排水後只剩槽底一層。
    # 入口那一側（左）與配電盤那一側（右）都是乾地；上橋（第 29 列）照舊橫跨整座泵室，觸發格與上層路線不動。
    # 水位與通電由玩法線的「可升降的區域水位」元件接上（LEVEL_VARIETY.md 的 water_zones，旗標 ch3_pump_low、
    # ch3_wet_branch_isolated）；水的畫面由 game/level/pump_sump.gd 畫（NE-638）；維修備料靠 ch3_pump_low 才出現。
    a.clear(SUMP_X0, SUMP_X1, 36, 38)
    # 兩邊是推維修車下去的斜坡（NE-706）：主角走得上來，巡檢器也走得下去。
    a.slope(SUMP_X0, SUMP_X0 + SUMP_BANK - 1, 36, 39, '推維修車下到葉輪旁邊的坡道')
    a.slope(SUMP_X1 - SUMP_BANK + 1, SUMP_X1, 39, 36, '推維修車下到葉輪旁邊的坡道')
    a.block(0, a.w - 1, 39, a.h - 1)   # 槽底下再墊兩列實心（版面高度 42），鏡頭看得到槽底，不會貼著畫面下緣
    # 葉輪的電源箱左右岸各一個，電纜由 pump_sump.gd 拉到輪軸；推上去水會通電（NE-706，data/area_films/ch3_pump.json 的 surge）。
    kit.RES['⏚'] = 'res://data/props/ch3_sump_breaker.tres'
    kit.RES['≋'] = 'res://data/props/ch3_pump_waves.tres'
    a.put(35, 35, '⏚')
    a.put(67, 35, '⏚')
    a.put(47, 38, '≋')   # 整條下槽是一場：地圖上的三台，再來一波四台
    a.prop('sluice_hall__water_level_gauge_tower', 47, y=38, react='sump_gauge')   # 槽裡的水位計塔：頂燈排水前紅、到低線轉綠
    # 槽壁的兩盞工作燈：水退到低線才亮（劇本第 138 行「下槽照明亮」）；排水前槽裡是水，看不到槽底。
    for x in (53, 57):
        a.prop('sluice_hall__orange_flood_lamp', x, y=37, support='wall', react='sump_work_lamp')
    # 補光（NE-462）：原本只有上橋上方第 24 列的燈，上橋底下的下槽乾地整片黑。上橋底下左右兩側各掛兩盞籠子工作燈；
    # 集水槽（第 40～61 欄）上方不放，退水的場面（水位、槽壁的兩盞工作燈）不受影響。
    a.fixed_lamps({(12, 30): 'cage_worklight', (30, 30): 'cage_worklight', (68, 30): 'cage_worklight', (76, 30): 'cage_worklight'})
    a.features.update(vertical='集水槽底、下槽乾地、乾燥上橋與天花板上的管線廊四層', reward='管線廊上方第 7 列信用點：空中再躍',
                      secret='下槽背面工具櫃的維修備料（x=74，水退到低線後）',
                      shortcut='管線廊（只有豎井旁一小段，BG-144）的維修豎井 ↔ 夾層（貨梯接通後）')
    return a


def build_mezzanine():
    a = kit._v2_area(_build_mezzanine_v1())
    a.put(61, 35, DECOY_RADIO_QUIET)   # 誘餌收音機與通電纜線（NE-406）：把巡檢引到纜線上；提示在泵室那一台講過了
    a.put(63, 35, LIVE_CABLE)
    # 夾層中段補光（NE-462）：第 46 欄的天花燈是壞燈、第 41～58 欄的照護步道底下照不到，中段整片黑。
    # 那盞寫明是日光燈（冷白，和劇本的冷白管線一致），步道底下再掛一盞。
    # 步道底下那盞離鏡頭近，燈具糊成一團白（過曝）：兩盞都壓低燈具發光與光量。
    a.fixed_lamps({(46, 25): 'tube_batten'}, glow=0.2, energy=0.75, existing=True)
    a.fixed_lamps({(50, 31): 'bulkhead_wall'}, glow=0.5, energy=0.75)   # 壁燈掛在步道下的牆上（不立桿），和上方的日光燈分開
    _storeroom_puzzle(a)
    a.features.update(vertical='維修帶、照護步道與天花板上的豎井廊三層', reward='豎井廊上方第 7 列信用點：空中再躍',
                      loop='貨梯口旁的豎井往上、豎井廊（只有豎井旁一小段，BG-144）下到泵室管線廊，再經外梯或下路回廣場')
    return a


def _storeroom_puzzle(a):
    """斷電停梯謎題房（NE-563）：夾層下層的天花板實心區（第 16～23 列）挖出維修備品室與梯井。
    備品室地面離夾層地面 14 格，比空中再躍的上界（10 格）高，只有維修升降梯上得去；門口的鎖與升降梯接在同一個電箱上：
    一斷電鎖解開、升降梯也停在原地。門口用斷電即開的電磁鎖門，不用雷射柵：雷射柵固定亮滅循環，碰到只扣血，
    趁熄滅的空檔或挨一下都穿得過去，謎題就不成立。電箱掛在梯井口旁的牆上，要在升降梯停在門口時從梯子上射它。
    備品室和上面的豎井廊之間留兩列實心（第 16～17 列），不會變成繞過貨梯條件的近路；B5 電話亭（22）與公告終端（32）在房外。"""
    for (x, y) in [(x, y) for x in range(24, 35) for y in range(16, 24)] + [(x, y) for x in range(24, 27) for y in (36, 37)]:
        assert a.grid.at(x, y) == '#', f'storeroom puzzle: cell {x},{y} is {a.grid.at(x, y)!r}'
    for x in range(23, 36):
        assert a.grid.at(x, 35) != '#' and a.grid.at(x, 36) == '#', f'storeroom puzzle: floor at {x},35 is {a.grid.at(x, 35)!r} over {a.grid.at(x, 36)!r}'
    a.clear(24, 26, 18, 23)             # 梯井：穿過下層天花板，頂端第 17 列還是實心
    a.clear(27, 34, 18, 21)             # 備品室（四列高），地面是第 22～23 列
    a.clear(27, 27, 23, 23)             # 梯井口右下角削掉一格：停在門口往下瞄電箱時，子彈不會打在備品室地板的角上
    a.clear(24, 26, 36, 37)             # 升降梯底下的空槽：停在底端時台面和地板齊平（同廣場的維修升降台）
    a.put(25, 35, STOREROOM_LIFT)       # 行程 14 格：從夾層地面升到備品室門口
    # 升降梯控制箱（電箱）掛在梯井口右下方的牆上，離地 8 格、用電線管吊在天花板下：鏡頭只看得到腳下 3 格、頭上 8 格，
    # 擺在地面的話站在頂端門口時看不到、只能盲射；這個高度從地面往上看、從門口往下瞄都看得到，子彈也穿得過梯井口。
    # 底下不墊平台：站得上去就能就地斷電再跳進門口。
    a.put(28, 28, STOREROOM_BREAKER)
    a.put(27, 21, STOREROOM_DOOR)       # 門口的電磁鎖門：有電鎖著、斷電就開（逃生門常見的斷電即開）
    a.put(30, 21, STOREROOM_CABINET)    # 備品櫃的開關
    a.put(33, 21, STOREROOM_CABINET_DOOR)
    a.put(34, 21, '⚘')                  # 晴岸的林小姐以前換鞋放在這裡的藍白拖（NE-613）
    a.puzzle_rooms = ['res://data/puzzles/ch3_mezz_storeroom.tres']
    # 備品室的燈：拉開櫃門之前是暗的，之後一直亮著，從夾層地面看得到天花板上多了一格亮窗。
    a.fixed_lamps({(31, 18): 'tube_batten'}, glow=0.6, energy=0.8, flag='ch3_mezz_storeroom_open')
    # 門口內側的電池式緊急照明：有電時不亮，斷電才亮。斷電時門洞變成一塊亮的開口，光從門洞落進梯井，
    # 從地面第一次斷電時一眼看得出「門開了」（有電時是暗的門板加門楣紅燈）。
    a.fixed_lamps({(28, 18): 'bulkhead_wall'}, glow=0.5, energy=0.7, emergency=True)
    # 路線檢查不會模擬升降梯：把整段行程宣告成「升降梯在動時站得上去」的支撐。
    a.route_platform('storeroom_lift', (24, 26, 21, 35), mechanism='mezz_storeroom_lift')
    # 斷電時升降梯停在原地、當成一塊平台：停在離地 8 格（第 28 列台面）還跳得進門口（也算解法：要算準停的高度）；
    # 停在離地 3 格（第 33 列台面）就差 11 格，跳不上去。
    a.route_platform('storeroom_lift_held_mid', (24, 26, 28, 28), mechanism='mezz_storeroom_lift_held_mid')
    a.route_platform('storeroom_lift_held_low', (24, 26, 33, 33), mechanism='mezz_storeroom_lift_held_low')


def route_checks(a):
    """各區的明確路線快照（只是格子近似，不代替真玩家輸入）。"""
    start = next(((x, y) for y in range(a.h) for x in range(a.w) if a.grid.at(x, y) == 'P'), None)
    mezz_lift = {'mezz_storeroom_lift': False, 'mezz_storeroom_lift_held_mid': False, 'mezz_storeroom_lift_held_low': False}
    lifts = {'plaza_maintenance_lift': True} if a.id == 'plaza' else (mezz_lift if a.id == 'mezzanine' else None)
    normal = kit.RouteState('normal', mechanisms=lifts)
    late = kit.RouteState('air_jump_bound', jump_tiles=10, mechanisms=lifts)
    scenarios = {
        'plaza': [(normal, [('control_box', (40, 35)), ('lift', (48, 35)), ('pump', (93, 35)), ('deck', (60, 23)), ('box', (75, 29))],
                   [('reward', (31, 15))]), (late, [('reward', (31, 15))], [])],
        'pump': [(normal, [('wheel', (30, 28)), ('panel', (64, 35)), ('ladder', (76, 28)), ('shaft', (59, 15))], [('reward', (62, 7))]),
                 (late, [('reward', (62, 7))], [])],
        'mezzanine': [(normal, [('booth', (22, 35)), ('clinic', (76, 35)), ('care', (66, 35)), ('shaft', (28, 15))],
                       [('reward', (20, 7)), ('storeroom', (31, 21))]),
                      (late, [('reward', (20, 7))], [('storeroom', (31, 21))]),   # 備品室（NE-563）：空中再躍也上不去
                      (kit.RouteState('storeroom_lift', mechanisms={**mezz_lift, 'mezz_storeroom_lift': True}), [('storeroom', (31, 21))], []),
                      (kit.RouteState('lift_held_mid', jump_tiles=10, mechanisms={**mezz_lift, 'mezz_storeroom_lift_held_mid': True}),
                       [('storeroom', (31, 21))], []),
                      (kit.RouteState('lift_held_low', jump_tiles=10, mechanisms={**mezz_lift, 'mezz_storeroom_lift_held_low': True}),
                       [], [('storeroom', (31, 21))])],
    }
    problems = []
    for state, goals, forbidden in scenarios.get(a.id, []):
        problems += kit.reachable(a, start, goals, state=state)
        for target in forbidden:
            if not kit.reachable(a, start, [target], state=state):
                problems.append(f'{a.id}/{state.name}: {target[0]} 不該用普通跳躍就到得了')
    return problems


PLACEMENT_IDS = {'pawnshop': 'ch1_pawnshop'}

AREAS = (build_pawnshop, build_plaza, build_pump, build_mezzanine, build_clinic, build_gate_hall, build_glass_edge,
         build_showroom, build_office_hall)


def configure():
    """把第一章的工具切到第三章：人物、出入口、主題與劇情接點都換成本章的，字元不和第一章的資源衝突。"""
    clash = sorted(c for c in NPC_CHARS if c in kit.RES or c in PORTALS or c in kit.TRAINING)
    clash += sorted(c for c in PORTALS if c in kit.RES)
    clash += sorted(c for c in ENEMY_CHARS if c in kit.RES or c in NPC_CHARS or c in PORTALS)
    if MAINTENANCE_CREDIT in kit.RES:
        clash.append(MAINTENANCE_CREDIT)
    if clash:
        raise SystemExit(f'第三章的字元和既有資源衝突：{clash}')
    for char, ident in NPC_CHARS.items():
        kit.RES[char] = f'res://data/npcs/{ident}.tres'
    for char, ident in ENEMY_CHARS.items():
        kit.RES[char] = f'res://data/enemies/{ident}.tres'
        kit.ENEMY_NAMES[char] = ENEMY_DISPLAY[char]
    # Keep the original credits_small ID so the old coordinates still restore collected piles.
    kit.RES[MAINTENANCE_CREDIT] = 'res://data/props/credits_maintenance.tres'
    kit.RES.update(MECHANISMS)
    kit.PORTALS = PORTALS
    kit.NPCS = {ident: {**{'rig': '', 'loop': '', 'facing': 1}, **spec} for ident, spec in NPCS.items()}
    kit.THEMES = THEMES
    kit.STORY = STORY
    kit.placement_id = lambda ident: PLACEMENT_IDS.get(ident, f'ch3_{ident}')


def main():
    configure()
    areas = [build() for build in AREAS]
    for a in areas:
        zones = {name: (x0, x1, use) for name, x0, x1, use in COMBAT_ZONES.get(a.id, [])}
        dy = LAYOUT_DY if hasattr(a, 'legacy_layout') else 0
        for name, members in ENCOUNTERS.get(a.id, {}).items():
            x0, x1, _use = zones[name]
            # 指定列的敵人（吊軌）跟著版面一起下移。
            a.encounter(name, x0, x1, [(m[0], m[1], m[2] + dy) if len(m) > 2 else m for m in members])
    problems = []
    for a in areas:
        problems += a.check(flying=('d', MAINTENANCE_LIFT, STOREROOM_LIFT, STOREROOM_BREAKER) + HANGING)   # 升降台停在空的槽上，腳下本來就沒有地面
        start = next(((x, y) for y in range(a.h) for x in range(a.w) if a.grid.at(x, y) == 'P'), None)
        goals = [(a.grid.at(x, y), (x, y)) for y in range(a.h) for x in range(a.w)
                 if a.grid.at(x, y) in (set(kit.RES) - set(HANGING)) | set(PORTALS) | {'C'}]  # 吊軌上的敵人不用走得到
        problems += route_checks(a) if hasattr(a, 'legacy_layout') else kit.reachable(a, start, goals)
    if problems:
        print('\n'.join(problems))
        sys.exit(1)
    kit.write_npc_files()
    for a in areas:
        placed = {e['name']: e for e in a.encounters}
        a.encounters = [{'name': name, 'lock': False, 'x0': x0, 'x1': x1, 'use': use,
                         'members': list(placed.get(name, {}).get('members', [])),
                         'reinforcements': list(placed.get(name, {}).get('reinforcements', []))}
                        for name, x0, x1, use in COMBAT_ZONES.get(a.id, [])]
    kit.write_design(areas)
    for a in areas:
        extra = kit._map_extra(a)
        a.grid.write(a.id, (kit.LEVEL_DIR, f'ch3_{a.id}_map.json'), extra)
    by_id = {a.id: a for a in areas}
    # 累積版以 CampaignEdition 停在此處。開發版接上下一週日的病房路線。
    kit.write_level(by_id['pawnshop'], show_card=True, scenery_reacts='true', complete_on_flag='&"ch3_shore_closed"',
                    next_level='"res://data/levels/ch4_pawnshop.tres"')
    sunlit = {'glass_edge', 'showroom', 'office_hall'}
    for a in areas[1:]:
        lighting_events = [('pump_drained', 12, a.w - 2, 'pump_drained', 'ch3_pump_low')] if a.id == 'pump' else ()
        kit.write_level(a, scenery_reacts='true', lighting_events=lighting_events, meal_round='res://data/meal_round/clinic.json' if a.id == 'clinic' else '', **({'rain': 'false'} if a.id in sunlit else {}), **UNARMED.get(a.id, {}))


if __name__ == '__main__':
    main()
