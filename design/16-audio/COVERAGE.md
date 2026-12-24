# 聲音覆蓋表

「檔案都在」不等於「該有聲音的都有聲音」。這份表逐格列出每種敵人、武器、機關、過場動作、介面與區域，有沒有自己的聲音。每格是「有（聲音 id）」「共用（共用誰的、幾種在用）」或「沒有」。

- 自動區塊由 `python tools/audio/coverage_report.py` 從資料算出（角色聲音、武器聲音、介面事件、環境底聲的設定），資料改了重跑即可；`--check` 可在 CI 或交付前檢查表格是否過期。
- 機關與過場動作沒有集中的資料，由人工從程式與劇本整理，改到時一起更新。

## 結論與開票（2026-12-17）

| 缺口 | 現況 | 處理 |
|---|---|---|
| 敵人發現玩家 | 只有警報引來時有掛點，而且所有敵人都沒填聲音；看到玩家進入戰鬥時完全沒聲音 | BG-130（完成）：人形、機械、生物各一組「發現」聲，看到玩家與被警報引來都會響；頭目、偽裝箱、電擊犬、探照無人機有腳本自己的登場或發現聲，表上記為「沒有」是刻意的 |
| 會動的場景部件 | 落水管、人孔蒸氣、冷氣外機、通風扇、閃爍的燈、滴水都只有畫面 | BG-131（完成）：部件 id／名稱片段／部件本身的動態 → 小聲的定點迴圈（data/audio/prop_loops.json） |
| 敵人、NPC、過場演員走路 | 只有玩家有腳步；人形敵人、NPC 與過場演員（劇本 125 次移動）走路都沒聲音，無人機類也沒有飛行聲 | BG-132（完成）：人形骨架的腳著地時依地面播腳步（比玩家小），一處掛點涵蓋敵人、NPC 與演員。無人機、維修機、探照燈無人機飛著時有懸停聲（BG-135，BG-131 的定點迴圈，擊落即停） |
| 過場的拿起、放下、坐下 | 51 次拿起 0 次有聲音、43 次放下只有 3 次、21 次機關動作 5 次、蹲坐躺 22 次 0 次 | BG-133（完成）：拿起、放下依道具材質自動配聲，坐下、起身配衣物聲，劇本已手寫 sfx 的不重複（data/audio/cutscene_foley.json） |
| 升降梯、躲藏點 | 升降梯啟動、移動、停靠都沒聲音；躲進、離開躲藏點沒聲音 | BG-134（完成）：起動、停靠各一聲、移動時馬達迴圈、移動中斷電一聲；條簾躲進、鑽出各一聲 |
| 預備動作 | 六種攻擊類型各一個事件（音高與疊層不同），同類型的敵人共用 | 不開票：預備聲要讓玩家分辨「哪一種攻擊要來了」，以攻擊類型分組是對的 |
| 受傷、死亡 | 依人形、機械、生物三組共用 | 不另開票：頭目有各自腳本的專屬聲；一般敵人靠外形與攻擊聲分辨，受傷聲分組合理 |
| 區域底聲 | 47 個區域中 pump_drained、warehouse_quay 沒有底聲 | BG-131（完成）一起補上 |

## 機關與可互動物（人工整理）

