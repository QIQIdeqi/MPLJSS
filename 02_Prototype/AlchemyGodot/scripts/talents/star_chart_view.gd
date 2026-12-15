extends Control
## Coordinates stay in chart space. The pointer and rendering share one transform.
signal selected(id: String)
const CHART := preload("res://data/talents/star_chart.gd")
const SERVICE := preload("res://scripts/talents/talent_service.gd")
const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const ASTROLABE := preload("res://scripts/hd2d/talents/astrolabe.gd")
const COPPER := Color("#f4b076")
const JADE := Color("#8dddc8")
const GOLD := Color("#e2c181")
const GRAPHITE := Color("#6d7782")
const SILVER := Color("#ced2d6")
const INK := Color("#101c28")

var states := {}
var route := {}
var choice := "root"
var hover := ""
var zoom := 1.0
var pan := Vector2.ZERO
var pressed_button := MOUSE_BUTTON_NONE
var press_at := Vector2.ZERO
var start_pan := Vector2.ZERO
var dragging := false
var glyphs := {}
var dust := PackedVector2Array()
var dial: ASTROLABE

func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	mouse_exited.connect(func(): hover = ""; queue_redraw())
	resized.connect(queue_redraw)
	if DIRECTION.enabled():
		dial = ASTROLABE.new()
		dial.install(self)
	# Rasterize the approved 21 seal symbols once, at a resolution above maximum zoom.
	var weight := "2.6" if dial else "2"
	for id in CHART.GLYPHS:
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="-20 -20 40 40"><path d="%s" fill="none" stroke="white" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round"/></svg>' % [CHART.GLYPHS[id], weight]
		var image := Image.new()
		if image.load_svg_from_string(svg, 4) == OK:
			glyphs[id] = ImageTexture.create_from_image(image)
	if dial:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 43907
	for i in 380:
		dust.append(Vector2(rng.randf_range(-1240,1240), rng.randf_range(-840,840)))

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
	route.clear()
	if dial:
		dial.set_quote(quote)
	if not quote.is_empty():
		var last: String = quote.start
		for id in quote.path:
			route[last + ":" + id] = true
			route[id + ":" + last] = true
			last = id
	queue_redraw()

func _hit(at: Vector2) -> String:
	var best := ""
	var distance := INF
	var small := ASTROLABE.MINOR + 2.0 if dial else 13.0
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
		if not dial or dragging or before != hover:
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

func _polygon(center: Vector2, count: int, outer: float, inner: float, angle := -PI/2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in count:
		points.append(center + Vector2.from_angle(angle + TAU * i / count) * (outer if i % 2 == 0 else inner))
	return points

func _outline(points: PackedVector2Array, color: Color, width: float) -> void:
	points.append(points[0])
	draw_polyline(points,color,width,true)

func _draw() -> void:
	if dial:
		dial.paint(self)
		return
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	if states.is_empty(): return
	var s := chart_scale()
	var center := size * 0.5 + pan
	for i in dust.size():
		draw_circle(center + dust[i]*s, 0.9 if i%7==0 else 0.6, Color("#64778599"))
	var brass := Color("#736346")
	for r: int in [54,69,79,150,274,280,477,515,522,539]:
		draw_arc(center, r*s, 0.0, TAU, 150, Color(brass,0.62 if r>500 else 0.32), 1.0, true)
	for i in 180:
		var axis := Vector2.from_angle(TAU*i/180.0)
		var start := 522 if i%15 == 0 else (527 if i%5 == 0 else 533)
		draw_line(center + axis*start*s, center + axis*539*s, Color(brass,.65), 1.0, true)
	for tilt: float in [PI/2, -PI/2]:
		_outline(_polygon(center,3,480*s,480*s,tilt), Color(brass,.62), 1.0)
	_outline(_polygon(center,4,274*s,274*s,-PI/4), Color(brass,.38), 1.0)
	_outline(_polygon(center,4,146*s,146*s), Color(brass,.38), 1.0)
	for i in 6:
		var axis := Vector2.from_angle(PI/6 + i*TAU/6.0)
		draw_arc(center+axis*181*s,93*s,0,TAU,72,Color("#71859233"),1.0,true)
	for edge: Array in CHART.LINKS:
		var a: Dictionary = states[edge[0]]
		var b: Dictionary = states[edge[1]]
		var lit: bool = a.rank>0 and b.rank>0
		var color := (COPPER if b.route=="combat" else JADE) if lit else GRAPHITE
		if route.has(edge[0]+":"+edge[1]): color = GOLD
		draw_line(screen_point(edge[0]), screen_point(edge[1]), color, maxf(1.3, s*(3.0 if lit else 2.2)), true)
	for id: String in states:
		_draw_star(id, s)

func _draw_star(id: String, s: float) -> void:
	var state: Dictionary = states[id]
	var pos := screen_point(id)
	var lit: bool = state.rank > 0
	var tint := (COPPER if state.route == "combat" else JADE) if lit else Color("#818790")
	if id == "root": tint = GOLD
	var rim := SILVER if state.status == SERVICE.STATUS_READY and not lit else tint
	var radius: float = (28.0 if id == "root" else (19.0 if state.large else 9.0)) * s
	if state.large:
		draw_colored_polygon(_polygon(pos,16,radius*1.48,radius*.75),Color(tint,.80 if lit else .46))
		draw_circle(pos,radius*1.12,INK,true,-1,true)
		draw_arc(pos,radius*1.12,0,TAU,40,rim,maxf(1,s*1.8),true)
		draw_circle(pos,radius*.91,Color("#28384a") if lit else Color("#333a43"),true,-1,true)
		draw_arc(pos,radius*.9,0,TAU,36,Color(rim,.65),1,true)
		if glyphs.has(id):
			var box := Vector2.ONE * radius * 1.83
			draw_texture_rect(glyphs[id],Rect2(pos-box*.5,box),false,tint.lightened(.12))
		if state.max_rank > 1 and lit:
			for i in int(state.max_rank):
				var pip := pos + Vector2((i - (state.max_rank-1)*.5)*6, 24)*s
				draw_circle(pip,maxf(1.3,2.5*s),tint if i<state.rank else GRAPHITE)
	else:
		var shape := _polygon(pos,8,radius*1.12,radius*.43)
		draw_colored_polygon(shape,tint if lit else Color("#373d46"))
		_outline(shape,rim,maxf(.9,s*1.4))
		draw_circle(pos,maxf(1,s*2.2),rim)
	if id == choice or id == hover:
		draw_arc(pos,radius*1.65 + 2.0,0,TAU,40,GOLD if id == choice else SILVER,1.5,true)
