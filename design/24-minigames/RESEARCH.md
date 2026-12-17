# 小遊戲參考研究

> 2026-12-17 起，四個小遊戲的版本都不上主線，先只做第二章的鑑定（見 [DESIGN.md](DESIGN.md)）。下面「決定」裡的四章四種、放寬再試與跳過是當時的提案，鑑定不採用；研究本身保留。

目的：在戰鬥與探索之間穿插幾個短的小遊戲，先看別的動作／敘事遊戲怎麼做、哪裡被玩家罵，再決定 Nest Egg 收哪些做法。

標記：**【已讀】**＝讀過該頁內文；**【摘要】**＝只讀到搜尋結果摘要，沒讀全文（Fandom、UESP、TV Tropes 擋抓取）；**【未查證】**＝憑記憶，沒有找到來源。只有【已讀】的內容當作事實引用；其他只當線索。

## 一、逐款整理

| 遊戲／小遊戲 | 怎麼玩 | 觀察到的問題或修正 | 我們收或不收 |
|---|---|---|---|
| Cyberpunk 2077：Breach Protocol | 一格格代碼，輪流只能選同一列或同一欄，緩衝區用完就失敗；湊出右側序列就是獎勵【已讀 gamepressure】。倒數從選第一格才開始【摘要 Sportskeeda】 | 有 PC 玩家寫腳本自動解，理由是太無聊【摘要 GGRecon，原頁已失效】 | **收**「看清楚再開始」：我們的小遊戲都先停在說明頁，按確認才開始計時。**不收**同一套玩法整章反覆出現 |
| BioShock：水管駭客 | 限時接管線，失敗扣血；可退出、用自動工具或花錢買通【摘要 GamesBeat、PC Gamer】 | 設計者 Dorian Hart：讓玩家換用大腦另一部分，但不要做得太必要【已讀 Slashdot 轉述 MTV 訪談】。後半次數太多被嫌累【摘要 PC Gamer】 | **收**「一定有不玩也能過的路」與「不要太頻繁」：每種一章最多一次，劇情必經的連敗後可跳過 |
| Deus Ex HR → MD：節點駭客 | 佔領節點，被追蹤後限時完成 | HR 要按住鍵選節點，常吃不到輸入；MD 改成游標移過去就選、每個動作固定按鍵，並加「對準頻率」的計時變體【已讀 Inverse】 | **收**輸入一定可靠：所有小遊戲只用方向與確認，按下那一刻就算，不要求按住才生效（保險箱的按住只是加速）。**收**「對準頻率」做成第四章的收音機 |
| Skyrim：開鎖 | 在 180° 內轉鎖針找甜蜜點，偏離施力會斷針，斷針仍加經驗【已讀 GamerGuides】 | 「自動嘗試」鍵【未查證】 | **收**「一句話就能說明」與「靠回饋找位置」：保險箱轉盤靠聽診器的波形與輕響找數字。**不收**斷針這種消耗品 |
| Gunpoint：Crosslink | 在場景上拖線接裝置；顏色區分電路，色盲模式改用符號【已讀 作者部落格兩篇】 | 作者說這套介面沒改過也沒壞過 | **收**「重要資訊不只靠顏色」：熟度、節拍、選取都有形狀或位置，不只換色。**部分收**「長在場景上」：入口是世界裡的東西，畫面本身開一個面板（640×360 太小，直接疊在場景上看不清） |
| Papers, Please：查驗文件 | 對照規則檢查證件，蓋章放行或拒絕；規則每天變多【已讀 Wikipedia】 | Lucas Pope 刻意把隨機性調低，因為規則和隨機很難平衡【已讀 Wikipedia】 | **收**「對照文件找出不一致」做成第二章當舖鑑定；**收**「後面一關多一條限制」當難度曲線。**不收**大量隨機，回合資料都是寫死的 |
| Recettear：估價議價 | 客人選商品後議價，喊太高客人會走【已讀 Wikipedia、Game Developer】 | 加分規則遊戲裡沒講清楚，作者得上網查【已讀 Game Developer】 | **收**「出價」作為鑑定的第二步，並在失手時直接說是太低還是太高 |
| VA-11 Hall-A：調酒 | 5 種原料、可陳年或加冰；沒有時限，調錯可重來；劇情只看調了什麼【已讀 Wikipedia】 | — | **收**「做給誰」本身帶劇情：麵攤最後一碗是老 K 的 |
| Cooking Mama | 一道菜拆成好幾個不到 10 秒的步驟；失敗時有一句台詞【已讀 Wikipedia】 | — | **收**短步驟串起來：煮麵 = 撈麵 → 甩水 → 加料，每步幾秒 |
| 人中之龍：卡拉 OK | 單按、連打、長按三種音符；難度可選 Safety 或 Passionate【已讀 samurai-gamers】 | 獎勵細節【未查證】 | **收**「同一關有寬鬆的版本」：放寬再試。**不收**連打 |
| 對馬戰鬼：斬竹 | 依序按出按鍵，按錯或太慢竹子斷在出錯的那根，畫面寫出失敗原因；全島只有 16 處【已讀 Kotaku】 | Kotaku 稱讚「少到像驚喜，又多到能期待」 | **收**「記住序列」：煮麵後幾碗的單子幾秒後收走。**收**失敗時寫出原因。**收**稀少 |
| 漫威蜘蛛人：電路 | 重排電路塊到目標電壓，部分主線必經【摘要 PC Gamer】 | 選單有「跳過謎題」，QTE 可自動，連打可改長按【已讀 Digital Trends】 | **收**主線必經的一定能跳過 |
| 質量效應 2：駭客 | 沒有跳過選項【摘要】 | 有玩家因手部協調問題求助，社群用 mod 自動過【摘要】 | 反例，同上 |
| FF7 Rebirth 等射擊場 | 礦車射擊、子彈無限【摘要】 | **沒讀到任何一手來源** | 這次不做射擊類（戰鬥本身就是射擊，重複） |

