extends Node2D
## Screen-space level-up ceremony. A field-owned clock drives this overlay so
## pausing, multiple levels and scene changes cannot leave independent tweens.
## Place under an unshaken CanvasLayer (below menus). shake_offset() is given in
## viewport pixels: the camera owner, not the effect, applies it to the world.

const REDRAW := preload("res://scripts/run/combat_redraw.gd")
const CEREMONY_SECONDS := 1.08
const CAPTION_HOLD_SECONDS := 3.0
const CAPTION_FADE_SECONDS := 0.26
const DURATION := CAPTION_HOLD_SECONDS + CAPTION_FADE_SECONDS
const SHAKE_SECONDS := 0.48
const MAX_SHAKE_PIXELS := 5.8
const INK := Color("#34271e")
const AMBER := Color("#da9d56")
const BRASS := Color("#f5c27c")
const BONE := Color("#fff2cc")
const GAME_FONT := preload("res://ui/theme.tres")
const RING_STEPS := 48
const PARTICLES := 18

var source_field: Node2D
var elapsed := DURATION
var from_level := 1
var current_level := 1
var points_gained := 0


func setup(source: Node2D) -> void:
	source_field = source
	visible = false


func play(level: int, points: int = 1) -> void:
	var chaining := is_active() and level == current_level + 1
	if not chaining:
		from_level = maxi(1, level - 1)
		points_gained = 0
	current_level = maxi(1, level)
	points_gained += maxi(0, points)
	elapsed = 0.0
	show()
	REDRAW.request(self)


func is_active() -> bool:
	return elapsed < DURATION


func is_ceremony_active() -> bool:
	return elapsed < CEREMONY_SECONDS


func caption_lines() -> PackedStringArray:
	var reward := "技能点 +%d" % points_gained
	if is_instance_valid(source_field) and source_field.get("quality_battle") != null:
		reward = "符文选择 +%d" % points_gained if points_gained > 0 else "符文已提前领取"
	return PackedStringArray(["Lv.%d → Lv.%d" % [from_level, current_level], reward])


func caption_strength() -> float:
	return smoothstep(0.03, 0.18, elapsed) * (1.0 - smoothstep(CAPTION_HOLD_SECONDS, DURATION, elapsed))


func advance(delta: float) -> void:
	if not is_active():
		return
	elapsed = minf(DURATION, elapsed + maxf(0.0, delta))
	if not is_active():
		hide()
	REDRAW.request(self)


func shake_offset() -> Vector2:
	if not is_active() or elapsed >= SHAKE_SECONDS:
		return Vector2.ZERO
	# One localized hit, not a sine-shake for the whole ceremony. Screen-pixel
	# amplitude is identical before either camera converts to its own units.
	var hit := smoothstep(0.0, 0.030, elapsed)
	var tail := pow(1.0 - clampf(elapsed / SHAKE_SECONDS, 0.0, 1.0), 2.15)
	var recoil := Vector2(sin(elapsed * 72.0 + 0.35), cos(elapsed * 87.0 + 1.18) * 0.64)
	return (recoil * (MAX_SHAKE_PIXELS * hit * tail)).limit_length(MAX_SHAKE_PIXELS)


func _draw() -> void:
	if not is_active() or not is_instance_valid(source_field):
		return
	var actor := source_field.get("player") as Node2D
	if not is_instance_valid(actor):
		return
	var hd := source_field.get("hd_view") as CanvasLayer
	if not is_instance_valid(hd) or not is_instance_valid(hd.get("world_view")):
		hd = null
	var inverse_canvas := get_global_transform_with_canvas().affine_inverse()
	var center := _project(actor, hd, Vector2.ZERO, inverse_canvas)
	if not center.is_finite():
		return
	var layout := source_field.get_viewport().get_visible_rect()
	var pixels_per_step := clampf(_project(actor, hd, Vector2(60.0, 0.0), inverse_canvas).distance_to(center) / 60.0, 0.72, 2.0)
	if is_ceremony_active():
		_seal(actor, hd, inverse_canvas, center)
		_rising_ink(center, pixels_per_step)
	_caption(center, layout, inverse_canvas, pixels_per_step)


func _project(actor: Node2D, hd: CanvasLayer, at: Vector2, inverse_canvas: Transform2D) -> Vector2:
	if is_instance_valid(hd):
		return inverse_canvas * hd.screen_at(actor.position + at)
	var scene_parent := actor.get_parent() as Node2D
	var world_at: Vector2 = scene_parent.to_global(actor.position + at) if is_instance_valid(scene_parent) else actor.global_position + at
	return inverse_canvas * (actor.get_canvas_transform() * world_at)


func _circle(actor: Node2D, hd: CanvasLayer, inverse_canvas: Transform2D, radius: float, start_angle := 0.0, sweep := TAU, resolution := RING_STEPS) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(resolution + 1):
		var theta := start_angle + float(index) * sweep / float(resolution)
		points.append(_project(actor, hd, Vector2.from_angle(theta) * radius, inverse_canvas))
	return points


