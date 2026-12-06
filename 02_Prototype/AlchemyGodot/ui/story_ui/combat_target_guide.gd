extends Control
## Shared positioning and click surface for combat doors and world events.
## Owners supply the target/action; drawing never decides whether F is allowed.
signal interaction_pressed

const VILLAGE_GUIDE := preload("res://scripts/story_workbench/village_quest_guide.gd")
const POINTER := preload("res://ui/story_ui/quest_direction.gd")
const INTERACTION := preload("res://ui/story_ui/interaction_prompt.gd")
const DARK := Color("#20241f")
const DEFAULT_TINT := Color("#efd49e")
const LABEL_SIZE := 16
const WORLD_MARK_HEIGHT := 30.0

var tint := DEFAULT_TINT
var glyph := "!"
var lane := POINTER.Lane.WORLD_EVENT
var orbit_art: Texture2D
var orbit: POINTER
var button: INTERACTION
var caption: Label
var edge_point := Vector2.INF
var edge_heading := Vector2.ZERO
var focus := Vector2.INF

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	orbit = POINTER.new()
	if orbit_art != null:
		orbit.marker_texture = orbit_art
	add_child(orbit)
	caption = Label.new()
	caption.name = "GuideCaption"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size", LABEL_SIZE)
	caption.add_theme_color_override("font_color", tint)
	caption.add_theme_color_override("font_outline_color", DARK)
	caption.add_theme_constant_override("outline_size", 5)
	add_child(caption)
	button = INTERACTION.new()
	add_child(button)
	button.pressed.connect(interaction_pressed.emit)
	dismiss()

static func project(field: Node2D, point: Vector2, height := 0.0) -> Vector2:
	if is_instance_valid(field.hd_view):
		return field.hd_view.world_view.screen_at(point, height)
	return field.get_global_transform_with_canvas() * (point - Vector2(0.0, height * 64.0))

static func in_front(field: Node2D, point: Vector2) -> bool:
	if not is_instance_valid(field.hd_view):
		return true
	var world = field.hd_view.world_view
	return not world.camera.is_position_behind(world.world_at(point))

static func pin_position(target: Vector2, origin: Vector2, bounds: Rect2) -> Vector2:
	if bounds.has_point(target):
		return target
	origin = origin.clamp(bounds.position, bounds.end)
	var delta := target - origin
	var edge_x := bounds.end.x if delta.x >= 0.0 else bounds.position.x
	var edge_y := bounds.end.y if delta.y >= 0.0 else bounds.position.y
	var tx := absf((edge_x - origin.x) / delta.x) if absf(delta.x) > 0.001 else INF
	var ty := absf((edge_y - origin.y) / delta.y) if absf(delta.y) > 0.001 else INF
	return origin + delta * clampf(minf(tx, ty), 0.0, 1.0)

static func safe_rect(screen: Rect2) -> Rect2:
	# Keep the badge and inward caption clear of tracker, minimap, and belt.
	var left := minf(110.0, screen.size.x * 0.14)
	var right := minf(227.0, screen.size.x * 0.30)
	var top := minf(117.0, screen.size.y * 0.23)
	var bottom := minf(125.0, screen.size.y * 0.24)
	return Rect2(screen.position + Vector2(left, top),
		(screen.size - Vector2(left + right, top + bottom)).max(Vector2.ONE))

static func navigation(screen: Rect2, anchor: Vector2, bearing_if_hidden := Vector2.ZERO) -> Dictionary:
	var safe := safe_rect(screen)
	if anchor.is_finite() and bearing_if_hidden.is_zero_approx() and safe.has_point(anchor):
		return {"point":anchor, "pinned":false, "heading":Vector2.ZERO}
	var origin := safe.get_center()
	var heading := bearing_if_hidden.normalized() if not bearing_if_hidden.is_zero_approx() else (anchor - origin).normalized()
	if not heading.is_finite() or heading.is_zero_approx():
		heading = Vector2.UP
	return {"point":pin_position(origin + heading * 100000.0, origin, safe), "pinned":true, "heading":heading}

static func _bearing(field: Node2D, player: Vector2, point: Vector2, feet: Vector2, front: bool) -> Vector2:
	return project(field, point) - feet if front else project(field, player + player.direction_to(point) * 45.0) - feet

