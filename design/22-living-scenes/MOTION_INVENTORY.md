# 場景部件的動態盤點（NE-462，自動產生）

`python tools/scene_motion/inventory.py --out design/22-living-scenes/MOTION_INVENTORY.md` 產生；分類規則在 `tools/scene_motion/inventory.py` 的 CATEGORIES（依名稱判斷，少數會誤分，逐件表照實列出，人工確認時以這張表為準）。

## 總數

- 擺設資料 630 種，其中關卡或過場舞台實際用到 347 種（關卡 320 種、舞台 46 種）。
- 用到的裡面：現在會動 131 種；**現實裡會動、現在靜止 12 種**；被碰到該有反應 54 種（已經有 19 種）；地圖上可互動 23 種。
- 貼圖上畫死的煙、火、光、水（半透明淡色超過 6%）：6 種。

## 逐類

| 分類 | 用到幾種 | 現在會動 | 該動但靜止 | 被碰到該有反應 | 畫死的效果 | 怎麼動、來源 |
|---|---|---|---|---|---|---|
| 熱：湯、茶、鍋、爐 | 18 | 11 | 0 | 1 | 0 | 熱：一縷縷熱氣（steam_wisps）或噴口蒸汽（steam） |
| 火：火焰、蠟燭、火盆 | 2 | 1 | 0 | 0 | 0 | （人工）逃生梯是構造 |
| 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 16 | 8 | 1 | 11 | 0 | 懸掛：頂端固定、下垂部分擺動（sway_hang）；被碰到會晃 |
| 電：燈、霓虹、招牌、螢幕 | 40 | 34 | 5 | 0 | 1 | 電：燈的微閃、螢幕掃描、窗光生命（已有機制） |
| 風：布、旗、晾衣、雨棚、傘 | 15 | 3 | 3 | 6 | 0 | 風：只動可活動的部分（sway／sway_hang，同一區風向一致） |
| 風：植物 | 11 | 9 | 0 | 9 | 1 | （人工）枯枝，沒有葉子 |
| 機械：風扇、馬達、泵 | 5 | 3 | 1 | 0 | 0 | 電：葉片轉動（要先把葉片分層）或機殼微震 |
| 水：水窪、漏水、排水、水桶 | 9 | 6 | 2 | 8 | 0 | 水：滴水、水流、漣漪（drip／flow／ripple） |
| 動物 | 3 | 2 | 0 | 2 | 0 | （人工）生物：紙箱裡的貓在睡（呼吸起伏）；主角靠近會抬頭，附近有槍響會縮進箱子再探頭 |
| 輕的小東西：罐、紙、袋 | 17 | 1 | 0 | 17 | 0 | 靜止；被踢到可以滾動或翻動 |
| 靜止的家具與構造 | 211 | 53 | 0 | 0 | 4 | 靜止：家具、建築、器材、牆上的東西，現實裡不會自己動 |

## 現實裡會動、現在靜止（逐件）

