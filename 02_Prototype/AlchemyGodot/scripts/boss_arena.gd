extends Node2D

const REDRAW := preload("res://scripts/run/combat_redraw.gd")
const CHARACTER_ART := preload("res://scripts/hd2d/character_art.gd")
const PIXEL_SCALE := 0.88
const FEET_OFFSET := -51
const ATTACK := preload("res://audio/S_BossAttack.wav")
const LOCK := preload("res://audio/BossLock.wav")
const START := Vector2(640, 270)
const DASH_CONTACT_RADIUS := 29.0
const SHOT_CONTACT_RADIUS := 15.0
const SHOT_SECONDS := 5.0
const DASH_DISTANCE := 240.0
const DASH_SPEED := 400.0
const SHOT_SPEED := 160.0
const BOUNDS := Rect2(50, 105, 1180, 550)
const RADIUS := 22.0
const MAX_HP := 1600.0
const HIT_FLASH_SECONDS := 0.1
const HIT_FLASH_TINT := Color(2.0, 0.18, 0.16, 1.0)
const HIT_FLASH_SHADER := preload("res://shaders/monster_hit_flash_2d.gdshader")
# Entry is tuned for a typical level-ten run, not scaled to the exact level
# at runtime. More preparation/equipment therefore still pays off.
const HEALTH := [MAX_HP, 1250.0, 1350.0, 1450.0, 1600.0]
const DASH_DAMAGE := [30.0, 0.0, 0.0, 32.0, 34.0]
const FAN_DAMAGE := [22.0, 20.0, 0.0, 0.0, 0.0]
const ZONE_DAMAGE := [0.0, 13.0, 21.0, 0.0, 22.0]

const HAZARD_INK := preload("res://scripts/fx/hazard_ground_ink.gd")

enum Phase { AIM_DASH, DASH, AIM_FAN, SECOND_FAN, RECOVER, MANOR }

const MANOR := preload("res://scripts/manor/manor_combat.gd")
var manor: MANOR

var quality_runes
var body: CharacterBody2D
var art: Sprite2D
var sound: AudioStreamPlayer
var entry: Dictionary
var preparation := 2.0
var phase: Phase
var elapsed := 0.0
var aim := Vector2.DOWN
var locked := false
var dash_remaining := DASH_DISTANCE
var _sidestep := Vector2.ZERO
var dash_hit := false
var next_dash := false
var shots: Array[Dictionary] = []
var wave := 0
var travel_bounds := BOUNDS
var dying := false
var attacks_stopped := false
var art_motion: Tween
var ART: Texture2D
var REACTION: Texture2D
var _idle_time := 0.0
var _release_left := 0.0
var spring_charge:=false
var mist_hunt := false
var first_encounter := false
var dodge_side:=Vector2.ZERO
var dash_threat:=false
var quenched:=false
var counters:=0
var ward_ready:=false
var boss_style := 0
var display_name := "腐化之源"
var max_hp := MAX_HP
var zones: Array[Dictionary] = []
var target := Vector2.ZERO
var dash_chain := 0
var attack_token := 0

