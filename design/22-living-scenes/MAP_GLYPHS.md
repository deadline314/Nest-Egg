# 地圖字元：跨章同義的機關與新敵人

同一個字元在每一個關卡意思都要一樣。這份只列各章共用、或地圖線開的字元；各章自己的人物與出入口字元在各章產生器（`tools/level/build_ch*.py`）裡，開新字元前先用 `git grep -n "<字元>" -- data/levels tools/level` 確認沒人用過，再寫進這張表。

引擎保留：`# = ^ | ~ P C H B * & .` 與數字（見 skill `chapter-design`）。

## 機關與拾取（玩法線做的元件，地圖線擺）

| 字元 | 資料 | 是什麼 | 出現在 |
|---|---|---|---|
| `!` | `data/props/suspended_crate.tres` | 吊掛貨箱（NE-397） | 第一章倉庫、第二章裝卸間 |
| `¡` | `data/props/suspended_crate_low.tres` | 短鏈的吊掛貨箱：吊在只有 5 格高的走道底下（NE-456） | 第四章接線廊 |
| `σ` | `data/props/steam_valve.tres` | 蒸汽閥（NE-398） | 第一章街道、倉庫深處 |
| `φ` | `data/props/live_cable.tres` | 斷電纜與積水（NE-400） | 第二章市集入口、第三章夾層、第四章接線廊 |
| `Ω` | `data/props/conveyor.tres` | 可反轉的輸送帶（NE-401） | 第四章接線廊 |
| `ψ` | `data/props/decoy_radio.tres` | 誘餌收音機（NE-404） | 第三章泵室、夾層 |
| `┅` | `data/props/crumbling_walkway.tres` | 會塌的走道（NE-420） | 第一章屋頂 |
| `⦀` | `data/props/hiding_spot.tres` | 門簾凹室（NE-426） | 第二章裝卸間 |
| `⊓` | `data/props/latch_door.tres` | 門閂門：一側拉開門閂後一直開著，另一側打不開（NE-430） | 第三章天穹辦公接待廊、夾層診所的內側回門、樣品房的靜窗與晚窗之間（NE-456） |
| `X` | `data/props/ch1_secret_wall.tres` | 裂縫牆（打破露出秘密房間），1 格寬 3 格高；要嵌在牆面或天花板下的開口裡，不要單獨站在走道中間 | 第一章街道（路障高台東側牆面）、倉庫深處；第二章北棟前室 |
| `▦` | `data/props/ch3_clinic_cracked_partition.tres` | 從地板接到天花板的裂縫隔牆（3 格寬 10 格高，放在中間那一格，NE-458） | 第三章診所的備品間 |
| `x` | `data/props/ch1_crate.tres` | 可打破的貨箱（掩護，掉零錢） | 第一章當舖；第二章市集入口 |
| `▧` | `data/props/ch4_arena_cover.tres` | 廠房掩護箱 | 第四章清掃工作廊、舊廠外廊、裝卸帶 |
| `c`／`q` | `data/props/credits_small.tres`／`credits_large.tres` | 信用點 | 各章 |
| `⇶` | `data/weapon_grants/ch1_rifle.tres` | 章節武器取得：架子上放著第一章的步槍，看門狗倒下（`watchdog_defeated`）後才出現，走近按互動鍵拿起（NE-433）；每章一把各用自己的字元 | 第一章倉庫深處的入口（第 10 欄、第 48 列） |
| `⇉` | `data/weapon_grants/ch2_shotgun.tres` | 章節武器取得：第二章的霰彈槍，放在收帳人的槍櫃（暫用置物架），一開始就在（NE-433） | 第二章裝卸間（第 108 欄、第 35 列，代收簿左邊） |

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

- 第一章碼頭倉庫第 52～56 欄的上方與地面：看門狗地盤裡的吊掛貨箱（NE-483）照鍊長與「砸中後把牠往狗屋那側推」算位置，平台、擺設、掩護箱都不要放進這五欄。

## 劇情之後才登場的敵人（`staged_enemies`，NE-457）

地圖 JSON 的 `staged_enemies: [{"cell": [欄, 列], "flag": "<旗標>", "door": [欄, 列]}]`：進關卡時旗標已成立就照常站在 `cell`；還沒成立就先不生成，旗標在這一趟成立、主角走到約半個畫面內，才從 `door` 淡入走到 `cell`。資料寫壞時記錄是哪一筆並照常生成。

踩過的坑：敵人在畫面外會自己停用（`VisibleOnScreenEnabler2D`），而完全透明的東西渲染時會被略過、永遠算「在畫面外」——淡入的補間如果掛在敵人身上就永遠不會開始。補間要掛在關卡上；headless 測試看不出來，要用原生截圖確認。

## 地圖 JSON 的頂層鍵（地圖線寫進產生器的）

- `interior_backs: [[x0, x1, y0, y1], ...]`（格座標、含兩端）：挖進實心地形的小房間背景畫成室內牆，不透出街景（畫面線 BG-85）。第一章港區街道路障高台裡的秘密房 `[176, 181, 49, 51]`（NE-458）。
- `staged_enemies`：見上一節。
- `water_zones`：可升降的區域水位，欄位見 `LEVEL_VARIETY.md`「water_zones 欄位」。
