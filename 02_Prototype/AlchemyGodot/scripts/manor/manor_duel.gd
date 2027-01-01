extends RefCounted
## Each health gate uses the original landlord body and the room's physics clock.
## Neither the glow nor the sight is a hit test: only the locked swept path counts.
const AUDIO := preload("res://scripts/manor/duel_audio.gd")
const POSE := preload("res://scripts/manor/duel_pose.gd")
const FRENZY_SECONDS := 5.0
const STUN_SECONDS := 4.2
const SPEED := 730.0
const FAST_SPEED := 945.0
const ATTACK_BEATS := [1.10, 2.74, 4.38]
const BACKSTEP := 0.17
const EPS := 0.000001

var phase := "enter"
var elapsed := 0.0
var duration := 3.2
var color_id := 0
var enraged := false
var invulnerable := true
var grains: Array[Dictionary] = []
# Positive points to the old player's side until the sweep has completed.
var player_side := 1
var center_miss := false
var has_turn := false
var past_turn := false
var turn: Vector2
var _push_from: Vector2
var _push_to: Vector2
var _ear_from: Vector2
var line_y: float
var bounds: Rect2
var origin: Vector2
var aim := Vector2.DOWN
var target: Vector2
var body_radius := 22.0
var grain_radius := 26.0
var attack_radius := 256.0
var attack_origin: Vector2
var attack_aim := Vector2.DOWN
var attack_half := 1.34
var attack_warning := 0.60
var attack_time := -10.0
var bounce_fx := 0.0
var block_fx := 0.0
var miss_fx := 0.0
var stun_fx := 0.0
var bounce_at: Vector2
var impact_at: Vector2
var _arena
var _audio: AUDIO
var _walkable: Rect2
var _rng := RandomNumberGenerator.new()
var _struck := false
var _next_attack := 0
var _left_color := 0

func _init(arena, saved: Dictionary = {}) -> void:
	_arena = arena
	var field = arena.get_parent()
	bounds = field.player.movement_bounds if field.stage_is_boss else field._rift_arena
	line_y = bounds.get_center().y
	_walkable = arena.travel_bounds.grow(-body_radius)
	_audio = AUDIO.new()
	arena.add_child(_audio)
	field.player.manor_boundary = confine
	origin = arena.body.position
	target = _stance()
	_rng.seed = hash([field.terrain_seed,"manor_duel",bounds.position,arena.manor.duel_count])
	if saved.is_empty():
		color_id = _rng.randi_range(0,1)
		_left_color = _rng.randi_range(0,1)
		_cue(&"enter")
	else:
		for key in SAVE_KEYS:
			if saved.has(key):
				set(key,saved[key])
		_rng.state = saved.rng
		grains.assign(saved.grains.duplicate(true))
		invulnerable = phase != "stun"
		arena.locked = phase in ["lock","rush"]
		arena.aim = aim
		arena.target = target
		if phase == "stun":
			_release_line()
		elif phase == "swap":
			field.player.locked = true
		elif not saved.has("player_side") and phase in ["track","lock","rush"]:
			# Older builds stored a straight rush to the wall. Keep the actual
			# foot and add time for a rail runout; never snap to a new endpoint.
			_plan_landing()
			if phase == "rush":
				var speed := FAST_SPEED if enraged else SPEED
				if center_miss and elapsed * speed > origin.distance_to(turn if has_turn else target) + 0.01:
					turn = arena.body.position
					has_turn = true
					past_turn = true
				duration = maxf(elapsed + EPS,_path_length()/speed)
	POSE.pose(arena.art,self)

func close() -> void:
	var field = _arena.get_parent()
	if is_instance_valid(field) and is_instance_valid(field.player):
		field.player.manor_boundary = Callable()
	if is_instance_valid(_audio):
		_audio.stop_all()
		_audio.queue_free()
	if is_instance_valid(_arena.art):
		_arena.art.modulate = Color.WHITE

func _cue(key: StringName, point := Vector2.INF) -> void:
	if not is_instance_valid(_audio):
		return
	var x: float = _arena.body.position.x if not point.is_finite() else point.x
	_audio.cue(key,(x - bounds.get_center().x) * 2.0 / bounds.size.x,color_id,enraged)

func _stance() -> Vector2:
	return bounds.get_center() - Vector2(0,player_side * minf(200.0,bounds.size.y * 0.32))

func _begin(next: String, seconds: float) -> void:
	phase = next
	elapsed = 0.0
	duration = seconds
	invulnerable = next != "stun"
	_arena.locked = next in ["lock","rush"]
	_arena.body.velocity = Vector2.ZERO
	_cue(StringName(next))

func blocked() -> void:
	if block_fx <= 0.0:
		block_fx = 0.32
		_cue(&"block")

