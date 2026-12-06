extends RefCounted
## Wheel selects a bounded dolly/pitch pose. FOV belongs to the base rig,
## so camera, scenery, depth of field, aim and world-space UI agree.

const STEP := 0.20
const RESPONSE := 14.0
const NEAR_DISTANCE := 0.70
const FAR_DISTANCE := 1.21
const LOWER_PITCH := deg_to_rad(10.0)
const HIGHER_PITCH := deg_to_rad(9.0)
const MIN_PITCH := deg_to_rad(12.0)
const MAX_PITCH := deg_to_rad(74.0)

var target := 0.0 # Positive is closer.
var amount := 0.0
var wheel_enabled := false


func advance(delta: float, allow_input: bool) -> void:
	wheel_enabled = allow_input
	if delta <= 0.0:
		return
	amount = lerpf(amount, target, 1.0 - exp(-RESPONSE * delta))
	if absf(target - amount) < 0.001:
		amount = target


func wheel(event: InputEvent) -> bool:
	if not wheel_enabled or not event is InputEventMouseButton or not event.pressed:
		return false
	if event.button_index != MOUSE_BUTTON_WHEEL_UP and event.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return false
	var factor := clampf(event.factor if event.factor > 0.0 else 1.0, 0.05, 3.0)
	var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
	target = clampf(target + STEP * direction * factor, -1.0, 1.0)
	return true


func pose(offset: Vector3, strength := 1.0) -> Vector3:
	var dial := amount * clampf(strength, 0.0, 1.0)
	var flat := Vector2(offset.x, offset.z)
	if is_zero_approx(dial) or flat.length_squared() < 0.000001:
		return offset
	var pitch := atan2(offset.y, flat.length())
	var distance := offset.length()
	if dial > 0.0:
		distance *= lerpf(1.0, NEAR_DISTANCE, dial)
		pitch -= LOWER_PITCH * dial
	else:
		distance *= lerpf(1.0, FAR_DISTANCE, -dial)
		pitch -= HIGHER_PITCH * dial
	pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)
	var horizontal := flat.normalized() * cos(pitch) * distance
	return Vector3(horizontal.x, sin(pitch) * distance, horizontal.y)
