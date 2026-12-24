extends Control
## Coordinates stay in chart space. The pointer and rendering share one transform.
signal selected(id: String)
const CHART := preload("res://data/talents/star_chart.gd")
const SERVICE := preload("res://scripts/talents/talent_service.gd")
const ASTROLABE := preload("res://scripts/hd2d/talents/astrolabe.gd")
const COPPER := Color("#f4b076")
const JADE := Color("#8dddc8")
const GOLD := Color("#e2c181")

var states := {}
var choice := "root"
var hover := ""
var zoom := 1.0
var pan := Vector2.ZERO
var pressed_button := MOUSE_BUTTON_NONE
var press_at := Vector2.ZERO
var start_pan := Vector2.ZERO
var dragging := false
var glyphs := {}
var dial: ASTROLABE

func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	mouse_exited.connect(func(): hover = ""; queue_redraw())
	resized.connect(queue_redraw)
	dial = ASTROLABE.new()
	dial.install(self)
	# Rasterize the approved 21 seal symbols once, at a resolution above maximum zoom.
	for id in CHART.GLYPHS:
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="-20 -20 40 40"><path d="%s" fill="none" stroke="white" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>' % CHART.GLYPHS[id]
		var image := Image.new()
		if image.load_svg_from_string(svg, 4) == OK:
			glyphs[id] = ImageTexture.create_from_image(image)

func fit() -> void:
	zoom = 1.0
	pan = Vector2.ZERO
	queue_redraw()

func chart_scale() -> float:
	return maxf(0.02, minf((size.x - 26) / 1210.0, (size.y - 24) / 1130.0)) * zoom

func screen_point(id: String) -> Vector2:
	return size * 0.5 + pan + Vector2(CHART.NODES[id].point) * chart_scale()

func set_state(next_states: Dictionary, selected_id: String, quote: Dictionary) -> void:
	states = next_states
	choice = selected_id
	dial.set_quote(quote)
	queue_redraw()

func _hit(at: Vector2) -> String:
	var best := ""
	var distance := INF
	var small := ASTROLABE.MINOR + 2.0
	for id: String in states:
		var delta := screen_point(id).distance_to(at)
		var radius := (31.0 if states[id].large else small) * chart_scale()
		if delta <= maxf(7.0, radius) and delta < distance:
			best = id
			distance = delta
	return best

func _get_tooltip(at: Vector2) -> String:
	var id := _hit(at)
	if id.is_empty() or dragging:
		return ""
	var state: Dictionary = states[id]
	return "%s\n%s" % ["已点满" if state.status == SERVICE.STATUS_MAXED else "%d 金" % state.price, state.description]

func _limit_pan() -> void:
	var radius := 560.0 * chart_scale()
	pan = pan.clamp(-size * 0.42 - Vector2.ONE * radius, size * 0.42 + Vector2.ONE * radius)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var pos: Vector2 = event.position
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var old := zoom
			zoom = clampf(zoom * (1.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18), 0.65, 4.0)
			var anchor := pos - size * 0.5
			pan = anchor - (anchor - pan) * (zoom / old)
			_limit_pan()
			hover = _hit(pos)
			accept_event()
			queue_redraw()
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed:
				pressed_button = event.button_index
				press_at = pos
				start_pan = pan
				dragging = false
				grab_focus()
			elif pressed_button == event.button_index:
				if not dragging and press_at.distance_to(pos) < 6.0 and event.button_index == MOUSE_BUTTON_LEFT:
					var id := _hit(pos)
					if not id.is_empty(): selected.emit(id)
				pressed_button = MOUSE_BUTTON_NONE
				dragging = false
			accept_event()
	elif event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		var before := hover
		if pressed_button != MOUSE_BUTTON_NONE and (dragging or press_at.distance_to(pos) >= 6.0):
			dragging = true
			pan = start_pan + pos - press_at
			_limit_pan()
			hover = ""
		else:
			hover = _hit(pos)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not hover.is_empty() else Control.CURSOR_DRAG
		if dragging or before != hover:
			queue_redraw()
	elif event is InputEventKey and event.pressed:
		var dir := Vector2.ZERO
		match event.keycode:
			KEY_LEFT: dir = Vector2.LEFT
			KEY_RIGHT: dir = Vector2.RIGHT
			KEY_UP: dir = Vector2.UP
			KEY_DOWN: dir = Vector2.DOWN
		if dir != Vector2.ZERO:
			var next := ""
			var nearest := INF
			for id: String in states:
				var delta: Vector2 = CHART.NODES[id].point - CHART.NODES[choice].point
				if delta.normalized().dot(dir) < 0.68: continue
				var metric := delta.length() / delta.normalized().dot(dir)
				if metric < nearest:
					next = id
					nearest = metric
			if not next.is_empty():
				selected.emit(next)
				if not Rect2(Vector2.ZERO,size).grow(-20).has_point(screen_point(next)):
					pan = -Vector2(CHART.NODES[next].point) * chart_scale()
					queue_redraw()
			accept_event()

func _draw() -> void:
	dial.paint(self)