func _seal(actor: Node2D, hd: CanvasLayer, inv: Transform2D, center: Vector2) -> void:
	var bloom := _ease_out(clampf(elapsed / 0.34, 0.0, 1.0))
	var intensity := smoothstep(0.0, 0.040, elapsed) * (1.0 - smoothstep(0.40, 0.94, elapsed))
	if intensity <= 0.002:
		return
	var radius := lerpf(12.0, 64.0, bloom)
	var outer := _circle(actor, hd, inv, radius)
	var inner := _circle(actor, hd, inv, radius * 0.72)
	# A projected ring may fold across a terrace lip. Keep its highlights
	# and text, but omit a fill that would ask the canvas to triangulate
	# a self-intersecting path (the outline itself closes normally).
	var fill := inner.slice(0,-1)
	_safe_seal_fill(fill,_ink(AMBER,intensity*0.065))
	draw_polyline(outer, _ink(INK, intensity * 0.82), 6.4, true)
	draw_polyline(outer, _ink(BRASS, intensity * 0.99), 3.1, true)
	draw_polyline(inner, _ink(AMBER, intensity * 0.76), 1.6, true)
	var relay := smoothstep(0.15, 0.25, elapsed) * (1.0 - smoothstep(0.44, 0.74, elapsed))
	if relay > 0.005:
		var relay_radius := radius * lerpf(1.0, 1.60, _ease_out(clampf((elapsed - 0.15) / 0.59, 0.0, 1.0)))
		draw_polyline(_circle(actor, hd, inv, relay_radius), _ink(AMBER, relay * 0.62), 1.0, true)
	for index in range(12):
		var twist := TAU * float(index) / 12.0 + 0.10
		var normal := Vector2.from_angle(twist)
		var tangent := normal.orthogonal()
		if index % 3 == 0:
			var d := normal * (radius + 3.5)
			var corners := PackedVector2Array([
				_project(actor, hd, d + normal * 7.0, inv),
				_project(actor, hd, d + tangent * 5.0, inv),
				_project(actor, hd, d - normal * 6.0, inv),
				_project(actor, hd, d - tangent * 5.0, inv),
			])
			_safe_seal_fill(corners,_ink(BONE,intensity*0.92))
			corners.append(corners[0])
			draw_polyline(corners, _ink(INK, intensity * 0.71), 1.7, true)
		else:
			var d := normal * (radius * 0.89)
			var a := _project(actor, hd, d, inv)
			var b := _project(actor, hd, d + tangent * (4.0 if index % 2 == 0 else -4.0) + normal * 3.0, inv)
			draw_line(a, b, _ink(BRASS, intensity * 0.83), 1.45, true)
	if elapsed < 0.30:
		var ember := smoothstep(0.010, 0.05, elapsed) * (1.0 - smoothstep(0.11, 0.30, elapsed))
		draw_circle(center, 3.0 + 5.0 * bloom, _ink(BONE, ember * 0.78), true, -1.0, true)


func _safe_seal_fill(points: PackedVector2Array, tint: Color) -> void:
	if points.size() < 3:
		return
	for p: Vector2 in points:
		if not p.is_finite():
			return
	if not Geometry2D.triangulate_polygon(points).is_empty():
		draw_colored_polygon(points,tint)


