extends Control
## The graph owns selection, input and the world-to-screen transform.
## Its cached draw list contains all still metalwork. This small overlay
## animates only the reticle and the trace of the quoted purchase path.
const F := preload("res://scripts/hd2d/folio.gd")
const CHART := preload("res://data/talents/star_chart.gd")
const SERVICE := preload("res://scripts/talents/talent_service.gd")
const FACE := preload("res://shaders/hd2d/talents/orrery.gdshader")
const COPPER := Color("#ffae6e")
const JADE := Color("#78e4c4")
const SILVER := Color("#e1f6ff")
const DORMANT := Color("#90a6b3")
const SHORT := Color("#b49266")
const BRONZE := Color("#a56e42")
const SHADOW := Color("#040b12")
const MAJOR := 26.0
const MINOR := 14.0
static var _light: GradientTexture2D
var enamel := ShaderMaterial.new()
var path := PackedStringArray()
var _selected := Vector2.ZERO
var _radius := 0.0
var _trace := PackedVector2Array()
var _phase := 0.0
var _tick := 0.0


func install(graph: Control) -> void:
	var substrate := ColorRect.new()
	substrate.name = "EngravedPlate"
	substrate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	substrate.show_behind_parent = true
	enamel.shader = FACE
	substrate.material = enamel
	graph.add_child(substrate)
	substrate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	name = "StarTrace"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	graph.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(_visibility)
	_visibility()


func _visibility() -> void:
	set_process(is_visible_in_tree())


func set_quote(quote: Dictionary) -> void:
	path.clear()
	if not quote.is_empty():
		path.append(quote.start)
		for id in quote.path:
			path.append(id)
	_phase = 0.0


func _process(delta: float) -> void:
	_tick += delta
	if _tick >= 1.0 / 30.0:
		_phase += _tick
		_tick = 0.0
		queue_redraw()


# Called from the original chart's _draw. No parallel layout or hit map.
func paint(view) -> void:
	var s: float = view.chart_scale()
	var center: Vector2 = view.size * 0.5 + view.pan
	enamel.set_shader_parameter("calibration", s)
	enamel.set_shader_parameter("panel_size", view.size)
	enamel.set_shader_parameter("pivot", center)
	_trace.clear()
	_radius = 0.0
	if view.states.is_empty():
		return
	_mounts(view, center, s)
	var points := {}
	for id: String in view.states:
		points[id] = view.screen_point(id)
	for edge: Array in CHART.LINKS:
		var a: Dictionary = view.states[edge[0]]
		var b: Dictionary = view.states[edge[1]]
		var start: Vector2 = points[edge[0]]
		var stop: Vector2 = points[edge[1]]
		var lit: bool = a.rank > 0 and b.rank > 0
		var dye := COPPER if b.route == "combat" else JADE
		var ink := Color("#725c4c") if b.route == "combat" else Color("#3c6669")
		var width := maxf(1.35, s * 3.5)
		view.draw_line(start, stop, SHADOW, width + 2.0, true)
		if lit:
			view.draw_line(start, stop, Color(dye, .19), width * 3.8, true)
			view.draw_line(start, stop, dye, width * 1.4, true)
			view.draw_line(start, stop, Color(F.PAPER, .66), maxf(.8, s), true)
		else:
			if a.rank > 0 or b.rank > 0:
				ink = SILVER if a.status == SERVICE.STATUS_READY or b.status == SERVICE.STATUS_READY else SHORT
			view.draw_line(start, stop, ink, width, true)
	for id in path:
		_trace.append(points[id])
	if _trace.size() > 1:
		view.draw_polyline(_trace, Color("#efa13744"), maxf(6.0, s * 14.0), true)
		view.draw_polyline(_trace, F.GOLD, maxf(2.3, s * 5.2), true)
		view.draw_polyline(_trace, F.PAPER, maxf(.9, s * 1.4), true)
	for id: String in view.states:
		var state: Dictionary = view.states[id]
		var position_at: Vector2 = points[id]
		var radius := (MAJOR if state.large else MINOR) * s
		var on_path := id in path
		var accent := tone(state)
		if state.large:
			seal(view, position_at, radius, view.glyphs.get(id), state, on_path)
		else:
			star(view, position_at, radius, accent, state.rank > 0, state.status, on_path)
		if id == view.choice:
			_selected = position_at
			_radius = radius + maxf(2.4, s * 4.4)
		elif id == view.hover:
			view.draw_arc(position_at, radius + 3.0, 0, TAU, 48, SILVER, 1.3, true)
	queue_redraw()


static func tone(state: Dictionary) -> Color:
	if state.route == "shared":
		return F.GOLD
	if state.rank > 0:
		return COPPER if state.route == "combat" else JADE
	if state.status == SERVICE.STATUS_READY:
		return SILVER
	return SHORT if state.status == SERVICE.STATUS_NO_GOLD else DORMANT


static func _mounts(node: Control, origin: Vector2, s: float) -> void:
	# Twelve inlaid pivots on the brass bezel. Keep them away from
	# the outermost selectable stars on the radius-492 arc.
	for i in 12:
		var normal := Vector2.from_angle(TAU * i / 12.0)
		var point := origin + normal * 532.0 * s
		var diameter := 15.0 * s if i % 3 == 0 else 10.0 * s
		diamond(node, point, diameter + 2.2, SHADOW)
		diamond(node, point, diameter, F.GOLD if i % 3 == 0 else BRONZE)
		diamond(node, point, diameter * .61, F.INK)
		diamond(node, point, diameter * .34, F.MINT if i % 3 == 0 else F.GOLD)


