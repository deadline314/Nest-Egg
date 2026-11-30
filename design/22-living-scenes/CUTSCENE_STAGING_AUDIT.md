# 過場的鏡頭與走位總檢（總檢第 21 項，NE-495）

> 狀態：第一輪（自動掃描）與第二輪（截圖目看）完成。表上的自動項目是靜態模型算出來的候選；目看過的寫在「第二輪目看」與各節的判定裡。

## 摘要

範圍：137 段有舞台的過場（開頭 8、第一章 44、第二章 55、第三章 27、第四章 1、第六章 2），加上關卡裡會坐、靠、蹲或操作東西的 17 位場景人物。

| 項目 | 違反段數 | 說明 |
|---|---|---|
| 1 面對面 | 33 | 背對 32 段：其中 9 段是第三章辦公大廳凜在玻璃外自言自語（刻意）、2 段是老K邊做事邊回答；第一章開場「天亮」老K背對凜講航被接走（建議改）；其餘多在第二章市場與收容所，候選待逐句對照台詞。另有貼邊、講者被擋 |
| 2 鏡頭 | 3 | 講者沒換、鏡頭回到兩步前的位置；沒有小抖動 |
| 3 進出場 | 4 | 憑空出現 3 步、突然消失 3 步；沒有瞬移 |
| 4 姿勢與道具 | 6 段過場＋5 位場景人物 | 見「接觸動作清單（NE-530）」：375 筆，對不上 24、待確認 11 |
| 5 構圖 | 10 | 主體偏離 2 段；演員外框不到畫面 6%（空）8 段；6%～8% 偏空 28 段（目看，不算違反）。目看另有被前景或對話框擋住、背景圖外的暗色帶 |
| 6 節奏 | 48 | 太短讀不完 1 段（自動台詞）；超過兩倍 0 段；連續 3 句以上鏡頭與站位不動 48 段（說話的人仍有點頭與手勢） |
| 7 畫風 | 只記錄 | 見「舞台畫風」 |
| 8 接縫 | 118 | 開頭全部淡入；結尾只有 19 段在劇本裡淡出，其餘由播放器直接收掉畫面 |
| 9 比例 | 3 | 同一條地面線上的身高比偏 5% 以上；老K在當舖舞台 1.02、開場與第四章 0.96，待過場對關卡的換算基準一起決定 |

**接觸動作（NE-530）**：過場裡坐、蹲、伸手、拿起、放開、道具移動共 **375 筆**，對不上 **24 筆**（6 段過場）、待確認 11 筆；關卡場景人物 17 位，對不上 5 位（靠姿但身後沒有可以靠的東西），3 位要劇情旗標才出現、這一輪沒拍到。

**劇本有、舞台沒演**（補查，NE-530 的缺口）：對照劇本的舞台指示，確定的缺口 9 筆，其中該坐卻站著的 5 段場次——第一章屋頂鷺（劇本：坐在水塔邊）、第一章復原館凜（坐下）、第三章晴岸接待凜（坐下）、第三章看房凜（坐椅）、第三章兩次問傘凜與老K（坐定）——另有第三章員工門外凜該靠牆。有座位、超過 6 句卻沒有人坐的候選 2 段（都是當舖廚房），同舞台多段加總另列（復原館 14 段 41 句沒有人坐）。所有坐姿拼成兩張圖給使用者看。

**最常見的三類**：1 結尾直接收掉畫面（118 段）；2 連續好幾句鏡頭與站位不動（48 段）；3 背對（32 段，其中 11 段確認是刻意的）。

**建議先修**：結尾的接縫（播放器一處涵蓋大多數段落；依接手的是關卡、過場、選擇、戰鬥分別處理）。接觸動作的對不上集中在第二章收容所的兩段（s13 擔架與家屬出口面板），一起修最有效率；靠姿的場景人物缺可靠的牆或欄杆，屬於關卡擺位。

## 接觸動作清單（NE-530）

量法：每一個接觸步驟做完時拍一張（過場倍率），印出演員的姿勢、站位、臀部（hip 骨）與最低的腳骨高度；坐姿看臀部是否在座面、腳是否踩地，用手的互動放大看手與物件是否碰到、有沒有穿進去。截圖先看接觸表，所有「對不上」都再放大確認過（放大後推翻了 10 筆原本以為對不上的醫護拿鎖，實際上手一直在鎖上）。

坐姿（NE-530 更正）：第二輪原本只量了腳骨離地，沒有量臀部對座面，所以把幾格判成對得上是錯的。改用臀部（骨盆零件最低的點）對座位頂面的量法後（工具 `tools/seat_contact_scan.tscn`，過場測試裡也有同一個檢查），49 個坐姿步驟、12 種坐法裡**對不上 11 種**：第二章客房的鄭、陳、洪坐在座位前段、背離椅背 11～14 像素；阿梨浮在座面上方 2.7 像素；診所的凜浮在檢查台上方 6.7 像素；麵攤的凜浮在長凳上方 6.1 像素；小薇陷進座位 0.6～0.9 像素；電話亭的鷺坐在長椅左端外緣；第三章晨窗的凜陷進椅子 1.2 像素；開場的航坐在沒有登記座位的床上。只有租攤窗口的櫃員本來就坐對（他的辦公椅在窗台後面、看不到，和售票窗口一樣）。天台茶桌的鷺沒有標成坐，實際是靠著桌子半蹲、凳子空著，列入要改成坐的。全部修正見 NE-530。站立時腳骨離地面 8～14 像素是骨架的腳踝高度，不是浮空。

### 劇本有、舞台沒演（對照劇本的舞台指示）

對照方法：只看 `design/13-story-v2/` 的 SCRIPT_CH01～06 與 PROLOGUE_SCRIPT。第一章取分鏡表的角色、構圖、【動】【鏡】列與表演欄，其他章取逐場稿的敘述句（引號裡的台詞不算），找坐、靠、蹲、跪、躺、拿、遞、放、按、端、握、擦、扶、開（門／抽屜等）。每一句對到同一場的過場（依場次編號），看過場裡有沒有對應的姿勢或接觸步驟。共抽出 213 句，86 句的場次有舞台過場；其餘 127 句的場次目前是關卡裡的對話或氣泡，沒有舞台過場，不在這張表。

這個對照只看「有沒有這一類步驟」，比較寬：例如劇本寫「遞紙」、過場裡有任何一次伸手就算有演。所以下表是確定的缺口，不是全部。

| 劇本 | 場次 | 舞台指示 | 對應的過場 | 舞台上 |
|---|---|---|---|---|
| SCRIPT_CH01 第 566、569、574 行 | C1-03 屋頂 | 鷺**坐在水塔邊**，抽菸 | ch1_t_egret_1、ch1_t_egret_sunday | 鷺站著 |
| SCRIPT_CH01 第 960、968 行 | C1-12 復原館 | 凜走進來，**坐下**（吧台） | ch1_t_ali_meet_*、ch1_t_ali_1 等 14 段 | 凜在吧台前站著，吧台高腳凳是背景圖的一部分，沒有人坐 |
| SCRIPT_CH03 第 316 行 | C15 晴岸接待 | 林小姐先把椅子拉到桌前，**凜坐下**腳著地 | ch3_t_c15_posted | 凜站著，舞台沒有椅子 |
| SCRIPT_CH03 第 331 行 | C16 看房 | 凜量窗臺、推遮陽板、**坐椅** | ch3_t_c16_morning、ch3_t_c16_late | 晨光那段凜蹲在椅子旁，午後那段站著；兩段都沒有坐上椅子 |
| SCRIPT_CH03 第 385 行 | C20 員工門外 | 凜**靠在可支撐的實牆**，手持筆記 | ch3_t_c20_* 7 段 | 凜站在玻璃門邊，沒有靠牆 |
| SCRIPT_CH03 第 415 行 | C22 兩次問傘 | 桌椅前後層，**坐定**腳著地、手在碗旁 | ch3_t_c22_* 5 段 | 凜和老K都站著，桌邊的兩張椅子空著 |
| SCRIPT_CH01 第 957 行 | C1-12 | 角落**靠著一把油紙傘**（道具） | ch1_t_ali_* | 待確認舞台上有沒有這把傘 |
| SCRIPT_CH02 第 185 行 | S06 | 阿梨的油紙傘**放在自己腳邊**（道具） | ch2_t_s06_* | 待確認 |
| PROLOGUE_SCRIPT 第 50 行 | P01 | 路人收傘、**放進傘桶** | ch1_p01_door | 過場裡沒有路人與傘桶（只有街景） |

劇本有寫、舞台也有演的姿勢：C1-09 凜在金屬台上坐起、S13 凜蹲下檢視、S14 鷺扶扶手坐起、S20 洪拉開椅子再坐。

### 有座位、對話超過 6 句、沒有人坐（候選，不判對錯）

舞台設定裡有椅子、凳子、長椅、床或擔架（以舞台資料的物件名稱判斷；畫在背景圖裡的座位抓不到），同一段超過 6 句台詞，卻沒有人坐的過場：

| 過場 | 舞台 | 台詞 | 座位 |
|---|---|---|---|
| ch1_c14_home | 當舖廚房 | 9 句 | 桌邊兩張椅子 |
| ch3_t_c22_door | 當舖廚房 | 8 句 | 同上 |

