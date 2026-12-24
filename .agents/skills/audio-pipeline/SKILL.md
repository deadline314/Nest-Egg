---
name: audio-pipeline
description: 把 CC0 音效與音樂換進 Nest Egg 的完整流程：找來源、下載並登記授權、挑檔案、加工成遊戲規格（響度、修剪、迴圈）、寫進音效庫與音樂清單、驗收。要新增或替換音效、槍聲、命中聲、腳步、環境音、背景音樂，或要找免費音訊素材時使用。
---

# 音訊素材流程

背景與資料格式見 `design/16-audio/DESIGN.md`，素材來源目錄與缺口見 `design/16-audio/SOURCES.md`；票是 `pm/Nest-Egg/` 的 NE-154～NE-162。這份是照著做就能動的操作手冊。

## 原則

- **只收 CC0**。授權不明、CC-BY、CC-NC 一律不放進專案。新增來源時先在頁面確認寫著 CC0（OpenGameArt 顯示 `License(s): CC0`、Kenney 全部 CC0）。
- 原始下載檔在 `assets_src/raw/audio/`（git-ignored，可重抓）；進版控的是加工後的 `audio/**`、`assets_src/audio/{manifest,pipeline,LICENSES}.json`、`data/audio/*.json`。
- **所有加工由清單驅動、可重跑**。不要手改 `audio/**` 裡的成品；改 `pipeline.json` 再重跑。音量微調（`volume_db`、`pitch`）寫在 `data/audio/sound_bank.json`，加工工具重跑時會保留。
- 角色不做台詞配音；人聲只收非語言的呼吸、痛呼，並先確認沒有詞。

## 流程

1. **找來源**：把素材包加進 `assets_src/audio/manifest.json`（`id`、`kind: sfx|music`、`author`、`license: CC0-1.0`、`page`、`download`、`dir`）。先看 `design/16-audio/SOURCES.md` 有沒有現成的。不要手寫，用工具加（會驗證授權）：
   - OpenGameArt：`python tools/audio/add_oga.py --kind music|sfx [--use calm,tense] 頁面代稱…`（授權欄沒有 CC0 就略過）。找候選時用 OGA 的進階搜尋加授權篩選（`art-search-advanced?keys=…&field_art_licenses_tid[]=4`，音樂 `field_art_type_tid[]=12`、音效 13）。
   - Freesound：寫 `assets_src/audio/freesound_recipes.json` 的配方，跑 `python tools/audio/add_freesound.py [--only ID] [--dry-run]`；用 CC0 篩選的搜尋頁、不需要帳號，素材是 128 kbps 預聽 mp3。
   - archive.org 的素材會下架（曾有一批 SSE／Red Library 變 404）；新增前先確認連結打得開。來源失效就從 manifest 刪掉，`build_catalog.py` 會連同它的素材編號一起剔除。
2. **下載**：`python tools/audio/fetch_audio.py [--only ID ...] [--kind sfx|music]`。已下載的會略過，單項失敗只記錄。`.7z` 需要 `pip install py7zr`；需要 ffmpeg／ffprobe 在 PATH（編號與預聽檔都靠它）。
3. **看特徵再挑**：`python tools/audio/inspect_audio.py <素材包 id> "<路徑或萬用字元>"`，看時長、第一聲的範圍、衰減時間、頻譜重心、起音數。槍聲素材常有長尾與連發，要指定 `start`／`end` 取第一發。
   - 一個檔案裡有多段聲音時，用 `python tools/audio/clip_tool.py prepare <素材編號>`（波形與自動分段）與 `export <素材編號> --start 秒 --end 秒`，把某一段輸出成獨立的新素材（無損、新編號、記在 `assets_src/audio/clips.json`）；原始檔重抓後 `clip_tool.py rebuild` 重做。不想打指令時，在實驗室選素材按「✂ 擷取片段…」有波形、自動分段與試聽，確認後才輸出。測試：`python tools/audio/test_clip_tool.py`。
