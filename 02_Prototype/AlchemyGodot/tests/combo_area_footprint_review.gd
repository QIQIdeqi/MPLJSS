extends SceneTree

const FX := preload("res://scripts/combo_fx_composition.gd")
const FIELD_RULES := preload("res://scripts/skills/skill_independent_field.gd")
const COMBO_RULES := preload("res://scripts/skills/skill_combo_rules.gd")
const MOVEMENT := preload("res://scripts/skills/skill_independent_movement.gd")

var fx := FX.new()
var failures := 0

func _initialize() -> void:
	var at := Vector2(320, 280)
	var radius := MOVEMENT.POOL_RADIUS
	_show("combo_cleanser", {"phase": "pool", "target": at, "radius": radius, "duration": MOVEMENT.POOL_LIFE})
	_check(fx.shapes.is_empty() and fx.cards.size() >= 5, "Pool area should be painted with animated foam only")
	var reach := 0.0
	for patch: Dictionary in fx.cards:
		var outer: float = at.distance_to(patch.at) + (patch.size as Vector2).length() * 0.5
		_check(outer <= radius + 0.01, "Foam corners must stay inside the active area")
		reach = maxf(reach, outer)
	_check(reach >= radius * 0.95, "Foam must extend across the active area")
	_show("combo_cleanser", {"event": "combo_end"})
	_check(fx.shapes.is_empty(), "Ending the pool must remove its range")

	var cut := PackedVector2Array([at, at + Vector2(24, -4), at + Vector2(36, 12), at + Vector2(6, 10)])
	_show("combo_cleanser", {"phase": "channel", "patches": [cut], "points": PackedVector2Array([at])})
	_check(fx.shapes.any(func(shape: Dictionary) -> bool: return shape.points == cut),
		"The safe cut must reuse the collision polygon")
	fx.clear_effects()
	var rules := FIELD_RULES.new()
	rules.setup(COMBO_RULES.new())
	var outline := rules._counter_outline(at, {"clip_segment": _clip_wall.bind(at.x + 22.0)})
	var stomp_radius := FIELD_RULES.COUNTER_RADIUS
	for event in ["combo_update", "combo_launch"]:
		_show("combo_opening_counter", {"event": event, "phase": "warn", "target": at,
			"outline": outline, "radius": stomp_radius})
		fx.advance(0.14)
		_check(_furthest(at) > stomp_radius * 0.65 and not fx.shapes.is_empty(),
			"Stomp preview and landing must follow the same wall-clipped area")
		for shape in fx.shapes:
			if shape.has("points"):
				for p: Vector2 in shape.points:
					_check(p.x <= at.x + 25.5, "Blocked ground must remain outside the stomp footprint")
		fx.clear_effects()
	_show("combo_furnace", {"phase": "charge", "target": at, "radius": FIELD_RULES.FURNACE_RADIUS})
	_check(_furthest(at) >= FIELD_RULES.FURNACE_RADIUS * 0.9, "Charge edge must match the exit trigger")
	fx.clear_effects()
	_show("combo_furnace", {"phase": "wave", "target": at, "arcs": [], "radius": FIELD_RULES.FURNACE_RANGE})
	_check(fx.shapes.is_empty(), "A fully blocked fire front must not create a synthetic sector")
	_show("combo_furnace", {"phase": "wave", "target": at, "radius": 100.0, "prior_radius": 91.0,
		"arcs": [PackedVector2Array([at + Vector2.from_angle(-0.1) * 100.0, at + Vector2.RIGHT * 100.0])]})
	for shape in fx.shapes:
		for point: Vector2 in shape.points:
			_check(at.distance_to(point) >= 90.99 and at.distance_to(point) <= 100.01,
				"Fire front must stay in the swept slice")
	print("COMBO_AREA_FOOTPRINT_REVIEW failures=%d" % failures)
	quit(1 if failures else 0)

func _clip_wall(from: Vector2, to: Vector2, limit: float) -> Vector2:
	if to.x <= limit:
		return to
	return from.lerp(to, (limit - from.x) / (to.x - from.x))

func _show(skill: String, info: Dictionary) -> void:
	info.skill_id = skill
	if not info.has("event"):
		info.event = "combo_update"
	fx.show_effect(info)
	fx.advance(0.0)

func _furthest(at: Vector2) -> float:
	var result := 0.0
	for shape: Dictionary in fx.shapes:
		for point: Vector2 in shape.points:
			result = maxf(result, at.distance_to(point))
	return result
func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
