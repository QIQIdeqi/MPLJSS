@tool
extends Control

signal point_changed(point: Vector2)
signal direction_changed(direction: Vector2)

const FLOOR := Rect2(231.5, 129.0, 204.5, 139.0)
const VILLAGE := Rect2(0, 0, 1280, 720)
const ACCENT := Color("#fff1a8")

var actor_position := Vector2.ZERO
var actor_label := ""
var actor_area := "exterior"
var exit_direction := Vector2.RIGHT
var show_arrow := false
var other_actors: Array = []
var move_target := Vector2.INF
var _drag := 0
var _drag_offset := Vector2.ZERO
var _backdrop: Texture2D
var _walkable := PackedVector2Array()
var _obstacles: Array[PackedVector2Array] = []
var _actor_icon: Texture2D

func _ready() -> void:
	custom_minimum_size = Vector2(285, 320)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	clip_contents = true
	resized.connect(queue_redraw)
	_backdrop = load("res://art/village.png") as Texture2D
	var village := load("res://scenes/village.tscn") as PackedScene
	if village != null:
		var state := village.get_state()
		for i in state.get_node_count():
			for p in state.get_node_property_count(i):
				var prop := state.get_node_property_name(i, p)
				if prop != &"polygon" and prop != &"metadata/outdoor_road":
					continue
				var polygon: PackedVector2Array = state.get_node_property_value(i, p)
				if prop == &"metadata/outdoor_road":
					_walkable = polygon
				elif state.get_node_name(i) != &"RoadAndRiverbank":
					_obstacles.append(polygon)

func set_appearance(path: String) -> void:
	_actor_icon = null
	if path.begins_with("res://") and ResourceLoader.exists(path, "Texture2D"):
		_actor_icon = load(path) as Texture2D
	queue_redraw()

func _world() -> Rect2:
	return FLOOR.grow(20.0) if actor_area == "interior" else VILLAGE

func _map_rect() -> Rect2:
	var world_size := _world().size
	var room := (size - Vector2(16, 16)).max(Vector2.ONE)
	var ratio := minf(room.x / world_size.x, room.y / world_size.y)
	var canvas := world_size * ratio
	return Rect2((size - canvas) * 0.5, canvas)

func _project(point: Vector2) -> Vector2:
	var r := _map_rect()
	var world := _world()
	return r.position + (point - world.position) * r.size / world.size

func _unproject(point: Vector2) -> Vector2:
	var r := _map_rect()
	var world := _world()
	var p := (point - r.position) / r.size * world.size + world.position
	return p.round()

func _allowed(point: Vector2) -> bool:
	if actor_area == "interior":
		var north := lerpf(129.0, 153.0, inverse_lerp(231.5, 436.0, point.x))
		var doorway := point.x >= 310.0 and point.x <= 375.0
		return point.x >= 231.5 and point.x <= 436.0 and point.y >= north and point.y <= (268.0 if doorway else 260.0)
	if not VILLAGE.has_point(point):
		return false
	if not _walkable.is_empty() and not Geometry2D.is_point_in_polygon(point, _walkable):
		return false
	for polygon in _obstacles:
		if Geometry2D.is_point_in_polygon(point, polygon):
			return false
	return true

