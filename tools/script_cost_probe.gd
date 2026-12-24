extends "res://tools/render_cost_probe.gd"
## 主執行緒花在哪裡：擺出和 render_cost_probe 一樣的畫面，接手呼叫每個腳本的更新並計時，每格仍只跑一次。
## 可以無頭執行，不用顯示卡。每格＝60 FPS 的一格，剛好含一次物理更新。不含引擎自己的繪製。
## 兩個數字：前面是一格的典型值（各格取中間一半平均，別的程式搶走處理器的那幾格不算），括號裡是全部的平均。
## 用法：godot --headless --path . res://tools/script_cost_probe.tscn -- --out=<資料夾> --quality=high
##     --spots=ch6_harbor_plaza:6:10 [--boom=0.6] [--kills]

const TICKS := 300
const ROWS := 16
const REDRAW := "畫面更新之後的重畫與延後呼叫"
const PHYSICS := "物理更新之後的重畫、延後呼叫與碰撞"
const BUILT_IN := "引擎內建節點的更新"

var _own := false
var _taken: Dictionary[int, Array] = {}  # 節點 id → [原本有沒有 _process, 原本有沒有 _physics_process]
var _spent: Dictionary[String, Vector2] = {}  # 腳本 → 微秒（一般更新, 物理更新）
var _calls: Dictionary[String, Vector2] = {}
var _per_frame: Dictionary[String, PackedFloat32Array] = {}  # 腳本 → 每格的微秒
var _this_frame: Dictionary[String, float] = {}
var _frames := 0
var _ticks := 0
var _stage: Dictionary[String, PackedFloat32Array] = {}  # 腳本以外的階段 → 每格的微秒
var _mark := 0
var _pace := PackedFloat32Array()  # 固定的一小段計算每格花多久：電腦忙的時候會變慢


## 每格最後才輪到的節點：記下「所有節點都更新完」的時刻。
class Closing extends Node:
	var owner_probe: Node
	func _process(_delta: float) -> void:
		owner_probe._end_nodes()
	func _physics_process(_delta: float) -> void:
		owner_probe._end_nodes()


func _end_nodes() -> void:
	_close_stage(BUILT_IN)
	_mark = Time.get_ticks_usec()


## 從上一個時刻到現在，都算在 name 這個階段。
func _close_stage(name: String) -> void:
	if not _own or _mark == 0:
		return
	if not _stage.has(name):
		_stage[name] = PackedFloat32Array()
	_stage[name].append(Time.get_ticks_usec() - _mark)
	_mark = 0


func _ready() -> void:
	super()
	process_priority = -100000  # 最先輪到
	process_physics_priority = -100000
	var closing := Closing.new()
	closing.owner_probe = self
	closing.process_priority = 100000
	closing.process_physics_priority = 100000
	add_child(closing)
	get_tree().physics_frame.connect(_close_stage.bind(REDRAW))


func _tick_pace() -> void:
	var start := Time.get_ticks_usec()
	var value := 0.0
	for i in 2000:
		value += sin(i * 0.001) * 0.5
	_pace.append(Time.get_ticks_usec() - start)


func _take_over() -> void:
	for node: Node in get_tree().root.find_children("*", "", true, false):
		if node == self or node is Closing or node.get_script() == null:
			continue
		var idle := node.is_processing() and node.has_method(&"_process")
		var physics := node.is_physics_processing() and node.has_method(&"_physics_process")
		if not idle and not physics:
			continue
		var was: Array = _taken.get(node.get_instance_id(), [false, false])
		_taken[node.get_instance_id()] = [was[0] or idle, was[1] or physics]
		if idle:
			node.set_process(false)
		if physics:
			node.set_physics_process(false)


func _drive(physics: bool, delta: float) -> void:
	_take_over()
	for id: int in _taken.keys():
		var node := instance_from_id(id) as Node
		if node == null:
			_taken.erase(id)
			continue
		if not _taken[id][int(physics)] or not node.is_inside_tree() or not node.can_process():
			continue
		var kind := (node.get_script() as Script).resource_path.get_file()
		if node is Enemy and (node as Enemy).is_dying():
			kind += "（倒地）"
		var start := Time.get_ticks_usec()
		if physics:
			node.call(&"_physics_process", delta)
		else:
			node.call(&"_process", delta)
		var spent := float(Time.get_ticks_usec() - start)
		_spent[kind] = _spent.get(kind, Vector2.ZERO) + (Vector2(0.0, spent) if physics else Vector2(spent, 0.0))
		_this_frame[kind] = _this_frame.get(kind, 0.0) + spent
		_calls[kind] = _calls.get(kind, Vector2.ZERO) + (Vector2.DOWN if physics else Vector2.RIGHT)


func _process(delta: float) -> void:
	_close_stage(PHYSICS)
	super(delta)
	if _own:
		_tick_pace()
		_frames += 1
		_drive(false, delta)
		for kind in _this_frame:
			if not _per_frame.has(kind):
				_per_frame[kind] = PackedFloat32Array()
			_per_frame[kind].append(_this_frame[kind])
		_this_frame.clear()
		_mark = Time.get_ticks_usec()


## 每格的典型值（毫秒）：沒出現的格當成 0，排序後取中間一半平均。
func _typical(of: PackedFloat32Array) -> float:
	var values := of.duplicate()
	values.resize(maxi(_frames, values.size()))
	values.sort()
	var from: int = values.size() / 4
	var sum := 0.0
	for i in range(from, values.size() - from):
		sum += values[i]
	return sum / maxi(1, values.size() - 2 * from) / 1000.0


func _physics_process(delta: float) -> void:
	if _own:
		_ticks += 1
		_drive(true, delta)
		_mark = Time.get_ticks_usec()


func _measure_spot(tier: String, level_id: String, column: int, enemies: int, _breakdown_spot: bool) -> Dictionary:
	Enemy.activation_culling_enabled = false  # 無頭時沒有畫面，敵人會被當成在畫面外而停用
	var row := await super(tier, level_id, column, enemies, false)
	_taken.clear()
	_spent.clear()
	_calls.clear()
	_per_frame.clear()
	_this_frame.clear()
	_stage.clear()
	_pace.clear()
	_mark = 0
	_frames = 0
	_ticks = 0
	_own = true
	for i in TICKS:
		await get_tree().physics_frame
	_own = false
	for id: int in _taken:
		var node := instance_from_id(id) as Node
		if node != null:
			node.set_process(_taken[id][0])
			node.set_physics_process(_taken[id][1])
	var per_frame := Vector2(1.0 / maxi(1, _frames), 1.0 / maxi(1, _ticks))
	var rows: Array[Array] = []
	var total := 0.0
	var typical := 0.0
	for kind: String in _spent:
		var ms := _spent[kind].dot(per_frame) / 1000.0
		total += ms
		typical += _typical(_per_frame[kind])
		var count := _calls[kind] * per_frame
		rows.append([_typical(_per_frame[kind]), ms, kind, maxf(count.x, count.y)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("SCRIPTS %s %s@%d enemies %d | %.2f ms (%.2f)" % [tier, level_id, column, enemies, typical, total])
	_pace.sort()
	print("  電腦當時的速度：同一段計算平常要 %.0f 微秒，最快 %.0f（慢 %.2f 倍）" % [_pace[_pace.size() / 2], _pace[0], _pace[_pace.size() / 2] / maxf(1.0, _pace[0])])
	for name: String in _stage:
		print("  %.2f ms  【%s】" % [_typical(_stage[name]), name])
	for entry: Array in rows.slice(0, ROWS):
		print("  %.2f ms (%.2f)  %s x%.1f" % entry)
	return row
