# 美術文字清查清單

> 票：BG-139。規則見 [ART_TEXT.md](ART_TEXT.md)。第一次清查 2026-12-21，逐輪更新，範圍是 `art/` 底下除了 `guides/`（開發用的對位圖）以外的每一張圖。

判定四種：**正確**（留著）、**假字或錯字**（要修）、**太小讀不出來**（放到最大也看不出是字，建議順手改成線條）、**線條，非文字**（不修；看的人要看得出是線條，像字母或數字的就是假字）。欄位寫的是那個區域裡第一個出現的位置。

第四輪回頭重看：登記成「沒有字」的 677 張裡，挑出帶牌子、標籤、螢幕、錶面或紙張的 267 張再讀一次，新找到的補進下面各節。那次的倍率還是跟著圖的大小走，長邊超過六百像素的圖不到 1.5 倍，所以又漏了。

第五輪起改用固定倍率（做法見 ART_TEXT.md 的「讀圖的倍率」），登記檔每一列記著有沒有這樣讀過。**沒有這樣讀過的列，「沒有字」「只有線條」還不能當真**；張數由 `python tools/assets/text_review.py` 印出，每一輪往下減，這張票結束時必須是零。

沒列在這裡的圖登記為沒有字：人物立繪與其他角色部件、敵人、建築立面、地形材質、遠景天空、武器彈藥、道具圖示、小遊戲物件、程式圖示。

## 一、要修，依建議順序

還有 70 張有假字或錯字、7 張太小讀不出來。全部是裝飾，沒有非讀不可的字，都不用改關卡資料。沒寫處理方式的，一律改成同位置、同顏色的短線條，不留大片空白。過場背景正在一場一場換成從關卡照的，所以只當過場背景用的立繪排到最後：換完還有人引用的再修，沒人引用的移到第五節。

### 第 1 批：當舖（每一章都看得到）

部件都修完了，見第二節；過場背景在最後一批。

### 第 2 批：復原館

| 圖檔 | 用在哪裡 | 字的內容 | 判定 | 處理 |
|---|---|---|---|---|

### 第 3 批：第一、二章的街、電話亭與天台

