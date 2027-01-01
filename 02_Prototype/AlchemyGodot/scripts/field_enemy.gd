extends CharacterBody2D

const REDRAW := preload("res://scripts/run/combat_redraw.gd")
const HAZARD_INK := preload("res://scripts/fx/hazard_ground_ink.gd")
const FAUNA := preload("res://scripts/field_fauna_art.gd")
const Species := FAUNA.Species

enum Kind { SKELETON, BAT, SPIDER, WOLF, SLIME, MUSHROOM, WATER_SPIRIT }
enum State { CHASE, WINDUP, STRIKE, RECOVER }

const SPEEDS := [88.0, 107.0, 75.0, 119.0, 71.0, 63.0, 71.0]
# Keep the seven spawn row IDs for budgets, terrain, drops and save compatibility.
const RANGES := [48.0, 70.0, 228.0, 70.0, 20.0, 186.0, 245.0]
const WINDUPS := [0.46, 0.49, 0.53, 0.48, 0.0, 0.68, 0.57]
const RECOVERY := [0.72, 0.80, 1.15, 0.91, 0.83, 2.10, 1.42]
# First active frame, zero based. The rest of each sheet plays out in recovery.
const IMPACT := {&"slash":8, &"throw":9, &"lash":8, &"gore":6, &"charge":6}
const SWING_RADIUS := 54.0
const SWING_HALF_ANGLE := 0.92
const LASH_REACH := 74.0
const LASH_HALF_WIDTH := 12.0
const GORE_REACH := 42.0
const CHARGE_SECONDS := 12.0 / FAUNA.FPS
const CHARGE_SPEED := 240.0
const DASH_CONTACT_RADIUS := 24.0
const PROJECTILE_CONTACT_RADIUS := 15.0
const SPIDER_SHOT_SPEED := 280.0
const WATER_SHOT_SPEED := 330.0
const SPIDER_SHOT_SECONDS := 1.15
const WATER_SHOT_SECONDS := 1.0
const SPORE_RADIUS := 47.0
const DAMAGE := 9.0
const ROAMING_ELITE_HP_SCALE := 2.55
const FOOT_RADIUS := 9.0
const CONTACT := preload("res://scripts/run/combat_contact_feedback.gd")
const HURT_SECONDS := 0.32
const HIT_FLASH_SECONDS := 0.1
const HIT_FLASH_TINT := Color(2.0, 0.18, 0.16, 1.0)
const HIT_FLASH_SHADER := preload("res://shaders/monster_hit_flash_2d.gdshader")
const DEATH_SECONDS := [0.65, 0.72, 0.47, 0.68, 0.57, 0.62, 0.77]

# Flash has exactly two states. Keep these materials immutable across all
# bodies; recoil, opacity and the animation frame still belong to each sprite.
static var _normal_material := _make_material(0.0)
static var _hit_material := _make_material(1.0)

var kind: Kind
var species: int
var attack_action := &"idle"
var _contact_cooldown := 0.0
var _face_right := false
var _release_offset := Vector2.ZERO
var state := State.CHASE
var remaining := 0.0
var aim := Vector2.DOWN
var _preview_pace := 1.0
var _warning_motion_limiter: Callable
var _warning_dash_token := -1
var _warning_dash_at := Vector2.INF
var _warning_dash_speed := -1.0
var _warning_dash_path: PackedVector2Array
var _warning_sector_token := -1
var _warning_sector_at := Vector2.INF
var _warning_sector_aim := Vector2.ZERO
var _warning_sector: PackedVector2Array
var warning_shot_bounds := Rect2()
var locked_target := Vector2.ZERO
var travel_bounds: Rect2
var facing := 0
var motion_time := 0.0
var tagged := false
var art: Sprite2D
var movement_atlas: Texture2D
var hurt_left := 0.0
var _impulse := Vector2.ZERO
var dying := false
var death_tween: Tween
var damage_multiplier := 1.0
var sweep_attack_scale := 1.0
var speed_multiplier := 1.0
var pursuing := false
var wave_pace := 1.0
var spawn_reveal_alpha := 1.0
var _feet_shape: CircleShape2D
var _footprint_scale := 1.0
var _event_attack_factor := 1.0
var parked := false
var available_at := 0.0
var life_id := 0
# These bindings belong to one life. They never enter the serialized enemy data.
var contact_receiver: Callable
var stone_receiver: Callable
var terrain_limiter: Callable
var surface_check: Callable
var attack_budget: Callable
var _last_flash := false
var _last_pose := -1
var _last_action := &""
var _last_species := -1
var _last_sheet: Texture2D
var _sight_ray := PhysicsRayQueryParameters2D.new()

