# 門與可破壞物

2026-11-29，使用者：「門、跟可以破壞牆壁都做得很粗糙，可以幫我修正並優化嗎？看怎麼處理會更自然，然後也能讓玩家能分辨哪些東西是可以破壞的、哪些不行。」
票：可破壞物 BG-83、門 BG-84。

## 現況（2026-11-29 巡覽，`--scenario=fixtures_tour`）

| 東西 | 在哪裡 | 粗糙在哪 |
|---|---|---|
| 裂縫牆（打得破的牆） | 第一章港區街道、金庫；第二章帳房前；第三章診所 | 立在走道中間的一根 1 格寬柱子，用一小塊牆板平鋪；一條會閃的青色折線就是全部的線索，像貼上去的貼紙。打一下只多一條細線；破掉時整根直接消失，地上什麼都沒留 |
| 木箱、掩體箱 | 第一章當舖、第二章市集入口、第四章廠房 | 平塗的箱子，和周圍手繪擺設的畫風不同；破掉後碎片 0.65 秒就淡掉 |
| 出入口的門 | 幾乎每一區 | 全遊戲同一張平塗門板，沒有門框、沒有厚度、直接貼在牆上；底部的黃黑斜紋讓每扇門都像警戒區；鎖住與能進只差門頂一顆燈的顏色 |
| 閘門（捲門） | 第一章倉庫 | 暗處只看得到中間一條發光線，捲門板幾乎看不到；沒有門框與捲軸箱；開關是等速移動 |
| 門閂門 | 第三章辦公接待廊 | 沿用捲門貼圖的一條 1 格寬長條，中間一條黃色發光線；門閂只是幾條細線，看不出哪一側開得了 |
| 會反應但不是破壞的機關 | 帶電電纜、蒸汽閥、吊掛貨箱、可射暗的燈 | 本身是手繪擺設加一顆發光節點，沒有裂縫或碎屑，和可破壞物不會混淆；維持 |

## 參考與取捨