func setup(actors: Node2D, dash_first: bool, playable_bounds: Rect2 = BOUNDS, style: int = 0, title: String = "腐化之源") -> void:
	var battle = get_parent().get("quality_battle") if get_parent() else null
	quality_runes = battle.runes if battle else null
	boss_style = clampi(style, 0, 4)
	ART = CHARACTER_ART.boss(boss_style)
	REACTION = CHARACTER_ART.boss(boss_style, true)
	display_name = title
	var is_lord: bool = boss_style == 0 and (title == "庄园主" or get_parent().get("level_id") in [&"greyford_01_boss",&"greyford_wilds",&"greyford_wilds_lab"])
	max_hp = HEALTH[boss_style] * (MANOR.LIFE_SCALE if is_lord else 1.0)
	travel_bounds = BOUNDS.intersection(playable_bounds)
	body = CharacterBody2D.new()
	body.collision_layer = 4
	body.collision_mask = 0 if boss_style == 3 else 1
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	body.add_child(shape)
	art = Sprite2D.new()
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var flash_material := ShaderMaterial.new()
	flash_material.shader = HIT_FLASH_SHADER
	art.material = flash_material
	restore_base_art()
	body.add_child(art)
	actors.add_child(body)
	body.position = START.clamp(travel_bounds.position + Vector2(25, 25), travel_bounds.end - Vector2(25, 25))
	entry = {"body": body, "hp": max_hp, "max_hp": max_hp, "boss": true}
	sound = AudioStreamPlayer.new()
	sound.bus = &"SFX"
	sound.volume_db = -13
	add_child(sound)
	next_dash = dash_first
	if is_lord:
		display_name = "庄园主"
		manor = MANOR.new(self)
		return
	start_attack()

func show_hurt() -> void:
	if dying or (manor and manor.duel and manor.duel.invulnerable):
		return
	if art_motion:
		art_motion.kill()
	show_reaction_frame(0, 0)
	art.modulate = HIT_FLASH_TINT
	art.material.set_shader_parameter("flash", 1.0)
	art_motion = create_tween()
	art_motion.tween_method(func(progress: float) -> void:
		show_reaction_frame(0, mini(2, floori(progress * 3.0)))
		art.modulate = HIT_FLASH_TINT if progress * 0.24 < HIT_FLASH_SECONDS else Color.WHITE
		art.material.set_shader_parameter("flash", 1.0 if progress * 0.24 < HIT_FLASH_SECONDS else 0.0)
	, 0.0, 1.0, 0.24)
	art_motion.tween_callback(restore_base_art)

func stop_attacks() -> void:
	attacks_stopped = true
	if manor:
		manor.stop()
		sound.stop()
	shots.clear()
	zones.clear()
	queue_redraw()

func play_death() -> Tween:
	if dying:
		return art_motion
	var flash_on_death := art.modulate == HIT_FLASH_TINT
	dying = true
	stop_attacks()
	sound.stop()
	body.velocity = Vector2.ZERO
	body.set_deferred("collision_layer", 0)
	body.set_deferred("collision_mask", 0)
	queue_redraw()
	if art_motion:
		art_motion.kill()
	show_reaction_frame(1, 0)
	art.modulate = HIT_FLASH_TINT if flash_on_death else Color.WHITE
	art.material.set_shader_parameter("flash", 1.0 if flash_on_death else 0.0)
	art_motion = create_tween()
	art_motion.tween_method(func(progress: float) -> void:
		show_reaction_frame(1, mini(4, floori(progress * 5.5)))
		art.modulate = HIT_FLASH_TINT if flash_on_death and progress * 0.76 < HIT_FLASH_SECONDS else Color.WHITE
		art.material.set_shader_parameter("flash", 1.0 if flash_on_death and progress * 0.76 < HIT_FLASH_SECONDS else 0.0)
		art.modulate.a = 1.0 - smoothstep(0.77, 1.0, progress)
	, 0.0, 1.0, 0.76)
	return art_motion

func show_reaction_frame(row: int, column: int) -> void:
	if manor:
		if row == 1:
			MANOR.LOOK.pose(art,"backlash",0.4 + column * 0.1)
			art.scale *= 1.0 - column * 0.06
		return
	if art.texture != REACTION:
		art.texture = REACTION
		art.hframes = 5
		art.vframes = 2
		art.offset.y = FEET_OFFSET
		art.scale = Vector2.ONE * PIXEL_SCALE
	art.frame_coords = Vector2i(column, row)

func restore_base_art() -> void:
	art.modulate = Color.WHITE
	art.material.set_shader_parameter("flash", 0.0)
	if manor:
		return
	art.texture = ART
	art.hframes = 4
	art.vframes = 1
	art.offset.y = FEET_OFFSET
	art.scale = Vector2.ONE * PIXEL_SCALE
	_update_live_frame()