| 機關 | 使用 | 開 | 關 | 失敗／鎖住 |
|---|---|---|---|---|
| 門（portal） | — | 有（依門的外觀：door_wood_open、door_steel_open…） | 有（依外觀） | 有（依外觀 locked，預設 switch） |
| 閘門（gate） | 有（latch） | 有（move，預設 gate） | 有（move） | 有（latch_blocked 提示＋latch 聲） |
| 機關開關、頻道開關 | 有（switch） | — | — | 沒有（頻道未通電時不響） |
| 電源開關 | 有（power_up／power_down） | — | — | — |
| 輸送帶 | 有（跑著時馬達迴圈 prop_loop_conveyor；反轉 conveyor_reverse，NE-628） | — | — | — |
| 蒸氣閥 | 有（vent） | — | — | — |
| 漏電電纜 | 有（zap） | — | — | — |
| 可破壞物 | 有（crate_break、玻璃 glass_break、hit） | — | — | — |
| 可投擲物 | 有（揮動 melee_swing、落地依材質 crate_break／mat_metal、ignite） | — | — | — |
| 崩塌走道、吊掛貨物 | 有（rattle、mat_metal、land、crate_break） | — | — | — |
| 誘餌收音機 | 有（beep、ch2_radio_static） | — | — | — |
| 升降梯 | 移動時馬達迴圈（BG-134） | latch_bolt（起動） | latch_bolt 低音高（停靠） | power_down（移動中斷電） |
| 躲藏點 | brush_plastic（躲進大、鑽出小，BG-134） | — | — | — |
| 商店、武器發放台 | 共用介面音（ui_panel_open／ui_confirm） | — | — | 共用（ui_denied） |
| 打得到的擺設（BG-146、BG-148） | 有（NE-628：鐵桶 prop_bell、紙箱 prop_box_hit／break、電線 short_circuit、水管 pipe_burst 加漏水迴圈、人孔 steam_burst、吊掛 chain_snap 加 load_land） | — | — | — |
| 電話亭 | 有（phone_pickup、phone_dial 撥盤轉一圈、phone_ring、phone_hangup；對方的說話聲 phone_voice 仍是合成的） | — | — | — |
| 會晃的擺設 | 有（BG-125 布料、塑膠、枝葉、吊鏈、燈具、風鈴） | — | — | — |

## 過場裡演員的動作（人工整理，數字是劇本裡出現的次數）

| 動作 | 次數 | 有聲音 | 現況 |
|---|---|---|---|
| 拿起、接過、遞出（prop_hold） | 51 | 0 | 沒有 |
| 放下（prop_release） | 43 | 3 | 大多沒有 |
| 機關動作：插入、抽紙、轉輪（world_action） | 21 | 5 | 大多沒有 |
| 坐下、蹲下、跪、躺（pose） | 22 | 0 | 沒有 |
| 開門、關門 | — | 有 | 劇本以 sfx 手寫（door_wood_open／close、door_steel_*、latch_bolt） |
| 電話 | — | 有 | phone_ring、phone_pickup、phone_dial、phone_hangup |
| 走路（move） | 125 | 少數 | BG-132（完成）：演員骨架每次落腳依地面播腳步，比玩家小 6 分貝 |

<!-- auto:begin -->

以下由 `python tools/audio/coverage_report.py` 產生，不要手改。

### 敵人與頭目

「發現」是被警報或看到玩家而進入戰鬥的那一聲；「移動」是腳步、飛行聲。腳本專屬欄列的是行為腳本自己播的聲音（衝刺、充能、開火等），補在對應的格子之外。