同一個舞台的多段加總也值得看（每段都不到 7 句，但合起來很長）：

| 舞台 | 座位 | 段數 | 台詞合計 | 有人坐的段 |
|---|---|---|---|---|
| 當舖廚房 | 椅子 | 6 | 26 | 0 |
| 復原館（阿梨的店） | 吧台凳 | 14 | 41 | 0 |
| 天台茶桌 | 凳子 | 8 | 31 | 0（鷺靠著桌子站，兩張凳子空著） |
| 收容所擔架 | 擔架 | 3 | 13 | 0（擔架是給傷者躺的） |
| 麵攤 | 凳子 | 17 | 49 | 2 |

### 所有坐姿（給使用者看）

每個舞台、每個座位各一格，過場倍率，標出腳骨離舞台地面線的距離（站立時是 8～14 像素的腳踝高度；明顯更大＝腳懸空或坐在高處）：

- ![坐姿一](../../pm/Nest-Egg/images/NE-495-sitting-1.png)
- ![坐姿二](../../pm/Nest-Egg/images/NE-495-sitting-2.png)

要使用者決定的：復原室（ch1_revival_room）凜坐在高的金屬診療台邊，腳懸空約 63 像素（第一格第三張）。我判為合理（高台本來就踩不到地，臀部在台面上），但這是使用者點名的那一類，交給他看。小薇（帳房兩格）的 82 像素是她坐在比走道高一階的房間裡，腳踩在那一階的地板上。

> **更正（NE-531）**：電話亭長椅 ch2_t_s14_return 的接觸動作原本全部判為對得上，實際播放時傘沒有人拿、凜用戰鬥跪姿、鷺的背包脫離身體、前後穿插。原因是這張表只判「手有沒有碰到物件」，裁切小、只看步驟結束的那一格，沒有判動作讀起來對不對。所以下表的「對得上」只代表手碰到東西；傘、蹲跪姿勢、配件、前後層次另外用整格畫面重看（NE-530、NE-531）。

### 對不上與待確認

| 過場 | 步 | 角色 | 動作 | 物件 | 判定 | 說明 | 截圖 |
|---|---|---|---|---|---|---|---|
| ch1_t_ali_evening_close | 11 | — | 放開道具 | ali_lounge_closing_cup | 對不上 | 放開後杯子停在胸口高度的半空中，下面沒有檯面 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch1_t_ali_evening_close.png) |
| ch1_t_ali_evening_close | 12 | ali | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch1_t_ali_evening_close.png) |
| ch1_c14_home | 24 | k | 拿起 | kettle | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch1_c14_home.png) |
| ch1_c14_home | 25 | k | 伸手 | — | 對不上 | 水壺舉得太高，擋住老K的臉 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch1_c14_home.png) |
| ch1_c14_home | 47 | k | 手收回 | — | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch1_c14_home.png) |
| ch1_c14_home | 49 | k | 伸手 | — | 待確認 | 水壺停在龍頭旁、老K的手在壺把附近，放大看不出有沒有握住 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch1_c14_home.png) |
| ch2_t_s13_cut | 12 | medic | 伸手 | family_exit_panel | 對不上 | 要按左邊牆上的家屬出口面板，手卻伸向鐵門 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_cut.png) |
| ch2_t_s13_cut | 13 | — | 道具移動 | family_exit_panel | 對不上 | 面板移動時手不在面板上 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_cut.png) |
| ch2_t_s13_cut | 15 | medic | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_cut.png) |
| ch2_t_s13_keep | 32 | medic | 伸手 | family_exit_panel | 對不上 | 要按左邊牆上的家屬出口面板，手卻伸向右邊的鐵門 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_keep.png) |
| ch2_t_s13_keep | 33 | — | 道具移動 | family_exit_panel | 待確認 | 面板移動時手的位置對不上，要逐步確認 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_keep.png) |
| ch2_t_s13_keep | 35 | medic | 手收回 | — | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_keep.png) |
| ch2_t_s13_fall | 13 | porter_front | 伸手 | transport_stretcher | 對不上 | 前面的搬運工要抬擔架，手垂在身側（記錄裡有「搆不到舞台座標，維持原本手臂」的警告） | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 14 | porter_front | 拿起 | transport_stretcher | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 15 | porter_rear | 伸手 | transport_stretcher | 對不上 | 後面的搬運工要抬擔架，手插在口袋（同樣的警告） | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 35 | porter_front | 蹲 | — | 對不上 | 前面的搬運工應該蹲下，卻直直站在床邊 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 36 | porter_rear | 蹲 | — | 對不上 | 後面的搬運工應該蹲下，卻直直站在床邊 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 45 | porter_front | 伸手 | transport_strap_chest | 對不上 | 要拉胸前的固定帶，手垂在身側 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 48 | porter_front | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 50 | porter_front | 伸手 | transport_strap_hips | 對不上 | 要拉腰部的固定帶，手插在腰上 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 52 | porter_front | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 61 | rin | 伸手 | family_exit_panel | 對不上 | 凜要按左邊牆上的家屬出口面板，手卻伸向鐵門 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 62 | — | 道具移動 | family_exit_panel | 待確認 | 面板移動時手不在面板上 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 78 | porter_rear | 伸手 | head | 對不上 | 站起來後傘停在頭頂上方的半空中，手沒有拿著 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 82 | porter_front | 伸手 | transport_stretcher | 對不上 | 要推擔架，手垂在身側；傷者浮在床墊上方 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 83 | porter_front | 拿起 | transport_stretcher | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 84 | porter_rear | 伸手 | transport_stretcher | 對不上 | 後面的搬運工要推擔架，手垂在身側 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 89 | — | 放開道具 | transport_stretcher | 待確認 | 畫面幾乎全黑，看不到放開的動作 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s13_fall | 90 | — | 放開道具 | egret_broken_umbrella | 待確認 | 同上 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s13_fall.png) |
| ch2_t_s20_done | 37 | hong | 拿起 | hong_envelope | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s20_done.png) |
| ch2_t_s20_done | 38 | hong | 伸手 | — | 待確認 | 把信封往背後收時手肘往前翻、手在肩後，姿勢彆扭 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch2_t_s20_done.png) |
| ch3_t_c15_posted | 4 | lin | 伸手 | showroom_receipt_stamp | 待確認 | 手碰到收件章，但用遠側的手往身後折著去拿，手肘往後彎，姿勢彆扭 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch3_t_c15_posted.png) |
| ch3_t_c15_posted | 5 | lin | 拿起 | showroom_receipt_stamp | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch3_t_c15_posted.png) |
| ch3_t_c16_late | 6 | rin | 伸手 | late_window_chair | 對不上 | 凜要扶椅背，手停在腰側，椅背在大腿旁 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch3_t_c16_late.png) |
| ch3_t_c16_late | 9 | — | 道具移動 | late_window_chair | 對不上 | 椅子被移到凜身後時她的手不在椅子上 | [圖](../../pm/Nest-Egg/images/NE-495-contact-ch3_t_c16_late.png) |

### 關卡裡的場景人物

| 人物 | 區域 | 姿勢／工作 | 判定 | 說明 |
|---|---|---|---|---|
| ch1_egret | ch1_rooftop | lean | 對不上 | 靠的姿勢但身後沒有可以靠的東西，雙腳張開站在空地上 |
| ch1_street_worker | ch1_street | lean | 對不上 | 同上，靠姿站在欄杆前的空地上，沒有碰到牆 |
| ch2_egret | ch2_rooftop | lean | 對不上 | 同上 |
| ch2_street_worker | ch2_harbor_street | lean | 對不上 | 同上 |
| night_worker | level_01 | lean | 對不上 | 同上，站在電話亭與牆之間，兩邊都沒有碰到 |
| ch2_guard | ch2_loading | rest | 對得上 | 靠著貨箱坐在地上 |
| ch2_xiaowei | ch2_ledger_office | sit | 對得上 | 坐在床邊，腳踩地 |
| repairman_chen | level_02 | squat／敲打 | 對得上 | 蹲著敲打 |
| ch2_banyan | ch2_market | 攪拌 | 對得上 | 手在茶桶上 |
| ch2_vig | ch2_market | 平板 | 對得上 | 平板在手上 |
| nurse | level_02 | 平板 | 對得上 | 平板在手上，站在病床旁 |
| ch2_hawker | ch2_market | 整理 | 對得上 | 在攤前整理 |
| ah_po | level_01 | 攪拌 | 對得上 | 在攤車後攪鍋子 |
| ch5_pear | ch5_revival_lounge | 擦手 | 對得上 | 站在吧台旁 |
| ch3_gatekeeper | ch3_gate_hall | sit（旗標後） | 沒拍到 | 要寫入劇情旗標才坐在凳子上，這一輪沒有拍到 |
| ch1_ali_stall | ch1_stall | 攪拌（旗標後） | 沒拍到 | 要寫入劇情旗標才出現在麵攤，這一輪沒有拍到 |
| ch3_old_k_kitchen | ch3_pawnshop | 攪拌（旗標後） | 沒拍到 | 要寫入劇情旗標才出現在廚房，這一輪沒有拍到 |

