# 擺設總盤點（BG-124，自動產生）

`python tools/assets/prop_survey.py --table design/22-living-scenes/PROP_SURVEY.md` 產生。人工判斷的部分（真實高度、為什麼在這裡、動靜）在 `data/environment/prop_reality.json`。
大小以主角站立 58 像素＝1.7 公尺換算；差 15% 以上算不對。順序是「出現次數 × 嚴重度」。只列關卡裡擺的；只出現在過場舞台的（約三十種）不在這張表。
「白邊」與「鮮豔」量的是原圖：關卡裡畫出來時共用的融合處理已經收掉（prop_blend），留在表上是因為過場舞台直接用原圖，也是之後要重畫哪幾件的線索。

共 370 種、789 件，有問題的 228 種：大小不對 37、有白邊 179、該動沒動 46。動靜分類：自己會動 141、碰到有反應 43、可以互動 36、靜止 150。

| 分數 | 擺設 | 次數（章） | 問題 | 真實高度 | 為什麼在這裡 | 動靜 |
|---|---|---|---|---|---|---|
| 28 | 沙包擋彈牆 `pawnshop_front__range_backstop` | 7（1、2、3、4、5、6） | 白邊：外圈 38% 是亮的；該動沒動：子彈打到會噴沙 | 1.27 | 試槍的擋彈牆 | 碰到有反應 |
| 24 | 貼滿標籤的押品牆 `pawnshop_front__tag_wall` | 12（1、2、3、4、5、6） | 白邊：外圈 32% 是亮的 | 2.95 | 當舖的押品櫃，老K每天在用 | 靜止 |
| 24 | 櫃台與黃銅收銀機 `pawnshop_front__counter_register` | 6（1、2、3、4、5、6） | 大小：現在 1.06 公尺，應該 1.45 公尺；白邊：外圈 20% 是亮的 | 1.45 | 老K收錢的櫃台 | 自己會動 |
| 21 | 錨點電話亭 `anchor_phone_booth__phone_booth` | 7（2、3、6） | 白邊：外圈 33% 是亮的；顏色比場景鮮豔 | 2.2 | 錨點電話，玩家在這裡復活 | 自己會動 |
| 18 | 牆上的舊樂器 `pawnshop_front__wall_instruments` | 6（1、2、3、4、5、6） | 大小：現在 1.41 公尺，應該 1.05 公尺 | 1.05 | 押來的樂器，掛在牆釘上 | 碰到有反應 |
| 18 | 水缸與瓢 `pawnshop_kitchen__water_urn` | 6（1、2、3、4、5、6） | 白邊：外圈 45% 是亮的；顏色比場景鮮豔 | 0.79 | 停水時的存水 | 靜止 |
| 16 | 寄物箱堆 `pawnshop_front__crate_pile` | 8（1、2、3、4、5、6） | 白邊：外圈 34% 是亮的 | 0.97 | 客人寄放的箱子，靠牆堆 | 靜止 |
| 16 | 舊輪胎與練習墊 `pawnshop_front__tire_stack` | 8（1、2、3、4、5、6） | 白邊：外圈 32% 是亮的 | 0.84 | 試貨場的緩衝墊 | 靜止 |
| 16 | 地面標線 `floor_marking` | 8（1、4） | 白邊：外圈 31% 是亮的 | 0.12 | 貨車與機具的停止線 | 靜止 |
| 15 | 公告欄 `harbor_plaza__notice_board_plaza` | 3（3、6） | 大小：現在 1.23 公尺，應該 1.7 公尺；該動沒動：紙角被風掀 | 1.7 | 廣場的公告欄 | 碰到有反應 |
| 15 | 老K的筆記本與小書桌 `basement__notebook_desk` | 3（5） | 大小：現在 0.75 公尺，應該 1.35 公尺；白邊：外圈 19% 是亮的 | 1.35 | 老K在地下室寫字的桌子 | 自己會動 |
| 14 | 武器改裝工作檯 `pawnshop_front__arms_workbench` | 7（1、2、3、4、5、6） | 白邊：外圈 29% 是亮的 | 0.92 | 改槍的工作檯，凜在用 | 靜止：只有燈光 |
| 12 | 鎖著的地下室鐵門 `basement_door__locked_iron_door` | 6（1、2、3、4、5、6） | 白邊：外圈 47% 是亮的 | 1.99 | 封住的地下室入口 | 自己會動 |
| 12 | 「什麼都收，不收命」招牌 `pawnshop_front__pawn_sign` | 6（1、2、3、4、5、6） | 白邊：外圈 18% 是亮的；顏色比場景鮮豔 | 0.79 | 當舖招牌，掛鍊固定在天花板 | 自己會動 |
| 12 | 碗櫃 `pawnshop_kitchen__dish_cabinet` | 6（1、2、3、4、5、6） | 白邊：外圈 25% 是亮的 | 1.49 | 廚房放碗的櫃子 | 靜止 |
| 12 | 斷掉的輸送帶 `abandoned_factory__broken_conveyor` | 3（1、4） | 白邊：外圈 25% 是亮的；該動沒動：斷掉的皮帶垂著會晃 | 1.23 | 停產後沒拆的輸送帶 | 靜止 |
| 12 | 鐵網罩燈 `basement_door__caged_bulb` | 3（5） | 大小：現在 0.48 公尺，應該 0.35 公尺；白邊：外圈 16% 是亮的 | 0.35 | 地下室樓梯口的燈 | 自己會動 |
| 12 | 「復原室→」指示牌 `anchor_phone_booth__restore_arrow_sign` | 2（1、2） | 大小：現在 1.41 公尺，應該 2.1 公尺；白邊：外圈 48% 是亮的 | 2.1 | 指路到復原室 | 自己會動 |
| 12 | 床頭的小收音機 `nursing_ward__bedside_radio` | 2（4） | 大小：現在 0.42 公尺，應該 0.25 公尺；白邊：外圈 72% 是亮的 | 0.25 | 病人聽的收音機 | 自己會動 |
| 12 | 屋頂樓梯間（廣播站屋頂：門燈壓低） `broadcast_roof__stairwell_hut` | 2（6） | 大小：現在 2.11 公尺，應該 3.1 公尺；白邊：外圈 26% 是亮的 | 3.1 | 廣播站上屋頂的門 | 自己會動 |
| 10 | 落水管與水柱 `anchor_phone_booth__gutter_downpipe` | 5（1、2、3、5） | 白邊：外圈 28% 是亮的 | 2.46 | 屋頂排水，沿牆下來 | 自己會動 |
| 10 | 冒蒸汽的排水孔 `harbor_street__steam_manhole` | 5（1、2、4、5） | 白邊：外圈 35% 是亮的 | 0.79 | 地下熱水管的排氣孔 | 自己會動 |
| 10 | 檢修走道直段 `sluice_hall__catwalk_span` | 5（6） | 白邊：外圈 46% 是亮的 | 1.41 | 閘門上方的檢修走道 | 靜止 |
| 10 | 「小心地滑」警示牌與積水 `basement_door__wet_floor_sign` | 2（4、5） | 大小：現在 0.66 公尺，應該 0.95 公尺；顏色比場景鮮豔 | 0.95 | 剛拖過地 | 靜止 |
| 10 | 鐵架雜物 `basement_door__storage_rack` | 2（5） | 大小：現在 1.32 公尺，應該 1.8 公尺；白邊：外圈 32% 是亮的 | 1.8 | 放雜物 | 靜止 |
| 9 | 報攤架 `anchor_phone_booth__news_rack` | 3（1、2、5） | 白邊：外圈 16% 是亮的；該動沒動：報紙邊會被帶起來 | 1.32 | 賣報紙的架子 | 碰到有反應 |
| 9 | 集雨桶 `rooftop__rain_collecting_barrel` | 3（1、2、4） | 白邊：外圈 26% 是亮的；顏色比場景鮮豔 | 0.88 | 住戶接雨水用 | 自己會動 |
| 9 | 鏽蝕的沖壓機 `abandoned_factory__press_machine` | 3（4） | 白邊：外圈 25% 是亮的；該動沒動：吊著的鏈條會晃 | 2.99 | 停產的沖壓機 | 靜止 |
| 9 | 床簾 `nursing_ward__bed_curtain` | 3（4、6） | 大小：現在 1.67 公尺，應該 2.0 公尺 | 2.0 | 病床的隔簾 | 可以互動 |
| 8 | 屋頂樓梯間 `rooftop__stairwell_hut` | 8（1、2、4） | 白邊：外圈 23% 是亮的 | 3.1 | 上屋頂的門就在這裡 | 自己會動 |
| 8 | 旋轉警示燈 `dock_warehouse__rotating_beacon` | 8（1） | 顏色比場景鮮豔 | 0.97 | 貨門開關時的警示燈 | 自己會動 |
| 8 | 水位標尺 `harbor_street__tide_gauge` | 2（1、2） | 白邊：外圈 81% 是亮的；該動沒動：水線以下反光 | 1.93 | 看淹水多深 | 靜止 |
| 8 | 浮筒與木箱 `dock_warehouse__float_drum_crate` | 2（1、2） | 白邊：外圈 24% 是亮的；顏色比場景鮮豔；該動沒動：碰到會晃一下 | 0.88 | 碼頭備用的浮筒 | 碰到有反應 |
| 8 | 橘色警示泛光燈 `sluice_hall__orange_flood_lamp` | 2（3） | 大小：現在 1.06 公尺，應該 0.6 公尺 | 0.6 | 放水時的警示燈 | 可以互動 |
| 8 | 稿子與水杯 `recording_booth__script_sheets` | 2（5、6） | 大小：現在 0.35 公尺，應該 0.2 公尺 | 0.2 | 播音員的稿子 | 靜止 |
| 7 | 漏水桶 `pawnshop_front__leak_bucket` | 7（1、2、3、4、5、6） | 白邊：外圈 22% 是亮的 | 0.66 | 接屋頂漏水 | 自己會動 |
| 7 | 背景貨櫃 `container_back` | 1（1） | 大小：現在 2.64 公尺，應該 5.2 公尺；白邊：外圈 47% 是亮的；顏色比場景鮮豔 | 5.2 | 碼頭疊櫃 | 靜止 |
| 7 | 倒下的辦公椅 `factory_office__toppled_chair` | 1（4） | 大小：現在 0.79 公尺，應該 0.95 公尺；白邊：外圈 31% 是亮的；該動沒動：碰到會轉 | 0.95 | 辦公室搬走時留下 | 靜止 |
| 7 | 近路的鐵柵門 `rain_chase_alley__shortcut_gate` | 1（6） | 大小：現在 1.67 公尺，應該 2.1 公尺；白邊：外圈 19% 是亮的；紫邊；該動沒動：門會輕晃 | 2.1 | 近路的門 | 靜止 |
| 6 | 「船錢」罐 `pawnshop_front__fare_jar` | 6（1、2、3、4、5、6） | 白邊：外圈 20% 是亮的 | 0.29 | 裝船錢的罐子，放在櫃台上 | 靜止 |
| 6 | 鎖著的帳本匣 `pawnshop_front__locked_ledger_box` | 6（1、2、3、4、5、6） | 白邊：外圈 23% 是亮的 | 0.4 | 第五章要打開的帳本匣 | 靜止 |
| 6 | 掛鍋架 `pawnshop_kitchen__hanging_pans` | 6（1、2、3、4、5、6） | 白邊：外圈 25% 是亮的 | 0.88 | 爐子上方掛鍋 | 碰到有反應 |
| 6 | 養蔥的廚房窗 `pawnshop_kitchen__scallion_window` | 6（1、2、3、4、5、6） | 白邊：外圈 18% 是亮的 | 1.1 | 廚房的窗，養著蔥 | 自己會動：玻璃上的雨 |
| 6 | 吧台與高腳凳 `revival_lounge__bar_counter` | 3（1、4、5） | 白邊：外圈 28% 是亮的 | 1.67 | 酒吧的吧台 | 靜止 |
| 6 | 「復原餐」菜單看板 `revival_lounge__menu_board` | 3（1、4、5） | 白邊：外圈 36% 是亮的 | 1.06 | 菜單燈箱 | 自己會動 |
| 6 | 「什麼都收，不收命」招牌（掛在街上：光照得到門和地） `pawnshop_front__pawn_sign_street` | 3（1、2、5） | 白邊：外圈 18% 是亮的；顏色比場景鮮豔 | 0.79 | 當舖門口的招牌 | 自己會動 |
| 6 | 掛著一顆螺絲的通風口 `common__vent_loose` | 3（2、4） | 該動沒動：碰到或槍響會晃 | 1.06 | 通風口的蓋子只剩一顆螺絲 | 碰到有反應 |
| 6 | 叫號顯示螢幕 `clinic__queue_number_display` | 3（3、4） | 白邊：外圈 25% 是亮的 | 0.44 | 叫號 | 自己會動 |
| 6 | 屋頂護欄 `broadcast_roof__roof_railing` | 3（4、6） | 該動沒動：鏈條會晃 | 0.97 | 屋頂邊緣的護欄 | 靜止 |
| 6 | 檢修走道 `sluice_hall__catwalk_section` | 3（6） | 白邊：外圈 37% 是亮的 | 1.41 | 走道的一段，接樓梯 | 靜止 |
| 6 | 收帳人的桌子與債務簿 `neon_market__debt_desk` | 2（1、2） | 大小：現在 0.97 公尺，應該 1.2 公尺 | 1.2 | 收帳人在街上擺的桌子 | 自己會動 |
| 6 | 老電表與保險絲箱 `basement_door__fuse_box` | 2（3、5） | 白邊：外圈 16% 是亮的；該動沒動：電表轉盤在轉 | 0.97 | 舊電表 | 自己會動 |
| 6 | 玩偶與積木 `yong_hideout__toy_corner` | 1（2） | 大小：現在 0.66 公尺，應該 0.4 公尺；白邊：外圈 25% 是亮的 | 0.4 | 小薇的玩具 | 靜止 |
| 6 | 門禁攝影機 `gate_hall__camera_mast` | 1（3） | 大小：現在 0.7 公尺，應該 0.35 公尺；該動沒動：慢慢左右轉 | 0.35 | 拍進出的人 | 自己會動 |
| 6 | 沒有聲音的掛鐘 `clearwater__plain_wall_clock` | 1（3） | 大小：現在 0.7 公尺，應該 0.35 公尺；該動沒動：秒針 | 0.35 | 安靜的鐘 | 自己會動 |
| 6 | 記憶晶片讀取器 `basement__chip_reader` | 1（5） | 大小：現在 0.62 公尺，應該 0.4 公尺；白邊：外圈 25% 是亮的 | 0.4 | 讀記憶晶片 | 自己會動 |
| 6 | 魚販推車 `harbor_street__fish_cart` | 1（5） | 大小：現在 1.32 公尺，應該 2.1 公尺；白邊：外圈 26% 是亮的 | 2.1 | 魚販的攤車 | 自己會動 |
| 6 | 抽水小屋 `broadcast_outside__pump_hut` | 1（6） | 大小：現在 2.11 公尺，應該 3.5 公尺；白邊：外圈 30% 是亮的 | 3.5 | 抽水小屋 | 自己會動 |
| 6 | 老K的小置物架 `pawnshop_bathroom__shaving_shelf` | 1（6） | 大小：現在 0.62 公尺，應該 0.35 公尺；白邊：外圈 34% 是亮的 | 0.35 | 刮鬍用品 | 靜止 |
| 5 | 衣帽架 `revival_lounge__hat_coat_rack` | 5（1、4、5、6） | 白邊：外圈 21% 是亮的 | 1.58 | 客人掛外套 | 可以互動 |
| 5 | 貨箱堆 `crates_stack` | 1（1） | 白邊：外圈 32% 是亮的；顏色比場景鮮豔；該動沒動：碰到會晃 | 0.84 | 倉庫的周轉箱 | 碰到有反應 |
| 5 | 龍門吊 `gantry_crane` | 1（1） | 大小：現在 2.34 公尺，應該 6.0 公尺；白邊：外圈 20% 是亮的 | 6.0 | 碼頭吊貨櫃 | 自己會動 |
| 5 | 隔離箱 `yong_hideout__isolation_box` | 1（2） | 大小：現在 1.76 公尺，應該 2.1 公尺；白邊：外圈 48% 是亮的 | 2.1 | 小薇在裡面 | 靜止：劇情物件 |
| 5 | 裝卸機機身 `ch2_medic_transport__loader_body` | 1（2） | 白邊：外圈 26% 是亮的；顏色比場景鮮豔；該動沒動：警示燈 | 1.41 | 裝卸機本體 | 自己會動 |
| 5 | 鎖被剪斷的鐵門 `neon_market__cut_lock_gate` | 1（2） | 大小：現在 1.67 公尺，應該 2.2 公尺；該動沒動：鏈條會晃 | 2.2 | 鎖被剪斷的門 | 碰到有反應 |
| 5 | 辦公室飲水機 `tianqiong_corridor__water_cooler` | 1（3） | 大小：現在 1.06 公尺，應該 1.3 公尺；該動沒動：水桶偶爾冒泡 | 1.3 | 辦公室飲水 | 自己會動 |
| 5 | 掉在地上的傘 `harbor_plaza__fallen_umbrellas` | 1（6） | 白邊：外圈 32% 是亮的；紫邊；該動沒動：風吹會晃 | 0.53 | 人群散掉時掉的傘 | 碰到有反應 |
| 5 | 錄音室入口 `broadcast_outside__studio_door` | 1（6） | 大小：現在 1.93 公尺，應該 2.65 公尺；白邊：外圈 37% 是亮的 | 2.65 | 進錄音室的門 | 可以互動 |
| 5 | 收攤的熱飲亭 `harbor_plaza__hot_drink_kiosk` | 1（6） | 大小：現在 2.02 公尺，應該 2.4 公尺；白邊：外圈 26% 是亮的 | 2.4 | 收攤的熱飲亭 | 自己會動 |
| 4 | 靠牆的舊腳踏車 `anchor_phone_booth__leaning_bicycle` | 4（1、2、3、5） | 白邊：外圈 23% 是亮的 | 0.97 | 住戶的腳踏車，靠牆停 | 碰到有反應 |
| 4 | 卡座沙發與小桌燈 `revival_lounge__booth_sofa` | 4（1、2、4、5） | 顏色比場景鮮豔 | 1.06 | 客人的卡座 | 自己會動 |
| 4 | 屋頂的曬衣繩 `rooftop__clothesline` | 2（1、2） | 白邊：外圈 28% 是亮的 | 1.49 | 住戶曬衣 | 自己會動 |
| 4 | 繩圈與鐵鉤 `rooftop__rope_coil_hook` | 2（1、2） | 白邊：外圈 34% 是亮的 | 0.4 | 吊東西上頂樓用的繩子 | 靜止 |
| 4 | 魚販推車（第一章街道，棚子高過頭） `harbor_street__fish_cart_street` | 2（1、2） | 白邊：外圈 28% 是亮的 | 2.1 | 魚販的攤車 | 自己會動 |
| 4 | 開著門的貨櫃 `dock_warehouse__open_container` | 2（1、2） | 白邊：外圈 21% 是亮的；顏色比場景鮮豔 | 2.37 | 正在卸貨的貨櫃 | 靜止 |
| 4 | 巡邏探照燈 `dock_warehouse__searchlight_post` | 2（1） | 白邊：外圈 31% 是亮的 | 2.11 | 巡邏用的探照燈 | 自己會動 |
| 4 | 吊鉤與鏈條 `abandoned_factory__hook_chain` | 2（1） | 白邊：外圈 37% 是亮的 | 2.64 | 吊貨的吊鉤 | 自己會動 |
| 4 | 鋼柱與水位數字 `sluice_hall__pillar_stencil` | 2（1） | 白邊：外圈 50% 是亮的 | 2.99 | 看水位的鋼柱 | 靜止 |
| 4 | 橋梯的拉桿箱 `dock_warehouse__bridge_lever` | 2（2、5） | 白邊：外圈 19% 是亮的；紫邊 | 1.06 | 放下橋梯 | 可以互動 |
| 4 | 濕木棧板堆 `rain_chase_alley__pallet_pile` | 2（2、5） | 該動沒動：踩到吱聲、碰到晃 | 1.06 | 沒人收的棧板 | 碰到有反應 |
| 4 | 飲水機 `clinic__water_dispenser` | 2（3、4） | 該動沒動：水桶偶爾冒泡 | 1.34 | 候診室飲水 | 自己會動 |
| 4 | 水位計塔 `sluice_hall__water_level_gauge_tower` | 2（3） | 白邊：外圈 41% 是亮的 | 2.99 | 看閘門水位 | 可以互動 |
| 4 | 復原排隊欄杆 `harbor_plaza__queue_barriers` | 2（3、6） | 該動沒動：碰到會晃 | 0.88 | 排隊動線 | 碰到有反應 |
| 4 | 鏽蝕的儲槽 `abandoned_factory__rust_tank` | 2（4） | 白邊：外圈 30% 是亮的 | 2.29 | 停用的儲槽 | 靜止 |
| 4 | 盤帶錄音機 `recording_booth__reel_recorder` | 2（4、6） | 白邊：外圈 49% 是亮的 | 0.53 | 錄音用 | 自己會動 |
| 4 | 發電機組 `broadcast_roof__generator_unit` | 2（4、6） | 白邊：外圈 25% 是亮的；顏色比場景鮮豔 | 1.32 | 廣播站備用發電機 | 自己會動 |
| 4 | 撕開的浪板 `abandoned_factory__torn_sheet_wall` | 2（4） | 該動沒動：風大時鐵皮輕晃 | 4.04 | 被撞開的浪板牆 | 靜止 |
| 4 | 門口補過的油紙傘 `ali_kitchen__patched_umbrella` | 1（2） | 白邊：外圈 28% 是亮的；該動沒動：碰到會晃 | 0.92 | 阿梨家的傘 | 碰到有反應 |
| 4 | 鐵欄收款窗口 `yong_hideout__teller_cage` | 1（2） | 大小：現在 1.76 公尺，應該 2.2 公尺；白邊：外圈 17% 是亮的 | 2.2 | 繳錢的窗口 | 靜止：只有燈光 |
| 4 | 公用委託終端 `revival_lounge__commission_terminal` | 1（2） | 白邊：外圈 29% 是亮的；該動沒動：螢幕掃描 | 1.41 | 看委託 | 自己會動 |
| 4 | 公共通知終端 `mezzanine__notice_terminal` | 1（3） | 白邊：外圈 28% 是亮的；該動沒動：螢幕掃描 | 1.41 | 看公共通知 | 自己會動 |
| 4 | 聲音鎖面板 `basement_door__voice_lock` | 1（5） | 大小：現在 0.62 公尺，應該 0.3 公尺 | 0.3 | 聲音鎖 | 可以互動 |
| 4 | 手續費帳本 `basement__fee_ledger` | 1（5） | 大小：現在 0.35 公尺，應該 0.22 公尺 | 0.22 | 帳本 | 靜止 |
| 4 | 屋頂的大碟 `broadcast_roof__roof_dish` | 1（6） | 白邊：外圈 33% 是亮的；該動沒動：裂片會晃 | 2.64 | 廢棄的大碟 | 靜止 |
| 4 | 拖鞋與踏墊 `pawnshop_bathroom__slippers_mat` | 1（6） | 大小：現在 0.48 公尺，應該 0.25 公尺 | 0.25 | 老K和凜的拖鞋 | 靜止 |
| 3 | 忽明忽暗的路燈 `anchor_phone_booth__flicker_lamp_post` | 3（1、5、6） | 白邊：外圈 24% 是亮的 | 2.99 | 路燈，快壞了 | 自己會動 |
| 3 | 電視天線叢 `rooftop__antenna_forest` | 3（1、2、4） | 白邊：外圈 25% 是亮的 | 3.17 | 整棟樓的天線 | 自己會動 |
| 3 | 雨窗 `window_rain` | 3（1） | 顏色比場景鮮豔 | 1.32 | 房間的窗 | 自己會動：玻璃上的雨 |
| 3 | 候診室的蕨類 `clinic__fern_pot` | 3（3、4） | 白邊：外圈 19% 是亮的 | 0.97 | 候診室的植物 | 碰到有反應 |
| 3 | 掛號窗口 `clinic__reception_window` | 3（3、4、6） | 白邊：外圈 20% 是亮的 | 2.77 | 掛號的地方 | 靜止 |
| 3 | 閱覽桌與公開報表 `clinic__reading_desk` | 3（3、4、6） | 白邊：外圈 19% 是亮的 | 1.32 | 給民眾看報表的位子 | 靜止：只有燈光 |
| 3 | 訓練器的電瓶推車 `pawnshop_front__trainer_power_cart` | 1（1） | 白邊：外圈 19% 是亮的；該動沒動：指示燈 | 0.75 | 供電給訓練器 | 自己會動 |
| 3 | 疊起來的塑膠椅 `dawn_noodle_stall__stool_stack` | 1（1） | 白邊：外圈 18% 是亮的；紫邊；顏色比場景鮮豔 | 1.06 | 收起來的椅子 | 碰到有反應 |
| 3 | 窗與晾著的圍裙 `ali_kitchen__window_apron` | 1（2） | 顏色比場景鮮豔；該動沒動：圍裙輕擺 | 1.06 | 晾圍裙 | 自己會動 |
| 3 | 牆上的調味料架 `ali_kitchen__spice_shelf` | 1（2） | 白邊：外圈 17% 是亮的；該動沒動：勺子會晃 | 0.62 | 煮麵用的調味料 | 碰到有反應 |
| 3 | 乾燥作業桌 `dock_warehouse__drying_desk` | 1（2） | 白邊：外圈 16% 是亮的；該動沒動：桌邊風扇轉動 | 1.32 | 烘乾泡水文件 | 自己會動 |
| 3 | 攤位許可公告板 `neon_market__permit_board` | 1（2） | 大小：現在 1.23 公尺，應該 1.7 公尺 | 1.7 | 攤位許可 | 靜止 |
| 3 | 排隊的紅龍柱 `gate_hall__queue_stanchions` | 1（3） | 紫邊；該動沒動：繩子會晃 | 0.88 | 排隊動線 | 碰到有反應 |
| 3 | 換證機 `gate_hall__pass_kiosk` | 1（3） | 白邊：外圈 23% 是亮的；該動沒動：螢幕掃描 | 1.5 | 換證 | 自己會動 |
| 3 | 櫃檯的塑膠凳 `gate_hall__desk_stool` | 1（3） | 顏色比場景鮮豔；該動沒動：碰到會晃 | 0.39 | 守門人坐的凳子 | 碰到有反應 |
| 3 | 守門人的崗亭 `gate_hall__guard_booth` | 1（3） | 大小：現在 2.02 公尺，應該 2.4 公尺 | 2.4 | 守門人值班 | 靜止：只有燈光 |
| 3 | 管線閥門組 `mezzanine__pipe_manifold` | 1（3） | 白邊：外圈 19% 是亮的；該動沒動：接頭漏氣 | 2.64 | 閥門與壓力表 | 自己會動 |
| 3 | 卡在欄杆邊的識別證 `common__staff_badge` | 1（3） | 大小：現在 0.24 公尺，應該 0.18 公尺 | 0.18 | 有人掉的識別證 | 可以互動 |
| 3 | 掛勾上的舊圍巾 `nursing_ward__scarf` | 1（4） | 紫邊；該動沒動：碰到會晃 | 1.06 | 棠的圍巾 | 碰到有反應 |
| 3 | 冷卻池水位標桿 `broadcast_outside__pond_gauge_pole` | 1（6） | 白邊：外圈 30% 是亮的；紫邊 | 2.11 | 看水位 | 可以互動 |
| 2 | 破傘與兩杯茶 `rooftop__torn_umbrella_tea` | 2（1、2） | 白邊：外圈 21% 是亮的 | 1.9 | 頂樓喝茶的地方，傘撐在桌邊 | 自己會動 |
| 2 | 廢棄的推車與工具箱 `mezzanine__abandoned_cart` | 2（1） | 白邊：外圈 23% 是亮的 | 0.88 | 維修做到一半丟下的推車 | 靜止 |
| 2 | 堆高機 `forklift` | 2（1、2） | 白邊：外圈 19% 是亮的 | 1.93 | 倉庫搬貨用，停在走道邊 | 自己會動 |
| 2 | 蔬果攤 `neon_market__produce_stall` | 2（2） | 白邊：外圈 19% 是亮的 | 2.15 | 蔬果攤 | 自己會動 |
| 2 | 擴音喇叭桿 `harbor_plaza__loudspeaker_pole` | 2（3、6） | 白邊：外圈 16% 是亮的 | 3.17 | 廣場廣播 | 自己會動 |
| 2 | 放水區塊控制盤 `sluice_hall__release_console` | 2（3、6） | 白邊：外圈 22% 是亮的 | 1.23 | 控制放水 | 可以互動 |
| 2 | 廢料堆 `abandoned_factory__scrap_pile` | 2（4） | 白邊：外圈 16% 是亮的 | 0.97 | 拆下來等賣的廢鐵 | 靜止 |
| 2 | 辦公桌與檯燈 `factory_office__desk_with_ledger` | 2（4、5） | 白邊：外圈 20% 是亮的 | 1.2 | 廠長的桌子 | 自己會動 |
| 2 | 鐵網階梯 `mezzanine__grating_stairs` | 2（5、6） | 白邊：外圈 16% 是亮的 | 2.46 | 上夾層的樓梯 | 靜止 |
| 2 | 粗電纜捲盤 `broadcast_outside__cable_reel` | 2（6） | 白邊：外圈 17% 是亮的 | 0.88 | 拉到廣播站的臨時電纜 | 靜止 |
| 2 | 屋頂的探照燈柱（照整片屋面） `broadcast_roof__flood_mast` | 2（6） | 白邊：外圈 16% 是亮的 | 3.52 | 照整片屋面 | 自己會動 |
| 2 | 備份狀態燈箱 `anchor_phone_booth__backup_kiosk` | 1（1） | 白邊：外圈 39% 是亮的 | 1.23 | 查備份狀態 | 自己會動 |
| 2 | 冷氣室外機堆 `rain_chase_alley__ac_stack` | 1（1） | 該動沒動：風扇轉動、滴水 | 2.11 | 整棟樓的冷氣外機 | 自己會動 |
| 2 | 盆栽與小燈串 `revival_lounge__corner_plant_string_lights` | 1（1） | 白邊：外圈 16% 是亮的；顏色比場景鮮豔 | 1.49 | 酒吧角落的植物 | 自己會動 |
| 2 | 貼滿標籤的高貨架 `pawnshop_front__tag_shelf` | 1（1） | 白邊：外圈 33% 是亮的 | 2.11 | 押品架 | 靜止 |
| 2 | 紙箱貓窩 `dawn_noodle_stall__cat_box_bed` | 1（1） | 白邊：外圈 53% 是亮的 | 0.42 | 貓在睡 | 碰到有反應 |
| 2 | 拉下的小店鐵門 `dawn_noodle_stall__shop_shutter_dawn` | 1（1） | 白邊：外圈 45% 是亮的 | 4.2 | 還沒開門的店 | 碰到有反應 |
| 2 | 浮標燈 `night_harbor__buoy_lamp` | 1（1） | 白邊：外圈 39% 是亮的 | 1.14 | 碼頭邊界 | 自己會動 |
| 2 | 晾衣架 `clothesline` | 1（1） | 白邊：外圈 30% 是亮的 | 1.58 | 住戶曬衣 | 自己會動 |
| 2 | 半掉的招牌鋼架 `harbor_street__broken_sign_frame` | 1（1） | 該動沒動：鬆脫的鐵片會晃 | 2.29 | 招牌拆了一半 | 靜止 |
| 2 | 油桶堆 `barrels` | 1（1） | 該動沒動：子彈打到有悶響與火花 | 0.84 | 柴油桶 | 碰到有反應 |
| 2 | 水底的踏板開關 `dock_warehouse__floor_switch_plate` | 1（1） | 白邊：外圈 27% 是亮的 | 0.48 | 水底的開關 | 自己會動 |
| 2 | 一張小桌與兩張凳 `ali_kitchen__small_table` | 1（2） | 白邊：外圈 28% 是亮的 | 0.7 | 阿梨吃飯的桌子 | 靜止 |
| 2 | 洗碗池與晾碗架 `ali_kitchen__sink_drying_rack` | 1（2） | 該動沒動：水龍頭滴水 | 1.19 | 洗碗 | 自己會動 |
| 2 | 湯鍋與單口爐 `ali_kitchen__soup_stove` | 1（2） | 白邊：外圈 29% 是亮的 | 1.06 | 煮湯 | 自己會動 |
| 2 | 沙袋牆 `flood_street__sandbag_wall` | 1（2） | 白邊：外圈 36% 是亮的 | 0.79 | 擋淹水 | 靜止 |
| 2 | 錢袋與錢箱 `yong_hideout__money_sacks` | 1（2） | 白邊：外圈 42% 是亮的 | 0.7 | 收來的錢 | 靜止 |
| 2 | 沒寄出去的催收單 `common__unsent_dunning_letters` | 1（2） | 白邊：外圈 31% 是亮的 | 0.18 | 沒寄出去的單子 | 靜止 |
| 2 | 阿勇的帳房大桌 `yong_hideout__banker_desk` | 1（2） | 白邊：外圈 33% 是亮的 | 1.2 | 阿勇算帳 | 自己會動 |
| 2 | 債務簿牆 `yong_hideout__ledger_wall` | 1（2） | 白邊：外圈 33% 是亮的 | 2.02 | 所有人的債 | 靜止 |
| 2 | 客人簿與矮桌 `guest_book_room__guest_book_table` | 1（2） | 白邊：外圈 31% 是亮的 | 0.66 | 客人留言 | 自己會動 |
| 2 | 租攤視窗 `neon_market__rent_window` | 1（2） | 白邊：外圈 26% 是亮的 | 2.1 | 租攤位 | 靜止：只有燈光 |
| 2 | 旋轉廣告燈柱 `neon_market__ad_pillar` | 1（2） | 白邊：外圈 36% 是亮的 | 2.64 | 廣告 | 自己會動 |
| 2 | 拆開的老收音機 `radio_workbench__radio_open_bench` | 1（2） | 白邊：外圈 36% 是亮的 | 0.88 | 拆開修的收音機 | 自己會動 |
| 2 | 屋頂小天窗 `rooftop__skylight_hatch` | 1（2） | 白邊：外圈 44% 是亮的 | 0.62 | 頂樓天窗 | 自己會動 |
| 2 | 生命徵象監視器 `revival_room__vitals_monitor` | 1（3） | 白邊：外圈 31% 是亮的 | 1.14 | 看生命徵象 | 自己會動 |
| 2 | 列印槽控制台 `revival_room__restore_control_panel` | 1（3） | 白邊：外圈 44% 是亮的 | 1.06 | 控制復原 | 自己會動 |
| 2 | 貼編號的保溫杯 `common__numbered_thermos_cups` | 1（3） | 白邊：外圈 22% 是亮的；紫邊 | 0.24 | 值班的人各一個 | 靜止 |
| 2 | 門禁閘 `gate_hall__scanner_gate` | 1（3） | 該動沒動：刷卡燈 | 1.19 | 進塔的門禁 | 自己會動 |
| 2 | 接縫滲下來的水痕 `common__seep` | 1（3） | 該動沒動：水滴 | 1.7 | 樓板接縫滲水 | 自己會動 |
| 2 | 觀景框 `sunlit_district__viewing_frame` | 1（3） | 白邊：外圈 62% 是亮的 | 1.49 | 看風景的框 | 靜止 |
| 2 | 街頭立鐘 `sunlit_district__street_clock` | 1（3） | 該動沒動：指針 | 2.64 | 街上看時間 | 自己會動 |
| 2 | 公文取件格 `tianqiong_corridor__petition_box` | 1（3） | 白邊：外圈 34% 是亮的 | 1.32 | 投公文 | 靜止 |
| 2 | 空調維修口與工作單 `common__ac_service_hatch` | 1（3） | 白邊：外圈 53% 是亮的 | 0.41 | 空調維修口 | 靜止 |
| 2 | 泵室總配電盤 `sluice_hall__main_switchboard` | 1（3） | 白邊：外圈 33% 是亮的 | 1.85 | 泵室總電源 | 自己會動 |
| 2 | 打翻的油桶 `abandoned_factory__oil_drum_spill` | 1（4） | 白邊：外圈 16% 是亮的；顏色比場景鮮豔 | 0.79 | 打翻的油 | 靜止 |
| 2 | 牆上的管線 `rain_chase_alley__wall_pipe_run` | 1（4） | 該動沒動：水龍頭滴水 | 2.64 | 牆上的水管與電線 | 自己會動 |
| 2 | 舊雨靴與水桶 `basement_door__junk_pile` | 1（4） | 白邊：外圈 28% 是亮的 | 0.7 | 雨天用具 | 靜止 |
| 2 | 掉下來的線槽 `abandoned_factory__fallen_cable_tray` | 1（4） | 該動沒動：電線會晃 | 1.76 | 線槽掉下來 | 碰到有反應 |
| 2 | 廚房門邊的掛鉤 `ch4_note__coat_hooks` | 1（4） | 該動沒動：衣服會晃 | 0.87 | 掛衣服 | 碰到有反應 |
| 2 | 折起的輪椅 `nursing_ward__folded_wheelchair` | 1（4） | 白邊：外圈 25% 是亮的 | 0.88 | 輪椅收在牆邊 | 靜止 |
| 2 | 漏水的管接頭 `basement_door__leaking_pipe` | 1（5） | 白邊：外圈 33% 是亮的 | 1.14 | 地下室漏水 | 自己會動 |
| 2 | 一疊給她的錢 `basement__cash_envelopes` | 1（5） | 白邊：外圈 39% 是亮的 | 0.25 | 給凜的錢 | 靜止 |
| 2 | 水泥小階梯 `basement_door__concrete_steps` | 1（5） | 白邊：外圈 29% 是亮的 | 0.62 | 下地下室 | 靜止 |
| 2 | 錨點電話亭（暖燈） `anchor_phone_booth__phone_booth_warm` | 1（5） | 白邊：外圈 33% 是亮的 | 2.2 | 錨點電話 | 可以互動 |
| 2 | 阿梨家的黃窗 `rain_chase_alley__ali_window` | 1（6） | 白邊：外圈 37% 是亮的 | 1.14 | 阿梨在家 | 自己會動 |
| 2 | 沙袋與擋水板 `broadcast_outside__sandbag_barrier` | 1（6） | 白邊：外圈 30% 是亮的 | 0.79 | 擋水 | 靜止 |
| 2 | 避雨的帆布棚 `broadcast_roof__storm_shelter` | 1（6） | 白邊：外圈 35% 是亮的 | 2.2 | 屋頂值班的人避雨 | 自己會動 |
| 2 | 屋頂排氣管 `broadcast_roof__exhaust_vent` | 1（6） | 白邊：外圈 42% 是亮的 | 1.32 | 排氣 | 自己會動 |
| 2 | 玻璃罩下的錨椅 `broadcast_roof__glass_dome_chair` | 1（6） | 白邊：外圈 63% 是亮的 | 1.49 | 錨椅 | 自己會動 |
| 2 | 冒火花的接線箱 `broadcast_roof__sparking_box` | 1（6） | 白邊：外圈 40% 是亮的 | 1.06 | 淋雨短路 | 自己會動 |
| 2 | 洗衣籃 `pawnshop_bathroom__laundry_basket` | 1（6） | 白邊：外圈 33% 是亮的 | 0.57 | 洗衣籃 | 靜止 |
| 2 | 調音台 `recording_booth__mixing_console` | 1（6） | 白邊：外圈 31% 是亮的 | 0.88 | 調音 | 自己會動 |
| 2 | 吸音棉牆片 `recording_booth__foam_panels` | 1（6） | 白邊：外圈 72% 是亮的 | 1.58 | 吸音 | 靜止 |
| 2 | 點滴架與生命監視器 `nursing_ward__heart_monitor_stand` | 1（6） | 白邊：外圈 42% 是亮的 | 1.67 | 點滴 | 可以互動 |
| 1 | 鐵捲門與塗鴉 `anchor_phone_booth__shutter_graffiti` | 1（1） | 白邊：外圈 18% 是亮的 | 1.93 | 停業的店 | 自己會動 |
| 1 | 破舊的海報牆 `anchor_phone_booth__poster_wall` | 1（1） | 白邊：外圈 19% 是亮的 | 1.93 | 被貼了很多層的牆 | 碰到有反應 |
| 1 | 復原餐餐車 `revival_lounge__meal_cart` | 1（1） | 白邊：外圈 21% 是亮的 | 1.06 | 復原餐 | 自己會動 |
| 1 | 試貨記分黑板 `pawnshop_front__range_tally_board` | 1（1） | 顏色比場景鮮豔 | 0.79 | 記試槍成績 | 靜止 |
| 1 | 卡式錄音機 `radio_workbench__cassette_deck` | 1（1） | 白邊：外圈 22% 是亮的 | 0.62 | 老K聽的卡帶 | 自己會動 |
| 1 | 掛著的小燈籠 `dawn_noodle_stall__hanging_lantern` | 1（1） | 顏色比場景鮮豔 | 0.7 | 麵攤的燈籠 | 自己會動 |
| 1 | 被收帳人鎖上的攤子 `harbor_street__chained_stall` | 1（1） | 白邊：外圈 21% 是亮的 | 1.9 | 被收帳人鎖住 | 碰到有反應 |
| 1 | 看門狗的充電座 `dock_warehouse__watchdog_dock` | 1（1） | 白邊：外圈 17% 是亮的 | 1.76 | 看門狗充電 | 自己會動 |
| 1 | 抽水機與軟管 `dock_warehouse__water_pump` | 1（1） | 白邊：外圈 25% 是亮的 | 1.06 | 抽走倉庫的水 | 可以互動 |
| 1 | 停著的小速克達 `harbor_street__parked_scooter` | 1（2） | 白邊：外圈 23% 是亮的 | 1.06 | 外送員的車 | 自己會動 |
| 1 | 三盞吊燈 `yong_hideout__pendant_bulbs` | 1（2） | 白邊：外圈 18% 是亮的 | 0.88 | 帳房的燈 | 自己會動 |
| 1 | 收起的橋梯 `dock_warehouse__bridge_ladder_up` | 1（2） | 白邊：外圈 17% 是亮的 | 1.41 | 收起的橋梯 | 可以互動 |
| 1 | 代收簿與簽收檯 `dock_warehouse__collection_book_stand` | 1（2） | 白邊：外圈 22% 是亮的 | 1.01 | 簽收貨物 | 靜止 |
| 1 | 漁網堆 `night_harbor__fishing_nets_pile` | 1（2） | 白邊：外圈 18% 是亮的 | 1.14 | 漁民晾網 | 自己會動 |
| 1 | 醒來的人的寄放架 `common__name_cubby_shelf` | 1（2） | 白邊：外圈 17% 是亮的 | 0.79 | 醒來的人寄放東西 | 靜止 |
| 1 | 舊電視攤 `neon_market__tv_stack_stall` | 1（2） | 白邊：外圈 15% 是亮的 | 1.58 | 賣舊電視 | 自己會動 |
| 1 | 碼頭的濕長椅 `night_harbor__harbor_bench_wet` | 1（2） | 白邊：外圈 18% 是亮的 | 0.79 | 碼頭等船 | 靜止 |
| 1 | 木凳與靠墊 `radio_workbench__worn_stool` | 1（2） | 白邊：外圈 24% 是亮的 | 0.62 | 修收音機坐的 | 靜止 |
| 1 | 收起的廣場外梯 `harbor_plaza__outer_ladder_up` | 1（3） | 白邊：外圈 22% 是亮的 | 1.32 | 收起的梯子 | 可以互動 |
| 1 | 排水輪 `sluice_hall__drain_wheel` | 1（3） | 白邊：外圈 24% 是亮的 | 1.23 | 排水的手輪 | 可以互動 |
| 1 | 泵室配電盤 `sluice_hall__branch_panel_closed` | 1（3） | 白邊：外圈 23% 是亮的 | 1.32 | 泵室配電 | 可以互動 |
| 1 | 落地大植物 `clearwater__tall_floor_plant` | 1（3） | 白邊：外圈 17% 是亮的 | 1.67 | 接待室的植物 | 碰到有反應 |
| 1 | 探訪椅與探訪袋 `nursing_ward__visitor_chair` | 1（4） | 白邊：外圈 17% 是亮的 | 1.06 | 探病 | 靜止 |
| 1 | 錨椅 `basement__anchor_chair` | 1（5） | 白邊：外圈 16% 是亮的 | 1.14 | 錨椅 | 自己會動 |
| 1 | 鋪在樓梯上的灰外套 `basement_door__grey_coat_on_steps` | 1（5） | 白邊：外圈 22% 是亮的 | 0.88 | 灰外套鋪在樓梯上 | 靜止 |
| 1 | 灰衣掛桿 `basement_door__coat_rail` | 1（5） | 白邊：外圈 17% 是亮的 | 1.67 | 剛從雨裡回來的外套 | 自己會動 |
| 1 | 天線塔 `broadcast_outside__antenna_tower` | 1（6） | 白邊：外圈 21% 是亮的 | 6.16 | 廣播站天線 | 自己會動 |
| 1 | 拉線桅桿 `broadcast_roof__guy_mast` | 1（6） | 白邊：外圈 22% 是亮的 | 3.69 | 天線桿 | 自己會動 |
| 1 | 避雷針桿 `broadcast_roof__lightning_mast` | 1（6） | 白邊：外圈 20% 是亮的 | 3.96 | 避雷 | 自己會動 |
| 1 | 磁吸線圈塔 `broadcast_roof__magnet_coil` | 1（6） | 白邊：外圈 15% 是亮的 | 2.46 | 磁吸線圈 | 自己會動 |
| 1 | 增援上屋頂的鐵網階梯 `broadcast_roof__reinforcement_stairs` | 1（6） | 白邊：外圈 16% 是亮的 | 2.46 | 上屋頂的樓梯 | 靜止 |
| 1 | 屋頂這一側收起鎖著的檢修梯 `broadcast_roof__ladder_head` | 1（6） | 白邊：外圈 22% 是亮的 | 1.32 | 收起的檢修梯 | 可以互動 |
| 1 | 復原申請亭 `harbor_plaza__apply_kiosk` | 1（6） | 顏色比場景鮮豔 | 1.93 | 申請復原 | 自己會動 |
| 1 | 廣場大螢幕 `harbor_plaza__plaza_screen` | 1（6） | 顏色比場景鮮豔 | 2.46 | 廣播 | 自己會動 |
| 1 | 廣播牌的面板 `harbor_plaza__screen_page_1` | 1（6） | 顏色比場景鮮豔 | 1.64 | 大螢幕的內容 | 可以互動 |
| 1 | 廣播牌的面板 `harbor_plaza__screen_pages_2_3` | 1（6） | 顏色比場景鮮豔 | 1.64 | 大螢幕的內容 | 可以互動 |
| 1 | 屏風 `guest_book_room__folding_screen` | 1（6） | 紫邊 | 1.58 | 隔開客房 | 靜止 |
| 1 | 洗手台與圓鏡 `pawnshop_bathroom__sink_mirror` | 1（6） | 白邊：外圈 15% 是亮的 | 1.49 | 洗手台 | 靜止 |
| 1 | 小板凳與臉盆 `pawnshop_bathroom__bath_stool_basin` | 1（6） | 紫邊 | 0.53 | 洗澡坐的 | 可以互動 |
| 1 | 鑄鐵浴缸 `pawnshop_bathroom__clawfoot_tub` | 1（6） | 白邊：外圈 23% 是亮的 | 0.75 | 放熱水 | 自己會動 |
| 1 | 毛玻璃小窗 `pawnshop_bathroom__frosted_bath_window` | 1（6） | 白邊：外圈 19% 是亮的 | 0.79 | 浴室的窗 | 自己會動 |
| 1 | 木凳 `radio_workbench__worn_stool_alone` | 1（6） | 白邊：外圈 21% 是亮的 | 0.62 | 老K的凳子 | 可以互動 |
| 1 | 「麵」小霓虹招牌 `rain_chase_alley__alley_neon_noodle` | 1（6） | 白邊：外圈 22% 是亮的 | 1.06 | 麵店招牌 | 自己會動 |
| 1 | 牆上的粉筆箭頭 `rain_chase_alley__chalk_arrow_wall` | 1（6） | 白邊：外圈 17% 是亮的 | 0.88 | 指近路 | 靜止 |
| 1 | 放下一半的逃生梯 `rain_chase_alley__hanging_fire_ladder` | 1（6） | 白邊：外圈 22% 是亮的 | 2.64 | 放到一半的逃生梯 | 碰到有反應 |
| 1 | 巷子的垃圾箱 `rain_chase_alley__alley_dumpster` | 1（6） | 白邊：外圈 18% 是亮的 | 1.14 | 巷子的垃圾箱 | 靜止 |
| 1 | 播音高腳凳 `recording_booth__booth_stool` | 1（6） | 白邊：外圈 17% 是亮的 | 0.7 | 播音員坐的 | 靜止 |
| 1 | 錄音室觀察窗 `recording_booth__glass_window` | 1（6） | 顏色比場景鮮豔 | 1.06 | 看錄音室 | 自己會動 |
| — | 橫向管線 `pipe_horizontal` | 32（1） | — | 0.2 | 沿牆走的給水管，兩端接進牆或直管 | 靜止 |
| — | 纏膜棧板 `dock_warehouse__wrapped_pallets` | 15（1、2） | — | 1.23 | 貨主還沒來領的貨，倉庫與碼頭堆貨處 | 碰到有反應 |
| — | 門口的傘架 `harbor_street__umbrella_stand` | 12（1、2、3、4、5、6） | — | 0.88 | 進門放濕傘的地方，門邊 | 碰到有反應 |
| — | 直立管線 `pipe_vertical` | 11（1） | — | 1.88 | 樓板之間的直管，上下接橫管 | 靜止 |
| — | 配電盤 `abandoned_factory__power_panel` | 7（1、4、6） | — | 1.49 | 這一區的配電盤，管線接到牆上 | 可以互動 |
| — | 掛滿工具的洞洞板 `radio_workbench__pegboard_tools` | 6（1、2、3、4、5、6） | — | 0.72 | 工作檯後面的工具牆 | 靜止 |
| — | 兩副碗筷的小餐桌 `pawnshop_kitchen__dining_table` | 6（1、2、3、4、5、6） | — | 0.97 | 老K和凜吃飯的桌子 | 碰到有反應 |
| — | 「今天的」飯菜與標籤 `pawnshop_kitchen__lunch_left_for_today` | 6（1、2、3、4、5、6） | — | 0.18 | 老K留給凜的飯 | 自己會動 |
| — | 紙罩吊燈 `pawnshop_kitchen__paper_shade_lamp` | 6（1、2、3、4、5、6） | — | 0.7 | 餐桌上方的燈 | 自己會動 |
| — | 爐子上方的油煙痕 `common__soot` | 6（1、2、3、4、5、6） | — | 1.82 | 爐子長年燻出來的 | 靜止 |
| — | 燒水的鐵爐與壺 `pawnshop_kitchen__kettle_stove` | 6（1、2、3、4、5、6） | — | 0.84 | 燒水煮茶 | 自己會動 |
| — | 貼滿紙條的老冰箱 `pawnshop_kitchen__old_fridge` | 6（1、2、3、4、5、6） | — | 1.41 | 家裡的冰箱 | 碰到有反應 |
| — | 日曆 `pawnshop_kitchen__tear_off_calendar` | 6（1、2、3、4、5、6） | — | 0.38 | 老K每天撕一張 | 靜止 |
| — | 兩個人的碗架 `pawnshop_kitchen__bowl_shelf` | 6（1、2、3、4、5、6） | — | 0.7 | 兩個人的碗 | 靜止 |
| — | 吊著的燈泡 `pawnshop_front__hanging_bulb` | 6（1） | — | 0.79 | 照走道的燈泡 | 自己會動 |
| — | 吊鏈與吊鉤 `dock_warehouse__hoist_chain` | 6（1、2） | — | 2.81 | 倉庫吊貨的吊鏈，掛在天花板 | 自己會動 |
| — | 垃圾袋堆 `anchor_phone_booth__trash_bags` | 5（1、2、3、4） | — | 0.79 | 巷子等清運的垃圾 | 碰到有反應 |
| — | 圓桌與高腳凳 `revival_lounge__round_table_stools` | 5（1、2、4、5） | — | 0.88 | 客人坐的位子 | 自己會動 |
| — | 破掉的鋼窗 `abandoned_factory__sash_window_bank` | 5（4） | — | 2.02 | 廠房原本的採光窗，玻璃被打破 | 靜止 |
| — | 候診椅排 `clinic__waiting_chairs` | 4（1、3、4、6） | — | 0.86 | 等叫號的人坐 | 靜止 |
| — | 復原申請排隊牌 `harbor_street__restore_queue_sign` | 4（1、2、5） | — | 1.58 | 排隊的人看的牌子 | 自己會動 |
| — | 垂掛的線纜束 `mezzanine__hanging_cables` | 4（1、3） | — | 1.93 | 沒收好的線，掛在線槽下 | 自己會動 |
| — | 設施管線 `facility_pipes` | 4（1） | — | 0.45 | 設施的主管線，兩端接進牆 | 靜止 |
| — | 拆走螢幕留下的印子 `common__mark_screen` | 4（3、4、6） | — | 1.23 | 螢幕被拆走，只剩印子 | 靜止 |
| — | 拆掉機器後剩下的配線 `common__conduit_cut` | 4（3、4） | — | 1.7 | 機器被拆走，只剩管線 | 靜止 |
| — | 點唱機 `revival_lounge__jukebox` | 3（1、4、5） | — | 1.41 | 酒吧的點唱機 | 自己會動 |
| — | 發光酒瓶牆架 `revival_lounge__bottle_wall_shelf` | 3（1、4、5） | — | 1.32 | 酒架燈管 | 自己會動 |
| — | 兩面碟型天線 `rooftop__dish_pair` | 3（1、2、4） | — | 1.41 | 頂樓的衛星碟 | 自己會動 |
| — | 電線桿與纏結的電線 `harbor_street__pole_wire_knot` | 3（1、2） | — | 3.96 | 附近幾棟樓的電線 | 碰到有反應 |
| — | 搬走置物櫃留下的印子 `common__mark_lockers` | 3（2、4） | — | 1.64 | 置物櫃搬走的印子 | 靜止 |
| — | 雨窗 `nursing_ward__rain_window_wide` | 3（3、4） | — | 1.93 | 病房的窗 | 自己會動 |
| — | 棠的床邊櫃 `nursing_ward__bedside_locker` | 3（3、4） | — | 0.97 | 棠的東西 | 靜止 |
| — | 廣場貨梯 `harbor_plaza__freight_lift` | 3（3、6） | — | 2.37 | 廣場到下面的貨梯 | 可以互動 |
| — | 公布欄 `factory_office__bulletin_board` | 3（4） | — | 0.97 | 辦公室公告 | 靜止 |
| — | 病房的空床 `nursing_ward__ward_bed` | 3（4、6） | — | 0.84 | 空出來的病床 | 可以互動 |
| — | 射擊線的試貨桌 `pawnshop_front__range_bench` | 2（1） | — | 1.21 | 試槍時放彈匣 | 碰到有反應 |
| — | 牆上的舊靶紙架 `pawnshop_front__range_target_rack` | 2（1） | — | 0.97 | 換下來的靶紙 | 碰到有反應 |
| — | 生鏽的水塔 `rooftop__rusty_water_tank` | 2（1、2） | — | 2.99 | 整棟樓的水塔 | 自己會動 |
| — | 折疊椅與紙箱 `rooftop__folding_chairs_boxes` | 2（1、2） | — | 0.97 | 頂樓聚會用完收在牆邊 | 碰到有反應 |
| — | 棧板堆 `pallet_stack` | 2（1） | — | 1.32 | 空棧板疊在牆邊 | 靜止 |
| — | 維修備料櫃 `sluice_hall__maintenance_locker` | 2（1、3） | — | 1.67 | 維修工的櫃子 | 靜止 |
| — | 貼在櫃門上的值班表 `common__taped_duty_roster` | 2（1、3） | — | 0.41 | 值班表 | 靜止 |
| — | 大型換氣扇 `mezzanine__exhaust_fan` | 2（1、3） | — | 2.11 | 廠房排風 | 自己會動 |
| — | 等候長椅 `gate_hall__waiting_bench` | 2（2、3） | — | 0.79 | 等車等叫號 | 靜止 |
| — | 只剩紙角的公告框 `common__notice_frame` | 2（2、4） | — | 0.79 | 公告被撕走 | 靜止 |
| — | 花槽與白花 `sunlit_district__flower_planters` | 2（3） | — | 0.7 | 向陽區的花 | 碰到有反應 |
| — | 廣場長椅 `harbor_plaza__plaza_benches` | 2（3、6） | — | 0.7 | 廣場的長椅 | 靜止 |
| — | 貨梯控制箱 `harbor_plaza__lift_control_box` | 2（3、6） | — | 1.14 | 叫貨梯 | 可以互動 |
| — | 停住的掛鐘 `factory_office__stopped_clock` | 2（4） | — | 0.48 | 停在停產那天，不走 | 靜止 |
| — | 樑柱碎塊 `abandoned_factory__fallen_beam_rubble` | 2（4） | — | 1.49 | 塌下來的樑 | 靜止 |
| — | 清理隊的白色裝備箱 `abandoned_factory__cleaner_gear_case` | 2（4） | — | 0.97 | 清理隊帶來的箱子 | 自己會動 |
| — | 檔案櫃 `factory_office__filing_cabinet` | 2（4、5） | — | 1.23 | 放員工資料 | 靜止 |
| — | 剝落的混凝土 `abandoned_factory__spalled_concrete` | 2（4） | — | 2.99 | 牆面剝落 | 靜止 |
| — | 小警示鐵牌 `abandoned_factory__danger_plate` | 2（4） | — | 0.44 | 警告標示 | 靜止 |
| — | 小暖爐 `basement__kerosene_heater` | 2（5） | — | 0.66 | 地下室取暖 | 自己會動 |
| — | 委託交接櫃 `handoff__commission_cabinet` | 1（1） | — | 1.67 | 接委託 | 可以互動 |
| — | 「讓每個人都有第二次」牆牌 `clinic__quote_plaque` | 1（1） | — | 0.97 | 診所的標語 | 靜止 |
| — | 霓虹酒杯招牌 `revival_lounge__neon_glass_sign` | 1（1） | — | 0.79 | 酒吧招牌 | 自己會動 |
| — | 守衛站槍架 `weapon_racks__guard_rack` | 1（1） | — | 1.35 | 守衛站放槍 | 靜止 |
| — | 收帳人的槍櫃 `weapon_racks__collector_cabinet` | 1（1） | — | 1.7 | 收帳人放槍 | 靜止 |
| — | 彈殼桶 `pawnshop_front__casing_bucket` | 1（1） | — | 0.44 | 裝彈殼 | 靜止 |
| — | 試貨場換氣扇 `pawnshop_front__range_exhaust_fan` | 1（1） | — | 1.17 | 排掉火藥味 | 自己會動 |
| — | 缺口的碗 `common__chipped_bowl` | 1（1） | — | 0.14 | 阿梨的碗 | 靜止 |
| — | 阿梨的小麵攤車 `dawn_noodle_stall__ali_noodle_cart` | 1（1） | — | 1.93 | 阿梨的麵攤 | 自己會動 |
| — | 矮桌與兩碗麵 `dawn_noodle_stall__noodle_bowls_table` | 1（1） | — | 0.98 | 客人的麵 | 可以互動 |
| — | 小燈串 `dawn_noodle_stall__dawn_string_lights` | 1（1） | — | 1.06 | 麵攤的燈 | 自己會動 |
| — | 「再來一次」看板 `harbor_street__rebirth_billboard` | 1（1） | — | 2.64 | 復原公司的看板 | 自己會動 |
| — | 歪掉的電線桿 `harbor_street__leaning_pole` | 1（1） | — | 3.78 | 地基泡壞歪掉 | 靜止 |
| — | 垮下的雨棚 `harbor_street__fallen_awning` | 1（1） | — | 2.02 | 垮掉的雨棚 | 碰到有反應 |
| — | 垂下的電纜 `cables_hang` | 1（1） | — | 1.41 | 沒收好的線 | 碰到有反應 |
| — | 小冰箱與電鍋 `ali_kitchen__small_fridge` | 1（2） | — | 1.14 | 家裡的冰箱 | 自己會動 |
| — | 牆上的手寫食譜與照片 `ali_kitchen__recipe_notes` | 1（2） | — | 0.53 | 食譜 | 靜止 |
| — | 雨傘販賣機 `harbor_street__umbrella_vending` | 1（2） | — | 1.67 | 賣傘 | 自己會動 |
| — | 隔離箱示意圖 `yong_hideout__isolation_diagram` | 1（2） | — | 0.88 | 阿勇的隔離箱圖 | 靜止 |
| — | 小薇的小床與兔子玩偶 `yong_hideout__xiaowei_bed` | 1（2） | — | 0.75 | 小薇的床 | 自己會動 |
| — | 小薇的椅子與黃傘 `yong_hideout__xiaowei_chair_umbrella` | 1（2） | — | 0.82 | 小薇坐的位子 | 可以互動 |
| — | 帳櫃 `yong_hideout__ledger_cabinet` | 1（2） | — | 1.85 | 帳本 | 靜止 |
| — | 通風窗 `ch2_medic_transport__vent_window` | 1（2） | — | 0.55 | 通風 | 靜止 |
| — | 落地紙燈 `guest_book_room__paper_floor_lamp` | 1（2） | — | 1.32 | 客房的燈 | 自己會動 |
| — | 寄放架裡的湯壺與字條 `common__soup_flask_note` | 1（2） | — | 0.18 | 留給人的湯 | 可以互動 |
| — | 合約與簽名台 `accounting_lobby__contract_stand` | 1（2） | — | 1.01 | 簽合約 | 靜止 |
| — | 熱水大茶桶 `neon_market__tea_urn` | 1（2） | — | 1.23 | 市場的公用茶水 | 自己會動 |
| — | 週年演說大螢幕 `neon_market__speech_screen` | 1（2） | — | 2.29 | 廣場的演說 | 自己會動 |
| — | 被剪斷的電線盒 `rooftop__cut_cable_box` | 1（2） | — | 1.32 | 被剪斷的線路 | 碰到有反應 |
| — | 報表櫃 `clinic__report_cabinet` | 1（3） | — | 1.67 | 診所報表 | 靜止 |
| — | 白板與便利貼 `control_room__whiteboard_notes` | 1（3） | — | 1.14 | 值班室討論 | 靜止 |
| — | 檢查桌與置物籃 `gate_hall__inspection_table` | 1（3） | — | 0.79 | 檢查隨身物品 | 靜止 |
| — | 門禁公告欄 `gate_hall__notice_board` | 1（3） | — | 0.88 | 門禁公告 | 靜止 |
| — | 守門人的櫃台 `clinic__gatekeeper_desk` | 1（3） | — | 1.06 | 守門人的櫃台 | 靜止 |
| — | 地上的光斑 `sun_patch` | 1（3） | — | 2.58 | 天窗的光 | 靜止：只有光 |
| — | 白色長椅 `sunlit_district__white_bench` | 1（3） | — | 0.75 | 向陽區休息 | 靜止 |
| — | 「耗損輕微」宣導海報 `clinic__public_rate_poster` | 1（3） | — | 1.14 | 宣導海報 | 靜止 |
| — | 巨幅畫像 `tianqiong_corridor__portrait_frame` | 1（3） | — | 1.76 | 畫像 | 靜止 |
| — | 走廊長凳 `tianqiong_corridor__sleek_bench` | 1（3） | — | 0.48 | 走廊等人 | 靜止 |
| — | 霧面玻璃隔間 `tianqiong_corridor__frosted_partition` | 1（3） | — | 2.29 | 隔開辦公室 | 靜止 |
| — | 雲的雕塑 `tianqiong_corridor__cloud_sculpture` | 1（3） | — | 1.32 | 擺設品 | 靜止 |
| — | 走廊的白色盆栽 `tianqiong_corridor__modern_planter` | 1（3） | — | 1.32 | 走廊的植物 | 碰到有反應 |
| — | 液壓推桿 `sluice_hall__hydraulic_piston` | 1（3） | — | 2.99 | 推閘門的油壓桿 | 靜止 |
| — | 地上的電線束 `control_room__cable_bundle_floor` | 1（3） | — | 0.48 | 臨時拉的線 | 靜止 |
| — | 冷凝水盆 `mezzanine__drip_basin` | 1（3） | — | 0.53 | 接冷凝水 | 自己會動 |
| — | 宣傳冊架與價目表 `clearwater__brochure_rack` | 1（3） | — | 1.14 | 宣傳冊 | 靜止 |
| — | 林小姐的接待桌 `clearwater__reception_desk` | 1（3） | — | 1.01 | 接待 | 靜止 |
| — | 窗邊的一把椅子 `clearwater__window_chair` | 1（3） | — | 0.88 | 等人的椅子 | 靜止 |
| — | 凜算窗戶方向的紙 `clearwater__sun_chart_notes` | 1（3） | — | 0.4 | 凜算的 | 靜止 |
| — | 白紗窗簾 `clearwater__white_curtains` | 1（3） | — | 2.11 | 窗簾 | 自己會動 |
| — | 雨聲機與床頭几 `clearwater__rain_sound_machine` | 1（3） | — | 0.66 | 放雨聲助眠 | 自己會動 |
| — | 窗台與舊硬幣 `clearwater__sill_with_coin` | 1（3） | — | 0.44 | 舊硬幣 | 可以互動 |
| — | 塌下來的屋頂 `abandoned_factory__collapsed_roof` | 1（4） | — | 4.04 | 屋頂塌了 | 自己會動 |
| — | 灰磚牆破口 `abandoned_factory__ruin_view_gray` | 1（4） | — | 2.64 | 牆破了，看得到外面 | 靜止 |
| — | 牆上的破洞 `abandoned_factory__ruin_view_brick` | 1（4） | — | 3.25 | 牆破了，看得到外面 | 靜止 |
| — | 撞壞的貨門 `abandoned_factory__dock_shutter_bent` | 1（4） | — | 2.2 | 被車撞壞 | 靜止 |
| — | 爆開的主管 `abandoned_factory__burst_main_pipe` | 1（4） | — | 2.29 | 爆管 | 自己會動 |
| — | 焊上的補丁板 `abandoned_factory__patched_plates` | 1（4） | — | 2.02 | 有人補過牆 | 靜止 |
| — | 棠 `nursing_ward__linden_seated` | 1（4） | — | 1.38 | 棠坐著等 | 靜止：劇情人物 |
| — | 護理推車 `nursing_ward__nurse_cart` | 1（4） | — | 0.88 | 護理師的推車 | 靜止 |
| — | 櫃台上的便條 `ch4_note__counter` | 1（4） | — | 0.21 | 老K的便條 | 靜止 |
| — | 失物招領紙箱 `common__lost_and_found_box` | 1（4） | — | 0.47 | 失物招領 | 靜止 |
| — | 側窗的床頭櫃 `nursing_ward__lamp_bedside_cabinet` | 1（4） | — | 0.97 | 床頭 | 靜止 |
| — | 行軍床與毯子 `basement__army_cot` | 1（5） | — | 0.53 | 老K睡的 | 靜止 |
| — | 收屍人名單 `basement__name_list_board` | 1（5） | — | 1.14 | 收屍人名單 | 靜止 |
| — | 讀取頭盔與支架 `basement__anchor_helmet` | 1（5） | — | 0.88 | 讀取頭盔 | 自己會動 |
| — | 醫護搬送床 `ch2_medic_transport__stretcher` | 1（5） | — | 0.97 | 送傷患 | 靜止 |
| — | 金屬置物櫃 `revival_room__steel_locker` | 1（5） | — | 1.58 | 放私人物品 | 靜止 |
| — | 手續費帳本 `pawnshop_front__fee_ledger_flat` | 1（5） | — | 0.13 | 帳本 | 靜止 |
| — | 門縫下的查驗通知 `pawnshop_front__door_notice` | 1（5） | — | 0.21 | 查驗通知 | 可以互動 |
| — | 雲蓋冷卻閥 `broadcast_outside__cooling_valve` | 1（6） | — | 1.58 | 冷卻閥 | 可以互動 |
| — | 帆布棚燈下的積水 `broadcast_roof__puddle_warm` | 1（6） | — | 0.08 | 積水 | 自己會動 |
| — | 映著天線紅燈的積水 `broadcast_roof__puddle_red` | 1（6） | — | 0.08 | 積水 | 自己會動 |
| — | 照護出口門燈前的積水 `broadcast_roof__puddle_door` | 1（6） | — | 0.08 | 積水 | 自己會動 |
| — | 公告欄上的公共稿 `harbor_plaza__notice_sheet` | 1（6） | — | 0.56 | 公告 | 靜止 |
| — | 公告欄上的公共稿 `harbor_plaza__notice_page_1` | 1（6） | — | 0.56 | 公告 | 可以互動 |
| — | 公告欄上的公共稿 `harbor_plaza__notice_pages_2_3` | 1（6） | — | 0.56 | 公告 | 可以互動 |
| — | 廣播牌的面板 `harbor_plaza__screen_panes` | 1（6） | — | 1.64 | 大螢幕的面板 | 靜止 |
| — | 毛巾架與暖燈 `pawnshop_bathroom__heat_lamp_rack` | 1（6） | — | 1.49 | 烘毛巾 | 可以互動 |
| — | 浴室扶手 `pawnshop_bathroom__grab_bar` | 1（6） | — | 0.15 | 老K站起來時扶的 | 靜止 |
| — | 瓦斯熱水器 `pawnshop_bathroom__gas_heater` | 1（6） | — | 0.88 | 燒熱水 | 自己會動 |
| — | 櫃台上攤開的筆記本 `pawnshop_front__open_notebook` | 1（6） | — | 0.16 | 筆記本 | 靜止 |
| — | 地下室門上的封條 `basement_door__seal_strips` | 1（6） | — | 0.51 | 封條 | 靜止 |
| — | 砧板與紅蘿蔔 `pawnshop_kitchen__carrot_board` | 1（6） | — | 0.31 | 切菜 | 靜止 |
| — | 桌燈 `recording_booth__recording_desk_lamp` | 1（6） | — | 0.66 | 看稿子的燈 | 自己會動 |
| — | 調音台麥克風 `recording_booth__desk_microphone` | 1（6） | — | 0.94 | 播音用 | 靜止 |
| — | 求救通話紅燈 `control_room__sos_panel` | 1（6） | — | 0.44 | 求救通話 | 自己會動 |
