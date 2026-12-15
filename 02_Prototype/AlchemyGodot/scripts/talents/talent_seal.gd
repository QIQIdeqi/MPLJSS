extends Control
## Engraved instrument plate in the talent inspector. All marks are drawn in plate coordinates.

const INK := Color("#34423b")
const ETCH := Color("#657066")
const BRASS := Color("#b18745")
const BRASS_SHADE := Color("#8c6438")
const TEAL := Color("#51857a")
const TEAL_SHADE := Color("#355d57")
const GLASS := Color("#f0e6cc")
const LIGHT := Color("#fbf3db")
const GUIDE := Color("#84795372")
const GRID := Color("#84795340")

var _subject: StringName = &"root"
var _accent := TEAL


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func configure(id: StringName, data: Dictionary) -> void:
	_subject = id
	_accent = BRASS if data.get("route", &"") == &"combat" else TEAL
	queue_redraw()


func _draw() -> void:
	var zoom := minf(size.x / 228.0, size.y / 110.0)
	if zoom <= 0.0:
		return
	draw_set_transform(size * 0.5, 0.0, Vector2.ONE * zoom)
	_instrument_plate()
	match _subject:
		&"root":
			_flask(false)
		&"sealed":
			_padlock()
		&"combat_hp_1", &"combat_hp_2", &"combat_hp_3":
			_life_phial()
		&"combat_move_1", &"combat_move_2":
			_feather()
		&"combat_attack_1", &"combat_attack_2", &"combat_attack_3":
			_blade()
		&"combat_specialization":
			_compass()
		&"combat_opening_pick":
			_cards()
		&"combat_reroll":
			_renewal()
		&"combat_skill_form":
			_anvil()
		&"workshop_pickup_1", &"workshop_pickup_2", &"workshop_pickup_3":
			_magnet()
		&"workshop_xp_1", &"workshop_xp_2", &"workshop_xp_3":
			_book()
		&"workshop_dodge_1", &"workshop_dodge_2":
			_hourglass()
		&"workshop_material_drop":
			_minerals()
		&"workshop_success_rate":
			_bellows()
		&"workshop_input_capacity":
			_flask(true)
		&"workshop_exchange":
			_balance()
		_:
			_compass()


func _instrument_plate() -> void:
	# Interrupted rim and four registering points leave open paper around the illustration.
	for quarter in 4:
		var start := quarter * PI / 2.0
		draw_arc(Vector2.ZERO, 43.0, start + 0.07, start + PI / 2.0 - 0.07, 28, GRID, 1.0, true)
	for i in 28:
		var axis := Vector2.from_angle(i * TAU / 28.0)
		var major := i % 7 == 0
		draw_line(axis * 45.0, axis * (50.0 if major else 47.0), GUIDE if major else GRID, 1.0, true)
	for side: float in [-1.0, 1.0]:
		draw_line(Vector2(side * 54, 0), Vector2(side * 95, 0), GRID, 1.0, true)
		draw_circle(Vector2(side * 101, 0), 1.7, BRASS, true, -1.0, true)
		draw_line(Vector2(side * 70, -2), Vector2(side * 70, 2), GUIDE, 1.0, true)


func _points(coordinates: PackedFloat32Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(0, coordinates.size(), 2):
		points.append(Vector2(coordinates[i], coordinates[i + 1]))
	return points


func _line(coordinates: PackedFloat32Array, color := INK, width := 1.7) -> void:
	draw_polyline(_points(coordinates), color, width, true)


func _plate(coordinates: PackedFloat32Array, color: Color, outline := INK, width := 1.7) -> void:
	var points := _points(coordinates)
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, outline, width, true)


func _spark(at: Vector2, reach: float, color: Color) -> void:
	var star := PackedVector2Array()
	for i in 8:
		var radius := reach if i % 2 == 0 else reach * 0.26
		star.append(at + Vector2.UP.rotated(i * TAU / 8.0) * radius)
	draw_colored_polygon(star, color)


func _flask(sealed: bool) -> void:
	var body := _points([-7,-23, 7,-23, 7,-8, 24,20, 24,24, 21,27, -21,27, -24,24, -24,20, -7,-8])
	draw_colored_polygon(body, GLASS)
	_plate([-16,11, -8,12, 0,10, 8,8, 15,10, 22,21, 22,23, 20,25, -20,25, -22,23, -22,21],
			TEAL, TEAL_SHADE, 1.0)
	body.append(body[0])
	draw_polyline(body, INK, 2.4, true)
	_line([-4,-18, -4,-7, -11,5], LIGHT, 2.7)
	_line([5,-7, 18,15, 20,20], ETCH, 0.9)
	_line([-17,23, -4,23], LIGHT, 1.0)
	for bubble: Vector2 in [Vector2(-6,15), Vector2(2,21), Vector2(11,16)]:
		draw_circle(bubble, 1.35, LIGHT, true, -1, true)
	_plate([-9,-24, -8,-28, 8,-28, 9,-24, 7,-21, -7,-21], BRASS)
	if sealed:
		_plate([-5,-29, -6,-35, 6,-35, 5,-29], BRASS_SHADE)
		_line([4,-20, 16,-14, 19,-6], BRASS_SHADE, 1.3)
		draw_circle(Vector2(19,-4), 5.5, BRASS_SHADE, true, -1, true)
		_spark(Vector2(19,-4), 3.0, LIGHT)
	else:
		_line([-1,-32, 1,-35, 1,-38], TEAL, 1.4)
		_spark(Vector2(-17,-16), 4.0, BRASS)
		_spark(Vector2(18,-22), 2.8, BRASS)