func stun_ended() -> bool:
	return phase == "stun" and elapsed >= duration-EPS

func _release_line() -> void:
	var player = _arena.get_parent().player
	player.manor_boundary = Callable()
	# Cancel only the impulse owned by the line, not an unrelated damage hit.
	if player.knockback == Vector2.DOWN * (300.0 * player_side):
		player.knockback_time = 0.0
		player.knockback = Vector2.ZERO
	bounce_fx = 0.0
	center_miss = false
	has_turn = false
	past_turn = false
	block_fx = 0.0

func confine(player) -> void:
	# Push a player who happened to be on the north side smoothly ahead of the
	# forming boundary. Once sealed, this runs after both phased and normal motion.
	if phase in ["swap","stun"]:
		return
	var edge := line_y
	if phase == "enter" and elapsed < 2.68:
		edge = lerpf(bounds.position.y - 30.0,line_y,smoothstep(1.15,2.68,elapsed))
	if (player.position.y - edge) * player_side > 6.0:
		return
	player.position.y = edge + 6.5 * player_side
	player._phase_endpoint = Vector2.INF
	player.dodge = 0.0
	player.velocity.y = 0.0
	if edge < line_y - 0.1:
		return
	player.knockback = Vector2.DOWN * (300.0 * player_side)
	player.knockback_time = BACKSTEP
	if bounce_fx <= 0.0:
		bounce_fx = 0.38
		bounce_at = Vector2(player.position.x,line_y)
		_cue(&"bounce",bounce_at)

func _pair() -> void:
	var middle := bounds.get_center()
	grains.assign([{"at":middle + Vector2.LEFT * 102.0, "color_id":_left_color},
			{"at":middle + Vector2.RIGHT * 102.0, "color_id":1 - _left_color}])

func _single() -> void:
	# The new ear is on the *walkable* side of the midline. Thus even if the
	# lord is south, a player can stand just short of it or just behind it.
	# Never spawn under his feet, or on his current ray if another site is free.
	var c := bounds.get_center()
	var b: Vector2 = _arena.body.position
	var p: Vector2 = _arena.get_parent().player.position
	var chosen := c
	var best := -1.0
	var direction := b.direction_to(p) if b.distance_to(p) > 0.001 else aim
	var ray_end := b + direction * 1600.0
	# A flat ray along the southern lip can cover the whole narrow strip.
	# In that case choose the clearest of its outer corners, not a free hit.
	for i in 88:
		var point: Vector2
		if i < 32:
			point = c + Vector2(_rng.randf_range(-148.0,148.0),_rng.randf_range(52.0,88.0))
		elif i < 84:
			# Widen only the difficult cases; vary the resulting site by seed.
			point = c + Vector2(_rng.randf_range(-148.0,148.0),_rng.randf_range(42.0,154.0))
		else:
			point = c + Vector2(-148.0 if i % 2 == 0 else 148.0,42.0 if i < 86 else 154.0)
		point.y = line_y + (point.y - line_y) * player_side
		if point.distance_to(b) < 140.0:
			continue
		var clear := point.distance_to(Geometry2D.get_closest_point_to_segment(point,b,ray_end))
		if clear > best:
			best = clear
			chosen = point
		if best >= 57.0:
			break
	grains.assign([{"at":chosen,"color_id":color_id}])
	_cue(&"single",chosen)

func _sight(player: Vector2) -> void:
	var dir := origin.direction_to(player)
	if not dir.is_zero_approx():
		aim = dir
	# Extend to the first wall even when the player stands *between* us and the grain.
	var span := 2.0 * bounds.size.length()
	for axis in [Vector2.AXIS_X,Vector2.AXIS_Y]:
		if absf(aim[axis]) > EPS:
			var wall: float = _walkable.end[axis] if aim[axis] > 0.0 else _walkable.position[axis]
			span = minf(span,maxf(0.0,(wall - origin[axis])/aim[axis]))
	target = (origin + aim * span).clamp(_walkable.position,_walkable.end)
	_arena.aim = aim
	_plan_landing()

