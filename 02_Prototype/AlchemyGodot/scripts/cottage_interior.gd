extends RefCounted

const DURATION := 0.25
const DOOR := Vector2(341, 252)
const DOORSTEP := DOOR + Vector2.DOWN * 66.0
const DOOR_LEFT := 310.0
const DOOR_RIGHT := 375.0
const DOOR_HYSTERESIS := 8.0
const EXIT_Y := DOOR.y + DOOR_HYSTERESIS
const FOOTPRINT_LEFT := 231.5
const FOOTPRINT_RIGHT := 436.0
const OUTER_LANDING_Y := 268.0
const EXIT_BEACON := Vector2(341, 244)
const WORKBENCH := Vector2(262, 166)
# The book stays on the desk. The visitor stands south of the cabinet.
const WORKBENCH_APPROACH := WORKBENCH + Vector2.DOWN * 31.0
const CAMERA_CENTER := Vector2(330, 195)
const CAPTAIN := Vector2(392, 170)
const INTERACTION_RADIUS := 56.0

var interior_t := 0.0
var active_building_id: StringName = &""
var locked_night_amount := 0.0
var _phase := 0.0
var _inside := false
var _previous_feet := Vector2.INF
var _crossed_outward := false

func at_door(feet: Vector2) -> bool:
	return feet.x >= DOOR_LEFT and feet.x <= DOOR_RIGHT

func in_footprint(feet: Vector2) -> bool:
	# The north edge follows the surveyed cutaway wall. Only the doorway has an outer landing.
	if feet.x < FOOTPRINT_LEFT or feet.x > FOOTPRINT_RIGHT:
		return false
	var north := lerpf(129.0, 153.0, inverse_lerp(FOOTPRINT_LEFT, FOOTPRINT_RIGHT, feet.x))
	return feet.y >= north and feet.y <= (OUTER_LANDING_Y if at_door(feet) else EXIT_Y)

func update(feet: Vector2, delta: float, night: float, dialogue_open: bool) -> void:
	if dialogue_open:
		return
	var within := in_footprint(feet)
	if _inside:
		if feet.y <= DOOR.y:
			_crossed_outward = false
		elif _previous_feet.y <= DOOR.y:
			var fraction := inverse_lerp(_previous_feet.y, feet.y, DOOR.y)
			_crossed_outward = at_door(_previous_feet.lerp(feet, fraction))
		if not within or (_crossed_outward and feet.y > EXIT_Y):
			_inside = false
			_crossed_outward = false
	elif within and at_door(feet) and feet.y < DOOR.y - DOOR_HYSTERESIS:
		_inside = true
		if active_building_id.is_empty():
			active_building_id = &"Cottage"
			locked_night_amount = night
	_previous_feet = feet
	# Keep the linear phase so reversing preserves the exact eased value.
	_phase = move_toward(_phase, 1.0 if _inside else 0.0, delta / DURATION)
	if is_equal_approx(_phase, 1.0):
		_phase = 1.0
	elif is_zero_approx(_phase):
		_phase = 0.0
	interior_t = smoothstep(0.0, 1.0, _phase)
	if not _inside and _phase == 0.0:
		active_building_id = &""

func transitioning() -> bool:
	return not active_building_id.is_empty() and (not _inside or interior_t < 1.0)

func mask_alpha() -> float:
	return lerpf(0.50, 0.68, locked_night_amount) * interior_t