func _rising_ink(center: Vector2, scale_: float) -> void:
	var t := elapsed
	var beam := smoothstep(0.028, 0.105, t) * (1.0 - smoothstep(0.35, 0.67, t))
	var height := lerpf(34.0, 141.0, _ease_out(clampf(t / 0.32, 0.0, 1.0))) * scale_
	# Leave an aperture for Lilita's silhouette, framing her with fractured
	# amber shafts. The center isn't a fullscreen flash or a solid healing blob.
	if beam > 0.004:
		for side in [-1.0, 1.0]:
			var tap: Vector2 = center + Vector2(side * 17.0, -1.0) * scale_
			var edge: Vector2 = center + Vector2(side * 46.0, -7.0) * scale_
			var top: Vector2 = center + Vector2(side * lerpf(30.0, 39.0, t), -height / scale_) * scale_
			draw_colored_polygon(PackedVector2Array([tap, edge, top]), _ink(AMBER, 0.27 * beam))
			var mid := top.lerp(edge, 0.15)
			draw_colored_polygon(PackedVector2Array([tap, mid, top.lerp(tap, 0.23)]), _ink(BRASS, 0.48 * beam))
			for index in range(3):
				var stem: Vector2 = center + Vector2(side * (24.0 + index * 7.0), 0.0) * scale_
				var peak: Vector2 = stem + Vector2(side * (4.0 + index * 5.0) * scale_, -height * (0.78 - index * 0.15))
				_taper_line(stem, peak, (3.3 - index * 0.6) * scale_, _ink(BONE if index == 0 else BRASS, beam * (0.88 - index * 0.17)))
	# One localized star flare announces the crest. Keep it above the shoulders
	# and below the label, not in front of the player's face.
	var crest := smoothstep(0.056, 0.145, t) * (1.0 - smoothstep(0.23, 0.52, t))
	if crest > 0.002:
		var origin := center + Vector2(0.0, -56.0 - _ease_out(t / 0.52) * 14.0) * scale_
		var r := lerpf(9.5, 17.5, _ease_out(t / 0.52)) * scale_
		var star := PackedVector2Array()
		for point in range(8):
			var axis := Vector2.from_angle(TAU * float(point) / 8.0)
			var extent := (r if point % 2 == 0 else r * 0.24) * (1.12 if point % 4 == 2 else 1.0)
			star.append(origin + axis * extent)
		draw_colored_polygon(star, _ink(BRASS, crest * 0.98))
		star.append(star[0])
		draw_polyline(star, _ink(INK, crest * 0.64), 1.8, true)
		_diamond(origin, 4.4 * scale_, _ink(BONE, crest * 0.99))
	for index in range(PARTICLES):
		var seed := float(index)
		var begin := _sample(seed + 10.0) * 0.135 + 0.035
		var duration := lerpf(0.39, 0.82, _sample(seed + 19.0))
		var p := (t - begin) / duration
		if p < 0.0 or p >= 1.0:
			continue
		var alpha := smoothstep(0.0, 0.13, p) * (1.0 - smoothstep(0.50, 1.0, p))
		var drift := _ease_out(p)
		var direction := -1.0 if index % 2 == 0 else 1.0
		var across := direction * lerpf(16.0, 48.0, _sample(seed + 73.0))
		var rise := lerpf(68.0, 151.0, _sample(seed + 31.0))
		var at := center + Vector2(across * (0.74 + drift * 0.48) + sin(p * 5.0 + seed) * 5.0, -8.0 - rise * drift) * scale_
		var hue := BONE if index % 4 == 0 else BRASS
		var size_ := lerpf(1.0, 3.0, _sample(seed + 58.0)) * scale_
		if index % 3 == 0:
			_diamond(at, size_, _ink(hue, alpha * 0.94))
		else:
			_taper_line(at + Vector2(-direction * 0.9, 3.0) * scale_, at + Vector2(direction * 1.0, -size_ * 2.2), size_ * 0.83, _ink(hue, alpha * 0.78))


func _caption(center: Vector2, viewport_rect: Rect2, inv: Transform2D, scale_: float) -> void:
	var strength := caption_strength()
	if strength <= 0.003:
		return
	var font: Font = GAME_FONT.default_font
	if font == null:
		font = ThemeDB.fallback_font
	var lines := caption_lines()
	var title := lines[0]
	var size_ := 30
	var ascent := font.get_ascent(size_)
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var tl := inv * (viewport_rect.position + Vector2(12.0, 44.0))
	var br := inv * (viewport_rect.end - Vector2(12.0, 55.0))
	var rise := 15.0 * _ease_out(clampf((elapsed - 0.10) / 0.37, 0.0, 1.0))
	var offset := Vector2(0.0, -maxf(78.0, 88.0 * scale_) - rise)
	var draw_center := center + offset
	draw_center = draw_center.clamp(tl + Vector2(width * 0.5 + 20.0, ascent), br - Vector2(width * 0.5 + 20.0, 10.0))
	_label(font, draw_center, title, size_, width, BONE, strength)
	for side in [-1.0, 1.0]:
		var mark: Vector2 = draw_center + Vector2(side * (width * 0.5 + 13.0), -7.0)
		_diamond(mark, 3.8, _ink(BRASS, strength * 0.90))
	var note := lines[1]
	var note_size := 18
	var note_width := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, note_size).x
	_label(font, draw_center + Vector2(0.0, 25.0), note, note_size, note_width, BRASS, strength)


func _label(font: Font, center: Vector2, caption: String, size_: int, width: float, color: Color, strength: float) -> void:
	var at := center - Vector2(width * 0.5, 0.0)
	draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 6, _ink(INK, strength * 0.95))
	draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, _ink(color, strength))


func _taper_line(from: Vector2, to: Vector2, width: float, color: Color) -> void:
	var n := (to - from).normalized().orthogonal() * width * 0.5
	draw_colored_polygon(PackedVector2Array([from - n, from + n, to]), color)


func _diamond(center: Vector2, size_: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center - Vector2(0.0, size_ * 1.5), center + Vector2(size_, 0.0),
		center + Vector2(0.0, size_ * 1.5), center - Vector2(size_, 0.0),
	]), color)


static func _sample(seed: float) -> float:
	return fposmod(sin(seed * 43.413 + 15.67) * 31837.453, 1.0)


static func _ease_out(p: float) -> float:
	return 1.0 - pow(1.0 - p, 2.5)


static func _ink(color: Color, weight: float) -> Color:
	return Color(color, clampf(weight, 0.0, 1.0))