- 一致比明顯重要：同一種線索在全遊戲只代表一件事，玩家學一次就會（[Chalmers 的銀河城回溯研究](https://odr.chalmers.se/bitstreams/8525149d-438e-4256-aa12-6ef74f4c45ae/download)；[Specter of Torment 的關卡設計](https://www.yachtclubgames.com/blog/specter-of-torment-level-design-deep-dive-5-of-5)）。
- 線索要和裝飾分得開：裝飾用的裂縫貼圖會讓玩家對每面牆亂打（[itch.io 的試玩回饋](https://itch.io/post/10769258)）；銀河城常見的做法是同材質但有裂、顏色偏暗或從縫透光（[TV Tropes：Breakable Wall Hint](https://tvtropes.org/pmwiki/pmwiki.php/Main/BreakableWallHint)）。Silksong 的可破壞牆太不明顯，有玩家做模組讓它們閃（[ixbt](https://ixbt.games/en/news/2025/09/22/igrokam-v-hollow-knight-silksong-bolse-ne-pridetsia-prostukivat-kazduiu-stenu-modder-podsvetil-mal.html)），所以太隱晦也不行。
- 「黃色油漆」的爭議：醒目的漆清楚但出戲、像不信任玩家；替代做法是讓材質本身說話，例如 Star Wars Jedi: Survivor 用有圓孔的格柵代表可攀爬，Control 刻意不用油漆（[Game Developer](https://www.gamedeveloper.com/design/control-resonant-director-lays-out-case-for-avoiding-excessive-yellow-paint-)、[PC Gamer](https://www.pcgamer.com/games/star-wars-outlaws-will-finally-let-us-turn-off-that-annoying-yellow-paint-on-every-climbing-surface)、[GamesRadar](https://www.gamesradar.com/ignore-the-yellow-paint-detractors-visual-cues-are-great-for-games)）。
- 打了要有回應：第一下就讓玩家知道「打這個有用」，比任何標記都可靠（同上 TV Tropes 與 Pseudoregalia 的例子）。
- 門的狀態要一眼分得出鎖住與能進，並且和遊戲邏輯一致（[Game Developer：Breaking down the locked door](https://gamedeveloper.com/design/breaking-down-the-idea-of-the-locked-door)；[gamedev.net：Lock Mechanisms](https://gamedev.net/tutorials/game-design/game-design-and-theory/lock-mechanisms-in-game-design-r1386)）。

選擇：沉港市的東西是舊的、補過的。可破壞的線索長在世界裡（臨時砌起來的牆、裂開透光的縫、腳邊掉下來的碎屑），不用抽象的外框或油漆。

## 可破壞物的記號（全遊戲一致）

每一件可破壞物都有這三個記號，不可破壞的東西一律沒有：

1. **裂縫透光**：鋸齒狀的裂縫，縫裡一條細的亮線（後面的光或新斷面），暗場也看得到；靠的是形狀與明暗，不是顏色。
2. **腳邊的碎屑**：物件底部一小堆碎塊與粉塵（形狀線索）。場景擺設的底部不放碎屑。
3. **缺角的輪廓**：外形不是乾淨的矩形，頂端或角落有缺口。

牆的外觀改成「臨時砌起來的隔牆」：一塊塊的磚或空心磚、灰縫不平、頂端參差、有幾塊鬆脫凸出；本來就是補上去的東西，自然讓人想打開。記號不閃動，「減少動態」時一樣。

損壞分三階段：完好（三個記號）→ 受損（每一下多一段裂縫、掉一點碎屑；過半後缺一兩塊、縫裡的光變多）→ 破開。破開時碎塊飛出、落地彈一兩下停住淡出（碎塊走物件池，同時最多固定數量），揚起一點灰；原地留下參差的斷面與一小堆碎石，不再擋路。檢查點還原成「已破壞」時直接顯示殘骸，不播效果。

會反應但不是破壞的機關（電纜、蒸汽閥、吊掛貨箱、可射暗的燈）用「機械節點加一顆穩定的指示燈」，不帶裂縫與碎屑，兩套語言不重疊。

反查（BG-83，2026-11-30）：場景擺設裡名字帶損壞意味的七件逐一看過——當舖前的木箱堆（第一到五章當舖、序章）是手繪的整齊木箱，沒有裂縫與碎屑；碼頭浮筒木箱在倉庫與裝卸區的高處；廢工廠的壞輸送帶與破天窗在背景高處；淹水殘骸堆與漂浮木箱沒有放進任何地圖。沒有長得像可破壞的不可破壞擺設，所以沒有改；之後新增擺設時，自動檢查會擋下名字帶「裂、破口、可破壞」的場景擺設，場景擺設的繪製也不能用可破壞物的記號。

已知的限制：木箱與掩體箱仍是平塗的造型（加了記號），和手繪的場景木箱畫風不同；裂縫牆的大小跟著地圖（第三章診所是一根 1 格寬的柱子），要改寬度屬於地圖線。

## 門

- 每一種門都有門框（左右門柱與上方門楣，有厚度與陰影）、門板、把手或閂或感應器、門檻；門框嵌在牆裡，受區段的光與色調影響。
- 狀態用形狀加燈號：**能進**＝門框上的燈亮、燈下一個往內的箭頭；**鎖住**＝燈是紅的、門板上多一道橫閂；**只能從另一側開**（門閂門）＝閂在另一側，這一側是平的鋼板、只有鉚釘；**劇情還沒到**＝燈熄、門把上貼封條。不靠讀字。
- 開關有過程：捲門與閘門往上捲、門閂門的閂先滑開再升起，緩入緩出、有聲音；「減少動態」時直接到位。
- 門閂門：閂那一側看得到把手、托架與閂桿；另一側是平的。行為與存檔不變。

做法（BG-84）：門框與門板分開生成（清單 `assets_src/pipeline/door_parts.json`），`tools/assets/door_openings.py` 量出門框圖裡門洞的位置寫進 `data/environment/door_looks.json`，並把捲門切成可平鋪的門簾與底部橫桿。每個區域用哪一種門寫在同一份資料的 `areas`（區域 id 含有那段字就用那一種）。新增一種門：清單加門框與門板兩項、生成、跑 `door_openings.py`、在 `looks` 加一筆。
