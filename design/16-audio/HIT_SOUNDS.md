# 受擊音效（BG-109：敵人受擊與玩家受傷，2026-12-01）

使用者試玩後的要求：「敵人的受擊音效跟玩家被攻擊的音效都幫我更換一輪，換成真正合適的。」這份記錄換之前的問題、參考的做法、現在的分層與資料，以及怎麼驗收。

## 1. 換之前的問題（盤點）

量測工具：`tools/audio/ab_report.py`（長度、最大瞬時響度 LUFS-M、有聲 RMS、峰值、頻譜重心）。

| 位置 | 用在 | 問題 |
|---|---|---|
| 命中材質：肉 `mat_flesh` | 人形與生物身體 | 頻譜重心 5.6 kHz、起音晚 80 ms：一點也不像打在肉上，像紙或塑膠 |
| 命中材質：護甲、金屬 `mat_armor`／`mat_metal` | 大部分人形敵人（護甲）、無人機與砲台（金屬） | 同一個「金屬與木頭」素材包的空心敲擊，重心 3.8～4.7 kHz；護甲與金屬幾乎分不出來 |
| 命中材質：能量 `mat_energy` | 能量護盾 | 科幻按鈕音，起音晚 40～90 ms |
| 子彈命中 `hit_a`／`b`／`c` | 只有打中弱點時才響 | 有三個變體卻幾乎聽不到；一般命中沒有「子彈到了」的瞬態 |
| 打中弱點 `hit_weak` | 頭部等弱點 | 原檔太響，音效庫壓到 -21 dB，實際約 -37 LUFS：疊在命中上聽不到 |
| 擊殺 `kill` | 疊在敵人死亡聲上 | 重心 5 kHz 的爆裂，和命中同頻段，擊殺不像「結束」 |
| 機械受傷 `hurt_machine` | 無人機、砲台 | 用的是 RPG 的法術音，材質不對、0.5 秒太長 |
| 格擋 `block` | 玩家格擋、敵人能量護盾、盾兵擋子彈、頭目擋攻擊 | 四種情況共用一聲刀劍互砍（重心 8.5 kHz、刺）；敵人的護盾與玩家的格擋分不出來 |
| 破防 `guard_break` | 玩家破防、敵人護盾破裂 | 玻璃碎裂 0.8 秒，兩邊共用 |
| 玩家受傷 `hurt` | 所有讓玩家掉血的攻擊 | 只有一聲女性痛呼，開頭有 180 ms 空白；沒有撞擊層，輕傷重傷一樣；被子彈打到還會疊一聲「通用材質」的命中聲 |
| 弱點的額外聲音 | 敵人程式 | 打中弱點時另外播一次命中事件，還用計時器延後播尾音（每次命中都配置新物件） |

## 2. 參考的做法

