# 第一到第六章關卡巡覽：看得出來的問題

2026-12-24 用雲端機器把第一到第六章全部 61 個關卡、848 格畫面拍了一輪，逐關拼起來看，可疑的地方再放大確認。這份只列問題，沒有改任何關卡。

- 拍攝版本：`53004bfd`；之後有改動的 `ch2_ledger_front`、`ch2_ledger_office` 用 `37073223` 重拍過，問題還在。
- 位置寫成「欄 / 列」，單位是地圖格 (一格 16 像素)，從左上角 0 開始算。24 列高的關卡，地面在第 20 列。
- 附圖都在 `pm/Nest-Egg/images/`。圖上黃字是「關卡 左欄,上列,右欄,下列,放大倍率」。
- 圖是拼起來的，所以會看到好幾個凜、頭被切掉、相鄰兩塊明暗不同、提示字飄在遠處。這些是拍法造成的，不是關卡問題。
- 只看固定畫面，沒有檢查動態、碰撞、戰鬥中的樣子，也沒有檢查剪接畫面。
- 沒有找到糊掉的字或假字。看過的招牌、立牌、海報、門牌都是讀得出來的中文。

## 先修這幾個最划算

| 改一個地方 | 會一起好的 |
|---|---|
| 兩份主題檔的 `hole_chance` 從 0.22 改成 0 | 第 1 項，復原館外兩關的牆壁破洞。改完要重拍確認雨和夜空仍看得到 |
| `factory_office__stopped_clock.png` 重新去背 | 第 3 項，兩關的時鐘。掃過 771 張道具圖，擺進關卡而且沒去背的只有這一張 |
| 吊掛貨箱上方是走道時，吊具縮短到走道底下 | 第 4 項，兩關的木箱 |
| 可打破的牆換一張裂縫圖 | 第 18 項，四處裂牆 |

## 一、嚴重：一眼就看得出不對

| # | 關卡 | 欄 / 列 | 哪裡不對 | 附圖 |
|---|---|---|---|---|
| 1 | `ch2_lounge_front`<br>`ch1_handoff` | 16–24 / 9–12、25–32 / 12–16、32–36 / 9–12、37–40 / 9–16、49–52 / 12–16<br>32–36 / 12–16 | 復原館外的整面大牆，中間缺了好幾塊方形，直接看到後面的夜空和雨，沒有窗框也沒有牆的厚度，像破圖。原因是主題檔的 `hole_chance = 0.22` 會隨機拿掉牆板；用在街上的矮房子看起來像屋頂高低，用在這種大片牆就變成破洞 | `cloud-review-ch2-2.jpg`<br>`cloud-review-ch1-1.jpg` |
| 2 | `ch3_mezzanine` | 14–17 / 24–29.5 | 一整座有底座的落地閥門架掛在半空的牆上，底座離地約 6 格。資料 `mezzanine__pipe_manifold` 設成吊在天花板 | `cloud-review-ch3-1.jpg` |
| 3 | `ch4_factory_office`<br>`ch4_factory_approach` | 24–25 / 12–13<br>58–59 / 11–12 | 時鐘後面有一塊深藍黑的方形底，像貼紙。素材 `factory_office__stopped_clock.png` 沒有去背。`ch4_factory_approach` 那個還被門蓋住一半 | `cloud-review-ch4-1.jpg` |
| 4 | `ch2_loading`<br>`ch4_factory_relay` | 72–75 / 28–32<br>24–26 / 13–17 | 吊掛木箱的吊鉤和吊環穿過走道板，從走道上面冒出來，再往上沒有鏈條 | `cloud-review-ch2-1.jpg`<br>`cloud-review-ch4-2.jpg` |
| 5 | `ch6_broadcast_overpass` | 34 / 12.6–15 | 操作盒連著一截支架浮在欄杆上方，沒有碰到走道或牆。資料 `harbor_plaza__lift_control_box` 是立地的圖，卻設成掛牆 | `cloud-review-ch6-1.jpg` |
| 6 | `ch3_gate_hall` | 57.5–60 / 15.7–20 | 一扇門直接蓋在警衛亭上，亭子只露出右邊一小條窗口 | `cloud-review-ch3-2.jpg` |
| 7 | `ch1_prologue` | 27.5 / 17 | 收音機浮在工作桌上方約 0.7 格。資料 `radio_workbench__cassette_deck` 的 `dy` 是 -31，抬太高 | `cloud-review-ch1-2.jpg` |
| 8 | `ch6_recording_booth` | 15–16 / 17–18 | 一本攤開的書貼在牆上半空，沒有架子或釘子 | `cloud-review-ch6-1.jpg` |
| 9 | `ch3_showroom` | 45–47.5 / 9–13 | 白窗簾過曝成一片白，看不出是窗簾；吊燈還疊在它前面，窗簾後面也沒有窗 | `cloud-review-ch3-2.jpg` |
| 10 | `ch1_vault` | 57 / 15–32 | 一根實心牆柱上下都沒有接到東西，懸在半空 | `cloud-review-ch1-2.jpg` |
| 11 | `ch1_prologue`<br>`ch2_harbor_street`<br>`ch2_market`<br>`ch2_market_gate`<br>`ch2_loading`<br>`ch3_glass_edge`<br>`ch3_plaza`<br>`ch4_factory_approach` | 2–11 / 15–20<br>0–62 / 30–36<br>4–110 / 29–36<br>4–103 / 29–36<br>整條背景 / 28–36<br>8–40 / 13–20<br>8–94 / 29–36<br>12–52 / 13–20 | 背景房子緊貼人行道，門卻只有凜的一半高，店面雨棚只到腰，像娃娃屋。`ch2_market` 最明顯：真人攤販就站在縮小的攤位前面。背景要放大到門比人高，或往後退、中間隔一層圍牆或霧 | `cloud-review-ch1-1.jpg`<br>`cloud-review-ch2-1.jpg`<br>`cloud-review-ch3-3.jpg` |

