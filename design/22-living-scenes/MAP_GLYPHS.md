# 地圖字元：跨章同義的機關與新敵人

同一個字元在每一個關卡意思都要一樣。這份只列各章共用、或地圖線開的字元；各章自己的人物與出入口字元在各章產生器（`tools/level/build_ch*.py`）裡，開新字元前先用 `git grep -n "<字元>" -- data/levels tools/level` 確認沒人用過，再寫進這張表。

引擎保留：`# = ^ | ~ P C H B * & .` 與數字（見 skill `chapter-design`）。

## 機關與拾取（玩法線做的元件，地圖線擺）

| 字元 | 資料 | 是什麼 | 出現在 |
|---|---|---|---|
| `!` | `data/props/suspended_crate.tres` | 吊掛貨箱（NE-397） | 第一章倉庫、第二章裝卸間 |
| `¡` | `data/props/suspended_crate_low.tres` | 短鏈的吊掛貨箱：吊在只有 5 格高的走道底下（NE-456） | 第四章接線廊 |
| `ϛ` | `data/props/decoy_radio_quiet.tres` | 不掛提示的誘餌收音機：同一章已經有一台教過「射中收音機」時用（NE-462） | 第三章夾層（第 61 欄） |
| `ϕ` | `data/props/live_cable_quiet.tres` | 不掛提示的斷電纜：同一區已經有一條電纜教過「射斷電纜」時用（NE-462） | 第二章市集入口（第 65 欄） |
| `‼` | `data/props/suspended_crate_quiet.tres` | 不掛提示的吊掛貨箱：同一區已經有一個貨箱教過「射斷吊鏈」時用（NE-462） | 第一章倉庫深處（儲物間） |
| `⁇` | `data/props/suspended_crate_brittle.tres` | 砸到地上就散掉的吊掛貨箱：吊得比較高，不會被平射的子彈誤打；底下要一直有人走過時用（NE-606） | 第一章倉庫（開關守衛頭上、看門狗的橫梁左邊） |
| `σ` | `data/props/steam_valve.tres` | 蒸汽閥（NE-398） | 第一章街道、倉庫深處 |
| `φ` | `data/props/live_cable.tres` | 斷電纜與積水（NE-400） | 第二章市集入口、第三章夾層、第四章接線廊 |
| `Ω` | `data/props/conveyor.tres` | 可反轉的輸送帶（NE-401） | 第四章接線廊 |
| `ψ` | `data/props/decoy_radio.tres` | 誘餌收音機（NE-404） | 第三章泵室、夾層 |
| `┅` | `data/props/crumbling_walkway.tres` | 會塌的走道（NE-420） | 第一章屋頂 |
| `⦀` | `data/props/hiding_spot.tres` | 門簾凹室（NE-426） | 第二章裝卸間 |
| `⊓` | `data/props/latch_door.tres` | 門閂門：一側拉開門閂後一直開著，另一側打不開（NE-430） | 第三章天穹辦公接待廊、夾層診所的內側回門、樣品房的靜窗與晚窗之間（NE-456） |
| `X` | `data/props/ch1_secret_wall.tres` | 裂縫牆（打破露出秘密房間），1 格寬 3 格高；要嵌在牆面或天花板下的開口裡，不要單獨站在走道中間 | 第一章街道（路障高台東側牆面）、倉庫深處；第二章北棟前室 |
| `⊶` | `data/props/puzzle_vault_lever.tres` | 謎題房「儲物間」的開關（頻道 `vault_cache_lever`；房間資料 `data/puzzles/ch1_vault_cache.tres`，NE-473） | 第一章倉庫深處（第 116 欄、第 41 列的平台上） |
| `⊷` | `data/props/puzzle_vault_gate.tres` | 謎題房「儲物間」的閘門（6 格高，頻道 `vault_cache`，房間解開時打開，NE-473） | 第一章倉庫深處（第 113 欄、第 48 列） |
| `▦` | `data/props/ch3_clinic_cracked_partition.tres` | 從地板接到天花板的裂縫隔牆（3 格寬 10 格高，放在中間那一格，NE-458） | 第三章診所的備品間 |
| `x` | `data/props/ch1_crate.tres` | 可打破的貨箱（掩護，掉零錢） | 第一章當舖；第二章市集入口 |
| `▧` | `data/props/ch4_arena_cover.tres` | 廠房掩護箱 | 第四章舊廠外廊、裝卸帶 |
| `c`／`q` | `data/props/credits_small.tres`／`credits_large.tres` | 信用點 | 各章 |
| `⇶` | `data/weapon_grants/ch1_rifle.tres` | 章節武器取得：守衛槍架（畫面線 BG-88）上放著第一章的步槍，看門狗倒下（`watchdog_defeated`）後才出現，走近按互動鍵拿起（NE-433）；每章一把各用自己的字元 | 第一章倉庫深處的入口（第 10 欄、第 48 列） |
| `⇉` | `data/weapon_grants/ch2_shotgun.tres` | 章節武器取得：第二章的霰彈槍，收帳人的槍櫃（畫面線 BG-88），一開始就在；放在裝卸區入口，前段的押運手是它第一個用武之地（NE-433） | 第二章雨棚背面的入口（第 12 欄、第 35 列，門簾凹室右邊） |
| `⥤` | `data/weapon_grants/ch3_laser.tres` | 章節武器取得：第三章的維修切割光束，放在泵室上橋的維修推車（暫用推車平台），乾的那一層、排水前就拿得到（NE-433） | 第三章集水槽與泵室的上橋（第 40 欄、第 28 列） |
| `⟿` | `data/weapon_grants/ch4_railgun.tres` | 章節武器取得：第四章的清理隊磁軌槍（暫用推車平台），唯一打得穿盾的槍，放在第一次遇到鎮暴員之前（NE-433） | 第四章舊廠外廊的入口（第 12 欄、第 19 列，外廊巡守左邊） |
| `♨` | `data/props/steam_leak.tres` | 一直在噴的破管子：走過去會被推開、扣一點血，滑步穿得過（NE-637） | 第一章街道（第 44 欄、第 51 列），剛拿到滑步的地方 |
| `♬` | `data/story_items/ch1_soup_ticket.tres` | 湯票，箱子裡唯一沒濕的東西（NE-637） | 第一章開場屋頂的巷底 |
| `⛒` | `data/props/ch1_market_roadblock.tres` | 收帳人拉下來的路口捲門：聽完鷺的工作（`ch1_heard_brief`）以後就是開的；關卡機關寫 `open_flag` 就會照旗標開關，不另外存檔（NE-637） | 第一章街道（第 81 欄、第 31 列） |
| `⛉` | `data/npcs/ch1_guard_cabinet.tres` | 收帳人的櫃子：拿護板，拿到格擋（NE-637） | 第一章倉庫入口（第 8 欄、第 48 列） |