func chase_speed(distance: float) -> float:
	if pursuing:
		# With a 200 px/s hero, running away holds the group at arm's length.
		return lerpf(155.0, 270.0, smoothstep(108.0, 310.0, distance))
	return SPEEDS[kind] * speed_multiplier

func configure_difficulty(damage: float, speed: float) -> void:
	damage_multiplier = clampf(damage, 0.1, 1.8)
	speed_multiplier = clampf(speed, 0.5, 1.2)

func set_farm_elite() -> void:
	if species == Species.CALF:
		return
	species = Species.CALF
	movement_atlas = FAUNA.move_texture(species)
	attack_action = &"idle"
	state = State.CHASE
	remaining = 0.0
	update_art()
	queue_redraw()

func configure_event_elite(footprint_scale: float, attack_factor: float) -> void:
	_footprint_scale = footprint_scale
	_event_attack_factor = attack_factor
	_feet_shape.radius = footprint_radius()
	set_farm_elite()
	update_art()
	queue_redraw()

func footprint_radius() -> float:
	return FOOT_RADIUS * _footprint_scale

# Body-to-body contact is wider than the feet used for terrain and attacks.
func crowd_radius() -> float:
	match species:
		Species.RADISH: return 14.0
		Species.BIRD: return 15.0
		Species.CALF: return 27.0
		_: return 16.0

func crowd_mobility() -> float:
	if committing_attack():
		return 0.0
	return 0.35 if species == Species.CALF else 1.0

func attack_damage_multiplier() -> float:
	return damage_multiplier * _event_attack_factor * sweep_attack_scale

func is_ranged() -> bool:
	return species == Species.BIRD

func _reach_bonus() -> float:
	return footprint_radius() - FOOT_RADIUS

func attack_half_width() -> float:
	return DASH_CONTACT_RADIUS + _reach_bonus() if attack_action == &"charge" else LASH_HALF_WIDTH

func attack_reach() -> float:
	match attack_action:
		&"charge": return CHARGE_SPEED * CHARGE_SECONDS * _preview_pace
		&"gore": return GORE_REACH + _reach_bonus()
		&"lash": return LASH_REACH
		&"throw":
			return WATER_SHOT_SPEED * WATER_SHOT_SECONDS if kind == Kind.WATER_SPIRIT else SPIDER_SHOT_SPEED * SPIDER_SHOT_SECONDS
	return SWING_RADIUS + _reach_bonus()

func _attack_for(distance: float) -> StringName:
	match species:
		Species.CALF:
			if distance <= GORE_REACH + _reach_bonus():
				return &"gore"
			if distance <= CHARGE_SPEED * CHARGE_SECONDS * _preview_pace:
				return &"charge"
		Species.MANTIS: return &"slash"
		Species.STOAT: return &"lash"
		Species.BIRD: return &"throw"
	return &"idle"

func windup_length() -> float:
	var duration: float = WINDUPS[kind]
	if species == Species.CALF:
		duration = 0.54 if attack_action == &"charge" else 0.46
	return maxf(0.01, duration) * (1.55 if _event_attack_factor > 1.0 else 1.0)

func _strike_length() -> float:
	return CHARGE_SECONDS if attack_action == &"charge" else 3.0 / FAUNA.FPS

