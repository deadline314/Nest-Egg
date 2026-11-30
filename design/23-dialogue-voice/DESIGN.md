# 角色說話的演出：電子音、語氣資訊、真人語音替換、文字出現方式

> 來源：2026-12-01 使用者試玩後的修正清單：「我希望當有任何角色講話的時候，都幫我換成合適的電子音，最好是甚麼角色就用甚麼音調的，我未來會用真實語音替換。但就會需要有語氣等等的資訊。」「然後文字出現的方式可以看看有沒有更好的表示方式。」「反正我希望整個遊戲的UI都要有更多合適動態效果，然後需要的時候都要有合適的音效。」
> 範圍：會被唸出來的台詞（[VOICE_SCRIPT_GUIDE.md](../13-story-v2/VOICE_SCRIPT_GUIDE.md) §1）在四個地方出現時的聲音與文字：對話框（過場與地圖上的交談）、耳機通訊框、角色頭上的氣泡、頭目提示由角色開口（NE-485，走氣泡或通訊框）。對話框與通訊框的外觀、介面音效不在這份（UI 線、音效線）。
> 票：NE-540～NE-543。

## 1. 業界怎麼做（研究與結論）

### 1.1 用合成音代替配音

| 遊戲 | 做法 | 我們拿什麼 |
|---|---|---|
| Undertale | 每個角色一個短音，每印出一個字響一次；空白與標點不響。角色的「聲音」一半來自文字的節奏（停頓、速度） | 聲音跟著文字出現走；標點處停、不響 |
| Animal Crossing（Animalese） | 每個字母合成一個音，音高依角色個性不同；同一句每次聽起來一樣 | 字決定音（同一句每次一樣），角色決定音高 |
| Celeste（PowerUp Audio） | 每個角色先用合成器找出「這個人的音色」，再自動化共振峰的移動模仿母音之間的轉換；素材分「一般帶過的音節、強調的音節、句尾」三類，依頭像的情緒切換 | **共振峰合成**（母音）、句尾與強調另外處理、情緒改變演出 |
| Banjo-Kazooie | 每個角色幾段短促的嘟囔，用不同音高播放；因為整套配音錄不完才這樣做 | 少量素材加變調，不為每個角色放一堆檔 |
| 逆轉裁判 | 全系列只有男女兩種音高的「嗶」，語氣靠文字、停頓與關鍵字上的音效 | 語氣主要靠節奏與停頓，不靠誇張的音色 |
| RPG Maker 外掛、Bug Fables | 十幾個短音，靠音高隨機做出變化；跳過空白 | 每個字的音高有小幅隨機 |

長時間聽不煩：玩家抱怨最多的是「每個字都嗶、音量跟著音效走、關不掉」。共同的解法是**獨立的音量與開關**、不要每個字都響、音高有變化。音量和其他聲音的關係：主機遊戲的 RMS 參考值是對白比音效、音樂高 4 dB（Audiokinetic 轉載的參考表：對白 -12、音效與音樂 -16），但我們的是「非語言的電子音」，它的工作是陪襯文字，所以**比戰鬥音效低**（見 §2.4）。

### 1.2 每個角色自己的聲音

聲音的三個可以分開調的量（語音學的基本事實，見出處）：
- **基頻**（音高）：成年男性約 100～130 Hz、成年女性約 190～230 Hz；兒童約 250～300 Hz。老年男性略升、老年女性略降。
- **共振峰**（音色、聲道長短）：聲道越短共振峰越高。成年女性聲道約 15 cm、男性約 18 cm，換算共振峰約高 15～20%；男女的差別不是單一倍率，F3 對性別最敏感。只調音高不調共振峰，女聲會像加速的男聲（「花栗鼠」），所以兩個要分開。
- **節奏**：說話速度與每個字的長短、停頓多寡。研究（Pellegrino 等人，Language 期刊）：中文每秒約 5.2 個音節、日文約 7.8、英文約 6.2，但每秒傳遞的資訊量差不多。

再加三個個性用的量：**語調起伏**（音域，半音數；播報員小、情緒外放的人大）、**氣聲**（沙啞、年老、低語）、**隨機幅度**（每個字的音高不完全一樣；年紀大的人比較不穩）。