4. **寫加工清單** `assets_src/audio/pipeline.json`：
   - `sfx.<音效 id>`：`category`（gun、impact、explosion、foley、ui、voice、ambience，對應 `defaults`）、`variants`（每項 `pack`、`file`，可覆寫 `mode: shot|whole|loop`、`start`、`end`、`max_len`、`target_db`、`gain_db`、`rate`、`lowpass`、`highpass`、`fade_out_ms`）。多個變體會輪播。
   - 環境音迴圈（雨、風、機械聲這類像雜訊的錄音）加 `loop_curve: "power"`：接縫用等功率淡化，不會每圈在接縫中段掉 3 分貝（BG-127）；音調很明確的短迴圈（能量刃、馬達）維持預設的直線淡化。測試：`python tools/audio/test_loop_blend.py`。
   - 射擊音效可加 `speeds: [1.25, 1.5, 2.0]`：額外輸出各級加速變體（時間伸縮、音高不變，用 ffmpeg 的 rubberband 濾鏡，響度與原速對齊），寫進音效庫的 `speed_files`，射速加快時（超頻、射速升級）依倍率選用；`choke_ms: 70` 讓同一音效的上一發尾音在下一發響起時快速淡出。測試：`python tools/audio/test_time_stretch.py`。
   - `music.<曲目 id>`：`pack`、`file`，可加 `start`、`end`、`loop_blend_ms`、`fade_in_ms`、`fade_out_ms`、`target_lufs`。
     通關／死亡短曲（`*_sting`）從位置清單套用時只取 12 秒：預計使用寫 `MUS-0123@45` 就從第 45 秒取（沒寫從開頭），實驗室「音樂與環境音」分頁選短曲位置有起點欄與試聽取用範圍（預聽檔只有原曲前 60 秒）。
   **換掉現有的音效之前**先跑 `python tools/audio/replaced_sounds.py keep <音效 id>…` 存舊音，加工後跑 `match` 對齊響度、`check` 檢查；實驗室的「聲音」分頁就能切換聽新舊（NE-576）。
5. **加工**：`python tools/audio/build_audio.py`。先用 `--check` 檢查來源檔都在、`--report` 看每個輸出的時長與響度、`--scratch <資料夾>` 試做（不動專案檔）。輸出音效單聲道 44.1 kHz、有聲部分 RMS 對齊 `target_db`、峰值不超過 -1 dBFS；音樂立體聲、整合響度對齊 -18 LUFS。同時更新 `data/audio/sound_bank.json` 的 `files`／`pack` 與 `assets_src/audio/LICENSES.json`。
   **增量建置**：`assets_src/audio/build_cache.json`（要一起 commit）記錄每個輸出的指紋（來源內容、參數、`audio_lib.py`、`ENGINE_VERSION`），沒更動的 .ogg 不重做、位元組不變，所以只動一個位置，版本控制裡就只有它的檔案有差異，不用再手動還原。`--force` 全部重做；`--adopt` 指紋對得上就直接採用現有檔（換電腦或編碼器只差雜訊時）；`--only` 後面一定要給 id。改了 `build_audio.py` 的加工邏輯要把 `ENGINE_VERSION` 加 1。測試：`python tools/audio/test_build_incremental.py`。
6. **匯入**：`godot --headless --editor --quit` 產生 `.import`（要一起 commit）。
7. **驗收**：`GODOT=... tools/run_tests.sh`（AudioSuite 會檢查授權登記、未被引用的音訊檔、缺檔）；在音效實驗室（NE-162）試聽。

## 踩過的坑

- `assets_src/` 有 `.gdignore`，Godot 不匯入也不能用 `res://assets_src/...` 走 ResourceLoader；測試要讀這裡的檔用 `FileAccess`。
- 原始檔的音量差異很大（-4 到 -43 LUFS），一律經加工標準化，不要直接複製。
- Firearm Library 是 96 kHz／24 bit 立體聲、5–30 秒；自動找第一發的結果只是參考，用 `inspect_audio.py` 確認後手動指定 `start`／`end`。
- 缺檔測試用的 id 與路徑要含 `test_audio_`，`tools/run_tests.sh` 才會忽略它們的預期錯誤。
- `build_audio.py --only <id>…` 只需要這幾個 id 的原始檔，會一起更新授權登記、快取並刪掉少掉的變體；其他素材包沒下載也能換單一聲音。