| 圖檔 | 用在哪裡 | 字的內容 | 判定 | 處理 |
|---|---|---|---|---|
| `art/environment/scene_props/harbor_street/harbor_street__pole_wire_knot.png` | ch1_street 第 54 欄；ch2_loading 第 52 欄 | 傳單上太小看不清的字 | 太小讀不出來 |  |
| `art/environment/scene_props/harbor_street/harbor_street__chained_stall.png` | ch1_street 第 14 欄 | 三張紅海報假字 | 假字或錯字 |  |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__poster_wall.png` | ch1_booth_alley 第 28 欄 | 「再來一次」對；下半部碎紙與塗鴉有假英文 | 假字或錯字 |  |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__shutter_graffiti.png` | ch1_booth_alley 第 8 欄 | 鐵門噴字「欠…」後面三個不成字 | 假字或錯字 | 「欠」留下，後面改成塗掉的線條 |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__backup_kiosk.png` | ch1_booth_alley 第 51 欄 | 紅貼紙上的假字 | 假字或錯字 |  |
| `art/environment/scene_props/harbor_street/harbor_street__parked_scooter.png` | ch2_harbor_street 第 46 欄 | 置物箱貼紙假英文 | 假字或錯字 |  |
| `art/environment/scene_props/harbor_street/harbor_street__umbrella_vending.png` | ch2_harbor_street 第 9 欄 | 機身 6 張貼紙假字、假商標 | 假字或錯字 |  |
| `art/environment/scene_props/rooftop/rooftop__rusty_water_tank.png` | ch1_rooftop 第 44 欄；ch2_rooftop 第 44 欄 | 桶身白漆殘字像「E」 | 假字或錯字 | 抹成掉漆 |
| `art/environment/scene_props/clinic/clinic__quote_plaque.png` | ch1_handoff 第 26 欄 | 「讓每個人都有第二次。」對；下面簽名讀成「讓每一款」 | 假字或錯字 | 只清簽名 |
| `art/environment/scene_props/suo_boat/suo_boat__boat_umbrella.png` | 過場舞台 ch2_rooftop_watcher | 吊牌 | 太小讀不出來 |  |
| `art/environment/scene_props/neon_market/neon_market__debt_desk.png` | ch1_street 第 172 欄；ch2_market 第 28 欄；過場舞台 ch2_collection_desk | 紅色印章塊是假字 | 假字或錯字 |  |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__news_rack.png` | ch1_booth_alley 第 34 欄；ch2_harbor_street 第 37 欄；ch5_phone_alley 第 34 欄；過場舞台 ch5_booth_call | 「降雨量創新高」對；右側書架雜誌封面的假字母 | 假字或錯字 |  |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__restore_arrow_sign.png` | ch1_booth_alley 第 48 欄；ch2_market_gate 第 95 欄 | 「復原室 25」對；柱上貼紙的假字母 | 假字或錯字 |  |
| `art/environment/scene_props/rooftop/rooftop__folding_chairs_boxes.png` | ch1_rooftop 第 42 欄；ch2_rooftop 第 42 欄 | 紙箱上像字的方章 | 假字或錯字 |  |

### 第 4 批：市場與阿麗家

| 圖檔 | 用在哪裡 | 字的內容 | 判定 | 處理 |
|---|---|---|---|---|
| `art/environment/scene_props/neon_market/neon_market__ad_pillar.png` | ch2_market 第 112 欄 | 燈箱下方兩行假字 | 假字或錯字 |  |
| `art/environment/scene_props/neon_market/neon_market__permit_board.png` | ch2_market 第 38 欄 | 「攤位許可」對；右側號碼 12 12 T 7 7 7 7 1 沒有道理 | 假字或錯字 | 號碼格抹成空白牌 |
| `art/environment/scene_props/neon_market/neon_market__produce_stall.png` | ch2_market_gate 第 62 欄；ch2_market 第 104 欄 | 價目牌假手寫字 | 假字或錯字 |  |
| `art/environment/scene_props/neon_market/neon_market__tea_urn.png` | ch2_market 第 73 欄 | 紙條假字 | 假字或錯字 |  |
| `art/environment/scene_props/neon_market/neon_market__tv_stack_stall.png` | ch2_market_gate 第 35 欄 | 四張標價牌假字 | 假字或錯字 |  |
| `art/environment/scene_props/accounting_lobby/accounting_lobby__contract_stand.png` | ch2_market 第 56 欄 | 兩個簽名欄下的小字是假字（簽名本身是線條） | 假字或錯字 |  |
| `art/environment/scene_props/ali_kitchen/ali_kitchen__recipe_notes.png` | ch2_ali_home 第 40 欄 | 票根與照片裡的招牌是假字；其餘是線條 | 假字或錯字 |  |
| `art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_bowls_table.png` | ch1_stall 第 26 欄 | 醬油瓶標籤上像字的筆劃 | 太小讀不出來 | 和過場那張是同一瓶醬油，一起修 |
| `art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_table_empty_stage.png` | 過場舞台 ch1_dawn_noodle_stall | 醬油瓶標籤上像字的筆劃 | 太小讀不出來 |  |
| `art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_bowls_table_stage.png` | 過場舞台 ch1_dawn_noodle_stall | 醬料瓶標籤的假字 | 假字或錯字 |  |
| `art/environment/scene_props/rent_window_contacts/window_painted_front.png` | 過場舞台 ch2_rent_window | 窗上一排排像字母的筆畫 | 假字或錯字 |  |

### 第 5 批：倉庫與帳房

| 圖檔 | 用在哪裡 | 字的內容 | 判定 | 處理 |
|---|---|---|---|---|
| `art/environment/scene_props/dock_warehouse/dock_warehouse__float_drum_crate.png` | ch1_warehouse 第 106 欄；ch2_loading 第 68 欄 | 木箱上假英文與假印章 | 假字或錯字 |  |
| `art/environment/scene_props/dock_warehouse/dock_warehouse__wrapped_pallets.png` | ch1_vault 第 33 欄；ch1_warehouse 第 8 欄；ch2_loading 第 36 欄 | 紙箱印章與標籤約 5 處假字 | 假字或錯字 |  |
| `art/environment/scene_props/mezzanine/mezzanine__exhaust_fan.png` | ch1_warehouse 第 120 欄；ch3_mezzanine 第 52 欄 | 中心銘牌一行假英文 | 假字或錯字 |  |
| `art/environment/scene_props/yong_hideout/yong_hideout__ledger_wall.png` | ch2_ledger_office 第 34 欄 | 書背直書假字 | 假字或錯字 |  |
| `art/environment/scene_props/yong_hideout/yong_hideout__money_sacks.png` | ch2_ledger_front 第 38 欄 | 吊牌假字與假數字 | 假字或錯字 |  |
| `art/environment/scene_props/mezzanine/mezzanine__abandoned_cart.png` | ch1_vault 第 90 欄；ch1_warehouse 第 112 欄 | 推車掛牌上的紅色假字 | 假字或錯字 | 和下一列同一塊牌子，一起修 |
| `art/environment/scene_props/weapon_mounts/weapon_mounts__cart_deck.png` | 推車雷射炮、推車軌道炮的底座 | 推車掛牌上的紅色假字 | 假字或錯字 | 和上一列同一塊牌子，一起修 |
| `art/environment/scene_props/dock_warehouse/dock_warehouse__bridge_lever.png` | ch2_loading 第 93 欄；ch5_gray_path 第 46 欄 | 壓力錶裡一個看不懂的數字 | 太小讀不出來 |  |
| `art/environment/scene_props/yong_hideout/yong_hideout__ledger_cabinet.png` | ch2_ledger_office 第 53 欄 | 書背標籤的假字 | 假字或錯字 |  |
| `art/environment/scene_props/revival_room/revival_room__steel_locker.png` | 借給 sluice_hall__maintenance_locker 用：ch1_vault、ch3_pump | 小窗裡的假數字 | 假字或錯字 |  |
| `art/environment/scene_props/abandoned_factory/abandoned_factory__power_panel.png` | ch1_vault 第 44 欄；ch4_factory_cleaning 第 76 欄等六區；ch6_broadcast_outside 第 45 欄 | 開關旁的假數字、圈起來的假字母 | 假字或錯字 |  |

### 第 6 批：第三章

| 圖檔 | 用在哪裡 | 字的內容 | 判定 | 處理 |
|---|---|---|---|---|
| `art/environment/scene_props/clearwater/clearwater__brochure_rack.png` | ch3_showroom 第 10 欄 | 三本簡介的標題與小字是假字 | 假字或錯字 |  |
| `art/environment/scene_props/clearwater/clearwater__sun_chart_notes.png` | ch3_showroom 第 32 欄 | 整頁假手寫字（「老K」對）；方位左右都寫 E | 假字或錯字 | 字改線條，「老K」留下，方位字拿掉 |
| `art/environment/scene_props/clinic/clinic__public_rate_poster.png` | ch3_mezzanine 第 70 欄 | 「錨人耗損輕微」「3%」對；標題下一行細字與底部小牌是假字 | 假字或錯字 |  |
| `art/environment/scene_props/mezzanine/mezzanine__notice_terminal.png` | ch3_mezzanine 第 32 欄 | 螢幕下一行假英文；柱上紙條細字 | 假字或錯字 |  |
| `art/environment/scene_props/control_room/control_room__whiteboard_notes.png` | ch3_clinic 第 59 欄 | 兩側便利貼假英文；圖上數字有些不成字 | 假字或錯字 |  |
| `art/environment/scene_props/sunlit_district/sunlit_district__cafe_awning_set.png` | ch3_glass_edge | 桌上小菜單 | 太小讀不出來 |  |
| `art/environment/scene_props/sluice_hall/sluice_hall__water_level_gauge_tower.png` | ch3_plaza 第 34 欄；ch3_pump 第 42 欄 | 水位尺兩側的假數字 | 假字或錯字 | 數字拿掉，留刻度線 |
| `art/environment/scene_props/gate_hall/gate_hall__guard_booth.png` | ch3_gate_hall 第 57 欄 | 牆上那張紙的標題是假字 | 假字或錯字 |  |
| `art/environment/scene_props/gate_hall/gate_hall__pass_kiosk.png` | ch3_gate_hall 第 21 欄 | 票券上的假字 | 假字或錯字 |  |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__freight_lift.png` | ch3_plaza 第 47 欄；ch6_broadcast_overpass 第 4 欄；ch6_harbor_plaza 第 62 欄 | 銘牌、按鍵與粉紅數字是假字 | 假字或錯字 |  |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__lift_control_box.png` | ch3_plaza 第 40 欄；ch6_broadcast_overpass 第 34 欄 | 紅色標記像字母 | 假字或錯字 |  |
| `art/characters/zhi/parts/torso.png` | 芷出現的每一處 | 識別證下方一小團像字的筆畫 | 假字或錯字 |  |
| `art/environment/scene_props/mezzanine/mezzanine__pipe_manifold.png` | ch3_mezzanine 第 14 欄 | 黃色掛牌與橘色圓蓋上像字的筆劃 | 假字或錯字 |  |
| `art/environment/scene_props/tianqiong_corridor/tianqiong_corridor__frosted_partition.png` | ch3_office_hall 第 38 欄 | 門把下方像「5J」的刻痕 | 假字或錯字 |  |

### 第 7 批：第四到六章

| 圖檔 | 用在哪裡 | 字的內容 | 判定 | 處理 |
|---|---|---|---|---|
| `art/environment/scene_props/abandoned_factory/abandoned_factory__oil_drum_spill.png` | ch4_factory_approach 第 30 欄 | 黃色標籤上的假字 | 假字或錯字 |  |
| `art/environment/scene_props/abandoned_factory/abandoned_factory__rust_tank.png` | ch4_factory_approach 第 15 欄；ch4_factory_relay 第 51 欄 | 桶身白漆像缺筆的「不」 | 假字或錯字 | 抹成掉漆 |
| `art/environment/scene_props/factory_office/factory_office__bulletin_board.png` | ch4_factory_approach 第 58 欄；ch4_factory_office 第 28 欄；ch4_factory_safety 第 36 欄 | 班表、急救海報標題假英文；月曆數字亂 | 假字或錯字 |  |
| `art/environment/scene_props/broadcast_outside/broadcast_outside__cable_reel.png` | ch6_broadcast_outside 第 32 欄；ch6_broadcast_overpass 第 36 欄 | 兩側輪緣假英文 | 假字或錯字 |  |
| `art/environment/scene_props/broadcast_outside/broadcast_outside__cooling_valve.png` | ch6_broadcast_outside 第 28 欄 | 銘牌「Gl15」字形不對 | 假字或錯字 |  |
| `art/environment/scene_props/broadcast_outside/broadcast_outside__pond_gauge_pole.png` | ch6_broadcast_outside 第 24 欄 | 刻度數字 15、18、10、10… 不照順序 | 假字或錯字 | 刻度數字拿掉，留刻度線 |
| `art/environment/scene_props/broadcast_outside/broadcast_outside__pump_hut.png` | ch6_broadcast_outside 第 42 欄 | 門牌假英文與反寫的 S | 假字或錯字 |  |
| `art/environment/scene_props/pawnshop_bathroom/pawnshop_bathroom__gas_heater.png` | ch6_pawnshop_bath 第 26 欄 | 銘牌假英文 | 假字或錯字 |  |
| `art/environment/scene_props/recording_booth/recording_booth__mixing_console.png` | ch6_recording_booth 第 17 欄 | 便條三行假字 | 假字或錯字 |  |
| `art/environment/scene_props/mezzanine/mezzanine__grating_stairs.png` | ch5_phone_alley 第 51 欄；ch6_harbor_plaza 第 2 欄 | 黃、紅兩張貼紙上像字的塊 | 假字或錯字 |  |
| `art/environment/scene_props/recording_booth/recording_booth__reel_recorder.png` | ch4_factory_office 第 34 欄；ch6_recording_booth 第 26 欄 | 錶頭裡的假字母 | 假字或錯字 |  |
| `art/environment/scene_props/abandoned_factory/abandoned_factory__cleaner_gear_case.png` | ch4_factory_loading 第 60 欄；ch4_factory_safety 第 14 欄 | 頭盔上一行假字母 | 假字或錯字 |  |
| `art/environment/scene_props/rain_chase_alley/rain_chase_alley__shortcut_gate.png` | ch6_rain_chase_alley 第 67 欄 | 箭頭右邊飄著一團藍色塗痕 | 假字或錯字 | 把那團塗痕擦掉，箭頭不動 |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__hot_drink_kiosk.png` | ch6_harbor_plaza 第 36 欄；過場舞台 ch6_plaza_speaker | 紅色標記像 K | 假字或錯字 |  |
| `art/environment/scene_props/control_room/control_room__comm_console.png` | 過場舞台 ch6_lamp_control_room | 紙上的假字、罐子上的假標誌 | 假字或錯字 |  |
| `art/environment/scene_props/control_room/control_room__relay_map_display.png` | 過場舞台 ch6_lamp_control_room | 畫面上有假字 | 假字或錯字 |  |
| `art/environment/props/terminal_holo.png` | level_02 第 421 欄；過場舞台 terminal_room | 畫面上有假字 | 假字或錯字 |  |
| `art/environment/scene_props/training_range/training_range__light_gate.png` | 訓練場的感應門 | 吊牌上的假字 | 假字或錯字 |  |
| `art/environment/scene_props/broadcast_roof/broadcast_roof__magnet_coil.png` | ch6_broadcast_roof 第 28 欄 | 底座黃牌上一個像 4 又不成字的符號 | 假字或錯字 |  |
| `art/environment/scene_props/broadcast_roof/broadcast_roof__generator_unit.png` | ch6_broadcast_roof 第 36 欄 | 控制面板白標籤上的假字；圓錶裡的小記號 | 假字或錯字 |  |

