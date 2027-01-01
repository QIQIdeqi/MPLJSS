extends RefCounted
## Physical drop motion only. Field owns collection, ledger and chunk storage.
const ATTRACT_RADIUS := 104.0
const RELEASE_RADIUS := 155.0
const CLAIM_RADIUS := 11.0
const MIN_SPEED := 245.0
const MAX_SPEED := 830.0
const ACCELERATION := 1550.0

static func storage_position(drop: Dictionary) -> Vector2:
	return drop.get("landing", drop.sprite.position)

static func launch(drop: Dictionary, origin: Vector2, landing: Vector2, delay: float, airtime: float, peak_height: float) -> void:
	drop.merge({"launch_at": origin, "landing": landing, "flight_clock": -maxf(0.0, delay),
		"airtime": maxf(0.05, airtime), "peak_height": maxf(0.0, peak_height), "height": 0.0})
	drop.sprite.position = origin
	drop.sprite.visible = delay <= 0.0

## Returns true while suspended; the frame that lands is not also a collection frame.
static func advance_flight(drop: Dictionary, delta: float) -> bool:
	if not drop.has("landing"):
		return false
	drop.flight_clock += delta
	if drop.flight_clock < 0.0:
		return true
	var sprite: Sprite2D = drop.sprite
	sprite.show()
	var t := clampf(float(drop.flight_clock) / float(drop.airtime), 0.0, 1.0)
	var start: Vector2 = drop.launch_at
	var landing: Vector2 = drop.landing
	sprite.position = start.lerp(landing, ease(t, 0.78))
	drop.height = float(drop.peak_height) * 4.0 * t * (1.0 - t)
	if t >= 1.0:
		for key in ["launch_at", "landing", "flight_clock", "airtime", "peak_height"]:
			drop.erase(key)
		drop.height = 0.0
	return true

static func advance_magnet(drop: Dictionary, player_at: Vector2, delta: float, clear_path: Callable, extra_reach := 0.0) -> bool:
	var sprite: Sprite2D = drop.sprite
	var current: Vector2 = sprite.position
	var distance := current.distance_squared_to(player_at)
	var speed := float(drop.get("magnet_speed", 0.0))
	var radius := (RELEASE_RADIUS if speed > 0.0 else ATTRACT_RADIUS) + extra_reach
	if distance > radius * radius or not clear_path.call(current, player_at):
		if speed > 0.0:
			# Presence also marks moving pickups for the HD off-range fast path.
			drop.erase("magnet_speed")
			drop.height = 0.0
		return false
	if distance <= CLAIM_RADIUS * CLAIM_RADIUS:
		return true
	speed = minf(MAX_SPEED, maxf(speed, MIN_SPEED) + ACCELERATION * delta)
	drop.magnet_speed = speed
	sprite.position = current.move_toward(player_at, speed * delta)
	# Small vertical lift makes the pickup read as pulling into the body, not sliding underfoot.
	drop.height = lerpf(float(drop.get("height", 0.0)), 19.0, minf(1.0, delta * 10.0))
	return sprite.position.distance_squared_to(player_at) <= CLAIM_RADIUS * CLAIM_RADIUS