func _update_live_frame() -> void:
	# Hit and defeat use their own tweens. Never overwrite a reaction frame.
	if manor or art.texture != ART:
		return
	if phase == Phase.DASH or _release_left > 0.0:
		art.frame = 3
	elif preparation <= 0.0 and locked:
		art.frame = 2
	else:
		art.frame = int(_idle_time * (4.0 if boss_style == 3 else 1.8)) % 2

func windup_snapshot() -> Dictionary:
	if dying or preparation > 0.0 or not locked:
		return {}
	if manor:
		return manor.windup_snapshot()
	var length := 0.0
	match phase:
		Phase.AIM_DASH: length = 1.0
		Phase.AIM_FAN: length = 1.25
		Phase.SECOND_FAN: length = 0.8
	var left := length - elapsed
	if left <= 0.0:
		return {}
	return {"token": attack_token, "aim": aim, "remaining": left, "interruptible": false}

func advance(delta: float, player: CharacterBody2D, hurt: Callable, burst: Callable,
		before_shots: Callable = Callable(), check_wall: Callable = Callable()) -> void:
	if attacks_stopped or dying:
		return
	_idle_time = fposmod(_idle_time + delta, 10.0)
	_release_left = maxf(0.0, _release_left - delta)
	if preparation > 0.0:
		preparation = maxf(0, preparation - delta)
		_update_live_frame()
		return
	if manor:
		manor.advance(delta,player,hurt,check_wall)
		if attacks_stopped or dying:
			return
		if before_shots.is_valid():
			before_shots.call(delta)
		REDRAW.request(self)
		return
	elapsed += delta
	if not locked and phase != Phase.DASH:
		target = player.position
		# The player can walk slightly beyond the king's arena. Project the
		# aim before lock so an almost horizontal charge can run along the rim.
		if boss_style==4 and phase==Phase.AIM_DASH:
			target=target.clamp(travel_bounds.position,travel_bounds.end)
		var direction:=body.position.direction_to(target)
		if not direction.is_zero_approx(): aim=direction
		elif boss_style==4: aim=body.position.direction_to(player.position)
	art.flip_h = aim.x < 0.0
	match phase:
		Phase.AIM_DASH:
			lock_aim(0.25 if mist_hunt or first_encounter else 0.6)
			if elapsed >= 1.0:
				phase = Phase.DASH
				dash_remaining = attack_distance()
				dash_hit = false
				play(ATTACK)
				burst.call(body.position, Color(1, 0.4, 0.1))
		Phase.DASH:
			var before := body.position

			var step := minf(delta * (460.0 if boss_style == 3 else DASH_SPEED), dash_remaining)
			var movement := aim * step
			var next := (before + movement).clamp(travel_bounds.position, travel_bounds.end)
			var collision := body.move_and_collide(next - before)
			if check_wall.is_valid():
				check_wall.call(before, body.position, RADIUS)
			dash_remaining -= step
			if not dash_hit and Geometry2D.get_closest_point_to_segment(player.position, before, body.position).distance_to(player.position) <= DASH_CONTACT_RADIUS:
				dash_hit = hurt.call(float(DASH_DAMAGE[boss_style]), aim)
				if attacks_stopped:
					return
			# An edge reached through a translated arena can differ by a fraction of a pixel.
			if collision or not next.is_equal_approx(before + movement) or dash_remaining <= 0.0:
				recover()
				if boss_style==4 and collision and dash_remaining+step>attack_distance()-24.0:
					_sidestep=_clear_runup(collision.get_normal(),player.position)
		Phase.AIM_FAN:
			lock_aim(0.65 if mist_hunt or first_encounter else 0.95)
			if elapsed >= 1.25:
				fire()
				if spring_charge:
					spring_charge=false
					print("SPRING_CANCEL_SECOND_FAN")
					recover()
				elif boss_style in [2, 4] or (first_encounter and entry.hp>max_hp*0.6):
					recover()
				else:
					phase = Phase.SECOND_FAN
					elapsed = 0.0
					locked = false
		Phase.SECOND_FAN:
			lock_aim(0.28 if mist_hunt or first_encounter else 0.5)
			if elapsed >= 0.8:
				fire()
				recover()
		Phase.RECOVER:
			if not _sidestep.is_zero_approx():
				var before:=body.position
				var motion:=_sidestep.limit_length(delta*160.0)
				var blocked:=body.move_and_collide(motion)
				_sidestep=Vector2.ZERO if blocked else _sidestep-motion
				if check_wall.is_valid(): check_wall.call(before,body.position,RADIUS)
			var ordinary_rest := 1.45 if boss_style == 1 else (2.0 if boss_style == 2 else 1.0)
			if (mist_hunt or first_encounter) and boss_style==0:
				ordinary_rest=2.15 if not next_dash and not dash_hit else 1.75
			var rest := (0.45 if dash_chain == 0 else 1.5) if boss_style == 3 else ordinary_rest
			if elapsed >= rest:
				if boss_style == 3 and dash_chain == 0:
					dash_chain = 1
					phase = Phase.AIM_DASH
					elapsed = 0.0
					locked = false
				else:
					dash_chain = 0
					start_attack()
	_update_live_frame()
	if check_wall.is_valid():
		check_wall.call(body.position, body.position, RADIUS)
	if before_shots.is_valid():
		before_shots.call(delta)
	for i in range(shots.size() - 1, -1, -1):
		var shot := shots[i]
		if shot.fade >= 0.0:
			shot.fade -= delta
			if shot.fade <= 0.0:
				shots.remove_at(i)
			continue
		var before: Vector2 = shot.point

		shot.point += shot.direction * SHOT_SPEED * delta
		shot.life -= delta
		if shot.life <= 0.0 or not travel_bounds.has_point(shot.point) or wall_hit(before, shot.point) != shot.point:
			shots.remove_at(i)
			continue
		if Geometry2D.get_closest_point_to_segment(player.position, before, shot.point).distance_to(player.position) <= SHOT_CONTACT_RADIUS and hurt.call(float(FAN_DAMAGE[boss_style]), Vector2.ZERO):
			if attacks_stopped:
				return
			for sibling in shots:
				if sibling.wave == shot.wave:
					sibling.fade = 0.15
	for i in range(zones.size() - 1, -1, -1):
		var zone := zones[i]
		zone.remaining -= delta
		zone.next_hit -= delta
		if zone.remaining <= 0.0:
			zones.remove_at(i)
		elif zone.remaining <= zone.active_seconds and zone.next_hit <= 0.0 and player.position.distance_to(zone.position) <= zone.radius:
			zone.next_hit = 0.7
			hurt.call(float(ZONE_DAMAGE[boss_style]), Vector2.ZERO)
			if attacks_stopped:
				return
	REDRAW.request(self)