func _plan_landing() -> void:
	has_turn = false
	past_turn = false
	center_miss = _first_contact() < 0
	if center_miss:
		var depth := (target.y-line_y)*player_side
		var start_depth := (origin.y-line_y)*player_side
		# A same-side enraged charge may point back across the centre.
		# Stop at the lip, AFTER checking the original ray against the ear.
		if grains.size()==1 and depth < 12.0 and start_depth > 12.0:
			target = origin.lerp(target,(start_depth-12.0)/(start_depth-depth))
			depth = 12.0
		# At grazing angles the side rail may be reached before the midline.
		# Follow that rail continuously to a usable reverse-shot angle. This
		# extra section is shown in the tell and never curves into an ear.
		var shallow := depth < (168.0 if grains.size()==2 else 11.9)
		if shallow or origin.distance_to(target) < 36.0:
			turn = target
			has_turn = true
			var runout := 200.0 if grains.size()==2 or depth < 145.0 else 60.0
			var end := Vector2(turn.x,line_y+player_side*runout)
			if grains.size()==1 and Geometry2D.get_closest_point_to_segment(grains[0].at,turn,end).distance_to(grains[0].at) <= body_radius+grain_radius:
				# Along the inner lip keep the runout parallel to the line,
				# away from the grain instead of dragging it through the boss.
				var sign_x := 1.0 if turn.x >= grains[0].at.x else -1.0
				end = Vector2(turn.x + 100.0*sign_x, line_y+player_side*maxf(depth,12.0))
			target = end.clamp(_walkable.position,_walkable.end)
	_arena.target = target

func _path_length() -> float:
	return origin.distance_to(turn)+turn.distance_to(target) if has_turn else origin.distance_to(target)

func _track(player: Vector2) -> void:
	origin = _arena.body.position
	_sight(player)
	_arena.attack_token += 1
	_begin("track",2.1 if enraged else 3.0)

func _wrong() -> void:
	miss_fx = 0.40
	impact_at = _arena.body.position
	_cue(&"wrong")
	enraged = true
	grains.clear()
	_next_attack = 0
	attack_time = -10.0
	_begin("frenzy",FRENZY_SECONDS)

func _swap(player, hurt: Callable) -> void:
	# Entry is the only damage edge. Reloading midway never applies it again.
	_begin("swap",1.10)
	impact_at = _arena.body.position
	_push_from = player.position
	_push_to = Vector2(_push_from.x, line_y - player_side * clampf(absf(_push_from.y-line_y),105.0,195.0))
	if grains.size() == 1:
		_ear_from = grains[0].at
	player.dodge = 0.0
	player._phase_endpoint = Vector2.INF
	player._gate_dodging = false
	player.dodge_trail.clear()
	player.velocity = Vector2.ZERO
	player.knockback_time = 0.0
	player.locked = true
	player.update_pose(player.Pose.IDLE,0.0)
	_arena.manor.hit_by = "duel_swap"
	if not _struck and (player.position.y - line_y)*player_side >= 0.0:
		_struck = true
		hurt.call(19.0 if enraged else 14.0,Vector2.ZERO)

func _carry(player) -> void:
	player.locked = true
	var progress := smoothstep(0.01,duration,elapsed)
	player.position = _push_from.lerp(_push_to,progress)
	if grains.size() == 1:
		# Carry the same ear with the wave. No re-roll, cooldown or new seed.
		grains[0].at = Vector2(_ear_from.x,lerpf(_ear_from.y,2.0*line_y-_ear_from.y,progress))
	if elapsed >= duration-EPS:
		player_side *= -1
		player.locked = false
		_track(player.position)

func _sweep(dt: float, player, hurt: Callable) -> void:
	var body: CharacterBody2D = _arena.body
	if _next_attack < ATTACK_BEATS.size():
		var beat: float = ATTACK_BEATS[_next_attack]
		if elapsed >= beat - attack_warning - EPS:
			if attack_time < -attack_warning - EPS:
				attack_origin = body.position
				attack_aim = body.position.direction_to(player.position)
				if attack_aim.is_zero_approx():
					attack_aim = Vector2.DOWN
			attack_time = elapsed - beat
			body.velocity = Vector2.ZERO
			if attack_time >= -EPS:
				_next_attack += 1
				_cue(&"sweep")
				var diff: Vector2 = player.position - attack_origin
				if diff.length() <= attack_radius and (diff.is_zero_approx() or absf(attack_aim.angle_to(diff)) <= attack_half):
					_arena.manor.hit_by = "duel_sweep"
					hurt.call(16.0,attack_aim)
			return
	if attack_time >= -EPS:
		attack_time += dt
		if attack_time <= 0.25:
			return
		attack_time = -10.0
	aim = body.position.direction_to(player.position)
	body.velocity = aim * 263.0
	var destination: Vector2 = player.position - aim * 64.0
	if body.position.distance_to(player.position)>64.0:
		body.position = body.position.move_toward(destination,263.0*dt).clamp(_walkable.position,_walkable.end)

func contact_radius() -> float:
	return 39.0 if enraged else 31.0

# Solve on the full locked ray. The displayed danger band and the swept
# attack therefore stop at the same first contact, even on a catch-up tick.
func _first_contact() -> int:
	if has_turn or origin.distance_squared_to(target)<0.0001:
		return -1
	var closest := 2.0
	var which := -1
	for i in grains.size():
		var t := Geometry2D.segment_intersects_circle(origin,target,grains[i].at,body_radius + grain_radius)
		if t >= 0.0 and t < closest:
			closest = t
			which = i
	return which

