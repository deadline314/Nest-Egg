# 過場演員的受光（NE-503）

## 問題

過場舞台是一張手繪的背景圖，演員是骨架角色。舞台沒有登記光的時候，演員是全白、沒有方向的光：夜裡的屋頂、昏黃的當舖、暗綠的廚房，演員一律像白天的棚拍貼上去。2026-12-01 盤點時 38 個舞台沒有一個登記了光。

## 依據

- Broken Age（Double Fine，Oliver Franzke，GDC Europe「Broken Age's Approach to Scalability」與其部落格「Dynamic 2D Character Lighting」）：角色受光要能對應到背景畫裡已經畫好的光，每個區域各自設參數；環境光讓角色「在世界裡」而不是浮在上面。<https://gamedeveloper.com/programming/dynamic-2d-character-lighting>
- 2D 打光的兩個基本手段是環境光與邊緣（輪廓）光；角色走進陰影或有色光裡時受光要跟著變，否則看起來不屬於那裡（Packt，Unity 2D 遊戲開發的 Dynamic 2D lighting 一節）。<https://subscription.packtpub.com/book/game_development/9781783981144/8/ch08lvl1sec56/dynamic-2d-lighting>
- Kentucky Route Zero（Cardboard Computer，GDC 2014「Scenography of Kentucky Route Zero」）：把舞台燈光當成場景設計的一部分，鏡頭常固定或跟著佈景走，光與佈景一起設計。<https://gdcvault.com/play/1020596/contactUs>
- Pentiment（Obsidian，美術總監 Hannah Kennedy）：2D 讓每一場的構圖與景深可以精確控制，但景深不能讓空間讀起來混亂。<https://gamedeveloper.com/art/deep-dive-the-art-of-pentiment>

## 規則

1. 有演員登場的舞台都要在 `data/cutscene/stage_lighting.json` 登記：
   - `ambient`：演員身上的環境光，取演員站的那一帶背景的色相，亮度依場景（夜景約 0.5、室內暖光約 0.55、白天亮室 0.8～0.9）。背景圖本身不受影響。
   - `source`：畫裡的主光源在哪、什麼顏色、是什麼（燈泡、窗、路燈、天光）。從立繪量，不是猜。
   - `lights`：一盞 `role: key` 的主光，放在 source 的位置、用 source 的顏色；需要時加 `rim`（門窗透進來的有色光、霓虹）與 `practical`（畫面裡看得到的近處燈，例如燈籠）。單盞亮度上限照角色受光上限（0.5）。
2. 主光的方向（從演員站的位置看）和 source 差不超過 35 度、顏色（去掉亮度後）差不超過 0.18；過場檢查會抓。
3. 舞台檔自己寫了 `ambient`／`lights` 時以舞台檔為準；其餘一律寫在光照表，產生器重寫舞台檔不會蓋掉。
4. 臉要讀得到：過場是看表演的，環境光不壓到讓臉糊掉；寧可環境光高一點、靠主光的方向與顏色帶出氣氛。
5. 白頭髮不能被亮背景吃掉、不能過曝：亮的舞台把演員的環境光壓到比背後亮處暗一階（NE-251）。改完跑 `tools/ne251_wake_probe.tscn -- --mode=sweep`，純白 ≤ 2%、糊掉 ≤ 5%。凜的霓虹是自發光，不受環境光壓暗，會保留。
6. 接地陰影由演員自己畫（腳底的壓扁橢圓），不用另外加。

## 檢查

- 過場檢查（`CutsceneChecker`）：演員第一次站上某個舞台時，舞台沒有環境光、沒有主光、主光和 source 方向或顏色對不上，都會指出是哪一段、哪一步。
- 過場測試（`CutsceneSuite`）：光照表每一筆都有效且一致；把當舖的主光搬到另一側、換成藍色、拿掉環境光，各自會被抓到。
- 畫面：`tools/screenshot.tscn --scenario=presentation_audit --part=audit21@<計畫>` 實拍；曝光用上面的 sweep。