## 實驗室的畫面情境（新增聲音位置時一併處理）

- 每個聲音位置（`data/audio/slots.json`）都要在 `data/audio/stage_scenes.json` 的 `slots` 登記：對應的情境 id 陣列，或 `{"none": 原因}`。資料檢查（舞台測試套件）會抓漏。
- 情境 = 動作＋參數，動作是 `tools/sound_lab/stage_actions.gd` 的 `act_<名稱>` 函式（射擊、換彈、空槍、換槍、近戰、終結技…）。新增情境只改資料；新增動作種類才寫函式。動作用 `_wait` 等待（回傳 false 要立刻結束），不要自己 `await` 計時器。
- 舞台測試套件會逐一執行情境，驗證實際響出來的音效包含該位置的聲音；新情境沒響出對應位置的聲音就會失敗，代表情境或對應寫錯。
- 動畫相關的聲音（換彈）用時間軸資料 `reload_cues`（設計文件 5.2）；整段動畫只想用一個聲音就留一段。實驗室下方的時間軸編輯器可以拖動、試聽並寫回。

## 近戰武器的聲音（NE-261）

- 每把近戰武器六個聲音：`melee_<武器>_swing_a`、`_swing_b`（同一來源、速度快 8%）、`_swing_heavy`、`_hit`、`_hit_heavy`、`_idle`（迴圈）。接在招式組資料 `data/melee/<招式組>.json`：每一招的 `sounds: {swing, hit}`，以及最上層的 `idle_sound`（拿在手上的待機聲，由 `MeleeHum` 播放，收起武器就淡出）。新增一把武器照這個命名加聲音、填資料就好，不用改程式。
- 格擋另外兩個聲音：`melee_<武器>_block`、`melee_<武器>_parry`，填在招式組資料的 `guard_sounds`（NE-630）。完美格擋要疊跟其他武器同一層的亮音。
- 連段第一段是玩家最常重複按的：只有一、兩段的武器（戟、錘、鞭）第一段用聲音事件 `melee_<武器>_swing_first`（`data/feel/sound_events.json`，兩個聲音輪流、不連續重複）；三段的武器（刀、匕首）直接寫 a、b、heavy。
- 「重的比輕的低沉、長」用數字檢查，不要只看檔名：`ffmpeg` 解出來量時長與頻譜重心。疊了洩氣聲、嘶聲的重擊很容易比輕的還亮——同一個配方做輕與重（輕的也疊同一層），重的再降速、降低通頻率。專案的低通只有 12 dB／八度，蓋不掉寬頻的嘶聲。
- 迴圈的待機聲先看峰值：稀疏的劈啪聲（`snaploop`）RMS 對齊到 -32 dB 之後峰值會頂到 0 dBFS，拿在手上會一直爆。挑平穩的來源（峰值比 RMS 高不到 20 dB）。
- 音量平衡用錄的，不要用算的：`godot --path . res://tools/melee_sound_probe.tscn -- --out=<絕對資料夾>`（原生）錄下手槍空射、手槍打敵人、走路，以及五把武器的待機、連段揮空、連段命中、收起；再 `python tools/audio/melee_sound_report.py <資料夾> --png <圖>` 比較。規則：連段揮空不比手槍空射響、連段命中不比手槍打同一個敵人響（比響度，不比峰值——命中那一下還疊了共用的受擊聲與材質聲，峰值每次錄都差幾 dB，主匯流排有限幅器）；待機聲比腳步聲小 6 dB 以上、比環境音加配樂小 10 dB 以上；收起後要停。太大聲就調 `sound_bank.json` 與 `pipeline.json` 的 `volume_db`（兩邊一起改），不要改程式裡出招的音量。
- 舞台情境的近戰動作可以指定 `weapon`（`melee/melee_blade` 這種路徑）、`distance`（靶離幾格，鞭子有近身死角要放遠）、`gap`（每一下之間等幾秒，錘要 0.8）。延伸招要技巧升級才打得出來，舞台不處理升級：那兩個位置登記 `none` 並寫原因，由錄音探針（會暫時當作已升級、不寫存檔）驗證。
- 這台機器不能替人聽：頻譜距離只能說明五把的聲音在數字上差很多（同一把的 a／b 差 1～2 dB，不同把最接近的一對差 7 dB 以上），「閉著眼睛分得出來」要請使用者聽錄音或在聲音實驗室試聽後才能打勾。