| 擺設 | 名稱 | 分類 | 該怎麼動、來源 | 關卡／舞台用到 | 畫死的效果 |
|---|---|---|---|---|---|
| `clearwater__plain_wall_clock` | 沒有聲音的掛鐘 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | （人工）電：秒針在走（安靜的鐘，只有秒針動） | 1／0 | — |
| `mezzanine__exhaust_fan` | 大型換氣扇 | 機械：風扇、馬達、泵 | 電：葉片轉動（要先把葉片分層）或機殼微震 | 1／0 | — |
| `clinic__water_dispenser` | 飲水機 | 水：水窪、漏水、排水、水桶 | 水：滴水、水流、漣漪（drip／flow／ripple） | 2／0 | — |
| `tianqiong_corridor__water_cooler` | 辦公室飲水機 | 水：水窪、漏水、排水、水桶 | 水：滴水、水流、漣漪（drip／flow／ripple） | 1／0 | — |
| `hangar_light` | 機庫燈 | 電：燈、霓虹、招牌、螢幕 | 電：燈的微閃、螢幕掃描、窗光生命（已有機制） | 9／0 | — |
| `basement_door__wet_floor_sign` | 「小心地滑」警示牌與積水 | 電：燈、霓虹、招牌、螢幕 | 電：燈的微閃、螢幕掃描、窗光生命（已有機制） | 1／0 | — |
| `gate_hall__pass_kiosk` | 換證機 | 電：燈、霓虹、招牌、螢幕 | 電：燈的微閃、螢幕掃描、窗光生命（已有機制） | 1／0 | — |
| `mezzanine__notice_terminal` | 公共通知終端 | 電：燈、霓虹、招牌、螢幕 | 電：燈的微閃、螢幕掃描、窗光生命（已有機制） | 1／0 | — |
| `revival_lounge__commission_terminal` | 公用委託終端 | 電：燈、霓虹、招牌、螢幕 | 電：燈的微閃、螢幕掃描、窗光生命（已有機制） | 1／0 | — |
| `rooftop__clothesline` | 屋頂的曬衣繩 | 風：布、旗、晾衣、雨棚、傘 | 風：只動可活動的部分（sway／sway_hang，同一區風向一致） | 2／0 | — |
| `harbor_plaza__fallen_umbrellas` | 掉在地上的傘 | 風：布、旗、晾衣、雨棚、傘 | 風：只動可活動的部分（sway／sway_hang，同一區風向一致） | 1／0 | — |
| `suo_boat__boat_umbrella` | 船上撐開的傘 | 風：布、旗、晾衣、雨棚、傘 | 風：只動可活動的部分（sway／sway_hang，同一區風向一致） | 0／1 | — |

## 被碰到該有反應（逐件）

