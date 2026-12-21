extends "res://scripts/field_enemy.gd"
## Use the normal enemy body for targeting, collision, stagger and status effects.
## The landlord advances the summons on the room clock, never the surface director.

const LOOK := preload("res://scripts/manor/manor_art.gd")
var role := ""
var cooldown := 0.0
var haste := 0.0
var rally_in := 0.0
var cast: Dictionary = {}
var left := true
var stride := 0.0
var recall_alpha := 1.0

func plant(job: String, at: Vector2, bounds: Rect2, player_position: Vector2) -> void:
	role = job
	left = at.x >= player_position.x
	position = at
	setup(Kind.SKELETON, bounds, null)
	cooldown = float({"hoe": 1.85, "glean": 2.9, "whip": 0.52}[role])

func is_ranged() -> bool:
	return role == "glean"

func update_art() -> void:
	if dying:
		return
	if cast.is_empty():
		LOOK.pose(art, role, 0.0, left)
	else:
		LOOK.pose(art, cast.action, float(cast.time) + float(cast.warning), cast.left)
	art.modulate = HIT_FLASH_TINT if hurt_left > 0 else Color.WHITE
	art.modulate.a = recall_alpha
	art.material.set_shader_parameter("flash", 1.0 if hurt_left > 0 else 0.0)

func show_hurt() -> void:
	if not dying:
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
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	var size := art.scale
	death_tween = create_tween()
	death_tween.tween_method(func(p: float) -> void:
		art.material.set_shader_parameter("flash", 1.0 - smoothstep(0.0, 0.26, p))
		art.modulate = Color(1, 1, 1, recall_alpha * (1.0 - p))
		art.scale = size * (1.0 - p * 0.3)
	, 0.0, 1.0, 0.4)
	return death_tween

func _draw() -> void:
	# This room draws all attacks using the same locked geometry as damage.
	pass
