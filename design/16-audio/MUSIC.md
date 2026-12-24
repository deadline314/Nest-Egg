# 配樂（NE-600、NE-667，2026-12-25）

使用者聽過戰鬥短片後說受擊音效和配樂都很不適合。整體方向是寫實、冷酷、殘忍的賽博龐克；原本的戰鬥曲是出神舞曲，頭目曲偏奇幻，跟世界對不上。

這份寫現在每首曲子是什麼、為什麼選、怎麼切換。受擊音效寫在 `HIT_SOUNDS.md` 第 6 節。

## 1. 參考的做法

| 遊戲 | 做法 | 用在這裡 |
|---|---|---|
| Cyberpunk 2077 | 戰鬥配樂是髒的工業與電子，低音為主，情緒是壓迫，不是英雄 | 戰鬥與頭目都挑工業、黑暗合成器 |
| Ghostrunner | 節拍一直往前推，打完一場音樂不會整個停掉 | 退出戰鬥要等幾秒，再在拍點上退回 |
| For Honor | 音樂是節奏的底，打鬥的聲音在前面 | 旋律少的曲子優先；命中與爆炸時音樂讓開 |

出處：[For Honor 音效訪談（A Sound Effect）](https://www.asoundeffect.com/for-honor-sound/)、[Cyberpunk 2077 作曲訪談（TechRadar）](https://www.techradar.com/news/anarchy-in-night-city-cyberpunk-2077s-composers-explain-the-games-punch-and-attitude)、[打擊感怎麼做重（eXputer）](https://exputer.com/features/what-makes-combat-hits-feel-heavy-action-games/)。

## 2. 曲目

全部是 CC0，來自已登記的 OpenGameArt 素材包。BPM 是量出來的；循環點切在小節線上。

### 戰鬥

| 位置 | 曲名 | 作者 | BPM | 為什麼選 |
|---|---|---|---|---|
| 戰鬥 `combat_alleys` | Heavy Boss Battle 2 | Mintodog | 110 | 使用者 2026-12-25 聽過三套後選的 C 套；失真電吉他，慢而重。全遊戲只有這一首戰鬥曲 |
| 倉庫平靜 `calm_warehouse` | Omen（只有低音的段落） | Ruskerdax | 100 | 只有低音，開打前不搶 |

A 套（Savage Ambush、Brute Force、Omen 的重段落）和 B 套（Invaderloop、Singularity）沒有被選，已從遊戲拿掉。

### 頭目

每個頭目一首，第二階段換到同一首更重的段落，速度一樣。

使用者 2026-12-25 決定：除了棘，下面每一首都要換，正在給他挑新的（每位兩首，前後段音色不同）。挑完之前遊戲裡先留著舊的。督察現在沒有自己的曲子，打他時播一般戰鬥曲。

| 頭目 | 曲名 | 作者 | BPM | 為什麼選 |
|---|---|---|---|---|
| 看門狗 | The Hunt | Sudocolon | 90 | 失真的低音加壓扁的鼓，中間會停一下再撲上來，像被追 |
| 阿勇 | The 9th Circle | Joth | 90 | 工業夜店的底，帶一點 dubstep；第一段空，第二段才整個壓下來 |
| 守門人 | SZ Evil | Fupi | 110 | 幾乎沒有旋律，冷而機械，一直不放鬆 |
| 裁 | New Factory（T & T Free Cyberpunk Pack 2） | tricksntraps | 129 | 工廠機器的節奏，低音最重 |
| 棘 | Apparatus Overlord | vitalezzz | 90 | 電子加電吉他。使用者重新聽過說可以，保留 |
| 監管者 | Hunter-class Lifeform | vitalezzz | 129 | 快、直接，第二段更密 |
| 回收員 | Neural Malfunction | vitalezzz | 113 | 短促的電子切音，像機器出錯 |

### 換掉的平靜、商店、選單與結尾

| 位置 | 原本 | 現在 | 作者 | 原因 |
|---|---|---|---|---|
| 主選單 | Internal Reflection | Pondering the Cosmos | Ruskerdax | 原本是太空射擊遊戲的舞曲 |
| 屋頂 | Soul Release | The World Fell Silent | Tsorthan Grove | 原本是「遊戲結束」的悲傷鋼琴 |
| 住宅區 | The underground has been sealed | k-opal-7451 | cinameng | 原本是壞結局用的抒情曲 |
| 電話亭 | Snowfall | LP-DAAC | cinameng | 原本是鋼琴華爾滋 |
| 診所、交誼廳 | Catmint | Access | cinameng | 原本是新古典鋼琴，像小鎮 |
| 過關 | Since 2 A.M. | Pondering the Cosmos | Ruskerdax | 原本是 8 位元 lofi；現在和主選單同一首 |
| 死亡 | Cyber March | The Creep | Ruskerdax | 原本是激昂的史詩合成器，死掉不該激昂 |

沒換的：市場、貨運站、機房、機棚、豎井、動力室、轉運站、決鬥場、當鋪。這幾首本來就是暗的氛圍或工業底噪，當鋪的藍調是店裡的收音機。

## 3. 怎麼切換

- 曲目寫了 `bpm` 的，換曲會等目前這首的下一拍（最多 0.7 秒），新曲從小節開頭進來。`downbeat` 是第一個重拍在第幾秒。
- 曲目寫了一樣的 `song`，代表是同一首的不同強度，互換時沿用播放位置，不等拍子。
- 回到放過的曲子時接著上次的位置，並對齊到那一小節的開頭。
- 剛脫戰又打起來，戰鬥曲還在淡出的話，就把同一個聲音推回來，不會先斷掉再從別的位置開始。
- 頭目換階段時換到 `boss_2`、`boss_3`；沒寫的階段沿用前一首。
- 命中與爆炸時音樂讓開：輕招 2 分貝、重招 4、擊殺與軌道砲 5、小爆炸 3.5、大爆炸 6，最多 8，之後半秒內回來。只壓音樂，環境音不動。

資料在 `data/audio/music.json`、`data/audio/melee_hits.json` 和 `data/feel/sound_events.json`；新增頭目曲只要加曲目和關卡的 `boss`、`boss_2`。

## 4. 還不確定的

- 裁和監管者的曲子是 129 BPM，比一般戰鬥的 90～120 快。刻意讓這兩場急一點，使用者覺得太快就換。
- 量測只看得到節拍、頻段和接點。好不好聽、有沒有人聲取樣，要使用者聽過才算；頻譜圖上沒有看到人聲。