| 擺設 | 名稱 | 分類 | 現在的動態 | 已經有反應 | 關卡／舞台用到 |
|---|---|---|---|---|---|
| `dawn_noodle_stall__cat_box_bed` | 紙箱貓窩 | 動物 | 呼吸 | 有 | 1／0 |
| `dock_warehouse__watchdog_dock` | 看門狗的充電座 | 動物 | 窗光生命 | 還沒有 | 1／0 |
| `ch2_medic_transport__chain_hook` | 鐵柵門的鍊子與掛鉤 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 靜止 | 還沒有 | 0／1 |
| `dawn_noodle_stall__hanging_lantern` | 掛著的小燈籠 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 擺動、懸掛擺動、燈閃 | 有 | 1／1 |
| `dock_warehouse__hoist_chain` | 吊鏈與吊鉤 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 擺動、懸掛擺動 | 有 | 1／0 |
| `ending_a_stall__wet_umbrella_hung` | 掛著晾乾的傘 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 擺動、懸掛擺動 | 有 | 0／1 |
| `gantry_crane` | 龍門吊 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 窗光生命、燈閃 | 還沒有 | 2／0 |
| `lamp_warm` | 吊燈 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 燈閃 | 還沒有 | 6／0 |
| `mezzanine__hanging_cables` | 垂掛的線纜束 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 擺動、懸掛擺動、窗光生命 | 有 | 1／0 |
| `nursing_ward__scarf` | 掛勾上的舊圍巾 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 靜止 | 還沒有 | 1／0 |
| `pawnshop_kitchen__paper_shade_lamp` | 紙罩吊燈 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 擺動、懸掛擺動、燈閃 | 有 | 5／0 |
| `radio_workbench__pegboard_tools` | 掛滿工具的洞洞板 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 靜止 | 還沒有 | 5／0 |
| `yong_hideout__pendant_bulbs` | 三盞吊燈 | 懸掛：燈籠、吊燈、鍊、纜線、吊掛物 | 擺動、懸掛擺動、燈閃 | 有 | 1／0 |
| `anchor_phone_booth__gutter_downpipe` | 落水管與水柱 | 水：水窪、漏水、排水、水桶 | 水流 | 還沒有 | 1／0 |
| `basement_door__leaking_pipe` | 漏水的管接頭 | 水：水窪、漏水、排水、水桶 | 漣漪 | 還沒有 | 1／0 |
| `clinic__water_dispenser` | 飲水機 | 水：水窪、漏水、排水、水桶 | 靜止 | 還沒有 | 2／0 |
| `harbor_street__steam_manhole` | 冒蒸汽的排水孔 | 水：水窪、漏水、排水、水桶 | 蒸汽 | 還沒有 | 3／0 |
| `pawnshop_front__leak_bucket` | 漏水桶 | 水：水窪、漏水、排水、水桶 | 漣漪、滴水 | 還沒有 | 6／0 |
| `puddle` | 積水 | 水：水窪、漏水、排水、水桶 | 漣漪 | 還沒有 | 7／0 |
| `rooftop__rain_collecting_barrel` | 集雨桶 | 水：水窪、漏水、排水、水桶 | 水流 | 還沒有 | 3／0 |
| `tianqiong_corridor__water_cooler` | 辦公室飲水機 | 水：水窪、漏水、排水、水桶 | 靜止 | 還沒有 | 1／0 |
| `pawnshop_kitchen__hanging_pans` | 掛鍋架 | 熱：湯、茶、鍋、爐 | 靜止 | 還沒有 | 5／0 |
| `anchor_phone_booth__trash_bags` | 垃圾袋堆 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `broadcast_outside__sandbag_barrier` | 沙袋與擋水板 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `ch2_medic_transport__equipment_bag` | 醫護周轉裝備袋 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 0／2 |
| `clearwater__sun_chart_notes` | 凜算窗戶方向的紙 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `common__lost_and_found_box` | 失物招領紙箱 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `dumpster` | 大型垃圾箱 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 2／0 |
| `factory_office__scattered_papers` | 散落一地的紙 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `nursing_ward__visitor_chair` | 探訪椅與探訪袋 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `pawnshop_front__fare_jar` | 「船錢」罐 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 5／0 |
| `pawnshop_front__range_target_rack` | 牆上的舊靶紙架 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `pawnshop_front__trainer_power_cart` | 訓練器的電瓶推車 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `pawnshop_kitchen__old_fridge` | 貼滿紙條的老冰箱 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 5／0 |
| `rain_chase_alley__alley_dumpster` | 巷子的垃圾箱 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `revival_lounge__bottle_wall_shelf` | 發光酒瓶牆架 | 輕的小東西：罐、紙、袋 | 燈閃 | 還沒有 | 3／0 |
| `rooftop__folding_chairs_boxes` | 折疊椅與紙箱 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 2／0 |
| `trash_can` | 垃圾桶 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 3／0 |
| `yong_hideout__money_sacks` | 錢袋與錢箱 | 輕的小東西：罐、紙、袋 | 靜止 | 還沒有 | 1／0 |
| `clearwater__white_curtains` | 白紗窗簾 | 風：布、旗、晾衣、雨棚、傘 | 擺動、懸掛擺動 | 有 | 1／0 |
| `clothesline` | 晾衣架 | 風：布、旗、晾衣、雨棚、傘 | 擺動、懸掛擺動 | 有 | 1／0 |
| `harbor_plaza__fallen_umbrellas` | 掉在地上的傘 | 風：布、旗、晾衣、雨棚、傘 | 靜止 | 還沒有 | 1／0 |
| `nursing_ward__bed_curtain` | 床簾 | 風：布、旗、晾衣、雨棚、傘 | 擺動、懸掛擺動 | 有 | 1／0 |
| `rooftop__clothesline` | 屋頂的曬衣繩 | 風：布、旗、晾衣、雨棚、傘 | 靜止 | 還沒有 | 2／0 |
| `suo_boat__boat_umbrella` | 船上撐開的傘 | 風：布、旗、晾衣、雨棚、傘 | 靜止 | 還沒有 | 0／1 |
| `clearwater__tall_floor_plant` | 落地大植物 | 風：植物 | 擺動 | 有 | 1／0 |
| `sunlit_district__flower_planters` | 花槽與白花 | 風：植物 | 擺動 | 有 | 1／0 |
| `tianqiong_corridor__modern_planter` | 走廊的白色盆栽 | 風：植物 | 擺動 | 有 | 1／0 |
| `tree_fir_1` | 冷杉 | 風：植物 | 擺動 | 有 | 3／0 |
| `tree_island` | 歪脖子樹 | 風：植物 | 擺動 | 有 | 1／0 |
| `tree_jacaranda` | 藍花楹 | 風：植物 | 擺動 | 有 | 2／0 |
| `tree_pine_1` | 松樹 | 風：植物 | 擺動 | 有 | 2／0 |
| `tree_pine_2` | 矮松樹 | 風：植物 | 擺動 | 有 | 1／0 |
| `tree_quiver` | 箭袋樹 | 風：植物 | 擺動 | 有 | 1／0 |

