extends "res://tools/render_cost_probe.gd"
## 主執行緒花在哪裡：擺出和 render_cost_probe 一樣的畫面，接手呼叫每個腳本的更新並計時，每格仍只跑一次。
## 可以無頭執行，不用顯示卡。每格＝60 FPS 的一格，剛好含一次物理更新。不含引擎自己的繪製、物理與動畫。
## 用法：godot --headless --path . res://tools/script_cost_probe.tscn -- --out=<資料夾> --quality=high
##     --spots=ch6_harbor_plaza:6:10 [--boom=0.6] [--kills]

const TICKS := 300
const ROWS := 12

var _own := false
var _taken: Dictionary[int, Array] = {}  # 節點 id → [原本有沒有 _process, 原本有沒有 _physics_process]
var _spent: Dictionary[String, Vector2] = {}  # 腳本 → 微秒（一般更新, 物理更新）
var _calls: Dictionary[String, Vector2] = {}
var _frames := 0
var _ticks := 0


func _take_over() -> void:
	for node: Node in get_tree().root.find_children("*", "", true, false):
		if node == self or node.get_script() == null:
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
		_calls[kind] = _calls.get(kind, Vector2.ZERO) + (Vector2.DOWN if physics else Vector2.RIGHT)


func _process(delta: float) -> void:
	super(delta)
	if _own:
		_frames += 1
		_drive(false, delta)


func _physics_process(delta: float) -> void:
	if _own:
		_ticks += 1
		_drive(true, delta)


func _measure_spot(tier: String, level_id: String, column: int, enemies: int, _breakdown_spot: bool) -> Dictionary:
	Enemy.activation_culling_enabled = false  # 無頭時沒有畫面，敵人會被當成在畫面外而停用
	var row := await super(tier, level_id, column, enemies, false)
	_taken.clear()
	_spent.clear()
	_calls.clear()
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
	for kind: String in _spent:
		var ms := _spent[kind].dot(per_frame) / 1000.0
		total += ms
		var count := _calls[kind] * per_frame
		rows.append([ms, kind, maxf(count.x, count.y)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("SCRIPTS %s %s@%d enemies %d | %.2f ms" % [tier, level_id, column, enemies, total])
	for entry: Array in rows.slice(0, ROWS):
		print("  %.2f ms  %s x%.1f" % entry)
	return row
