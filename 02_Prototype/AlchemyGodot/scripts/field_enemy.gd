extends CharacterBody2D

const HAZARD_INK := preload("res://scripts/fx/hazard_ground_ink.gd")
const CHARACTER_ART := preload("res://scripts/hd2d/character_art.gd")

enum Kind { SKELETON, BAT, SPIDER, WOLF, SLIME, MUSHROOM, WATER_SPIRIT }
enum State { CHASE, WINDUP, STRIKE, RECOVER }

const SPEEDS := [88.0, 107.0, 75.0, 119.0, 71.0, 63.0, 71.0]
const RANGES := [48.0, 110.0, 228.0, 90.0, 62.0, 186.0, 245.0]
const WINDUPS := [0.46, 0.49, 0.53, 0.42, 0.36, 0.68, 0.57]
const STRIKES := [0.18, 0.30, 0.18, 0.25, 0.34, 0.24, 0.24]
const RECOVERY := [0.72, 0.80, 1.15, 0.91, 0.83, 2.10, 1.42]
const WALK := [0, 1, 0, 2]
const SWING_RADIUS := 54.0
const SWING_HALF_ANGLE := 0.92
const DASH_SPEEDS := [0.0, 420.0, 0.0, 350.0, 180.0, 0.0, 0.0]
const DASH_CONTACT_RADIUS := 24.0
const PROJECTILE_CONTACT_RADIUS := 15.0
const SPIDER_SHOT_SPEED := 280.0
const WATER_SHOT_SPEED := 330.0
const SPIDER_SHOT_SECONDS := 1.15
const WATER_SHOT_SECONDS := 1.0
const SPORE_RADIUS := 47.0
const SLIME_RADIUS := 28.0
const DAMAGE := 9.0
const ART_SCALE := 0.86
const FOOT_RADIUS := 9.0
const HURT_SECONDS := 0.18
const HIT_FLASH_SECONDS := 0.1
const HIT_FLASH_TINT := Color(2.0, 0.18, 0.16, 1.0)
const HIT_FLASH_SHADER := preload("res://shaders/monster_hit_flash_2d.gdshader")
const CLASSIC_REACTIONS := [
	preload("res://art/enemies/reactions/skeleton.png"),
	preload("res://art/enemies/reactions/bat.png"),
	preload("res://art/enemies/reactions/spider.png"),
	preload("res://art/enemies/reactions/wolf.png"),
	preload("res://art/enemies/reactions/slime.png"),
	preload("res://art/enemies/reactions/mushroom.png"),
	preload("res://art/enemies/reactions/water_spirit.png"),
]
const REACTION_DIRECTION := [0, 1, 2, 1]
const REACTION_SCALES := [
	Vector2(0.98, 0.79), Vector2(0.86, 0.81), Vector2(0.86, 0.82),
	Vector2(0.80, 0.80), Vector2(0.72, 0.72), Vector2(0.70, 0.70), Vector2(0.74, 0.74),
]
const DEATH_SECONDS := [0.65, 0.72, 0.47, 0.68, 0.57, 0.62, 0.77]

var kind: Kind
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
var warning_shot_scale := 1.0
var warning_shot_bounds := Rect2()
var locked_target := Vector2.ZERO
var travel_bounds: Rect2
var facing := 0
var motion_time := 0.0
var tagged := false
var hop_blocked := false
var art: Sprite2D
var movement_atlas: Texture2D
var REACTIONS: Array = CLASSIC_REACTIONS
var _matched_reactions := false
var reaction_facing := 0
var hurt_left := 0.0
var dying := false
var death_tween: Tween
var damage_multiplier := 1.0
var speed_multiplier := 1.0
var spawn_reveal_alpha := 1.0
var _feet_shape: CircleShape2D
var _body_scale := 1.0
var _event_attack_factor := 1.0

func configure_difficulty(damage: float, speed: float) -> void:
	damage_multiplier = clampf(damage, 0.1, 1.8)
	speed_multiplier = clampf(speed, 0.5, 1.2)

func configure_event_elite(body_scale: float, attack_factor: float) -> void:
	_body_scale = body_scale
	_event_attack_factor = attack_factor
	_feet_shape.radius = footprint_radius()
	art.scale = Vector2.ONE * ART_SCALE * _body_scale
	update_art()
	queue_redraw()

func footprint_radius() -> float:
	return FOOT_RADIUS * _body_scale

func attack_damage_multiplier() -> float:
	return damage_multiplier * _event_attack_factor

func _reach_bonus() -> float:
	return footprint_radius() - FOOT_RADIUS if kind == Kind.SKELETON else 0.0

func windup_length() -> float:
	return WINDUPS[kind] * (1.55 if _event_attack_factor > 1.0 else 1.0)

