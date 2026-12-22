class_name SoundLab
extends Node
## 音效實驗室（NE-162，NE-576 改版）：逐一聽遊戲裡每個位置的聲音，和舊的比，換掉或標記，並和位置清單文件（design/16-audio/PLACEMENTS.md）雙向連動。
## 開啟：godot --path . res://tools/sound_lab/sound_lab.tscn，或 F5 開發工具選單（主選單與遊戲流程都不會進來；匯出時排除 tools/）。
## 上方是分頁、進度與「套用到遊戲」，右側是遊戲真實畫面的舞台（只有聲音與情境兩頁用得到，其他頁自動收起），下方是最近的結果與按鍵。
## 分頁：聲音（主流程）、情境（所有畫面情境）、試玩（用遊戲裡真正的角色、武器、材質、地面查表播放）、
## 音樂與環境音（曲目、狀態、迴圈接縫、交叉淡化）、混音（匯流排音量、音量表、發聲數、缺檔）、角色說話。
## 有素材沒有預聽檔時，下方的「產生預聽檔」用本機的原始素材在背景補齊（PreviewToolRunner）。

const SYNTH_PREFIX := "程式合成："
const SYNC_INTERVAL := 1.0
## 音樂預聽檔只有原曲的前幾秒（tools/audio/build_candidates.py 的 MUSIC_MAX）。
const MUSIC_PREVIEW_SECONDS := 60.0
## Freesound 預聽 mp3 的檔名是「聲音編號_使用者編號-hq.mp3」。
var FREESOUND_FILE := RegEx.create_from_string("^\\d+_\\d+-[hl]q\\.mp3$")
## 左邊工作區佔整個視窗寬度的預設比例。
const MAIN_SPLIT_DEFAULT := 0.66

const PREVIEW_HINT := "按下方的「產生預聽檔」。"
const PREVIEW_BUTTON := "產生預聽檔"

var catalog := AudioCatalog.new()
var doc := PlacementDoc.new()
var audition := AuditionPlayer.new()
## 位置清單文件的路徑（測試時指到複本，不動真正的文件）。
var doc_path := PlacementDoc.PATH
## 各分隔比例的存檔路徑（測試時指到暫存檔，不動使用者的設定）。
var layout_path := SoundLabLayout.DEFAULT_PATH
var layout: SoundLabLayout
## 聽音紀錄（標記與備註）的存檔路徑（測試時指到暫存檔）。
var review_path := SoundLabReviewLog.DEFAULT_PATH
var review: SoundLabReviewLog
## 換掉之前的聲音（新舊對照用）。
var old_sounds: SoundLabOldSounds
## 要不要建立右側的畫面舞台（測試其他分頁時關掉，省去建關卡的時間）。
var stage_enabled := true
var dock: SoundLabStageDock
var slots_tab: SoundLabSlotsTab
var scenes_tab: SoundLabScenesTab
var live_tab: SoundLabLiveTab
var music_tab: SoundLabMusicTab
var mixer_tab: SoundLabMixerTab
var voice_tab: SoundLabVoiceTab
## 擷取片段介面（NE-180）；沒開著時是 null。擷取工具的呼叫包裝，測試時換成假的。
var clip_editor: SoundLabClipEditor
var clip_runner := ClipToolRunner.new()
## 「套用到遊戲」面板（NE-186）；沒開著時是 null。套用工具的呼叫包裝，測試時換成假的。
var apply_panel: SoundLabApplyPanel
var apply_runner := ApplyToolRunner.new()
## 補預聽檔的背景工具，測試時換成假的；_preview_job 是正在跑的程序編號，-1 代表沒有。
var preview_runner := PreviewToolRunner.new()
var _preview_job := -1
var _preview_button: Button
var tabs: TabContainer
var status_label: Label
var _tab_bar: TabBar
var _progress: Label
var _apply_button: Button
var _legend: Control
var _stage_toggle: CheckBox
var _stage_wanted := true
var _pages: Array = []
var _sync_left := SYNC_INTERVAL
var _theme: Theme
var _scale_mode_before := Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
var _changed_scale_mode := false


