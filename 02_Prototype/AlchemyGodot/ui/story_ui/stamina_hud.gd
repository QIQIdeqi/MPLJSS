extends Control
## In battle each charge sits under the life gauge. Village movement keeps
## its temporary arc, since it has no health gauge to anchor to.
const HIDE_AFTER := 3.0
const DRAIN_SECONDS := 0.15
const FADE_IN := 0.16
const FADE_OUT := 0.25
const METER := preload("res://ui/story_ui/actor_meter_ink.gd")
const ARC_MIDPOINT := Vector2(43.0, -33.0)
const ARC_RADIUS := 56.0
const ARC_HALF_SWEEP := deg_to_rad(24.0)
const ARC_GAP := deg_to_rad(4.0)
const ARC_FILL_WIDTH := 5.0
const LIGHT := Color("#f9df9d")
const SHADE := Color("#c5984d")
var field: Node2D
var foot: ProgressBar
var _flash := PackedFloat32Array()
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
	z_index = 0 if foot else 13
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(delta: float) -> void:
	var player = field.player
	if not field.stage_active or player.dead or field._story_queue_overlay_open() \
		or (field.combat and (field.ended or field.world_controls_blocked())) or (not field.combat and field.quest_ui_suppressed()):
		hide()
		return
	var capacity: int = player.dash_capacity
	var previous_size := _fills.size()
	if foot:
		_refresh_battle_cells(capacity,delta)
		return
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
	_at = field.project_dash_stamina_anchor() + ARC_MIDPOINT
	visible = _opacity > 0.0 and _at.is_finite() and get_viewport_rect().grow(-8.0).has_point(_at)
	if visible:
		queue_redraw()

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

func _arc_center() -> Vector2:
	return _at - Vector2(ARC_RADIUS, 0.0)

func _arc_point(theta: float) -> Vector2:
	return _arc_center() + Vector2.from_angle(theta) * ARC_RADIUS

## The first consumed charge is drawn highest, the last lowest.
func _cell_angles(slot: int, capacity: int) -> Vector2:
	var step := (ARC_HALF_SWEEP * 2.0) / capacity
	var gap := minf(ARC_GAP, step * 0.28) if capacity > 1 else 0.0
	var from := -ARC_HALF_SWEEP + float(capacity - 1 - slot) * step
	return Vector2(from + gap * 0.5, from + step - gap * 0.5)

func _draw() -> void:
	if _fills.is_empty() or not _at.is_finite():
		return
	if foot:
		METER.draw_dash(self,_at,_fills,_flash)
		return
	var center := _arc_center()
	var cells := _fills.size()
	for i in cells:
		var angles := _cell_angles(i, cells)
		var a := angles.x
		var b := angles.y
		var segments := maxi(3, ceili((b - a) * ARC_RADIUS / 3.0))
		draw_arc(center, ARC_RADIUS, a, b, segments, Color(METER.INK, _opacity * 0.92), 9.0, true)
		draw_arc(center, ARC_RADIUS, a, b, segments, Color(METER.EDGE, _opacity * 0.83), 7.0, true)
		draw_arc(center, ARC_RADIUS, a, b, segments, Color(METER.INK, _opacity * 0.97), ARC_FILL_WIDTH, true)
		var fill := clampf(_fills[i], 0.0, 1.0)
		if fill <= 0.0:
			continue
		var fill_start := lerpf(b, a, fill)
		draw_arc(center, ARC_RADIUS, fill_start, b, segments, Color(SHADE, _opacity), ARC_FILL_WIDTH, true)
		draw_arc(center, ARC_RADIUS - 1.4, fill_start, b, segments, Color(LIGHT, _opacity), 1.9, true)