賽博龐克的質感：所有人聲都經過「處理」，不是可愛的嗶嗶聲：用共振峰合成出母音，再加少量的取樣率量化（數位感）；程度依角色不同。系統廣播是機器：單調、方波聲源、量化重、帶環形調變的金屬感。

### 1.3 表現語氣

- 問句：句尾最後兩三個字往上（約 3～5 半音）；陳述：整句慢慢往下（自然的下傾），最後一字落下。
- 急促：字變短、停頓變短、速度快；低聲：氣聲為主、音量低、速度慢；喊：音量高、音高高、起伏大。
- 遲疑：「……」處停久一點，前面的字拖長；被打斷：「——」處直接停。

### 1.4 文字出現的方式

| 做法 | 例 | 優點 | 缺點 |
|---|---|---|---|
| 整句瞬間出現 | 多數有配音的遊戲字幕 | 最好讀 | 沒有說話的感覺；沒配音時太平 |
| 逐字打字機（硬切） | 逆轉裁判、Undertale | 有說話的節奏 | 生硬；英文單字邊打邊換行會跳 |
| 逐詞出現 | 部分視覺小說 | 英文自然 | 中文日文沒有空白分詞，規則複雜 |
| 整句淡入 | 字幕型 | 柔和 | 沒有節奏，和聲音對不起來 |
| **逐字柔邊淡入** | Hollow Knight 一類；Apple Motion 的「逐字淡入」 | 有說話的節奏又柔和；換行位置一開始就固定（不跳行） | 要自己做每個字的透明度 |
| 解碼／亂碼轉正 | 駭客風 | 賽博感 | 誇張、難讀，違反「特效要克制」 |

**定案：逐字柔邊淡入**。出現的「前緣」以每秒若干字往前走，前緣後面約三個字是由透明漸到全亮的過渡，每個字同時從下方 1.5 像素升到定位（減少介面動態時不升、不漸，只照節奏出現）。整句的排版（換行）一開始就算好，字出現時不會跳行。依標點停頓，和聲音共用同一個時鐘。

無障礙（Game Accessibility Guidelines、Xbox Accessibility Guidelines）：閱讀速度人人不同，所以要能**調速度**、能**按鍵立刻顯示整句**、能**關閉動態**；自動往下一句的地方（通訊、氣泡）要等字出完再開始算閱讀時間。

出處見 §8。

## 2. 每個角色的聲音

### 2.1 資料：`data/voice/voices.json`

一個講者 id 一筆。欄位（全部選填，沒寫的用預設）：

| 欄位 | 意思 | 範圍 |
|---|---|---|
| `f0` | 基頻（Hz） | 70～400 |
| `range` | 語調起伏（半音） | 0～12 |
| `jitter` | 每個字的隨機音高（半音） | 0～2 |
| `formant` | 共振峰倍率（成年男 1.0、成年女約 1.15、兒童約 1.3） | 0.8～1.5 |
| `breath` | 氣聲比例 | 0～1 |
| `bright` | 音色亮度（聲源的高頻） | 0～1 |
| `rate` | 說話速度倍率（1 = 一般） | 0.5～2 |
| `syllable` | 每個字的聲音長度（秒） | 0.05～0.25 |
| `machine` | 機器感（量化、環形調變、單調） | 0～1 |
| `volume_db` | 音量微調 | -12～6 |
| `ending` | 句尾傾向：`fall` 落下、`rise` 上揚、`flat` 平 | — |
| `channel` | `radio`：這個人永遠在耳機裡，任何地方都加通訊濾波 | — |

不認得的欄位、超出範圍的值：記錄錯誤（指出檔案、講者、欄位）並用預設值。整個檔案讀不到：每個人都用依名字算出的預設值（§2.3），遊戲照常有聲音。

### 2.2 主要角色的設定

依 [VOICE_CHARACTERS.md](../13-story-v2/VOICE_CHARACTERS.md) 的年齡、性別、個性與說話方式定：

