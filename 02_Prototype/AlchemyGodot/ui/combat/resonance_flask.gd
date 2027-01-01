extends RefCounted
## Shared by the live mini flask and its magnified view. Coordinates below are
## relative to the center of the glass. No local timers or preview recipes.

const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const GRAPHICS := preload("res://scripts/settings/graphics.gd")
const WARNING_SECONDS := 2.0
const BATTLE := preload("res://scripts/run/quality_battle.gd")
const REACTIONS := BATTLE.REACTIONS
const MARKS := preload("res://art/ui/combat/apothecary/resonance_marks.png")
const ROWS := ["star", "tide", "crystal", "aether"]
const GLASS := [Color("#ffd76a"), Color("#9effe4"), Color("#e9faff"), Color("#f1d0ff")]
const RIM := [Color("#f47d29"), Color("#26d6ba"), Color("#8cceff"), Color("#cb8bf4")]
const BOTTLE := [Color("#79320d"), Color("#084742"), Color("#18375b"), Color("#42245b")]
const EDGE := Color("#281d1a")
const RELEASE_TIME := 0.48
const WINDUP_START := 1.0 - BATTLE.FUSION.WINDUP_SECONDS / BATTLE.PERIOD
const CELL := 256.0
# Star centers, lengths and angles in the original 100-unit medallions.
# Columns follow REACTIONS.SHAPES, including the original ember at [0,5].
const FOCI := [
	[[0,2,24,0]], [[0,10,20,0]], [[13,-12,18,0],[-7,10,11,0]],
	[[19,-12,19,31]], [[0,1,22,0]], [[0,4.5,20,0]],
	[[16,-9,18,0]], [[18,1,15,-12]], [[-3,0,19,0]],
	[[10,-10,15,19]], [[0,0,19,-24]], [[-1,1,18,0]],
	[[0,4,23,0]], [[0,-9,19,0]], [[1,5,19,0]],
	[[0,1,22,0]], [[-5,0,20,0]], [[0,2,19,0]],
	[[0,10,20,0]], [[0,0,16,0]], [[-15,-8,15,-18],[16,8,10,-18]],
	[[0,-1,17,0]], [[-21,2,16,9],[20,-3,16,-9]], [[14,-15,19,13]],
]

# The live rack retains the two fixed layers. One-shot and enlarged
# draws use the same commands in the same order.
enum Part { ALL, GLOW, SHELL, MOTES, GLASS_FRONT, DIAL }