func _life_phial() -> void:
	draw_circle(Vector2(0,7), 21, GLASS, true, -1, true)
	draw_arc(Vector2(0,7), 21, -1.23, PI + 1.23, 54, INK, 2.0, true)
	_plate([-7,-13, -7,-25, 7,-25, 7,-13], GLASS, INK)
	_line([-7,-13, 7,-13], GLASS, 2.5)
	_plate([-9,-26, -8,-31, 8,-31, 9,-26, 6,-23, -6,-23], BRASS)
	_plate([-14,6, -12,1, -6,-1, 0,4, 6,-1, 12,1, 14,5, 12,10, 0,21, -11,11],
			BRASS, BRASS_SHADE, 1.1)
	draw_arc(Vector2(0,7), 17.5, 2.93, 3.95, 14, TEAL, 1.2, true)
	_line([-9,3, -6,2, -4,3], LIGHT, 1.0)


func _feather() -> void:
	_plate([-18,22, -23,12, -22,3, -16,-12, -5,-23, 5,-27, 23,-29,
			19,-18, 12,-14, 15,-14, 8,-4, 0,0, 3,0, -4,10, -11,15], GLASS)
	_line([-22,29, -7,7, 8,-12, 19,-24], INK, 2.2)
	_line([-11,12, -15,5, -14,-4], BRASS_SHADE, 1.1)
	_line([-3,2, -5,-7, -3,-15], BRASS_SHADE, 1.1)
	_line([-2,1, 7,-3], BRASS_SHADE, 1.1)
	_line([-28,22, -34,22], BRASS, 1.1)
	_line([-21,29, -31,29], BRASS, 1.1)


func _blade() -> void:
	_plate([-11,9, 14,-23, 26,-31, 21,-13, -3,16], GLASS)
	_plate([-7,12, 24,-28, 19,-12, -3,16], BRASS, BRASS_SHADE, 1.0)
	_plate([-20,5, -17,3, 2,18, 1,23], BRASS)
	_plate([-12,13, -6,18, -17,30, -22,25], TEAL)
	_line([-16,18, -10,21, -17,22, -14,25], LIGHT, 1.0)
	_plate([-25,26, -21,24, -15,29, -16,33, -20,34], BRASS)


func _compass() -> void:
	draw_circle(Vector2.ZERO, 22, GLASS, true, -1, true)
	draw_arc(Vector2.ZERO, 22, 0, TAU, 56, INK, 1.8, true)
	for i in 4:
		var axis := Vector2.UP.rotated(i * PI / 2.0 + 0.28)
		var flank := axis.orthogonal() * 5.0
		var tip := axis * (33.0 if i % 2 == 0 else 26.0)
		draw_colored_polygon(PackedVector2Array([flank, tip, Vector2.ZERO]), GLASS)
		draw_colored_polygon(PackedVector2Array([-flank, tip, Vector2.ZERO]), BRASS)
		draw_polyline(PackedVector2Array([flank, tip, -flank]), INK, 1.7, true)
	draw_circle(Vector2.ZERO, 4.0, INK, true, -1, true)
	draw_circle(Vector2.ZERO, 1.8, LIGHT, true, -1, true)


func _cards() -> void:
	_plate([-31,-13, -13,-25, 9,12, -10,23], BRASS)
	_plate([-22,-23, -2,-27, 8,17, -12,21], GLASS)
	_plate([-8,-26, 22,-21, 16,27, -14,22], GLASS)
	_line([-5,-21, 17,-18, 12,21, -9,18, -5,-21], BRASS_SHADE, 1.0)
	_spark(Vector2(4,0), 10, BRASS)
	draw_circle(Vector2(-2,-15), 1.6, INK, true, -1, true)
	draw_circle(Vector2(10,14), 1.6, INK, true, -1, true)


func _renewal() -> void:
	draw_arc(Vector2.ZERO, 24, -2.9, -0.18, 32, INK, 2.6, true)
	draw_arc(Vector2.ZERO, 24, 0.2, PI - 0.13, 32, INK, 2.6, true)
	_plate([17,-9, 29,-13, 24,1], BRASS)
	_plate([-18,9, -29,13, -24,-1], BRASS)
	_spark(Vector2.ZERO, 16, BRASS_SHADE)
	_spark(Vector2.ZERO, 8, GLASS)


func _anvil() -> void:
	_plate([-31,0, 20,0, 20,6, 10,9, 5,16, 9,21, 17,23, 17,27, -16,27,
			-16,23, -9,21, -6,13, -13,8, -21,7], TEAL)
	_line([-23,3, 15,3], LIGHT, 1.0)
	_plate([-6,-12, 15,-29, 19,-24, -3,-7], BRASS)
	_plate([-18,-18, -10,-24, 2,-9, -6,-3], GLASS)
	_line([-13,-18, -5,-8], ETCH, 1.0)
	_spark(Vector2(2,-4), 3.4, BRASS_SHADE)