靠姿的五位：![靠姿](../../pm/Nest-Egg/images/NE-495-contact-npc-lean.png)

### 全部接觸動作

| 過場 | 步 | 角色 | 動作 | 物件 | 判定 | 說明 |
|---|---|---|---|---|---|---|
| cut_c1_shop | 2 | rin | 蹲／跪 | — | 對得上 | 凜單膝跪地，膝與腳貼地 |
| cut_c1_shop | 4 | boy | 坐 | — | 對得上 | 航坐在床沿，腳踩地 |
| cut_c3_terminal | 2 | rin | 蹲／跪 | — | 對得上 | 凜蹲在終端機前 |
| cut_c7_elevator | 2 | rin | 蹲／跪 | — | 對得上 | 凜蹲在電梯裡 |
| ch1_t_ali_2_ordered | 4 | rin | 伸手 | ali_lounge_soup_bowl | 對得上 | 湯碗在凜手上 |
| ch1_t_ali_2_ordered | 5 | rin | 拿起 | ali_lounge_soup_bowl | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_ali_2_ordered | 6 | rin | 伸手 | 舞台座標 [212.8, 162.2] | 對得上 | 端碗到嘴邊 |
| ch1_t_ali_2_ordered | 8 | rin | 伸手 | 舞台座標 [221.04, 174.2] | 對得上 | 手在碗上 |
| ch1_t_ali_2_ordered | 9 | — | 放開道具 | ali_lounge_soup_bowl | 對得上 | 碗放回吧台 |
| ch1_t_ali_2_ordered | 10 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_ali_2_sit | 4 | ali | 伸手 | ali_lounge_soup_pot | 對得上 | 阿梨手握湯鍋把手 |
| ch1_t_ali_2_sit | 5 | — | 道具移動 | ali_lounge_soup_pot | 對得上 | 湯鍋跟著手 |
| ch1_t_ali_2_sit | 6 | ali | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_ali_evening_close | 6 | ali | 伸手 | ali_lounge_closing_cup | 對得上 | 杯子在手上 |
| ch1_t_ali_evening_close | 7 | ali | 拿起 | ali_lounge_closing_cup | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_ali_evening_close | 8 | ali | 伸手 | 舞台座標 [284.992, 168.408] | 對得上 | 杯子在手上 |
| ch1_t_ali_evening_close | 9 | ali | 伸手 | 舞台座標 [270.992, 168.408] | 對得上 | 杯子在手上 |
| ch1_t_ali_evening_close | 10 | ali | 伸手 | 舞台座標 [270.992, 173.408] | 對得上 | 杯子在手上 |
| ch1_t_ali_evening_close | 11 | — | 放開道具 | ali_lounge_closing_cup | 對不上 | 放開後杯子停在胸口高度的半空中，下面沒有檯面 |
| ch1_t_ali_evening_close | 12 | ali | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_supper_stay_meal | 3 | rin | 坐 | — | 對得上 | 凜坐在矮凳上，腳踩地 |
| ch1_t_supper_stay_meal | 6 | rin | 伸手 | meal_chopsticks | 對得上 | 筷子到碗 |
| ch1_t_supper_stay_meal | 7 | rin | 拿起 | meal_chopsticks | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_supper_stay_meal | 9 | rin | 伸手 | 舞台座標 [339.0145, 240.0285] | 對得上 | 筷子到嘴邊 |
| ch1_t_supper_stay_meal | 10 | — | 道具移動 | meal_noodles | 對得上 | 筷子跟著手 |
| ch1_t_supper_stay_meal | 11 | rin | 伸手 | head | 對得上 | 手到頭側 |
| ch1_t_supper_stay_meal | 14 | — | 道具移動 | meal_noodles | 對得上 | 筷子跟著手 |
| ch1_t_supper_stay_meal | 15 | rin | 伸手 | 舞台座標 [339.0145, 240.0285] | 對得上 | 筷子在手上 |
| ch1_t_supper_stay_meal | 16 | rin | 伸手 | 舞台座標 [339.0145, 255.0285] | 對得上 | 筷子到碗 |
| ch1_t_supper_stay_meal | 17 | — | 放開道具 | meal_chopsticks | 對得上 | 筷子放回碗邊 |
| ch1_t_supper_stay_meal | 18 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_supper_stay_address | 3 | rin | 坐 | — | 對得上 | 坐在矮凳上，腳踩地 |
| ch1_c09_wake | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch1_t_clinic_backup_registered | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch1_t_clinic_backup_missing | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch1_c14_home | 8 | rin | 伸手 | stove_dial | 對得上 | 凜在爐邊，手到爐子開關 |
| ch1_c14_home | 9 | — | 道具移動 | stove_dial | 對得上 | 爐子開關跟著手轉 |
| ch1_c14_home | 13 | rin | 手收回 | — | 對得上 | 沒有單獨拍；道具交接的另一半 |
| ch1_c14_home | 23 | k | 伸手 | kettle | 對得上 | 老K手提水壺 |
| ch1_c14_home | 24 | k | 拿起 | kettle | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_c14_home | 25 | k | 伸手 | — | 對不上 | 水壺舉得太高，擋住老K的臉 |
| ch1_c14_home | 26 | k | 伸手 | — | 對得上 | 水壺在手上 |
| ch1_c14_home | 30 | k | 蹲 | — | 對得上 | 老K蹲在甕前 |
| ch1_c14_home | 31 | k | 伸手 | — | 對得上 | 手扶水壺在龍頭下 |
| ch1_c14_home | 32 | k | 伸手 | kettle_lid | 對得上 | 手到壺蓋 |
| ch1_c14_home | 33 | — | 道具移動 | kettle_lid | 對得上 | 壺蓋跟著手 |
| ch1_c14_home | 34 | k | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_c14_home | 35 | k | 伸手 | urn_lever | 對得上 | 手到龍頭開關 |
| ch1_c14_home | 36 | — | 道具移動 | urn_lever | 對得上 | 開關轉動 |
| ch1_c14_home | 42 | — | 道具移動 | urn_lever | 對得上 | 開關轉回 |
| ch1_c14_home | 43 | k | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_c14_home | 44 | k | 伸手 | kettle_lid | 對得上 | 手到壺蓋 |
| ch1_c14_home | 45 | — | 道具移動 | kettle_lid | 對得上 | 壺蓋蓋回 |
| ch1_c14_home | 47 | k | 手收回 | — | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_c14_home | 49 | k | 伸手 | — | 待確認 | 水壺停在龍頭旁、老K的手在壺把附近，放大看不出有沒有握住 |
| ch1_c14_home | 53 | k | 伸手 | 舞台座標 [235.110571081409, 149.498481166464 | 對得上 | 手到桌上的水壺 |
| ch1_c14_home | 54 | — | 放開道具 | kettle | 對得上 | 水壺放在桌上 |
| ch1_c14_home | 55 | k | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_clinic_tray_prompt | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch1_t_clinic_cloth_look | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch1_t_clinic_cloth_decide | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch1_t_clinic_cloth_take | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch1_t_clinic_cloth_take | 5 | rin | 伸手 | clinic_cup | 對得上 | 手到杯子 |
| ch1_t_clinic_cloth_take | 6 | rin | 拿起 | clinic_cup | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_clinic_cloth_take | 7 | rin | 伸手 | 舞台座標 [330.0, 164.909936189608] | 對得上 | 手在台面上 |
| ch1_t_clinic_cloth_take | 8 | rin | 伸手 | 舞台座標 [343.0, 164.909936189608] | 對得上 | 手在台面上 |
| ch1_t_clinic_cloth_take | 9 | rin | 伸手 | 舞台座標 [343.0, 167.909936189608] | 對得上 | 手在台面上 |
| ch1_t_clinic_cloth_take | 10 | — | 放開道具 | clinic_cup | 對得上 | 杯子留在托盤上 |
| ch1_t_clinic_cloth_take | 11 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_clinic_cloth_take | 12 | rin | 伸手 | clinic_cloth | 對得上 | 手到托盤上的布 |
| ch1_t_clinic_cloth_take | 13 | rin | 拿起 | clinic_cloth | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_clinic_cloth_take | 14 | rin | 伸手 | 舞台座標 [326.0, 167.72170089549] | 對得上 | 手收到背後口袋 |
| ch1_t_clinic_cloth_take | 15 | rin | 伸手 | 舞台座標 [315.0, 168.0] | 對得上 | 手在背後 |
| ch1_t_clinic_cloth_take | 18 | — | 放開道具 | clinic_cloth | 對得上 | 布收起 |
| ch1_t_clinic_cloth_take | 19 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch1_t_clinic_cloth_leave | 2 | rin | 坐 | — | 對得上 | 坐在高的診療台邊，腳懸空（高台本來就踩不到地，刻意）；臀部在台面上 |
| ch2_t_s01_settle | 4 | k | 伸手 | towel | 對得上 | 老K手上拿著毛巾 |
| ch2_t_s01_settle | 5 | — | 道具移動 | towel | 對得上 | 毛巾跟著手 |
| ch2_t_s01_settle | 6 | k | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s01_settle | 8 | rin | 伸手 | towel | 對得上 | 凜接過毛巾 |
| ch2_t_s01_settle | 9 | rin | 拿起 | towel | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s01_settle | 10 | rin | 伸手 | head | 對得上 | 毛巾擦頭髮 |
| ch2_t_s01_settle | 11 | rin | 伸手 | head | 對得上 | 手在頭上 |
| ch2_t_s01_settle | 12 | rin | 伸手 | head | 對得上 | 手在頭上 |
| ch2_t_s01_settle | 14 | rin | 伸手 | 舞台座標 [293.2, 200.3] | 對得上 | 毛巾拿在胸前 |
| ch2_t_s01_settle | 15 | — | 放開道具 | towel | 對得上 | 毛巾收起 |
| ch2_t_s01_settle | 16 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s01_settled | 4 | — | 道具移動 | towel | 對得上 | 毛巾跟著手 |
| ch2_t_s01_reaction | 4 | — | 道具移動 | towel | 對得上 | 毛巾跟著手 |
| ch2_t_s01_reaction_left | 4 | — | 道具移動 | towel | 對得上 | 毛巾跟著手 |
| ch2_t_s03_tea | 6 | egret | 伸手 | rin_roof_cup | 對得上 | 鷺坐著，手到杯子 |
| ch2_t_s03_tea | 7 | egret | 拿起 | rin_roof_cup | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s03_tea | 8 | egret | 伸手 | 舞台座標 [300.4, 204.18] | 對得上 | 杯子在手上 |
| ch2_t_s03_tea | 9 | — | 放開道具 | rin_roof_cup | 對得上 | 杯子放回桌上 |
| ch2_t_s03_tea | 10 | egret | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s03_brief | 6 | egret | 伸手 | public_aisle_pass | 對得上 | 通行證交接，手對得上 |
| ch2_t_s03_brief | 8 | egret | 拿起 | public_aisle_pass | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s03_brief | 14 | egret | 伸手 | 舞台座標 [324.0, 176.0] | 對得上 | 通行證交接，手對得上 |
| ch2_t_s03_brief | 15 | rin | 伸手 | public_aisle_pass | 對得上 | 通行證交接，手對得上 |
| ch2_t_s03_brief | 16 | — | 放開道具 | public_aisle_pass | 對得上 | 通行證交接，手對得上 |
| ch2_t_s03_brief | 17 | rin | 拿起 | public_aisle_pass | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s03_brief | 18 | egret | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s03_brief | 19 | rin | 伸手 | 舞台座標 [310.0, 181.0] | 對得上 | 通行證交接，手對得上 |
| ch2_t_s03_brief | 21 | — | 放開道具 | public_aisle_pass | 對得上 | 通行證交接，手對得上 |
| ch2_t_s03_brief | 22 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s22_greycoat | 7 | greycoat | 伸手 | watcher_black_umbrella | 對得上 | 遠處的監視者撐傘，距離很遠，看得出拿著傘 |
| ch2_t_s22_greycoat | 9 | greycoat | 拿起 | watcher_black_umbrella | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s22_greycoat | 10 | greycoat | 伸手 | — | 對得上 | 遠處的監視者撐傘，距離很遠，看得出拿著傘 |
| ch2_t_s22_greycoat | 13 | greycoat | 伸手 | — | 對得上 | 遠處的監視者撐傘，距離很遠，看得出拿著傘 |
| ch2_t_s22_greycoat | 15 | — | 放開道具 | watcher_black_umbrella | 對得上 | 遠處的監視者撐傘，距離很遠，看得出拿著傘 |
| ch2_t_s22_greycoat | 16 | greycoat | 伸手 | watcher_closed_umbrella | 對得上 | 遠處的監視者撐傘，距離很遠，看得出拿著傘 |
| ch2_t_s22_greycoat | 18 | greycoat | 拿起 | watcher_closed_umbrella | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s22_greycoat | 19 | greycoat | 伸手 | — | 對得上 | 遠處的監視者撐傘，距離很遠，看得出拿著傘 |
| ch2_t_s22_greycoat | 32 | rin | 蹲／跪 | — | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 34 | rin | 伸手 | rin_roof_cup | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 35 | rin | 拿起 | rin_roof_cup | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s22_greycoat | 36 | rin | 伸手 | 舞台座標 [280.0, 184.0] | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 39 | rin | 伸手 | 舞台座標 [273.0, 154.0] | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 41 | rin | 伸手 | 舞台座標 [280.0, 184.0] | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 42 | rin | 蹲／跪 | — | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 44 | rin | 伸手 | 舞台座標 [292.56, 204.18] | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 45 | — | 放開道具 | rin_roof_cup | 對得上 | 凜蹲在桌邊，手到杯子 |
| ch2_t_s22_greycoat | 47 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s05_gate | 4 | rin | 伸手 | public_aisle_pass | 對得上 | 通行證在凜手上 |
| ch2_t_s05_gate | 6 | rin | 拿起 | public_aisle_pass | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s05_gate | 7 | rin | 伸手 | 舞台座標 [322.0, 253.0] | 對得上 | 遞出通行證 |
| ch2_t_s05_gate | 8 | patroller | 伸手 | public_aisle_pass | 對得上 | 巡查員的手接到通行證 |
| ch2_t_s05_gate | 10 | patroller | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s05_gate | 13 | rin | 伸手 | 舞台座標 [315.0, 253.0] | 對得上 | 凜收回手 |
| ch2_t_s05_gate | 15 | — | 放開道具 | public_aisle_pass | 對得上 | 通行證交出 |
| ch2_t_s05_gate | 16 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s08_contract | 3 | window_clerk | 坐 | — | 對得上 | 窗口職員坐著、手在桌上的合約與章 |
| ch2_t_s08_contract | 9 | window_clerk | 伸手 | 舞台座標 [367.504415584416, 274.91948051948] | 對得上 | 窗口職員坐著、手在桌上的合約與章 |
| ch2_t_s08_contract | 10 | window_clerk | 拿起 | rent_contract_stamp | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s08_contract | 11 | window_clerk | 伸手 | 舞台座標 [378.8, 264.006980519481] | 對得上 | 窗口職員坐著、手在桌上的合約與章 |
| ch2_t_s08_contract | 12 | window_clerk | 伸手 | 舞台座標 [378.8, 273.006980519481] | 對得上 | 窗口職員坐著、手在桌上的合約與章 |
| ch2_t_s08_contract | 16 | window_clerk | 伸手 | 舞台座標 [378.8, 264.006980519481] | 對得上 | 窗口職員坐著、手在桌上的合約與章 |
| ch2_t_s08_contract | 17 | window_clerk | 伸手 | 舞台座標 [367.504415584416, 274.91948051948] | 對得上 | 窗口職員坐著、手在桌上的合約與章 |
| ch2_t_s08_contract | 18 | — | 放開道具 | rent_contract_stamp | 對得上 | 窗口職員坐著、手在桌上的合約與章 |
| ch2_t_s08_contract | 19 | window_clerk | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s08_contract_revisit | 3 | window_clerk | 坐 | — | 對得上 | 窗口職員坐在窗口後 |
| ch2_t_s11_intro | 6 | rin | 伸手 | s11_contract_copy | 對得上 | 合約副本拿在手上 |
| ch2_t_s11_intro | 8 | rin | 拿起 | s11_contract_copy | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s11_intro | 9 | rin | 伸手 | 舞台座標 [234.4, 197.0] | 對得上 | 合約副本拿在手上 |
| ch2_t_s11_intro | 11 | rin | 伸手 | 舞台座標 [234.4, 206.9] | 對得上 | 合約副本拿在手上 |
| ch2_t_s11_intro | 13 | rin | 伸手 | 舞台座標 [234.4, 207.7] | 對得上 | 合約副本拿在手上 |
| ch2_t_s11_intro | 15 | rin | 伸手 | 舞台座標 [234.4, 208.7] | 對得上 | 合約副本拿在手上 |
| ch2_t_s11_intro | 17 | rin | 伸手 | 舞台座標 [234.4, 209.5] | 對得上 | 合約副本拿在手上 |
| ch2_t_s11_intro | 19 | rin | 伸手 | 舞台座標 [234.4, 210.3] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 21 | rin | 伸手 | 舞台座標 [234.4, 211.3] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 23 | rin | 伸手 | 舞台座標 [234.4, 212.1] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 25 | rin | 伸手 | 舞台座標 [234.4, 213.1] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 26 | — | 放開道具 | s11_contract_copy | 對得上 | 文件放到桌邊 |
| ch2_t_s11_intro | 27 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s11_intro | 29 | rin | 伸手 | s11_interest_receipt | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 31 | rin | 拿起 | s11_interest_receipt | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s11_intro | 32 | rin | 伸手 | 舞台座標 [248.4, 197.0] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 34 | rin | 伸手 | 舞台座標 [248.4, 206.9] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 36 | rin | 伸手 | 舞台座標 [248.4, 207.7] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 38 | rin | 伸手 | 舞台座標 [248.4, 208.7] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 40 | rin | 伸手 | 舞台座標 [248.4, 209.5] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 42 | rin | 伸手 | 舞台座標 [248.4, 210.3] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 44 | rin | 伸手 | 舞台座標 [248.4, 211.3] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 46 | rin | 伸手 | 舞台座標 [248.4, 212.1] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 48 | rin | 伸手 | 舞台座標 [248.4, 213.1] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 49 | — | 放開道具 | s11_interest_receipt | 對得上 | 收據放下 |
| ch2_t_s11_intro | 50 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s11_intro | 52 | rin | 伸手 | s11_collection_copy | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 54 | rin | 拿起 | s11_collection_copy | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s11_intro | 55 | rin | 伸手 | 舞台座標 [262.4, 197.0] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 57 | rin | 伸手 | 舞台座標 [262.4, 206.9] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 59 | rin | 伸手 | 舞台座標 [262.4, 207.7] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 61 | rin | 伸手 | 舞台座標 [262.4, 208.7] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 63 | rin | 伸手 | 舞台座標 [262.4, 209.5] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 65 | rin | 伸手 | 舞台座標 [262.4, 210.3] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 67 | rin | 伸手 | 舞台座標 [262.4, 211.3] | 對得上 | 文件拿在手上翻看 |
| ch2_t_s11_intro | 69 | rin | 伸手 | 舞台座標 [262.4, 212.1] | 對得上 | 文件在手上 |
| ch2_t_s11_intro | 71 | rin | 伸手 | 舞台座標 [262.4, 213.1] | 對得上 | 文件在手上 |
| ch2_t_s11_intro | 72 | — | 放開道具 | s11_collection_copy | 對得上 | 文件放下 |
| ch2_t_s11_intro | 73 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s11_xiaowei | 4 | xiaowei | 坐 | — | 對得上 | 小薇坐在椅子上 |
| ch2_t_s11_boxes | 5 | xiaowei | 坐 | — | 對得上 | 小薇坐在椅子上 |
| ch2_t_s13_cut | 12 | medic | 伸手 | family_exit_panel | 對不上 | 要按左邊牆上的家屬出口面板，手卻伸向鐵門 |
| ch2_t_s13_cut | 13 | — | 道具移動 | family_exit_panel | 對不上 | 面板移動時手不在面板上 |
| ch2_t_s13_cut | 15 | medic | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_keep | 6 | — | 道具移動 | medic_pause_lock | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 8 | medic | 伸手 | medic_pause_lock | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 9 | medic | 拿起 | medic_pause_lock | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_keep | 10 | medic | 伸手 | 舞台座標 [531.0, 229.0] | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 11 | — | 放開道具 | medic_pause_lock | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 14 | — | 道具移動 | medic_maintenance_key | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 16 | medic | 伸手 | medic_maintenance_key | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 17 | medic | 拿起 | medic_maintenance_key | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_keep | 18 | medic | 伸手 | 舞台座標 [531.0, 229.0] | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 20 | medic | 伸手 | 舞台座標 [531.0, 229.0] | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 21 | medic | 伸手 | pelvis | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 23 | — | 放開道具 | medic_maintenance_key | 對得上 | 醫護從胸前口袋拿出紅色暫停鎖、掛到腰帶上，手一直在鎖與鑰匙上（放大確認） |
| ch2_t_s13_keep | 24 | medic | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_keep | 32 | medic | 伸手 | family_exit_panel | 對不上 | 要按左邊牆上的家屬出口面板，手卻伸向右邊的鐵門 |
| ch2_t_s13_keep | 33 | — | 道具移動 | family_exit_panel | 待確認 | 面板移動時手的位置對不上，要逐步確認 |
| ch2_t_s13_keep | 35 | medic | 手收回 | — | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 2 | rin | 蹲／跪 | — | 對得上 | 凜往前撲 |
| ch2_t_s13_fall | 13 | porter_front | 伸手 | transport_stretcher | 對不上 | 前面的搬運工要抬擔架，手垂在身側（記錄裡有「搆不到舞台座標，維持原本手臂」的警告） |
| ch2_t_s13_fall | 14 | porter_front | 拿起 | transport_stretcher | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 15 | porter_rear | 伸手 | transport_stretcher | 對不上 | 後面的搬運工要抬擔架，手插在口袋（同樣的警告） |
| ch2_t_s13_fall | 18 | — | 放開道具 | transport_stretcher | 對得上 | 搬運工的手握在擔架把手上 |
| ch2_t_s13_fall | 19 | porter_front | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 20 | porter_rear | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 23 | porter_front | 蹲／跪 | — | 對得上 | 搬運工蹲在倒地的人旁 |
| ch2_t_s13_fall | 24 | porter_rear | 蹲／跪 | — | 對得上 | 同上 |
| ch2_t_s13_fall | 26 | porter_front | 伸手 | torso | 對得上 | 手扶倒地者的軀幹 |
| ch2_t_s13_fall | 27 | porter_rear | 伸手 | leg_front_lower | 對得上 | 後面的搬運工抓住腿 |
| ch2_t_s13_fall | 35 | porter_front | 蹲 | — | 對不上 | 前面的搬運工應該蹲下，卻直直站在床邊 |
| ch2_t_s13_fall | 36 | porter_rear | 蹲 | — | 對不上 | 後面的搬運工應該蹲下，卻直直站在床邊 |
| ch2_t_s13_fall | 39 | porter_front | 手收回 | — | 對得上 | 沒有單獨拍；道具交接的另一半 |
| ch2_t_s13_fall | 40 | porter_rear | 手收回 | — | 對得上 | 沒有單獨拍；道具交接的另一半 |
| ch2_t_s13_fall | 45 | porter_front | 伸手 | transport_strap_chest | 對不上 | 要拉胸前的固定帶，手垂在身側 |
| ch2_t_s13_fall | 48 | porter_front | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 50 | porter_front | 伸手 | transport_strap_hips | 對不上 | 要拉腰部的固定帶，手插在腰上 |
| ch2_t_s13_fall | 52 | porter_front | 手收回 | — | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 54 | porter_front | 蹲／跪 | — | 對得上 | 前面的搬運工蹲在床邊 |
| ch2_t_s13_fall | 57 | porter_front | 伸手 | egret_equipment_bag | 對得上 | 手到床下的裝備袋 |
| ch2_t_s13_fall | 58 | porter_front | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 61 | rin | 伸手 | family_exit_panel | 對不上 | 凜要按左邊牆上的家屬出口面板，手卻伸向鐵門 |
| ch2_t_s13_fall | 62 | — | 道具移動 | family_exit_panel | 待確認 | 面板移動時手不在面板上 |
| ch2_t_s13_fall | 66 | rin | 手收回 | — | 對得上 | 沒有單獨拍；道具交接的另一半 |
| ch2_t_s13_fall | 71 | porter_rear | 蹲／跪 | — | 對得上 | 後面的搬運工蹲在傘下 |
| ch2_t_s13_fall | 73 | porter_rear | 伸手 | egret_broken_umbrella | 對得上 | 手握傘 |
| ch2_t_s13_fall | 74 | porter_rear | 拿起 | egret_broken_umbrella | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 75 | porter_rear | 伸手 | head | 對得上 | 手到頭部 |
| ch2_t_s13_fall | 78 | porter_rear | 伸手 | head | 對不上 | 站起來後傘停在頭頂上方的半空中，手沒有拿著 |
| ch2_t_s13_fall | 82 | porter_front | 伸手 | transport_stretcher | 對不上 | 要推擔架，手垂在身側；傷者浮在床墊上方 |
| ch2_t_s13_fall | 83 | porter_front | 拿起 | transport_stretcher | 對不上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s13_fall | 84 | porter_rear | 伸手 | transport_stretcher | 對不上 | 後面的搬運工要推擔架，手垂在身側 |
| ch2_t_s13_fall | 89 | — | 放開道具 | transport_stretcher | 待確認 | 畫面幾乎全黑，看不到放開的動作 |
| ch2_t_s13_fall | 90 | — | 放開道具 | egret_broken_umbrella | 待確認 | 同上 |
| ch2_t_s13_fall | 99 | rin | 手收回 | — | 對得上 | 沒有單獨拍；道具交接的另一半 |
| ch2_t_s14_return | 2 | egret | 坐 | — | 對不上（NE-531 重排）| 鷺坐在長椅上，腳踩地 |
| ch2_t_s14_return | 8 | egret | 伸手 | 舞台座標 [224.0, 248.0] | 對不上（NE-531 重排）| 手握傘柄 |
| ch2_t_s14_return | 12 | egret | 手收回 | — | 對不上（NE-531 重排）| 沒有單獨拍；道具交接的另一半 |
| ch2_t_s14_return | 26 | rin | 蹲／跪 | — | 對不上（NE-531 重排）| 凜蹲在長椅旁 |
| ch2_t_s14_return | 28 | rin | 伸手 | egret_broken_umbrella | 對不上（NE-531 重排）| 手到壞掉的傘 |
| ch2_t_s14_return | 29 | rin | 拿起 | egret_broken_umbrella | 對不上（NE-531 重排）| 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s14_return | 30 | rin | 伸手 | 舞台座標 [300.0, 226.0] | 對不上（NE-531 重排）| 手握傘骨 |
| ch2_t_s14_return | 32 | rin | 伸手 | 舞台座標 [295.0, 216.0] | 對不上（NE-531 重排）| 手握傘骨 |
| ch2_t_s14_return | 33 | egret | 伸手 | egret_broken_umbrella | 對不上（NE-531 重排）| 兩人的手在傘上 |
| ch2_t_s14_return | 35 | — | 放開道具 | egret_broken_umbrella | 對不上（NE-531 重排）| 傘交出 |
| ch2_t_s14_return | 36 | egret | 拿起 | egret_broken_umbrella | 對不上（NE-531 重排）| 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s14_return | 37 | egret | 伸手 | 舞台座標 [285.0, 220.0] | 對不上（NE-531 重排）| 手到傘 |
| ch2_t_s14_return | 38 | rin | 手收回 | — | 對不上（NE-531 重排）| 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s14_return | 39 | egret | 蹲 | — | 對不上（NE-531 重排）| 鷺蹲下 |
| ch2_t_s14_return | 41 | egret | 伸手 | egret_equipment_bag | 對不上（NE-531 重排）| 手到裝備袋 |
| ch2_t_s14_return | 42 | egret | 拿起 | egret_equipment_bag | 對不上（NE-531 重排）| 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s14_return | 43 | egret | 伸手 | 舞台座標 [258.0, 224.0] | 對不上（NE-531 重排）| 手在裝備袋上 |
| ch2_t_s14_quiet | 7 | egret | 伸手 | egret_broken_umbrella | 對得上 | 手握傘 |
| ch2_t_s14_quiet | 8 | egret | 拿起 | egret_broken_umbrella | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s14_quiet | 9 | egret | 伸手 | egret_equipment_bag | 對得上 | 手到裝備袋 |
| ch2_t_s14_quiet | 10 | egret | 拿起 | egret_equipment_bag | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s18_ticket | 2 | ali | 坐 | — | 對得上 | 阿梨坐在紅椅上，腳踩地 |
| ch2_t_s18_ticket | 7 | zheng | 伸手 | 舞台座標 [392.875, 161.09375] | 對得上 | 鄭手上拿著票 |
| ch2_t_s18_ticket | 9 | zheng | 拿起 | zheng_meal_slip | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s18_ticket | 10 | zheng | 伸手 | 舞台座標 [373.875, 171.231770833333] | 對得上 | 票在手上 |
| ch2_t_s18_ticket | 12 | zheng | 伸手 | 舞台座標 [373.875, 172.1953125] | 對得上 | 票在手上 |
| ch2_t_s18_ticket | 14 | zheng | 伸手 | 舞台座標 [373.875, 172.966145833333] | 對得上 | 票在手上 |
| ch2_t_s18_ticket | 16 | zheng | 伸手 | 舞台座標 [373.875, 173.9296875] | 對得上 | 票在手上 |
| ch2_t_s18_ticket | 18 | zheng | 伸手 | 舞台座標 [373.875, 174.700520833333] | 對得上 | 票在手上 |
| ch2_t_s18_ticket | 20 | zheng | 伸手 | 舞台座標 [373.875, 175.471354166667] | 對得上 | 票在手上 |
| ch2_t_s18_ticket | 22 | zheng | 伸手 | 舞台座標 [373.875, 176.434895833333] | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s18_ticket | 24 | zheng | 伸手 | 舞台座標 [373.875, 177.205729166667] | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s18_ticket | 26 | zheng | 伸手 | 舞台座標 [373.875, 178.169270833333] | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s18_ticket | 27 | — | 放開道具 | zheng_meal_slip | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s18_ticket | 28 | zheng | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s18_dad | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s18_dad | 3 | zheng | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s18_name | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s18_name | 3 | zheng | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s18_wrong | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s18_wrong | 3 | zheng | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s18_done | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s18_done | 3 | zheng | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_band | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_wrong_death | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_wrong_death | 3 | chen | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_quiet | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_quiet | 3 | chen | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_wrong_soup | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_wrong_soup | 3 | chen | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_done | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s19_done | 3 | chen | 坐 | — | 對得上 | 坐著，腳踩地 |
| ch2_t_s19_done | 5 | ali | 伸手 | chen_rainhood | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 6 | — | 道具移動 | chen_rainhood | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 7 | ali | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s19_done | 8 | ali | 伸手 | chen_raincoat | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 9 | ali | 拿起 | chen_raincoat | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s19_done | 10 | ali | 伸手 | 舞台座標 [250.0, 191.0] | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 11 | — | 放開道具 | chen_raincoat | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 12 | ali | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s19_done | 13 | ali | 伸手 | chen_pear_soup | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 15 | ali | 拿起 | chen_pear_soup | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s19_done | 16 | ali | 伸手 | 舞台座標 [280.0, 162.24] | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 17 | ali | 伸手 | 舞台座標 [280.0, 175.24] | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 18 | — | 放開道具 | chen_pear_soup | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s19_done | 19 | ali | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s19_done | 20 | — | 道具移動 | chen_pear_soup | 對得上 | 雨衣、湯碗跟著手，放回桌上 |
| ch2_t_s20_letter | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s20_wrong | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s20_wrong | 3 | hong | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s20_story | 2 | ali | 坐 | — | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_story | 3 | hong | 坐 | — | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_wrong_fine | 2 | ali | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s20_wrong_fine | 3 | hong | 坐 | — | 對得上 | 坐在紅椅上，腳踩地 |
| ch2_t_s20_done | 2 | ali | 坐 | — | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 3 | hong | 坐 | — | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 6 | ali | 伸手 | hong_pen | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 7 | ali | 拿起 | hong_pen | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s20_done | 8 | ali | 伸手 | 舞台座標 [281.125, 177.75] | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 9 | — | 放開道具 | hong_pen | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 10 | ali | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s20_done | 11 | — | 道具移動 | hong_pen | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 12 | hong | 伸手 | hong_pen | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 13 | hong | 拿起 | hong_pen | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s20_done | 14 | hong | 坐 | — | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 15 | hong | 伸手 | 舞台座標 [362.25, 174.25] | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 16 | hong | 伸手 | 舞台座標 [369.25, 174.25] | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 18 | hong | 伸手 | 舞台座標 [369.0, 177.75] | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 19 | — | 放開道具 | hong_pen | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 20 | — | 道具移動 | hong_pen | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 21 | hong | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s20_done | 22 | hong | 坐 | — | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 24 | ali | 伸手 | hong_envelope | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 25 | — | 道具移動 | hong_envelope | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 26 | ali | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s20_done | 27 | — | 道具移動 | hong_envelope | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 30 | hong | 伸手 | hong_letter | 對得上 | 坐在椅子上腳踩地；手和桌上的票、筆、信封對得上 |
| ch2_t_s20_done | 31 | hong | 拿起 | hong_letter | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s20_done | 33 | hong | 伸手 | 舞台座標 [364.0, 176.75] | 對得上 | 手到信封 |
| ch2_t_s20_done | 35 | — | 放開道具 | hong_letter | 對得上 | 信放在桌上 |
| ch2_t_s20_done | 36 | hong | 伸手 | hong_envelope | 對得上 | 手到信封 |
| ch2_t_s20_done | 37 | hong | 拿起 | hong_envelope | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s20_done | 38 | hong | 伸手 | — | 待確認 | 把信封往背後收時手肘往前翻、手在肩後，姿勢彆扭 |
| ch2_t_s21_close | 5 | ali | 伸手 | ali_closing_pear | 對得上 | 阿梨在爐前拿梨子到鍋上 |
| ch2_t_s21_close | 6 | ali | 拿起 | ali_closing_pear | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch2_t_s21_close | 8 | ali | 伸手 | 舞台座標 [176.72787456446, 117.394773519164] | 對得上 | 阿梨在爐前拿梨子到鍋上 |
| ch2_t_s21_close | 10 | ali | 伸手 | 舞台座標 [176.72787456446, 125.894773519164] | 對得上 | 阿梨在爐前拿梨子到鍋上 |
| ch2_t_s21_close | 11 | — | 放開道具 | ali_closing_pear | 對得上 | 阿梨在爐前拿梨子到鍋上 |
| ch2_t_s21_close | 12 | — | 道具移動 | ali_closing_pear | 對得上 | 阿梨在爐前拿梨子到鍋上 |
| ch2_t_s21_close | 14 | ali | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c04_counter | 11 | zhi | 伸手 | clinic_review_slip | 對得上 | 智手上拿著審核單 |
| ch3_t_c04_counter | 13 | zhi | 拿起 | clinic_review_slip | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c04_counter | 14 | zhi | 伸手 | 舞台座標 [472.2, 205.0] | 對得上 | 審核單遞出 |
| ch3_t_c04_counter | 15 | rin | 伸手 | clinic_review_slip | 對得上 | 凜的手接到審核單 |
| ch3_t_c04_counter | 17 | — | 放開道具 | clinic_review_slip | 對得上 | 審核單到凜手上 |
| ch3_t_c04_counter | 18 | rin | 拿起 | clinic_review_slip | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c04_counter | 19 | zhi | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c04_counter | 20 | rin | 伸手 | 舞台座標 [449.0, 215.0] | 對得上 | 審核單在凜手上 |
| ch3_t_c04_counter | 23 | — | 放開道具 | clinic_review_slip | 對得上 | 收起 |
| ch3_t_c04_counter | 24 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c15_posted | 4 | lin | 伸手 | showroom_receipt_stamp | 待確認 | 手碰到收件章，但用遠側的手往身後折著去拿，手肘往後彎，姿勢彆扭 |
| ch3_t_c15_posted | 5 | lin | 拿起 | showroom_receipt_stamp | 待確認 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c15_posted | 6 | lin | 伸手 | 舞台座標 [340.52, 211.97125] | 對得上 | 收件章拿在手上 |
| ch3_t_c15_posted | 7 | lin | 伸手 | 舞台座標 [340.52, 218.97125] | 對得上 | 收件章在手上 |
| ch3_t_c15_posted | 11 | lin | 伸手 | 舞台座標 [340.52, 211.97125] | 對得上 | 蓋章 |
| ch3_t_c15_posted | 12 | lin | 伸手 | 舞台座標 [352.0, 221.01125] | 對得上 | 手收回 |
| ch3_t_c15_posted | 13 | — | 放開道具 | showroom_receipt_stamp | 對得上 | 收件章放回桌上 |
| ch3_t_c15_posted | 14 | lin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c16_morning | 4 | rin | 蹲 | — | 對得上 | 凜蹲在窗邊 |
| ch3_t_c16_morning | 6 | rin | 伸手 | morning_paper_ruler | 對得上 | 手到窗臺上的量尺 |
| ch3_t_c16_morning | 8 | rin | 伸手 | morning_paper_ruler | 對得上 | 手到量尺 |
| ch3_t_c16_morning | 10 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |
| ch3_t_c16_late | 6 | rin | 伸手 | late_window_chair | 對不上 | 凜要扶椅背，手停在腰側，椅背在大腿旁 |
| ch3_t_c16_late | 9 | — | 道具移動 | late_window_chair | 對不上 | 椅子被移到凜身後時她的手不在椅子上 |
| ch3_t_c16_late | 12 | rin | 手收回 | — | 對得上 | 沒有單獨拍；道具交接的另一半 |
| ch4_t_homecoming | 12 | rin | 伸手 | copied_ledger | 對得上 | 凜手上拿著抄本 |
| ch4_t_homecoming | 14 | — | 道具移動 | copied_ledger | 對得上 | 抄本在凜手上 |
| ch4_t_homecoming | 15 | rin | 手收回 | — | 對得上 | 同一個動作的另一半，跟著前後伸手的判定 |

## 第二輪目看

| 過場 | 步 | 類別 | 判定 | 說明 |
|---|---|---|---|---|
| cut_c1_shop | 26 | edge | bad | 鏡頭推到航，老K只剩半個身子在左邊緣 |
| cut_c2_hangar | 18 | edge | bad | 講話的監管者被右邊緣切掉 |
| cut_c3_terminal | 9 | composition | bad | 凜被擠到左下角、只剩上半身，畫面中心是終端機 |
| cut_c3_terminal | 10 | composition | bad | 同上 |
| cut_c4_dawn | 4 | pop | bad | 老K在畫面中間憑空出現 |
| cut_c4_dawn | 9 | facing | deliberate? | 老K邊擦手邊背對凜回答；劇情上是在迴避，但他自己的台詞（#12、#16）建議轉過來 |
| cut_c4_dawn | 12 | facing | fix | 老K講「他們半夜來把航接走了」時背對凜，建議轉向凜 |
| cut_c4_dawn | 16 | facing | fix | 同上 |
| ch6_t_control_diag | 2 | occlusion | bad | 講話的燈幾乎整個被控制台與對話框擋住 |
| ch6_t_control_decision | 2 | occlusion | bad | 同上 |
| cut_c5_memory | 8 | no_actor | exception | 白色回憶畫面，只有聲音，刻意 |
| ch1_c14_home | 0 | composition | bad | 廚房鏡頭下方三分之一是舞台背景圖外的暗色 |
| ch3_t_c04_counter | 4 | edge | bad | 櫃檯的芷姐在右邊緣、被螢幕擋住，只露出頭肩 |
| ch3_t_c04_counter | 6 | occlusion | bad | 講話的芷姐被螢幕擋住半張臉 |
| ch3_t_c15_posted | 0 | composition | sparse | 下半畫面是平的地板色塊，舞台是簡單的玻璃格與色塊 |
| ch3_t_c18_box | 10 | facing | deliberate | 凜在玻璃外自言自語，不是對室內兩人說；但她貼在右邊緣 |
| ch3_t_c19_read_tape | 7 | facing | deliberate | 同上 |
| ch3_t_c19_read_tape | 8 | facing | deliberate | 同上 |
| ch3_t_c19_read_tape | 2 | no_actor | exception | 手背字的特寫插入，刻意 |
| ch3_t_c19_read_new | 2 | no_actor | exception | 同上 |
| ch3_t_c18_box | 0 | edge | bad | 辦公大廳的玻璃外鏡頭：凜一直貼在右邊緣（約畫面寬 96%），c18～c20 共 9 段都是這個構圖 |
| ch1_c14_home | 17 | overlap | bad | 凜和老K站在同一個位置，身體疊在一起 |
| ch1_c14_home | 19 | overlap | bad | 同上 |
| ch1_c14_home | 53 | overlap | bad | 同上（拿水壺時） |
| ch1_c14_home | 54 | overlap | bad | 同上 |
| ch1_c14_home | 62 | overlap | bad | 同上（最後一句） |
| ch1_c14_home | 5 | facing | deliberate | 老K在爐邊燒水，背對凜（邊做事邊聽） |
| ch1_t_supper_choice_ordered | 4 | art | note | 麵攤舞台是寫實手繪的灰色雨天街景，和像素風關卡畫風不同 |

各章有違反的段落（自動與目看）截圖：[cut-1](../../pm/Nest-Egg/images/NE-495-staging-cut-1.png)、[ch1-1](../../pm/Nest-Egg/images/NE-495-staging-ch1-1.png)、[ch1-2](../../pm/Nest-Egg/images/NE-495-staging-ch1-2.png)、[ch2-1](../../pm/Nest-Egg/images/NE-495-staging-ch2-1.png)、[ch2-2](../../pm/Nest-Egg/images/NE-495-staging-ch2-2.png)、[ch2-3](../../pm/Nest-Egg/images/NE-495-staging-ch2-3.png)、[ch2-4](../../pm/Nest-Egg/images/NE-495-staging-ch2-4.png)、[ch2-5](../../pm/Nest-Egg/images/NE-495-staging-ch2-5.png)、[ch3-1](../../pm/Nest-Egg/images/NE-495-staging-ch3-1.png)、[ch3-2](../../pm/Nest-Egg/images/NE-495-staging-ch3-2.png)、[ch6-1](../../pm/Nest-Egg/images/NE-495-staging-ch6-1.png)

## 舞台畫風（只記錄，交給畫面線與使用者決定）

關卡是像素風；過場舞台多數是另外生成的插畫，畫風和關卡差異明顯的有：

- **寫實手繪**：第一章麵攤的雨天街景（灰色、近乎照片），和關卡的像素街道差最多。
- **日系動畫插畫**：第二章茶室（紅色布幕、圓桌）、晨光看房的窗邊、天台雨傘下、凜的電話亭長椅。
- **乾淨的向量平塗**：第三章辦公大廳（玻璃會議室）、晴岸接待桌（色塊加玻璃格）、午後看房間、第一章診所。
- **和關卡接近（像素或像素感的插畫）**：當舖前門與櫃檯、廚房、第二章市場、收容所。
同一個人物在不同畫風的舞台之間切換時最明顯（例如凜從像素街道走進寫實麵攤）。

## 沒有涵蓋到的

- 第三章 ch3_t_c20_trade 第 12 步、ch3_t_c20_rest 第 13 步：截圖工具兩次都沒有在那一步停下來，沒有截圖（自動項目照常有）。
- 守門人、麵攤的阿梨、第三章廚房的老K：要寫入劇情旗標才出現，這一輪沒拍。
- 過場對關卡的身高比：這一輪只量了過場內的比例，換算基準還沒並排量。
- 背對的第二章市場（s06）等段落：截圖看得到背對，但哪些是劇本要的（例如邊做生意邊回答）還要逐句對照台詞，列為候選。

## 逐段（有自動違反的段落）

| 過場 | 違反項目 | 細節（步數：內容） |
|---|---|---|
| cut_c1_shop | 面對面、節奏、比例 | 5：自動台詞停 3.5 秒，讀完要 4.2 秒；12：連續 3 句以上鏡頭與演員完全不動；26：「k」貼著畫面邊緣（x=17）；26：聽者「k」背對講者「boy」（正在做事：stir）；0：old_k/rin 的身高比 0.96，其他過場通常是 1.02 |
| cut_c2_hangar | 面對面、構圖、節奏 | 14：連續 3 句以上鏡頭與演員完全不動；18：講者「w」在畫面外，畫面裡是別人；最空 5.5% |
| cut_c3_terminal | 構圖、節奏 | 5：主體中心在畫面寬 24%；9：主體中心在畫面寬 15%；10：連續 3 句以上鏡頭與演員完全不動；10：主體中心在畫面寬 15%；最空 1.9% |
| cut_c4_dawn | 面對面、進出場、比例 | 4：「k」在畫面內憑空出現；9：聽者「k」背對講者「rin」（正在做事：wipe_hands）；12：講者「k」背對聽者「rin」（正在做事：wipe_hands）；14：聽者「k」背對講者「rin」（正在做事：wipe_hands）；16：講者「k」背對聽者「rin」（正在做事：wipe_hands）；0：old_k/rin 的身高比 0.96，其他過場通常是 1.02 |
| cut_c5_memory | 節奏 | 10：連續 3 句以上鏡頭與演員完全不動 |
| cut_c7_elevator | 構圖 | ；最空 2.7% |
| ch1_t_egret_1 | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_meet_booth | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_meet_clinic | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_meet_no_death | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_order | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_name | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_2_ordered | 節奏 | 13：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_2_sit | 節奏 | 9：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_ali_death_topic | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_supper_choice_ordered | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_supper_choice_none | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_supper_paid_goodbye | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_supper_leave_none | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch1_t_supper_stay_meal | 構圖 | ；最空 6.0% |
| ch1_t_supper_stay_address | 構圖、節奏 | 6：連續 3 句以上鏡頭與演員完全不動；最空 6.0% |
| ch1_c09_wake | 節奏 | 8：連續 3 句以上鏡頭與演員完全不動；13：連續 3 句以上鏡頭與演員完全不動；19：連續 3 句以上鏡頭與演員完全不動 |
| ch1_c14_home | 面對面、節奏 | 5：聽者「k」背對講者「rin」；15：講者「k」背對聽者「rin」；16：聽者「k」背對講者「rin」；17：連續 3 句以上鏡頭與演員完全不動；17：講者「k」背對聽者「rin」；19：講者「k」背對聽者「rin」；…共 7 處 |
| ch1_t_egret_sunday | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s01_settle | 節奏 | 20：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s01_settled | 節奏 | 7：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s03_tea | 節奏 | 15：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s03_brief | 面對面、節奏 | 11：連續 3 句以上鏡頭與演員完全不動；25：講者「rin」背對聽者「egret」；25：聽者「egret」背對講者「rin」；26：講者「egret」背對聽者「rin」；26：聽者「rin」背對講者「egret」 |
| ch2_t_s03_rain | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s22_tea | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s22_greycoat | 鏡頭 | 24：講者沒換，鏡頭來回（回到兩步前的位置） |
| ch2_t_s06_open | 面對面、節奏 | 6：講者「ali」背對聽者「rin」；7：連續 3 句以上鏡頭與演員完全不動；7：聽者「ali」背對講者「rin」；10：講者「ali」背對聽者「rin」；11：講者「ali」背對聽者「rin」 |
| ch2_t_s06_open_again | 面對面 | 5：講者「ali」背對聽者「rin」 |
| ch2_t_s06_paid | 面對面 | 5：聽者「ali」背對講者「rin」；6：講者「ali」背對聽者「rin」 |
| ch2_t_s06_ask | 面對面、節奏 | 5：聽者「ali」背對講者「rin」；6：講者「ali」背對聽者「rin」；7：連續 3 句以上鏡頭與演員完全不動；7：聽者「ali」背對講者「rin」 |
| ch2_t_s06_invite | 面對面 | 6：講者「ali」背對聽者「rin」 |
| ch2_t_s06_invite_left | 面對面 | 5：講者「ali」背對聽者「rin」 |
| ch2_t_s06_invite_stayed | 面對面 | 5：講者「ali」背對聽者「rin」 |
| ch2_t_s06_close | 面對面 | 5：聽者「ali」背對講者「rin」；6：講者「ali」背對聽者「rin」 |
| ch2_t_s06_ali_paid_revisit | 面對面 | 5：講者「ali」背對聽者「rin」 |
| ch2_t_s06_ask_late | 面對面、節奏 | 5：聽者「ali」背對講者「rin」；6：講者「ali」背對聽者「rin」；7：連續 3 句以上鏡頭與演員完全不動；7：聽者「ali」背對講者「rin」 |
| ch2_t_s06_later | 面對面 | 5：講者「ali」背對聽者「rin」 |
| ch2_t_s11_intro | 面對面、節奏 | 76：講者「rin」背對聽者「egret」；77：聽者「rin」背對講者「egret」；79：連續 3 句以上鏡頭與演員完全不動；80：講者「rin」背對聽者「egret」 |
| ch2_t_s11_xiaowei | 面對面 | 10：講者「yong」背對聽者「xiaowei」；12：聽者「yong」背對講者「xiaowei」 |
| ch2_t_s11_boxes | 面對面 | 8：講者「egret」背對聽者「rin」 |
| ch2_t_s13_cut | 面對面、進出場、節奏 | 6：講者「yong」背對聽者「xiaowei」；8：連續 3 句以上鏡頭與演員完全不動；8：講者「xiaowei」背對聽者「medic」；10：講者「yong」背對聽者「xiaowei」；20：「xiaowei」在畫面內突然消失 |
| ch2_t_s13_keep | 面對面、進出場、節奏 | 25：講者「yong」背對聽者「xiaowei」；27：連續 3 句以上鏡頭與演員完全不動；27：聽者「xiaowei」背對講者「medic」；29：講者「xiaowei」背對聽者「medic」；30：講者「yong」背對聽者「xiaowei」；41：「xiaowei」在畫面內突然消失；…共 7 處 |
| ch2_t_s13_cabinet | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s13_fall | 面對面、進出場、構圖、節奏 | 6：聽者「egret」背對講者「rin」；7：講者「egret」背對聽者「rin」；8：連續 3 句以上鏡頭與演員完全不動；11：「porter_front」在畫面內憑空出現；12：「porter_rear」在畫面內憑空出現；最空 2.1% |
| ch2_t_s14_return | 面對面 | 18：講者「banyan」背對聽者「resident_side」 |
| ch2_t_s14_quiet | 節奏 | 13：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s18_name | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s19_quiet | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s20_story | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch2_t_s21_close | 構圖、節奏 | 3：主體中心在畫面寬 25%；18：連續 3 句以上鏡頭與演員完全不動 |
| ch3_t_c00_breakfast | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch3_t_c00_go | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch3_t_c04_counter | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch3_t_c04_disease | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch3_t_c15_posted | 節奏 | 17：連續 3 句以上鏡頭與演員完全不動 |
| ch3_t_c16_morning | 構圖 | ；最空 3.6% |
| ch3_t_c16_late | 面對面 | 4：講者「rin」背對聽者「lin」；5：講者「rin」背對聽者「lin」；13：聽者「rin」背對講者「lin」；15：講者「rin」背對聽者「lin」 |
| ch3_t_c18_box | 面對面 | 10：聽者「ye」背對講者「rin」 |
| ch3_t_c19_watch | 面對面 | 13：聽者「ye」背對講者「rin」 |
| ch3_t_c19_read_tape | 面對面 | 7：聽者「ye」背對講者「rin」；8：聽者「ye」背對講者「rin」 |
| ch3_t_c19_read_new | 面對面 | 7：聽者「ye」背對講者「rin」；8：聽者「ye」背對講者「rin」 |
| ch3_t_c20_trade | 鏡頭 | 12：講者沒換，鏡頭來回（回到兩步前的位置） |
| ch3_t_c20_middle | 面對面 | 5：聽者「ye」背對講者「rin」 |
| ch3_t_c20_hold | 面對面 | 8：聽者「ye」背對講者「rin」 |
| ch3_t_c20_rest | 面對面、鏡頭 | 30：講者「ye」背對聽者「old_k」；30：聽者「old_k」背對講者「ye」；13：講者沒換，鏡頭來回（回到兩步前的位置） |
| ch3_t_c20_react | 面對面、節奏 | 4：聽者「ye」背對講者「rin」；6：連續 3 句以上鏡頭與演員完全不動；6：聽者「ye」背對講者「rin」 |
| ch3_t_c20_recorded | 面對面 | 4：聽者「ye」背對講者「rin」 |
| ch3_t_c22_door | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch3_t_c22_second | 節奏 | 6：連續 3 句以上鏡頭與演員完全不動 |
| ch4_t_homecoming | 構圖、比例 | 0：old_k/rin 的身高比 0.96，其他過場通常是 1.02；最空 5.1% |

偏空（6%～8%，目看，不算違反）：ch1_c09_wake、ch1_t_clinic_backup_missing、ch1_t_clinic_backup_registered、ch1_t_clinic_cloth_decide、ch1_t_clinic_cloth_leave、ch1_t_clinic_cloth_look、ch1_t_clinic_cloth_take、ch1_t_clinic_tray_prompt、ch1_t_supper_choice_none、ch1_t_supper_choice_ordered、ch1_t_supper_host_none_prompt、ch1_t_supper_host_prompt、ch1_t_supper_insufficient、ch1_t_supper_leave_none、ch1_t_supper_leave_options、ch1_t_supper_paid_goodbye、ch1_t_supper_pay、ch1_t_supper_return、ch1_t_supper_stay_host、ch1_t_supper_stay_host_none、ch1_t_supper_tab、ch1_t_supper_tab_confirm、ch1_t_supper_tab_goodbye、ch2_t_s17_book、ch2_t_s17_open、ch2_t_s21_close、cut_c1_shop、cut_c6_corridor