# A fence can stop every dash at the same point. Only the recovery may
# sidestep. Check both the slide and its exit before committing to it.
func _clear_runup(normal:Vector2, hero:Vector2) -> Vector2:
	var pose:=body.global_transform
	var best:=Vector2.ZERO
	var score:=INF
	for distance:float in [64.0,128.0]:
		for turn:float in [1.43,-1.43,1.0,-1.0,0.0]:
			var slide:=normal.rotated(turn)*distance
			var at:=body.position+slide
			if not travel_bounds.has_point(at) or body.test_move(pose,slide): continue
			var gap:=at.distance_to(hero)
			if gap<70.0 or body.test_move(pose.translated(slide),(hero-at).limit_length(attack_distance())): continue
			if gap+distance*0.25<score:
				best=slide
				score=gap+distance*0.25
	return best

func start_attack() -> void:
	if manor:
		return
	_sidestep=Vector2.ZERO
	phase = Phase.AIM_DASH if boss_style == 3 or (boss_style in [0, 4] and next_dash) else Phase.AIM_FAN
	next_dash = not next_dash
	elapsed = 0.0
	locked = false

func lock_aim(at: float) -> void:
	if elapsed >= at and not locked:
		locked = true
		if first_encounter and phase==Phase.AIM_DASH:
			dash_threat=target.distance_to(body.position)<=attack_distance()+DASH_CONTACT_RADIUS
			dodge_side=aim.orthogonal()
			if dodge_side.dot(travel_bounds.get_center()-target)<0: dodge_side=-dodge_side
		attack_token += 1
		play(LOCK)

