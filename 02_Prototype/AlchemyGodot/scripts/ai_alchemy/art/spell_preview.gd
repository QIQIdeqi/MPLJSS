extends Control
## A scaled illustration for the spellbook, using the battle renderer.
## Actual collisions, damage and timing are tested in the skill test stage.
const ART := preload("res://scripts/ai_alchemy/art/spell_art.gd")
const PLAYER := preload("res://art/lilita_motion/sprite_gen_sheet.png")
const DUMMY := preload("res://art/hd2d/characters/dummy.png")
const FX := preload("res://scripts/ai_alchemy/art/spell_fx.gd")
const SIZE := Vector2(320, 132)
const CENTER := Vector2(160, 152)
const LEFT := Vector2(52, 152)
const RIGHT := Vector2(230, 152)
const CAST := 0.14
const SHADE := Color("#130f1c")
const INLAY := Color("#94663a")

var _fx := FX.new()
var _spec := {}
var _style: ART.Style
var _actor := LEFT
var _targets := PackedVector2Array()
var _flashes := PackedFloat32Array()
var _cues: Array[Dictionary] = []
var _next := 0
var _clock := 0.0
var _period := 2.4
var _length := 1.6
var _healing := false
var _strength := 0.8
var _speed := 460.0
var _zoom := 1.0
var _offset := Vector2.ZERO


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	clip_contents = true
	set_process(false)
	add_child(_fx)
	_fx.setup(null)


func _ready() -> void:
	resized.connect(_fit)
	_fit()
	_fx.refresh_quality()


func _fit() -> void:
	_zoom = minf(size.x / SIZE.x, size.y / SIZE.y)
	_offset = ((size - SIZE * _zoom) * 0.5).round()
	_fx.position = _offset
	_fx.scale = Vector2.ONE * maxf(0.01, _zoom)
	queue_redraw()


func set_spell(spec: Dictionary) -> void:
	_cues.clear()
	_targets.clear()
	_flashes.clear()
	_fx.clear()
	_style = null
	_spec.clear()
	set_process(false)
	queue_redraw()
	if spec.get("shape") not in ART.SHAPES:
		return
	# Retain only the illustration's fixed scalar vocabulary.
	for key in ["shape", "family", "motif", "trail", "palette", "seed", "status", "finish"]:
		if (spec.get(key) is String and spec[key].length() <= 16) or spec.get(key) is int or spec.get(key) is float:
			_spec[key] = spec[key]
	_style = ART.Style.new(_spec)
	var ticks := int(FX.bounded(spec.get("ticks"), 1, 1, 6))
	var count := int(FX.bounded(spec.get("targets"), 3, 1, 5))
	var radius := FX.bounded(spec.get("radius"), 1.5, 0.5, 3.0)
	_length = FX.bounded(spec.get("duration"), 1.6, 0.35, 3.0)
	_healing = FX.bounded(spec.get("heal"), 0.0, 0.0, 16.0) > 0.0
	_strength = FX.bounded(spec.get("strength"), 0.8, 0.4, 1.25)
	_speed = FX.bounded(spec.get("speed"), 460.0, 320, 680)
	_plan(ticks, count, radius)
	_flashes.resize(_targets.size())
	_cues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	_period = 1.1
	for cue in _cues:
		_period = maxf(_period, cue.time + cue.duration + 0.42)
	restart()
	set_process(true)


func _cue(time: float, event: String, a: Vector2, b: Vector2,
		duration: float, radius := 0.0, dummy := -1) -> void:
	_cues.append({"time":time, "event":event, "a":a, "b":b, "duration":duration,
			"radius":radius, "dummy":dummy})


func _hit(time: float, index: int, launch: Vector2, status := true) -> void:
	var at := _targets[index]
	_cue(time, "impact", launch, at, 0.25, 0.0, index)
	if not status or _spec.get("status", "none") == "none":
		return
	if _spec.status in ["root", "freeze"] and index >= 2:
		return
	var start := at
	var duration := _strength
	match _spec.status:
		"burn": duration = 1.15
		"slow": duration = 1.5
		"push", "pull":
			var ray := launch.direction_to(at) * 31.0
			start -= ray if _spec.status == "push" else -ray
			duration = 0.25
	_cue(time + 0.04, "status", start, at, duration)


