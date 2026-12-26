class_name GrayPassage
extends Node2D
## 灰道後牆鐵柵窗後面的走道（NE-638）：灰衣人提著燈籠、肩上扛著人，從右往左走過去。走道另外畫在自己的畫面裡，只從窗洞看得到。
## 進場短片照秒數推它（show_at）：燈從第一格就關著、沒有聲音，一整排走過去；最後一個是必安，肩上是空的，停下來看她，把燈籠掛在鐵柵上留給她。
## 這一關的燈是感應的（SensorLamps）：短片裡不亮，演完她走到哪，燈才亮到哪。
## 平常燈籠一直掛在那裡，隔一陣子有一個人走過去；附近開槍，燈籠會晃。
## 資料：{windows [欄, …] 每扇窗的中心, floor 走道地面在第幾列, hook 燈籠掛在第幾欄,
##   from 第一個人從第幾欄開始, enter 第幾秒開始走, hang 第幾秒把燈籠掛上去, go 第幾秒走開}

const ART := "res://art/environment/scene_props/film/gray_grille.png"
const WALL := "res://art/environment/materials/gray_brick_body.png"
const PIXELS := 4.0
const TILE := 16.0
## 開口在圖上的位置（遊戲單位）。
const OPENING := Rect2(10, 10, 152, 82)
const DETAIL := 3                                   ## 走道的畫面一個遊戲單位幾點
const AMBIENT := Color(0.3, 0.32, 0.38)
const WARM := Color(0.7, 0.65, 0.59)               ## 燈籠的暖色蓋在人身上
const CARRIED := Color(0.54, 0.58, 0.62)           ## 被搬的人蓋冷一點：這裡的調色會把膚色拉成亮橘
const CARRIERS := 6
const GAP := 47.0
const LAST_GAP := 64.0                              ## 最後一個人和前面隔得比較開
const PACE := 50.0
const OUT_OF_STEP := 0.23                           ## 每個人比前一個早幾秒起步，腳步才不會整排一樣
const BUILD := 0.018                                 ## 每個人高矮差一點
const COAT := "ch2_greycoat"
const LAST := "bian_uncoated"
const PEOPLE: Array[String] = ["resident", "night_worker", "guest_hong", "repairman_chen", "station_carer", "guest_zheng"]
const HANG := &"rin.shouldered_hang"
const STEP := 0.9                                   ## 肩上的人多久晃一次
const HOOK_HEIGHT := 47.0                           ## 鉤子離走道地面多高
const STOP_AHEAD := 17.0                            ## 他停下來時離鉤子多遠
const LOOK := 0.7                                   ## 停下來多久才把燈籠舉起來
const SPILL := 2.2                                  ## 燈籠照到窗外的光
const HUNG_LIGHT := 1.9
const HUNG_REACH := 120.0
const WALK_LIGHT := Vector2(0.62, 1.7)              ## 走道裡只有這些燈籠：照得比平常柔、比平常遠
const HEAR := 420.0
const FIRST_WALK := 22.0                            ## 平常第一個人隔多久走過去，之後每隔多久
const NEXT_WALK := 48.0

var _spec: Dictionary
var _view: SubViewport
var _spills: Array[PointLight2D] = []
var _row: Array[Dictionary] = []
var _sensors := SensorLamps.new()
var _lantern: Sprite2D
var _lantern_light: PointLight2D
var _lantern_inside: PointLight2D                   ## 同一盞燈籠照到走道裡的光
var _filming := false
var _hung := false
var _swing := 0.0
var _swing_speed := 0.0
var _wait := FIRST_WALK
var _screen: VisibleOnScreenNotifier2D


static func problem_in(raw: Variant) -> String:
	if not raw is Dictionary:
		return "passage 要是物件"
	if not raw.get("windows") is Array or raw["windows"].is_empty() or not AreaFilm._numbers(raw["windows"], raw["windows"].size()):
		return "passage 的 windows 要是幾個數字"
	for key: String in ["floor", "hook", "from", "enter", "hang", "go"]:
		if not raw.get(key) is float or float(raw[key]) <= 0.0:
			return "passage 要有 %s（大於 0 的數字）" % key
	return ""


