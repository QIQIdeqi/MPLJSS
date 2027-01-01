extends Control

const INPUT_HINT := preload("res://scripts/hd2d/input_hint.gd")
const BINDINGS := preload("res://scripts/settings/controls.gd")
## Region topology and projected in-world markers. As in the shipped HUD,
## the minimap is display only and does not intercept input.
const COMPASS := preload("res://ui/combat/apothecary_instrument.gd")
const BOSS_COLOR := Color("#e4bd77")
const RETURN_COLOR := Color("#8ec9bb")
const ELITE_COLOR := Color("#e39b85")
const PAPER := Color("#efe0ba")
const LIGHT := Color("#aeb9a4")
const DARK := Color("#151f1b")
const ROAD := Color("#ad9d73")
const GATE_RADIUS := 115.0

var field: Node2D
var atlas := false
var retry := false
var elapsed := 0.0
var _font: Font

func setup(source: Node2D) -> void:
	field = source
	name = "ExpeditionAtlas"
	z_index = 18
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	queue_redraw()

func _process(dt: float) -> void:
	elapsed += dt
	if is_instance_valid(field):
		queue_redraw()

func toggle_atlas() -> void:
	atlas = not atlas
	queue_redraw()

func show_retry() -> void:
	retry = true
	queue_redraw()

static func draw_minimap(target: Control, field_: Node2D) -> void:
	if target.size.x < 40.0 or field_.layout.is_empty():
		return
	target.draw_rect(Rect2(Vector2.ZERO, target.size), DARK)
	_draw_terrain(target, field_, COMPASS.page_frame(target.size, field_.layout.bounds.size), true)

static func _map_at(at: Vector2, source: Rect2, draw_rect_: Rect2) -> Vector2:
	var scale_ := minf(draw_rect_.size.x / source.size.x, draw_rect_.size.y / source.size.y)
	var offset := (draw_rect_.size - source.size * scale_) * 0.5
	return draw_rect_.position + offset + (at - source.position) * scale_

static func _map_rect(rect: Rect2, source: Rect2, frame: Rect2) -> Rect2:
	var p := _map_at(rect.position, source, frame)
	return Rect2(p, _map_at(rect.end, source, frame) - p)

static func _draw_terrain(c: Control, f: Node2D, frame: Rect2, compact: bool) -> void:
	var map: Dictionary = f.layout
	var source: Rect2 = map.bounds
	var font := c.get_theme_default_font()
	for room: Dictionary in map.areas:
		var explored: bool = f.discovered.has(String(room.id))
		var r := _map_rect(room.rect, source, frame)
		var fill := Color("#425c4d") if explored else Color("#304039")
		if room.kind == "arena":
			fill = Color("#604650") if explored else Color("#3b3039")
		c.draw_rect(r, fill)
		c.draw_rect(r, Color("#9aa188") if explored else Color("#657263"), false, 1.0)
	for road: Dictionary in map.roads:
		var r := _map_rect(road.rect, source, frame)
		c.draw_rect(r, ROAD if f.discovered.has(String(road.a)) and f.discovered.has(String(road.b)) else Color("#6a6750"))
	for block: Rect2 in map.obstacles:
		c.draw_rect(_map_rect(block, source, frame), DARK.lightened(.06))
	if not compact:
		for room: Dictionary in map.areas:
			var p := _map_at(room.center, source, frame)
			var label := String(room.label)
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			c.draw_string(font, p - Vector2(tw * 0.5, 9), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, PAPER)
		for gate: Dictionary in map.gates:
			if gate.kind == "boss":
				var dst: Dictionary = f.area_index.get(String(gate.target), {})
				if dst.is_empty():
					continue
				var from := _map_at(gate.position, source, frame)
				var to := _map_at(dst.center, source, frame)
				c.draw_dashed_line(from, to, Color(BOSS_COLOR, 0.38), 1.1, 6.0, true, true)
	for mark: Dictionary in map.elites:
		var p := _map_at(mark.position, source, frame)
		c.draw_circle(p, 2.1 if compact else 4.0, ELITE_COLOR, false, 1.3, true)
	for gate: Dictionary in map.gates:
		var p := _map_at(gate.position, source, frame)
		var tint := BOSS_COLOR if gate.kind == "boss" else RETURN_COLOR
		if f.cleared_bosses.has(String(gate.id)):
			tint = Color("#809786")
		if not compact or gate.kind == "boss":
			_diamond(c, p, 3.2 if compact else 6.0, tint)
	var player_at := _map_at(f.player.position, source, frame)
	if compact:
		COMPASS.draw_player(c, player_at, f.player.direction)
	else:
		c.draw_circle(player_at, 6.0, Color("#fff4c8"), true, -1, true)

