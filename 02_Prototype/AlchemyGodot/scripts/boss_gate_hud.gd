extends Control

const GOLD := Color("#ffdc84")
const DARK := Color("#1b2221")
const SAFE_START := Vector2(26, 58)
const DOOR_RADIUS := 16.0
const SAFE_END_MARGIN := Vector2(220, 96)

var field: Node2D
var prompt: Label
var door_marker := Vector2.INF
var door_heading := Vector2.ZERO

func _ready() -> void:
	prompt = make_label("Prompt", 19)
	add_child(prompt)
	prompt.hide()

func make_label(label_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", GOLD)
	label.add_theme_color_override("font_outline_color", DARK)
	label.add_theme_constant_override("outline_size", 7)
	return label

func attach(source: Node2D) -> void:
	field = source
	show()

func _process(_delta: float) -> void:
	if not is_instance_valid(field):
		return
	visible = field.stage_active and not field.ended and field.portal_ready
	if not visible:
		return
	var blocked: bool = field.world_controls_blocked() or get_tree().paused
	var can_interact: bool = field.can_interact_with_boss_gate()
	if blocked:
		prompt.hide()
		door_marker = Vector2.INF
		queue_redraw()
		return
	var door := project_point(field.portal_position)
	update_gate(door, can_interact)
	if can_interact and not field.first_gate_prompt:
		field.first_gate_prompt = true
		field.record_greyford("gate_prompt", {})

func update_gate(door: Vector2, can_interact: bool) -> void:
	prompt.visible = can_interact
	if can_interact:
		position_label(prompt, "F 挑战 Boss", door - Vector2(0, 72))
	door_marker = Vector2.INF
	if not can_interact and not safe_rect().has_point(door):
		door_marker = pin_to_edge(door, DOOR_RADIUS + 1.0)
		door_heading = (door - safe_rect().get_center()).normalized()
	queue_redraw()

func position_label(label: Label, value: String, center: Vector2) -> void:
	label.text = value
	label.reset_size()
	label.position = center - label.size * 0.5

func project_point(at: Vector2) -> Vector2:
	if is_instance_valid(field.hd_view):
		return field.hd_view.screen_at(at)
	return field.get_global_transform_with_canvas() * at

func safe_rect() -> Rect2:
	return Rect2(SAFE_START, (size - SAFE_START - SAFE_END_MARGIN).max(Vector2.ONE))

func pin_to_edge(at: Vector2, margin := 0.0) -> Vector2:
	var safe := safe_rect().grow(-margin)
	var center := safe.get_center()
	var direction := at - center
	var extent := safe.size * 0.5
	var scale := maxf(absf(direction.x) / extent.x, absf(direction.y) / extent.y)
	return center + direction / maxf(1.0, scale)

func _draw() -> void:
	if door_marker.is_finite():
		draw_circle(door_marker, DOOR_RADIUS, DARK, true, -1.0, true)
		draw_arc(door_marker, DOOR_RADIUS, 0, TAU, 24, GOLD, 2.0, true)
		var lateral := door_heading.orthogonal() * 5.0
		draw_colored_polygon(PackedVector2Array([door_marker + door_heading * 10.0,
			door_marker - door_heading * 6.0 + lateral, door_marker - door_heading * 6.0 - lateral]), GOLD)