| 角色 | 基頻 | 音域 | 共振峰 | 速度 | 字長 | 隨機 | 氣聲 | 亮度 | 機器 | 句尾 | 為什麼 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 凜（19，女） | 200 | 4 | 1.14 | 1.05 | 0.10 | 0.3 | 0.12 | 0.55 | 0.10 | fall | 偏低的年輕女聲；話中短、不帶語氣詞，起伏小、收得乾脆 |
| 老 K（63，男） | 115 | 6 | 0.97 | 0.82 | 0.13 | 0.5 | 0.30 | 0.35 | 0.08 | fall | 低、慢、碎念；年紀大氣聲多、音高不穩；句尾拖 |
| 鷺（46，女） | 172 | 7 | 1.08 | 1.12 | 0.09 | 0.45 | 0.32 | 0.45 | 0.08 | fall | 沙啞的中低女聲；短、衝，玩笑話起伏大 |
| 燈（16，男） | 148 | 6 | 1.07 | 1.25 | 0.085 | 0.4 | 0.10 | 0.62 | 0.12 | rise | 剛變聲的少年；話多、快、會自問自答；永遠在耳機裡 |
| 阿梨（27，女） | 225 | 5 | 1.17 | 1.0 | 0.10 | 0.3 | 0.12 | 0.5 | 0.08 | fall | 清亮、直接、不拖尾音 |
| 棠（50，女） | 192 | 5 | 1.12 | 0.78 | 0.13 | 0.25 | 0.22 | 0.4 | 0.08 | rise | 溫和、慢；句尾上揚靠語調 |
| 蘇（54，女） | 176 | 1.5 | 1.10 | 0.85 | 0.12 | 0.1 | 0.10 | 0.45 | 0.25 | flat | 播報員：平、像報天氣，幾乎沒有起伏 |
| 葉（41，女） | 190 | 3 | 1.13 | 1.0 | 0.10 | 0.2 | 0.10 | 0.55 | 0.15 | fall | 像寫報告：乾淨、平穩 |
| 阿勇（45，男） | 102 | 5 | 0.94 | 1.0 | 0.10 | 0.5 | 0.25 | 0.55 | 0.08 | fall | 粗、短、直接 |
| 小薇（12，女） | 290 | 6 | 1.30 | 0.85 | 0.11 | 0.3 | 0.15 | 0.5 | 0.06 | rise | 孩子：輕、慢 |
| 利息（35，男） | 135 | 6 | 1.0 | 1.05 | 0.10 | 0.3 | 0.10 | 0.65 | 0.08 | rise | 笑著說話、客氣：亮、上揚 |
| 系統廣播（天穹、復原服務、錄音） | 182 | 1 | 1.12 | 0.9 | 0.11 | 0.05 | 0.02 | 0.7 | 0.75 | flat | 刻意不像人：單調、乾淨、金屬感 |

其餘有台詞的角色（芷姐、林小姐、守門人、榕伯、街坊、各章客人…）在檔案裡也各有一筆，數值依同樣的原則；完整表見 `data/voice/voices.json`，實驗室可以逐一試聽。

### 2.3 沒有設定的講者

用講者 id 算一個穩定的雜湊，從六種類型（成年男低、成年男中、成年女、年長女、年長男、少年）挑一種，再把基頻、共振峰各微調 ±6%。同一個 id 每次都一樣、不同 id 幾乎不會一樣。講者資料標了 `formal` 的（系統、終端、看板、廣播）用機器類型。不會被唸出來的講者（標籤、紙本、終端畫面、控制箱，見 VOICE_SCRIPT_GUIDE §1）沒有聲音。

### 2.4 播放與混音

- 新的音量匯流排「說話聲」（設定的聲音分頁多一條，0 就是關），預設 0.6（量過：說話時最響的 50 毫秒比手槍射擊低約 7 dB、和腳步聲差不多）。通訊另走一條子匯流排：高通 350 Hz、低通 3200 Hz、1.2 kHz 附近微升、輕微失真，再疊一層很小聲的底噪與開關麥的「喀」聲。
- 響度：每個字的取樣在合成時把有聲部分對齊 RMS -24 dBFS，比音效的目標低，不壓過戰鬥；路人閒聊再低 6 dB。實際比較用錄音量（§6）。
- 合成：每個講者第一次開口前，在背景執行緒把 16 個「音節」算好（母音 a、e、i、o、u、ə 與子音起頭的組合、四種聲調輪廓），每個約 0.1 秒、單聲道 22050 Hz，一個講者約 70 KB；之後播放只改音高與音量，不再配置。同時說話的人最多兩個（兩個氣泡、或通訊加氣泡），各用自己的一組播放器，不互相蓋掉。
- 同步：聲音與文字由同一個時鐘推動（§4.2）。字出現時才響；標點、空白不響；聲音短於字距時不疊，長於字距時跳過一些字（量到每秒約 4～10 個音節，真人說話約 5～8；不是每個字都響）。
- 停：玩家按鍵讓整句出現、略過整段、暫停、過場被取消、氣泡的講者離開時，聲音在 20 毫秒內淡出（不爆音）。