## Shift a colliding badge along the same edge, not closer to the player.
static func separate_pin(pin: Vector2, other: Vector2, rect: Rect2, spacing: float) -> Vector2:
	if not other.is_finite() or pin.distance_to(other) >= spacing:
		return pin
	var y_edge := minf(absf(pin.y - rect.position.y), absf(pin.y - rect.end.y))
	var x_edge := minf(absf(pin.x - rect.position.x), absf(pin.x - rect.end.x))
	var tangent := Vector2.RIGHT if y_edge <= x_edge else Vector2.DOWN
	var left := (pin - tangent * spacing).clamp(rect.position, rect.end)
	var right := (pin + tangent * spacing).clamp(rect.position, rect.end)
	return left if left.distance_squared_to(other) > right.distance_squared_to(other) else right

func present(field: Node2D, target: Vector2, wording: String, intent: Dictionary = {},
		anchor_height := 0.0, anchor_screen_y := -WORLD_MARK_HEIGHT, local_badge := true,
		other_pin := Vector2.INF) -> void:
	var screen := get_viewport_rect()
	var player: Vector2 = field.player.position
	var feet := project(field, player)
	var front := in_front(field, target)
	var bearing := _bearing(field, player, target, feet, front)
	var projected := project(field, target)
	var anchor := project(field, target, anchor_height) + Vector2(0.0, anchor_screen_y)
	orbit.present(project(field, player, 0.43), project(field, player, 0.43) + bearing,
		0.0 if VILLAGE_GUIDE.hides_projected_target(screen, projected, front) else 1.0, POINTER.lane_radius(lane))
	var nav := navigation(screen, anchor, Vector2.ZERO if front else bearing)
	edge_point = separate_pin(nav.point, other_pin, safe_rect(screen), 114.0) if nav.pinned else Vector2.INF
	edge_heading = nav.heading
	focus = edge_point if nav.pinned else nav.point
	var action_point: Vector2 = intent.get("point", Vector2.INF)
	var action_screen: Vector2 = Vector2.INF
	if not intent.is_empty() and action_point.is_finite() and in_front(field, action_point):
		action_screen = project(field, action_point, intent.get("height", 0.0)) + Vector2(0.0, intent.get("y_offset", -WORLD_MARK_HEIGHT))
	button.present(StringName(intent.get("id", "")), action_screen, str(intent.get("label", "")), null, float(intent.get("clearance", 33.0)))
	var button_covers_caption: bool = button.visible and not nav.pinned and target.is_equal_approx(action_point)
	_show_caption(wording if (not button_covers_caption and (local_badge or nav.pinned)) else "", focus)
	queue_redraw()

func _show_caption(wording: String, point: Vector2) -> void:
	if wording.is_empty() or not point.is_finite():
		caption.hide()
		return
	if caption.text != wording:
		caption.text = wording
		caption.reset_size()
	var frame := get_viewport_rect().grow(-12.0)
	var inward := -edge_heading if edge_point.is_finite() else Vector2.UP
	var half := caption.size * 0.5
	var separation := 20.0 + inward.abs().dot(half) if edge_point.is_finite() else 0.0
	caption.position = (point + inward * separation - half).clamp(frame.position, (frame.end - caption.size).max(frame.position)).round()
	caption.show()

func dismiss() -> void:
	orbit.present(Vector2.ZERO, Vector2.ZERO, 0.0)
	button.dismiss()
	caption.hide()
	edge_point = Vector2.INF
	edge_heading = Vector2.ZERO
	focus = Vector2.INF
	queue_redraw()

func _draw() -> void:
	if not edge_point.is_finite():
		return
	var at := edge_point
	var wing := edge_heading.orthogonal() * 4.0
	var tip := at + edge_heading * 20.0
	var shoulder := at + edge_heading * 12.0
	var arrow := PackedVector2Array([tip, shoulder - wing, shoulder + wing, tip])
	draw_colored_polygon(arrow.slice(0, 3), tint)
	draw_polyline(arrow, DARK, 2.0, true)
	var diamond := PackedVector2Array([at + Vector2(0,-12), at + Vector2(12,0),
		at + Vector2(0,12), at + Vector2(-12,0), at + Vector2(0,-12)])
	draw_colored_polygon(diamond.slice(0,4), DARK)
	draw_polyline(diamond, tint, 1.6, true)
	var font := ThemeDB.fallback_font
	var half := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x * 0.5
	draw_string(font, at + Vector2(-half, 4), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