func _plan(ticks: int, count: int, radius: float) -> void:
	var shape := _style.shape
	_actor = CENTER if shape in ["ring", "orbit", "ward"] else LEFT
	_cue(0.0, "cast", _actor, RIGHT, CAST + 0.06)
	var r := 40.0 + radius * 12.0
	var end := CAST
	match shape:
		"bolt":
			_targets.append(RIGHT)
			for i in mini(3, ticks):
				if i > 0:
					end += 0.10
				var flight := 212.0 / _speed
				_cue(end, "flight", LEFT, RIGHT, flight)
				end += flight
				_hit(end, 0, LEFT, i == 0)
		"chain":
			_targets = PackedVector2Array([Vector2(133, 162), Vector2(186, 115), Vector2(246, 171), Vector2(281, 112)])
			_targets.resize(mini(count, clampi(ticks, 2, 4)))
			var origin := LEFT
			for i in clampi(ticks, 2, 4):
				var dest := i % _targets.size()
				if i > 0:
					end += 0.10
				var flight := clampf(origin.distance_to(_targets[dest]) * 1.6 / _speed, 0.16, 0.45)
				_cue(end, "flight", origin, _targets[dest], flight)
				end += flight
				_hit(end, dest, origin, i < count)
				origin = _targets[dest]
		"beam", "fan":
			var beam := shape == "beam"
			_targets = PackedVector2Array([Vector2(151, 152), Vector2(203, 152), Vector2(250, 152)]) if beam else \
					PackedVector2Array([Vector2(196, 151), Vector2(166, 100), Vector2(172, 202)])
			_targets.resize(mini(count, 3))
			_cue(CAST, shape, LEFT, Vector2(278 if beam else 206, 152), 0.22, 10.0)
			for i in _targets.size():
				_hit(CAST, i, LEFT)
		"ring", "orbit":
			var ring := shape == "ring"
			var duration := clampf(_length, 0.4, 0.85) if ring else clampf(_length, 1.0, 2.0)
			end += duration
			_cue(CAST, shape, CENTER, CENTER, duration, r)
			for i in mini(count, 3):
				var angle := [0.075, 0.455, 0.865][i] as float
				var distance := r * (0.72 + 0.13 * i) if ring else r
				_targets.append(CENTER + Vector2.from_angle(angle * TAU) * distance)
				_hit(CAST + duration * (distance / r if ring else fposmod(angle, 1.0 / 3.0)), i, CENTER)
		"sigil", "field":
			var delayed := shape == "sigil"
			_targets = PackedVector2Array([RIGHT, RIGHT + Vector2(-30, -31), RIGHT + Vector2(35, 22)])
			_targets.resize(mini(count, 3))
			var duration := clampf(_length, 0.35, 1.2) if delayed else _length
			end += duration
			_cue(CAST, "sigil" if delayed else "zone", LEFT, RIGHT, duration, r)
			if delayed:
				_cue(end, "burst", LEFT, RIGHT, 0.30, r)
			for n in (1 if delayed else ticks):
				for i in _targets.size():
					_hit(end if delayed else CAST + (n + 1.0) * duration / ticks, i, LEFT, n == 0)
		"trail":
			end += _length
			for i in ticks:
				var p := LEFT.lerp(RIGHT, (i + 1.0) / ticks)
				var tick := CAST + (i + 1.0) * _length / ticks
				_cue(tick, "trail", LEFT, p, _length / ticks + 0.12, 27.0)
				if i < mini(3, count):
					_targets.append(p + Vector2(0, 19.0))
					_hit(tick, i, p)
		"ward":
			_cue(CAST, "zone", CENTER, CENTER, _length, r)
			for i in ticks:
				_cue(CAST + (i + 1.0) * _length / ticks, "heal", CENTER, CENTER, 0.44)
	if _targets.is_empty():
		return
	var first := _targets[0]
	if _healing:
		for cue in _cues:
			if cue.event == "impact":
				_cue(cue.time, "heal", _actor, _actor, 0.48)
				break
	if _spec.get("finish", "none") != "none":
		end += 0.20
		match _spec.finish:
			"return":
				_cue(end, "return", first, _actor, 0.22)
				end += 0.22
			"burst": _cue(end, "burst", first, first, 0.27, 38.0)
			"echo": _cue(end, "echo", first, first, 0.23, 24.0, 0)
	if _spec.get("status") == "burn":
		for i in _targets.size():
			for delay: float in [0.4, 0.8]:
				_cue(end + delay, "impact", _actor, _targets[i], 0.18, 0.0, i)


