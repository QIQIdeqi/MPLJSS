extends RefCounted

const BOUNDARY := preload("res://scripts/world_events/boundary.gd")
const ROAD_RADIUS := 138.0
const HUB_RADIUS := 340.0
const PAD_RADIUS := 345.0

## Positive result is clearance from the reserved gameplay union, not from
## its enormous bounding box. Peripheral attractions can use remaining land.
static func clearance(site: Dictionary, at: Vector2) -> float:
	var center: Vector2 = site.position
	var distance := center.distance_to(at)-float(site.get("hub_radius", HUB_RADIUS))
	for pad: Vector2 in site.get("placements",[]):
		distance=minf(distance,pad.distance_to(at)-float(site.get("pad_radius", PAD_RADIUS)))
		var nearest := Geometry2D.get_closest_point_to_segment(at,center,pad)
		distance=minf(distance,nearest.distance_to(at)-ROAD_RADIUS)
	return distance

static func allows(site: Dictionary, at: Vector2, footprint: float, buffer := 132.0) -> bool:
	return clearance(site,at)>=footprint+buffer

# Same hub, roads and pads as clearance(). Boolean operations stay local to
# the hub to avoid losing precision on distant chunks. Clip handoff holes last.
static func outline(site: Dictionary, margin: float, exclusions: Array[Vector2], handoff: float) -> PackedVector2Array:
	var origin: Vector2 = site.position
	var contour := BOUNDARY.circle(Vector2.ZERO, float(site.get("hub_radius", HUB_RADIUS)) + margin)
	for pad: Vector2 in site.get("placements", []):
		var end := pad - origin
		var side := end.normalized().orthogonal() * (ROAD_RADIUS + margin)
		if not end.is_zero_approx():
			contour = Geometry2D.merge_polygons(contour, PackedVector2Array([-side, end-side, end+side, side]))[0]
		contour = Geometry2D.merge_polygons(contour, BOUNDARY.circle(end, float(site.get("pad_radius", PAD_RADIUS)) + margin))[0]
	var bounds: Rect2 = site.bounds
	bounds.position -= origin
	var paths := Geometry2D.intersect_polygons(contour, BOUNDARY.box(bounds))
	for at in exclusions:
		var hole := BOUNDARY.circle(at-origin, handoff)
		var clipped: Array[PackedVector2Array] = []
		for path in paths:
			clipped.append_array(Geometry2D.clip_polygons(path, hole))
		paths = clipped
	var lines := BOUNDARY.segments(paths)
	for i in lines.size():
		lines[i] += origin
	return lines
