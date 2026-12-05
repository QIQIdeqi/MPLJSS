extends Control

const GUIDE := preload("res://scripts/story_workbench/village_quest_guide.gd")
const POINTER := preload("res://ui/story_ui/quest_direction.gd")
const PORTAL_POINTER := preload("res://ui/story_ui/boss_gate_direction.svg")
const ARRIVAL := preload("res://shaders/boss_gate_arrival.gdshader")
const GOLD := Color("#ffdc84")
const PALE := Color("#fff4d4")
const DARK := Color("#1b2221")
const ICE := Color("#b5f3f8")
const SAFE_START := Vector2(32, 72)
const SAFE_END_MARGIN := Vector2(195, 108)

var field: Node2D
var prompt: Label
var orbit: POINTER
var arrival: ColorRect
var arrival_material: ShaderMaterial
var door_marker := Vector2.INF
var door_heading := Vector2.ZERO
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
	orbit = POINTER.new()
	orbit.name = "BossGateOrbit"
	orbit.marker_texture = PORTAL_POINTER
	add_child(orbit)
	prompt = Label.new()
	prompt.name = "Prompt"
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override("font_size", 19)
	prompt.add_theme_color_override("font_outline_color", DARK)
	prompt.add_theme_constant_override("outline_size", 7)
	add_child(prompt)
	prompt.hide()

func attach(source: Node2D) -> void:
	field = source

func _process(_delta: float) -> void:
	if not is_instance_valid(field):
		return
	visible = field.stage_active and not field.ended and field.portal_ready
	if not visible or field.world_controls_blocked() or get_tree().paused:
		hide_guidance()
		return
	age = field.boss_gate_reveal_age
	var door := project_point(field.portal_position)
	var crown := project_point(field.portal_position, 1.58)
	var can_interact: bool = field.can_interact_with_boss_gate()
	update_gate(door, crown, can_interact)
	_update_orbit(door)
	arrival.visible = focus.is_finite() and age < field.BOSS_GATE_REVEAL_SECONDS
	if arrival.visible:
		var canvas := size.max(Vector2.ONE)
		arrival_material.set_shader_parameter("origin", focus / canvas)
		arrival_material.set_shader_parameter("aspect", canvas.x / canvas.y)
		arrival_material.set_shader_parameter("age", age)
	if can_interact and not field.first_gate_prompt:
		field.first_gate_prompt = true
		field.record_greyford("gate_prompt", {})

func _update_orbit(door: Vector2) -> void:
	var player_point: Vector2 = field.player.position
	var feet := project_point(player_point)
	var center := project_point(player_point, 0.43)
	var in_front := true
	if is_instance_valid(field.hd_view):
		var world = field.hd_view.world_view
		in_front = not world.camera.is_position_behind(world.world_at(field.portal_position))
	var hidden := GUIDE.hides_projected_target(get_viewport_rect(), door, in_front)
	var bearing := door - feet
	if not in_front:
		# Mirroring a projection behind the camera can aim across the player
		# at very steep angles. Project a short, real step toward the gate.
		var local_step: Vector2 = player_point.direction_to(field.portal_position) * 45.0
		bearing = project_point(player_point + local_step) - feet
	orbit.present(center, center + bearing, 0.0 if hidden else 1.0, POINTER.lane_radius(POINTER.Lane.BOSS_GATE))

func hide_guidance() -> void:
	orbit.present(Vector2.ZERO, Vector2.ZERO, 0.0)
	prompt.hide()
	arrival.hide()
	door_marker = Vector2.INF
	focus = Vector2.INF
	queue_redraw()

func update_gate(door: Vector2, crown: Vector2, can_interact: bool) -> void:
	if not door.is_finite() or not crown.is_finite():
		hide_guidance()
		return
	var frame := Rect2(Vector2(18.0, 45.0), (size - Vector2(36.0, 85.0)).max(Vector2.ONE))
	var offscreen := not frame.has_point(door)
	door_marker = Vector2.INF
	focus = project_point(field.portal_position, 0.80)
	var wording := "F  挑战 Boss" if can_interact else "挑战 Boss"
	if prompt.text != wording:
		prompt.text = wording
		prompt.add_theme_color_override("font_color", PALE if can_interact else GOLD)
		prompt.reset_size()
	if offscreen:
		var safe := safe_rect()
		door_heading = (door - safe.get_center()).normalized()
		door_marker = pin_to_edge(door)
		focus = door_marker
		# Place the wording inward, never across the minimap or lower action bars.
		var inward := -door_heading
		var separation := 24.0 + inward.abs().dot(prompt.size * 0.5)
		position_label(door_marker + inward * separation, safe)
	else:
		position_label(crown - Vector2(0, 18), frame)
	prompt.show()
	queue_redraw()

func position_label(center: Vector2, frame: Rect2) -> void:
	var half := prompt.size * 0.5
	var inset := frame.position + half
	prompt.position = center.clamp(inset, (frame.end - half).max(inset)) - half

func project_point(at: Vector2, height := 0.0) -> Vector2:
	if is_instance_valid(field.hd_view):
		return field.hd_view.world_view.screen_at(at, height)
	return field.get_global_transform_with_canvas() * (at - Vector2(0, height * 64.0))

func safe_rect() -> Rect2:
	var right := minf(SAFE_END_MARGIN.x, size.x * 0.30)
	return Rect2(SAFE_START, (size - SAFE_START - Vector2(right, SAFE_END_MARGIN.y)).max(Vector2.ONE))

func pin_to_edge(at: Vector2) -> Vector2:
	var safe := safe_rect()
	var center := safe.get_center()
	var direction := at - center
	var extent := safe.size * 0.5
	var scale := maxf(absf(direction.x) / extent.x, absf(direction.y) / extent.y)
	return center + direction / maxf(1.0, scale)

func _draw() -> void:
	if focus.is_finite() and arrival.visible:
		_draw_arrival_mark()
	if door_marker.is_finite():
		draw_circle(door_marker, 14.0, DARK, true, -1.0, true)
		draw_arc(door_marker, 14.0, 0, TAU, 28, GOLD, 1.5, true)
		var lateral := door_heading.orthogonal() * 5.0
		draw_colored_polygon(PackedVector2Array([door_marker + door_heading * 9.0,
			door_marker - door_heading * 5.0 + lateral, door_marker - door_heading * 5.0 - lateral]), GOLD)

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