## 音量包絡與時間倍率（NE-154，2026-10-20）

- hold用單調真實時間時，release也須用相同時鐘；不能混用受time_scale影響的delta。明確記錄實際曲線、設定的時間意義及恢復到基準的時點，不能只改成更快後宣稱保留原曲線。
- 驗真正AudioStreamPlayer的正常／慢動作／暫停狀態、恢復中途加入的新低優先聲音及不受壓低的高優先聲音。保留原斷言；新增過期時間加零delta的負控制，避免以等待更久或寬鬆門檻通過。測真實時間包絡時，以實測單調時鐘等待原先的相同期限；不能假定headless SceneTreeTimer數字就等於實際已過秒數。
- 引擎參數圖不是波形或人耳驗收；原生軟體Vulkan、Dummy音訊與實體試聽分開標明。圖軸用實際座標排版，原始時間與音量一併保存。

## 受擊音效（BG-109）

- **受擊類一律用真實錄音**（NE-600，使用者兩次退回後定的）：不疊合成音、不用卡通拳擊與打架素材包，AudioSuite 會擋；每種至少五個不同的錄音，同一次撞擊貼好幾遍的不算（用互相關檢查）。起音照原樣，不補尖銳的瞬態。
- 命中聲要待在場景裡：`core/audio/hit_space.gd` 依距離選匯流排與音量，依區段給殘響，連射變小，接在槍聲後面。新增會發出命中聲的程式時把 `HitSpace.at(位置)` 傳進 `Sfx.play_event`；新增光影區段要在 `data/audio/hit_space.json` 寫它是哪種空間。
- 分層：材質（`data/feel/materials.json` 的 `sound`）＋什麼打中（同檔 `impacts`：子彈外觀 → 聲音事件，玩家的子彈才疊）＋確認（弱點、擊殺）＋防禦（護盾、格擋）＋玩家受傷（`character_sounds.json` 的 player：`hurt`、`hurt_heavy`、`low_health`、`death`）。新增子彈外觀或材質只改資料。設計與出處見 `design/16-audio/HIT_SOUNDS.md`。
- 不是受擊的聲音（心跳、低吼）用的合成素材：`python tools/audio/synth_hits.py --register`（產生到 `assets_src/raw/audio/synth_hits/` 並登記素材目錄），配方在檔案裡的 `RECIPES`，同樣的參數位元組相同（`tools/audio/test_synth_hits.py`）。
- 連射保護：聲音事件或其中一層加 `limit: {count, window}`（window 秒內最多 count 次）；音量隨機用層的 `volume_range`。
- 響度對齊看最大瞬時響度（`tools/audio/ab_report.py` 的 LUFS-M），不要只看 RMS：低頻多的聲音 RMS 一樣時聽起來小很多。
- 拿兩個聲音比大小（「比腳步小」「比預備動作小 5 dB」）一律量遊戲裡實際播出來的音量：`python tools/audio/game_level.py 名稱@呼叫端分貝[:匯流排] ...`，它把呼叫端的音量、聲音事件與每一層的音量、音效庫音量、匯流排（環境音預設 0.8、敵人匯流排的低通）都算進去。不要拿音檔本身或只加音效庫音量去比。玩家腳步平常是 -14（只有剛起步時 -24、蹲著再 -8），持續的聲音看 M、短促的看 100 毫秒 RMS。
- 新舊對照：舊檔放 `tools/sound_lab/compare/<資料夾>/`（有 `.gdignore`，`index.json` 記檔案與當時音量），情境用 `compare` 動作（每組先舊後新、畫面標「舊／新」）；對照圖 `python tools/audio/ab_report.py <設定.json> --out <圖>`。
- 用 `clip_tool.py export` 切片段會在 `assets_src/audition/` 留預聽檔；只留幾個時 AudioSuite 的「每個素材都有預聽檔」會被啟動而失敗，交付前刪掉或用 `build_candidates.py` 補齊。