## 二、中等：停下來看就覺得怪

### 位置不合理、沒有支撐

| # | 關卡 | 欄 / 列 | 哪裡不對 | 附圖 |
|---|---|---|---|---|
| 12 | `ch2_ali_home` | 24–27 / 11–20 | 阿梨家的廚房裡立著一支戶外路燈，就在水槽旁邊 | 無 |
| 13 | `ch2_market_gate`<br>`ch1_booth_alley` | 100–102 / 22–25<br>28–30 / 6–9 | 一排吊掛電線連著橫桿懸在天空中，上面沒有東西吊著。這是近前景的 `cables`，照固定高度放，沒有檢查上方有沒有東西。站在地面看不到，爬上雨棚才會看到 | `cloud-review-ch2-1.jpg` |
| 14 | `ch3_plaza`<br>`ch6_broadcast_roof` | 60 / 30.5–33<br>59.5 / 17.3–19.8 | 一小截梯子加紅燈，上下都沒有接到東西，像掉在畫面上的零件 | `cloud-review-ch3-1.jpg`<br>`cloud-review-ch6-1.jpg` |
| 15 | `ch5_phone_alley`<br>`ch6_broadcast_roof`<br>`ch5_basement_stair` | 52–56 / 14.7–20<br>53.5–57.5 / 14.8–20<br>17–19 / 18.8–20 | 樓梯獨自立著，頂端沒有平台或門，不知道通往哪裡。`ch5_basement_stair` 只有四階，走到頂還是地下室的牆 | `cloud-review-ch5-1.jpg`<br>`cloud-review-ch6-1.jpg` |
| 16 | `ch1_warehouse`<br>`ch1_vault` | 60–72、98–112、147–159 / 37–41<br>8–16、30–42、88–96 / 38–42 | 水管兩頭在牆中間直接斷掉，沒有接到天花板、地板或設備 | `cloud-review-ch1-2.jpg` |
| 17 | `ch1_street` | 132.5 / 46.5–48.5<br>89 / 26.5–28.5 | 燈泡的電線上端沒有接到任何東西，掛在牆面半空 | `cloud-review-ch1-2.jpg` |
| 18 | `ch1_vault`<br>`ch1_street`<br>`ch2_ledger_front` | 114 / 26–29<br>181 / 49–52<br>57 / 18–20 | 可以打破的牆，裂縫是一塊米色貼紙，顏色和牆不合。`ch1_vault` 那塊孤零零立在平台上，像墓碑 | `cloud-review-ch1-3.jpg`<br>`cloud-review-ch2-3.jpg` |
| 19 | `ch4_ward_lamp_bay`<br>`ch3_clinic`<br>`ch4_factory_cleaning` | 29.5 / 13.3–17<br>88 / 11–15<br>70 / 12.3–16 | 切斷的配電管，上端在牆中間就停了，沒有往天花板走。`ch3_clinic` 那個頂端還疊了一盞壁燈 | `cloud-review-ch3-2.jpg` (只拍到下緣) |