func _screen_polygon(points: PackedVector2Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for point in points:
		poly.append(_project(point))
	return poly

func _tip() -> Vector2:
	return _project(actor_position) + exit_direction.normalized() * 48.0

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#182327"))
	var map_rect := _map_rect()
	if actor_area == "exterior":
		if _backdrop != null:
			draw_texture_rect(_backdrop, map_rect, false, Color(0.82, 0.82, 0.82))
		if _walkable.size() > 2:
			var outline := _screen_polygon(_walkable)
			outline.append(outline[0])
			draw_polyline(outline, Color(0.9, 0.9, 0.9, 0.43), 1.0, true)
	else:
		var room := _screen_polygon(PackedVector2Array([Vector2(231.5,129), Vector2(436,153), Vector2(436,260), Vector2(375,260), Vector2(375,268), Vector2(310,268), Vector2(310,260), Vector2(231.5,260)]))
		draw_colored_polygon(room, Color("#4e3d35"))
		room.append(room[0])
		draw_polyline(room, Color("#b39b7c"), 2.0, true)
		var font := get_theme_default_font()
		draw_string(font, _project(Vector2(302, 263)), "药屋出口", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		draw_line(_project(Vector2(310, 252)), _project(Vector2(375, 252)), Color("#daaa57"), 2.0, true)
	draw_rect(map_rect, Color("#63747a"), false)
	for marker in other_actors:
		if String(marker.get("area", "exterior")) != actor_area:
			continue
		var other_pos := _project(marker.get("position", Vector2.ZERO))
		draw_circle(other_pos, 4, Color("#93cae2"), true, -1, true)
		draw_string(get_theme_default_font(), other_pos + Vector2(7, 5), String(marker.get("name", marker.get("id", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
	if actor_label.is_empty():
		return
	var pin := _project(actor_position)
	if _actor_icon != null and _actor_icon.get_height() > 0:
		draw_texture_rect(_actor_icon, _actor_rect(pin), false)
	draw_circle(pin, 8, Color("#182327"), true, -1, true)
	draw_circle(pin, 6, ACCENT, true, -1, true)
	draw_string(get_theme_default_font(), pin + Vector2(11, -8), actor_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ACCENT)
	if move_target.is_finite():
		var target := _project(move_target)
		draw_dashed_line(pin, target, ACCENT, 2.0, 6.0, true, true)
		draw_circle(target, 5.0, ACCENT, false, 2.0, true)
		draw_string(get_theme_default_font(), target + Vector2(8,-6), "下一站", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ACCENT)
	if show_arrow and exit_direction.length_squared() > 0.0:
		var dir := exit_direction.normalized()
		var tip := _tip()
		var perp := dir.orthogonal()
		draw_line(pin, tip, ACCENT, 3.0, true)
		draw_colored_polygon(PackedVector2Array([tip, tip - dir * 12.0 + perp * 6.0, tip - dir * 12.0 - perp * 6.0]), ACCENT)
		draw_arc(tip, 8, 0.0, TAU, 24, Color(1.0, 0.95, 0.66, 0.45), 1.0, true)

func _gui_input(event: InputEvent) -> void:
	if actor_label.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var force_placement: bool = event.ctrl_pressed
		var at_arrow: bool = not force_placement and show_arrow and event.position.distance_to(_tip()) <= 15.0
		if event.pressed and (at_arrow or _map_rect().has_point(event.position)):
			_drag = 2 if at_arrow else 1
			var pin := _project(actor_position)
			var hit_pin: bool = pin.distance_to(event.position) <= 12.0
			if at_arrow:
				_drag_offset = event.position - _tip()
			elif not force_placement and (hit_pin or _actor_rect(pin).has_point(event.position)):
				_drag_offset = event.position - pin
			else:
				_drag_offset = Vector2.ZERO
				_move_pointer(event.position)
			accept_event()
		elif not event.pressed and _drag > 0:
			_drag = 0
			accept_event()
	elif event is InputEventMouseMotion and _drag > 0:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_drag = 0
			return
		_move_pointer(event.position - _drag_offset)
		accept_event()

func _actor_rect(pin: Vector2) -> Rect2:
	if _actor_icon == null or _actor_icon.get_height() <= 0:
		return Rect2()
	var dimensions := Vector2(_actor_icon.get_size()) * (38.0 / float(_actor_icon.get_height()))
	return Rect2(pin + Vector2(-dimensions.x * 0.5, -dimensions.y), dimensions)

func _move_pointer(pointer: Vector2) -> void:
	var world_point := _unproject(pointer)
	if _drag == 2:
		var heading := world_point - actor_position
		if heading.length_squared() > 2.0:
			var direction := heading.normalized()
			if not exit_direction.is_equal_approx(direction):
				exit_direction = direction
				direction_changed.emit(exit_direction)
	elif actor_position != world_point and _allowed(world_point):
		actor_position = world_point
		point_changed.emit(world_point)
	queue_redraw()