## 二、跨遊戲做法

**失敗不擋劇情**
- New Super Mario Bros. Wii：同一關死 8 次後出現 Super Guide【已讀 Kotaku】；宮本茂說 8 次大約是玩家開始煩的時候【已讀 vgchartz 轉述】。
- Super Mario 3D Land：死 5 次給無敵葉【摘要 MarioWiki】。
- Leisure Suit Larry: Magna Cum Laude：輸 3 次給簡單模式，再輸 3 次可付錢放棄【摘要 TV Tropes】。
- The Last of Us Part II：暫停選單「Skip Puzzle」【已讀 Naughty Dog 官方部落格】。
- **決定**：連敗 2 次在結果頁多出「放寬再試」並預設選它；連敗 3 次，劇情必經的多出「跳過」（寫結果旗標、不給獎勵）；可選的不給跳過，直接離開就好，不影響主線。數字比 Mario 小，因為小遊戲一輪只有 30～90 秒、失敗時間成本高，而且是穿插不是主菜。

**無障礙**（Game Accessibility Guidelines【已讀】）
- 不要讓精準時機成為必要 → 時間窗放寬再試時加寬約 1.6～2 倍，時限加長 1.4～1.5 倍。
- 可略過非核心玩法 → 上面的跳過。
- 重要資訊不只用顏色 → 熟度用指針位置、節拍用圓圈大小、選取用菱形記號。
- 避免連打 → 甩麵亂按算失手，強迫照節拍；沒有任何連打。
- 按鍵可重配 → 只用既有的 ui_* 與 move_* 動作，跟著全域按鍵設定走。

**頻率與節奏**
- BioShock 與 Breach Protocol：同一種反覆出現一定被嫌煩；斬竹稀少反而被稱讚。
- **決定**：四種小遊戲分在四章，每章一種、只有一處；之後要加關只加回合資料，不在同一章重複放。

**每種只留一個轉折**
- Breach 的列欄交替、Papers 的每日新規則、斬竹的記住序列都是「一個轉折、一句說明」。
- **決定**：每種小遊戲只有一個轉折（見 [DESIGN.md](DESIGN.md)），說明頁只有一句。

## 三、來源

已讀全文：
- https://www.gamepressure.com/cyberpunk-2077/hacking/z7c78e
- https://games.slashdot.org/story/07/11/05/1858211/the-story-behind-the-bioshock-hacking-mini-game
- https://www.inverse.com/article/20184-deus-ex-mankind-divided-hacking-praise
- https://www.gamerguides.com/the-elder-scrolls-v-skyrim-anniversary-edition/guide/introduction/guide-information/lockpicking
- https://www.pentadact.com/2011-09-19-gunpoint-first-screenshots/
- https://www.pentadact.com/2013-10-15-gunpoint-development-breakdown/
- https://en.wikipedia.org/wiki/Papers,_Please
- https://en.wikipedia.org/wiki/Recettear:_An_Item_Shop%27s_Tale
- https://www.gamedeveloper.com/design/saving-the-world-through-profit-recettear-an-item-shop-s-tale-analysis-
- https://en.wikipedia.org/wiki/VA-11_Hall-A
- https://en.wikipedia.org/wiki/Cooking_Mama
- https://samurai-gamers.com/yakuza-like-a-dragon/karaoke-mini-game-guide/
- https://kotaku.com/i-love-the-bamboo-strike-mini-game-in-ghost-of-tsushima-1845017081
- https://www.digitaltrends.com/gaming/spider-man-accessibility-options-feature/
- https://www.naughtydog.com/blog/THE_LAST_OF_US_PART_II_ACCESSIBILITY_FEATURES_DETAILED
- https://kotaku.com/your-guide-to-nintendos-gameplay-helping-super-guide-5422253
- https://gamrconnect.vgchartz.com/thread/92995/shigeru-miyamoto-discusses-new-super-mario-bros-wii/
- https://gameaccessibilityguidelines.com/full-list/
- https://gameaccessibilityguidelines.com/offer-a-means-to-bypass-gameplay-elements-that-arent-part-of-the-core-mechanic-via-settings-or-in-game-skip-option/
- https://gameaccessibilityguidelines.com/do-not-make-precise-timing-essential-to-gameplay-offer-alternatives-actions-that-can-be-carried-out-while-paused-or-a-skip-mechanism/

只讀到搜尋摘要（不當事實引用）：
- https://www.sportskeeda.com/esports/cyberpunk-2077-how-breach-protocol-efficiently
- https://game8.co/games/Cyberpunk-2077/archives/313542
- https://www.ggrecon.com/articles/cyberpunk-2077-players-hacking/
- https://www.pcgamer.com/best-minigames
- https://www.gamesradar.com/are-hacking-minigames-the-most-overused-of-gaming-tropes
- https://www.pcgamer.com/deus-ex-human-revolutions-game-director-speaks/
- https://recettear.fandom.com/wiki/Pricing_Strategies
- https://www.pcgamer.com/spiderman-circuit-puzzle-solutions
- https://altema.jp/ffviirebirth/torokko
- https://tvtropes.org/pmwiki/pmwiki.php/Main/MercyMode
- https://www.mariowiki.com/Invincibility_Leaf
- https://www.supercheats.com/guides/mass-effect-2/hacking

缺口：射擊場類沒有一手來源；Skyrim 的自動嘗試、卡拉 OK 的獎勵沒有查證。