func _magnet() -> void:
	draw_arc(Vector2(0,2), 15.0, 0.0, PI, 28, INK, 12.0, true)
	draw_arc(Vector2(0,2), 15.0, 0.0, PI, 28, TEAL, 8.0, true)
	for side: float in [-1.0, 1.0]:
		var x := side * 15.0
		draw_rect(Rect2(x - 5.8,-15,11.6,17.2), INK)
		draw_rect(Rect2(x - 4,-13,8,16), TEAL)
		draw_rect(Rect2(x - 4,-13,8,6), BRASS)
	_spark(Vector2(-3,-22), 6, BRASS_SHADE)
	_spark(Vector2(5,-32), 2.5, BRASS)


func _book() -> void:
	_plate([-28,-18, -10,-19, 0,-13, 10,-19, 26,-17, 25,20, 8,19, 0,24, -10,19, -28,19], TEAL)
	_plate([-24,-22, -10,-22, 0,-16, 10,-22, 24,-21, 22,14, 8,14, 0,20, -8,14, -24,14], GLASS)
	_line([0,-16, 0,18], INK)
	for y: float in [-10, -4, 2]:
		draw_line(Vector2(-19,y), Vector2(-7,y + 2.5), BRASS_SHADE, 1.1, true)
	_spark(Vector2(12,-3), 6, TEAL)


func _hourglass() -> void:
	_plate([-19,-23, 19,-23, 17,-13, 5,-1, 5,2, 17,14, 19,23, -19,23, -17,14, -5,2, -5,-1, -17,-13], GLASS)
	_plate([-12,-13, 12,-13, 0,-1], _accent, TEAL_SHADE, 1.0)
	_plate([-15,19, 0,9, 16,19], BRASS, BRASS_SHADE, 1.0)
	_line([0,1, 0,7], BRASS_SHADE, 1.1)
	_plate([-23,-27, 23,-27, 23,-23, -23,-23], BRASS)
	_plate([-23,23, 23,23, 23,27, -23,27], BRASS)


func _minerals() -> void:
	_plate([-25,0, -21,-11, -12,-11, -4,13, -10,22, -18,19], TEAL)
	_line([-20,-6, -14,16], LIGHT, 1.1)
	_plate([-10,-18, -3,-30, 7,-23, 12,13, 1,26, -8,15], GLASS)
	_plate([-3,-30, 7,-23, 12,13, 1,26, 2,-14], TEAL, TEAL_SHADE, 1.0)
	_plate([7,14, 17,-5, 28,-12, 30,1, 19,23, 8,26], BRASS)
	_line([9,24, 22,2, 28,-9], BRASS_SHADE, 1.1)


func _bellows() -> void:
	_plate([-28,-5, -10,-22, 4,-18, 17,-4, 13,5, -3,13, -23,8], BRASS)
	_plate([-24,-3, -8,-17, 2,-14, 13,-3, 9,1, -5,7, -18,6], TEAL)
	_line([-17,-5, -8,3, 5,-4], GLASS, 1.0)
	_line([-11,-10, -3,-3, 5,-8], GLASS, 1.0)
	_plate([15,-4, 27,1, 29,5, 12,4], GLASS)
	_plate([-25,5, -32,18, -29,20, -19,9], GLASS)
	_line([27,12, 21,16, 18,21], BRASS_SHADE, 1.3)
	_plate([-3,24, 0,14, 4,19, 10,10, 11,18, 14,20, 12,26, 2,27], BRASS)


func _balance() -> void:
	_line([0,-22, 0,22], INK, 2.6)
	_line([-25,-13, 22,-19], TEAL_SHADE, 2.6)
	_plate([-1,-27, 3,-23, 0,-18, -4,-22], BRASS)
	_line([-24,-13, -32,6, -17,6, -24,-13], ETCH, 1.1)
	_line([21,-19, 13,0, 29,0, 21,-19], ETCH, 1.1)
	_plate([-35,6, -14,6, -17,12, -22,14, -28,13, -32,11], BRASS)
	_plate([10,0, 32,0, 29,5, 24,8, 17,7, 13,4], BRASS)
	_plate([-13,27, -10,23, -3,21, 0,16, 4,21, 10,23, 13,27], TEAL)


func _padlock() -> void:
	draw_arc(Vector2(0,-8), 12, PI, TAU, 32, ETCH, 4.0, true)
	_line([-12,-8, -12,1], ETCH, 4.0)
	_line([12,-8, 12,1], ETCH, 4.0)
	_plate([-18,-2, 18,-2, 18,18, 0,27, -18,18], GLASS, ETCH)
	_line([-13,2, 13,2, 13,15, 0,22, -13,15, -13,2], BRASS, 1.0)
	draw_circle(Vector2(0,7), 3.2, INK, true, -1, true)
	_plate([-1,8, 1,8, 2,14, -2,14], INK, INK, 0.8)