func recover() -> void:
	phase = Phase.RECOVER
	elapsed = 0.0
	locked = false

func fire() -> void:
	_release_left = 0.22
	_update_live_frame()
	wave += 1
	if boss_style in [0, 1]:
		for i in 5:
			shots.append({"point": body.position, "direction": aim.rotated(deg_to_rad(-30 + i * 15)), "life": SHOT_SECONDS, "fade": -1.0, "wave": wave})
	if boss_style == 1:
		add_zone(target, 63.0, 1.20, 2.0)
	elif boss_style == 2:
		# Keep the rotating gap. On alternate waves one spore marks the
		# player's locked position, never their position after the warning.
		var sites:=PackedVector2Array()
		var nearest:=0
		for i in 5:
			var angle := TAU * float(i + wave) / 6.0
			sites.append(travel_bounds.get_center()+Vector2(cos(angle)*175.0,sin(angle)*112.0))
			if sites[i].distance_squared_to(target)<sites[nearest].distance_squared_to(target): nearest=i
		if wave%2==0: sites[nearest]=target
		for point in sites: add_zone(point,64.0,1.15,1.6)
	elif boss_style == 4:
		# 三个分区仅标记两个，给横移留出口。
		for i in 3:
			if i != wave % 3:
				add_zone(Vector2(travel_bounds.position.x + travel_bounds.size.x * (float(i) + 0.5) / 3.0, travel_bounds.get_center().y), minf(105.0, travel_bounds.size.y * 0.28), 1.25, 1.4)
	play(ATTACK)

func add_zone(at: Vector2, radius: float, warning: float, active_seconds: float) -> void:
	zones.append({"position": at.clamp(travel_bounds.position + Vector2.ONE * radius, travel_bounds.end - Vector2.ONE * radius),
		"radius": radius, "warning": warning, "remaining": warning + active_seconds, "active_seconds": active_seconds, "next_hit": warning})

# The HUD, the rematch book and the village receipt share the same reading.
# A light hit on a large health pool must not round back to a full bar.
func health_percent() -> float:
	var hp:float=entry.hp
	if hp<=0.0: return 0.0
	if hp>=max_hp: return 100.0
	var pct:=100.0*hp/max_hp
	if pct>99.0 or pct<1.0:
		return clampf(roundf(pct*10.0)/10.0,0.1,99.9)
	return ceilf(pct)

func health_label() -> String:
	var pct:=health_percent()
	return ("%d%%" if pct==floorf(pct) else "%.1f%%")%pct

func strongest_hit() -> float:
	if manor:
		return MANOR.SWEEP_DAMAGE
	return maxf(DASH_DAMAGE[boss_style], maxf(FAN_DAMAGE[boss_style], ZONE_DAMAGE[boss_style]))

func attack_distance() -> float:
	return 300.0 if boss_style == 3 else DASH_DISTANCE