## 貼圖上畫死的效果（候選，逐件人工確認）

自動偵測的是半透明的淡色大片，玻璃、金屬反光也會被抓到；人工看過的結論寫在最後一欄。

| 擺設 | 名稱 | 效果 | 現在的動態 |
|---|---|---|---|
| `harbor_plaza__queue_barriers` | 復原排隊欄杆 | 藍白（蒸汽／煙） 6% | 靜止 |
| `street_lamp` | 路燈 | 藍白（蒸汽／煙） 10% | 燈閃 |
| `sunlit_district__street_clock` | 街頭立鐘 | 藍白（蒸汽／煙） 10% | 靜止 |
| `sunlit_district__white_bench` | 白色長椅 | 藍白（蒸汽／煙） 13% | 靜止 |
| `tianqiong_corridor__sleek_bench` | 走廊長凳 | 藍白（蒸汽／煙） 16% | 靜止 |
| `tree_branch` | 枯枝 | 藍白（蒸汽／煙） 12% | 靜止 |

自動偵測抓不到實心的煙（賽璐璐畫法的煙幾乎不透明）。2026-12-04 把所有和熱、火有關的擺設逐張看過原圖：用到的九張（麵碗、攤車、麵攤吃完的桌子、屋頂傘下的茶、阿梨家的湯鍋與電鍋、市場茶桶、通用麵攤、廣播站冷卻閥）已經把畫死的煙拿掉，換成會動的熱氣或蒸汽。

還沒有地方用到、圖上仍有畫死的煙（要用之前先清掉並寫熱氣）：`dawn_noodle_stall__broth_stove`、`ending_a_stall__bowl_steam`、`ending_a_stall__owe_sign_stall`、`guest_book_room__incense_burner`、`guest_book_room__tea_cart`、`pawnshop_bathroom__gas_heater`、`radio_workbench__soldering_station`、`revival_lounge__meal_cart`、`sunlit_noodle_stall__bench_two_bowls`、`sunlit_noodle_stall__sunny_stall`、`broadcast_roof__exhaust_vent`。

## 過場舞台上該動但靜止、要看劇情的（人工，給過場線）

永遠會動的已經在共用元件上解掉（市場燈籠與霓虹、當舖門外霓虹、茶壺）；下面這些熱不熱、開不開由劇本決定，要在舞台資料加。

| 舞台 | 部件 | 來源與做法 |
|---|---|---|
| 當舖廚房（ch1_pawnshop_kitchen） | 水壺 kettle | 熱：加一層 {"kind": "steam", "id": "kettle_steam", "pos": [壺嘴], "visible": false}，燒開時用 prop_visible 打開。ch1_c14_home 裡爐火先關、壺裡裝的是水桶的水，那一段不該冒 |
| 當舖廚房（ch1_pawnshop_kitchen） | 飯碗 meal_bowl | 熱：同上，碗上一層 steam，剛盛好時打開、吃完關掉；碗的圖也用在空碗，不能寫死在圖上 |
| 當舖廚房（ch1_pawnshop_kitchen） | 瓦斯爐 stove_flame、stove_heat | 火：只有 ch1_c14_home 開場幾秒開著（劇本：凜把火關掉），其他場景都關著。哪幾場該開由劇本決定 |
