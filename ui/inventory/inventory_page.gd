@abstract
class_name InventoryPage
extends Control
## 背包分頁的基底：標題、分頁 tooltip、重新整理、方向鍵導覽、確認。
## 新增分頁只要繼承它（或 CardListPage）並在 InventoryScreen 的分頁清單加一行。

## 目前選取（或滑鼠指到）的項目的一句說明；背包畫面底部說明列顯示它。
signal hint_changed(text: String)
## 這一頁要在底部按鍵列多加的項目改變了（例如詳情說明超出面板，要提示可以捲動）。
signal legend_changed

const Labels := preload("res://ui/inventory/inventory_labels.gd")

var context: InventoryContext


func bind(p_context: InventoryContext) -> void:
	context = p_context


@abstract func tab_title() -> String


## 滑鼠移到分頁標籤上顯示的一句說明。
@abstract func tab_tooltip() -> String


## 這一頁有沒有東西可以看；還沒有就不出現在分類裡（功能開放表的 page）。
func is_open() -> bool:
	return true


## 這一頁自己用整個畫面（錢、說明都自己放）。
func full_screen() -> bool:
	return false


## 分頁標籤是否要顯示提醒點（例如有新取得的道具）。
func tab_has_alert() -> bool:
	return false


## 重新讀取遊戲資料並更新畫面（開啟背包、切到此分頁、執行動作後呼叫）。
@abstract func refresh() -> void


## 切到此分頁。animate = false 用於開啟背包時（整個畫面已有開啟動畫）。
func page_shown(_animate: bool) -> void:
	refresh()


## 離開此分頁或關閉背包。
func page_hidden() -> void:
	pass


## 方向鍵：x 左右、y 上下。
func navigate(_direction: Vector2i) -> void:
	pass


## Enter／手把確認。
func activate() -> void:
	pass


## 目前選到的那一列（選取底跟著它走）；沒有清單的頁是 null。
func selected_control() -> Control:
	return null


## 目前選取項目的一句說明（沒有則為空字串）。
func current_hint() -> String:
	return ""


## 底部按鍵列「確認」那一項（KeyLegend 範本寫法）：null 表示用預設的「確認」，空字串表示這一頁按確認不會做事。
func confirm_item() -> Variant:
	return null


## 這一頁自己的按鍵（在換頁、關閉之前先問）；用掉就回傳 true。
func handle_key(_event: InputEvent) -> bool:
	return false


## 整列按鍵說明換成這一頁自己的（空字串＝用畫面共用的那一列）。
func legend_override() -> String:
	return ""


## 底部按鍵列要多加的項目（KeyLegend 範本寫法；沒有則為空字串）。
func legend_extra() -> String:
	return ""


## A nested page view consumes Back before the whole inventory closes.
func handle_back() -> bool:
	return false