| id | 名稱 | 攻擊類型 | 發現 | 預備動作 | 攻擊 | 移動 | 受傷 | 死亡 | 腳本專屬 |
|---|---|---|---|---|---|---|---|---|---|
| atropos | 清理隊隊長　裁 | melee | 沒有 | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 沒有 | — |
| bomber | 自爆蟲 | explosive | 共用（alert_creature，8 種敵人） | 共用（telegraph_explosive，2 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| buoy_worm | 浮標蟲 | ranged | 共用（alert_creature，8 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| buoy_worm_small | 小浮標蟲 | ranged | 共用（alert_creature，8 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| ch1_inspector | 收帳人·督察 | melee | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | dash、melee_hit、melee_hit_heavy、melee_swing、rattle |
| ch2_bill_thrower | 收帳人·票據投手 | ranged | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | shot_spread |
| ch2_escort | 收帳人·押運手 | melee | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | dash |
| cloud_jelly | 雲母 | beam | 共用（alert_creature，8 種敵人） | 共用（telegraph_beam，5 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| cloud_serpent | 雲蛇 | charge | 共用（alert_creature，8 種敵人） | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| collector_brute | 收帳人·打手 | melee | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | dash |
| collector_caller | 收帳人·聯絡員 | support | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_support，2 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | beep、phone_hangup、phone_pickup |
| collector_gunner | 收帳人·槍手 | ranged | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | — |
| collector_heavy | 收帳人·重槍手 | ranged | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy_heavy，2 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | spin、vent |
| collector_shield | 收帳人·盾手 | charge | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | block |
| custodian | 看守長 | melee | 共用（alert_machine，9 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | explosion、shot_spread |
| drone | 監視蜂 | charge | 共用（alert_machine，9 種敵人） | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | — |
| elite_grunt | 精銳保全 | ranged | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | — |
| flamer | 火焰兵 | beam | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_beam，5 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | flame、ignite |
| grunt | 天穹保全 | ranged | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | — |
| heavy_gunner | 重裝機槍手 | ranged | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy_heavy，2 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | spin、vent |
| insulation_inspector | 絕緣巡檢器 | ranged | 共用（alert_machine，9 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | zap |
| janus | 守門人 | melee | 沒有 | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | beep、block、dash、explosion_small、gate、zap |
| mimic | 偽裝箱 | charge | 沒有 | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | chomp、rattle |
| mortar | 天穹擲彈兵 | explosive | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_explosive，2 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | shot_cannon |
| pump_inspector | 抽水巡檢器 | melee | 共用（alert_machine，9 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | beep、dash |
| rail_cannon | 吊軌砲 | ranged | 共用（alert_machine，9 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | — |
| reclaimer（頭目） | 回收員 RECLAIMER | melee | 沒有 | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | crawl_land、crawl_pull、crawl_windup、dash、emp、leg_break、leg_worn、melee_hit、melee_swing、shot_spread |
| repair_drone | 維修機 | support | 共用（alert_machine，9 種敵人） | 共用（telegraph_support，2 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | pickup |
| salvage_arm | 打撈臂 | melee | 共用（alert_creature，8 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| searchlight_drone | 探照無人機 | beam | 沒有 | 共用（telegraph_beam，5 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | alarm、beep、power_down |
| shaft_bat | 井道蝙蝠機 | charge | 共用（alert_machine，9 種敵人） | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | — |
| shield_rusher | 天穹鎮暴員 | charge | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | block |
| shock_hound | 電擊犬 | charge | 沒有 | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | growl、zap |
| slasher | 切割者 | melee | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | dash |
| sniper | 狙擊手 | beam | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_beam，5 種敵人） | 有（shot_enemy_sniper） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | laser_flash |
| stalker | 迷彩獵手 | melee | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | — |
| swarm_bee | 蜂群 | charge | 共用（alert_machine，9 種敵人） | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | — |
| sweeper | 清掃兵 | ranged | 共用（alert_humanoid，18 種敵人） | 共用（telegraph_ranged，11 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | — |
| tangle_wire | 纏絲 | melee | 共用（alert_creature，8 種敵人） | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| thorn | 守衛長　棘 | melee | 沒有 | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | arc_discharge、land_metal、land_wet、power_down、rattle、short_circuit、switch、thunder_near、walkway_fall |
| turret | 哨戒砲台 | beam | 共用（alert_machine，9 種敵人） | 共用（telegraph_beam，5 種敵人） | 有（shot_enemy_turret） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | — |
| wall_gecko | 攀牆者 | charge | 共用（alert_creature，8 種敵人） | 共用（telegraph_charge，9 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_creature，10 種敵人） | 共用（death_creature，10 種敵人） | — |
| warden（頭目） | 監管者 WARDEN | melee | 沒有 | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | explosion、shot_spread |
| watchdog | 看門狗 | melee | 沒有 | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_machine，13 種敵人） | 共用（death_machine，13 種敵人） | — |
| yong | 阿勇 | melee | 沒有 | 共用（telegraph_melee，16 種敵人） | 共用（shot_enemy，41 種敵人） | 沒有 | 共用（hurt_humanoid，22 種敵人） | 共用（death_humanoid，21 種敵人） | brush_cloth、dash、mat_metal、mat_wood、melee_swing_heavy、yong_baton_drop、yong_baton_stuck、yong_furniture_land、yong_furniture_lift、yong_furniture_shove、yong_ledger_page、yong_ledger_slam、yong_settle |