func setup(enemy_kind: int, bounds: Rect2, atlas: Texture2D) -> void:
	travel_bounds = bounds.grow(-14.0)
	kind = enemy_kind as Kind
	movement_atlas = CHARACTER_ART.movement(enemy_kind, atlas)
	_matched_reactions = movement_atlas != atlas
	REACTIONS = CHARACTER_ART.reactions() if _matched_reactions else CLASSIC_REACTIONS
	collision_layer = 4
	collision_mask = 0 if kind == Kind.BAT else 1
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var feet := CollisionShape2D.new()
	_feet_shape = CircleShape2D.new()
	_feet_shape.radius = footprint_radius()
	feet.shape = _feet_shape
	add_child(feet)
	art = Sprite2D.new()
	var flash_material := ShaderMaterial.new()
	flash_material.shader = HIT_FLASH_SHADER
	art.material = flash_material
	art.name = "Art"
	art.texture = movement_atlas
	art.hframes = 4
	art.vframes = 4
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.offset.y = -34
	art.scale = Vector2.ONE * ART_SCALE
	add_child(art)
	update_art()

var attack_token := 0

func windup_snapshot() -> Dictionary:
	if dying or state != State.WINDUP or remaining <= 0.0:
		return {}
	return {"token": attack_token, "aim": aim, "remaining": remaining, "interruptible": true}

func interrupt_windup(token: int, recovery: float) -> void:
	if dying or state != State.WINDUP or token != attack_token:
		return
	state = State.RECOVER
	remaining = recovery
	velocity = Vector2.ZERO
	update_art()
	queue_redraw()

func committing_attack() -> bool:
	return not dying and state in [State.WINDUP, State.STRIKE]

func advance(delta: float, player_pos: Vector2, hurt: Callable, fire_web: Callable, slow: float = 1.0,
		chase_goal := Vector2.INF, limit_motion: Callable = Callable(), reserve_attack: Callable = Callable(),
		ground_contact: Callable = Callable()) -> void:
	if dying:
		return
	var same_surface := not ground_contact.is_valid() or bool(ground_contact.call())
	hurt_left = maxf(0.0, hurt_left - delta)
	_preview_pace = slow
	var offset := player_pos - global_position
	var distance := offset.length()
	var target_direction := offset.normalized() if distance > 0.1 else aim
	remaining -= delta
	match state:
		State.CHASE:
			facing = direction_row(target_direction)
			if same_surface and distance <= RANGES[kind] + _reach_bonus() and (kind == Kind.BAT or clear_path(player_pos)):
				if reserve_attack.is_valid() and not reserve_attack.call():
					velocity = Vector2.ZERO
					update_art()
					queue_redraw()
					return
				aim = target_direction
				locked_target = player_pos
				state = State.WINDUP
				attack_token += 1
				remaining = windup_length()
				velocity = Vector2.ZERO
			else:
				var heading := target_direction if not chase_goal.is_finite() else global_position.direction_to(chase_goal)
				velocity = heading * SPEEDS[kind] * slow * speed_multiplier
				if limit_motion.is_valid() and delta > 0.0:
					var step_end: Vector2 = limit_motion.call(global_position, global_position + velocity * delta)
					velocity = (step_end - global_position) / delta
				move_and_slide()
				motion_time += delta
		State.WINDUP:
			if remaining <= 0.0:
				state = State.STRIKE
				remaining = STRIKES[kind]
				tagged = false
				hop_blocked = false
				match kind:
					Kind.SKELETON:
						if same_surface and distance <= SWING_RADIUS + _reach_bonus() and aim.dot(target_direction) >= cos(SWING_HALF_ANGLE) and clear_path(player_pos):
							hurt.call(DAMAGE * attack_damage_multiplier(), aim)
					Kind.SPIDER:
						emit_web(fire_web, global_position)
					Kind.MUSHROOM:
						emit_web(fire_web, locked_target)
					Kind.WATER_SPIRIT:
						emit_web(fire_web, global_position)
		State.STRIKE:
			if DASH_SPEEDS[kind] > 0.0:
				var start := global_position
				var movement: Vector2 = aim * DASH_SPEEDS[kind] * slow * clampf(remaining + delta, 0.0, delta)
				if limit_motion.is_valid():
					var step_end: Vector2 = limit_motion.call(start, start + movement)
					movement = step_end - start
				var obstacle := move_and_collide(movement) if not hop_blocked else null
				global_position = global_position.clamp(travel_bounds.position, travel_bounds.end)
				same_surface = not ground_contact.is_valid() or bool(ground_contact.call())
				if obstacle:
					if kind == Kind.SLIME:
						hop_blocked = true
					else:
						remaining = 0.0
				if kind == Kind.SLIME:
					if remaining <= 0.0 and same_surface and global_position.distance_squared_to(player_pos) <= SLIME_RADIUS * SLIME_RADIUS and clear_path(player_pos):
						hurt.call(DAMAGE * attack_damage_multiplier(), aim)
				elif not tagged:
					var nearest := start if start.is_equal_approx(global_position) else Geometry2D.get_closest_point_to_segment(player_pos, start, global_position)
					if same_surface and nearest.distance_squared_to(player_pos) <= DASH_CONTACT_RADIUS * DASH_CONTACT_RADIUS and (kind == Kind.BAT or clear_path(player_pos)):
						tagged = true
						hurt.call(DAMAGE * attack_damage_multiplier(), aim)
			if remaining <= 0.0:
				state = State.RECOVER
				remaining = RECOVERY[kind] * (1.35 if _event_attack_factor > 1.0 else 1.0)
				velocity = Vector2.ZERO
		State.RECOVER:
			if remaining <= 0.0:
				state = State.CHASE
	_warning_motion_limiter = limit_motion if state == State.WINDUP else Callable()
	update_art()
	queue_redraw()