- 分層：受擊聲拆成「瞬態（清脆、確認命中）＋本體（材質）＋尾音（只有重的）」；層太多會變成一團（"sound soup"），每層各管一個頻段。來源：[Native Instruments：video game sound design](https://www.native-instruments.com/blogs/blog/video-game-sound-design)、[Wayline：game loop sound fixes](https://www.wayline.io/blog/game-loop-not-fun-sound-fixes)、[uhiyama-lab：Game Feel Primer](https://uhiyama-lab.com/en/notes/unity/unity-game-feel-hit-feedback/)。
- 命中與擊殺分開：一般命中短而清楚，弱點有自己的聲音，擊殺是「句點」而不是更大的命中。來源：[StraySpark：FPS Game Design Fundamentals](https://www.strayspark.studio/blog/fps-game-design-fundamentals-ue5)。
- 同一個聲音備多個變體、小幅隨機音高與音量；連續命中限制同一組的發聲數（Wwise 的 playback limit 可設在整組上）。來源：[Audiokinetic：How to get a hold on your voices](https://www.audiokinetic.com/en/how-to-get-a-hold-on-your-voices-optimizing-for-cpu-part-1)。
- 玩家受傷要和「打中別人」分得開、分得出輕重：依血量分級的受傷聲（[ZDoom Player sounds](https://zdoom.org/wiki/Player_sounds)）；低血量不用一直循環的警報，用一次性的提示（[uxdesign：Disruptive Audio](https://uxdesign.cc/disruptive-audio-when-sound-works-against-the-game-design-goals-e134a9b2a117)、[TV Tropes：Critical Annoyance](https://tvtropes.org/pmwiki/pmwiki.php/Main/CriticalAnnoyance)）。
- Cyberpunk 2077、Hades、Dead Cells、Katana Zero：查不到公開談受擊音效細節的訪談或演講（搜得到的是配樂與整體音效訪談），所以不引用它們的具體做法。

## 3. 現在的分層

| 層 | 什麼時候 | 聲音 | 資料 |
|---|---|---|---|
| 材質 | 打中任何東西 | 肉：合成的低頻悶擊（150→55 Hz）＋濕毛巾打在身上的錄音（低通）；護甲：合成的板材短模態＋悶住的身體聲；金屬：合成的不和諧金屬模態＋金屬敲擊錄音；能量盾：電弧劈啪＋下滑電子音 | `data/feel/materials.json` 的 `sound` |
| 什麼打中 | 玩家的子彈打中東西 | 實彈：2.5～7 kHz 的短瞬態（60 ms）；霰彈每顆更小聲、同時命中最多響兩次；雷射：燒灼滋滋、沒有低頻；軌道砲：爆裂＋次低頻 | `materials.json` 的 `impacts`：子彈外觀 → 聲音事件 |
| 確認 | 弱點、擊殺 | 弱點：高於所有命中的不和諧泛音（140 ms）；擊殺：110→42 Hz 的下沉加中頻碎裂（「句點」） | `sound_events.json` 的 `hit_weak`、`kill_enemy`、`death_*` |
| 防禦 | 被擋下 | 敵人能量護盾：低沉的嗡；護盾破裂：上滑一閃接碎裂；盾兵擋子彈：實體盾的厚重撞擊；玩家格擋、完美格擋、破防各自一組 | 程式裡的固定名稱（`enemy_shield_*`、`enemy_guard_block`、`player_block`、`parry`、`guard_break`） |
| 玩家受傷 | 玩家掉血 | 撞擊：胸口悶擊＋義體受損的數位碎裂（只有玩家有）；痛呼另一層、0.9 秒內最多一次；一次掉兩格以上換成重的一組並壓低其他聲音；第一次掉進危險區響一次兩下心跳 | `character_sounds.json` 的 player：`hurt`、`hurt_heavy`、`low_health`、`death` |

近戰武器打中時的「什麼打中」層由各武器自己的命中聲負責（`data/melee/*.json`），材質層照樣疊上；近戰動作線改命中時機不影響這裡，聲音掛在命中事件上。爆炸、環境機關打到玩家一樣走玩家受傷聲。

### 3.1 素材來源

- 程式合成：`tools/audio/synth_hits.py`（瞬態、模態共振、低頻撞擊、電弧、數位碎裂、心跳），產生到 `assets_src/raw/audio/synth_hits/`，同樣的參數重跑位元組相同（`tools/audio/test_synth_hits.py`）。
- CC0 錄音（原始無損檔）：OpenGameArt「40 wet towel club/pound/hit/attack sounds」與「12 wet towel hitting/falling/punching floor sounds」（FLAC）、「Metal impact sounds」（WAV）；玩家痛呼從既有的「Female hurt grunts/groans」重切六段（48 kHz Ogg，是這次唯一不是無損的來源；人聲頻寬窄，聽不出壓縮）。

### 3.2 響度

新舊對齊用最大瞬時響度（EBU R128 的 M，K 加權，比 RMS 接近人耳；低頻多的聲音 RMS 一樣時聽起來比較小）。各組與舊版差在 ±1.5 LU 內；刻意不同的：軌道砲 +3.5（最重的武器）、弱點 +12（舊的實際聽不到）、擊殺 +2.5、完美格擋 +3.4（獎勵）、低血量心跳是新的（-27.6，很輕）。

觀察（沒有改）：槍聲在遊戲裡約 -29～-36 LUFS-M（步槍 -30.8、衝鋒槍 -35.8），新舊命中聲都比槍聲大（約 -22～-25）。這是既有的混音取向，若要讓槍聲蓋過命中另開票調整。

### 3.3 連射與效能

- 發聲上限（`limit`）：材質層 0.12 秒內最多 3 次、實彈瞬態 0.1 秒內 3 次、霰彈 0.08 秒內 2 次、弱點 0.1 秒內 2 次；玩家痛呼一層 0.9 秒內 1 次。寫在聲音事件上管整個事件，寫在層上只管那一層。
- 每一層的鍵在載入時算好，上限的時間環是固定長度、就地改寫；受擊聲不再用延後播放的計時器。
- 資料缺或錯：事件不存在退回 `fallback_sound` 並記錄是哪個事件；材質不認得退回 generic；子彈外觀沒列在 `impacts` 退回 `default`，各記錄一次並指出是哪一筆；`limit`、`volume_range` 格式錯由資料檢查指出檔案、事件與層。

### 3.4 全面更換後的差別（NE-576，2026-12-22）

分層、發聲上限和資料格式不變，換的是素材：

- 材質層各疊一層真的錄音：肉加悶擊，護甲加硬殼，金屬加鋼板，水泥加碎屑，木頭加裂聲，能量盾照舊。
- 濕地、泥土、水面各有自己的命中聲，不再借用水泥和通用的聲音：濕地是悶掉的崩點帶短水花，泥土低沉、沒有回音，水面是一下水花。
- 沒有材質的命中改成短悶擊，不再帶木頭或玻璃的音色。
- 人形敵人的痛呼與死亡是同一個人的聲音；凜的痛呼、重傷與死亡也是同一個人。
- 死亡聲的結尾是倒地，機械的結尾是零件落地。
- 近戰命中每把武器三個變體，不比手槍打中響。

各聲音的素材、比過的備選與量測在 `REPLACEMENT.md`。

## 4. 試聽與驗收

- 聲音實驗室（`tools/sound_lab/sound_lab.tscn`）→「情境清單」分頁 → 選「受擊新舊對照：敵人」或「受擊新舊對照：玩家」→ 按「在畫面執行」（或雙擊）。每組先放舊的、再放新的，畫面上方標出「舊／新」。舊素材存在 `tools/sound_lab/compare/hit_old/`（只給實驗室讀）。
- 對照圖：`python tools/audio/ab_report.py tools/sound_lab/compare/report_enemy.json --out <圖>`（玩家用 `report_player.json`）。
- 這台機器不能替人聽：數字只說明長度、響度、頻段的差別；「像不像打在護甲上」「閉著眼睛分得出是自己被打」要使用者聽過才算。

## 5. 近戰命中的輕重（BG-112；音量、音高與重量層的現況見第 6 節）

近戰命中聲依招式資料的 `feedback.reaction` 選一組（`data/audio/melee_hits.json`）：輕招照原本的命中聲（-3 dB）；重招的命中聲音高壓到 0.92、整組 -2 dB，再疊一層合成的重量層（85→36 Hz 的次低頻撞擊加悶響，尾音約 0.3 秒）。沒標的招式當輕招，不認得的值記錄一次警告並用輕招。量測（熱刃）：輕招 -21.0 LUFS-M、0.62 秒、重心 5.5 kHz；重招 -19.0、1.01 秒、重心 3.5 kHz（大 2 LU、更長、更沉）；最重的液壓錘約 -18.9，仍在玩家重傷（-17.5）之下。聲音掛在命中事件上，動作線改招式時機不用改這裡；哪一招是重招以動作線的招式資料為準。

## 6. 改成以錄音為主（NE-600，2026-12-24）

使用者聽過戰鬥短片後說受擊音效很不適合。查出來的具體原因：

- 熱刃的命中疊了一層蒸汽嘶聲，輕招的重心在 5.5 kHz，聽起來是「嘶」不是「砍」。
- 打中弱點是一聲合成的電子音，完美格擋是合成的鈴聲。
- 肉、護甲、金屬三種材質的主體都是合成音。
- 連續擊殺時音高每次升半音，是街機的做法。

### 6.1 三層

| 層 | 長度 | 做什麼 | 素材 |
|---|---|---|---|
| 起音 | 30～80 毫秒 | 確認打中，也分得出是哪種武器 | 刀：劃過布和肉；匕首：短刺；錘：鋼板；鞭：鞭梢爆裂 |
| 本體 | 撐滿停頓（輕 70、重 120、終結 170 毫秒） | 最大聲的一層，中低頻 | 拳頭與重物打在身上 |
| 尾音 | 停頓結束後 50～170 毫秒 | 血肉、骨頭、布料 | 濕布、骨裂 |

重量層（`melee_weight`）只有重招和終結才有：低沉的重擊錄音，底下補一點次低頻。輕招的本體濾掉 130 Hz 以下，兩者一聽就分得開。招式資料裡的低頻層（`melee_low_*`）不再播，開關是 `melee_hits.json` 的 `low_layer`。

停頓長度對應動作線的設定：輕約 4 格、重約 7 格、終結約 10 格。

### 6.2 打在什麼上面

| 材質 | 長度 | 重心 | 聽感的目標 |
|---|---|---|---|
| 肉 | 130 毫秒 | 0.5 kHz | 濕、悶 |
| 護甲 | 90 毫秒 | 0.7 kHz | 硬、短，敲在殼上 |
| 機械 | 190 毫秒 | 0.8 kHz | 鋼板，會多響一下 |

擊殺是一聲短而低的骨裂加重擊，不再逐次升音。主角挨打、格擋、破防和機械受傷也換成錄音。能量盾與雷射仍是合成的，它們本來就是電。

### 6.3 三套可以換

`assets_src/audio/sound_sets/a.json`、`b.json`、`c.json` 是同一套名稱的三種做法，音量調到一樣大。

| 套 | 受擊音 | 配樂 |
|---|---|---|
| A（現在裝的） | 寫實：布料、肉、悶擊，尾音短 | Savage Ambush，頭目 Hunter-class Lifeform |
| B | 重：血肉和骨頭更多，尾音更長 | Invaderloop，頭目 Singularity |
| C | 乾：最短、最硬，幾乎沒有濕的聲音 | Heavy Boss Battle 2，頭目 Shadows Awaken Within（金屬吉他） |

換一套：`python tools/audio/apply_sound_set.py b`，再跑 `build_audio.py` 和匯入。

### 6.4 錄影時的停頓

`--write-movie` 錄影通常比實際慢。停頓、慢動作、壓低音樂和連發上限用 `core/game_clock.gd` 計時，錄影時跟著影片走，長度才和遊戲一樣。NE-600 之前錄的短片，停頓都比遊戲裡短一半以上。

### 6.5 參考

[For Honor 的武器與護甲聲（A Sound Effect）](https://www.asoundeffect.com/for-honor-sound/)：武器、護甲、受害者分開錄，處決再多疊一層。[打擊感怎麼做重（eXputer）](https://exputer.com/features/what-makes-combat-hits-feel-heavy-action-games/)：短起音、中頻本體、低頻重量、短尾音，和停頓對齊。