### 槍械

命中聲依「目標的材質」播（mat_armor、mat_flesh、mat_metal…），所有武器共用，見 HIT_SOUNDS.md。

| id | 名稱 | 開火 | 換彈（開始／中段／結束） | 空倉 | 切換 |
|---|---|---|---|---|---|
| laser | 維修切割光束 | 有（shot_laser） | 共用（reload_start_energy，2 種武器）／共用（reload_mid_energy，2 種武器）／共用（reload_done_energy，2 種武器） | 共用（empty_energy，2 種武器） | 共用（equip_energy，2 種武器） |
| launcher | 震爆榴彈發射器 | 有（shot_launcher） | 共用（reload_start_heavy，2 種武器）／共用（reload_mid_heavy，2 種武器）／共用（reload_done_heavy，2 種武器） | 共用（empty_heavy，2 種武器） | 共用（equip_heavy，2 種武器） |
| mech_cannon | 重型加農砲 | 有（shot_cannon） | 共用（reload_start_heavy，2 種武器）／共用（reload_mid_heavy，2 種武器）／共用（reload_done_heavy，2 種武器） | 共用（empty_heavy，2 種武器） | 共用（equip_heavy，2 種武器） |
| pistol | P-9 手槍 | 有（shot_pistol） | 有（reload_start_pistol）／有（reload_mid_pistol）／有（reload_done_pistol） | 共用（empty_ballistic，4 種武器） | 共用（equip_ballistic，4 種武器） |
| railgun | 清理隊磁軌槍 | 有（shot_railgun） | 共用（reload_start_energy，2 種武器）／共用（reload_mid_energy，2 種武器）／共用（reload_done_energy，2 種武器） | 共用（empty_energy，2 種武器） | 共用（equip_energy，2 種武器） |
| rifle | K-7 守衛步槍 | 有（shot_rifle） | 有（reload_start_rifle）／有（reload_mid_rifle）／有（reload_done_rifle） | 共用（empty_ballistic，4 種武器） | 共用（equip_ballistic，4 種武器） |
| smg | 蜂鳴衝鋒槍 | 有（shot_smg） | 有（reload_start_smg）／有（reload_mid_smg）／有（reload_done_smg） | 共用（empty_ballistic，4 種武器） | 共用（equip_ballistic，4 種武器） |
| spread | 碎骨霰彈槍 | 有（shot_spread） | 有（reload_start_shotgun）／有（reload_mid_shotgun）／有（reload_done_shotgun） | 共用（empty_ballistic，4 種武器） | 共用（equip_ballistic，4 種武器） |

### 近戰武器

| id | 揮動 | 命中 | 重招 | 待機 |
|---|---|---|---|---|
| hydraulic_maul | 有（melee_maul_swing_first、melee_maul_swing_heavy） | 有（melee_maul_hit、melee_maul_hit_heavy） | 有（melee_weight 重量層） | 有（melee_maul_idle） |
| ion_glaive | 有（melee_glaive_swing_first、melee_glaive_swing_heavy） | 有（melee_glaive_hit、melee_glaive_hit_heavy） | —（沒有重招） | 有（melee_glaive_idle） |
| mono_dagger | 有（melee_dagger_swing_a、melee_dagger_swing_b、melee_dagger_swing_heavy） | 有（melee_dagger_hit、melee_dagger_hit_heavy） | —（沒有重招） | 有（melee_dagger_idle） |
| mono_whip | 有（melee_whip_swing_first、melee_whip_swing_heavy） | 有（melee_whip_hit、melee_whip_hit_heavy） | —（沒有重招） | 有（melee_whip_idle） |
| thermal_blade | 有（melee_blade_swing_a、melee_blade_swing_b、melee_blade_swing_heavy） | 有（melee_blade_hit、melee_blade_hit_heavy） | 有（melee_weight 重量層） | 有（melee_blade_idle） |

### 介面

