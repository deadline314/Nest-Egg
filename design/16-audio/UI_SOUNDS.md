# 介面音效（BG-110，2026-12-01）

使用者：「反正我希望整個遊戲的 UI 都要有更多合適動態效果，然後需要的時候都要有合適的音效。」UI 線把介面朝 Cyberpunk 2077 的水準重做並加上動態，這份是同一套介面的聲音。

## 1. 換之前（盤點）

- 只有四個介面聲：`ui_move`（Kenney UI Audio）、`ui_confirm`、`ui_cancel`（Kenney Interface Sounds）、`ui_error`（OpenGameArt 按鈕音），三個不同素材包，音色不是同一家族；另外借用遊戲的 `pickup`（拾取金幣）與 `overclock`。
- 14 個介面檔各自 `Sfx.play(&"ui_…", 音量)`，音量寫死在程式（-6～-18 dB）；共用元件只有按鈕與卡片（滑過 -14、按下 -6）。
- 完全沒有聲音的：開關面板、切換分頁、開關、滑桿、數值跳動、通知、任務更新、存檔、系統文字逐字。
- 介面聲和戰鬥聲共用同一個匯流排與 32 個發聲位：戰鬥滿載時介面聲可能被丟掉，也不能單獨調音量。
- 舊的確認聲 0.29 秒、拾取聲 0.73 秒（重心 7.9 kHz），在介面上太長太亮。

## 2. 參考的做法

