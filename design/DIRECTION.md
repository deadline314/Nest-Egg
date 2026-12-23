# 整體方向（2026-12-22）

> 2026-12-24：玩法、故事、物件與成長怎麼接成一圈，見 [一本帳](27-one-loop/DESIGN.md)。新增任何活動或物件前先過那份的第 5、6 節。

使用者要求以業界最好的 2D 橫向卷軸遊戲為標竿。各系統的細節仍寫在各自的設計文件，這份只定共同方向與優先順序；舊文件和這份衝突時以這份為準。

## 世界的樣子

- 寫實、冷酷、殘忍的賽博龐克。畫面偏硬：冷灰、鏽、混凝土、濕金屬，明暗分明，彩色只留給燈、招牌、危險與科技。
- 多數地方殘破：補過的管線、剝落的牆、積水、斷電、臨時搭的支架。天穹的設施相反，乾淨、整齊、沒有人味。
- 少數明亮溫暖的地方（當舖、麵攤、復原館的一角）保留原本的光，讓玩家感覺得到差別。
- 殘忍來自後果和制度，不靠血量。受傷、債務、被丟掉的人都看得見。
- 維持既有的畫法、角色與場景骨架，用光、材質、破損和部件去改，不整張換掉。

## 戰鬥

- 先用身體說話：預備動作、重心、聲音、槍口或刀刃的變化。畫在世界上的預警只補充看不出來的範圍，做成真的東西（雷射粉塵、地面火花、受壓的蒸氣、投影），不用細線、空心圓與幾何圖形。
- 開槍的每一格都要有理由：槍口火焰一到兩格、彈頭快到只看得到一道短光、彈殼、煙、後座、命中時依材質噴出碎屑。每種槍不同。
- 手感優先：輸入當格就有反應，特效不遮住敵人的預備動作。

## 玩法與成長

- 每一章有一個自己的主玩法，不重複同一套走廊加敵人。小遊戲只放在故事需要的地方。
- 升級要改變打法，不是把數字加大。每項升級讓玩家多一種選擇或多一種風險；欄位有限，換裝不處罰。

## 故事與台詞

- 台詞先想這個人要什麼、不想說什麼，再寫他會怎麼說。可以打斷、岔開、不回答、只回半句。
- 不複述對方的話，不替玩家總結劇情，不把心情講出來。資訊給不完時交給場景、物件或別人的反應。
- `DIALOGUE_READABILITY.md` 要求的完整句子只適用任務、提示與操作說明。台詞改成「聽得懂、像人說的」，允許自然的短句；為了裝酷切碎的名詞片段仍然不用。

## 效能

- 目標：1080p、低檔在近年的內建顯示晶片能穩定 60 FPS；中檔對應入門獨立顯示卡。新效果先給預算再做，低檔要有便宜的版本。
- 第一次啟動自動挑檔位。看得懂的資訊（預警、命中）在任何檔位都不能消失。
- 開發機是高階顯示卡，不能代替低階實測；用每影格的 GPU 時間、繪製次數與記憶體推估，並寫明是推估。

## 依據

- 槍口火焰存在的時間要很短，太長會讓槍變慢：[The Astronauts](https://www.theastronauts.com/2019/03/making-gun-come-to-life/)、[Shooting VFX](https://animost.com/ideas-inspirations/shooting-vfx-unity/)。命中特效參考逐格看電影的做法：[Max Payne 2](https://www.pcgamesn.com/max-payne-2-the-fall-of-max-payne/the-gunsmiths-max-payne-2)。
- 攻擊預警以動作為主，加上聲音與特效：[Enemy Attacks and Telegraphing](https://gamedeveloper.com/design/enemy-attacks-and-telegraphing)。
- 有意義的升級是不同、平衡、清楚、有限的選擇，只加數字會變成刷：[How to Power Players up With Upgrades](https://gamedeveloper.com/design/how-to-power-up-players-with-upgrades)、[Player Controlled Progression](https://www.gamedeveloper.com/design/player-controlled-progression)。
- 潛台詞要讓玩家自己想，太容易看穿就顯得刻意：[Subtext and the Importance of Feedback](https://gamedeveloper.com/design/subtext-and-the-importance-of-feedback)。
- HDR 2D 會增加頻寬，內建顯示晶片受影響較大：[Godot 4.7 renderers](https://docs.godotengine.org/en/4.7/tutorials/rendering/renderers.html)。

這次的搜尋沒有找到知名 2D 動作遊戲開發者對以上項目的第一手說明；實作時各票再針對自己的題目補查。