## 這一關只有一條；短片和平常用的是同一條。
static func install(level: Level, spec: Dictionary) -> GrayPassage:
	var there := level.get_node_or_null(^"GrayPassage") as GrayPassage
	if there != null:
		return there
	var passage := GrayPassage.new()
	passage.name = "GrayPassage"
	passage._spec = spec
	level.add_child(passage)
	var lamps: Array[Lamp] = []
	lamps.assign(level.find_children("*", "Lamp", true, false))
	passage.add_child(passage._sensors)
	passage._sensors.setup(lamps)
	return passage


func _ready() -> void:
	process_priority = 1   # 等扛人的這一格走完，肩上的人才跟上去
	z_as_relative = false
	z_index = WorldLayers.DECOR
	var floor_y := float(_spec["floor"]) * TILE
	var windows: Array = _spec["windows"]
	var left := float(windows.min()) * TILE - OPENING.size.x * 0.5
	var right := float(windows.max()) * TILE + OPENING.size.x * 0.5
	var area := Rect2(left, floor_y - OPENING.size.y, right - left, OPENING.size.y)
	_build_view(area)
	for column: float in windows:
		_build_window(column * TILE, area)
	_build_lantern(Vector2(float(_spec["hook"]) * TILE, floor_y - HOOK_HEIGHT))
	_screen = VisibleOnScreenNotifier2D.new()
	_screen.rect = area
	add_child(_screen)
	EventBus.player_shot.connect(_on_shot)
	rest()


func _build_view(area: Rect2) -> void:
	_view = SubViewport.new()
	_view.world_2d = World2D.new()
	_view.use_hdr_2d = get_viewport().use_hdr_2d
	_view.gui_disable_input = true
	_view.size = Vector2i(area.size * DETAIL)
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_view)
	_view.canvas_transform = Transform2D(0.0, Vector2.ONE * DETAIL, 0.0, -area.position * DETAIL)
	var dim := CanvasModulate.new()
	dim.color = AMBIENT
	_view.add_child(dim)
	var room := Node2D.new()
	room.z_index = WorldLayers.BACK_WALL
	room.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var brick := LitTextures.load_texture(WALL)
	room.draw.connect(func() -> void:
		room.draw_texture_rect_region(brick, area, Rect2(Vector2.ZERO, area.size * 7.0), Color(0.72, 0.72, 0.78))
		for y: float in [9.0, 15.5]:   # 沿著牆走的兩根管子
			var pipe := Rect2(area.position + Vector2(0.0, y), Vector2(area.size.x, 4.0))
			room.draw_rect(pipe, Color(0.15, 0.15, 0.16))
			room.draw_rect(Rect2(pipe.position + Vector2(0.0, 0.7), Vector2(area.size.x, 0.8)), Color(0.36, 0.35, 0.34))
			var x := area.position.x + 20.0 + y
			while x < area.end.x:
				room.draw_rect(Rect2(x, pipe.position.y - 0.8, 3.0, 5.6), Color(0.2, 0.19, 0.19))
				x += 62.0
		room.draw_rect(Rect2(area.position.x, area.end.y - 3.0, area.size.x, 3.0), Color(0.2, 0.2, 0.21)))
	_view.add_child(room)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _build_window(x: float, area: Rect2) -> void:
	var hole := Rect2(x - OPENING.size.x * 0.5, area.position.y, OPENING.size.x, OPENING.size.y)
	var inside := Sprite2D.new()
	inside.texture = _view.get_texture()
	inside.centered = false
	inside.region_enabled = true
	inside.region_rect = Rect2((hole.position - area.position) * DETAIL, hole.size * DETAIL)
	inside.scale = Vector2.ONE / DETAIL
	inside.position = hole.position
	var plain := CanvasItemMaterial.new()
	plain.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED   # 走道裡的光已經算好了
	inside.material = plain
	add_child(inside)
	var frame := Sprite2D.new()
	frame.texture = LitTextures.load_texture(ART)
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	frame.centered = false
	frame.scale = Vector2.ONE / PIXELS
	frame.position = hole.position - OPENING.position
	add_child(frame)
	var spill := LightKit.create_point_light(HaulPorter.LANTERN_COLOR, 130.0, 0.0, false, false)
	spill.position = hole.get_center()
	add_child(spill)
	_spills.append(spill)


