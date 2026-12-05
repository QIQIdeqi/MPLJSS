extends Control
## A small screen-space stamina strip below Lilita. A spent cell drains in
## place; charge refill and visibility are separate from the drain animation.
const HIDE_AFTER := 3.0
const DRAIN_SECONDS := 0.15
const FADE_IN := 0.16
const FADE_OUT := 0.25
const METER := preload("res://ui/story_ui/actor_meter_ink.gd")
const LIGHT := Color("#f9df9d")
const SHADE := Color("#c5984d")
var field: Node2D
var _opacity := 0.0
var _last_use := 0
var _drain_slot := -1
var _drain_time := 0.0
var _drain_from := 1.0
var _fills := PackedFloat32Array()
var _at := Vector2.INF

func _ready() -> void:
	name = "DashStamina"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 24
	z_index = 13
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(delta: float) -> void:
	var player = field.player
	if not field.stage_active or player.dead or field._story_queue_overlay_open() \
		or (field.combat and field.world_controls_blocked()) or (not field.combat and field.quest_ui_suppressed()):
		hide()
		return
	var capacity: int = player.dash_capacity
	var previous_size := _fills.size()
	if capacity != previous_size:
		_fills.resize(capacity)
		for i in range(previous_size, capacity):
			_fills[i] = 1.0
	if _last_use != player.dash_use_id:
		_last_use = player.dash_use_id
		_drain_slot = player.last_dash_slot
		_drain_time = 0.0
		_drain_from = _fills[_drain_slot] if _drain_slot >= 0 and _drain_slot < capacity else 1.0
	elif _drain_slot >= 0:
		_drain_time = minf(DRAIN_SECONDS, _drain_time + delta)
	for i in capacity:
		if i == _drain_slot and _drain_time <= DRAIN_SECONDS:
			_fills[i] = _drain_from * (1.0 - smoothstep(0.0, DRAIN_SECONDS, _drain_time))
		else:
			_fills[i] = move_toward(_fills[i], player.dash_slot_fill(i), delta * 5.4)
	if _drain_time >= DRAIN_SECONDS:
		_drain_slot = -1
	var showing: bool = not player.dash_stamina_full() or player.dash_time_since_use < HIDE_AFTER
	_opacity = move_toward(_opacity, 1.0 if showing else 0.0, delta / (FADE_IN if showing else FADE_OUT))
	_at = field.project_dash_stamina_anchor() + Vector2(0, METER.STAMINA_CENTER_Y)
	visible = _opacity > 0.0 and _at.is_finite() and get_viewport_rect().grow(-8.0).has_point(_at)
	if visible:
		queue_redraw()

func _draw() -> void:
	var cells := _fills.size()
	if cells == 0:
		return
	var cell_w := clampf(46.0 / cells, 11.0, 38.0)
	var gap := 3.0
	var total := cell_w * cells + gap * (cells - 1)
	var origin := (_at - Vector2(total * 0.5, 4.0)).round()
	for i in cells:
		var slot := Rect2(origin + Vector2((cell_w + gap) * i, 0.0), Vector2(cell_w, METER.HEIGHT))
		METER.draw_cell(self, slot, _fills[i], _opacity, SHADE, LIGHT)