func _recovery_length() -> float:
	var duration: float = 0.92 if species == Species.CALF else RECOVERY[kind]
	return duration * (1.35 if _event_attack_factor > 1.0 else 1.0)

func setup(enemy_kind: int, bounds: Rect2, atlas: Texture2D) -> void:
	prepare_parts()
	life_id += 1
	travel_bounds = bounds.grow(-14.0)
	kind = enemy_kind as Kind
	species = FAUNA.species_for(kind)
	movement_atlas = FAUNA.move_texture(species)
	# Keep custom 4×4 walk sheets from the level editor. Older built-in
	# sheets may still be passed by saved or externally authored encounters.
	if atlas and atlas.resource_path.begins_with("res://") and not atlas.resource_path.begins_with("res://art/enemies/") \
			and not atlas.resource_path.begins_with("res://art/field_fauna/") and not atlas.resource_path.contains("/mobs/"):
		movement_atlas = atlas
	collision_layer = 4
	collision_mask = 1
	if _feet_shape.radius != footprint_radius():
		_feet_shape.radius = footprint_radius()
	_last_pose = -1
	update_art()

static func _make_material(flash: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = HIT_FLASH_SHADER
	material.set_shader_parameter("flash", flash)
	return material

func prepare_parts() -> void:
	if art:
		return
	_sight_ray.collision_mask = 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	# The feet never move relative to the body. Register the same per-enemy
	# circle directly, without entering a second physics node for every spawn.
	_feet_shape = CircleShape2D.new()
	_feet_shape.radius = footprint_radius()
	shape_owner_add_shape(create_shape_owner(self), _feet_shape)
	art = Sprite2D.new()
	art.material = _normal_material
	art.name = "Art"
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(art)

func park(until: float) -> void:
	parked = true
	contact_receiver = Callable()
	stone_receiver = Callable()
	terrain_limiter = Callable()
	surface_check = Callable()
	attack_budget = Callable()
	available_at = until
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	process_mode = Node.PROCESS_MODE_DISABLED
	hide()
	death_tween = null
	_warning_motion_limiter = Callable()
	if has_meta(&"ice_seal_fx"):
		remove_meta(&"ice_seal_fx")
	if get_child_count() > 1:
		for child in get_children():
			if child != art and not child is CollisionShape2D:
				child.queue_free()

func reset_for_spawn() -> void:
	parked = false
	dying = false
	state = State.CHASE
	remaining = 0.0
	attack_action = &"idle"
	_contact_cooldown = 0.0
	_face_right = false
	_release_offset = Vector2.ZERO
	aim = Vector2.DOWN
	_preview_pace = 1.0
	_warning_dash_token = -1
	_warning_sector_token = -1
	warning_shot_bounds = Rect2()
	locked_target = Vector2.ZERO
	facing = 0
	motion_time = 0.0
	tagged = false
	hurt_left = 0.0
	_impulse = Vector2.ZERO
	damage_multiplier = 1.0
	sweep_attack_scale = 1.0
	speed_multiplier = 1.0
	pursuing = false
	wave_pace = 1.0
	spawn_reveal_alpha = 1.0
	_footprint_scale = 1.0
	_event_attack_factor = 1.0
	transform = Transform2D.IDENTITY
	modulate = Color.WHITE
	art.transform = Transform2D.IDENTITY
	art.visible = true
	art.modulate = Color.WHITE
	_set_flash(false)
	process_mode = Node.PROCESS_MODE_INHERIT
	show()
	queue_redraw()

var attack_token := 0

func windup_snapshot() -> Dictionary:
	if dying or state != State.WINDUP or remaining <= 0.0:
		return {}
	return {"token": attack_token, "aim": aim, "remaining": remaining, "interruptible": true}

func interrupt_windup(token: int, recovery: float) -> void:
	if dying or state != State.WINDUP or token != attack_token:
		return
	state = State.RECOVER
	attack_action = &"idle"
	remaining = recovery
	velocity = Vector2.ZERO
	update_art()
	queue_redraw()

func committing_attack() -> bool:
	return not dying and state in [State.WINDUP, State.STRIKE]

func begin_windup(target: Vector2) -> void:
	var action := _attack_for(global_position.distance_to(target))
	if dying or action == &"idle":
		return
	attack_action = action
	if not global_position.is_equal_approx(target):
		aim = global_position.direction_to(target)
	face_direction(aim)
	locked_target = target
	_release_offset = Vector2.ZERO
	if action == &"throw":
		# Frame 9 holds the stone 57 source pixels to the side. Lock one ray
		# from there, except at point blank or where the wing overlaps a wall.
		var wing := Vector2(57.0 if _face_right else -57.0, 0.0) * FAUNA.STONE_SCALE
		var origin := global_position + wing
		if global_position.distance_to(target) > wing.length() + PROJECTILE_CONTACT_RADIUS and clear_path(origin):
			var ray := PhysicsRayQueryParameters2D.create(origin, target, 1)
			ray.hit_from_inside = true
			if get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
				_release_offset = wing
				aim = origin.direction_to(target)
	state = State.WINDUP
	attack_token += 1
	remaining = windup_length()
	velocity = Vector2.ZERO

func advance(delta: float, player_pos: Vector2, hurt: Callable, fire_stone: Callable, slow: float = 1.0,
		chase_goal := Vector2.INF, limit_motion: Callable = Callable(), reserve_attack: Callable = Callable(),
		ground_contact: Callable = Callable()) -> void:
	if dying or parked:
		return
	var was_attacking := state == State.WINDUP or state == State.STRIKE
	hurt_left = maxf(0.0, hurt_left - delta)
	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	_preview_pace = slow
	var offset := player_pos - global_position
	var distance := offset.length()
	var target_direction := offset.normalized() if distance > 0.1 else aim
	remaining -= delta
	match state:
		State.CHASE:
			var in_range: bool = distance <= RANGES[kind] if species != Species.CALF else _attack_for(distance) != &"idle"
			if in_range and (not ground_contact.is_valid() or ground_contact.call()) and clear_path(player_pos):
				velocity = Vector2.ZERO
				if species == Species.RADISH:
					# Body contact has a cooldown, but never roots the radish in an attack state.
					face_direction(target_direction)
					motion_time += delta * slow
					if _contact_cooldown <= 0.0 and (not reserve_attack.is_valid() or reserve_attack.call()):
						_contact_cooldown = RECOVERY[kind]
						hurt.call(DAMAGE * attack_damage_multiplier(), target_direction)
				elif not reserve_attack.is_valid() or reserve_attack.call():
					begin_windup(player_pos)
				else:
					face_direction(target_direction)
			else:
				var heading := target_direction if not chase_goal.is_finite() else global_position.direction_to(chase_goal)
				face_direction(heading)
				var pace := chase_speed(distance) * wave_pace
				velocity = heading * pace * slow
				if limit_motion.is_valid() and delta > 0.0:
					var step_end: Vector2 = limit_motion.call(global_position, global_position + velocity * delta)
					velocity = (step_end - global_position) / delta
				move_and_slide()
				motion_time += delta * slow * minf(1.6, pace / SPEEDS[kind])
		State.WINDUP:
			if remaining <= 0.0:
				state = State.STRIKE
				remaining = _strike_length()
				tagged = false
				var same_surface := not ground_contact.is_valid() or bool(ground_contact.call())
				match attack_action:
					&"slash", &"gore":
						if same_surface and distance <= attack_reach() and aim.dot(target_direction) >= cos(SWING_HALF_ANGLE) and clear_path(player_pos):
							hurt.call(DAMAGE * attack_damage_multiplier(), aim)
					&"lash":
						var along := offset.dot(aim)
						if same_surface and along >= 0.0 and along <= attack_reach() and absf(offset.cross(aim)) <= attack_half_width() and clear_path(player_pos):
							hurt.call(DAMAGE * attack_damage_multiplier(), aim)
					&"throw":
						_emit_stone(fire_stone)
		State.STRIKE:
			if attack_action == &"charge":
				var start := global_position
				var movement := aim * CHARGE_SPEED * slow * clampf(remaining + delta, 0.0, delta)
				if limit_motion.is_valid():
					var step_end: Vector2 = limit_motion.call(start, start + movement)
					movement = step_end - start
				var obstacle := move_and_collide(movement)
				global_position = global_position.clamp(travel_bounds.position, travel_bounds.end)
				if obstacle or global_position.is_equal_approx(start):
					remaining = 0.0
				if not tagged:
					var nearest := start if start.is_equal_approx(global_position) else Geometry2D.get_closest_point_to_segment(player_pos, start, global_position)
					if nearest.distance_to(player_pos) <= attack_half_width() and (not ground_contact.is_valid() or ground_contact.call()) and clear_path(player_pos):
						tagged = true
						hurt.call(DAMAGE * attack_damage_multiplier(), aim)
			if remaining <= 0.0:
				state = State.RECOVER
				remaining = _recovery_length()
				velocity = Vector2.ZERO
		State.RECOVER:
			if remaining <= 0.0:
				state = State.CHASE
				attack_action = &"idle"
	_warning_motion_limiter = limit_motion if state == State.WINDUP else Callable()
	update_art()
	if was_attacking or state == State.WINDUP:
		REDRAW.request(self)

func face_direction(direction: Vector2) -> void:
	facing = direction_row(direction)
	if absf(direction.x) > 0.01:
		_face_right = direction.x > 0.0

func _emit_stone(receiver: Callable) -> void:
	var origin := global_position + _release_offset
	if not receiver.is_valid() or not clear_path(origin):
		return
	if receiver.get_argument_count() >= 4:
		receiver.call(origin, aim, kind, attack_damage_multiplier())
	else:
		receiver.call(origin, aim, kind)

func clear_path(goal: Vector2) -> bool:
	if global_position.is_equal_approx(goal):
		return true
	_sight_ray.from = global_position
	_sight_ray.to = goal
	return get_world_2d().direct_space_state.intersect_ray(_sight_ray).is_empty()

static func direction_row(direction: Vector2) -> int:
	if absf(direction.x) > absf(direction.y):
		return 1 if direction.x > 0.0 else 3
	return 0 if direction.y >= 0.0 else 2

func show_spawn_reveal(value: float) -> void:
	spawn_reveal_alpha = clampf(value, 0.0, 1.0)
	art.modulate.a = spawn_reveal_alpha

func advance_spawn_hold(delta: float, alpha: float) -> void:
	hurt_left = maxf(0.0, hurt_left - delta)
	velocity = Vector2.ZERO
	spawn_reveal_alpha = alpha
	update_art()

func show_hurt(impulse := Vector2.ZERO) -> void:
	if not dying:
		_impulse = impulse
		hurt_left = HURT_SECONDS
		update_art()

func play_death() -> Tween:
	if dying:
		return death_tween
	var elapsed := HURT_SECONDS - hurt_left
	var flash_on_death := hurt_left > HURT_SECONDS - HIT_FLASH_SECONDS
	hurt_left = 0.0
	dying = true
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	queue_redraw()
	var death_alpha := spawn_reveal_alpha
	_show_pose(&"hurt", 0)
	art.modulate = HIT_FLASH_TINT if flash_on_death else Color.WHITE
	art.modulate.a = death_alpha
	_set_flash(flash_on_death)
	death_tween = create_tween()
	death_tween.tween_method(func(progress: float) -> void:
		art.position = CONTACT.recoil(_impulse, elapsed + progress * DEATH_SECONDS[kind])
		_show_pose(&"hurt", int(progress * FAUNA.frame_count(&"hurt")))
		var flashing: bool = flash_on_death and progress * DEATH_SECONDS[kind] < HIT_FLASH_SECONDS
		art.modulate = HIT_FLASH_TINT if flashing else Color.WHITE
		_set_flash(flashing)
		art.modulate.a = death_alpha * (1.0 - smoothstep(0.66, 1.0, progress))
	, 0.0, 1.0, DEATH_SECONDS[kind])
	return death_tween

func _show_pose(action: StringName, frame: int) -> void:
	var pose := frame * 8 + facing * 2 + int(_face_right)
	if _last_pose == pose and _last_action == action and _last_species == species and _last_sheet == movement_atlas:
		return
	_last_pose = pose
	_last_action = action
	_last_species = species
	_last_sheet = movement_atlas
	if action in [&"move", &"idle"] and movement_atlas != FAUNA.move_texture(species):
		art.frame = 0
		art.texture = movement_atlas
		art.hframes = 4
		art.vframes = 4
		art.flip_h = false
		art.offset = Vector2(0, -34)
		art.scale = Vector2.ONE * 0.86
		art.frame_coords = Vector2i([0, 1, 0, 2][frame % 4], facing)
		return
	FAUNA.apply(art, species, action, frame, _face_right)

func _attack_frame() -> int:
	var impact: int = IMPACT[attack_action]
	match state:
		State.WINDUP:
			return clampi(int(impact * (1.0 - remaining / windup_length())), 0, impact - 1)
		State.STRIKE:
			return impact + int((_strike_length() - remaining) * FAUNA.FPS)
		State.RECOVER:
			return impact + int((_strike_length() + _recovery_length() - remaining) * FAUNA.FPS)
	return -1

func _set_flash(flash: bool) -> void:
	if flash != _last_flash:
		art.material = _hit_material if flash else _normal_material
		_last_flash = flash

func update_art() -> void:
	if dying:
		return
	var recoil := CONTACT.recoil(_impulse, HURT_SECONDS - hurt_left)
	if art.position != recoil:
		art.position = recoil
	var flash := hurt_left > HURT_SECONDS - HIT_FLASH_SECONDS
	var tint := Color(1.19, 1.08, 0.89) if state == State.WINDUP else Color.WHITE
	if flash:
		tint = HIT_FLASH_TINT
	tint.a = spawn_reveal_alpha
	if art.modulate != tint:
		art.modulate = tint
	_set_flash(flash)
	# A hit still flashes during a committed attack. Never hide its release pose.
	var frame := _attack_frame() if attack_action != &"idle" else -1
	if frame >= 0 and frame < FAUNA.frame_count(attack_action) and (committing_attack() or hurt_left <= 0.0):
		_show_pose(attack_action, frame)
	elif hurt_left > 0.0:
		_show_pose(&"hurt", int((1.0 - hurt_left / HURT_SECONDS) * FAUNA.frame_count(&"hurt")))
	elif state == State.CHASE and (not velocity.is_zero_approx() or _contact_cooldown > 0.0):
		_show_pose(&"move", int(motion_time * FAUNA.FPS) % FAUNA.frame_count(&"move"))
	else:
		_show_pose(&"idle", 0)

func _line_warning_path() -> PackedVector2Array:
	var origin := global_position + _release_offset
	var goal := origin + aim * attack_reach()
	if is_ranged():
		var bounds := warning_shot_bounds if warning_shot_bounds.has_area() else travel_bounds
		goal = HAZARD_INK.ray_end(origin, aim * attack_reach(), bounds)
	var ray := PhysicsRayQueryParameters2D.create(origin, goal, 1)
	ray.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	return PackedVector2Array([to_local(origin), to_local(hit.get("position", goal))])

func _melee_warning_sector() -> PackedVector2Array:
	if _warning_sector_token == attack_token and _warning_sector_at == global_position and _warning_sector_aim == aim:
		return _warning_sector
	_warning_sector_token = attack_token
	_warning_sector_at = global_position
	_warning_sector_aim = aim
	_warning_sector = PackedVector2Array([Vector2.ZERO])
	var world := get_world_2d().direct_space_state
	var radius := attack_reach()
	for i in 19:
		var direction := aim.rotated(lerpf(-SWING_HALF_ANGLE,SWING_HALF_ANGLE,float(i)/18.0))
		var goal := global_position+direction*radius
		var cut := world.intersect_ray(PhysicsRayQueryParameters2D.create(global_position,goal,1))
		_warning_sector.append(to_local(cut.get("position",goal)))
	return _warning_sector

func _dash_warning_path() -> PackedVector2Array:
	var speed := CHARGE_SPEED * _preview_pace
	if _warning_dash_token == attack_token and _warning_dash_at == global_position and is_equal_approx(speed,_warning_dash_speed):
		return _warning_dash_path
	_warning_dash_token = attack_token
	_warning_dash_at = global_position
	_warning_dash_speed = speed
	var pos := global_position
	_warning_dash_path = PackedVector2Array([Vector2.ZERO])
	var previous_heading := Vector2.ZERO
	var remaining_path := CHARGE_SECONDS
	var tick := 1.0/float(Engine.physics_ticks_per_second)
	var simulated := global_transform
	while remaining_path > 0.0001 and speed > 0.001:
		var step := minf(tick,remaining_path)
		var target := pos+aim*speed*step
		if _warning_motion_limiter.is_valid():
			target = _warning_motion_limiter.call(pos,target)
		var hit := false
		if collision_mask and is_inside_tree():
			simulated.origin = pos
			var collision := KinematicCollision2D.new()
			hit = test_move(simulated,target-pos,collision)
			if hit:
				target = pos+collision.get_travel()
		target = target.clamp(travel_bounds.position,travel_bounds.end)
		var heading := pos.direction_to(target)
		if previous_heading != Vector2.ZERO and heading != Vector2.ZERO and previous_heading.dot(heading) < 0.998:
			_warning_dash_path.append(to_local(pos))
		if heading != Vector2.ZERO:
			previous_heading = heading
		if target.is_equal_approx(pos):
			break
		pos = target
		remaining_path -= step
		if hit:
			break
	_warning_dash_path.append(to_local(pos))
	return _warning_dash_path

func _lash_footprint() -> PackedVector2Array:
	var tip := _line_warning_path()[-1]
	if tip.is_zero_approx():
		return PackedVector2Array()
	var side := aim.orthogonal() * attack_half_width()
	return PackedVector2Array([side, tip + side, tip - side, -side])

func _draw() -> void:
	if dying or parked:
		return
	draw_set_transform(Vector2(0, 1), 0.0, Vector2(1.0, 0.39))
	var shadow_radius := (17.0 if species == Species.CALF else 12.0) * art.scale.x / FAUNA.BASE_SCALE
	draw_circle(Vector2.ZERO, shadow_radius, Color(0.09, 0.07, 0.06, 0.36))
	draw_set_transform(Vector2.ZERO)
	# Side-view sheets carry the swing. Keep its actual floor direction
	# legible until contact when the target moves above or below the actor.
	if state == State.STRIKE and absf(aim.y) > 0.30 and attack_action in [&"slash", &"gore", &"lash"]:
		var impact := _lash_footprint() if attack_action == &"lash" else _melee_warning_sector()
		if impact.size() >= 3:
			draw_colored_polygon(impact, Color(1.0, 0.66, 0.34, 0.26 * remaining / _strike_length()))
	if state != State.WINDUP:
		return
	var progress := 1.0 - remaining / windup_length()
	match attack_action:
		&"slash", &"gore":
			HAZARD_INK.footprint(self, _melee_warning_sector(), Color("#c9753c"), progress)
		&"charge":
			HAZARD_INK.swept(self, _dash_warning_path(), attack_half_width(), Color("#ffac56"), progress)
		&"lash":
			HAZARD_INK.footprint(self, _lash_footprint(), Color("#ed806e"), progress)
		&"throw":
			var path := _line_warning_path()
			HAZARD_INK.tracer(self, path[0], path[1], Color("#edbf81"), progress, PROJECTILE_CONTACT_RADIUS)