## 3. 語氣資訊

### 3.1 欄位

| 欄位 | 值 | 給誰用 |
|---|---|---|
| 情緒 `emotion` | `neutral` 平靜、`warm` 溫和／開心、`tease` 調侃、`angry` 生氣、`sad` 難過、`afraid` 害怕、`surprised` 驚訝、`tense` 緊張、`tired` 疲倦、`cold` 冷淡 | 配音員；電子音調整音高與起伏 |
| 強度 `intensity` | 1 輕、2 中、3 強 | 同上 |
| 音量 `volume` | `whisper` 低語、`soft` 輕聲、`normal` 一般、`loud` 大聲、`shout` 喊 | 配音員；電子音的音量、氣聲；文字的顏色與節奏 |
| 速度 `pace` | `slow`、`normal`、`fast` | 配音員；文字與聲音的速度 |
| 句型 `contour` | `statement` 陳述、`question` 問句（句尾上揚）、`rhetorical` 反問（不上揚）、`exclaim` 感嘆、`trailing` 沒說完（……）、`cut` 被打斷（——） | 配音員；電子音的句尾 |
| 註 `note` | 一句演出提示（選填），例如「邊吃邊說」「忍著笑」 | 配音員 |

六個欄位，前五個是固定選項（資料檢查擋錯字），第六個是自由文字。

### 3.2 寫在哪裡

`tools/story/vo_tone/<章>.json`，鍵是音檔名（和配音清單同一個名字），值是欄位，外加一份當時的台詞 `text`：

```json
{
  "ch1_t_egret_1_01": {"text": "小鬼，今晚去碼頭倉庫…", "emotion": "tease", "intensity": 1, "volume": "normal", "pace": "fast", "contour": "statement", "note": "先虧人再交代正事"}
}
```

沒寫的欄位用推定值補。台詞改字之後 `text` 對不上，那一句列為「語氣待重看」（推定值暫代），不會默默套到別的話上。故事線之後接手填內容，欄位由這份文件定。

### 3.3 沒有標的時候怎麼推

依序套用，後面的覆蓋前面的：
1. 類型：戰鬥喊話 → `fast`、`loud`、`tense`；通訊 → `normal`。
2. 情境說明（`tools/story/vo_notes/`）的關鍵詞：急、趕、喘 → `fast`／`tense`；低聲、小聲、悄悄、耳語 → `soft`；喊、吼、大叫 → `shout`；笑、輕快、虧 → `warm`／`tease`；累、慢 → `tired`／`slow`；冷、淡 → `cold`；怕 → `afraid`。
3. 標點：句尾「？」→ `question`（「不是…嗎？」「還要…啊？」這類反問 → `rhetorical`）；句尾「！」→ `exclaim` 加音量一級；結尾「……」→ `trailing`；結尾「——」→ `cut`；句中「……」只加停頓。
4. 過場步驟已有的 `style`：`whisper` → `whisper`，`shout` → `shout`。

### 3.4 配音清單多的欄

`python tools/story/vo_script.py <章>` 的 tsv 在「台詞」前多六欄：情緒、強度、音量、速度、句型、註，再加一欄「語氣來源」：`標記`、`推定`、`待重看`。`--todo` 列出缺標記與待重看的句子。同一次執行也產生遊戲讀的 `data/voice/lines/<章>.json`（每一句的音檔名、三種語言的台詞、語氣），`--check` 一併檢查它是不是最新的。

序章與第一章每一句先標上（樣本）；其餘章節用推定值，待標清單在 tsv 與 `--todo`。

## 4. 文字出現

### 4.1 元件

- **介面裡的文字**（對話框、通訊框、過場對話框）：一個不綁外觀的文字元件，吃一句話與時鐘的進度，自己處理每個字的透明度與位移。字體、字級、顏色、框線都由外面（UI 線）的主題決定；只要把原本的文字節點換成它就有一樣的出現方式。
- **世界裡的文字**（氣泡、頭目提示的氣泡）：氣泡自己畫字，改成逐字畫（每個字的位置在排版時算好、存起來，每格只改透明度），不每格配置。