func _ready() -> void:
	# 舞台裡的暫停選單、過場會暫停整棵樹；實驗室的介面與舞台要照常動。
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 單獨開啟時用視窗的實際解析度（遊戲本身是 640×360 放大），文字才讀得清楚；測試裡不動共用的視窗。
	if get_tree().current_scene == self:
		_scale_mode_before = get_window().content_scale_mode
		_changed_scale_mode = true
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	layout = SoundLabLayout.new(layout_path)
	catalog.load_all()
	doc.load_doc(doc_path)
	audition.setup(catalog)
	add_child(audition)
	review = SoundLabReviewLog.new(review_path)
	old_sounds = SoundLabOldSounds.new()
	_theme = SoundLabTheme.build()
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	back.color = UiStyle.color(&"panel")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(back)
	var margin := MarginContainer.new()
	margin.theme = _theme
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: StringName in [&"margin_left", &"margin_right"]:
		margin.add_theme_constant_override(side, 16)
	margin.add_theme_constant_override(&"margin_top", 10)
	margin.add_theme_constant_override(&"margin_bottom", 8)
	layer.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 8)
	margin.add_child(root)
	_build_header(root)
	var split := SoundLabRatioSplit.new()
	split.setup(layout, "stage_column", MAIN_SPLIT_DEFAULT, "拖動調整畫面舞台的寬度")
	root.add_child(split)
	tabs = TabContainer.new()
	tabs.tabs_visible = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(tabs)
	if stage_enabled:
		dock = SoundLabStageDock.new(self)
		dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.add_child(dock)
	_build_footer(root)
	slots_tab = SoundLabSlotsTab.new(self)
	scenes_tab = SoundLabScenesTab.new(self)
	live_tab = SoundLabLiveTab.new(self)
	music_tab = SoundLabMusicTab.new(self)
	mixer_tab = SoundLabMixerTab.new(self)
	voice_tab = SoundLabVoiceTab.new(self)
	_pages = [["聲音", slots_tab], ["情境", scenes_tab], ["試玩", live_tab], ["音樂與環境音", music_tab], ["混音", mixer_tab], ["角色說話", voice_tab]]
	for entry: Array in _pages:
		(entry[1] as Control).name = entry[0]
		tabs.add_child(entry[1])
		_tab_bar.add_tab(entry[0])
	_tab_bar.tab_changed.connect(func(index: int) -> void: tabs.current_tab = index)
	tabs.tab_changed.connect(_on_page_changed)
	_on_page_changed(0)
	update_progress()
	if not catalog.is_loaded():
		notify("找不到素材目錄。執行 python tools/audio/build_catalog.py 與 build_slots.py。")
	else:
		notify("%d 個位置，%d 個素材" % [catalog.slots.size(), catalog.assets.size()])


## 標題、分頁、聽音進度，以及這個視窗唯一的主要動作「套用到遊戲」。
func _build_header(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 18)
	parent.add_child(row)
	row.add_child(SoundLabTheme.heading("音效實驗室"))
	_tab_bar = TabBar.new()
	_tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_tab_bar.focus_mode = Control.FOCUS_NONE
	row.add_child(_tab_bar)
	_progress = SoundLabTheme.label("", SoundLabTheme.muted(), SoundLabTheme.SMALL)
	_progress.mouse_filter = Control.MOUSE_FILTER_STOP
	_progress.tooltip_text = "聽過的位置數，以及標成要再換的位置數"
	row.add_child(_progress)
	_apply_button = SoundLabTheme.button("套用到遊戲", func() -> void: open_apply_panel(), "列出挑好的素材，確認後換進遊戲", SoundLabTheme.PRIMARY)
	_apply_button.focus_mode = Control.FOCUS_NONE
	row.add_child(_apply_button)