| 動作 | 事件 | 結果 |
|---|---|---|
| 移動游標 | ui_cursor | 有（ui_move） |
| 確認 | ui_confirm | 有（ui_confirm） |
| 返回 | ui_back | 有（ui_cancel） |
| 無效 | ui_denied | 有（ui_error） |
| 分頁 | ui_tab | 有（ui_tab） |
| 開面板 | ui_panel_open | 有（ui_panel_open） |
| 關面板 | ui_panel_close | 有（ui_panel_close） |
| 開關 | ui_toggle_on | 有（ui_toggle_on） |
| 滑桿 | ui_slider | 有（ui_slider） |
| 數值跳動 | ui_value_tick | 有（ui_value） |

### 區域與過場的環境底聲

過場播在所在區域上，沿用該區域的底聲（`ambience_only` 可只留其中一層）。

| 光影設定（區域） | 底聲 |
|---|---|
| alarm | 有（amb_machine_room） |
| alley_calm | 有（amb_rain、amb_city_night） |
| basement_amber | 有（amb_drip、amb_generator） |
| blackout | 有（amb_machine_room、amb_drip） |
| blackout_emergency | 有（amb_machine_room、amb_drip） |
| broadcast_storm | 有（amb_rain、amb_wind） |
| ch4_loading_bay | 有（amb_generator、amb_ventilation） |
| ch6_studio_light | 有（amb_ventilation） |
| clinic_ward | 有（amb_ventilation） |
| facility | 有（amb_ventilation、amb_machine_room） |
| factory_rust | 有（amb_generator、amb_ventilation） |
| flood_blackout | 有（amb_rain_heavy） |
| flood_lightning | 有（amb_rain_heavy） |
| flood_night | 有（amb_rain_heavy） |
| freight | 有（amb_rain_light、amb_generator） |
| garden_day | 有（amb_wind） |
| hangar | 有（amb_machine_room、amb_ventilation） |
| harbor_approach | 有（amb_rain_light、amb_generator） |
| ledger_office_interior | 有（amb_rain_light、amb_generator） |
| legacy_reclaimer | 有（amb_ventilation、amb_machine_room） |
| lounge_front | 有（amb_rain、amb_city_night） |
| lounge_safe | 有（amb_rain、amb_city_night） |
| market | 有（amb_rain、amb_city_night） |
| market_day_rain | 有（amb_rain、amb_city_night） |
| market_gate | 有（amb_rain、amb_city_night） |
| mezzanine_gray | 有（amb_ventilation、amb_city_night） |
| neutral | 沒有 |
| pawnshop_blackout | 有（amb_rain_light、amb_city_night） |
| pawnshop_warm | 有（amb_rain_light、amb_city_night） |
| plaza | 有（amb_rain、amb_city_night） |
| plaza_day_rain | 有（amb_rain、amb_city_night） |
| power_room | 有（amb_generator、amb_machine_room） |
| pump_drained | 有（amb_drip、amb_machine_room） |
| pump_room | 有（amb_generator、amb_machine_room） |
| reception_white | 有（amb_ventilation、amb_machine_room） |
| reclaimer_arena | 有（amb_wind、amb_machine_room） |
| residential | 有（amb_rain_light、amb_city_night） |
| roof_dark | 有（amb_rain、amb_wind） |
| rooftop | 有（amb_rain、amb_wind） |
| shaft | 有（amb_ventilation、amb_wind、amb_drip） |
| shaft_deep | 有（amb_drip、amb_ventilation） |
| showroom_day | 有（amb_wind） |
| showroom_quiet | 有（amb_ventilation） |
| street_harbor | 有（amb_rain_light、amb_generator） |
| street_market | 有（amb_rain、amb_city_night） |
| street_market_creature | 有（amb_rain、amb_city_night） |
| sunlit_edge | 有（amb_wind） |
| sunny_day | 有（amb_wind） |
| tower_white | 有（amb_ventilation、amb_machine_room） |
| transfer | 有（amb_city_night、amb_machine_room） |
| ward_reception | 有（amb_ventilation、amb_machine_room） |
| warehouse_interior | 有（amb_rain_light、amb_generator） |
| warehouse_quay | 有（amb_rain_light、amb_wind） |

<!-- auto:end -->
