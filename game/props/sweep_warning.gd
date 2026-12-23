extends Node2D
## 演練清掃線時，在那一塊可拆的掩體上播預警。碰撞與進度由掩體自己的劇情旗標管。

const SweepPresentation = preload("res://game/hazards/sweep_presentation.gd")
const SWEEP_SECONDS := 1.1

var scene_id := &""
var size := Vector2.ZERO
var _progress := 0.0
var _fx: TelegraphFx


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	LightKit.mark_emissive(self)
	_fx = TelegraphFx.attach(self)
	Story.scene_started.connect(_on_scene_started)
	Story.scene_finished.connect(_on_scene_finished)
	Story.presentation_cancelled.connect(_on_cancelled)
	set_physics_process(false)


func _on_scene_started(id: StringName, _mode: StringName) -> void:
	if id == scene_id:
		_progress = 0.0
		set_physics_process(true)


func _on_scene_finished(id: StringName) -> void:
	if id == scene_id:
		set_physics_process(false)


func _on_cancelled(id: StringName, _context: Dictionary, _reason: StringName, _request: int) -> void:
	_on_scene_finished(id)


func _physics_process(delta: float) -> void:
	_progress = minf(1.0, _progress + delta / SWEEP_SECONDS)
	SweepPresentation.show_rehearsal(_fx, Rect2(global_position + Vector2(-size.x * 0.5, -size.y), size), 0.5 if Settings.get_reduce_ui_motion() else _progress)
