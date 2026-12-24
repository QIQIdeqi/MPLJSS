extends Node2D
## One draw list on the Interface canvas. The combat owner advances the clock.
## Never spawns actors, mutates combat state or initiates a hit.
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const LIMIT := 40
const PER_STEP := 24
const MAX_CONTACTS := 8
const DECORATIONS := ["impact", "status", "cast", "heal", "echo"]
const MAX_DECORATIONS := 14
const MAX_TIME := 5.0
const MAX_RADIUS := 384.0
const EVENTS := ["cast", "flight", "impact", "beam", "fan", "ring", "orbit",
		"zone", "sigil", "status", "heal", "burst", "echo", "return", "trail"]
# Existing transparent 6 × 4 PixelFX sheets, see art/vfx/simple_family/NOTICE.md.
const START := [
	preload("res://art/vfx/family/starfire/cast_glint.png"),
	preload("res://art/vfx/family/tide/cast_glint.png"),
	preload("res://art/vfx/family/crystal/cast_glint.png"),
	preload("res://art/vfx/family/aether/cast_glint.png"),
]
const CONTACT := [
	preload("res://art/vfx/family/starfire/contact_spark.png"),
	preload("res://art/vfx/family/tide/contact_spark.png"),
	preload("res://art/vfx/family/crystal/contact_spark.png"),
	preload("res://art/vfx/family/aether/contact_spark.png"),
]
const WATER := preload("res://art/vfx/simple_family/water_crown.png")
const FROST := preload("res://art/vfx/simple_family/frost_petals.png")
const WISP := preload("res://art/vfx/simple_family/mana_wisp.png")
const ICE := preload("res://art/vfx/simple_family/water_shutter.png")
const FLAME := preload("res://art/vfx/simple_family/oil_column.png")
const ROOT := preload("res://art/vfx/simple_family/vital_root.png")
const SEAL := preload("res://art/vfx/simple_family/wax_seal.png")
const MINT := Color("#97ffd1")


class Mark:
	const EMPTY_STATE := {}
	var name: String
	var style: ART.Style
	var status: String
	var source: Vector2
	var goal: Vector2
	var radius: float
	var time := 0.0
	var duration: float
	var count: int
	var turns: float
	var phase: float
	var spread: float
	var state: Dictionary = EMPTY_STATE
	var generation := -1
	var actor: Node2D
	var life := -1
	var follows := false
	var path := PackedVector2Array()

	func alive() -> bool:
		if follows and (not is_instance_valid(actor) or actor.is_queued_for_deletion()
				or not actor.is_inside_tree() or not actor.visible
				or (life != -1 and actor.life_id != life)):
			return false
		if state.get("finished", false) or state.get("_pool_generation", -1) != generation:
			return false
		return time < duration

	func wave_radius() -> float:
		var t := time / duration
		return radius * (t if name == "ring" else 1.0 - pow(1.0 - t, 3.0))

	func target() -> Vector2:
		if follows and status not in ["push", "pull"]:
			return actor.position
		if state.get("pos") is Vector2:
			return state.pos
		if name in ["flight", "return"]:
			return source.lerp(goal, time / duration)
		return goal


var _field: Node2D
var _world: Node
var _live: Array[Mark] = []
var _idle: Array[Mark] = []
var _styles: Dictionary[int, ART.Style] = {}
var _contacts := 0
var _issued := 0
var _decorations := 0
var _density := 1.0
var _flash := 1.0
var _preview := false
var _ground: Transform2D
var _center: Vector2
var _scale := 1.0


func setup(field: Node2D) -> void:
	clear()
	_field = field
	_world = null
	_preview = field == null
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 0 if _preview else -1
	refresh_quality()


func refresh_quality() -> void:
	_density = QUALITY.current().decorative_density
	var settings := get_node_or_null("/root/GameSettings") if is_inside_tree() else null
	var low: bool = settings != null and settings.read_value("graphics", "workshop_low_flash", false) == true
	_flash = 0.30 if low else 1.0