func restart() -> void:
	_fx.clear()
	_clock = 0.0
	_next = 0
	_flashes.fill(-1.0)
	_advance(0.0)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _style == null:
		return
	if _clock >= _period:
		restart()
	_advance(minf(0.1, delta))


func _advance(delta: float) -> void:
	var stop := _clock + delta
	while _next < _cues.size() and _cues[_next].time <= stop:
		var cue := _cues[_next]
		_fx.advance(cue.time - _clock)
		_clock = cue.time
		_fx.emit_event(_spec, cue.event, cue.a, cue.b, cue.duration, cue.radius, {"count":3} if cue.event == "orbit" else {})
		if cue.dummy >= 0:
			_flashes[cue.dummy] = _clock
		_next += 1
	_fx.advance(stop - _clock)
	_clock = stop
	queue_redraw()


func _draw() -> void:
	if _style == null or _zoom <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), SHADE)
	draw_rect(Rect2(Vector2.ZERO, size), INLAY, false, 1.0)
	draw_set_transform(_offset, 0, Vector2.ONE * _zoom)
	_orrery()
	for i in _targets.size():
		var pos := (_targets[i] * Vector2(1.0, 0.54)).round()
		var hurt := 1.0 - smoothstep(0.0, 0.16, _clock - _flashes[i])
		_shadow(pos)
		var ink := Color.WHITE.lerp(Color(1.7, 1.28, 1.08), hurt)
		draw_texture_rect(DUMMY, Rect2(pos + Vector2(-16 + roundf(hurt * 3), -40), Vector2(32, 41)), false, ink)
	var running := _style.shape == "trail" and _clock < CAST + _length
	var at := LEFT.lerp(RIGHT, clampf((_clock - CAST) / _length, 0, 1)) if _style.shape == "trail" else _actor
	var feet := (at * Vector2(1.0, 0.54)).round()
	var frame := int(_clock * 12.0) % 6 if running else int(_clock * 4.0) % 4
	var cell := Rect2(frame * 160, (7 if running else 3) * 112, 160, 112)
	_shadow(feet)
	draw_texture_rect_region(PLAYER, Rect2(feet - Vector2(40, 53), Vector2(80, 56)), cell)
	draw_set_transform(Vector2.ZERO)


func _shadow(foot: Vector2) -> void:
	draw_texture_rect(ART.halo(), Rect2(foot - Vector2(29, 6), Vector2(58, 13)), false, Color.BLACK)


func _orrery() -> void:
	draw_texture_rect(ART.halo(), Rect2(-34, -55, 388, 245), false, Color(_style.shade, 0.63))
	var center := Vector2(160, 81)
	var rule := Color(INLAY, 0.28)
	for j in 24:
		var unit := Vector2.from_angle(TAU * j / 24.0)
		var p := center + unit * Vector2(147, 41)
		draw_line(p, center + unit * Vector2(137, 38), rule, 1.0)
		var x := 8 + (_style.seed * 7 + j * 101) % 304
		var y := 9 + (_style.seed * 19 + j * 13) % 67
		var tint := _style.light if j % 3 == 1 else ART.GILT
		draw_rect(Rect2(x, y, 1, 1), Color(tint, 0.43 + 0.28 * sin(j + _clock * 3.0)))
	for radius in [Vector2(146, 40), Vector2(141, 38), Vector2(97, 25)]:
		var ellipse := PackedVector2Array()
		for j in 65:
			ellipse.append(center + Vector2.from_angle(TAU * j / 64) * radius)
		draw_polyline(ellipse, rule, 1.0)
	draw_line(Vector2(12, 81), Vector2(308, 81), Color(INLAY, 0.26), 1)
	for sign_value: float in [-1, 1]:
		for y in [7, 125]:
			var x := 160.0 + sign_value * 150.0
			var v := 1.0 if y == 7 else -1.0
			draw_line(Vector2(x, y), Vector2(x - sign_value * 38, y), INLAY)
			draw_line(Vector2(x, y), Vector2(x, y + v * 12.0), INLAY)
			draw_rect(Rect2(x - 1, y - 1, 3, 3), ART.GILT)