func emit_web(receiver: Callable, at: Vector2) -> void:
	# Existing animation checks and detached monster previews use the original 3-argument callback.
	if receiver.get_argument_count() >= 4:
		receiver.call(at, aim, kind, attack_damage_multiplier())
	else:
		receiver.call(at, aim, kind)

func clear_path(goal: Vector2) -> bool:
	if global_position.is_equal_approx(goal):
		return true
	var ray := PhysicsRayQueryParameters2D.create(global_position, goal, 1)
	return get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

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

func show_hurt() -> void:
	if not dying:
		hurt_left = HURT_SECONDS
		reaction_facing = facing
		update_art()

func play_death() -> Tween:
	if dying:
		return death_tween
	var flash_on_death := hurt_left > HURT_SECONDS - HIT_FLASH_SECONDS
	hurt_left = 0.0
	dying = true
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	queue_redraw()
	var start_y := art.position.y
	var death_alpha := spawn_reveal_alpha
	reaction_facing = facing
	show_reaction_frame(1, 0)
	art.modulate = HIT_FLASH_TINT if flash_on_death else Color.WHITE
	art.modulate.a = death_alpha
	art.material.set_shader_parameter("flash", 1.0 if flash_on_death else 0.0)
	death_tween = create_tween()
	death_tween.tween_method(func(progress: float) -> void:
		show_reaction_frame(1, 0 if progress < 0.42 else 1)
		art.position.y = lerpf(start_y, 0.0, smoothstep(0.0, 0.55, progress))
		art.modulate = HIT_FLASH_TINT if flash_on_death and progress * DEATH_SECONDS[kind] < HIT_FLASH_SECONDS else Color.WHITE
		art.material.set_shader_parameter("flash", 1.0 if flash_on_death and progress * DEATH_SECONDS[kind] < HIT_FLASH_SECONDS else 0.0)
		art.modulate.a = death_alpha * (1.0 - smoothstep(0.66, 1.0, progress))
	, 0.0, 1.0, DEATH_SECONDS[kind])
	return death_tween

func show_reaction_frame(row: int, frame: int) -> void:
	if art.texture != REACTIONS[kind]:
		art.texture = REACTIONS[kind]
		art.hframes = 6
		art.vframes = 2
		art.offset.y = -36 if kind == Kind.WATER_SPIRIT and not _matched_reactions else -34
	# The new action and reaction sheets are painted at the same scale.
	var frame_scale: float = ART_SCALE if _matched_reactions else REACTION_SCALES[kind][row]
	art.scale = Vector2.ONE * frame_scale * _body_scale
	art.flip_h = reaction_facing == 3
	art.frame_coords = Vector2i(REACTION_DIRECTION[reaction_facing] * 2 + frame, row)