### 第 8 批：只當過場背景用的立繪，等過場線

| 圖檔 | 用在哪裡 | 字的內容 | 判定 | 處理 |
|---|---|---|---|---|
| `art/environment/scenes/pawnshop_front.webp` | 過場舞台 ch1_pawnshop_front、ch4_pawnshop_return、ch5_offer_counter、ch5_shop_search | 吊著的木匾兩行假字；約 14 張價目紙條、左上相框一行假字 | 假字或錯字 | 等過場線 |
| `art/environment/scenes/pawnshop_front_morning.webp` | 過場舞台 ch2_pawnshop_counter、ch4_counter_note | 同上（早晨版） | 假字或錯字 | 等過場線 |
| `art/environment/stages/old_k_shop.webp` | 過場舞台 old_k_shop | 窗外 3 塊發光招牌假字；屋內箱子、紙張是線條 | 假字或錯字 | 等過場線 |
| `art/environment/scenes/market_day_rain_set.webp` | 過場舞台 ch2_collection_desk、ch2_market_pass | 兩張紅色海報、春聯 | 太小讀不出來 | 等過場線 |
| `art/environment/scenes/clinic.webp` | 過場舞台 ch3_clinic_counter | 牆上告示「?店?」與假圖示；門牌一個假符號 | 假字或錯字 | 等過場線 |
| `art/environment/scene_props/control_room/control_room__monitor_wall_stage.png` | 過場舞台 ch6_lamp_control_room | 監視畫面裡的亂碼（只在過場舞台用，等過場線） | 假字或錯字 | 等過場線 |
| `art/environment/scenes/flood_street.webp` | 過場：淹水回憶 | 兩側約 10 塊招牌假字 | 假字或錯字 | 等過場線 |

## 二、已經修好

