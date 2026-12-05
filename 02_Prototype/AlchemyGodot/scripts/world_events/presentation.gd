extends Node2D
## Projected ground ink works both with the HD battle camera and flat fallback.
const EVENT_TRACKER := preload("res://ui/story_ui/quest_hud.gd")
const GOLD := Color("#efd49e")
const MINT := Color("#bad8b7")
const BRICK := Color("#e7a28f")
const BONE := Color("#fff2d7")
const DARK := Color("#281e1a")
const LOCAL_MARK_HEIGHT := 30.0
var runtime: RefCounted
var _was_drawing := false
var world_ink: Node2D
var event_tracker: Control
var _native_rings: Array[Dictionary] = []

func _ready() -> void:
	name = "WorldEventDisplay"
	z_index = 8
	process_priority = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var field: Node2D = runtime.field
	event_tracker = EVENT_TRACKER.new()
	event_tracker.name = "WorldEventTracker"
	event_tracker.process_mode = Node.PROCESS_MODE_ALWAYS
	event_tracker.set("content_origin", Vector2(51, 80))
	# Keep the tracker below the combat modal layer. The world ink below
	# remains independent and can be occluded by actors as before.
	var layer := get_parent()
	layer.add_child(event_tracker)
	var combat_hud := layer.get_node_or_null("CombatHUD")
	if combat_hud != null:
		layer.move_child(event_tracker, combat_hud.get_index())
	world_ink = Node2D.new()
	world_ink.name = "WorldEventGroundInk"
	world_ink.draw.connect(_draw_world)
	field.add_child(world_ink)
	# Field draws the terrain itself; its ground marks then precede sibling effects and actors.
	field.move_child(world_ink, 0)

func _process(_delta: float) -> void:
	var drawing := can_paint()
	_update_event_tracker(drawing)
	var field: Node2D = runtime.field
	if is_instance_valid(field.hd_view):
		field.hd_view.set_event_ground_layer(world_ink, drawing and _has_world_ink())
	else:
		# Keep screen-space-sized marks but draw them on the world canvas behind actors.
		world_ink.transform = field.get_global_transform_with_canvas().affine_inverse()
	if drawing or _was_drawing:
		queue_redraw()
		world_ink.queue_redraw()
	_was_drawing = drawing

func can_paint() -> bool:
	var field: Node2D = runtime.field
	return field.stage_active and not field.ended and not field.world_controls_blocked() \
		and not get_tree().paused and runtime.state != runtime.State.NONE

func project(point: Vector2) -> Vector2:
	var field: Node2D = runtime.field
	if is_instance_valid(field.hd_view):
		return field.hd_view.screen_at(point)
	return field.get_global_transform_with_canvas() * point

## Map the same world point as the local interactive diamond, never a HUD edge pin.
func channel_marker(point: Vector2) -> Vector2:
	var field: Node2D = runtime.field
	var hd = field.hd_view
	if is_instance_valid(hd):
		var camera: Camera3D = hd.world_view.camera
		if camera.is_position_behind(hd.world_view.world_at(point)):
			return Vector2.INF
	return project(point) - Vector2(0, LOCAL_MARK_HEIGHT)

func ring(at: Vector2, radius: float, color: Color, fill_alpha := 0.0) -> void:
	if is_instance_valid(runtime.field.hd_view):
		_native_rings.append({"center": at, "radius": radius, "color": color, "fill_alpha": fill_alpha})
		return
	var points := PackedVector2Array()
	for i in range(65):
		points.append(project(at + Vector2.from_angle(TAU * i / 64.0) * radius))
	if fill_alpha > 0.0:
		world_ink.draw_colored_polygon(points.slice(0, points.size() - 1), Color(color, fill_alpha))
	world_ink.draw_polyline(points, Color(DARK, 0.55), 3.0, true)
	world_ink.draw_polyline(points, color, 1.5, true)