static func _diamond(c: Control, at: Vector2, radius: float, tint: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([at + Vector2.UP * radius, at + Vector2.RIGHT * radius,
		at + Vector2.DOWN * radius, at + Vector2.LEFT * radius]), tint)

func hud_region() -> String:
	var zone: Dictionary = field.area_index.get(field.current_area, {})
	return String(zone.get("label", "区域之间 · 沿道路前进"))

func hud_details() -> String:
	return "灰渡远征 · 技术验证 · %s · #%d\n%s 拓扑图  ·  F6 重开  ·  F7/F8 换种子" % [String(field.layout.variant), int(field.layout.seed), BINDINGS.label("world_map")]

func _draw() -> void:
	if not is_instance_valid(field) or field.layout.is_empty() or _font == null:
		return
	if not atlas and not retry:
		_draw_world_marks()
	if atlas:
		_draw_atlas()
	if retry:
		var box := Rect2(size * .5 - Vector2(220, 48), Vector2(440, 96))
		draw_rect(box, Color(DARK, .97))
		draw_rect(box, ELITE_COLOR, false, 1.5)
		draw_string(_font, box.position + Vector2(25, 38), "本次远征结束", HORIZONTAL_ALIGNMENT_LEFT, -1, 27, PAPER)
		draw_string(_font, box.position + Vector2(25, 72), "F6 重新跑图  /  F7 换一种路线", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, LIGHT)

func _draw_atlas() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#101814df"))
	var frame := Rect2(size * Vector2(.08, .13), size * Vector2(.84, .74))
	draw_rect(frame, DARK)
	draw_rect(frame, LIGHT.darkened(.35), false, 1.5)
	draw_string(_font, frame.position + Vector2(20, 30), "远征拓扑 / %s / #%d" % [String(field.layout.variant), int(field.layout.seed)], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
	var topology := frame.grow(-20)
	topology.position.y += 24
	topology.size.y -= 58
	_draw_terrain(self, field, topology, false)
	draw_string(_font, frame.end - Vector2(frame.size.x - 20, 15), "浅色道路   /   金色首领门   /   橙色精英场   /   白点当前位置   ·   " + BINDINGS.label("world_map") + " 关闭", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, LIGHT)

func _draw_world_marks() -> void:
	for point: Dictionary in field.encounter.warning_points:
		var at: Vector2 = point.position
		if field.player.position.distance_to(at) > 540.0:
			continue
		var a: Vector2 = field.screen_at(at)
		var tint := ELITE_COLOR if bool(point.elite) else BOSS_COLOR
		var strength := 1.0 - clampf(float(point.remaining) / 0.90, 0.0, 1.0)
		draw_arc(a, lerpf(28.0, 14.0, strength), 0.0, TAU, 30, Color(tint, 0.45 + strength * 0.50), 1.75, true)
		_diamond(self, a, 3.4, Color(tint, 0.42 + strength * 0.52))
	for gate: Dictionary in field.layout.gates:
		var at: Vector2 = gate.position
		if field.player.position.distance_to(at) > GATE_RADIUS:
			continue
		var pt: Vector2 = field.screen_at(at) - Vector2(0, 76)
		if not Rect2(Vector2(5, 5), size - Vector2(10, 10)).has_point(pt):
			continue
		var tint := BOSS_COLOR if gate.kind == "boss" else RETURN_COLOR
		var near: bool = field.nearest_gate == gate
		_mark(pt, String(gate.label), tint, near)
	for mark: Dictionary in field.layout.elites:
		var p: Vector2 = mark.position
		if field.player.position.distance_to(p) > 225:
			continue
		var state: Dictionary = field.encounter.elite_states.get(String(mark.id), {})
		if state.get("state", "") in ["cleared", "complete", "defeated", "done"]:
			continue
		var pt: Vector2 = field.screen_at(p) - Vector2(0, 52)
		if Rect2(Vector2(5, 5), size - Vector2(10, 10)).has_point(pt):
			_mark(pt, "精英场", ELITE_COLOR, false)

func _mark(pt: Vector2, content: String, tint: Color, bold: bool) -> void:
	var font_px := 17 if bold else 14
	var extent := _font.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
	var icon := INPUT_HINT.width(get_theme_default_font(), "@interact") + 7 if bold else 0
	var width := extent + icon + 22
	var center := pt - Vector2(0, 7)
	center.x = clampf(center.x, width * 0.5 + 3, size.x - width * 0.5 - 3)
	var box := Vector2(width, 39 if bold else 28)
	var rect := Rect2(center - box * 0.5, box)
	draw_rect(rect, Color(DARK, .92 if bold else .76))
	_diamond(self, Vector2(pt.x, rect.end.y + 5), 4.5, tint)
	if bold:
		INPUT_HINT.draw(self, Vector2(rect.position.x + 11, center.y), "@interact")
	draw_string(_font, Vector2(rect.position.x + 11 + icon, center.y + 6), content, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, tint)