func clear() -> void:
	_live.clear()
	_idle.clear()
	_styles.clear()
	_issued = 0
	_decorations = 0
	_contacts = 0
	queue_redraw()


func _exit_tree() -> void:
	clear()
	_field = null
	_world = null


func active_count() -> int:
	return _live.size()


func _recycle(index: int) -> void:
	# A projectile's state may still be in its grace interval. Drop our
	# reference without clearing that shared dictionary or touching its ID.
	var m := _live[index]
	_live.remove_at(index)
	m.state = Mark.EMPTY_STATE
	m.actor = null
	m.generation = -1
	m.life = -1
	m.follows = false
	m.time = 0.0
	m.path.clear()
	m.style = null
	_idle.append(m)


func _style(spec: Dictionary) -> ART.Style:
	var key := ART.Style.key_for(spec)
	if not _styles.has(key):
		if _styles.size() >= ART.LIMIT:
			_styles.clear()
		_styles[key] = ART.Style.new(spec)
	return _styles[key]


static func bounded(value: Variant, fallback: float, low: float, high: float) -> float:
	if (value is int or value is float) and is_finite(value):
		return clampf(value, low, high)
	return fallback


func emit_event(spec: Dictionary, event: String, from: Vector2, to: Vector2,
		seconds: float, radius_px := 0.0, extra: Dictionary = {}) -> void:
	if _issued >= PER_STEP or event not in EVENTS or not from.is_finite() or not to.is_finite():
		return
	if not is_finite(seconds) or not is_finite(radius_px) or seconds <= 0.0 or radius_px < 0.0:
		return
	# Keep room for one visual per active cast, even on a large pulse.
	if event in DECORATIONS and _decorations >= MAX_DECORATIONS:
		return
	if event == "impact":
		if _contacts >= MAX_CONTACTS:
			return
		for other in _live:
			if other.name == "impact" and other.time < 0.08 and other.goal.distance_squared_to(to) < 36.0:
				return
		_contacts += 1
	if event == "status" and spec.get("status", "none") not in ["slow", "freeze", "root", "burn", "push", "pull"]:
		return
	# A field outline or incoming projectile outranks residual contact sparks.
	if _live.size() == LIMIT:
		var disposable := _live.find_custom(func(x: Mark) -> bool: return x.name in DECORATIONS)
		if disposable < 0 or event in DECORATIONS:
			return
		_recycle(disposable)
	var m: Mark = _idle.pop_back() if not _idle.is_empty() else Mark.new()
	m.name = event
	m.style = _style(spec)
	m.status = spec.status if event == "status" else ""
	m.source = from
	m.goal = to
	m.radius = minf(MAX_RADIUS, radius_px)
	m.duration = clampf(seconds, 0.016, MAX_TIME)
	m.count = int(bounded(extra.get("count"), 1.0, 1.0, 6.0))
	m.turns = bounded(extra.get("turns"), 1.0, 0.5, 4.0)
	m.phase = fposmod(bounded(extra.get("phase"), 0.0, -TAU * 16, TAU * 16), TAU)
	m.spread = deg_to_rad(bounded(extra.get("angle_deg"), 64.0, 10.0, 170.0))
	if extra.get("state") is Dictionary:
		m.state = extra.state
		m.generation = int(m.state.get("_pool_generation", -1))
	if typeof(extra.get("actor")) == TYPE_OBJECT and is_instance_valid(extra.actor) and extra.actor is Node2D:
		m.actor = extra.actor
		m.follows = true
		if "life_id" in m.actor:
			m.life = m.actor.life_id
	if event in ["flight", "return"]:
		m.path.append(from)
	_issued += 1
	if event in DECORATIONS:
		_decorations += 1
	_live.append(m)
	queue_redraw()


