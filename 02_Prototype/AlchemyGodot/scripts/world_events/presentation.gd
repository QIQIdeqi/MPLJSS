extends Node2D
## Projected ground ink works both with the HD battle camera and flat fallback.
const GOLD := Color("#efd49e")
const MINT := Color("#bad8b7")
const BRICK := Color("#e7a28f")
const BONE := Color("#fff2d7")
const DARK := Color("#281e1a")
var runtime: RefCounted
var _was_drawing := false

func _ready() -> void:
	name = "WorldEventDisplay"
	z_index = 8
	process_priority = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void:
	var drawing := can_paint()
	if drawing or _was_drawing:
		queue_redraw()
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

func ring(at: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(37):
		points.append(project(at + Vector2.from_angle(TAU * i / 36.0) * radius))
	draw_polyline(points, Color(DARK, 0.75), 3.6, true)
	draw_polyline(points, color, 1.5, true)

func label_at(at: Vector2, copy: String, color: Color, size := 16) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := (at - Vector2(width * 0.5, 0.0)).round()
	draw_string_outline(font, baseline, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, DARK)
	draw_string(font, baseline, copy, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func mark(at: Vector2, glyph: String, tint: Color) -> void:
	mark_top(at, glyph, tint, 30.0)

func mark_top(at: Vector2, glyph: String, tint: Color, height: float) -> void:
	var pos := project(at) - Vector2(0, height)
	var frame := PackedVector2Array([pos + Vector2(0,-12), pos + Vector2(12,0),
		pos + Vector2(0,12), pos + Vector2(-12,0), pos + Vector2(0,-12)])
	draw_colored_polygon(frame.slice(0, 4), Color(DARK, 0.86))
	draw_polyline(frame, tint, 1.8, true)
	label_at(pos + Vector2(0, 4), glyph, tint, 12)

func _draw() -> void:
	var field: Node2D = runtime.field
	if not can_paint():
		return
	var center: Vector2 = runtime.center
	var at: Vector2 = field.player.position
	var screen := get_viewport_rect()
	var heading := Vector2(screen.size.x * 0.5, 120)
	var title: String = runtime.C.TITLES[runtime.kind]
	if runtime.state == runtime.State.OFFERED:
		if at.distance_to(center) > 410.0:
			return
		ring(center, 44.0, Color(GOLD, 0.8))
		mark(center, "!", GOLD)
		if runtime.discovered:
			label_at(project(center) - Vector2(0, 52), title if at.distance_to(center) > runtime.USE_RADIUS else "F  开始 · " + title, GOLD)
		return
	if runtime.state == runtime.State.RESULT:
		label_at(heading, title + "  ·  " + runtime.result, GOLD, 18)
		return
	label_at(heading, title, GOLD, 19)
	label_at(heading + Vector2(0, 24), runtime.objective(), BONE, 16)
	label_at(heading + Vector2(0, 46), runtime.mastery_label(), MINT, 14)
	match runtime.kind:
		runtime.C.Kind.INTERACT, runtime.C.Kind.ALTARS, runtime.C.Kind.SECTORS:
			for i in runtime.targets.size():
				var point: Vector2 = runtime.targets[i]
				var done: bool = runtime.done[i]
				var sector: bool = runtime.kind == runtime.C.Kind.SECTORS
				var tint := MINT if done else GOLD
				ring(point, 69.0 if sector else 22.0, Color(tint, 0.75))
				mark(point, "✓" if done else str(i + 1), tint)
				if not done and not sector and at.distance_to(point) <= runtime.USE_RADIUS:
					label_at(project(point) - Vector2(0, 52), "F  激活", GOLD, 14)
			if runtime.kind == runtime.C.Kind.ALTARS:
				ring(center, 36, Color(MINT if runtime.elite_live else GOLD, 0.8))
				if not runtime.elite_live:
					mark(center, "×", GOLD)
		runtime.C.Kind.WAVES:
			ring(center, 119, Color(GOLD, 0.55))
		runtime.C.Kind.RECOVER:
			for point: Vector2 in runtime.tokens:
				ring(point, 15, Color(MINT, 0.86))
				mark(point, "↓", MINT)
				if at.distance_to(point) <= runtime.USE_RADIUS:
					label_at(project(point) - Vector2(0, 52), "F  回收", BONE, 14)
		runtime.C.Kind.DEFEND:
			ring(center, 42, GOLD)
			mark_top(center, "盾", GOLD, 43.0)
			var anchor := project(center) - Vector2(24, 58)
			draw_rect(Rect2(anchor, Vector2(48, 4)), DARK)
			draw_rect(Rect2(anchor, Vector2(48 * runtime.objective_hp / 100.0, 4)), MINT if runtime.objective_hp >= 70 else BRICK)
		runtime.C.Kind.EMPOWERED:
			var elite: Array[Dictionary] = runtime.mobs("elite")
			if not elite.is_empty():
				var leader: Vector2 = elite[0].body.position
				mark_top(leader, str(runtime.buffs), BRICK, 56.0)
				var bar_at := project(leader) - Vector2(22, 71)
				draw_rect(Rect2(bar_at, Vector2(44, 4)), DARK)
				draw_rect(Rect2(bar_at, Vector2(44 * float(elite[0].hp) / float(elite[0].max_hp), 4)), BRICK)
				for support: Dictionary in runtime.mobs("support"):
					var channel: Vector2 = support.body.position
					var power: float = clampf(1.0 - (runtime.support_charge - runtime.elapsed) / 4.0, 0.0, 1.0)
					if runtime.buffs < runtime.MAX_BUFF:
						draw_line(project(channel) - Vector2(0, 19), project(leader) - Vector2(0, 19),
							Color(BRICK, 0.35 + power * 0.4), 1.4 + power, true)
					mark(channel, "＋", GOLD)
