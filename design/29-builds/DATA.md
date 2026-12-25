# 零件的資料格式（2026-12-25）

[設計](DESIGN.md)的第 1～6、9 節怎麼存、怎麼算。名字和說明的三語文字在 [TEXT.md](TEXT.md)。選單只需要看第 1、4、5 節。

## 1. 一個零件一個檔案

`data/parts/<武器 id>/<零件 id>.tres`，加零件只加檔案，不改程式。

| 欄位 | 內容 |
|---|---|
| `id` | 全遊戲不重複，開頭是武器：`spread_dragon` |
| `owner` | 裝在哪把武器上：`spread`。身上的之後寫 `body` |
| `slot` | 槍 `muzzle` `action` `magazine` `stock`；近戰 `blade` `core` `grip` |
| `display_name`、`good`、`bad` | 名字、好處一句、代價一句（各有英日文） |
| `school` | `burn` 燒帳、`shock` 斷電、`dismantle` 拆解、`brawl` 貼身、`dark` 摸黑、`credit` 賒命，或空白 |
| `rarity` | 0 二手、1 原廠、2 軍規、3 孤品；等級上限 2、3、4、5 |
| `levels` | 一級一筆，第一筆是裝上去就有的樣子 |
| `stock` | 槍本來就有的：不用買，那個位置空著就是它，升了級才記進存檔 |
| `sold` | 店裡買不買得到；孤品是 `false`，只能撿 |
| `improves` | 是哪個零件的改良版；拿到時舊的收走、投資全退 |
| `replaces_upgrade`、`replaces_price` | 舊存檔的哪一項改裝換成它，當初付多少 |

每一級（`levels` 的一筆）寫的是**到這一級時的完整樣子**，不是加多少：

| 欄位 | 內容 |
|---|---|
| `credits`、`scrap`、`factory` | 到這一級要付的錢、舊零件、原廠件；第一級就是買價 |
| `note` | 這一級看得見的那件事，一句（有英日文） |
| `stats` | 改哪些數字，見第 2 節 |
| `status` | 打中會沾上什麼（燒、電），見第 3 節 |
| `charged` | 槍機才有：按住再放開的那一發 |

### 例子：龍息口

```
id = "spread_dragon"   owner = "spread"   slot = "muzzle"   school = "burn"   rarity = 1（原廠，上限 3 級）
display_name = "龍息口"
good = "鐵砂著火，打中的人會燒三秒"
bad  = "飛遠了就熄，下雨時燒得短"
levels:
  1  180 元                    打中的人會著火                     status: burn 3 秒、共 3 點傷害、離槍口 120 像素內有效
  2  120 元、舊零件 4          著火的人會停下來拍火                同上，拍火 0.7 秒
  3  200 元、舊零件 8          盾擋得住鐵砂，擋不住火              同上，被盾擋下時也點得著，時間一半
```

## 2. 數字怎麼加

`stats` 只認這幾個名字，寫錯會說是哪個檔案的哪一級：

| 名字 | 單位 | 合計上限 |
|---|---|---|
| `damage` | 比例（0.1＝多一成） | +0.35，彈丸數增加也算在裡面 |
| `fire_rate` | 比例 | +0.20 |
| `pellets`、`magazine` | 幾顆、幾發 | — |
| `reload`、`spread`、`range` | 比例 | — |
| `wear` | 打中的部位多壞幾倍（1＝快一倍），不影響傷害 | — |

同一欄也寫零件給的本事，用到的地方自己問有沒有：

| 名字 | 意思 |
|---|---|
| `air_push`、`air_kicks` | 空中開槍把自己往後推多快、落地前幾次 |
| `dump_push` | 連放時站著每一發被推多快 |
| `air_brake` | 往下開槍先止住掉落 |
| `ground_push`、`back_blast` | 站著開槍退多快、把背後的人推多快 |
| `quick_draw` | 換到這把不用等上一把的間隔；自己上一發的間隔照算 |
| `dash_reload` | 滑步不中斷換彈 |
| `shell_reload` | 換彈中斷時，已經裝進去的算數 |
| `charge_walk` | 蓄力時走路不變慢 |

- 所有零件先加總、再套一次在原本的武器上，不相乘。順序不影響結果。
- 套用時子彈和重招都另外複製一份，原本的資料不動。重招吃得到傷害、散開、射程；彈匣與換彈本來就共用。

## 3. 燒和電（共用）

槍、近戰、身上的改裝都用同一份：種類、幾秒、總傷害、多遠內有效、停下來幾秒、被盾擋下還剩幾成。

- 電只停得住機器；人只看得到一下電花，站在雨裡而且零件有寫才停得住。電可以跳到旁邊另一台機器，跳過去的不再往下跳。
- 同一種再沾一次只把時間補滿，不會疊傷害。
- 在雨裡沒有遮蔽時，火燒掉的時間是三倍快；機器只燒四成的時間。
- 停下來的效果對同一個人連續用會減半再減半，六秒沒再發生就恢復。頭目不會停。

## 4. 存檔

跟著成長進度存，沒有碰過零件的存檔不會多出這一格：