| 圖檔 | 現在圖上的字 |
|---|---|
| `art/environment/scene_props/harbor_plaza/harbor_plaza__plaza_screen.png` | 無 |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__notice_board_plaza.png` | 無 |
| `art/environment/scene_props/basement/basement__fee_ledger.png` | 「52000 給凜」保留，其餘是線條 |
| `art/environment/scene_props/basement/basement__name_list_board.png` | 線條 |
| `art/environment/scene_props/basement/basement__notebook_desk.png` | 線條 |
| `art/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__tear_off_calendar.png` | 線條 |
| `art/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__water_urn.png` | 線條 |
| `art/environment/scene_props/recording_booth/recording_booth__script_sheets.png` | 線條 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__pawn_sign.png` | 「什麼都收，不收命」 |
| `art/environment/scene_props/basement_door/basement_door__locked_iron_door.png` | 「漏水，別開」 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__wall_instruments.png` | 線條 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__casing_bucket.png` | 線條 |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__phone_booth.png` | 線條 |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__phone_booth_warm.png` | 線條 |
| `art/environment/scene_props/ch5_call/ch5_call__booth_off_hook.png` | 線條 |
| `art/environment/scene_props/revival_lounge/revival_lounge__meal_cart.png` | 線條 |
| `art/environment/scene_props/guest_book_room/guest_book_room__guest_book_table.png` | 線條 |
| `art/environment/scene_props/radio_workbench/radio_workbench__radio_open_bench.png` | 只剩刻度 |
| `art/environment/scene_props/radio_workbench/radio_workbench__cassette_deck.png` | 只剩刻度 |
| `art/environment/scene_props/basement_door/basement_door__storage_rack.png` | 線條 |
| `art/environment/scene_props/pawnshop_bathroom/pawnshop_bathroom__shaving_shelf.png` | 無 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__tag_wall.png` | 線條；鐘錶只有刻度 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__tag_shelf.png` | 線條；鬧鐘只有刻度 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__trainer_power_cart.png` | 無 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__arms_workbench.png` | 無 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__counter_register.png` | 無 |
| `art/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__old_fridge.png` | 線條 |
| `art/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__dining_table.png` | 線條 |
| `art/environment/scene_props/anchor_phone_booth/anchor_phone_booth__trash_bags.png` | 無 |
| `art/environment/scene_props/basement/basement__cash_envelopes.png` | 「給凜」保留，鈔票是色塊與線條 |
| `art/environment/scene_props/pawnshop_kitchen/pawnshop_kitchen__lunch_left_for_today.png` | 「今天的」保留 |
| `art/environment/scene_props/factory_office/factory_office__scattered_papers.png` | 線條 |
| `art/characters/guest_chen/parts/arm_lower.png` | 線條 |
| `art/characters/ye/parts/arm_lower.png` | 無 |
| `art/characters/ye/parts/hand.png` | 線條 |
| `art/environment/props/neon_sign_h.png` | 整塊霓虹假字 |
| `art/environment/props/neon_sign_v.png` | 整塊霓虹假字 |
| `art/environment/props/vending_machine.png` | 線條 |
| `art/environment/scene_props/accounting_lobby/accounting_lobby__directory_sign.png` | 「帳房」對；下面六組小字重複又夾假字 |
| `art/environment/scene_props/accounting_lobby/accounting_lobby__lobby_counter.png` | 桌上螢幕兩行假字（打勾、打叉旁） |
| `art/environment/scene_props/control_room/control_room__monitor_wall.png` | 螢幕上的細字列 |
| `art/environment/scene_props/control_room/control_room__server_rack_small.png` | 機櫃標籤一行假字 |
| `art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_making_table.png` | 桌邊紙條八行假字 |
| `art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_table_empty.png` | 醬油瓶標籤上像字的筆劃 |
| `art/environment/scene_props/dawn_noodle_stall/dawn_noodle_stall__noodle_table_world_empty.png` | 醬油瓶標籤上像字的筆劃 |
| `art/environment/scene_props/dock_warehouse/dock_warehouse__sluice_gate.png` | 刻度 1 2 6 5 (反 3) 0 7 8 不照順序又反寫 |
| `art/environment/scene_props/ending_a_stall/ending_a_stall__half_washed_tags.png` | 泡糊的字像真字又不成字 |
| `art/environment/scene_props/factory_office/factory_office__team_photo_frame.png` | 照片布條假字 |
| `art/environment/scene_props/flood_street/flood_street__drowned_van.png` | 車門貼畫一行大假字 |
| `art/environment/scene_props/guest_book_room/guest_book_room__keepsakes_tray.png` | 紙條上像真字又不成字 |
| `art/environment/scene_props/lamps/lamps__highbay_pendant.png` | 警告貼紙下一行 |
| `art/environment/scene_props/lamps/lamps__tube_batten.png` | 銘牌一行假字 |
| `art/environment/scene_props/ledger_hall/ledger_hall__cell_wall.png` | 暗格裡淡淡的假數字 |
| `art/environment/scene_props/ledger_hall/ledger_hall__floating_glass_panels.png` | 三片玻璃整片假字 |
| `art/environment/scene_props/ledger_hall/ledger_hall__shen_notebook.png` | 「四、雙方同意。」對；內文整頁假英文草書 |
| `art/environment/scene_props/ledger_hall/ledger_hall__torn_clause_pieces.png` | 碎紙標題假字 |
| `art/environment/scene_props/mezzanine/mezzanine__amber_lamp_cluster.png` | 燈座刻字與右上角「9.0」殘字 |
| `art/environment/scene_props/night_harbor/night_harbor__anchor_chain_pile.png` | 錨身殘字 |
| `art/environment/scene_props/night_harbor/night_harbor__mooring_bollards.png` | 水泥座殘字 |
| `art/environment/scene_props/nursing_ward/nursing_ward__sunday_calendar.png` | 星期假英文、日期亂跳、紅圈裡是「驚」 |
| `art/environment/scene_props/radio_workbench/radio_workbench__parts_drawers.png` | 抽屜標籤多半拼錯 |
| `art/environment/scene_props/radio_workbench/radio_workbench__radio_shelf.png` | 小收音機上一排假字母 |
| `art/environment/scene_props/radio_workbench/radio_workbench__wire_spool_rack.png` | 掛單約 12 行假字 |
| `art/environment/scene_props/recording_booth/recording_booth__name_wall.png` | 一百多張名條全是假字，且同樣幾個字重複 |
| `art/environment/scene_props/revival_room/revival_room__restore_control_panel.png` | 滑桿上方與小牌子的假字 |
| `art/environment/scene_props/school_terminal/school_terminal__locker_row.png` | 六個名牌假字 |
| `art/environment/scene_props/school_terminal/school_terminal__notice_board_school.png` | 「安心登錄」對；課表格子整片假數字、假字 |
| `art/environment/scene_props/school_terminal/school_terminal__school_terminal_unit.png` | 「同意」對；螢幕下方一行淡假字 |
| `art/environment/scene_props/school_terminal/school_terminal__shoe_cubbies.png` | 格子號碼 A 3 3 7 3 1／7 6 3 1 C 6，有反寫、重複 |
| `art/environment/scene_props/school_terminal/school_terminal__sill_plants.png` | 杯子標籤假英文 |
| `art/environment/scene_props/sunlit_noodle_stall/sunlit_noodle_stall__chalk_menu.png` | 「麵」對；第二個字缺筆畫 |
| `art/environment/scene_props/sunlit_noodle_stall/sunlit_noodle_stall__sunny_stall.png` | 菜單整片假字 |
| `art/environment/scene_props/suo_boat/suo_boat__blanket_bundle.png` | 紙條兩行假字 |
| `art/environment/scene_props/yong_hideout/yong_hideout__debt_blackboard.png` | 「本利」對；其餘整片假字 |
| `art/environment/scene_props/yong_hideout/yong_hideout__vault_safe.png` | 門上方鐵牌的亂碼 |

## 三、正確，保留

| 圖檔 | 字的內容 | 用在哪裡 |
|---|---|---|
| `art/environment/scene_props/basement_door/basement_door__grey_coat_on_steps.png` | 必安 | ch5_basement_stair 第 29 欄 |
| `art/environment/scene_props/ch5_shop/ch5_shop__tags_close.png` | 懷錶 3/12、雨衣 5/04 | 過場舞台 ch5_tags_insert |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__fare_jar.png` | 船錢 | ch1_pawnshop 第 37 欄；ch2_pawnshop 第 37 欄；ch3_pawnshop 第 37 欄；ch4_pawnshop 第 37 欄；ch5_pawnshop 第 37 欄；ch6_pawnshop 第 37 欄 |
| `art/environment/scenes/ch3_ye_hand_written.webp` | 他叫阿翰。你愛他。 | 過場舞台 ch3_ye_hand_detail |
| `art/items/icons/old_k_order.png` | K- |  |
| `art/environment/props/crayon_drawing.png` | 姐姐跟我 | level_02 第 188 欄 |
| `art/environment/props/height_marks.png` | 01–16 |  |
| `art/environment/scene_props/accounting_lobby/accounting_lobby__pawn_button_pedestal.png` | 把命當了 |  |
| `art/environment/scene_props/accounting_lobby/accounting_lobby__ticket_machine.png` | 0 |  |
| `art/environment/scene_props/broadcast_outside/broadcast_outside__studio_door.png` | 廣播中 | ch6_broadcast_outside 第 50 欄 |
| `art/environment/scene_props/ch4_ledger/ch4_ledger__cover.png` | 17、17 / 01-15 | 過場舞台 ch4_ledger_insert |
| `art/environment/scene_props/ch4_ledger/ch4_ledger__page.png` | 帳冊編號表 | 過場舞台 ch4_ledger_insert |
| `art/environment/scene_props/ch4_note/ch4_note__close_first.png` | 今天下雨，帶傘了嗎？ | 過場舞台 ch4_counter_note |
| `art/environment/scene_props/ch4_note/ch4_note__close_full.png` | 今天下雨，帶傘了嗎？（兩行） | 過場舞台 ch4_counter_note |
| `art/environment/scene_props/ch4_note/ch4_note__counter.png` | 今天下雨，帶傘了嗎？（兩行） | 過場舞台 ch4_counter_note |
| `art/environment/scene_props/ch4_terminal/ch4_terminal__count.png` | #210 | 過場舞台 ch4_rail_handoff |
| `art/environment/scene_props/ch5_appendix/ch5_appendix__page.png` | SQ-07 / R、480,000、R-0417、A- | 過場舞台 ch5_appendix_insert |
| `art/environment/scene_props/ch5_offer/ch5_offer__page.png` | C-09 / R、480,000、R-0417 | 過場舞台 ch5_offer_insert |
| `art/environment/scene_props/ch6_broadcast/ch6_broadcast__board_1.png` | 17-01～17-05 | 過場舞台 ch6_broadcast_board |
| `art/environment/scene_props/ch6_broadcast/ch6_broadcast__board_2.png` | 17-01～17-10 | 過場舞台 ch6_broadcast_board |
| `art/environment/scene_props/ch6_broadcast/ch6_broadcast__board_3.png` | 17-01～17-15 | 過場舞台 ch6_broadcast_board |
| `art/environment/scene_props/ch6_broadcast/ch6_broadcast__sheet_0.png` | ①②③ ¥ | 過場舞台 ch6_public_sheet |
| `art/environment/scene_props/ch6_broadcast/ch6_broadcast__sheet_1.png` | ①②③ ¥、17-01～17-05 | 過場舞台 ch6_public_sheet |
| `art/environment/scene_props/ch6_broadcast/ch6_broadcast__sheet_3.png` | ①②③ ¥、17-01～17-15 | 過場舞台 ch6_public_sheet |
| `art/environment/scene_props/clearwater/clearwater__reception_desk.png` | 林 | ch3_showroom 第 18 欄；過場舞台 ch3_showroom_reception |
| `art/environment/scene_props/clinic/clinic__anchor_room_door.png` | 使用中、錨椅間 3 |  |
| `art/environment/scene_props/clinic/clinic__gatekeeper_desk.png` | 請預約 | ch3_gate_hall 第 30 欄 |
| `art/environment/scene_props/clinic/clinic__queue_number_display.png` | 目前叫號 000 | ch3_clinic 第 22 欄；ch4_nursing_ward 第 14 欄 |
| `art/environment/scene_props/clinic/clinic__reception_window.png` | 掛號 | ch3_clinic 第 26 欄；ch4_ward_reception 第 23 欄 |
| `art/environment/scene_props/clinic/clinic__waiting_chairs.png` | 1 2 3 4 | ch1_handoff 第 25 欄；ch3_clinic 第 18 欄；ch4_ward_reception 第 13 欄 |
| `art/environment/scene_props/common/common__lost_and_found_box.png` | 失物招領（盒裡票根是線條） | ch4_revival_lounge 第 50 欄 |
| `art/environment/scene_props/common/common__numbered_thermos_cups.png` | 1 2 3 4 | ch3_clinic 第 99 欄 |
| `art/environment/scene_props/control_room/control_room__sos_panel.png` | 求救來電 | ch6_recording_booth 第 29 欄；過場舞台 ch6_lamp_control_room |
| `art/environment/scene_props/control_room/control_room__sos_panel_stage.png` | 「求救來電」 | 過場舞台 ch6_lamp_control_room |
| `art/environment/scene_props/dock_warehouse/dock_warehouse__open_container.png` | 2 | ch1_vault 第 65 欄；ch2_loading 第 120 欄 |
| `art/environment/scene_props/dock_warehouse/dock_warehouse__watchdog_dock.png` | 01 | ch1_warehouse 第 58 欄 |
| `art/environment/scene_props/ending_a_stall/ending_a_stall__owe_sign_stall.png` | 欠著 |  |
| `art/environment/scene_props/factory_office/factory_office__stopped_clock.png` | 1–12 | ch4_factory_approach 第 58 欄；ch4_factory_office 第 24 欄 |
| `art/environment/scene_props/flood_street/flood_street__half_sunk_sign.png` | 藥局 |  |
| `art/environment/scene_props/flood_street/flood_street__water_scale_wall.png` | 0.5–3.0（由上往下變大，水深標示） |  |
| `art/environment/scene_props/guest_book_room/guest_book_room__wall_scroll.png` | 相逢（印章是線條） |  |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__apply_kiosk.png` | 申請 | ch6_harbor_plaza 第 18 欄；過場舞台 ch6_plaza_speaker |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__notice_page_1.png` | 17-01～17-05 | ch6_harbor_plaza 第 47 欄 |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__notice_pages_2_3.png` | 17-06～17-15 | ch6_harbor_plaza 第 47 欄 |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__notice_sheet.png` | ①②③ ¥ | ch6_harbor_plaza 第 47 欄 |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__queue_barriers.png` | 復原申請 排隊 → | ch3_plaza 第 82 欄；ch6_harbor_plaza 第 15 欄；過場舞台 ch6_plaza_speaker |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__screen_page_1.png` | 17-01～17-05 | ch6_harbor_plaza 第 51 欄 |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__screen_pages_2_3.png` | 17-06～17-15 | ch6_harbor_plaza 第 51 欄 |
| `art/environment/scene_props/harbor_street/harbor_street__rebirth_billboard.png` | 再來一次，沒關係 | ch1_street 第 102 欄 |
| `art/environment/scene_props/harbor_street/harbor_street__restore_queue_sign.png` | 復原申請 請依序排隊（側牌是三條短線） | ch1_handoff 第 39 欄；ch1_street 第 28 欄；ch2_harbor_street 第 57 欄；ch5_harbor_street 第 48 欄 |
| `art/environment/scene_props/harbor_street/harbor_street__stacked_neon_signs.png` | 麵 藥 酒 旅社 當 |  |
| `art/environment/scene_props/harbor_street/harbor_street__tide_gauge.png` | 1–7 | ch1_street 第 144 欄；ch2_market_gate 第 112 欄 |
| `art/environment/scene_props/ledger_hall/ledger_hall__clause_tablet.png` | 四、雙方同意。錨人：未簽署 |  |
| `art/environment/scene_props/ledger_hall/ledger_hall__contract_seal.png` | 不得中止 |  |
| `art/environment/scene_props/neon_market/neon_market__weather_ticker.png` | 今夜降雨量偏多 復原申請量高峰 |  |
| `art/environment/scene_props/nightmare_arena/nightmare_arena__calendar_pillar.png` | 明天 |  |
| `art/environment/scene_props/nightmare_arena/nightmare_arena__giant_clock_face.png` | 1–12、明天 |  |
| `art/environment/scene_props/nightmare_arena/nightmare_arena__page_swirl.png` | 亂跳的日期（惡夢場景，刻意） |  |
| `art/environment/scene_props/public_garden/public_garden__path_signpost.png` | 噴泉、出口 |  |
| `art/environment/scene_props/rain_chase_alley/rain_chase_alley__alley_dumpster.png` | 5 | ch6_rain_chase_alley 第 42 欄 |
| `art/environment/scene_props/rain_chase_alley/rain_chase_alley__alley_neon_noodle.png` | 麵 | ch6_rain_chase_alley 第 8 欄 |
| `art/environment/scene_props/rain_chase_alley/rain_chase_alley__chalk_arrow_wall.png` | 近路 | ch6_rain_chase_alley 第 15 欄 |
| `art/environment/scene_props/recording_booth/recording_booth__on_air_lamp.png` | 廣播中 |  |
| `art/environment/scene_props/rent_window_contacts/contract_mark.png` | 暫未核准 | 過場舞台 ch2_collection_desk、ch2_rent_window、ch3_showroom_reception |
| `art/environment/scene_props/revival_lounge/revival_lounge__menu_board.png` | 「復原餐」；下面七行品項與價格是線條 | ch1_lounge 第 38 欄；ch4_revival_lounge 第 43 欄；ch5_revival_lounge 第 44 欄 |
| `art/environment/scene_props/revival_room/revival_room__countdown_display.png` | 10:00、錨人到位 |  |
| `art/environment/scene_props/revival_room/revival_room__slogan_panel.png` | 再來一次，沒關係／再來一次（小字） |  |
| `art/environment/scene_props/rin_notebook/rin_notebook__page_27400.png` | 3,200／8,900／14,000／19,600／25,300（都劃掉）、27,400 | 過場舞台 rin_notebook_insert |
| `art/environment/scene_props/rin_notebook/rin_notebook__page_800.png` | 3,200／8,900／14,000／19,600／25,300（都劃掉）、27,400、800 | 過場舞台 rin_notebook_insert |
| `art/environment/scene_props/rin_notebook/rin_notebook__page_800_struck.png` | 3,200／8,900／14,000／19,600／25,300（都劃掉）、27,400、800（劃掉） | 過場舞台 rin_notebook_insert |
| `art/environment/scene_props/rin_notebook/rin_notebook__page_blank.png` | 3,200／8,900／14,000／19,600／25,300（都劃掉） | 過場舞台 rin_notebook_insert |
| `art/environment/scene_props/rin_notebook/rin_notebook__page_morning.png` | 3,200／8,900／14,000／19,600／25,300（都劃掉）、27,400、800（劃掉）、明早 | 過場舞台 rin_notebook_insert |
| `art/environment/scene_props/school_terminal/school_terminal__mural_wall.png` | 我們的學校 |  |
| `art/environment/scene_props/school_terminal/school_terminal__school_clock.png` | 鐘面 1–12 |  |
| `art/environment/scene_props/sluice_hall/sluice_hall__pillar_stencil.png` | 1–6 | ch1_warehouse 第 36 欄 |
| `art/environment/scene_props/sluice_hall/sluice_hall__siren_horn.png` | 03 |  |
| `art/environment/scene_props/sunlit_noodle_stall/sunlit_noodle_stall__wind_chime.png` | 平安 |  |
| `art/environment/scene_props/suo_boat/suo_boat__life_ring.png` | 潮 |  |
| `art/environment/scene_props/suo_boat/suo_boat__rescue_boat.png` | 潮 |  |
| `art/environment/scene_props/suo_boat/suo_boat__tilted_signpost.png` | 港區 3 街 |  |
| `art/environment/scene_props/tianqiong_corridor/tianqiong_corridor__cloud_sculpture.png` | 天穹 | ch3_office_hall 第 46 欄 |
| `art/environment/scene_props/tianqiong_corridor/tianqiong_corridor__exec_elevator.png` | 88 |  |
| `art/environment/scene_props/tianqiong_corridor/tianqiong_corridor__office_door_ajar.png` | 葉 |  |
| `art/environment/scene_props/tianqiong_corridor/tianqiong_corridor__portrait_frame.png` | 沈望 創辦人 | ch3_office_hall 第 21 欄 |
| `art/environment/scene_props/tower_floors/tower_floors__anchor_terminal_chair.png` | 0 |  |
| `art/environment/scene_props/tower_garden/tower_garden__notebook_lectern.png` | 她喜歡茉莉。不要問她昨天的事；早上先開窗。 |  |
| `art/environment/scene_props/yong_hideout/yong_hideout__teller_cage.png` | 還款 | ch2_ledger_office 第 46 欄 |
| `art/environment/scene_props/yong_hideout/yong_hideout__toy_corner.png` | 積木 P、N、Y（另一塊只露出一個弧形） | ch2_ledger_office 第 60 欄 |

## 四、線條，非文字，不修

| 圖檔 | 位置 |
|---|---|
| `art/environment/scene_props/ali_kitchen/ali_kitchen__small_fridge.png` | 門上便條 |
| `art/environment/scene_props/broadcast_roof/broadcast_roof__roof_railing.png` | 黃牌塗痕 |
| `art/environment/scene_props/ch5_shop/ch5_shop__tag_written.png` | 三行塗痕 |
| `art/environment/scene_props/common/common__ac_service_hatch.png` | 檢查表 |
| `art/environment/scene_props/common/common__name_cubby_shelf.png` | 名牌塗痕 |
| `art/environment/scene_props/common/common__unsent_dunning_letters.png` | 紅色郵戳 |
| `art/environment/scene_props/dock_warehouse/dock_warehouse__collection_book_stand.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/scene_props/dock_warehouse/dock_warehouse__drying_desk.png` | 晾著的文件細字 |
| `art/environment/scene_props/factory_office/factory_office__desk_with_ledger.png` | 帳本 |
| `art/environment/scene_props/gate_hall/gate_hall__notice_board.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__locked_ledger_box.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__range_bench.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__range_target_rack.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/scene_props/revival_lounge/revival_lounge__bottle_wall_shelf.png` | 酒標 |
| `art/environment/scene_props/revival_lounge/revival_lounge__commission_terminal.png` | 貼紙 |
| `art/environment/scene_props/tianqiong_corridor/tianqiong_corridor__petition_box.png` | 收據 |
| `art/environment/scene_props/yong_hideout/yong_hideout__isolation_diagram.png` | 手寫註記 |
| `art/environment/scene_props/yong_hideout/yong_hideout__xiaowei_bed.png` | 書封 |
| `art/environment/props/billboard_ad.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/props/bus_stop.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/props/graffiti.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/props/noodle_stall.png` | 紙張、標籤、貼紙上的線條 |
| `art/environment/stages/terminal_room.webp` | 紙張、標籤、貼紙上的線條 |
| `art/environment/stages/old_k_shop_dawn.webp` | 箱子壓印、牆上紙張 |
| `art/environment/stages/transfer_corridor.webp` | 身高刻度線、門上告示 |
| `art/environment/scenes/factory_office.webp` | 告示板、牆上紙張 |
| `art/environment/scenes/nursing_ward.webp` | 佈告欄、告示 |
| `art/environment/scenes/market_rent_window_set.webp` | 牆上公告 |
| `art/environment/scenes/revival_lounge.webp` | 牆上告示、菜單、酒標 |
| `art/environment/scenes/pawnshop_kitchen_contacts.png` | 月曆（點） |
| `art/environment/scenes/pawnshop_kitchen_morning.webp` | 月曆（點） |
| `art/environment/scenes/yong_hideout.webp` | 書背、火柴盒 |
| `art/environment/scenes/yong_hideout_lights_off.webp` | 同上（熄燈版） |
| `art/environment/scenes/lamp_control_room.webp` | 配電箱標籤 |
| `art/characters/nurse/parts/torso.png` | 識別證 |
| `art/characters/sweeper/parts/torso.png` | 條碼 |
| `art/environment/scene_props/ch5_appendix/ch5_appendix__sheet.png` | 桌上那張附約 |
| `art/characters/wataru/parts/hand.png` | 手背紗布上的摺痕 |
| `art/environment/scene_props/ch4_note/ch4_note__sleeve.png` | 紙套上的線條 |
| `art/environment/scene_props/ch5_shop/ch5_shop__tag_blank.png` | 空白吊牌的線條 |
| `art/environment/scene_props/common/common__register_note.png` | 登記便條的線條 |
| `art/environment/scene_props/common/common__soup_flask_note.png` | 湯壺便條的線條 |
| `art/environment/scene_props/common/common__staff_badge.png` | 識別證的線條 |
| `art/environment/scene_props/common/common__taped_duty_roster.png` | 值班表的線條 |
| `art/environment/scene_props/pawnshop_front/pawnshop_front__range_tally_board.png` | 計數的筆劃 |
| `art/environment/scene_props/rin_notebook/rin_notebook__open.png` | 翻開的筆記本：線條 |
| `art/environment/scene_props/guest_book_contacts/hong_stationery.png` | 文具上的線條 |
| `art/environment/scene_props/clinic/clinic__report_cabinet.png` | 報表櫃標籤的線條 |
| `art/environment/scene_props/handoff/handoff__commission_cabinet.png` | 委託櫃標籤的線條 |
| `art/environment/scene_props/clinic/clinic__reading_desk.png` | 閱讀桌紙張的線條 |
| `art/environment/scene_props/gate_hall/gate_hall__waiting_bench.png` | 報紙的線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_1.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_2.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_3.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_4.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_5.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_6.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_7.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/guest_book_contacts/zheng_slip_lay_8.png` | 鄭的紙條：線條 |
| `art/environment/scene_props/revival_lounge/revival_lounge__bar_counter.png` | ch1_lounge 第 27 欄；ch4_revival_lounge 第 30 欄；ch5_revival_lounge 第 30 欄 |
| `art/characters/ch2_bill_thrower/parts/ticket_box.png` | 角色 ch2_bill_thrower 出現的每一處 |
| `art/items/icons/ch1_data_disk.png` |  |
| `art/items/icons/ch1_data_disk_hd.png` |  |
| `art/items/icons/doc_flyer.png` |  |
| `art/items/icons/doc_flyer_hd.png` |  |
| `art/items/icons/doc_log.png` |  |
| `art/items/icons/doc_log_hd.png` |  |
| `art/items/icons/doc_news.png` |  |
| `art/items/icons/doc_news_hd.png` |  |
| `art/items/icons/doc_notice.png` |  |
| `art/items/icons/doc_notice_hd.png` |  |
| `art/items/icons/doc_stub.png` | 過場舞台 ch2_market_pass、ch2_rooftop_tea、ch2_rooftop_tea_morning |
| `art/items/icons/doc_stub_hd.png` | 過場舞台 ch2_market_pass、ch2_rooftop_tea、ch2_rooftop_tea_morning |
| `art/items/icons/document.png` | 過場舞台 ch2_guest_book_room、ch2_ledger_dispute、ch3_clinic_counter |
| `art/items/icons/maintenance_pass.png` |  |
| `art/items/icons/nest_roster.png` |  |
| `art/items/icons/wataru_photo.png` |  |
| `art/items/world/ch1_data_disk.png` |  |
| `art/items/world/doc_flyer.png` |  |
| `art/items/world/doc_log.png` |  |
| `art/items/world/doc_news.png` |  |
| `art/items/world/doc_notice.png` |  |
| `art/items/world/doc_stub.png` | 過場舞台 ch2_market_pass、ch2_rooftop_tea、ch2_rooftop_tea_morning |
| `art/items/world/document.png` | 過場舞台 ch2_guest_book_room、ch2_ledger_dispute、ch3_clinic_counter |
| `art/weapons/ch2_bill_bundle.png` |  |
| `art/environment/facades/market_stall_g0.png` |  |
| `art/environment/facades/market_stall_g2.png` |  |
| `art/environment/facades/plaza_b1.png` |  |
| `art/environment/scene_props/factory_office/factory_office__filing_cabinet.png` | ch4_factory_office 第 34 欄 |
| `art/environment/scene_props/harbor_street/harbor_street__fish_cart.png` | ch5_harbor_street 第 17 欄 |
| `art/environment/scene_props/mezzanine/mezzanine__hanging_cables.png` | ch1_vault 第 112 欄；ch1_warehouse 第 108 欄；ch3_mezzanine 第 48 欄 |
| `art/environment/scene_props/revival_lounge/revival_lounge__round_table_stools.png` | ch1_lounge 第 14 欄；ch2_lounge_front 第 30 欄；ch4_revival_lounge 第 16 欄；ch5_revival_lounge 第 16 欄 |
| `art/environment/scene_props/rooftop/rooftop__rain_collecting_barrel.png` | ch1_rooftop 第 34 欄；ch2_rooftop 第 34 欄；ch4_factory_roof 第 11 欄 |