func advance(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	_contacts = 0
	_issued = 0
	_decorations = 0
	if _live.is_empty():
		return
	for i in range(_live.size() - 1, -1, -1):
		var m := _live[i]
		m.time += delta
		if not m.alive():
			_recycle(i)
			continue
		var at := m.target()
		if not at.is_finite():
			_recycle(i)
			continue
		if not m.path.is_empty() and at.distance_squared_to(m.path[-1]) > 16.0:
			m.path.append(at)
			if m.path.size() > 9:
				m.path.remove_at(0)
	queue_redraw()


func _project(point: Vector2, height := 0.0) -> Vector2:
	if _preview:
		return point * Vector2(1.0, 0.54) - Vector2(0, height * 58.0)
	if is_instance_valid(_world):
		return _world.screen_at(point, height)
	return _field.get_global_transform_with_canvas() * point - Vector2(0, height * 80.0)


func _draw() -> void:
	if _live.is_empty() or (not _preview and not is_instance_valid(_field)):
		return
	if not _preview:
		var view: Node = _field.get("hd_view")
		_world = view.world_view if is_instance_valid(view) else null
	for m in _live:
		if not m.alive():
			continue
		var at := m.target()
		if not at.is_finite():
			continue
		_center = at
		var foot := _project(at)
		if not foot.is_finite():
			continue
		# Measure a local tangent plane using the same camera as the battle.
		var x := (_project(at + Vector2(40, 0)) - foot) / 40.0
		var y := (_project(at + Vector2(0, 40)) - foot) / 40.0
		if not x.is_finite() or not y.is_finite():
			continue
		_ground = Transform2D(x, y, foot)
		_scale = 0.92 if _preview else clampf(maxf(x.length(), y.length()), 0.65, 1.7)
		var t := m.time / m.duration
		match m.name:
			"cast": _cast(m, t)
			"flight", "return": _flight(m, at, t)
			"impact": _impact(m, at, t)
			"echo": _echo(m, at, t)
			"beam": _beam(m, t)
			"fan": _fan(m, t)
			"orbit": _orbit(m, t)
			"ring", "burst": _wave(m, t)
			"zone", "sigil", "trail": _zone(m, t)
			"heal": _heal(m, at, t)
			"status": _status(m, at, t)


func _sheet(tex: Texture2D, center: Vector2, span: Vector2, t: float,
		tint := Color.WHITE, angle := 0.0) -> void:
	var size := tex.get_size() / Vector2(6, 4)
	var frame := clampi(floori(t * 24.0), 0, 23)
	var region := Rect2(Vector2(frame % 6, frame / 6) * size, size)
	draw_set_transform(center, angle)
	draw_texture_rect_region(tex, Rect2(-span * 0.5, span), region, tint)
	draw_set_transform(Vector2.ZERO)


func _stamp(s: ART.Style, at: Vector2, size: float, alpha := 1.0, angle := 0.0) -> void:
	var side := Vector2.ONE * size * _scale
	if size > 12.0 and _density > 0.4:
		draw_texture_rect(ART.halo(), Rect2(at - side * 1.65, side * 3.3), false,
				Color(s.mid, alpha * 0.69 * _flash))
	draw_set_transform(at, angle)
	draw_texture_rect(ART.emblem(s), Rect2(-side * 0.5, side), false, Color(Color.WHITE, alpha))
	draw_set_transform(Vector2.ZERO)


func _flare(at: Vector2, span: float, tint: Color, alpha: float) -> void:
	draw_line(at - Vector2(span, 0), at + Vector2(span, 0), Color(tint, alpha), 2)
	draw_line(at - Vector2(0, span * 1.5), at + Vector2(0, span * 1.5), Color(tint, alpha), 2)
	draw_rect(Rect2(at - Vector2.ONE * 1.5, Vector2.ONE * 3), Color(ART.WHITE, alpha))


func _strand(s: ART.Style, path: PackedVector2Array, width: float, alpha: float) -> void:
	if path.size() < 2 or alpha < 0.01:
		return
	draw_polyline(path, Color(s.base, alpha * 0.65), width + 3.0)
	draw_polyline(path, Color(s.mid, alpha), width + 1.0)
	draw_polyline(path, Color(s.accent, alpha * 0.94), maxf(1.0, width * 0.44))


func _on_floor(offset: Vector2) -> Vector2:
	# Use the actual perspective and the terrain for collision outlines and
	# orbit heads. The cheaper tangent plane is reserved for decoration.
	if is_instance_valid(_world):
		return _project(_center + offset)
	return _ground * offset


func _arc(radius: float, a := 0.0, b := TAU, steps := 28, exact := false) -> PackedVector2Array:
	var path := PackedVector2Array()
	for j in steps + 1:
		var p := Vector2.from_angle(lerpf(a, b, float(j) / steps)) * radius
		path.append(_on_floor(p) if exact else _ground * p)
	return path


func _ribbon(m: Mark, a: Vector2, b: Vector2, width: float, alpha: float) -> void:
	var s := m.style
	var normal := a.direction_to(b).orthogonal()
	var main := PackedVector2Array()
	var echo := PackedVector2Array()
	var phase := s.seed % 53 + m.time * 15.0
	for j in 13:
		var u := j / 12.0
		var p := a.lerp(b, u)
		var bend := sin(PI * u)
		var tilt := 0.0
		match s.trail:
			"ribbon":
				tilt = sin(phase + u * 5.0) * 6.0
			"helix":
				tilt = cos(phase + u * 12.0) * 5.0
				echo.append(p - normal * tilt * bend)
			"lightning":
				tilt = sin(floorf(phase) * 7.0 + 8.51 * j) * 6.0
			"spark":
				if j % 3 == 1:
					_flare(p + normal * sin(phase + j * 8.0) * 6.0, 2.0, s.light, alpha)
		main.append(p + normal * tilt * bend)
	if not echo.is_empty():
		draw_polyline(echo, Color(s.light, alpha * 0.72), 2.0)
	_strand(s, main, width, alpha)


func _cast(m: Mark, t: float) -> void:
	var s := m.style
	var at := _project(m.source, 0.25)
	var facing := at.direction_to(_project(m.goal, 0.25))
	if facing.is_zero_approx():
		facing = Vector2.RIGHT
	var normal := facing.orthogonal()
	var extent := 64.0 * _scale * (1.0 - t * 0.52)
	var alpha := 1.0 - smoothstep(0.4, 1.0, t)
	_sheet(START[s.family], at, Vector2.ONE * extent, t * 0.72, Color(Color.WHITE, alpha * _flash * 0.65))
	# The same glint closes into a different silhouette before each release.
	match s.shape:
		"bolt":
			for side: float in [-1, 1]:
				var wing := at + normal * extent * 0.28 * side
				_strand(s, [wing, at + facing * 20], 1.5, alpha)
			_stamp(s, at + facing * 20, 19, alpha)
		"beam":
			for side: float in [-1, 1]:
				var rail := at + normal * extent * 0.21 * side
				_strand(s, [rail, rail + facing * 26], 1.5, alpha)
				_stamp(s, rail + facing * 26, 12, alpha)
		"fan":
			for i in 5:
				var axis := facing.rotated((i - 2.0) * (0.22 + 0.14 * t))
				_stamp(s, at + axis * 32, 13.0, alpha, axis.angle())
		"ring":
			var foot := _project(m.source)
			for j in 2:
				draw_arc(foot, 7 + 7 * j + 10 * t, 0, TAU, 16, Color(s.light, alpha), 1.5)
		"field", "sigil":
			var angle := -PI * 0.5 + t
			var sides := 3 if s.shape == "sigil" else 6
			var trace := PackedVector2Array()
			for j in sides + 1:
				var tip := at + Vector2.from_angle(angle + TAU * j / sides) * extent * 0.47
				trace.append(tip)
				if j < sides:
					_stamp(s, tip, 10, alpha)
			_strand(s, trace, 1.0, alpha)
		"chain":
			var joint := at + facing * 13 + normal * 9
			var head := at + facing * 33 - normal * 5
			_strand(s, [at, joint, joint - normal * 16, head], 1.5, alpha)
			_stamp(s, head, 15.0, alpha)
		"orbit":
			for j in 3:
				var angle := t * 2.0 + TAU * j / 3
				_stamp(s, at + Vector2.from_angle(angle) * (18 + t * 16), 14.0, alpha, angle)
		"trail":
			for j in 3:
				var dot := _project(m.source) - facing * (8 + j * 13) + normal * (j % 2) * 6
				_stamp(s, dot, 15.0 - j * 2, alpha)
		"ward":
			for side: float in [-1, 1]:
				_plus(at + Vector2(18 * side, -21 * t), 5, alpha)
			draw_arc(at, 25, PI, TAU, 16, Color(s.light, alpha), 1.5)


func _flight(m: Mark, at: Vector2, t: float) -> void:
	var s := m.style
	var tip := _project(at, 0.23)
	var tail := _project(m.source, 0.23)
	var heading := tail.direction_to(tip)
	if m.name == "return":
		var side := heading.orthogonal() * sin(t * PI) * 7.0
		for sign_value: float in [-1, 1]:
			var p := side * sign_value
			draw_line(tail + p, tip + p, Color(s.light, 0.74), 2.0)
			_stamp(s, tip + 1.4 * p, 14.0, 0.85, t * TAU)
	elif s.shape == "chain":
		var zag := PackedVector2Array()
		for j in 9:
			var u := j / 8.0
			var offset := heading.orthogonal() * sin(m.style.seed + j * 3.92) * sin(PI * u) * 11.0
			zag.append(tail.lerp(tip, u) + offset)
		_strand(s, zag, 3.0, 0.82)
	elif not m.path.is_empty():
		tail = _project(m.path[0], 0.23)
		heading = tail.direction_to(tip)
		tail = tip + (tail - tip).limit_length(75.0 * _scale)
	_ribbon(m, tail, tip, 3.5 * _scale, 0.94)
	_sheet(START[s.family], tip, Vector2.ONE * 46.0 * _scale, 0.28, Color(Color.WHITE, 0.65 * _flash))
	_stamp(s, tip, 25.0, 1.0, heading.angle() + t * 0.5)


func _echo(m: Mark, at: Vector2, t: float) -> void:
	var point := _project(at, 0.24)
	var alpha := 1.0 - smoothstep(0.6, 1.0, t)
	for j in 2:
		var radius := maxf(1.0, m.radius * (1.0 - t) + j * 6.0)
		draw_arc(point, radius, 0, TAU, 20, Color(m.style.light, alpha), 2.0)
	_stamp(m.style, point, 14.0 + t * 15.0, alpha, t * 1.3)


func _impact(m: Mark, at: Vector2, t: float) -> void:
	var s := m.style
	var point := _project(at, 0.25)
	var dir := _project(m.source, 0.25).direction_to(point)
	var alpha := 1.0 - smoothstep(0.28, 1.0, t)
	_sheet(CONTACT[s.family], point, Vector2(89, 45) * _scale, t,
			Color(Color.WHITE, alpha * _flash), dir.angle())
	if _density > 0.4:
		match s.family:
			0:
				_sheet(FLAME, point - Vector2(0, 8), Vector2(42, 61) * _scale, t,
						Color(Color.WHITE, 0.77 * alpha * _flash))
			1:
				_sheet(WATER, point, Vector2(68, 41) * _scale, t, Color(Color.WHITE, alpha * _flash))
			2:
				_sheet(FROST, point, Vector2.ONE * 64.0 * _scale, t, Color(Color.WHITE, alpha * _flash))
			3:
				_sheet(WISP, point, Vector2.ONE * 54.0 * _scale, t, Color(Color.WHITE, alpha * _flash))
	_flare(point, 12.0 * _scale * (1.0 - t), s.accent, alpha)
	for i in ceili(5.0 * _density):
		var axis := Vector2.from_angle(TAU * i / 5.0 + s.seed * 0.17)
		var tip := point + axis * (8.0 + 20.0 * t) * _scale
		draw_line(tip, tip + axis * 6, Color(s.light, alpha), 2.0)


func _beam(m: Mark, t: float) -> void:
	var s := m.style
	var a := _project(m.source, 0.23)
	var b := _project(m.goal, 0.23)
	var side := (m.goal - m.source).normalized().orthogonal() * m.radius
	var width := _ground.basis_xform(side).length()
	var alpha := 1.0 - smoothstep(0.30, 1.0, t)
	for k: float in [-1, 1]:
		var start := _project(m.source + side * k, 0.23)
		var end := _project(m.goal + side * k, 0.23)
		draw_line(start, end, Color(s.light, 0.57 * alpha), 1.5)
	draw_line(a, b, Color(s.mid, 0.17 * alpha), maxf(1, width * 2))
	_ribbon(m, a, b, (9.0 - t * 6.0) * _scale, alpha)
	_stamp(s, a, 28.0, alpha, t)
	_stamp(s, b, 18.0, alpha, -t)


func _fan(m: Mark, t: float) -> void:
	var s := m.style
	var origin := _project(m.source)
	var dir := m.source.direction_to(m.goal)
	var reach := m.source.distance_to(m.goal)
	if reach < 0.1:
		return
	var alpha := 1.0 - smoothstep(0.36, 1.0, t)
	var rim := PackedVector2Array()
	for j in 17:
		var ray := dir.rotated(m.spread * (j / 16.0 - 0.5))
		var endpoint := _project(m.source + ray * reach)
		rim.append(endpoint)
		if j % 4 == 0:
			var at := origin.lerp(endpoint, 0.60 + 0.40 * t)
			draw_line(origin, endpoint, Color(s.mid, 0.38 * alpha), 5.0)
			_ribbon(m, origin, at, 2.0 * _scale, alpha)
			_stamp(s, at, 18, alpha, ray.angle())
	_strand(s, rim, 3.0, alpha)


func _orbit(m: Mark, t: float) -> void:
	var angle := m.phase + t * m.turns * TAU
	var alpha := 1.0 - smoothstep(0.90, 1.0, t)
	for j in m.count:
		var a := angle + TAU * j / m.count
		var head := _on_floor(Vector2.from_angle(a) * m.radius)
		var path := _arc(m.radius, a - minf(1.35, t * m.turns * TAU), a, 10, true)
		_strand(m.style, path, 3.0, 0.85 * alpha)
		_stamp(m.style, head, 25.0, alpha, a)
		if _density > 0.4:
			_stamp(m.style, path[4], 10.0, alpha * 0.65, a - 0.6)


func _wave(m: Mark, t: float) -> void:
	var s := m.style
	var radius := m.wave_radius()
	var alpha := 1.0 - smoothstep(0.84, 1.0, t)
	if radius < 1.0:
		return
	_strand(s, _arc(radius, 0, TAU, 28, true), 4.0, alpha)
	if radius > 9.0:
		draw_polyline(_arc(radius - 6.0), Color(s.light, 0.62 * alpha), 1.0)
	var n := ceili(8.0 * _density)
	for i in n:
		var a := TAU * i / n + t * 0.7 + s.seed * 0.2
		var tip := _on_floor(Vector2.from_angle(a) * radius)
		_stamp(s, tip, minf(16.0, radius * 0.51), alpha, a)


func _zone(m: Mark, t: float) -> void:
	if m.radius <= 0.0:
		return
	var s := m.style
	var center := _ground.origin
	var alpha := 1.0 - smoothstep(0.89, 1.0, t)
	var angle := m.time * 1.4 + s.seed * 0.57
	var edge := _arc(m.radius, 0, TAU, 24, true)
	if m.name != "sigil":
		var size := Vector2(_ground.x.length(), _ground.y.length()) * m.radius * 2.4
		draw_texture_rect(ART.halo(), Rect2(center - size * 0.5, size), false,
				Color(s.mid, 0.38 * alpha * _flash))
	_strand(s, edge, 2.0, 0.71 * alpha)
	if m.name == "sigil":
		_strand(s, _arc(m.radius * (1.0 - 0.80 * t)), 2.0, alpha)
		var seal := _arc(m.radius, angle, angle + TAU, 3)
		draw_polyline(seal, Color(s.light, alpha), 2.0)
		_sheet(SEAL, center, Vector2.ONE * 60.0 * _scale, t * 0.60, Color(s.accent, alpha * _flash))
		_stamp(s, center - Vector2(0, 45.0 * (1.0 - t)), 28.0, alpha)
	elif m.name == "trail" or s.shape == "trail":
		_stamp(s, center - Vector2(0, 6.0 + 13.0 * t), 20.0, alpha * 0.82, angle * 0.27)
		draw_polyline(_arc(m.radius * 0.62), Color(s.mid, alpha * 0.56), 2.0)
	elif s.shape == "ward":
		var inner := _arc(m.radius * 0.83)
		draw_polyline(inner, Color(MINT, 0.66 * alpha), 1.5)
		for j in 4:
			var ray := Vector2.from_angle(TAU * j / 4.0 + angle * 0.4)
			var p := _ground * (ray * (m.radius * 0.76))
			_plus(p - Vector2(0, 5.0 + 6.0 * sin(angle + j)), 5.0 * _scale, alpha)
	else:
		for i in 3:
			var a := angle + TAU * i / 3.0
			var ripple := _arc(m.radius * 0.77, a, a + 1.1, 8)
			draw_polyline(ripple, Color(s.light, 0.73 * alpha), 2.0)
			_stamp(s, ripple[0], 15, alpha * 0.88, a)
		var phase := fposmod(m.time * 1.1, 1.0)
		draw_polyline(_arc(m.radius * (0.1 + phase * 0.8)), Color(s.mid, (1.0 - phase) * alpha), 3.0)


func _plus(at: Vector2, size: float, alpha: float) -> void:
	for dir: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		draw_line(at - dir * size, at + dir * size, Color(Color("#0c594a"), alpha), 5)
		draw_line(at - dir * size, at + dir * size, Color(MINT, alpha), 3)


func _heal(m: Mark, at: Vector2, t: float) -> void:
	var alpha := 1.0 - smoothstep(0.55, 1.0, t)
	_sheet(ROOT, _ground.origin, Vector2(93, 45) * _scale, t, Color(MINT, alpha * _flash))
	var center := _project(at, 0.28 + t * 0.45)
	_stamp(m.style, center, 28.0, alpha)
	for sign_value: float in [-1, 1]:
		_plus(center + Vector2(sign_value * 18.0, -4.0 * sign_value), 5.0, alpha)


func _status(m: Mark, at: Vector2, t: float) -> void:
	var center := _project(at, 0.22)
	var alpha := 1.0 - smoothstep(0.82, 1.0, t)
	match m.status:
		"freeze":
			_sheet(ICE, center, Vector2(46, 41) * _scale, 0.08 + 0.36 * t,
					Color(Color("#b4ecff"), alpha * 0.84))
		"burn":
			_sheet(FLAME, center - Vector2(0, 8), Vector2(34, 48) * _scale,
					0.2 + fposmod(m.time * 1.7, 0.55), Color(Color.WHITE, alpha * 0.87))
		"root":
			_sheet(ROOT, _ground.origin, Vector2(75, 36) * _scale, 0.36 + 0.23 * t, Color(m.style.accent, alpha))
			for j in 5:
				var p := _ground * (Vector2.from_angle(TAU * j / 5) * 18)
				draw_line(p, p + Vector2(0, -10), Color(m.style.light, alpha), 3.0)
		"slow":
			for i in 2:
				var p := center + Vector2(0, 5 + 8 * i + sin(t * TAU) * 3)
				var tick := PackedVector2Array([p - Vector2(8, 4), p, p + Vector2(8, -4)])
				_strand(m.style, tick, 2, 0.91 * alpha)
		"push", "pull":
			var a := _project(m.source, 0.06)
			var b := _project(at, 0.06)
			var d := a.direction_to(b)
			if d.is_zero_approx():
				return
			_ribbon(m, a, b, 2.0, alpha)
			var tip := a.lerp(b, t)
			_strand(m.style, [tip - d.rotated(0.6) * 10, tip, tip - d.rotated(-0.6) * 10], 2.0, alpha)