### 4.2 時鐘（聲音與文字共用）

一句話開始時算好每個字的出現時間（一次配置），之後每格只往前推：
- 基本速度：中文每秒 24 字、日文 30 字、英文 60 個字母（英文的字母數約是中文字數的 2.5 倍、日文假名多，讓同一句三種語言的總時間接近）。原本對話框是每秒 42 字、通訊 60 字的硬切打字機；新的速度略慢，但每個字有淡入、標點有停頓，整句讀起來的時間接近。
- 乘上：講者的 `rate`、語氣的速度（慢 ×0.75、快 ×1.35；喊 ×1.2、低語 ×0.8）、設定的文字速度（慢 ×0.7、一般 ×1、快 ×1.6、立即）。
- 停頓：逗號、頓號 0.12 秒；句號、問號、驚嘆號 0.28 秒；「……」0.4 秒；「——」0.2 秒。英文的「, 」「. 」同理。句末的標點不停（下一句由外面決定什麼時候開始）。
- 通訊：×1.15（遊戲進行中、要短）；氣泡：×1.3；戰鬥中的喊話：×1.7，停頓減半。
- 有真人語音時：整句的出現時間拉到音檔長度的 85%，各字的相對節奏不變。

### 4.3 強調與喊叫（克制）

不抖、不放大、不變色到刺眼：
- 喊：字出得快、柔邊變短（前緣幾乎是直接亮起），字色偏暖一點。
- 低語：字色偏暗、出得慢。
- 沒說完：「……」三點一點一點出。
- 被打斷：「——」出現後立刻停，聲音同時切掉。

### 4.4 操作

- 確認鍵、互動鍵、射擊、點擊：字還在出 → 剩下的字在 0.08 秒內一起淡入、聲音停；已經出完 → 下一句（和現在一樣）。
- 設定：「文字速度」（慢／一般／快／立即）、「說話聲」音量、原本的「減少介面動態」（開啟時字不升、不漸，只照節奏出現）。

## 5. 真人語音的替換

- 每一句的音檔名已經固定（配音清單的「音檔名」欄）。放檔的位置：`audio/vo/<語言>/<章>/<音檔名>.ogg`，例如 `audio/vo/zh/ch1_kasa/ch1_t_egret_1_01.ogg`。`.wav`、`.mp3` 也可以。
- 播放時先找目前語言的資料夾，沒有就找 `zh`（配音以中文為主；日文英文介面照樣播中文配音、顯示該語言的字）。找到就播音檔，文字的出現時間跟著音檔長度；沒有就用電子音。
- 放進去之後開一次 Godot 編輯器（或跑一次 `--import`）讓它匯入，下次執行就生效，不用改程式或資料。
- 音檔建議：單聲道或立體聲皆可，44.1 或 48 kHz，前後靜音不超過 0.15 秒，響度約 -20 LUFS（遊戲裡再由「說話聲」音量控制）。通訊的句子不用自己加濾波，遊戲會加。

## 6. 驗收與自動檢查

- 聲音實驗室的情境「角色說話」：主要角色各說兩三句不同語氣的話，自動輪播；另有每個角色的基頻、音域、速度數字與頻譜圖，確認兩兩分得開（這台機器不能替人聽，聽感由使用者確認）。
- 文字出現：對話框、通訊框、氣泡各一組修前修後連拍，中日英各一句長句。
- 真人語音：放一個假的音檔，確認那一句改播音檔、其他句照舊；拿掉後恢復。
- 自動檢查：每個有台詞的角色都拿得到聲音設定；語氣欄位的值合法；略過時聲音停；資料缺或錯時記錄錯誤並退回預設；遊戲裡算出來的音檔名和配音清單一致。
- 效能：合成在背景執行緒；播放與文字每格不配置新物件；影格時間修前修後各量一次寫在票上。

## 7. 和其他線的介面

- **UI 線**：對話框、通訊框、過場對話框裡顯示台詞的文字節點換成本線的文字元件（RichTextLabel 的子類別，主題照常套用）。外觀、版面、框的進出場動態歸 UI 線；字的出現歸本線。
- **故事線**：語氣標記寫在 `tools/story/vo_tone/<章>.json`（§3.2）；改台詞後跑 `vo_script.py` 會列出待重看的句子。
- **音效線**：本線不動 `slots.json`、`sound_bank.json`；說話聲全部是程式合成，新增的只有「說話聲」與「說話聲・通訊」兩條匯流排。