## 五、目前沒有任何關卡、過場或介面用到

不修。以後要用到其中有假字的，先清乾淨再放進關卡。

| 圖檔 | 字的內容 | 判定 |
|---|---|---|
| `art/environment/props/shop_shelf.png` | 綠色書背有黑色假字 | 假字或錯字 |
| `art/environment/scene_props/basement_door/basement_door__fuse_box.png` | 儀表與門上標籤的假數字 | 假字或錯字 |
| `art/environment/scene_props/harbor_plaza/harbor_plaza__plaza_lamps.png` | 布條的假字、霓虹的假字 | 假字或錯字 |
| `art/environment/scene_props/lamps/lamps__gooseneck_sign.png` | 塗鴉像 S | 假字或錯字 |
| `art/environment/scene_props/rain_chase_alley/rain_chase_alley__pallet_pile.png` | 圓印章裡有像 b 的字 | 假字或錯字 |
| `art/environment/scene_props/revival_room/revival_room__vitals_monitor.png` | 畫面上有假數字 | 假字或錯字 |
| `art/environment/scene_props/tower_floors/tower_floors__ledger_wall_white.png` | 書背下緣的假字，像 81／S1 | 假字或錯字 |
| `art/environment/scene_props/tower_garden/tower_garden__sundial.png` | 羅馬數字寫錯 | 假字或錯字 |
| `art/environment/scenes/` 的 `harbor_street`、`neon_market`、`rain_chase_alley`、`harbor_plaza`、`dawn_noodle_stall`、`pawnshop_front_extended`、`nightmare_arena` | 招牌假字 | 假字或錯字 |