func label_at(layer: CanvasItem, at: Vector2, copy: String, color: Color, size := 16) -> void:
	if copy.is_empty():
		return
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := (at - Vector2(width * 0.5, 0.0)).round()
	layer.draw_string_outline(font, baseline, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, DARK)
	layer.draw_string(font, baseline, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func mark(at: Vector2, glyph: String, tint: Color) -> void:
	mark_top(at, glyph, tint, LOCAL_MARK_HEIGHT)

func mark_top(at: Vector2, glyph: String, tint: Color, height: float) -> void:
	draw_mark(world_ink, project(at) - Vector2(0, height), glyph, tint)

func draw_mark(layer: CanvasItem, pos: Vector2, glyph: String, tint: Color) -> void:
	var frame := PackedVector2Array([pos + Vector2(0,-12), pos + Vector2(12,0),
		pos + Vector2(0,12), pos + Vector2(-12,0), pos + Vector2(0,-12)])
	layer.draw_colored_polygon(frame.slice(0, 4), Color(DARK, 0.86))
	layer.draw_polyline(frame, tint, 1.8, true)
	label_at(layer, pos + Vector2(0, 4), glyph, tint, 12)

## Intersect the ray with the inset rectangle (not a coordinate-wise clamp,
## which would lose the bearing at diagonals). Both HUD scales use this.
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

func offer_navigation(screen: Rect2, projected: Vector2, caption: String) -> Dictionary:
	# Leave room for the title and avoid the top-right battle counters/minimap
	# and the bottom-center skill bar. Preserve the ground anchor when it fits.
	var title_half := ThemeDB.fallback_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x * 0.5
	var pad := maxf(26.0, title_half + 8.0)
	var top_left := screen.position + Vector2(pad, 138.0)
	var bottom_right := screen.end - Vector2(maxf(pad, 241.0), 137.0)
	var safe := Rect2(top_left, (bottom_right - top_left).max(Vector2.ONE))
	var natural := projected - Vector2(0.0, LOCAL_MARK_HEIGHT)
	if safe.has_point(natural):
		return {"point": natural, "pinned": false, "heading": Vector2.ZERO}
	var origin := safe.get_center()
	return {"point": pin_position(natural, origin, safe), "pinned": true, "heading": (natural - origin).normalized()}

func draw_offer_edge(point: Vector2, bearing: Vector2) -> void:
	# Keep the exclamation mark distinct from the Boss gate and show direction
	# with one small outward pennant on the side of the world-event diamond.
	var tip := point + bearing * 19.0
	var stem := point + bearing * 12.5
	var wing := bearing.orthogonal() * 4.0
	draw_colored_polygon(PackedVector2Array([tip, stem + wing, stem - wing]), GOLD)

func _has_world_ink() -> bool:
	if runtime.state == runtime.State.OFFERED:
		var caption: String = runtime.offer_caption()
		return not offer_navigation(get_viewport_rect(), project(runtime.center), caption).pinned
	return runtime.state == runtime.State.ACTIVE

func show_interaction_prompt() -> bool:
	return runtime.interaction.is_empty()

func _update_event_tracker(drawing: bool) -> void:
	if not is_instance_valid(event_tracker):
		return
	if not drawing or runtime.state not in [runtime.State.ACTIVE, runtime.State.RESULT]:
		event_tracker.call("present", "", "", "", false)
		return
	var title: String = runtime.C.TITLES[runtime.kind]
	var identity := "world-event:%d" % runtime.next_instance
	if runtime.state == runtime.State.RESULT:
		var lines: PackedStringArray = str(runtime.result).split(" · ", true, 1)
		var result_detail := lines[1] if lines.size() > 1 else ""
		event_tracker.call("present", title, lines[0], identity + ":result", false, result_detail)
		return
	var objective: String = runtime.objective()
	var detail: String = runtime.mastery_label()
	if runtime.kind == runtime.C.Kind.DEFEND:
		# Countdown and HP change without restarting the title/background.
		detail = "耐久 %d%%   ·   %d 秒   ·   精通 ≥70%%" % [ceili(runtime.objective_hp),
			ceili(maxf(0.0, runtime.DEFEND_TIME - runtime.elapsed))]
		objective = "守住目标"
	event_tracker.call("present", title, objective, identity, false, detail)

func _draw() -> void:
	if not can_paint() or runtime.state != runtime.State.OFFERED:
		return
	var field: Node2D = runtime.field
	var caption: String = runtime.offer_caption()
	var nav := offer_navigation(get_viewport_rect(), project(runtime.center), caption)
	if nav.pinned:
		draw_offer_edge(nav.point, nav.heading)
		draw_mark(self, nav.point, "!", GOLD)
		label_at(self, nav.point - Vector2(0, 18), caption, GOLD)

func _draw_world() -> void:
	_native_rings.clear()
	_paint_world()
	var hd = runtime.field.hd_view
	if is_instance_valid(hd):
		hd.world_view.set_event_ground_rings(_native_rings)

func _paint_world() -> void:
	if not can_paint():
		return
	var field: Node2D = runtime.field
	var center: Vector2 = runtime.center
	var at: Vector2 = field.player.position
	if runtime.state == runtime.State.OFFERED:
		var caption: String = runtime.offer_caption()
		var nav := offer_navigation(get_viewport_rect(), project(center), caption)
		if not nav.pinned:
			ring(center, runtime.USE_RADIUS, Color(GOLD, 0.87), 0.11)
			draw_mark(world_ink, nav.point, "!", GOLD)
			label_at(world_ink, nav.point - Vector2(0, 18), caption, GOLD)
		return
	if runtime.state != runtime.State.ACTIVE:
		return
	match runtime.kind:
		runtime.C.Kind.INTERACT, runtime.C.Kind.ALTARS, runtime.C.Kind.SECTORS:
			for i in runtime.targets.size():
				var point: Vector2 = runtime.targets[i]
				var done: bool = runtime.done[i]
				var sector: bool = runtime.kind == runtime.C.Kind.SECTORS
				var tint := MINT if done else GOLD
				ring(point, 69.0 if sector else runtime.USE_RADIUS, Color(tint, 0.55 if done else 0.82), 0.045 if done else 0.095)
				mark(point, "✓" if done else str(i + 1), tint)
				if not done and not sector and show_interaction_prompt() and at.distance_to(point) <= runtime.USE_RADIUS:
					label_at(world_ink, project(point) - Vector2(0, 52), "F  激活", GOLD, 14)
			if runtime.kind == runtime.C.Kind.ALTARS:
				ring(center, 36, Color(MINT if runtime.elite_live else GOLD, 0.40))
				if not runtime.elite_live:
					mark(center, "×", GOLD)
		runtime.C.Kind.WAVES:
			ring(center, 119, Color(GOLD, 0.40))
		runtime.C.Kind.RECOVER:
			for point: Vector2 in runtime.tokens:
				ring(point, runtime.USE_RADIUS, Color(MINT, 0.86), 0.095)
				mark(point, "↓", MINT)
				if show_interaction_prompt() and at.distance_to(point) <= runtime.USE_RADIUS:
					label_at(world_ink, project(point) - Vector2(0, 52), "F  回收", BONE, 14)
		runtime.C.Kind.DEFEND:
			ring(center, 42, Color(GOLD, 0.40))
			mark_top(center, "盾", GOLD, 43.0)
			var anchor := project(center) - Vector2(24, 58)
			world_ink.draw_rect(Rect2(anchor, Vector2(48, 4)), DARK)
			world_ink.draw_rect(Rect2(anchor, Vector2(48 * runtime.objective_hp / 100.0, 4)), MINT if runtime.objective_hp >= 70 else BRICK)
		runtime.C.Kind.EMPOWERED:
			var elite: Array[Dictionary] = runtime.mobs("elite")
			if not elite.is_empty():
				var leader: Vector2 = elite[0].body.position
				mark_top(leader, str(runtime.buffs), BRICK, 56.0)
				var bar_at := project(leader) - Vector2(22, 71)
				world_ink.draw_rect(Rect2(bar_at, Vector2(44, 4)), DARK)
				world_ink.draw_rect(Rect2(bar_at, Vector2(44 * float(elite[0].hp) / float(elite[0].max_hp), 4)), BRICK)
				for support: Dictionary in runtime.mobs("support"):
					var channel: Vector2 = support.body.position
					var power: float = clampf(1.0 - (runtime.support_charge - runtime.elapsed) / 4.0, 0.0, 1.0)
					if runtime.buffs < runtime.MAX_BUFF:
						world_ink.draw_line(project(channel) - Vector2(0, 19), project(leader) - Vector2(0, 19),
							Color(BRICK, 0.35 + power * 0.4), 1.4 + power, true)
					mark(channel, "＋", GOLD)