func update_art() -> void:
	var frame_column := 0
	if state == State.STRIKE:
		frame_column = 2 if kind == Kind.SLIME else 3
	elif kind == Kind.SLIME and state == State.RECOVER and remaining > RECOVERY[kind] - 0.14:
		frame_column = 3
	elif state == State.WINDUP:
		frame_column = 1
	elif state == State.CHASE or kind == Kind.BAT:
		frame_column = WALK[int(motion_time * (13.0 if kind == Kind.BAT else 8.0)) % WALK.size()]
	art.position.y = 0.0
	if kind == Kind.BAT:
		art.position.y = -7.0 if state == State.STRIKE else -19.0 - sin(motion_time * 10.0) * 4.0
	elif kind == Kind.SLIME and state == State.STRIKE:
		art.position.y = -sin(PI * clampf(remaining / STRIKES[kind], 0.0, 1.0)) * 20.0
	art.modulate = Color(1.19, 1.08, 0.89) if state == State.WINDUP else Color.WHITE
	art.material.set_shader_parameter("flash", 1.0 if hurt_left > HURT_SECONDS - HIT_FLASH_SECONDS else 0.0)
	if hurt_left > HURT_SECONDS - HIT_FLASH_SECONDS:
		art.modulate = HIT_FLASH_TINT
	art.modulate.a = spawn_reveal_alpha
	if hurt_left > 0.0:
		show_reaction_frame(0, 0 if hurt_left > HURT_SECONDS * 0.5 else 1)
		return
	if art.texture != movement_atlas:
		art.texture = movement_atlas
		art.hframes = 4
		art.vframes = 4
		art.offset.y = -34
		art.flip_h = false
		art.scale = Vector2.ONE * ART_SCALE * _body_scale
	art.frame_coords = Vector2i(frame_column, facing)

func _melee_warning_sector() -> PackedVector2Array:
	if _warning_sector_token == attack_token and _warning_sector_at == global_position and _warning_sector_aim == aim:
		return _warning_sector
	_warning_sector_token = attack_token
	_warning_sector_at = global_position
	_warning_sector_aim = aim
	_warning_sector = PackedVector2Array([Vector2.ZERO])
	var world := get_world_2d().direct_space_state
	var radius := SWING_RADIUS + _reach_bonus()
	for i in 19:
		var direction := aim.rotated(lerpf(-SWING_HALF_ANGLE,SWING_HALF_ANGLE,float(i)/18.0))
		var goal := global_position+direction*radius
		var cut := world.intersect_ray(PhysicsRayQueryParameters2D.create(global_position,goal,1))
		_warning_sector.append(to_local(cut.get("position",goal)))
	return _warning_sector

func _dash_warning_path() -> PackedVector2Array:
	var speed := float(DASH_SPEEDS[kind]) * _preview_pace
	if _warning_dash_token == attack_token and _warning_dash_at == global_position and is_equal_approx(speed,_warning_dash_speed):
		return _warning_dash_path
	_warning_dash_token = attack_token
	_warning_dash_at = global_position
	_warning_dash_speed = speed
	var pos := global_position
	_warning_dash_path = PackedVector2Array([Vector2.ZERO])
	var previous_heading := Vector2.ZERO
	var remaining_path: float = STRIKES[kind]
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

func _draw() -> void:
	if dying:
		return
	draw_set_transform(Vector2(0, 1), 0.0, Vector2(1.0, 0.39))
	draw_circle(Vector2.ZERO, (15.0 if kind == Kind.BAT else 13.0) * _body_scale, Color(0.09, 0.07, 0.06, 0.36))
	draw_set_transform(Vector2.ZERO)
	if state != State.WINDUP:
		return
	var progress := 1.0 - remaining / windup_length()
	match kind:
		Kind.SKELETON:
			HAZARD_INK.footprint(self,_melee_warning_sector(),Color("#c9753c"),progress)
		Kind.BAT, Kind.WOLF, Kind.SLIME:
			var path := _dash_warning_path()
			if kind == Kind.SLIME:
				HAZARD_INK.radial(self,path[-1],SLIME_RADIUS,Color("#82f1ac"),progress)
			else:
				var color := Color("#ff7381") if kind == Kind.BAT else Color("#ffac56")
				HAZARD_INK.swept(self,path,DASH_CONTACT_RADIUS,color,progress)
		Kind.SPIDER, Kind.WATER_SPIRIT:
			var water := kind == Kind.WATER_SPIRIT
			var color := Color("#76dbff") if water else Color("#ffb1b8")
			var distance := WATER_SHOT_SPEED*WATER_SHOT_SECONDS if water else SPIDER_SHOT_SPEED*SPIDER_SHOT_SECONDS
			var end := HAZARD_INK.ray_end(global_position,aim*distance*warning_shot_scale,
				warning_shot_bounds if warning_shot_bounds.has_area() else travel_bounds)
			var ray := PhysicsRayQueryParameters2D.create(global_position,end,1)
			ray.hit_from_inside = true
			var hit := get_world_2d().direct_space_state.intersect_ray(ray)
			HAZARD_INK.tracer(self,Vector2.ZERO,to_local(hit.get("position",end)),color,progress,PROJECTILE_CONTACT_RADIUS)
		Kind.MUSHROOM:
			HAZARD_INK.radial(self,to_local(locked_target),SPORE_RADIUS,Color("#e290e9"),progress)