字正確但還沒用到的有 32 張，不另外列。
| `art/environment/scene_props/broadcast_outside/broadcast_outside__relay_battery.png` | 警告牌三角形裡像字的筆劃 | 假字，沒有用到 |
| `art/environment/scene_props/mezzanine/mezzanine__service_door.png` | 「夾層維修 非工作人員 禁止進入」對；門上綠燈牌像缺筆的「5」 | 假字，沒有用到 |
| `art/environment/scene_props/nightmare_arena/nightmare_arena__crooked_tree.png` | 樹上掛的紙條寫滿假字 | 假字，沒有用到 |
| `art/environment/scene_props/school_terminal/school_terminal__child_umbrella_pegs.png` | 傘上名牌的假字 | 假字，沒有用到 |

## 六、防止再發生

- 登記在 `assets_src/pipeline/text_review.json`，一張圖一列：路徑、圖檔雜湊、判定（無字／字正確／線條／待修／沒用到）、字的內容。法線與自發光圖不登記，跟著主圖走。
- `python tools/assets/text_review.py` 檢查，CI 每次都跑：有圖不在登記裡、雜湊和登記的不同，或第五節的假字圖被放進關卡或過場，就不通過，並印出是哪一張。
- 改了圖或加了新圖的人，用同一支工具先放大（`--sheets`）、讀過，再登記那一張（`--record`）；沒有放大過的圖工具不收。一次只收一張，並且要寫判定，不能整批更新雜湊。
- 一個部件可以借用另一個部件的圖，所以「有沒有用到」看部件實際載入哪張圖，不是只比對名字。
- 還沒修的圖標「待修」，檢查只列出張數；清單修完後待修必須是零。
- 新圖做好時的規則寫進 `free-asset-pipeline` 與 `scene-staging`：提示詞要求不含文字；驗收時照固定倍率放大、逐字讀。