static func diamond(node: CanvasItem, p: Vector2, r: float, color: Color) -> void:
	node.draw_colored_polygon(PackedVector2Array([p + Vector2.UP*r, p + Vector2.RIGHT*r,
		p + Vector2.DOWN*r, p + Vector2.LEFT*r]), color)


static func _aura(node: CanvasItem, p: Vector2, r: float, tint: Color) -> void:
	if not _light:
		_light = GradientTexture2D.new()
		_light.gradient = Gradient.new()
		_light.gradient.offsets = PackedFloat32Array([0.0, .43, .72, 1.0])
		_light.gradient.colors = PackedColorArray([Color.WHITE, Color("#ffffff78"),
			Color("#ffffff1a"), Color("#ffffff00")])
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(.5, .5)
		_light.fill_to = Vector2(1, .5)
		_light.width = 96
		_light.height = 96
	var half := Vector2.ONE * r * 1.95
	node.draw_texture_rect(_light, Rect2(p - half, half * 2.0), false, tint)


static func star(node: CanvasItem, p: Vector2, r: float, tint: Color, lit: bool,
		status: StringName, quoted := false) -> void:
	var ready := status == SERVICE.STATUS_READY
	if ready or lit:
		_aura(node, p, r, tint)
	var rim := F.GOLD if quoted else tint
	node.draw_circle(p, r + .6, SHADOW, true, -1, true)
	# A cut stone has a bright upper face and a darker lower facet.
	if lit or ready:
		node.draw_arc(p, r * .91, 0, TAU, 28, rim, maxf(.9, r*.12), true)
		var rays := PackedVector2Array()
		for i in 8:
			rays.append(p + Vector2.from_angle(i * PI/4) * r * (1.1 if i%2 == 0 else .39))
		node.draw_colored_polygon(rays, tint)
		diamond(node, p, r * .55, tint.darkened(.32))
		diamond(node, p + Vector2.UP * .10 * r, r * .34, F.PAPER)
	else:
		diamond(node, p, r, rim)
		diamond(node, p, r * .72, Color("#203543"))
		diamond(node, p, r * .38, tint.lightened(.16))
		if status == SERVICE.STATUS_NO_GOLD:
			node.draw_arc(p, r, 0.4, 2.74, 16, SHORT, 1.3, true)
			node.draw_arc(p, r, PI+.4, PI+2.74, 16, SHORT, 1.3, true)


static func seal(node: CanvasItem, p: Vector2, r: float, glyph: Texture2D,
		state: Dictionary, quoted := false) -> void:
	var tint := tone(state)
	var lit: bool = state.rank > 0
	var ready: bool = state.status == SERVICE.STATUS_READY
	var colour := COPPER if state.route == "combat" else JADE
	var rim := F.GOLD if quoted else tint
	var border := rim if lit or ready or quoted else colour.darkened(.48)
	if lit or ready:
		_aura(node, p, r, tint)
	node.draw_circle(p + Vector2.DOWN * r * .12, r + 1.7, Color("#020810bb"), true, -1, true)
	node.draw_circle(p, r + 1, SHADOW, true, -1, true)
	node.draw_circle(p, r, border.darkened(.36), true, -1, true)
	node.draw_arc(p, r * .94, PI*.83, TAU*.94, 40, border.lightened(.25), maxf(1.1, .14*r), true)
	node.draw_arc(p, r * .94, .04, PI*.72, 28, border, maxf(.8, .085*r), true)
	node.draw_circle(p, r * .80, SHADOW, true, -1, true)
	var enamel_color := Color("#172939").lerp(tint, .25) if lit else Color("#1d303f")
	node.draw_circle(p, r * .71, enamel_color, true, -1, true)
	node.draw_arc(p, r * .72, PI, TAU, 26, Color(rim, .58), maxf(.75, .045*r), true)
	for sign_x in [-1, 1]:
		diamond(node, p + Vector2.RIGHT * r * sign_x, r * .18, border)
	if glyph:
		var width := r * (1.46 if state.route == "shared" else 2.00)
		var rect := Rect2(p - Vector2.ONE * width * .5, Vector2.ONE * width)
		node.draw_texture_rect(glyph, rect, false, F.PAPER if lit else tint.lightened(.28))
	if state.max_rank > 1:
		for i in int(state.max_rank):
			var index: float = i - (state.max_rank-1) * .5
			var pip := p + Vector2.from_angle(PI*.5 - .40*index) * r
			diamond(node, pip, maxf(2.0, r * .22), SHADOW)
			var pip_color := SILVER if lit and ready and i == state.rank else Color("#576b73")
			diamond(node, pip, maxf(1.4, r * .15), tint if i < state.rank else pip_color)


func _draw() -> void:
	if _radius <= 0.0:
		return
	var breath := (1.0 + sin(_phase * 2.2)) * .5
	for i in 4:
		var start := PI * i * .5
		draw_arc(_selected, _radius, start + .13, start + 1.44, 24, Color(F.GOLD,.75+.25*breath), 1.6, true)
		var tip := _selected + Vector2.from_angle(start) * (_radius + breath * .8)
		diamond(self, tip, 3.2, F.GOLD)
		diamond(self, tip, 1.4, F.PAPER)
	var spark := _selected + Vector2.from_angle(_phase * .86) * _radius
	_aura(self, spark, 4.2, F.GOLD)
	diamond(self, spark, 1.8, F.PAPER)
	if _trace.size() < 2:
		return
	# A small highlight travels along the actual quote in purchase order.
	var travel := fmod(_phase * 2.1, float(_trace.size()-1))
	var light := _trace[int(travel)].lerp(_trace[int(travel)+1], fposmod(travel, 1.0))
	_aura(self, light, 4.3, F.GOLD)
	diamond(self, light, 2.9, F.PAPER)
