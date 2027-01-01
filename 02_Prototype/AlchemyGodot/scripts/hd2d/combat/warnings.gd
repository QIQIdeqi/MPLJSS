extends RefCounted
## The carrier is the real combat canvas, including its occlusion and
## height-field projection. These pens do not recompute or offset a path.
const KEY := Color("#271021")
const EDGE := Color("#f34426")
const HOT := Color("#ffba5b")


static func _world(layer: CanvasItem):
	# Pooled enemies live under Actors, bosses directly under the field.
	var node := layer.get_parent()
	while node:
		var view = node.get("hd_view")
		if is_instance_valid(view) and is_instance_valid(view.world_view):
			return view.world_view
		node = node.get_parent()
	return null


static func _contrast(layer: CanvasItem) -> Vector2:
	var world = _world(layer)
	if not world or not is_instance_valid(world.weather):
		return Vector2.ZERO
	# Keep a dark key on snow, lift only the hot stroke in dim light.
	var snow := smoothstep(.08, .78, world.weather.snow_cover)
	var dim := maxf(world.dusk_amount * .45, world.night_amount)
	return Vector2(snow, dim * (1.0 - .55 * snow))


static func footprint(layer: CanvasItem, polygon: PackedVector2Array, ink: Color, progress: float) -> void:
	var t := clampf(progress, 0.0, 1.0)
	var hot := smoothstep(0.58, 1.0, t)
	var outline := ink.lerp(EDGE, 0.54)
	var edge := polygon.duplicate()
	edge.append(polygon[0])
	# Even a pale frost or ash surface must retain a dark, fixed contour.
	# The brighter line converges along that exact boundary as commitment
	# approaches. It never expands the danger radius, even for a bent dash.
	var contrast := _contrast(layer)
	var snow := contrast.x
	outline = outline.lerp(HOT, .18 * contrast.y)
	layer.draw_colored_polygon(polygon, Color(outline, ink.a * (0.17 + t*0.11 + .13*snow)))
	layer.draw_polyline(edge, Color(KEY, ink.a*(.94 + .06*snow)), 4.40 + 1.6*snow, true)
	var colours := PackedColorArray()
	colours.resize(edge.size())
	var length := 0.0
	for i in range(1,edge.size()):
		length += edge[i].distance_to(edge[i-1])
	var travelled := 0.0
	for i in edge.size():
		if i > 0:
			travelled += edge[i].distance_to(edge[i-1])
		var position := travelled / maxf(length,0.001)
		var lit := 1.0 - smoothstep(t - 0.035, t + 0.035, position)
		colours[i] = Color(outline.lerp(HOT, 0.04 + lit*0.42 + hot*0.12), ink.a * (0.94 + hot*0.06))
	layer.draw_polyline_colors(edge, colours, 2.20 + .32 * contrast.y, true)


static func tracer(layer: CanvasItem, origin: Vector2, end: Vector2, tint: Color, t: float, side: Vector2) -> void:
	var line := PackedVector2Array([origin-side,end-side,origin+side,end+side])
	var glow := tint.lerp(Color("#d3faff"), 0.41)
	var path := PackedVector2Array([origin-side,end-side,end+side,origin+side])
	layer.draw_colored_polygon(path,Color(tint,0.060))
	var contrast := _contrast(layer)
	var snow := contrast.x
	glow = glow.lerp(Color("#fff1cb"), .24 * contrast.y)
	layer.draw_multiline(line,Color(KEY,.61 + .29*snow),2.9 + 1.3*snow,true)
	layer.draw_multiline(line,Color(tint,0.63),1.0,true)
	# Interrupted centre stroke means a travelling shot. Its moving white
	# notch shows wind-up progress. It is never a continuous damaging beam.
	layer.draw_dashed_line(origin,end,Color(KEY,.74 + .21*snow),3.45 + 1.1*snow,8.5,true,true)
	layer.draw_dashed_line(origin,end,Color(glow,0.61+0.32*t),1.60,8.5,true,true)
	var point := origin.lerp(end, t)
	var tip := origin.direction_to(end)*minf(6.0,origin.distance_to(point))
	var wings := side*0.32
	var arrow := PackedVector2Array([point-tip-wings,point,point-tip+wings])
	layer.draw_polyline(arrow,Color(KEY,0.84),3.6,true)
	layer.draw_polyline(arrow,Color("#fff2d3"),1.8,true)
