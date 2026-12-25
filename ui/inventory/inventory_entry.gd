class_name InventoryEntry
extends RefCounted
## 背包清單中的一個項目（武器、消耗品、劇情道具共用的顯示資料）。
## 各分頁把遊戲資料轉成 InventoryEntry，清單與詳情只認這個格式，新增分頁不必改版面程式。

var id: StringName = &""
var title := ""
## 這一列右邊的一句（價格、持有數）；有 amount 時不顯示。
var subtitle := ""
## 這一列右邊的大數字與旁邊的小數字（武器的彈匣與備彈）。
var amount := ""
var amount_side := ""
var icon: Texture2D
## 詳情用的大圖叫什麼名字（art/items/icons/<名字>_hd.png）；選到這一項才載入，換走就放掉。沒有這張圖就用 icon 放大整數倍。
var detail_key := ""
## 名稱旁的短字（NEW、手上），空字串不顯示。
var badge := ""
## 沒有內容的項目（空欄位、數量 0）：整列變暗。
var dimmed := false
## 一句重點說明：這一列的 tooltip 與畫面底部說明列都用這句。
var hint := ""
var detail_tag := ""
## 每一行是「名稱　數值」；詳情把數字放大、單位縮小。
var detail_stats: PackedStringArray = []
var detail_body := ""
## 確認鍵的動詞；空字串代表沒有可執行的動作。
var action_label := ""
var action_enabled := true
var action_hint := ""
