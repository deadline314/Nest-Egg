# 南（棘的母親，thorn_mother）立繪來源

定稿（2026-12-25 同意）：`adopted_rgba.png` = `design_s25702.png` 加上 `compose.py` 的兩處小修補（手肘輪廓的缺口、鈕扣上像字的刻痕）。

重跑（Qwen Image 2.1，原生 RGBA，832×1216）：

```
D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn_mother/01_design/generate.py 25701
D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn_mother/01_design/generate.py 25702 25701
D:/ComfyUI/.venv/Scripts/python.exe art_src/characters/thorn_mother/01_design/compose.py
```

| 種子 | 結果 | 原因 |
|---|---|---|
| 25701 | 改 | 人對了，但短髮加皺眉看起來像老先生 |
| 25702 | 候選 | 以 25701 為參考圖的編輯：頭髮到下巴、夾在耳後，眉頭鬆開；其餘沒有動 |

## 為什麼是這個樣子

- **名字「南」**（日文 南（みなみ）、英文 Nan）：《詩經·凱風》「凱風自南，吹彼棘心」，把棘養大的是南邊來的風。港區人用單字名；英文 nan 本來就是奶奶。
- **臉**：和棘同一張臉（長臉、鼻梁有節、眼袋、平直的嘴），一眼看得出是母子。
- **體格**：在碼頭扛了四十年魚箱，高、骨架大，住進病房以後瘦下來。不駝背、不綁髮髻，和阿婆分得開。
- **毛線外套**：和棘領口露出的毛線同一種，兩件都是她織的。她的手肘用棘制服的藍色補，棘的手肘用棕色補。
- **病房的東西**：灰綠色病房褲、空白的手環、太陽穴上一片錨椅的貼片。
- **襪子**：腳跟補過，接她說的「你那雙襪子我補好了」。
