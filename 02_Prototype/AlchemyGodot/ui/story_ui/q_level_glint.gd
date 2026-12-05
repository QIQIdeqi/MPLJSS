extends Control
## Local cartouche above the actual Q button, with no input or layout effects.
const BURST_SECONDS := 0.86
const GOLD := Color("#f4bd61")
const BONE := Color("#fff2cf")
const INK := Color("#382718")

var elapsed := BURST_SECONDS
var pending := false
var spotlight := false
var idle_glow := 0.0
var beat := 0

func _ready() -> void:
	name = "QLevelGlint"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func on_level_gain() -> void:
	pending = true

func update_glint(delta: float, ready: bool, points: int, pulse: float) -> void:
	spotlight = ready and points > 0
	idle_glow = pulse
	if points <= 0:
		pending = false
		elapsed = BURST_SECONDS
	if spotlight and pending:
		pending = false
		elapsed = 0.0
		beat += 1
	elif spotlight:
		elapsed = minf(BURST_SECONDS, elapsed + maxf(0.0, delta))
	else:
		# A burst already seen is not replayed after a modal.
		elapsed = BURST_SECONDS
	visible = spotlight
	if visible:
		queue_redraw()

func active_burst() -> bool:
	return spotlight and elapsed < BURST_SECONDS

func _draw() -> void:
	if not spotlight:
		return
	var center := Vector2(size.x * 0.5, (size.y - 8.0) * 0.5)
	var edge := Vector2(size.x, size.y - 8.0) * 0.5
	_corner_brackets(center, edge + Vector2.ONE * 3.0, 9.0, 0.28 + idle_glow * 0.60)
	if not active_burst():
		return
	var t := elapsed / BURST_SECONDS
	var light := pow(1.0 - t, 1.3)
	var spread := 1.0 - pow(1.0 - t, 2.6)
	var near := edge + Vector2.ONE * (2.0 + spread * 34.0)
	_corner_brackets(center, near, 10.0 + 7.0 * spread, light)
	var halo := PackedVector2Array([center + Vector2(0, -near.y * 1.32), center + Vector2(near.x * 1.26, 0),
		center + Vector2(0, near.y * 1.32), center - Vector2(near.x * 1.26, 0), center - Vector2(0, near.y * 1.32)])
	draw_polyline(halo, Color(INK, 0.46 * light), 5.3, true)
	draw_polyline(halo, Color(GOLD, 0.90 * light), 2.6, true)
	var flash := (1.0 - smoothstep(0.06, 0.32, t))
	if flash > 0.0:
		draw_circle(center, 16.0 + spread * 25.0, Color(GOLD, 0.33 * flash), true, -1.0, true)
		draw_circle(center, 8.0 + spread * 18.0, Color(BONE, 0.71 * flash), true, -1.0, true)
	for i in 12:
		var radial := Vector2.from_angle(TAU * i / 12.0 + (0.07 if i % 2 == 0 else -0.12))
		var mote := center + radial * (19.0 + spread * (56.0 + 9.0 * (i % 3)))
		var p := clampf(t * 1.15 + i % 4 * 0.04, 0.0, 1.0)
		var intensity := (1.0 - p) * (0.73 if i % 3 != 0 else 1.0)
		draw_line(mote - radial * (8.0 + spread * 5.0), mote, Color(GOLD, intensity * 0.72), 2.1, true)
		var side := radial.orthogonal()
		draw_colored_polygon(PackedVector2Array([mote + radial * 5.8, mote + side * 2.7,
			mote - radial * 3.0, mote - side * 2.7]), Color(BONE if i % 3 == 0 else GOLD, intensity))

func _corner_brackets(center: Vector2, edge: Vector2, wing: float, opacity: float) -> void:
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var at := center + edge * Vector2(x, y)
			var path := PackedVector2Array([at - Vector2(x * wing, 0.0), at, at - Vector2(0.0, y * wing)])
			draw_polyline(path, Color(INK, opacity * 0.80), 5.0, true)
			draw_polyline(path, Color(GOLD, opacity), 2.4, true)