func _build_footer(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 18)
	parent.add_child(row)
	status_label = SoundLabTheme.label("", SoundLabTheme.ink(), SoundLabTheme.SMALL)
	status_label.mouse_filter = Control.MOUSE_FILTER_STOP
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(status_label)
	_preview_button = SoundLabTheme.button(PREVIEW_BUTTON, build_previews, "用本機的原始素材補齊試聽用的檔案")
	_preview_button.focus_mode = Control.FOCUS_NONE
	_preview_button.visible = catalog.split_by_preview(catalog.assets.keys())["hidden"] > 0
	row.add_child(_preview_button)
	_legend = SoundLabTheme.legend(SoundLabSlotsTab.LEGEND)
	row.add_child(_legend)
	if stage_enabled:
		var show_stage := CheckBox.new()
		_stage_toggle = show_stage
		show_stage.text = "畫面"
		show_stage.button_pressed = true
		show_stage.focus_mode = Control.FOCUS_NONE
		show_stage.tooltip_text = "顯示或隱藏右邊的遊戲畫面"
		show_stage.toggled.connect(func(on: bool) -> void:
			_stage_wanted = on
			_show_stage_if_used())
		row.add_child(show_stage)


func _on_page_changed(index: int) -> void:
	if _tab_bar.current_tab != index:
		_tab_bar.current_tab = index
	_legend.visible = index == 0
	if slots_tab.deck != null:
		slots_tab.deck.stop()
	_show_stage_if_used()


## 畫面舞台只給聲音與情境兩頁用；其他頁收起來，讓內容用滿寬度。
func _show_stage_if_used() -> void:
	if dock != null and dock.stage != null:
		dock.set_shown(_stage_wanted and tabs.current_tab < 2)
		_stage_toggle.visible = tabs.current_tab < 2


## 上方的進度：聽過幾個、要再換幾個、等著套用幾個。
func update_progress() -> void:
	if slots_tab == null or slots_tab.list == null:
		return
	var heard := 0
	var redo := 0
	var pending := 0
	for slot: Dictionary in catalog.slots:
		var id := str(slot["id"])
		var state := slots_tab.list.state(id)
		heard += 0 if state in [SoundLabReviewLog.State.NEW, SoundLabReviewLog.State.CHANGED] else 1
		redo += 1 if state == SoundLabReviewLog.State.REDO else 0
		pending += 1 if slots_tab.list.is_pending(id) else 0
	_progress.text = "聽過 %d／%d　要再換 %d" % [heard, catalog.slots.size(), redo]
	_apply_button.text = "套用到遊戲 %d" % pending if pending > 0 else "套用到遊戲"


## 有面板蓋著，或使用者正在自己操作舞台裡的玩家：這時不攔鍵盤。
func is_busy() -> bool:
	return apply_panel != null or clip_editor != null or (dock != null and dock.stage != null and dock.stage.is_free_play())


# ---------------------------------------------------------------------------
# 一個位置在遊戲裡現在的聲音
# ---------------------------------------------------------------------------

func selected_slot() -> String:
	return slots_tab.selected_slot() if slots_tab != null else ""


## 遊戲現在播的檔案；音樂是曲目檔，音效是全部變體。
func slot_files(slot: Dictionary) -> PackedStringArray:
	var target := StringName(str(slot.get("target", "")))
	if slot.get("kind") == "music":
		return PackedStringArray([str(Music.track_def(target).get("file", ""))])
	return Sfx.bank().files_of(target)


func slot_streams(slot: Dictionary) -> Array[AudioStream]:
	var out: Array[AudioStream] = []
	var target := StringName(str(slot["target"]))
	if slot["kind"] == "music":
		var file := slot_files(slot)[0]
		var track := load(file) as AudioStream if ResourceLoader.exists(file) else null
		if track != null:
			out.append(track)
	else:
		# 沒有音效檔的位置，遊戲播的是程式合成的退路音。
		out.assign(Sfx.bank().variants(target) if Sfx.bank().has_files(target) else [Sfx._streams[target]] if Sfx._streams.get(target) != null else [])
	return out


func slot_volume_db(slot: Dictionary) -> float:
	var target := StringName(str(slot["target"]))
	return float(Music.track_def(target).get("volume_db", 0.0)) if slot["kind"] == "music" else Sfx.bank().volume_db(target)


func slot_bus(slot: Dictionary) -> StringName:
	return &"Music" if slot["kind"] == "music" else Sfx.bank().bus(StringName(str(slot["target"])))