func _build_lantern(at: Vector2) -> void:
	_lantern = Sprite2D.new()
	_lantern.texture = LitTextures.load_texture(HaulPorter.LANTERN_ART)
	_lantern.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_lantern.centered = false
	var size := _lantern.texture.get_size()
	_lantern.scale = Vector2.ONE * (HaulPorter.LANTERN_WIDTH / size.x)
	_lantern.offset = Vector2(size.x * -0.5, size.y * -0.035)
	_lantern.position = at
	_lantern.modulate = HaulPorter.LANTERN_TINT
	add_child(_lantern)
	_lantern_light = LightKit.create_point_light(HaulPorter.LANTERN_COLOR, HUNG_REACH, HUNG_LIGHT, false, false)
	_lantern_light.position = at + Vector2(0.0, size.y * _lantern.scale.y * 0.7)
	add_child(_lantern_light)
	_lantern_inside = LightKit.create_point_light(HaulPorter.LANTERN_COLOR, HUNG_REACH, HUNG_LIGHT, false, false)
	_lantern_inside.position = _lantern_light.position
	_view.add_child(_lantern_inside)


## 平常的樣子：燈有人走近才亮，燈籠掛在鐵柵上。
func rest() -> void:
	if _filming:
		Music.enter_level(_level().data.id)
		Ambience.set_zone(Ambience.current_zone())
	_filming = false
	_sensors.hold_dark(false)
	_hang(true)
	_clear_row()


func _level() -> Level:
	return get_parent() as Level


func _hang(on: bool) -> void:
	_hung = on
	_lantern.visible = on
	_lantern_light.visible = on
	_lantern_inside.visible = on


func _clear_row() -> void:
	for walker in _row:
		(walker["porter"] as Node).queue_free()
		if walker["rider"] != null:
			(walker["rider"] as Node).queue_free()
	_row.clear()
	for spill in _spills:
		spill.energy = 0.0
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func show_at(time: float) -> void:
	if not _filming:
		_filming = true
		_sensors.hold_dark(true)
		_clear_row()
		_hang(time >= float(_spec["hang"]))
		for i in CARRIERS:
			_add_walker(COAT, PEOPLE[i % PEOPLE.size()], i * GAP)
		_add_walker(LAST, "", (CARRIERS - 1) * GAP + LAST_GAP)
		Music.stop(1.4)
		Ambience.stop_all(1.4)
	var from := float(_spec["from"]) * TILE
	for i in _row.size():
		var walker := _row[i]
		var early := OUT_OF_STEP * fposmod(i * 2.0, 5.0)
		var gone := PACE * (maxf(0.0, time - float(_spec["enter"]) + early) - early)
		if walker["rider"] == null:
			_lead_last(walker, time, from + float(walker["behind"]) - gone)
		else:
			_place(walker, from + float(walker["behind"]) - gone, true)


## 必安：停在鉤子旁邊看她，把燈籠舉起來、掛上去，再空著手走開。
func _lead_last(walker: Dictionary, time: float, x: float) -> void:
	var stop := float(_spec["hook"]) * TILE + STOP_AHEAD
	var hang := float(_spec["hang"])
	var go := float(_spec["go"])
	var porter: HaulPorter = walker["porter"]
	if x <= stop and not walker.has("stopped"):
		walker["stopped"] = time
	if not walker.has("stopped"):
		_place(walker, x, true)
		return
	var stance: StringName = &"light" if time < float(walker["stopped"]) + LOOK else (&"show" if time < hang + 0.45 else &"empty")
	if porter.stance != stance:
		porter.take(stance, 0.55)
	if time >= hang and not _hung:
		_hang(true)
		porter.show_lantern(0.0)
		_swing_speed = 2.2
		Sfx.play(&"key_drop", -8.0)
	_place(walker, stop - PACE * maxf(0.0, time - go), time > go)


