extends RefCounted
## Positive result is clearance from the reserved gameplay union, not from
## its enormous bounding box. Peripheral attractions can use remaining land.
static func clearance(site: Dictionary, at: Vector2) -> float:
	var center: Vector2 = site.position
	var distance := center.distance_to(at)-float(site.get("hub_radius",340.0))
	for pad: Vector2 in site.get("placements",[]):
		distance=minf(distance,pad.distance_to(at)-float(site.get("pad_radius",345.0)))
		var nearest := Geometry2D.get_closest_point_to_segment(at,center,pad)
		distance=minf(distance,nearest.distance_to(at)-138.0)
	return distance

static func allows(site: Dictionary, at: Vector2, footprint: float, buffer := 132.0) -> bool:
	return clearance(site,at)>=footprint+buffer
