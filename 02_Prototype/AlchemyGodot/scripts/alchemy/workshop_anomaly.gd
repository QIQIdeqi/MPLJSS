extends RefCounted
## One gesture per batch. Positions and effect sizes use the 1440 × 810 workshop canvas.
## This object owns no inventory, random rolls or timers that can settle a batch.

const STIR := 1
const PULL := 2
const SKIM := 3
const CENTER := Vector2(720, 300)
const PICK_RADII := Vector2(246, 104)
const CREAM := Color("#fff1c5")
const GOLD := Color("#ffcc52")
const MINT := Color("#83fac6")

var progress := 0.0
var hint := ""
var _kind := 0
var _dragging := false
var _last := Vector2.ZERO
var _stir_release := -1.0
var _orbit_offset := PI
var _backspin := 0.0
var _pull_side := 1
var _pull_origin := 0.0
var _popped := [false, false, false]
var _splashes: Array[Vector3] = []
var _hint_until := 0.0


func start(kind: int) -> void:
	_kind = kind
	progress = 0.0
	hint = ""
	_dragging = false
	_stir_release = -1.0
	_orbit_offset = PI
	_backspin = 0.0
	_popped.fill(false)
	_splashes.clear()


func cancel_drag() -> void:
	_dragging = false


func pointer(event: InputEventMouse, pos: Vector2, now: float) -> bool:
	if _kind == 0 or progress >= 1.0:
		return false
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT:
			return false
		if event.pressed:
			_dragging = ((pos - CENTER) / PICK_RADII).length_squared() <= 1.03
			if not _dragging:
				return false
			hint = ""
			_last = pos
			_backspin = 0.0
			if _kind == PULL:
				_pull_side = -1 if pos.x < CENTER.x else 1
				if pos.distance_to(_drop(_pull_side, now)) > 70.0:
					_dragging = false
					_prompt("按住一颗金露，再向外拉", now)
					return false
				_pull_origin = pos.x - progress * _pull_side * 129.0
	if not _dragging:
		return false

	match _kind:
		STIR:
			_stir(pos, now)
		PULL:
			progress = clampf((pos.x - _pull_origin) * _pull_side / 129.0, 0.0, 1.0)
			if progress == 0.0 and (pos.x - _pull_origin) * _pull_side < -16.0:
				_prompt("往锅沿方向拉开", now)
			elif progress > 0.0:
				hint = ""
		SKIM:
			_skim(pos, now)
	_last = pos
	if event is InputEventMouseButton and not event.pressed:
		_dragging = false
		if _kind == STIR:
			_stir_release = now
			_orbit_offset = ((pos - CENTER) / Vector2(156, 57)).angle() - now * 1.8
	if progress < 0.997:
		return false
	progress = 1.0
	_dragging = false
	hint = ""
	if _kind == STIR:
		_splash(CENTER, now)
	elif _kind == PULL:
		_splash(_drop(-1, now), now)
		_splash(_drop(1, now), now)
	return true


func _prompt(message: String, now: float) -> void:
	hint = message
	_hint_until = now + 1.65


func _stir(pos: Vector2, now: float) -> void:
	# Unproject the ellipse before measuring rotation. Reject crossings of the pivot.
	var before := (_last - CENTER) * Vector2(1.0, 2.24)
	var after := (pos - CENTER) * Vector2(1.0, 2.24)
	if minf(before.length(), after.length()) < 50.0 or maxf(before.length(), after.length()) > 320.0:
		return
	var turn := before.angle_to(after)
	if absf(turn) > 1.65:
		return
	progress = clampf(progress + turn / PI, 0.0, 1.0)
	_backspin = maxf(_backspin - turn, 0.0)
	if _backspin > 0.20 and progress < 0.08:
		_prompt("试试顺时针搅动", now)
	elif turn > 0.0:
		hint = ""


func _drop(side: int, now: float) -> Vector2:
	return CENTER + Vector2(side * (40.0 + 116.0 * progress), sin(side * 3.0 + now * 3.0) * 6.0 - side * 13.0 * progress)


func _foam(i: int, now: float) -> Vector2:
	var x := (i - 1) * 144.0 + 16.0 * sin(now * 1.9 + i * 4.0)
	var y := (-22.0 if i == 1 else 14.0) + 9.0 * sin(now * 2.25 + i * 0.9)
	return CENTER + Vector2(x, y)


func _skim(pos: Vector2, now: float) -> void:
	# Check the whole stroke between mouse samples, including fast swipes at low FPS.
	for i in 3:
		if _popped[i]:
			continue
		var center := _foam(i, now)
		var hit := pos if pos.is_equal_approx(_last) else Geometry2D.get_closest_point_to_segment(center, _last, pos)
		if hit.distance_to(center) <= 55.0:
			_popped[i] = true
			_splash(center, now)
	progress = _popped.count(true) / 3.0


