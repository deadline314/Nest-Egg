# 上線前要屏蔽的開發功能

開發時可以多做方便測試的快捷功能，但給玩家的版本裡一個都不能出現。每加一個就登記在這裡；上線前照這份清單逐項確認已屏蔽。

屏蔽的方式只有兩種：
1. 放在 `tools/`：匯出版不包含 `tools/`（匯出設定排除），遊戲裡的入口要用 `ResourceLoader.exists()` 判斷，找不到就什麼都不做。
2. 遊戲內的開關用 `OS.is_debug_build()` 包起來（匯出的正式版是 release，判斷為假）。

## 清單

| 功能 | 入口 | 怎麼屏蔽 | 登記 |
|---|---|---|---|
| 開發工具選單（音效實驗室、打擊感實驗室） | 除錯版按 F5（`autoload/dev_menu.gd`，清單 `tools/dev_tools.json`） | 只在 `OS.is_debug_build()` 而且讀得到 `tools/dev_tools.json` 時啟用；匯出版沒有 `tools/` | NE-168 |
| 直接播過場 | `godot --path . res://tools/cutscene_watch.tscn -- --scene=<id>[,<id>]` | 在 `tools/`，匯出版沒有 | d1ceb2349 |
| 深度疊圖（每個東西在角色的哪一側、不能停留的區間） | 除錯版按 F7（`autoload/dev_menu.gd` 依 `tools/dev_tools.json` 的 overlays 載入 `tools/occlusion/depth_overlay.gd`） | 按鍵只在除錯版處理；疊圖登記與腳本都在 `tools/`，匯出版讀不到就什麼都不做 | NE-553 |
| 遮擋檢查工具 | `godot --path . res://tools/occlusion_probe.tscn -- …`、`tools/run_occlusion.py` | 在 `tools/`，匯出版沒有 | NE-550～552 |
| 頭目戰直達（選頭目與難度直接開打，不寫存檔） | 除錯版 F5 →「頭目戰直達」；`godot --path . res://tools/dev_jump/boss_jump.tscn -- --jump=<id>`（清單 `tools/dev_jump/boss_fights.json`） | 在 `tools/`，匯出版沒有；F5 選單只在除錯版 | NE-253 |
| 小遊戲直達（選小遊戲直接打開，不寫存檔） | 除錯版 F5 →「小遊戲直達」；`godot --path . res://tools/dev_jump/minigame_jump.tscn -- --jump=<id>`（清單 `tools/dev_jump/minigames.json`） | 在 `tools/`，匯出版沒有；F5 選單只在除錯版 | NE-562 |
| 重招與霰彈槍零件試玩（直接拿著槍站到試玩場地；換零件那一項會給好錢、材料和撿得到的零件，不寫存檔） | 除錯版 F5 →「重招試玩」；`godot --path . res://tools/dev_jump/heavy_shot_trial.tscn`（場地 `tools/dev_jump/heavy_shot_level.tres`） | 在 `tools/`，匯出版沒有；F5 選單只在除錯版 | NE-593 |
| 打得壞的部位試玩（對上一隻身上有東西打得壞的敵人，不寫存檔） | 除錯版 F5 →「打得壞的部位試玩」；`godot --path . res://tools/dev_jump/broken_legs_trial.tscn`（清單 `tools/dev_jump/broken_legs.json`） | 在 `tools/`，匯出版沒有；F5 選單只在除錯版 | NE-604 |
| 能力全部都有／照進度（切換這一輪的能力和武器） | 除錯版 F5 →「能力全部都有／照進度」（`autoload/dev_menu.gd`） | F5 選單只在除錯版而且讀得到 `tools/dev_tools.json` 時啟用。玩完一次後新遊戲頁出現的「一開始就全部都有」是正式功能，不用屏蔽 | NE-636 |
| 舊示範關卡 | `data/levels/level_01.tres`、`level_02.tres`（開發用的關卡入口） | **上線前要確認**：正式選單與章節流程進不去，或從匯出排除 | 舊資料 |

## 上線前逐項確認

- [ ] 匯出設定排除 `tools/`，匯出版裡找不到 `res://tools/` 底下任何檔案
- [ ] 正式版按 F5、F7 沒有任何反應
- [ ] 舊示範關卡 level_01／level_02 從正式流程進不去（或已從匯出排除）
- [ ] 這份清單沒有漏登記的快捷功能（搜尋 `OS.is_debug_build()` 與 `res://tools/` 的引用，逐一對照）