## 8. 出處

- Celeste 的對白聲音：[TheGamer：Celeste 音效設計師解說對白音](https://www.thegamer.com/celeste-sound-designer-reveals-how-the-games-dialogue-audio-was-created/)、[Shacknews](https://shacknews.com/article/125697/devs-share-insight-into-celestes-dialogue-design-process)、[Kevin Regamey 的說明串](https://threadreaderapp.com/thread/1416483583053602816.html)
- Animalese：[Nookipedia](https://nookipedia.com/wiki/Silence)、[animalese.js](https://github.com/Acedio/animalese.js)、[Springbound 開發日誌：讓小動物說話](https://brycetown.substack.com/p/springbound-devlog-4-making-critters-talk)
- Undertale：[The mechanics of Undertale dialogues](https://thesolarprincess.github.io/blog/en/undertaledialogue.html)、[RPG Maker MZ Dialogue Bleep](https://winterbitestudios.itch.io/plugin-rpg-maker-mz-dialogue-bleep)、[Bug Fables 內部文件：bleep](https://aldelaro5.github.io/Bug-Fables-Internal-Docs/SetText/bleep)
- Banjo-Kazooie：[The Cutting Room Floor](https://tcrf.net/Prerelease:Banjo-Kazooie/Banjo_Kazoo)、[TV Tropes：Banjospeak](https://www.tvtropes.org/pmwiki/pmwiki.php/Main/Banjospeak)
- 逆轉裁判：[MoeGamer：How Ace Attorney does so much with so little](https://moegamer.net/2024/02/18/how-ace-attorney-does-so-much-with-so-little/)
- Night in the Woods：[Thumbsticks：GDC 18 Night in the Woods 的音效設計](https://www.thumbsticks.com/gdc-18-sound-design-night-in-the-woods/)
- 聲道長度與共振峰：[Vorperian & Kent 2019：4～20 歲男女的角母音](https://www2.waisman.wisc.edu/vocal/docs/pubs/2019-Vorperian-Kent-et-al-Corner-vowels-in-male-female-4-20y.pdf)、[PMC2824129](https://pmc.ncbi.nlm.nih.gov/articles/PMC2824129)、[PMC6002811](https://pmc.ncbi.nlm.nih.gov/articles/PMC6002811)
- 語速：[Scientific American：Fast Talkers（Pellegrino 等人）](https://www.scientificamerican.com/article/fast-talkers/)、[Wikipedia：Speech tempo](https://Www.wikipedia.org/wiki/Speech_tempo)
- 字幕閱讀速度：[Netflix 繁體中文字幕規範（成人每秒 9 字）](https://backlothelp.netflix.com/hc/en-us/articles/215994807)
- 通訊濾波：[Production Expert：phone futzing](https://www.pro-tools-expert.com/production-expert-1/the-secret-to-great-phone-futzing)、[GameDev.net：radio chatter](https://gamedev.net/forums/topic/664139-radio-chatter-and-computer-voices/5201270/)
- 響度：[Audiokinetic：遊戲的響度處理](https://blog.audiokinetic.com/loudness-processing-best-practice-chapter-3-scalable-loudness-processing-for-games/)、[MCV：Crytek 談遊戲響度與聽覺疲勞](https://mcvuk.com/development-news/audio-loudness-for-gaming-the-battle-against-ear-fatigue)
- 聽覺疲勞與關閉選項：[PC Gamer 論壇：audio fatigue](https://forums.pcgamer.com/threads/have-you-experienced-audio-fatigue-from-sounds-in-a-game.146979/)
- 無障礙：[Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/?p=21)、[Xbox Accessibility Guidelines](https://learn.microsoft.com/en-us/gaming/accessibility/guidelines)、[Unity：Accessibility basics](https://unity.com/blog/video-game-accessibility-basics)
- 逐字淡入：[Godot 論壇：RichTextLabel 逐字淡入](https://forum.godotengine.org/t/fade-in-alpha-of-each-individual-letter-successively-in-a-richtextlabel/11032)、[Apple Motion：Type On 的 Fade In](https://help.apple.com/motion/mac/5.2/en.lproj/motn1607c947.html)