func _splash(pos: Vector2, now: float) -> void:
	_splashes.append(Vector3(pos.x, pos.y, now))


func draw(view, now: float, reduced: bool) -> void:
	if now >= _hint_until:
		hint = ""
	if progress < 1.0:
		match _kind:
			STIR:
				_draw_stir(view, now, reduced)
			PULL:
				_draw_pull(view, now, reduced)
			SKIM:
				_draw_foam(view, now, reduced)
	for burst in _splashes:
		var phase := (now - burst.z) / 0.52
		if phase >= 0.0 and phase < 1.0:
			view.fx("splash", Vector2(burst.x, burst.y + 19.0), phase, 1.1, 0.38 if reduced else 0.86)


func _arrow(view, pos: Vector2, angle: float) -> void:
	var points := PackedVector2Array()
	for offset in [Vector2(-10,-10), Vector2(10,0), Vector2(-10,10), Vector2(-4,0)]:
		points.append(pos + offset.rotated(angle))
	view.draw_colored_polygon(points, CREAM)


func _draw_stir(view, now: float, reduced: bool) -> void:
	view.fx("whirlpool", CENTER, fposmod(now * 0.59, 1.0), 3.32, 0.36 if reduced else 0.62, 0.69)
	for i in 2:
		var angle := now * 1.26 + i * PI
		var arc := PackedVector2Array()
		for j in 25:
			arc.append(CENTER + Vector2.from_angle(angle - 1.47 * (1.0 - j / 24.0)) * Vector2(152, 59))
		view.draw_polyline(arc, Color("#0a3049bd"), 6.5, true)
		view.draw_polyline(arc, Color("#ffdf8e"), 3.0, true)
		_arrow(view, arc[24], atan2(59.0 * cos(angle), -152.0 * sin(angle)))
	var point := CENTER + Vector2.from_angle(_orbit_offset + now * 1.8) * Vector2(156, 57)
	if _dragging or now - _stir_release < 0.22:
		var local := (_last - CENTER) / Vector2(201, 66)
		var held := CENTER + local.limit_length() * Vector2(201, 66)
		point = held if _dragging else held.lerp(point, smoothstep(0.0, 0.22, now - _stir_release))
	var tilt := 0.0 if reduced else 0.075 * sin(now * 3.0)
	view.light(point, 41.0, Color("#a8faff"), 0.35 if reduced else 0.78)
	view.star(point, 12.0, Color.WHITE)
	view.sprite("spoon", point + Vector2(35, -46).rotated(tilt), Vector2(140, 160), 1.0, tilt)


func _draw_pull(view, now: float, reduced: bool) -> void:
	var left := _drop(-1, now)
	var right := _drop(1, now)
	var tension := 1.0 - progress
	# A thinning filament ties the droplets together until they separate.
	if tension > 0.01:
		var bridge := PackedVector2Array()
		bridge.resize(66)
		for i in 33:
			var u := i / 32.0
			var p := left.lerp(right, u)
			p.y += 5.0 * sin(PI * u) * sin(now * 7.0)
			var radius := 4.0 * tension + (26.0 * tension + 3.0) * pow(absf(2.0 * u - 1.0), 1.6)
			bridge[i] = p - Vector2(0, radius)
			bridge[65 - i] = p + Vector2(0, radius)
		view.draw_colored_polygon(bridge, Color("#facc45"))
		view.draw_polyline(bridge, Color("#fff4b6"), 2.0, true)
	for i in [-1, 1]:
		var point := _drop(i, now)
		var size := 112.0 if reduced else 112.0 + 3.5 * sin(4.0 * now + i)
		view.light(point, 92.0, GOLD, 0.32 if reduced else 0.65)
		view.sprite("twin", point, Vector2.ONE * size)
		if progress < 0.8:
			for j in 2:
				var offset := 153.0 + 8.0 * sin(now * 4.0) + j * 16.0 + progress * 25.0
				_arrow(view, CENTER + Vector2(i * offset, 0), PI if i < 0 else 0.0)


func _draw_foam(view, now: float, reduced: bool) -> void:
	for i in 3:
		if _popped[i]:
			continue
		var point := _foam(i, now)
		view.light(point, 74.0, MINT, 0.25 if reduced else 0.49)
		for j in 4:
			var bead := point + Vector2.from_angle(j * 1.78 + now * 0.5) * Vector2(45, 29)
			var local := (bead - CENTER) / Vector2(211, 68)
			var fade := 1.0 - smoothstep(0.78, 1.0, local.length_squared())
			if fade > 0.0:
				view.sprite("foam", bead, Vector2.ONE * (15.0 + j * 6.0), 0.8 * fade)
		var size := 90.0 if reduced else 90.0 + 5.5 * sin(i * 2.0 + now * 3.2)
		view.sprite("foam", point, Vector2.ONE * size)