## 電子與機械聲（NE-576）

- `python tools/audio/synth_devices.py --register` 合成燈管、霓虹、旋翼、近戰武器待機、伺服、警報、電話、能量武器與換彈。這些聲音本來就是電流和馬達，照發聲原理做：市電 60 Hz、嗡聲在 120 Hz 的倍數，開關先有接點再有電流。
- 會連續重播或被打斷的聲音先查程式裡的間隔再定長度（狙擊閃爍 0.3 秒、無人機最快 0.09 秒、整通電話 1.1 秒）；上限寫在 `test_synth_hits.py` 的 `longest`。
- 合成迴圈本身頭尾就相接，加工清單用 `"mode": "raw", "fade_in_ms": 0, "fade_out_ms": 0`。用 `loop` 會修剪掉幾毫秒，接縫反而斷掉。

## 介面音效（BG-110）

- 介面元件呼叫 UI 線的 `UiCue.fire(&"ui_…")`（事件表 `data/ui/ui_cues.json`）；`data/audio/ui_sounds.json` 有同名事件就由 `UiSound` 播：走「介面」匯流排（設定裡的「介面」音量）與自己的 8 個發聲位，音量、音高範圍、發聲上限寫在這份資料。`Sfx.play(&"ui_…")` 也會轉到 `UiSound`。
- 整套由 `python tools/audio/synth_contacts.py --register` 合成：每個操作先有同一種實體觸點，確認、通知、任務才加機器的低音；改配方後重跑，素材目錄的時長與說明會跟著更新。上一版的純音在 `synth_ui.py`，留作備選。
- 進場類的聲音不比介面規範的動態長（0.08、0.12、0.18、0.30 秒）；最響的介面聲比戰鬥命中小一階（約 -30 對 -23 LUFS-M）。

## 換聲音的順序與踩過的坑（NE-576）

一個位置換聲音，照這個順序，少一步檢查就會報錯：
1. `replaced_sounds.py keep <音效>`：先把舊檔留給實驗室對照。
2. 改 `pipeline.json`，跑 `build_audio.py --only <音效>`；音量在 `pipeline.json` 與 `sound_bank.json` 一起改。
3. `build_slots.py`，再 `replaced_sounds.py match <音效>`（新舊對齊響度）。
4. 在 `assets_src/audio/replacement.json` 寫 `why` 與 `compared`（至少三個），跑 `replacement_plan.py measure <音效>`、`build`、`check`。決定保留原音就寫 `kept`，一樣要比過三個。
5. 最後 `replaced_sounds.py check`。

- 近距離錄的槍聲與撞擊只有前一兩毫秒特別高，照響度調會頂到滿刻度，小聲又刺耳。變體加 `drive_db`（槍的爆音 14、外層 5，撞擊 5～8）先壓平尖峰；寫在 `layers` 的某一層就只壓那一層，寫在外層就壓混好的結果。
- 近距離錄音在爆音之後會空一段，再冒出遠處的回音，聽起來像兩聲。取爆音 0.1～0.2 秒，後面接同類武器「中距離」錄音裡 0.1 秒之後的回音，尾巴才連續。
- 近戰的揮砍聲在出手的那一刻播，最大聲要在 40 毫秒內；檔案開頭的空白與漸強要裁掉。
- 一個聲音的幾個變體，最大瞬時響度差超過 1 分貝就聽得出忽大忽小。
- 迴圈疊兩層時，每一層淡化後要一樣長。幾段錄音要接成一圈時，第一段從中間開始，它的前半段放在最後，接縫就落在連續的錄音上。
- 迴圈裡不要放認得出來的單一聲音（船笛、鳥叫），每圈響一次會聽出重複。
- 量遊戲裡的層級用 `game_level.py`：玩家槍聲約 -24～-28、敵人槍聲約 -30、腳步約 -38～-40（LUFS-M）。
