extends RefCounted
## Resolve the local navigation destination. The presenter must evaluate the
## latest camera projection every frame; approaching never consumes a cue.
const MIN_DISTANCE_SQUARED := 1.0

static func hides_projected_target(viewport: Rect2, target: Vector2, in_front := true) -> bool:
	if not in_front or not target.is_finite() or not viewport.has_area():
		return false
	var central_half := Rect2(viewport.position + viewport.size * 0.25, viewport.size * 0.5)
	return central_half.has_point(target)

func update(_delta: float, frame: Dictionary) -> Dictionary:
	var hero_area := str(frame.get("hero_area", ""))
	var target_area := str(frame.get("target_area", ""))
	if bool(frame.get("suppressed", false)) or str(frame.get("task_id", "")).is_empty() \
		or str(frame.get("target_id", "")).is_empty() or not _is_area(hero_area) or not _is_area(target_area):
		return _result()
	var from := _point(frame.get("hero_position"))
	var to := _destination(frame, hero_area, target_area)
	if not from.is_finite() or not to.is_finite() or from.distance_squared_to(to) <= MIN_DISTANCE_SQUARED:
		return _result()
	return _result(to, from.direction_to(to))

func _destination(frame: Dictionary, hero_area: String, target_area: String) -> Vector2:
	if hero_area != target_area:
		return _point(frame.get("entry_anchor" if hero_area == "exterior" else "exit_anchor"))
	var waypoint := _point(frame.get("waypoint"))
	return waypoint if waypoint.is_finite() else _point(frame.get("target_position"))

func _is_area(area: String) -> bool:
	return area == "exterior" or area == "interior"

func _point(value: Variant) -> Vector2:
	return value if value is Vector2 and value.is_finite() else Vector2.INF

func _result(point := Vector2.INF, direction := Vector2.ZERO) -> Dictionary:
	var shown := point.is_finite()
	return {"visible": shown, "alpha": 1.0 if shown else 0.0, "direction": direction, "point": point}
