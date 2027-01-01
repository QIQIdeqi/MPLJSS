extends Control
## Lightweight loading art. The caller owns loading state and scene handoff.
## Pre-baked right-facing alpha strip: no runtime readback, shader, or player scene.
const RUN := preload("res://art/lilita_motion/lilita_loading.png")
const FRAME := Vector2(80, 112)
const FRAME_COUNT := 12
const FRAMES_PER_SECOND := 24.0
const TURN_SECONDS := 0.8
const BEADS := 12

var _elapsed := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed = fmod(_elapsed + delta, 4.0)
	queue_redraw()

func _draw() -> void:
	paint(self)

func paint(canvas: Object) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	# Against the bottom right, including on ultrawide and compact windows.
	var unit := minf(size.x / 960.0, size.y / 720.0)
	if unit <= 0:
		return
	var spinner := (size - Vector2(60, 72) * unit).round()
	var runner := (spinner - Vector2(68, 0) * unit).round()
	var bounds := (FRAME * (0.75 * unit)).round()
	var index := floori(_elapsed * FRAMES_PER_SECOND + 0.0001) % FRAME_COUNT
	var region := Rect2(Vector2(FRAME.x * index, 0), FRAME)
	var target := Rect2((runner - bounds * 0.5).round(), bounds)
	canvas.draw_texture_rect_region(RUN, target, region)
	# A clockwise ring of tapered pinpoints, led by one alchemical glint.
	for i in BEADS:
		var t := float(i) / BEADS
		var a := TAU * (_elapsed / TURN_SECONDS - t) - PI * 0.5
		var spot := spinner + Vector2.from_angle(a) * (16.0 * unit)
		if i == 0:
			_draw_glint(canvas, spot, unit)
		else:
			var brightness := 1.0 - 0.81 * t
			canvas.draw_circle(spot, (3.1 - 1.8 * t) * unit, Color(brightness, brightness, brightness), true, -1.0, true)

func _draw_glint(canvas: Object, center: Vector2, unit: float) -> void:
	var outline := PackedVector2Array()
	for v in [Vector2(0, -6), Vector2(1.6, -1.6), Vector2(5.5, 0), Vector2(1.6, 1.6),
			Vector2(0, 6), Vector2(-1.6, 1.6), Vector2(-5.5, 0), Vector2(-1.6, -1.6)]:
		outline.append(center + v * unit)
	canvas.draw_colored_polygon(outline, Color.WHITE)