### 東西互相穿過或重疊

| # | 關卡 | 欄 / 列 | 哪裡不對 | 附圖 |
|---|---|---|---|---|
| 20 | `ch4_factory_work`<br>`ch4_factory_cleaning` | 45–50 / 14–20<br>30–36 / 14–20 | 平台直接橫切過大沖壓機，機器的上半截在平台上面、下半截在下面 | `cloud-review-ch4-2.jpg` |
| 21 | `ch4_factory_work`<br>`ch4_nursing_ward` | 80–86 / 18<br>38–52 / 16–18 | 平台撞進門裡，從門的兩邊露出來。這扇門打不開也過不去 | `cloud-review-ch4-2.jpg` |
| 22 | `ch5_back_alley` | 20–21.5 / 14.7–17.2 | 漏水的大水管穿過平台，上面開口朝天，下面也沒有接 | `cloud-review-ch5-1.jpg` |
| 23 | `ch1_street` | 103–105 / 26–28 | 壁燈疊在林登的大看板前面，剛好擋住臉 | `cloud-review-ch1-3.jpg` |
| 24 | `ch2_ledger_office` | 33–36 / 6–8 | 日光燈管和一排吊燈疊在一起 | `cloud-review-ch2-3.jpg` |
| 25 | `ch3_clinic` | 60–61、72–74、83–85 / 16–18 | 牆上一整排捲門窗照固定間距放，有幾個直接壓在柱子上 | `cloud-review-ch3-2.jpg` |
| 26 | `ch3_glass_edge` | 6 / 16–20<br>58 / 16–20 | 一截黑色水管立在玻璃窗正前方，上端斷掉 | `cloud-review-ch3-3.jpg` |
| 27 | `ch2_lounge_front` | 46–47 / 16.5–18 | 落地燈的燈桿和底座被椅子擋住，只剩燈罩，像浮在椅背上。這裡是下著雨的館外，卻擺了紙燈罩的落地燈和絨布沙發，上面沒有雨棚，可以一起想 | `cloud-review-ch2-2.jpg` |
| 28 | `ch3_gate_hall` | 36–39 / 16.5–19.5 | 閘門只看得到鎖頭、鑰匙和一截桿子散在暗處，看不出是一扇門；鎖頭比警衛的頭還大 | `cloud-review-ch3-3.jpg` |
| 29 | `ch4_factory_relay` | 66–70 / 9–20 | 探照燈的光直接穿過平台照到下面的地板 | 無 |
| 30 | `ch1_vault` | 62 / 12–17 | 探照燈的桿子上又疊了一盞壁燈 | 無 |

### 大小或高度不對

| # | 關卡 | 欄 / 列 | 哪裡不對 | 附圖 |
|---|---|---|---|---|
| 31 | `ch5_harbor_street` | 17–19.7 / 17.2–20 | 魚攤推車的棚頂只到凜的肩膀，老闆站不進去 | `cloud-review-ch5-2.jpg` |
| 32 | `ch4_ward_lamp_bay`<br>`ch4_nursing_ward` | 14–17.5 / 10–14<br>25–28.5 / 10–14 | 病房的窗戶整扇比門還高，窗台上的仙人掌沒有人碰得到 | 無 |

### 太暗，看不出是什麼

玩家身上有燈，所以走近會亮一點；下面這些是走到旁邊仍然看不清楚的。

| # | 關卡 | 欄 / 列 | 哪裡不對 | 附圖 |
|---|---|---|---|---|
| 33 | `ch1_warehouse` | 76.5–78.5 / 45–49 | 還沒解鎖的電話亭是存檔點，卻是一塊全黑的長方形 | `cloud-review-ch1-3.jpg` |
| 34 | `ch6_harbor_plaza` | 3–6、43–66 / 14–20 | 廣場的大螢幕、貨梯、樓梯都融進黑色背景，只剩窗戶的亮點 | `cloud-review-ch6-2.jpg` |
| 35 | `ch6_rain_chase_alley` | 17–27 / 9–16 | 欄杆和往上的梯子幾乎全黑，追逐時看不出能不能走 | `cloud-review-ch6-2.jpg` |
| 36 | `ch6_ali_homefront` | 1–12、19–27 / 12–20 | 除了窗戶和兩盞燈，整面牆是黑的；地上 (22–24 / 19.5) 有一團東西認不出來 | 無 |
| 37 | `ch5_basement_stair`<br>`ch5_gray_path` | 5–34 / 9–20<br>6–22 / 9–20 | 大片全黑，路邊的擺設只看得到輪廓 | `cloud-review-ch5-1.jpg` |
| 38 | `ch1_vault`<br>`ch2_loading`<br>`ch3_pump`<br>`ch3_mezzanine` | 18–30 / 45–49、37–72 / 30–49<br>94–104 / 30–36<br>40–60 / 31–39<br>25–35 / 18–22 | 設備和棧板都做了，但暗到看不見 | 無 |
| 39 | `ch2_ledger_front`<br>`ch2_ledger_office` | 38–52 / 11–20<br>53.5–55 / 16.7–20 | 候位椅、傘架和書櫃只剩很淡的影子 | 無 |