func _add_walker(rig_id: String, person: String, behind: float) -> void:
	var porter := HaulPorter.new()
	porter.z_index = WorldLayers.level_actor_z(_row.size() * 3 + 2)   # 每個人三組：遠側的手臂、肩上的人、他自己
	_view.add_child(porter)
	if not porter.setup(rig_id, {}):
		porter.queue_free()
		return
	porter.actor.rig.footstep_db = NAN   # 整條走道沒有聲音
	porter.break_umbrella(true)
	porter.has_whistle = false
	porter.lantern_reach(WALK_LIGHT)
	_light_up(porter.actor.rig)
	porter.reachable(false)
	porter.face(-1)
	porter.actor.scale *= 1.0 - BUILD * fposmod(_row.size() * 2.0, 3.0)
	var rider: CharacterRig = null
	var input := RigInput.new()
	if person != "":
		rider = CharacterRig.new()
		rider.use_level_lighting = false
		_view.add_child(rider)
		rider.z_index = porter.z_index - WorldLayers.CHARACTER_SPAN
		if not rider.setup(person):
			push_error("[GrayPassage] 找不到外觀 %s" % person)
			rider.queue_free()
			rider = null
		else:
			_light_up(rider)
			rider.modulate = CARRIED
	porter.take(&"bear" if rider != null else &"light", 0.0)
	input.facing = 1
	input.on_floor = false
	input.action = HANG
	input.action_t = fposmod(_row.size() * 0.37, 1.0)
	_row.append({"porter": porter, "rider": rider, "input": input, "behind": behind})


## 走道有自己的明暗，不跟關卡的。
func _light_up(rig: CharacterRig) -> void:
	rig.use_level_lighting = false
	rig.set_local_lighting(AMBIENT)
	rig.modulate = WARM


func _place(walker: Dictionary, x: float, moving: bool) -> void:
	var porter: HaulPorter = walker["porter"]
	porter.actor.position = Vector2(x, float(_spec["floor"]) * TILE - 3.0)
	porter.walking(moving)


## 一格的最後：肩上的人跟著、窗外的光跟著燈籠。
func _after(delta: float) -> void:
	var out := _view.canvas_transform.affine_inverse() * Rect2(Vector2.ZERO, _view.size)
	for spill in _spills:
		spill.energy = 0.0
	var inside := false
	for walker in _row:
		var porter: HaulPorter = walker["porter"]
		var rider: CharacterRig = walker["rider"]
		var near := porter.actor.position.x > out.position.x - 60.0 and porter.actor.position.x < out.end.x + 60.0
		inside = inside or near
		porter.visible = near
		if rider != null:
			rider.visible = near
			if near:
				var input: RigInput = walker["input"]
				input.action_t = fposmod(input.action_t + delta / STEP, 1.0)
				rider.animate(delta, input)
				rider.global_position += porter.shoulder() - rider.bone(&"hip").global_position
		if near and porter.lantern_whole and not (rider == null and _hung):
			for spill in _spills:
				var off := absf(porter.actor.position.x - 12.0 - spill.position.x) / (OPENING.size.x * 0.5)
				spill.energy += SPILL * 0.4 * (1.0 - smoothstep(0.55, 1.05, off))
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if inside else SubViewport.UPDATE_ONCE


func _process(delta: float) -> void:
	_swing_speed += (-_swing * 26.0 - _swing_speed * 0.8) * minf(delta, 0.05)
	_swing += _swing_speed * minf(delta, 0.05)
	_lantern.rotation = _swing
	if _filming:
		_after(delta)
		return
	if _row.is_empty():
		_wait -= delta
		if _wait <= 0.0 and _screen.is_on_screen():
			_wait = NEXT_WALK
			_add_walker(COAT, PEOPLE.pick_random(), 0.0)
			_place(_row[0], (float(_spec["windows"].max()) + 7.0) * TILE, true)
		return
	var x := (_row[0]["porter"] as HaulPorter).actor.position.x - PACE * delta
	_place(_row[0], x, true)
	_after(delta)
	if x < (float(_spec["windows"].min()) - 7.0) * TILE:
		_clear_row()


func _on_shot(at: Vector2) -> void:
	if _hung and at.distance_to(_lantern.global_position) < HEAR:
		_swing_speed += 1.6 * signf(_lantern.global_position.x - at.x)
