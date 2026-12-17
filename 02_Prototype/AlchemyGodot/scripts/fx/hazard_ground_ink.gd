extends RefCounted

const ART := preload("res://scripts/hd2d/art_direction.gd")
const WARNINGS := preload("res://scripts/hd2d/combat/warnings.gd")

const SPORE_FX := "enemy_spore_wafts"

## Small rising clusters reveal a deposit above tall HD grass. Its ground ink owns the footprint.
static func spore_wafts(p) -> bool:
	var patch: Dictionary = p.state.patch
	var left := float(patch.remaining)
	if left <= 0.0:
		return false
	var age := 2.8 - left
	var armed := age >= 0.32
	var alpha := clampf(left / 0.45, 0.0, 1.0)
	var cleanser = p.state.cleanser
	for i in 6:
		var direction := Vector2.from_angle(TAU * i / 6.0 + 0.23)
		var point: Vector2 = p.aim + direction * p.radius * 0.80
		if cleanser != null and cleanser.hazard_safe(int(patch.id), point):
			continue
		var rise := fposmod(age * (1.7 if armed else 0.85) + i * 0.37, 1.0)
		p.billboard("aether_eruption", 0.19 + rise * 0.19, point, 13.0 + rise * 3.0,
				16.0, 21.0 if armed else 14.0, Color(1, 0.46, 0.76, alpha * 0.82))
		p.billboard("aether_dose", 0.33, point, 18.0 + rise * 5.0,
				10.0, 8.0, Color(1, 0.55, 0.78, alpha))
	return true

# Paint the same extent during warning and contact. Each clump stays inside the live radius.
# Cleanser removes only the part of a deposit inside its actual safe polygon.
static func paint(layer: CanvasItem, at: Vector2, radius: float, tint: Color, phase: float,
		armed: bool, visibility := 1.0, cuts: Array = []) -> void:
	# Triangulate tiny flecks near the origin. Far from spawn the world-space
	# polygon area suffers cancellation. Clipping still uses world coordinates.
	if cuts.is_empty():
		layer.draw_set_transform(at)
		at=Vector2.ZERO
	var count := clampi(ceili(radius * 0.52), 15, 72)
	for index in count:
		var turn := index * 2.39996
		var wave := 0.5 + 0.5 * sin(phase * 5.5 + turn * 1.7)
		var span := radius * (0.09 + 0.08 * wave)
		var spread := sqrt((float(index) + 0.45) / float(count))
		var center := at + Vector2.from_angle(turn) * (radius - span) * spread
		var tangent := Vector2.from_angle(turn + wave) * span
		var across := tangent.orthogonal() * (0.46 + wave * 0.22)
		var spot := PackedVector2Array([center - tangent, center - across - tangent * 0.23,
			center + tangent * 0.83, center + across])
		var color := tint.lerp(Color.WHITE, 0.13 + wave * 0.44)
		color.a = visibility * ((0.57 + wave * 0.40) if armed else (0.26 + wave * 0.31))
		if cuts.is_empty():
			layer.draw_colored_polygon(spot, color)
			continue
		var pieces: Array[PackedVector2Array] = [spot]
		for cut: PackedVector2Array in cuts:
			var remainder: Array[PackedVector2Array] = []
			for piece: PackedVector2Array in pieces:
				remainder.append_array(Geometry2D.clip_polygons(piece, cut))
			pieces = remainder
		for piece: PackedVector2Array in pieces:
			if piece.size() >= 3 and not Geometry2D.triangulate_polygon(piece).is_empty():
				layer.draw_colored_polygon(piece, color)
	if cuts.is_empty():
		layer.draw_set_transform(Vector2.ZERO)

# Render in the same local physics pixels as the attack. The battle view
# already projects this canvas onto GroundEffects in HD, including Wilds.
const FLARE := Color("#fff0ba")