## 現在這個聲音的指紋：檔案內容換過就不同，聽音紀錄靠它知道要重聽。
func sound_signature(slot_id: String) -> String:
	var parts := PackedStringArray()
	for file in slot_files(catalog.slot(slot_id)):
		parts.append(FileAccess.get_md5(file) if FileAccess.file_exists(file) else file)
	return "".join(parts).md5_text()


## 從 F5 開發工具選單離開實驗室時，把視窗縮放還原給遊戲。
func _exit_tree() -> void:
	layout.flush()
	if _changed_scale_mode:
		get_window().content_scale_mode = _scale_mode_before


func _process(delta: float) -> void:
	_sync_left -= delta
	if _sync_left > 0.0:
		return
	_sync_left = SYNC_INTERVAL
	layout.flush()
	poll_previews()
	sync_now()


## 位置清單文件被外部改過就重新載入並刷新畫面；回傳是否重新載入。
func sync_now() -> bool:
	if not doc.reload_if_changed():
		return false
	slots_tab.refresh()
	update_progress()
	notify("位置清單文件有改動，已重新載入。")
	return true


## 右側的畫面舞台；沒開啟時回傳 null。
func stage() -> SoundStage:
	return dock.stage if dock != null else null


func notify(text: String) -> void:
	if status_label != null:
		status_label.text = text
		status_label.tooltip_text = text


## 清單裡一個素材的一行說明：編號、時長、素材包／檔名。
func asset_line(asset_id: String) -> String:
	var a := catalog.asset(asset_id)
	if a.has("parent"):
		return "%s  %5.1fs  ✂ 擷取自 %s %.2f–%.2f" % [asset_id, float(a.get("dur", 0.0)), a["parent"], float(a.get("start", 0.0)), float(a.get("end", 0.0))]
	var file := str(a.get("file", "")).get_file()
	if FREESOUND_FILE.search(file) != null and not str(a.get("desc", "")).is_empty():
		file = str(a["desc"]).left(60)  # Freesound 的檔名只是編號，看不出是什麼；改顯示聲音的標題與作者
	return "%s  %5.1fs  %s／%s" % [asset_id, float(a.get("dur", 0.0)), str(a.get("pack", "")).trim_prefix("oga_").trim_prefix("kenney_"), file]


## 素材的一句稱呼：有說明用說明，沒有就用檔名。
func asset_title(asset_id: String) -> String:
	var a := catalog.asset(asset_id)
	var source := catalog.asset(str(a["parent"])) if a.has("parent") else a
	var desc := str(source.get("desc", ""))
	if desc.begins_with(SYNTH_PREFIX):  # 合成素材的說明是「名稱：做法」，標題只放名稱
		var name_only := desc.trim_prefix(SYNTH_PREFIX)
		for mark in ["：", "，", "（", "。"]:
			name_only = name_only.get_slice(mark, 0)
		return name_only + "（合成）"
	return desc.get_slice(", ", 0).get_slice(" (", 0).left(48) if not desc.is_empty() else str(source.get("file", asset_id)).get_file().get_basename()


## 並排比較用的一行說明：編號與時長、（擷取片段標來源與起訖）、說明（槍種等）、檔名，素材包放最後（被截斷也無妨，完整內容在 tooltip）。
func asset_detail(asset_id: String) -> String:
	var a := catalog.asset(asset_id)
	if a.is_empty():
		return "%s（素材目錄找不到這個編號）" % asset_id
	var parts := PackedStringArray([("%s  %.2f 秒" if float(a.get("dur", 0.0)) < 1.0 else "%s  %.1f 秒") % [asset_id, float(a.get("dur", 0.0))]])
	var source := a
	if a.has("parent"):
		parts.append("✂ 擷取自 %s %.2f–%.2f 秒" % [a["parent"], float(a.get("start", 0.0)), float(a.get("end", 0.0))])
		source = catalog.asset(str(a["parent"]))
	if source.is_empty():
		parts.append("（原檔不在目錄）")
		return "　".join(parts)
	var desc := str(source.get("desc", ""))
	if not desc.is_empty():
		parts.append(", ".join(desc.split(", ").slice(0, 2)))  # 槍種與型號（說明的前兩段）
	parts.append("%s（%s）" % [str(source.get("file", "")).get_file(), str(source.get("pack", "")).trim_prefix("oga_").trim_prefix("kenney_")])
	return "　".join(parts)