func attack_hint() -> String:
	if manor:
		return manor.hint()
	if mist_hunt or first_encounter:
		match phase:
			Phase.AIM_DASH, Phase.DASH:
				if not locked: return "冲锋蓄力，先往侧面走"
				if first_encounter and not dodge_side.is_zero_approx():
					var bearing:=["右","右下","下","左下","左","左上","上","右上"][posmod(roundi(dodge_side.angle()*4/PI),8)] as String
					return "橙线已定 · 向%s侧闪"%bearing
				if absf(aim.x)>absf(aim.y)*1.5: return "橙线已定 · 往上或下闪"
				if absf(aim.y)>absf(aim.x)*1.5: return "橙线已定 · 往左或右闪"
				return "橙线已定 · 横穿橙线闪避"
			Phase.AIM_FAN:
				if spring_charge: return "雾泉反应 · 第二轮已封住"
				return "双轮扇弹 · 还会再射一次" if not first_encounter or entry.hp<=max_hp*0.6 else "扇形弹 · 跑出蓝线"
			Phase.SECOND_FAN:
				return "第二轮 · 继续横移"
			Phase.RECOVER:
				return "躲开余弹，靠近输出" if not shots.is_empty() else "首领喘息 · 靠近增伤 50%"
	if boss_style==2 and phase==Phase.AIM_FAN and wave%2==1:
		return "孢子将落在脚下 · 离开预警圈"
	if not _sidestep.is_zero_approx(): return "国王正在绕开障碍"
	return ["横向躲冲锋 · 穿过扇形弹间隙", "避开扇面蛛丝 · 提前绕出落网圈", "观察孢子顺序 · 向缺口转区", "诱导俯冲 · 横移应对二次转向", "横移让冲锋 · 进入未标记分区"][boss_style]

func play(stream: AudioStream) -> void:
	sound.stream = stream
	sound.play()

func wall_hit(from: Vector2, to: Vector2) -> Vector2:
	var ray := PhysicsRayQueryParameters2D.create(from, to, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	return hit.get("position", to)

func _draw() -> void:
	if dying or not is_instance_valid(body):
		return
	if manor:
		manor.draw(self)
		return
	if preparation <= 0.0 and phase == Phase.AIM_DASH:
		var end := HAZARD_INK.ray_end(body.position,aim*attack_distance(),travel_bounds)
		var contact := KinematicCollision2D.new()
		if body.test_move(body.global_transform,end-body.position,contact):
			end = body.position + contact.get_travel()
		HAZARD_INK.rush(self,body.position,end,DASH_CONTACT_RADIUS,Color("#ff712d"),elapsed,locked)
	elif preparation <= 0.0 and boss_style in [0,1] and phase in [Phase.AIM_FAN,Phase.SECOND_FAN]:
		var progress := elapsed / (1.25 if phase == Phase.AIM_FAN else 0.8)
		var tint := Color("#67e6ff") if locked else Color("#52aaba")
		for i in 5:
			var travel := aim.rotated(deg_to_rad(-30+i*15))*SHOT_SPEED*SHOT_SECONDS
			var end := HAZARD_INK.ray_end(body.position,travel,travel_bounds)
			HAZARD_INK.tracer(self,body.position,wall_hit(body.position,end),tint,progress,SHOT_CONTACT_RADIUS)
	for shot in shots:
		var alpha: float = 1.0 if shot.fade < 0.0 else shot.fade / 0.15
		draw_circle(shot.point, 9, Color(0.2, 0.85, 1.0, alpha * 0.23))
		draw_line(shot.point - shot.direction * 13.0, shot.point, Color(0.52, 0.95, 1.0, alpha), 4, true)
	for zone in zones:
		var active: bool = zone.remaining <= zone.active_seconds
		var tint := Color("#c276dd") if boss_style == 2 else Color("#e38d51")
		var progress := 1.0 - (float(zone.remaining)-float(zone.active_seconds))/float(zone.get("warning",1.0))
		HAZARD_INK.radial(self,zone.position,zone.radius,tint,progress)
		if active:
			HAZARD_INK.paint(self,zone.position,zone.radius,tint,-float(zone.remaining),true)