## 地圖線開的敵人字元

| 字元 | 敵人 | 開的票 | 說明 |
|---|---|---|---|
| `Щ` | 重裝機槍手（`heavy_gunner`） | NE-451 | 舊示範關卡用 `v`，但 `v` 在第一章是看門狗的閘門 |
| `Ф` | 狙擊手（`sniper`） | NE-451 | 舊示範關卡用 `Z`，但 `Z` 在第一章是麵攤的出口 |
| `☏` | 收帳人·聯絡員（`collector_caller`） | NE-452 | `☎` 在第五章是電話亭 |
| `Ѫ` | 天穹鎮暴員（`shield_rusher`） | NE-457 | 第四章舊廠外廊；第三章劇本限定機房裝置，人形部隊不進第三章 |
| `Ѧ` | 天穹擲彈兵（`mortar`） | NE-457 | 第四章裝卸帶的高架走道 |

第三章的巡檢器與守門人用 `Ж`、`Ш`、`Ю`（`build_ch3.py`），第四章的切割者、探照無人機用 `b`、`d`（`build_ch4.py`；`g` 是第一章的清掃兵，第四章不用）。

## 擺放時要保留的地方

- 第一章倉庫深處第 100～122 欄的地面大廳（第 36～48 列）：謎題房「儲物間」（NE-473）。第 36 列的樓板擋住從上面跳下來的路、第 42 列的平台離地 7 格（徒手跳不上、踩貨箱才上得去），第 110 欄的貨箱要落在平台左邊兩格內；這一段不要加平台、箱子或可以墊腳的擺設。
- 第一章碼頭倉庫第 52～56 欄的地面：看門狗要從這裡繞橫梁（NE-606），平台、擺設、掩護箱都不要放進這五欄；第 52 欄上方的吊掛貨箱落地會散掉，所以可以留著。

## 劇情之後才登場的敵人（`staged_enemies`，NE-457）

地圖 JSON 的 `staged_enemies: [{"cell": [欄, 列], "flag": "<旗標>", "door": [欄, 列]}]`：進關卡時旗標已成立就照常站在 `cell`；還沒成立就先不生成，旗標在這一趟成立、主角走到約半個畫面內，才從 `door` 淡入走到 `cell`。資料寫壞時記錄是哪一筆並照常生成。

踩過的坑：敵人在畫面外會自己停用（`VisibleOnScreenEnabler2D`），而完全透明的東西渲染時會被略過、永遠算「在畫面外」——淡入的補間如果掛在敵人身上就永遠不會開始。補間要掛在關卡上；headless 測試看不出來，要用原生截圖確認。

## 地圖 JSON 的頂層鍵（地圖線寫進產生器的）

- `interior_backs: [[x0, x1, y0, y1], ...]`（格座標、含兩端）：挖進實心地形的小房間背景畫成室內牆，不透出街景（畫面線 BG-85）。第一章港區街道路障高台裡的秘密房 `[176, 181, 49, 51]`（NE-458）。
- `staged_enemies`：見上一節。
- `locked_checkpoints: [{"cell": [欄, 列], "flag": "<旗標>"}]`：那一格的電話亭要等旗標成立才通電、可以撥號，沒成立前暗著、沒有提示，死亡登記「最近的電話亭」也不會挑它（NE-461）。用在頭目後面的亭子，旗標用頭目倒下的旗標；第一章碼頭倉庫隔牆後的亭子 `[77, 48]` 等 `watchdog_defeated`。規則與自動檢查見 `design/15-combat-feel/BOSS_FIGHTS.md`「頭目戰前的存檔點」。
- `water_zones`：可升降的區域水位，欄位見 `LEVEL_VARIETY.md`「water_zones 欄位」。
