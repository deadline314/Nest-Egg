# Nest Egg — 開發守則

## 1. 品質要求（每張票的前提，不另外寫進票）

- 程式碼與架構好維護：命名清楚、職責單一、做好抽象化，可重用的部分抽成框架或共用類別
- 高擴充性：新增內容（武器、敵人、關卡、角色外觀）以資料為主，盡量不改程式
- 高穩定性與高容錯：資源遺失或資料損毀時記錄錯誤並退回安全預設值，不讓遊戲崩潰；錯誤訊息要指出具體位置
- 高效能、低記憶體：避免每影格配置、可重用的物件走物件池，大量繪製分塊或合併
- 合適的功能引導與說明：選單與 HUD 的 tooltip、遊戲內提示一句講重點，不寫廢話
- 不破壞任何原有功能：交付前「有更動到的範圍」的測試必須全過（`tools/run_tests_changed.sh`）；完整測試由 CI 負責（每次推送、每個 PR、每小時一次且程式有更動才跑），CI 紅了優先處理

## 2. 環境

- 引擎：Godot 4.7（Forward+、HDR 2D）
- 測試（無頭冒煙測試，輸出有腳本錯誤也算失敗）：
  - 平常用：`GODOT=/path/to/godot tools/run_tests_changed.sh`——依 git 更動挑出受影響的測試套件（`tools/select_tests.py`）再平行跑；只改文件或票就不跑
  - 完整平行：`GODOT=/path/to/godot tools/run_tests_parallel.sh`（CI 用核心數 + 2 個程序，自己的電腦預設 3 個）；`--only=套件1,套件2` 指定套件
  - 循序跑全部：`GODOT=/path/to/godot tools/run_tests.sh`
  - 已知失敗清單在 `tests/known_failures.txt`：只有「新的失敗」讓平行測試與 CI 不通過；修好一項就從清單刪掉
- 使用者會同時用這台電腦：測試與截圖都在背景跑。會開視窗的 Godot 一律經過 `python tools/comfyui/gpu_lock.py -- <命令>`（看不見的桌面、低優先權、不出聲），不直接開；要給人看或玩才設 `NEST_EGG_FOREGROUND=1`
- 截圖：`godot --path . res://tools/screenshot.tscn -- --out=<絕對路徑> [--scenario=<名稱>]`
- 不想在自己的電腦排隊就丟到 GitHub 的機器跑（先提交改動）：`python tools/remote_run.py tests 套件1,套件2`、`python tools/remote_run.py shot --scenario=<名稱>`、`python tools/remote_run.py movie --scenario=<名稱> --seconds=5`；結果下載到 `D:/NestEggScratch/remote/<run id>/`
  - 那邊沒有顯示卡，用軟體跑 Forward+：看得到光影與泛光，不能量效能；多組截圖用 ` -- ` 隔開會同時拍，用法細節在 `tools/remote_run.py` 開頭

## 3. 工作流程

- 需求先整理進 `design/`，再依 `pm-ticket` skill 在 `pm/Nest-Egg/` 開票
- 一張票完成：受影響範圍的測試全過 → 截圖存到 `pm/Nest-Egg/images/` → 在票上加 Commit 段落、狀態改「完成」、驗收條件打勾 → commit 一次
- 本機驗收證據依 [保留規則](design/06-roadmap/EVIDENCE_RETENTION.md) 處理。受影響測試會自動清理到期且已有相同正式封存副本的檔案；票只提交 2～4 張 JPG（每張 300 KB 以內）與文字；壓縮包、紀錄檔、影片留在本機，不提交。

## 4. Git 流程

- 每做完一張票，**各自 commit 並立刻 push 到 remote 的 main**；不把多張已完成的票累積成一次提交或推送
- push 之前先 `git fetch origin main`，確認 main 是最新；main 有新的 commit 就 rebase 到最新 main 上，解完衝突再 push（只能快轉，不用 force 推 main）
- 在本機分支上做，push 用 `git push origin HEAD:main`。推完確認本機 `main` 與 `origin/main` 指向同一個 commit，再移除已合併的本機工作分支與遠端舊功能分支；未合併的分支先保留並回報，不直接刪除
- commit 作者用 `Stanley Li <stanley890314@gmail.com>`
- commit 的作者與提交者都使用 `Stanley Li <stanley890314@gmail.com>`。commit 訊息不得出現 Claude、GPT、GPT-6、Codex 等 AI 名稱或模型署名，也不得加入任何 `Co-Authored-By`、`Claude-Session` 或類似的署名行
- 遠端拒絕操作（例如刪分支回 403）時，不重試、不繞過，回報使用者

## 5. 專案技能

開始角色美術或動畫工作前，完整讀取適用的 Skill，再依規範執行。


| 技能 | 何時使用 | 規範 |
|---|---|---|
| `portrait-to-godot` | 從零做一個新角色、敵人或生物的外觀並放進遊戲的完整流程；遇到破圖、關節稜角、多一隻手、挺胸、畫風不一致時先讀 | [.agents/skills/portrait-to-godot/SKILL.md](.agents/skills/portrait-to-godot/SKILL.md) |
| `pm-ticket` | 開票、改票、補票、交付紀錄；修改 `pm/` 下的 Markdown 前必讀 | [.agents/skills/pm-ticket/SKILL.md](.agents/skills/pm-ticket/SKILL.md) |
| `audio-pipeline` | 新增、替換或尋找音效、環境音與配樂素材 | [.agents/skills/audio-pipeline/SKILL.md](.agents/skills/audio-pipeline/SKILL.md) |
| `free-asset-pipeline` | 新增、替換或尋找場景、背景、道具、天空與光影素材 | [.agents/skills/free-asset-pipeline/SKILL.md](.agents/skills/free-asset-pipeline/SKILL.md) |
| `character-art-pipeline` | 生成或替換角色立繪、透明背景、分件、補全與遊戲貼圖；依固定 SOP 交付 | [.agents/skills/character-art-pipeline/SKILL.md](.agents/skills/character-art-pipeline/SKILL.md) |
| `rig-animation` | 角色部件接合、骨架綁定、全動作、操作手感、Forward+ 與效能驗證 | [.agents/skills/rig-animation/SKILL.md](.agents/skills/rig-animation/SKILL.md) |


修改共用角色 Skill 時同步 `.agents/skills/`、`.claude/skills/` 與 `.agent/skills/` 的相同副本，避免規則分歧。