static func _arc(at: Vector2, radius: float, start: float, sweep: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps+1:
		points.append(at + Vector2.from_angle(start + sweep*i/steps)*radius)
	return points

static func _stroke(layer: CanvasItem, shape: PackedVector2Array, tint: Color, progress: float) -> void:
	var heat := smoothstep(0.72,1.0,progress)
	var line := tint.lerp(FLARE,heat*0.12)
	line.a = tint.a * (0.17+heat*0.12)
	layer.draw_polyline(shape,line,0.85,true)

static func radial(layer: CanvasItem, at: Vector2, radius: float, tint: Color, progress: float,
		angle := 0.0, half := PI) -> void:
	var t := clampf(progress,0.0,1.0)
	var steps := 32 if half == PI else 16
	var shape := _arc(at,radius,angle-half,half*2.0,steps)
	if half < PI:
		shape.append(at)
	else:
		shape.remove_at(steps)
	if ART.enabled():
		WARNINGS.footprint(layer, shape, tint, t)
		return
	layer.draw_colored_polygon(shape,Color(tint,0.068+0.049*t))
	shape.append(shape[0])
	_stroke(layer,shape,tint,t)

static func footprint(layer: CanvasItem, polygon: PackedVector2Array, tint: Color, progress:float) -> void:
	if polygon.size() < 3:
		return
	var t := clampf(progress,0.0,1.0)
	if ART.enabled():
		WARNINGS.footprint(layer, polygon, tint, t)
		return
	layer.draw_colored_polygon(polygon,Color(tint,tint.a*(0.068+0.049*t)))
	var perimeter := polygon.duplicate()
	perimeter.append(polygon[0])
	_stroke(layer,perimeter,tint,t)

static func capsule(origin:Vector2, end:Vector2,radius:float) -> PackedVector2Array:
	if origin.distance_squared_to(end) < 0.01:
		var disc := _arc(origin,radius,0.0,TAU,32)
		disc.remove_at(disc.size()-1)
		return disc
	var angle := origin.direction_to(end).angle()-PI*.5
	var shape := _arc(origin,radius,angle+PI,PI,12)
	shape.append_array(_arc(end,radius,angle,PI,12))
	return shape

# The footprint is the swept player-contact radius, not the enemy foot disc.
static func rush(layer:CanvasItem, origin:Vector2, end:Vector2, radius:float,
		tint:Color, progress:float, locked:=true) -> void:
	footprint(layer,capsule(origin,end,radius),Color(tint,tint.a*(1.0 if locked else 0.70)),progress)

static func swept(layer:CanvasItem,path:PackedVector2Array,radius:float,tint:Color,progress:float) -> void:
	if path.size()<2:
		return
	var current := capsule(path[0],path[1],radius)
	for i in range(2,path.size()):
		var merged := Geometry2D.merge_polygons(current,capsule(path[i-1],path[i],radius))
		if merged.size()==1:
			current = merged[0]
	footprint(layer,current,tint,progress)

# A moving projectile occupies the current contact width, never the entire
# line at once: thin dashed center path plus a very faint width/depth hint.
static func tracer(layer: CanvasItem, origin: Vector2, end: Vector2, tint: Color, progress: float, radius:float) -> void:
	if origin.distance_squared_to(end) < 1.0:
		return
	var side := origin.direction_to(end).orthogonal()*radius
	if ART.enabled():
		WARNINGS.tracer(layer, origin, end, tint, clampf(progress,0.0,1.0), side)
		return
	var path := PackedVector2Array([origin-side,end-side,end+side,origin+side])
	layer.draw_colored_polygon(path,Color(tint,0.048))
	layer.draw_line(origin-side,end-side,Color(tint,0.11),0.85,true)
	layer.draw_line(origin+side,end+side,Color(tint,0.11),0.85,true)
	layer.draw_dashed_line(origin,end,Color(tint,0.28+0.12*clampf(progress,0.0,1.0)),1.10,8.5,true,true)

# Clamping a ray's x/y independently would bend the preview at arena edges.
static func ray_end(origin: Vector2, delta: Vector2, bounds: Rect2) -> Vector2:
	var fraction := 1.0
	for axis in 2:
		if is_zero_approx(delta[axis]):
			continue
		var limit := bounds.end[axis] if delta[axis] > 0.0 else bounds.position[axis]
		fraction = minf(fraction,(limit-origin[axis])/delta[axis])
	return origin + delta*maxf(fraction,0.0)