## 清單因為沒有預聽檔而隱藏了素材時，放在清單旁的一句說明。
func hidden_assets_note(hidden: int) -> String:
	return "%d 個素材沒有預聽檔。%s" % [hidden, PREVIEW_HINT]


## 在背景補齊預聽檔；進度寫在按鈕上。已經在跑時不重複啟動。
func build_previews() -> bool:
	if _preview_job != -1:
		return false
	_preview_job = preview_runner.start()
	if _preview_job == -1:
		notify("找不到 Python。安裝 Python 與 ffmpeg 後重開實驗室。")
		return false
	_preview_button.disabled = true
	_preview_button.text = "準備中"
	return true


## 更新產生預聽檔的進度；做完就重新整理清單並說明結果。
func poll_previews() -> void:
	if _preview_job == -1:
		return
	var state := preview_runner.poll(_preview_job)
	if state["running"]:
		if state["total"] > 0:
			_preview_button.text = "產生中 %d／%d" % [state["done"], state["total"]]
		return
	_preview_job = -1
	_preview_button.disabled = false
	_preview_button.text = PREVIEW_BUTTON
	_preview_button.visible = catalog.split_by_preview(catalog.assets.keys())["hidden"] > 0
	slots_tab.refresh()
	music_tab.refresh()
	if not state["ok"]:
		notify("預聽檔沒有做完。在終端機執行 python tools/audio/build_candidates.py 看原因。")
		return
	var text := "做好 %d 個預聽檔" % (state["done"] - state["failed"])
	if state["failed"] > 0:
		text += "，%d 個失敗" % state["failed"]
	if state["missing_packs"] > 0:
		text += "，%d 個素材包還沒下載。執行 python tools/audio/setup_audition.py 下載" % state["missing_packs"]
	notify(text + "。")


## 開啟「套用到遊戲」面板（蓋在整個實驗室上），列出會改的位置；回傳是否成功。
func open_apply_panel() -> bool:
	if apply_panel != null:
		return true
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var panel := SoundLabApplyPanel.new()
	panel.theme = _theme
	panel.setup(self, apply_runner)
	layer.add_child(panel)
	panel.tree_exited.connect(layer.queue_free)
	apply_panel = panel
	return await panel.open()


## 開啟擷取片段介面（蓋在整個實驗室上），載入這個素材的完整波形；回傳是否成功。
func open_clip_editor(asset_id: String) -> bool:
	if clip_editor != null:
		clip_editor.close()
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var editor := SoundLabClipEditor.new()
	editor.theme = _theme
	editor.setup(self, clip_runner)
	layer.add_child(editor)
	editor.tree_exited.connect(layer.queue_free)
	clip_editor = editor
	return await editor.open(asset_id)


## 試聽一個素材（預聽檔）；沒有預聽檔時提示怎麼產生。
## from／length：只聽預聽檔從 from 秒起的 length 秒（短曲取用範圍）。
func audition_asset(asset_id: String, from := 0.0, length := 0.0) -> bool:
	if audition.play_asset(asset_id, from, length):
		var a := catalog.asset(asset_id)
		var range_note := "，只聽第 %s–%s 秒" % [PlacementDoc.seconds_text(from), PlacementDoc.seconds_text(from + length)] if length > 0.0 else ""
		notify("試聽 %s（%.1f 秒%s）  %s／%s" % [asset_id, float(a.get("dur", 0.0)), range_note, a.get("pack", ""), a.get("file", "")])
		return true
	if length > 0.0 and catalog.has_preview(asset_id):
		notify("起點 %s 秒超過預聽檔的長度（預聽檔只有原曲前 %d 秒）；套用後仍會照這個起點取" % [PlacementDoc.seconds_text(from), int(MUSIC_PREVIEW_SECONDS)])
		return false
	notify("%s 沒有預聽檔。%s" % [asset_id, PREVIEW_HINT])
	return false