`ch5_pawnshop` 停電那段也很黑 (31–45、75–83、90–97)，這是劇情要的，不列為問題。但牆上掛燈用的鉤子只是一個灰色的 J，沒有底座和螺絲，看起來像浮在牆上；第六章復電後 `ch6_pawnshop` 更明顯 (39 / 16.5、44 / 17.5、73 / 16.5 等)。見 `cloud-review-ch5-2.jpg`、`cloud-review-ch6-2.jpg`。

## 三、輕微：有空再修

**一片空的牆** (整段只有重複的牆面，沒有擺設)

| 關卡 | 欄 / 列 |
|---|---|
| `ch1_handoff` | 13–24 / 4–12 |
| `ch2_ali_home` | 4–20、28–47 / 9–18。這是住家，最需要生活物品 |
| `ch2_ledger_front` | 4–15、18–27、38–52 / 11–16 |
| `ch3_gate_hall` | 42–56 / 9–20 |
| `ch3_showroom` | 38–45、62–75 / 9–20。展示間卻幾乎沒有展示品 |
| `ch4_factory_office` | 15–19、26–34 / 9–20 |
| `ch4_revival_lounge`、`ch5_revival_lounge` | 12–22、38–48 / 11–16 |
| `ch5_gray_path` | 6–13、42–50 / 9–20 |
| `ch6_ward_reception` | 33–42 / 9–20 |
| `ch2_pawnshop`、`ch3_pawnshop`、`ch4_pawnshop` | 104–111 / 11–20 |

**其他小地方**

| 關卡 | 欄 / 列 | 哪裡不對 |
|---|---|---|
| `ch1_street` | 10–44、124–150、187–199 / 42–46 | 站上中段平台時，遠方城市剪影的下緣露出一整片純黑 |
| `ch1_street` | 190–195 / 51 | 欄杆只到小腿 |
| `ch1_prologue` | 29 / 18–20 | 工作桌右邊被高台蓋住一角 |
| `ch1_rooftop` | 22–25 / 49 | 地上的東西暗到看不出是什麼 |
| `ch3_mezzanine` | 28 / 25 | 吊配電箱的桿子從警示燈正中間穿過 |
| `ch3_pump` | 47.5–57.5 / 30 | 吊軌兩端在半空直接結束 |
| `ch4_factory_approach` | 23–26.5 / 18–20 | 一堆黑色的東西，看不出是土還是廢料 |
| `ch4_factory_cleaning` | 42、52 / 11.5、16.7 | 熄掉的燈具沒有吊桿，其中一盞浮在破窗前面 |
| `ch4_factory_loading`、`ch4_factory_safety`、`ch4_factory_relay` | 69–71 / 13–16、19–21 / 11–14、80–82 / 11–14 | 打開的配電箱掛得比人高很多，站在地上碰不到 |
| `ch4_factory_roof` | 6.7 / 18.5 | 接雨桶上的水龍頭沒有接水管 |
| `ch5_back_alley` | 26 / 16 | 壁燈掛在鐵捲門正前方，門拉不起來 |
| `ch6_recording_booth` | 24–26.7 / 14.5–18 | 吸音棉有一半貼在柱子上 |
| `ch6_broadcast_outside` | 33.7–40 / 17–20 | 鐵皮屋前面疊了三塊平台和操作台，看不出前後 |

## 看過、沒有發現問題的關卡

`ch1_lounge`、`ch1_pawnshop`、`ch1_pawnshop_dawn`、`ch1_stall`、`ch2_rooftop`、`ch3_office_hall`、`ch3_pawnshop` (除了廚房右邊那段空牆)、`ch5_basement_archive`、`ch6_pawnshop_bath`。其中 `ch6_pawnshop_bath` 的比例、擺設和光線最完整，可以當其他室內關的參考。
