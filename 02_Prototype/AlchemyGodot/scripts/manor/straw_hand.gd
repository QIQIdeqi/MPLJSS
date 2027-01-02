extends "res://scripts/field_enemy.gd"
## Use the normal enemy body for targeting, collision, stagger and status effects.
## The landlord advances the summons on the room clock, never the surface director.

const LOOK := preload("res://scripts/manor/manor_art.gd")
var role := ""
var manor_slot := -1
var cooldown := 0.0
const HASTE_SECONDS := 4.0
var haste := 0.0
var rally_in := 0.0
var cast: Dictionary = {}
var left := true
var stride := 0.0
var walking := false
var recall_alpha := 1.0

func prime(lord: Sprite2D, bounds: Rect2, slot: int) -> void:
	manor_slot = slot
	prepare_parts()
	travel_bounds = bounds.grow(-14.0)
	LOOK.share_sheets(lord, art)
	park(0.0)

func return_to_manor() -> void:
	if is_instance_valid(death_tween) and death_tween.is_valid():
		death_tween.kill()
	cast = {}
	park(0.0)

func plant(job: String, at: Vector2, bounds: Rect2, player_position: Vector2) -> void:
	if not parked:
		return_to_manor()
	reset_for_spawn()
	cast = {}
	attack_token += 1
	haste = 0.0
	rally_in = 0.0
	stride = 0.0
	walking = false
	recall_alpha = 1.0
	role = job
	left = at.x >= player_position.x
	position = at
	setup(Kind.SKELETON, bounds, null)
	reset_physics_interpolation()

func is_ranged() -> bool:
	return role == "glean"

func crowd_radius() -> float:
	return 21.5

func crowd_mobility() -> float:
	return 1.0 if cast.is_empty() and recall_alpha >= 1.0 else 0.0

func update_art() -> void:
	if dying:
		return
	if not cast.is_empty():
		LOOK.pose(art, cast.action, float(cast.time) + float(cast.warning), cast.left)
	elif walking:
		LOOK.hand_walk(art,role,stride,left)
	else:
		LOOK.pose(art, role, 0.0, left)
	art.position = CONTACT.recoil(_impulse, (HIT_FLASH_SECONDS - hurt_left) * 1.5)
	var flash := hurt_left > 0.0
	var tint := HIT_FLASH_TINT if flash else Color.WHITE
	tint.a = recall_alpha
	if art.modulate != tint:
		art.modulate = tint
	if _last_flash != flash:
		_last_flash = flash
		art.material.set_shader_parameter("flash", 1.0 if flash else 0.0)

func show_hurt(impulse := Vector2.ZERO) -> void:
	if not dying:
		_impulse = impulse
		hurt_left = HIT_FLASH_SECONDS
		update_art()

func interrupt_windup(token: int, recovery: float) -> void:
	if cast.is_empty() or token != attack_token or cast.time >= 0:
		return
	cast.cancelled = true
	cast = {}
	state = State.CHASE
	cooldown = maxf(cooldown, recovery)
	update_art()

func play_death() -> Tween:
	if dying:
		return death_tween
	dying = true
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	var start := art.position
	var size := art.scale
	death_tween = create_tween()
	death_tween.tween_method(func(p: float) -> void:
		art.material.set_shader_parameter("flash", 1.0 - smoothstep(0.0, 0.26, p))
		art.modulate = Color(1, 1, 1, recall_alpha * (1.0 - p))
		art.position = start * (1.0 - smoothstep(0.0, 0.35, p))
		art.scale = size * (1.0 - p * 0.3)
	, 0.0, 1.0, 0.4)
	return death_tween

func _draw() -> void:
	# This room draws all attacks using the same locked geometry as damage.
	pass