static func paint(view: Control, center: Vector2, zoom: float, recipe: Dictionary,
		charge: float, window: bool, flash: float, clock: float, large: bool, selected: bool,
		part := Part.ALL) -> void:
	var row := ROWS.find(recipe.get("family", ""))
	var column := REACTIONS.SHAPES.find(recipe.get("shape", ""))
	var full := row >= 0 and column >= 0
	var scale := Vector2.ONE * zoom
	var outline := selected and (large or not full)
	view.draw_set_transform(center, 0.0, scale)
	if part == Part.ALL or part == Part.GLOW:
		LIGHT.halo(view, Vector2.UP, 50.0 if large else 38.0, Color("#151317ae"))
		if full:
			if selected or window or flash > 0.0 or (column == 0 and charge > WINDUP_START):
				LIGHT.halo(view, Vector2.ZERO, 50.0 if large else 46.0, Color(RIM[row], 0.47 + 0.08 * sin(clock * 4.0)))
			if flash > 0.0:
				_release(view, 1.0 - clampf(flash / RELEASE_TIME, 0.0, 1.0))
	if part == Part.ALL or part == Part.SHELL:
		if outline:
			view.draw_arc(Vector2.ZERO,28.2,0,TAU,80,LIGHT.GLOW,4.6,true)
			view.draw_arc(Vector2.ZERO,28.2,0,TAU,80,LIGHT.FOCUS,2.0,true)
		_stand(view,outline)
		view.draw_set_transform(center, -0.53, Vector2(0.82, 1.0) * zoom)
		_neck(view,false,outline)
		view.draw_set_transform(center, 0.0, scale)
		if full:
			view.draw_circle(Vector2.ZERO, 27.1, GLASS[row], true, -1.0, true)
			view.draw_circle(Vector2.ZERO, 25.8, RIM[row], true, -1.0, true)
			view.draw_circle(Vector2.ZERO, 24.5, BOTTLE[row], true, -1.0, true)
			var region := Rect2(Vector2(column, row) * CELL, Vector2.ONE * CELL)
			view.draw_texture_rect_region(MARKS, Rect2(-23.6, -23.6, 47.2, 47.2), region)
		else:
			# A dry, see-through vessel. No latent symbol, arc or travelling glints.
			view.draw_circle(Vector2.ZERO, 27.1, Color("#17262b76"), true, -1.0, true)
			view.draw_arc(Vector2.ZERO, 25.3, 0.0, TAU, 80, Color("#b0d7d056"), 3.6, true)
			view.draw_arc(Vector2.ZERO, 21.9, 0.7, 2.55, 30, Color("#b5ece239"), 1.4, true)
	if full and (part == Part.ALL or part == Part.MOTES):
		_emblem(view, row, column, charge, window, flash, clock)
	if part == Part.ALL or part == Part.GLASS_FRONT:
		_glass(view)
		view.draw_set_transform(center, 0.63, scale)
		_neck(view,true,outline)
		view.draw_set_transform(center, 0.0, scale)
		if full and not large:
			_clock_track(view)
	if part == Part.ALL or part == Part.DIAL:
		if large:
			var jewel: Color = RIM[row] if full else Color("#b6c3b9")
			_collar(view, Color("#fffcd1") if full and (window or flash > 0.0) else jewel)
		elif full:
			_clock_arc(view, clampf(charge, 0.0, 1.0), Color("#fff1a4") if window else RIM[row])
		if full and (large or selected):
			LIGHT.star(view, Vector2(-21.5,-11.8), 1.8 + 0.9 * sin(clock * 4.3), Color("#fffceb"))
		if full and recipe.get("strong",false) and (window or flash > 0.0 or charge >= 1.0-WARNING_SECONDS/BATTLE.PERIOD):
			var quiet := GRAPHICS.workshop_low_flash(view.get_node_or_null("/root/GameSettings"))
			for sign_x in [-1,1]:
				var p := Vector2(sign_x*6.5,-35.0)
				var glint := 5.5 if quiet else 6.0+0.9*sin(clock*5.0)
				LIGHT.halo(view,p,10.0,Color("#ffb84466"))
				LIGHT.star(view,p,glint+1.7,EDGE)
				LIGHT.star(view,p,glint,Color("#fff5b5"))
	view.draw_set_transform(Vector2.ZERO)

static func _emblem(view: Control, row: int, column: int, charge: float,
		window: bool, flash: float, clock: float) -> void:
	var strength := 0.34 * smoothstep(WINDUP_START, 1.0, charge) if column == 0 else 0.0
	if window:
		strength = 0.67 + 0.12 * sin(clock * 3.3)
	elif flash > 0.0:
		strength = sin(PI * flash / RELEASE_TIME)
	var light: Color = GLASS[row]
	var points: Array = FOCI[row * REACTIONS.SHAPES.size() + column]
	for i in points.size():
		var point: Array = points[i]
		var p := Vector2(point[0], point[1]) * 0.472
		var pulse := pow(0.5 + 0.5 * cos((clock - 0.22 * i) * 3.2), 7.0)
		var t := RELEASE_TIME - flash - 0.07 - 0.11 * i
		var brightness := (0.18 + 0.37 * strength) * pulse + 0.64 * maxf(0.0, 1.0 - t * t / 0.05)
		if brightness > 0.01:
			LIGHT.halo(view, p, 6.7 + strength * 2.2, Color(Color("#ffc843"), brightness * 0.68))
			LIGHT.star(view, p, float(point[2]) * 0.46 * (0.74 + brightness * 0.6),
					Color(Color("#ffffce"), brightness), deg_to_rad(point[3]))
	for i in 2:
		var angle := 0.78 + clock * 0.68 + PI * i
		view.draw_arc(Vector2.ZERO, 22.6, angle, angle + 0.52, 12, Color(light, 0.33 + 0.4 * strength), 1.6, true)
	var count := 13 if window or flash > 0.0 else 6
	for j in count:
		var angle := j * 2.4 + clock * (0.51 + j % 4 * 0.09)
		var p := Vector2.from_angle(angle) * (21.4 + cos(j + clock * 1.5) * 1.25)
		var extent := (1.0 + 0.7 * sin(clock * 3.0 + 0.84 * j)) * (1.0 + 0.54 * strength)
		LIGHT.star(view, p, extent, Color(light, 0.56 + 0.22 * cos(angle * 4.0)))
	if strength > 0.0:
		view.draw_arc(Vector2.ZERO, 23.5, 0.0, TAU, 80, RIM[row], 1.8 + strength * 1.3, true)
		view.draw_arc(Vector2.ZERO, 22.1, 0.0, TAU, 80, Color(Color("#fff4ca"), strength * 0.68), 0.94, true)