```
"parts": {
  "scrap": 6, "factory": 0,
  "owned":  { "spread_dragon": [[180,0,0],[120,4,0]] },
  "fitted": { "spread": { "muzzle": "spread_dragon" } },
  "setups": [ {"name": "雨天", "fitted": {…}}, {}, {}, {}, {} ]
}
```

- `owned` 記**每一級真的付了多少**（錢、舊零件、原廠件）。等級就是有幾筆，不另外存，所以等級和付過的錢不可能對不上。撿到的零件第一筆是三個 0。
- 配置只記裝了哪幾個。
- 錢、材料、等級都改完才通知，同一次寫進檔案。
- 讀到不認識的零件：把付過的退回去、記一行警告，不丟掉整份存檔。
- 舊改裝：有對應零件的換成一級零件並裝上，付過的錢照記；四個位置都有零件的武器才會把沒有對應的改裝全額退錢。退錢會超過上限時先不動，舊改裝照常有效，下次讀檔再試。

## 5. 選單要用的

讀：

| 要什麼 | 怎麼問 |
|---|---|
| 這個位置有哪些零件 | `PartCatalog.for_slot(武器 id, 位置)`、`PartCatalog.find(id)`、`PartCatalog.slots_of(武器)` |
| 有沒有、幾級、付過多少 | `Progression.parts.owns(id)`、`.level(id)`、`.paid(id)`（錢、舊零件、原廠件） |
| 材料 | `Progression.parts.scrap`、`.factory` |
| 現在裝哪個 | `Progression.parts.fitted(武器 id, 位置)`，空的＝原本的 |
| 裝上去會變怎樣 | `PartShop.preview(武器, 零件 id)` 回傳換好的武器，和現在的比 |
| 配置 | `Progression.parts.setup(i)`、`.setup_gaps(i)`（少了哪幾個零件） |

做（都回傳有沒有成功；`…_block` 先問為什麼不行，用來灰掉並說原因）：

| 動作 | 函式 | 可能的原因 |
|---|---|---|
| 買 | `PartShop.buy(id)` | 已經有、錢不夠 |
| 升一級 | `PartShop.upgrade(id)` | 沒有、到頂、錢或材料不夠 |
| 退到一級 | `PartShop.refund(id)` | 沒有可退的、錢會超過上限 |
| 整個退掉（買來的才行） | `PartShop.give_back(id)` | 撿來的、錢會超過上限 |
| 換上、拆下 | `PartShop.fit(武器 id, 位置, id 或空白)` | 沒有這個零件 |
| 配置 | `PartShop.save_setup(i)`、`.use_setup(i)`、`.rename_setup(i, 名字)` | 空的 |

- 任何改變都會發出 `Progression.upgrades_changed`（錢變了另外有 `credits_changed`），收到就重畫。
- 能不能現在換：`PartShop.swap_block(player)`，空的＝可以，否則是 `fight`、`boss`、`locked`、`scene`。`fit` 和 `use_setup` 自己不查，由按鍵那一端先問。
- 買、升、退只在店裡：由選單知道自己是不是從店裡的桌子打開。

## 6. 槍的圖

能換零件的槍都從一張高解析的側面圖做出來，手上、選單、地上、武器欄用的是同一把。

- 原圖放 `art_src/weapons/modular_guns/source/`，座標寫在同資料夾的 `guns.json`（都是原圖像素）：前手握把 `grip`、護木 `foregrip`、槍口 `muzzle`、彈孔 `port`、燈 `lamp`、會滑動的護木 `pump`；`round` 是手上那顆重彈畫多長（世界像素）。
- 零件寫在 `parts`，名字就是零件 id：和原圖對齊的圖、換掉哪一塊 `region`；會改變長度的寫新的 `muzzle`，子彈和火光就從那裡出來。`hot` 是開槍後發紅的那一段，`sparks` 是電在上下兩緣之間跳的那一段，沒有就不寫。會和別的零件碰在一起的加 `"over": true`（疊上去，不整塊蓋掉）。會來回動的一塊加 `slide`：切哪一塊 `rect`、頭和簧的分界 `split`、走多遠 `travel`（往前是正的）、多久 `time`；`behind` 是移開後露出的顏色，露出背景就寫 null；`locks` 是蓄力時卡在後面，`shine` 把洞裡的鐵提亮。
- `python art_src/weapons/modular_guns/build.py [槍的 id]` 一次產生所有圖，並把接點寫回 `art/weapons/weapons.json`。暗的地方看不清楚就調 `highlight`（只加亮邊，不是整把調亮）；冷光下鏽色變灰就調 `rust`。
- 遊戲裡由 `GunArt` 把裝上的零件貼到槍身。選單要畫裝好零件的槍：`GunArt.dressed(visual_id, GunArt.worn(武器))`，`body` 是槍身（不含護木），護木在 `pump`，會動的那幾塊在 `slides`。
- 看成果：`--scenario=gun_look --gun=<武器 id>`，每個零件、換彈、打光、蹲著各裁一格。
- 換掉的舊圖留在 `art_src/weapons/modular_guns/before/`。
