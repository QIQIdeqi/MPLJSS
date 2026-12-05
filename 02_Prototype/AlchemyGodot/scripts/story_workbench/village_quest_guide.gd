extends RefCounted
## Transient direction cue for a village task. This has no scene/UI or save
## side effects: the host decides current interaction eligibility, world-space
## door anchors and safe same-area waypoints, and projects the result to screen.

const DURATION := 5.0
const FADE_SECONDS := 0.4
const MIN_DISTANCE_SQUARED := 1.0

var _task_id := ""
var _identity: Array[String] = []
var _settled_area := ""
var _used_areas: Dictionary = {}
var _remaining := 0.0


func reset() -> void:
	_task_id = ""
	_identity.clear()
	_settled_area = ""
	_used_areas.clear()
	_remaining = 0.0


## No path search needed after this exact cue has expired or been handed off.
## A different step or newly reached area can still request its first route.
func needs_path(task_id: String, avg_step_id: String, target_id: String, hero_area: String) -> bool:
	if task_id.is_empty() or target_id.is_empty() or not _is_area(hero_area):
		return false
	var identity: Array[String] = [task_id, avg_step_id, target_id]
	return identity != _identity or not _used_areas.has(hero_area) or (
		hero_area == _settled_area and _remaining > 0.0)


## Input keys: task_id, avg_step_id (optional), target_id; hero_area and
## target_area ("exterior"/"interior"); hero_position, target_position;
## entry_anchor (exterior approach), exit_anchor (interior approach);
## waypoint (optional safe same-area next hop); suppressed, in_range (actual
## target interaction, not proximity to a door or a different target).
##
## Visibility counts toward the five-second window. A modal, room transition
## or temporarily unknown geometry neither consumes a new cue nor its timer.
func update(delta: float, frame: Dictionary) -> Dictionary:
	var task_id := str(frame.get("task_id", ""))
	if task_id.is_empty():
		reset()
		return _result()
	if task_id != _task_id:
		reset()
		_task_id = task_id
	var target_id := str(frame.get("target_id", ""))
	if target_id.is_empty():
		return _result()
	var identity: Array[String] = [task_id, str(frame.get("avg_step_id", "")), target_id]
	if identity != _identity:
		_identity = identity
		_settled_area = ""
		_used_areas.clear()
		_remaining = 0.0

	var hero_area := str(frame.get("hero_area", ""))
	var target_area := str(frame.get("target_area", ""))
	if bool(frame.get("suppressed", false)) or not _is_area(hero_area) or not _is_area(target_area):
		return _result()
	if hero_area != _settled_area:
		_settled_area = hero_area
		_remaining = 0.0
	if hero_area == target_area and bool(frame.get("in_range", false)):
		# There is no need to remind the player again after they already found
		# this interaction. If they actually change room, the unused route
		# segment can still get one cue.
		_used_areas[hero_area] = true
		_remaining = 0.0
		return _result()

	var from := _point(frame.get("hero_position"))
	var to := _destination(frame, hero_area, target_area)
	if not from.is_finite() or not to.is_finite():
		return _result()
	var offset := to - from
	if offset.length_squared() <= MIN_DISTANCE_SQUARED:
		return _result()

	if not _used_areas.has(hero_area):
		_used_areas[hero_area] = true
		_remaining = DURATION
	else:
		_remaining = maxf(0.0, _remaining - maxf(0.0, delta)) if is_finite(delta) else _remaining
	if _remaining <= 0.0:
		return _result()
	return _result(to, offset.normalized())


func _destination(frame: Dictionary, hero_area: String, target_area: String) -> Vector2:
	if hero_area != target_area:
		# Never substitute the NPC's position for an unknown door anchor.
		return _point(frame.get("entry_anchor" if hero_area == "exterior" else "exit_anchor"))
	var waypoint := _point(frame.get("waypoint"))
	return waypoint if waypoint.is_finite() else _point(frame.get("target_position"))


func _is_area(area: String) -> bool:
	return area == "exterior" or area == "interior"


func _point(value: Variant) -> Vector2:
	return value if value is Vector2 and value.is_finite() else Vector2.INF


func _result(point := Vector2.INF, direction := Vector2.ZERO) -> Dictionary:
	var visible := point.is_finite() and _remaining > 0.0
	return {
		"visible": visible,
		"alpha": clampf(_remaining / FADE_SECONDS, 0.0, 1.0) if visible else 0.0,
		"direction": direction if visible else Vector2.ZERO,
		"point": point if visible else Vector2.INF,
		"remaining": _remaining,
	}