- 整套是同一個家族、混得比想像中小（介面聲會重複幾百次）：[SFX Engine：Best Practices for Game UI Sounds](https://sfxengine.com/blog/best-practices-for-game-ui-sounds)。
- 聲音跟著介面的結構分組、重用同一層讓意義清楚：[Audiokinetic：Approaching UI Audio from a UI Design Perspective（一）](https://www.audiokinetic.com/en/blog/approaching-ui-audio-ui-design-perspective-1)、[（二）](https://www.audiokinetic.com/en/approaching-ui-audio-ui-design-perspective-2)。
- 不需要的地方保持安靜也是設計；重要回饋要穿透、裝飾性的要輕：[Material Design：Applying sound to UI](https://m2.material.io/design/sound/applying-sound-to-ui.html)、[Toptal：UX sounds guide](https://www.toptal.com/designers/ux/ux-sounds-guide)。
- Cyberpunk 2077 的聲音是錄音與合成混用，警示類的介面聲要一聽就清楚（[Fandom：The Essential Element of Cyberpunk 2077](https://www.fandom.com/articles/cyberpunk-2077-audio)）；Persona 5 的選單連靜態畫面都有「在動」的感覺，游標換位置有短促的掃頻（[The Sound Architect：Persona 5 audio review](https://www.thesoundarchitect.co.uk/persona-5-audio-review/)）。查不到 Dead Cells、Hades 介面聲的公開設計分享，不引用。
- 連續觸發不疊成噪音：同一組的發聲上限（[Audiokinetic：playback limit](https://www.audiokinetic.com/en/how-to-get-a-hold-on-your-voices-optimizing-for-cpu-part-1)）。

## 3. 設計

- **同一個家族**：全部由 `tools/audio/synth_ui.py` 合成，同一個主音（A5 = 880 Hz）、純律音程（1、9/8、5/4、3/2、2），同一種音色（正弦本體＋一點二次泛音＋1 毫秒的數位點擊＋很輕的降取樣顆粒），起音都在 3 毫秒內。
- **頻率越高越短越輕**：游標、滑桿、數值、逐字 10～30 毫秒、約 -45 LUFS-M；確認、返回 0.1 秒；通知、任務更新、存檔 0.3 秒。
- **不比動態長**：介面規範的動態長度是 0.08、0.12、0.18、0.30 秒；進場類的聲音不超過對應的動態（開面板 0.18 秒、通知類 0.30 秒），聲音不會拖在畫面後面。
- **確認往上、返回往下**：同音色、方向相反，返回比確認小、暗一點。
- **不能用不刺耳**：低八度的兩下悶響，重心 0.6 kHz，沒有高頻。
- **通知分三級**：一般提示一聲、通知兩聲、重要通知三聲上行加數位閃爍；任務更新是資料串流的琶音。最響的（重要通知、開面板、確認，約 -30～-33 LUFS-M）比戰鬥命中（約 -23）小一階以上。
- **連續觸發**：每個事件有發聲上限（游標 0.06 秒內 2 下、滑桿 0.04 秒 1 下、數值 0.05 秒 1 下、逐字 0.03 秒 1 下、通知 0.5～1 秒 1 下）。
- **獨立匯流排與發聲位**：介面聲走「介面」匯流排（設定裡多一條「介面」音量），8 個自己的發聲位，不和戰鬥聲搶。

## 4. 資料與程式

- `data/audio/ui_sounds.json`：介面事件 → 音效庫 id、音量、音高範圍、發聲上限；新增事件只改資料。
- 介面元件呼叫 UI 線的 `UiCue.fire(&"事件")`（事件表 `data/ui/ui_cues.json`、`design/22-living-scenes/UI_SYSTEM.md`）；`ui_sounds.json` 有同名事件就由 `UiSound` 播（介面匯流排、自己的發聲位，音量與上限以這份資料為準）。這張票在事件表多加了六個事件（一般提示、重要通知、開關開／關、滑桿、逐字）。事件或音效缺了只記錄一次警告（指出檔案與事件）並安靜略過，介面不會因為少一個聲音出錯。
- 舊的 `Sfx.play(&"ui_…")` 也自動走介面匯流排與發聲位，UI 線改完元件前，現有的按鈕、卡片、背包、設定就已經是新聲音。

| 事件 | 聲音 | 長度 | 最大瞬時響度 |
|---|---|---|---|
| ui_cursor 游標移動 | 高音短點，三個變體只差一點音高 | 0.03 秒 | -44.9 |
| ui_confirm 確認 | 主音 → 五度 | 0.10 | -32.9 |
| ui_back 返回 | 五度 → 主音（低八度） | 0.08 | -36.5 |
| ui_denied 不能用 | 低沉兩下 | 0.16 | -36.1 |
| ui_panel_open／ui_panel_close | 上行／下行的濾波掃頻加一聲 | 0.18／0.15 | -32.7／-34.9 |
| ui_tab 分頁 | 雙點擊加三度短音 | 0.07 | -36.6 |
| ui_toggle_on／ui_toggle_off | 上行／下行兩點 | 0.06 | -36.9 |
| ui_slider 滑桿一格 | 細點，四個變體依序略高 | 0.03 | -44.3 |
| ui_value_tick 數值跳動 | 極短點 | 0.03 | -45.5 |
| ui_notify_low／ui_notify／ui_notify_high | 一聲／兩聲／三聲加閃爍 | 0.30／0.30／0.30 | -34.0／-32.3／-30.1 |
| ui_quest_update 任務更新 | 琶音加短長音 | 0.30 | -31.1 |
| ui_pickup 拾取提示 | 三度 → 高八度二度 | 0.14 | -34.3 |
| ui_weapon_switch 武器欄切換 | 數位喀加伺服短滑音 | 0.12 | -37.3 |
| ui_save 存檔 | 八下資料寫入點加確認音 | 0.30 | -33.9 |
| ui_type_char 系統文字逐字 | 細點，四個變體 | 0.03 | -47.8 |

事件名稱和 UI 線的事件表一致；角色說話的電子音是對話演出線的範圍，不在這裡。

## 5. 試聽

聲音實驗室 →「情境清單」→「介面音效」（整套依序播，最後游標、滑桿、數值、逐字各連按一串）或「介面音效新舊對照」（原本就有的五個聲音先舊後新）→「在畫面執行」。對照圖：`python tools/audio/ab_report.py tools/sound_lab/compare/report_ui.json --out <圖>`。