static func _glass(view: Control) -> void:
	view.draw_arc(Vector2.ZERO, 27.1, 0.0, TAU, 80, EDGE, 2.15, true)
	view.draw_arc(Vector2.ZERO, 25.42, 0.0, TAU, 80, Color("#ffffcfb5"), 1.1, true)
	view.draw_arc(Vector2.ZERO, 24.4, 2.87, 3.71, 20, Color("#fff5d6e3"), 1.62, true)
	_oval(view, Vector2(-17.1,-16.8), Vector2(5.1,1.9), Color("#fffde7ea"), -0.8)
	_oval(view, Vector2(-23,-6.4), Vector2(1.29,2.7), Color("#fffff1"), 0.26)
	_oval(view, Vector2(17.6,16.7), Vector2(2.55,1.12), Color("#fffac9ac"), -0.72)
	view.draw_arc(Vector2.ZERO, 24.1, 0.065, 0.64, 14, Color("#fffcdbc4"), 1.2, true)

const START := PI + 0.5
const END := -0.5
const RADIUS := 29.3

static func _clock_track(view: Control) -> void:
	view.draw_arc(Vector2.ZERO, RADIUS, END, START, 65, EDGE, 3.55, true)
	view.draw_arc(Vector2.ZERO, RADIUS, END, START, 65, Color("#73543c"), 1.85, true)

static func _clock_arc(view: Control, progress: float, tint: Color) -> void:
	var angle := lerpf(START, END, progress)
	if progress > 0.001:
		view.draw_arc(Vector2.ZERO, RADIUS, angle, START, 65, tint, 2.02, true)
	var p := Vector2.from_angle(angle) * RADIUS
	LIGHT.diamond(view, p, 2.65, Color("#704021"))
	LIGHT.diamond(view, p, 1.85, Color("#ffffd8"))

static func _stand(view: Control, outline: bool) -> void:
	_oval(view, Vector2(0,34), Vector2(26,2.4), Color("#16101351"))
	for k in range(-1, 2):
		var leg := PackedVector2Array([Vector2(k*13,23), Vector2(k*20,29), Vector2(k*17.3,34)])
		if k != 0:
			leg.append(Vector2(k*21.6,34))
		if outline:
			view.draw_polyline(leg,LIGHT.FOCUS,5.2,true)
		view.draw_polyline(leg, EDGE, 3.35, true)
		view.draw_polyline(leg, Color("#8e613c"), 1.52, true)
		if k != 0:
			view.draw_line(leg[1], Vector2(k*18.9,31), Color("#e0ac61"), 0.72, true)

static func _collar(view: Control, tint: Color) -> void:
	var band := PackedVector2Array([Vector2(-19,21),Vector2(-13,24),Vector2(-1,26),Vector2(12,24),Vector2(19,21)])
	view.draw_polyline(band, EDGE, 3.62, true)
	var copper := PackedColorArray([Color("#61341f"),Color("#c68a41"),Color("#f9d894"),Color("#aa5725"),Color("#5a321e")])
	view.draw_polyline_colors(band, copper, 1.9, true)
	LIGHT.diamond(view, Vector2(0,26.4), 4.0, Color("#45291b"))
	LIGHT.diamond(view, Vector2(0,26.4), 3.1, Color("#ebba65"))
	LIGHT.diamond(view, Vector2(0,26.4), 1.95, tint)

