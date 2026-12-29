extends RefCounted

const SKILLS := preload("res://data/skills/skill_data.gd")

var _manager: WeakRef


func setup(manager) -> void:
	_manager = weakref(manager)


func rune(id: StringName, modifier: StringName) -> bool:
	var manager: Variant = _manager.get_ref()
	return manager != null and manager.has_rune(modifier) and preload("res://data/alchemy_abilities/alchemy_ability_data.gd").supports(modifier, id)


func clip(context: Dictionary, from: Vector2, target: Vector2) -> Vector2:
	var segment_clip: Callable = context.get("clip_segment", Callable())
	if segment_clip.is_valid():
		return segment_clip.call(from, target)
	var bounds: Rect2 = context.get("bounds", Rect2())
	if not bounds.has_area() or bounds.has_point(target):
		return target
	var motion := target - from
	var clipped_fraction := 1.0
	for axis in [0, 1]:
		if not is_zero_approx(motion[axis]):
			var edge: float = bounds.end[axis] if motion[axis] > 0.0 else bounds.position[axis]
			clipped_fraction = minf(clipped_fraction, (edge - from[axis]) / motion[axis])
	return from.lerp(target, clampf(clipped_fraction, 0.0, 1.0))


func clear_path(context: Dictionary, from: Vector2, target: Vector2) -> bool:
	return clip(context, from, target).distance_squared_to(target) < 0.04