func path_end() -> Vector2:
	var i := _first_contact()
	if i < 0:
		return target
	var t := Geometry2D.segment_intersects_circle(origin,target,grains[i].at,body_radius + grain_radius)
	return origin.lerp(target,t)

func _rush(player, hurt: Callable) -> void:
	var body: CharacterBody2D = _arena.body
	var from := body.position
	var speed := FAST_SPEED if enraged else SPEED
	var end := path_end()
	var travel := elapsed * speed
	var to := origin.move_toward(end,travel)
	if has_turn:
		var first := origin.distance_to(turn)
		past_turn = travel >= first
		to = turn.move_toward(target,travel-first) if past_turn else origin.move_toward(turn,travel)
	if center_miss and elapsed >= duration-EPS:
		to = target
	var touched := _first_contact() if to == end else -1
	body.position = to
	body.velocity = from.direction_to(to) * speed
	if not center_miss and not _struck and from != to:
		var near := Geometry2D.get_closest_point_to_segment(player.position,from,to)
		if near.distance_to(player.position) <= contact_radius():
			_struck = true
			_arena.manor.hit_by = "duel_rush"
			hurt.call(19.0 if enraged else 14.0,aim)
			if _arena.attacks_stopped or _arena.dying:
				return
	if touched >= 0:
		if grains[touched].color_id != color_id:
			_wrong()
			return
		impact_at = grains[touched].at
		stun_fx = 0.40
		grains.clear()
		enraged = false
		_release_line()
		_begin("stun",STUN_SECONDS)
	elif elapsed >= duration - EPS:
		_swap(player,hurt)

func advance(delta: float, player, hurt: Callable) -> void:
	confine(player)
	while delta > EPS:
		var dt := minf(minf(delta,1.0/60.0),maxf(EPS,duration-elapsed))
		delta -= dt
		elapsed += dt
		bounce_fx = maxf(0.0,bounce_fx-dt)
		block_fx = maxf(0.0,block_fx-dt)
		miss_fx = maxf(0.0,miss_fx-dt)
		stun_fx = maxf(0.0,stun_fx-dt)
		match phase:
			"enter":
				_arena.body.position = origin.lerp(target,smoothstep(0.0,1.0,elapsed))
				if grains.is_empty() and elapsed >= duration - 0.10 - EPS:
					_pair()
				if elapsed >= duration - EPS:
					_track(player.position)
			"track":
				_sight(player.position)
				if elapsed >= duration - EPS:
					_begin("lock",0.50 if enraged else 0.60)
			"lock":
				if elapsed >= duration - EPS:
					_struck = false
					_begin("rush",maxf(1.0/60.0,_path_length()/(FAST_SPEED if enraged else SPEED)))
			"rush":
				_rush(player,hurt)
			"swap":
				_carry(player)
			"frenzy":
				_sweep(dt,player,hurt)
				if _arena.attacks_stopped or _arena.dying:
					return
				if elapsed >= FRENZY_SECONDS - EPS:
					attack_time = -10.0
					_single()
					_track(player.position)
			"stun":
				if stun_ended():
					break
		if _arena.attacks_stopped or _arena.dying:
			return
	POSE.pose(_arena.art,self)

func hint() -> String:
	var tone := "黄" if color_id==0 else "蓝"
	if phase == "swap":
		return "半场横扫 · 换边后继续引冲"
	if center_miss and phase in ["lock","rush"]:
		return "冲空 · 当心本侧半场横扫"
	match phase:
		"enter": return "亲自收租 · 看掌心引他撞同色穗"
		"track": return ("狂暴 · " if enraged else "") + "引他撞%s穗 · 锁线后闪开"%tone
		"lock": return "方向已锁 · 横向闪避"
		"rush": return "冲锋中 · 离开冲锋线"
		"frenzy": return "狂暴 %.1f 秒 · 远离扇面"%maxf(0.0,duration-elapsed)
		"stun": return "眩晕 %.1f 秒 · 现在能造成伤害"%maxf(0.0,duration-elapsed)
	return "留意下一次掌心颜色"

const SAVE_KEYS := ["phase","elapsed","duration","color_id","enraged","line_y","origin","aim","target",
		"attack_origin","attack_aim","attack_time","_struck","_next_attack","_left_color",
		"player_side","center_miss","has_turn","past_turn","turn","_push_from","_push_to","_ear_from"]

func snapshot() -> Dictionary:
	var data := {"rng":_rng.state,"grains":grains.duplicate(true)}
	for key in SAVE_KEYS:
		data[key] = get(key)
	return data