static func _neck(view: Control, front: bool, outline: bool) -> void:
	var top := -47.5 if front else -44.8
	var bottom := -22.0 if front else -24.0
	var lip := top + 6.8
	# Both necks belong to the same sphere, but the right one occludes the rim.
	var neck := PackedVector2Array([Vector2(-7.5,bottom),Vector2(-4.9,top+5),
			Vector2(4.9,top+5),Vector2(7.5,bottom)])
	if outline:
		# Stop the front outline where the neck joins the glass.
		var edge := PackedVector2Array([Vector2(-6.9,-27),neck[1],neck[2],Vector2(6.9,-27)])
		view.draw_polyline(edge,LIGHT.GLOW,6.0,true)
		view.draw_polyline(edge,LIGHT.FOCUS,3.75,true)
		view.draw_rect(Rect2(-7.86,lip-2.75,15.72,7.05),LIGHT.FOCUS)
		view.draw_rect(Rect2(-6.7,top,13.4,5.4),LIGHT.FOCUS)
		_oval(view,Vector2(0.1,top+0.1),Vector2(6.63,3.61),LIGHT.FOCUS)
	view.draw_polygon(neck, PackedColorArray([Color("#987342"),Color("#fff7c3"),Color("#c69957"),Color("#86582e")]))
	neck.append(neck[0])
	view.draw_polyline(neck, EDGE, 1.6, true)
	view.draw_colored_polygon(PackedVector2Array([Vector2(-6,bottom),Vector2(-4.4,top+7),
			Vector2(-2.6,top+7),Vector2(-4.8,bottom)]), Color("#fffdf4"))
	view.draw_colored_polygon(PackedVector2Array([Vector2(-4.8,bottom),Vector2(-2.6,top+7),
			Vector2(1.3,top+7),Vector2(2,bottom)]), Color("#fff1bc99"))
	view.draw_line(Vector2(3.5,top+8),Vector2(4.3,bottom),Color("#ffe9bc"),1.7,true)
	if front:
		_oval(view, Vector2(0,bottom), Vector2(8.1,3.18), Color("#fff5ce"))
		_oval(view, Vector2(0,bottom), Vector2(6.86,1.94), Color("#b8915c"))
		_oval(view, Vector2(0,bottom+0.16), Vector2(5.47,1.46), Color("#6e583c99"))
	var cork := PackedVector2Array([Vector2(-4.15,lip),Vector2(-5.15,top+0.75),
			Vector2(5.15,top+0.35),Vector2(4.3,lip)])
	view.draw_polygon(cork, PackedColorArray([Color("#a55d32"),Color("#cf9151"),Color("#8f4e25"),Color("#67371d")]))
	cork.append(cork[0])
	view.draw_polyline(cork, EDGE, 1.38, true)
	_oval(view, Vector2(0.1,top+0.1), Vector2(5.63,2.61), EDGE)
	_oval(view, Vector2(0.1,top+0.1), Vector2(4.53,1.51), Color("#dca15c"))
	view.draw_line(Vector2(-2.8,top-0.6),Vector2(-0.6,top-1),Color("#ffe5a1"),0.95,true)
	view.draw_rect(Rect2(-2,top+3,1.3,1.4),Color("#854722"))
	view.draw_rect(Rect2(1.5,top+2,1,1),Color("#84502d"))
	view.draw_rect(Rect2(-6.86,lip-1.75,13.72,5.05),EDGE)
	view.draw_rect(Rect2(-6.15,lip-1.05,12.3,3.65),Color("#a25f29"))
	view.draw_rect(Rect2(-4.5,lip-1.05,6,3.65),Color("#dfac62"))
	view.draw_polyline(PackedVector2Array([Vector2(-5.4,lip-1),Vector2(-4,lip),
			Vector2(-0.8,lip+0.7),Vector2(4.6,lip-0.1)]),Color("#fff6cb"),0.8,true)
	view.draw_line(Vector2(-4.45,lip),Vector2(-4.45,lip+1.8),Color("#fffceb"),1.4,true)

static func _release(view: Control, fraction: float) -> void:
	var alpha := sin(PI * fraction) * (1.0 - fraction * 0.6)
	for j in 14:
		var p := Vector2.from_angle(j * TAU / 14.0 + 0.13) * (27.0 + 18.0 * fraction + j % 3 * 2)
		LIGHT.star(view, p, 1.4 + j % 3, Color(Color("#ffed84"), alpha))

# Only the fixed stand, necks and glass highlights call this helper.
static var _oval_points := {}

static func _oval(view: Control, p: Vector2, radii: Vector2, tint: Color, angle := 0.0) -> void:
	var key := [p,radii,angle]
	if not _oval_points.has(key):
		var points := PackedVector2Array()
		for i in 20:
			points.append(p + (Vector2.from_angle(i * TAU / 20.0) * radii).rotated(angle))
		_oval_points[key] = points
	view.draw_colored_polygon(_oval_points[key], tint)
