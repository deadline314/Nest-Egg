# 在雲端截圖與錄影

沒有顯示卡的 Linux 機器（Ubuntu 24.04）也能拍 Forward+ 的真實畫面，泛光與光影都在。畫面由處理器算，所以慢，但不用排使用者電腦的顯示卡。

## 開始

```bash
tools/cloud/setup.sh
```

重跑會略過做過的步驟。Godot 是官方 4.7.2，核對 SHA-256；下載不到才照 CI 從原始碼建。匯入時補出來的 `.uid`、`.import` 只在這份複本裡忽略，不會混進提交。

## 拍

```bash
tools/cloud/shot.sh /tmp/shots --scenario=place:ch1_street:40
```

```bash
tools/cloud/shot.sh /tmp/shots --movie --seconds=5 --scene=res://tools/scene_tour.tscn --level=ch1_street --show-player
```

```bash
tools/cloud/shot.sh /tmp/shots --scene=res://tools/scene_tour.tscn --level=ch1_street --player --shots-only
```

- 第一個是一張圖，第二個錄成 mp4，第三個把整張關卡逐格拍完。
- 其他參數原封不動交給場景，用法看 `tools/screenshot.gd`、`tools/scene_tour.gd` 開頭的說明。
- 沒有跑在 `Forward+ … llvmpipe` 上會直接失敗，不會交出錯的畫面。
- 遊戲時間固定每格 1/60 秒，畫得慢也不會讓淡入、雨或等待跑掉；錄出來的影片是正常速度。
- 每一支有自己的虛擬螢幕與存檔資料夾，可以同時跑。

## 要多久

2026-12-24，4 核心、16 GB 記憶體的雲端機器：

| 項目 | 時間 |
|---|---|
| 安裝套件與 Godot | 10 秒 |
| 第一次匯入 | 91 秒 |
| 一張圖（`screenshot.tscn`） | 20～28 秒 |
| 巡覽（`scene_tour.tscn --player --shots-only`） | 開場約 10 秒，之後每張約 1.5 秒 |
| 5 秒影片（300 格） | 86 秒 |
| 第一到第六章全部拍一輪（61 關、848 張，同時 4 支） | 24 分鐘 |

同時跑幾支（每支都是開關卡、拍兩張）：

| 同時跑 | 全部做完 | 平均一支 |
|---|---|---|
| 1 | 21 秒 | 21 秒 |
| 3 | 46 秒 | 15 秒 |
| **4** | 53 秒 | **13 秒** |
| 6 | 97 秒 | 16 秒 |

**同時 4 支最划算**（等於核心數），一支約用 1.5 GB 記憶體。同一關要拍很多張時，用一支巡覽一次拍完，比開很多支快得多。

## 空間不夠時

`tools/cloud/setup.sh --sparse` 把附件、票據圖與美術原稿從工作目錄拿掉，省約 3 GB。之後要提交 `pm/*/images/` 裡的新圖，用 `git add --sparse <檔案>`。
