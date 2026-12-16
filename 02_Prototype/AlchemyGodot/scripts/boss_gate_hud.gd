extends Control

const DIRECTION := preload("res://ui/story_ui/quest_direction.gd")
const GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
const PORTAL_POINTER := preload("res://ui/story_ui/boss_gate_direction.svg")
const ARRIVAL := preload("res://shaders/boss_gate_arrival.gdshader")
const GOLD := Color("#ffdc84")
const PALE := Color("#fff4d4")
const DARK := Color("#1b2221")
const ICE := Color("#b5f3f8")

var field: Node2D
var guide: GUIDE
var prompt: Label
var return_button: Button
var orbit: DIRECTION
var arrival: ColorRect
var arrival_material: ShaderMaterial
var door_marker := Vector2.INF
var focus := Vector2.INF
var age := 2.10

func _ready() -> void:
	arrival = ColorRect.new()
	arrival.name = "GateArrivalWash"
	arrival.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrival.z_index = -1
	arrival_material = ShaderMaterial.new()
	arrival_material.shader = ARRIVAL
	arrival.material = arrival_material
	add_child(arrival)
	arrival.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	arrival.hide()
	guide = GUIDE.new()
	guide.name = "BossGateGuide"
	guide.tint = ICE
	guide.glyph = "门"
	guide.lane = DIRECTION.Lane.BOSS_GATE
	guide.orbit_art = PORTAL_POINTER
	add_child(guide)
	prompt = guide.caption
	return_button = guide.button
	orbit = guide.orbit
	guide.interaction_pressed.connect(_interact)

func attach(source: Node2D) -> void:
	field = source

func _process(_delta: float) -> void:
	if not is_instance_valid(field):
		return
	var returning: bool = field.victory_return_gate
	visible = field.stage_active and (not field.ended or returning) and field.portal_ready
	if not visible or field.world_controls_blocked() or get_tree().paused or field.story_leave_busy or field.victory_summary_open() or field._story_queue_overlay_open():
		hide_guidance()
		return
	age = field.boss_gate_reveal_age
	var can_interact: bool = field.can_interact_with_victory_gate() if returning else field.can_interact_with_boss_gate()
	var wording := "返回村庄" if returning else "挑战 Boss"
	if not returning and field.get("quality_gathering") and field.quality_gathering.errand:
		wording="查看挑战" if can_interact else "首领门"
	var intent := {"id":"return_gate" if returning else "boss_gate", "label":wording,
		"point":field.portal_position, "height":0.65, "y_offset":0.0} if can_interact else {}
	guide.present(field, field.portal_position, wording, intent, 1.58, -18.0)
	door_marker = guide.edge_point
	focus = door_marker if door_marker.is_finite() else project_point(field.portal_position, 0.80)
	arrival.visible = not returning and focus.is_finite() and age < field.BOSS_GATE_REVEAL_SECONDS
	if arrival.visible:
		var canvas := size.max(Vector2.ONE)
		arrival_material.set_shader_parameter("origin", focus / canvas)
		arrival_material.set_shader_parameter("aspect", canvas.x / canvas.y)
		arrival_material.set_shader_parameter("age", age)
	if can_interact and not returning and not field.first_gate_prompt:
		field.first_gate_prompt = true
		field.record_greyford("gate_prompt", {})
	queue_redraw()

func _interact() -> void:
	if not is_instance_valid(field):
		return
	if field.victory_return_gate:
		field.request_victory_return()
	else:
		field.request_boss_gate()

func hide_guidance() -> void:
	guide.dismiss()
	arrival.hide()
	door_marker = Vector2.INF
	focus = Vector2.INF
	queue_redraw()

func project_point(at: Vector2, height := 0.0) -> Vector2:
	return GUIDE.project(field, at, height)

func _draw() -> void:
	if focus.is_finite() and arrival.visible:
		_draw_arrival_mark()

func _draw_arrival_mark() -> void:
	var a := 1.0 - smoothstep(0.63, 2.06, age)
	var r := lerpf(114.0, 57.0, 1.0 - exp(-6.0 * age))
	for i in 4:
		var angle := PI * (float(i) * 0.5 + 0.25)
		var axis := Vector2.from_angle(angle)
		var tip := focus + axis * r
		var left := focus + Vector2.from_angle(angle - 0.19) * (r + 9.0)
		var right := focus + Vector2.from_angle(angle + 0.19) * (r + 9.0)
		draw_polyline(PackedVector2Array([left, tip, right]), Color(DARK, a * 0.88), 5.0, true)
		draw_polyline(PackedVector2Array([left, tip, right]), Color(GOLD, a), 2.0, true)
		draw_arc(focus, r + 17.0, angle + 0.24, angle + 1.29, 15, Color(ICE, a * 0.68), 1.4, true)
		draw_circle(focus + axis * (r + 20.0), 2.8, Color(PALE, a), true, -1.0, true)
	for i in 18:
		var axis := Vector2.from_angle(float(i) * 2.39996)
		var travel := age * (70.0 + float(i % 5) * 33.0)
		var p := focus + axis * (22.0 + travel)
		draw_line(p, p + axis * (7.0 + i % 4 * 3.0), Color(GOLD if i % 3 != 0 else ICE, a * 0.82), 1.6, true)
