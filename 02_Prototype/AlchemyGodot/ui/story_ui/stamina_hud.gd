extends Control
## 战斗体力格跟随脚下血条，村庄不挂载此节点。
const METER := preload("res://ui/story_ui/actor_meter_ink.gd")
var field: Node2D
var foot: ProgressBar
var _flash := PackedFloat32Array()
var _fills := PackedFloat32Array()
var _at := Vector2.INF

func _ready() -> void:
	name = "DashStamina"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 24
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(delta: float) -> void:
	if not field.stage_active or field.player.dead or field._story_queue_overlay_open() \
		or field.ended or field.world_controls_blocked():
		hide()
		return
	_refresh_battle_cells(field.player.dash_capacity, delta)

func _refresh_battle_cells(capacity: int, delta: float) -> void:
	var reset := _fills.size() != capacity or not visible
	_fills.resize(capacity)
	_flash.resize(capacity)
	for i in capacity:
		var charge: float = field.player.dash_slot_fill(i)
		if reset or charge < 1.0:
			_flash[i] = 0.0
		elif _fills[i] < 1.0:
			_flash[i] = 1.0
		else:
			_flash[i] = maxf(0.0,_flash[i]-delta/0.24)
		_fills[i] = charge
	# Reuse the exact rounded position the health gauge drew this frame.
	_at = foot.position + Vector2(foot.size.x*0.5,METER.DASH_Y-METER.HEALTH_Y)
	visible = capacity > 0 and foot.is_visible_in_tree() and _at.is_finite()
	if visible:
		queue_redraw()

func _draw() -> void:
	if not _fills.is_empty() and _at.is_finite():
		METER.draw_dash(self, _at, _fills, _flash)
