extends RefCounted
## One room clock drives damage, poses and warnings. No scene-tree timers can
## finish an attack during a level-up, after retreat or in a subsequent room.

const REDRAW := preload("res://scripts/run/combat_redraw.gd")
const GROUND := preload("res://scripts/world_events/root_ground.gd")
const HAND := preload("res://scripts/manor/straw_hand.gd")
const LOOK := preload("res://scripts/manor/manor_art.gd")
const FX := preload("res://scripts/manor/manor_fx.gd")
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const ROLES := ["hoe", "glean", "whip"]
const NAMES := ["执锄骨农", "拾穗者", "监工"]
const SWEEP_RADIUS := 215.0
const SWEEP_DAMAGE := 36.0
const SEAL_DAMAGE := 23.0
# Scale the landlord only; allies, shields and recoil keep their former values.
const LIFE_SCALE := 1.5
const WARD_SHARE := 0.025
const RECOIL_SHARE := 0.02
const WARD_SECONDS := 6.0
# Each countered share is worth half a direct kill. Clearing the room
# always pays more, and nothing here awards a kill, XP or materials.
const STAIN_SHARE:=RECOIL_SHARE*0.5
var stained:=0
var rent_turned:=0
var returned_damage:=0.0
var root_repeat:=false
var opening_seeds:=0
var hit_by:=""
const CYCLE := 17.0
const SLOT_ROLES := [0,1,2,0,1,0]
const OPENING_COOLDOWNS := [1.85,2.9,0.52,3.6,4.55,5.5]
const SPAWN_SITES := [Vector2(-215,55),Vector2(265,-64),Vector2(235,136),
	Vector2(-90,-178),Vector2(-360,-112),Vector2(62,196),
	Vector2(-360,172),Vector2(380,175),Vector2(70,-186),Vector2(-408,12)]
const HAND_HP := [0.043,0.034,0.039]
const REACH := {"hoe":90.0,"glean":410.0,"whip":198.0}
const CAST_TIME := {
	"hoe":[0.5,0.8,2.5], "glean":[0.5,1.75,3.2], "claw":[0.4,0.9,2.1],
	"whip":[0.7,0.9,2.65], "rally":[0.7,1.5,1.8]
}

const DUEL := preload("res://scripts/manor/manor_duel.gd")
var duel: DUEL
# Index of the next health gate, not the number of dashes. An arbitrarily
# long sequence of misses, swaps and rage still consumes just one gate.
const DUEL_GATES := [0.75,0.50,0.25]
var duel_count := 0
var arena
var field
var action := "lord"
var members: Array[Dictionary] = []
var state := {"events": [], "boss": Vector2.ZERO, "clock": 0.0, "shield": 0.0}
var front: Node2D
var shield := 0.0
var _ward_left := 0.0
var _cycle := 0.0
var _round := 0
var _step := 0
var _main: Dictionary = {}
var _recoil: Dictionary = {}
var _threat := false
var dodged_sweep := false
var strike_source: Node2D
var _attack_gap := 0.0
var _walk_rng := RandomNumberGenerator.new()
var _walk_goal := Vector2.ZERO
var _walk_speed := 0.0
var _pause_left := 0.0
var _stride := 0.0
var _slots: Array[HAND] = []
var _next_caster := 0

static func wilds_health(level: int, is_lord := true) -> float:
	return (360.0 + 45.0 * level) * (LIFE_SCALE if is_lord else 1.0)

func reference_hp() -> float:
	return arena.max_hp / LIFE_SCALE

# Pre-upgrade checkpoints did not write a denominator. New saves include the
# actual maximum, so re-reading a migrated fight cannot apply the bonus twice.
func checkpoint_hp(data: Dictionary) -> float:
	var saved_max := float(data.get("resume_manor_max_hp",reference_hp()))
	var life := float(data.get("resume_boss_hp",saved_max))
	if not is_finite(saved_max) or saved_max <= 0.0 or not is_finite(life):
		return arena.max_hp
	if saved_max != arena.max_hp:
		life *= arena.max_hp / saved_max
	return minf(life,arena.max_hp) if life > 0.0 else 1.0

func _init(host) -> void:
	arena = host
	field = host.get_parent()
	_walk_rng.seed = hash([field.get("terrain_seed"), "manor_walk"])
	front = FX.attach(arena, state)
	LOOK.pose(arena.art, "lord", 0)
	LOOK.warm(arena.art)
	for i in SLOT_ROLES.size():
		var mob := HAND.new()
		mob.prime(arena.art, arena.travel_bounds, i)
		arena.body.get_parent().add_child(mob)
		_slots.append(mob)
	arena.phase = arena.Phase.MANOR

func _event(move: String, origin: Vector2, aim: Vector2, warning: float, duration: float) -> Dictionary:
	var dir := Vector2.DOWN if aim.is_zero_approx() else aim.normalized()
	var event := {"action":move, "origin":origin, "aim":dir, "left":dir.x <= 0.0,
		"time":-warning, "warning":warning, "duration":duration, "cancelled":false}
	state.events.append(event)
	return event

func _start(move: String, player: Vector2, warning: float, duration: float) -> void:
	action = move
	arena.phase = arena.Phase.MANOR
	arena.elapsed = 0.0
	arena.locked = true
	arena.attack_token += 1
	arena.target = player
	arena.play(arena.LOCK)
	_main = _event(move, arena.body.position, arena.body.position.direction_to(player), warning, duration)
	arena.aim = _main.aim
	match move:
		"lord":
			stained=0
			_main.points = _spawn_points(player)
			_main.spawned = 0
			_main.interval = 0.11
			_next_caster = 0
		"sweep":
			_main.radius = SWEEP_RADIUS
			_main.half_angle = 1.02
			_threat = in_fan(_main, player)
		"seal":
			# A gap always remains in the usable strip even if the player hugs the edge.
			var bounds: Rect2 = arena.travel_bounds
			var gap := clampf(player.x + (85.0 if _round % 2 == 0 else -85.0), bounds.position.x + 160, bounds.end.x - 160)
			var y := clampf(player.y, bounds.position.y + 100, bounds.end.y - 100)
			_main.width = 24.0
			_main.segments = [[Vector2(bounds.position.x - 32, y),Vector2(gap - 82, y)],
				[Vector2(bounds.end.x + 32, y),Vector2(gap + 82, y)]]
			_main.next_hit = FX.SEAL_RISE
		"rent":
			_main.points = _survivors()
			_main.stained = mini(stained,members.size())

func _spawn_points(player: Vector2) -> Array[Vector2]:
	var bounds: Rect2 = arena.travel_bounds.grow(-48.0)
	var center := bounds.get_center()
	var mirror := 1 if _round % 2 == 0 else -1
	var points: Array[Vector2] = []
	# Reject the whole site before warning. Never move the landing point after that.
	for offset: Vector2 in SPAWN_SITES:
		var p := (center + Vector2(offset.x * mirror,offset.y)).clamp(bounds.position,bounds.end)
		if p.distance_to(player) < 112.0 or p.distance_to(arena.body.position) < 78.0:
			continue
		points.append(p)
		if points.size() == SLOT_ROLES.size():
			break
	return points

func _spawn(slot: int, at: Vector2, player: Vector2) -> Dictionary:
	var idx: int = SLOT_ROLES[slot]
	var mob := _slots[slot]
	if mob.dying:
		field.defeated_art.erase(mob)
	mob.plant(ROLES[idx],at,arena.travel_bounds,player)
	mob.cooldown = OPENING_COOLDOWNS[slot]
	var life := clampf(reference_hp() * HAND_HP[idx], 14.0, 72.0)
	var entry := {"body":mob, "hp":life, "max_hp":life, "boss":false, "flying":false,
		"summoned":true, "manor_role":ROLES[idx], "manor_name":NAMES[idx], "windup":{}}
	members.append(entry)
	field.enemies.append(entry)
	return entry

# The introduction IS the first lord cast, not an additional spawn. The six
# bodies stay in the enemy list. Start the room clock after the noninteractive
# part so that root buffs and cooldowns cannot expire during the bow.
func complete_roll_call() -> void:
	arena.attack_token += 1
	_step = 1
	_cycle = 2.2
	state.clock = _cycle
	_recover()
	var wave := {"spawned":0}
	for hand in members:
		hand.body.art.position = Vector2.ZERO
		hand.body.update_art()
		_root_spawn(wave,hand)
		wave.spawned += 1
	# The overseer has just signalled the formation. Do not repeat the cue
	# before the player has even had a chance to move.
	_slots[2].rally_in = 6.0
	_slots[2].cooldown = CAST_TIME.rally[2]
	arena.queue_redraw()
	front.queue_redraw()

func _survivors() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for member in members:
		result.append(member.body.position)
	return result

func _dismiss() -> void:
	for member in members:
		var mob = member.body
		field.enemies.erase(member)
		member.hp = 0.0
		if is_instance_valid(mob):
			mob.return_to_manor()
	members.clear()
	for event: Dictionary in state.events:
		if event.has("caster") and event.time < 0.0:
			event.cancelled = true

func next_gate_hp() -> float:
	if duel_count >= DUEL_GATES.size():
		return 0.0
	return arena.max_hp * float(DUEL_GATES[duel_count])

func _gate_due() -> bool:
	return duel_count < DUEL_GATES.size() and arena.entry.hp > 0.0 and arena.entry.hp <= next_gate_hp()

func blocks_hit() -> bool:
	if duel and duel.invulnerable:
		duel.blocked()
		return true
	# The current stun plays to completion even if a large hit has reached
	# the next gate. A simultaneous DOT cannot spend the following quarter.
	return duel != null and _gate_due()

# Both damage routes call this after absorption and hit caps, before any
# recursive damage callbacks. Only damage actually paid is returned.
func limit_hit(dealt: float) -> float:
	if dealt <= 0.0 or duel_count >= DUEL_GATES.size():
		return dealt
	var remaining := maxf(0.0,float(arena.entry.hp) - next_gate_hp())
	if dealt < remaining:
		return dealt
	if not duel:
		_begin_duel()
	return remaining

func _begin_duel(saved: Dictionary = {}) -> void:
	if saved.is_empty():
		duel_count += 1
	_dismiss()
	state.events.clear()
	_main = {}
	_recoil = {}
	_threat = false
	dodged_sweep = false
	shield = 0.0
	_ward_left = 0.0
	state.shield = 0.0
	stained = 0
	opening_seeds = 0
	action = "duel"
	arena.phase = arena.Phase.MANOR
	arena.locked = false
	arena.preparation = 0.0
	arena.entry.windup = {}
	arena.entry.displacement_immune = true
	arena.body.velocity = Vector2.ZERO
	if arena.art_motion and arena.art_motion.is_valid():
		arena.art_motion.kill()
	arena.art.modulate = Color.WHITE
	arena.art.position = Vector2.ZERO
	arena.art.material.set_shader_parameter("flash",0.0)
	duel = DUEL.new(arena,saved)
	state.duel = duel
	state.boss = arena.body.position
	arena.queue_redraw()
	front.queue_redraw()
	if saved.is_empty() and field.quality_battle:
		field._queue_quality_checkpoint()

func _close_duel() -> void:
	if duel:
		duel.close()
		state.erase("duel")
		duel = null
		arena.entry.erase("displacement_immune")

func _return_to_combat() -> void:
	_close_duel()
	# The old cycle was interrupted and its summons already dismissed.
	# Restart its ordinary telegraphs, never the old half-finished strike.
	_recover()
	_round += 1
	_step = 0
	_cycle = 0.0
	_walk_speed = 0.0
	_pause_left = 0.0
	_attack_gap = 0.0
	_next_caster = 0
	_pose()
	if _gate_due():
		_begin_duel()
	elif field.quality_battle:
		field._queue_quality_checkpoint()
	arena.queue_redraw()
	front.queue_redraw()

func stop() -> void:
	_close_duel()
	_dismiss()
	for mob in _slots:
		if is_instance_valid(mob):
			field.defeated_art.erase(mob)
			mob.queue_free()
	_slots.clear()
	state.events.clear()
	_main = {}
	_recoil = {}
	shield = 0.0
	state.shield = 0.0
	arena.locked = false
	# 边野结算会在死亡动画清掉身体后再次收场。
	if is_instance_valid(arena.body):
		arena.body.velocity = Vector2.ZERO
	if is_instance_valid(arena.art):
		arena.art.position.y = 0.0
	if is_instance_valid(front):
		front.queue_redraw()

func rent_seconds() -> float:
	if action=="rent" and not _main.is_empty(): return maxf(0.0,-float(_main.time))
	return maxf(0.0,14.4-_cycle)

# The first resonance may land during the summoning tell. Hold its dye
# for real hands as they arrive. No virtual hands, kills or advance damage.
func on_resonance(shares:=3) -> void:
	if duel: return
	if not arena.mist_hunt or arena.dying or arena.attacks_stopped or shares<=0: return
	if members.is_empty():
		# Between waves the bottled sample can recharge, but there is no rent to dye.
		_prime_repeat()
		if _round==0 and (_step==0 or (action=="lord" and _main.get("spawned",-1)==0)):
			opening_seeds=maxi(opening_seeds,mini(3,shares))
			field._hero_receipt(("共鸣" if shares>=3 else "双药")+"留色 · 等待点卯",Color("94ffdf"),arena.body.position)
		return
	stain_rent(shares)

func _prime_repeat() -> void:
	if not arena.mist_hunt or not field.quality_battle or root_repeat: return
	var kit=field.quality_battle
	if kit.root_waves>=2 or (_round>0 and action=="lord" and _main.has("root")) or not kit.root_primed(): return
	root_repeat=true
	field._hero_receipt("白根复燃 · 下批再灼烧" if kit.root_tone=="haste" else "白根复苏 · 下批再冰封",Color("ffbd72") if kit.root_tone=="haste" else Color("9af8f1"),field.player.position)

func _root_spawn(e:Dictionary,hand:Dictionary) -> void:
	if not arena.mist_hunt or not field.quality_battle: return
	var kit=field.quality_battle
	if e.spawned==0 and kit.root_tone!="" and kit.root_waves<2 and (_round==0 or root_repeat):
		e.root=kit.root_tone
		if _round>0: root_repeat=false
		kit.root_waves+=1
		var cold:bool=e.root=="trace"
		var cue:="冷滴 · 冰封 %d 秒"%int(kit.ROOT_FROST) if cold else "热滴 · 烧去 %d%%"%roundi(kit.ROOT_BURN*100)
		field._hero_receipt(cue,Color("9af8f1") if cold else Color("ffbd72"),arena.body.position)
		print("MANOR_ROOT ",e.root," wave=",_round+1," charges_used=",kit.root_waves)
	if not e.has("root"): return
	if e.root=="trace":
		TRAITS.apply_duration(hand,"freeze",kit.ROOT_FROST,true)
		hand.root_fx=kit.ROOT_FROST
	else:
		hand.hp=hand.max_hp*(1.0-kit.ROOT_BURN)
		hand.root_fx=FX.SCORCH_SECONDS
	field.burst(hand.body.position,Color("89ece8") if e.root=="trace" else Color("fb8e46"))

func stain_rent(shares:int) -> void:
	if not arena.mist_hunt or arena.dying or arena.attacks_stopped or shares<=0: return
	if members.is_empty(): return
	_prime_repeat()
	var before:=stained
	stained=mini(members.size(),stained+shares)
	if stained<=before: return
	if action=="rent" and not _main.is_empty(): _main.stained=stained
	field._hero_receipt("药染租粮 ×%d"%stained,Color("94ffdf"),arena.body.position)

func _collect_rent(e:Dictionary) -> void:
	var count:=mini(stained,members.size())
	e.stained=count
	stained=0
	shield=reference_hp()*WARD_SHARE*(members.size()-count)
	state.shield=shield
	_ward_left=WARD_SECONDS if shield>0 else 0.0
	_dismiss()
	if count>0 and arena.entry.hp>0:
		rent_turned+=count
		arena.entry["_manor_recoil"]=true
		var paid:float=field.damage_enemy(arena.entry,reference_hp()*STAIN_SHARE*count)
		returned_damage+=paid
		field._hero_receipt("收租反噬 −%d"%roundi(paid),Color("94ffdf"),e.origin)
		print("MANOR_RENT turns=",count," damage=",paid," shield=",shield)

func absorb(amount: float) -> float:
	var used := minf(shield, amount)
	shield -= used
	state.shield = shield
	return amount - used

func defeated(entry: Dictionary, at: Vector2) -> void:
	if not members.has(entry):
		return
	members.erase(entry)
	stained=mini(stained,members.size())
	var mob: HAND = entry.body
	if not mob.cast.is_empty() and mob.cast.time < 0.0:
		mob.cast.cancelled = true
	if action == "rent":
		_main.points = _survivors()
	_recoil = _event("backlash", arena.body.position, Vector2.DOWN, 0.4, 0.65)
	_recoil.target = at
	# A simultaneous wipe must pay every eye hit, even during an attack.
	_recoil.damage = reference_hp() * RECOIL_SHARE

func _schedule(player: Vector2) -> void:
	if _cycle >= CYCLE:
		_cycle -= CYCLE
		_round += 1
		_step = 0
	if _step == 0:
		_step = 1
		_start("lord", player, 1.2, 1.0)
	elif _step == 1 and _cycle >= 6.0:
		_step = 2
		if arena.body.position.distance_to(player) <= SWEEP_RADIUS:
			_start("sweep", player, 0.7, 0.85)
	elif _step == 2 and _cycle >= 8.4:
		_step = 3
		_start("seal", player, 1.0, FX.SEAL_RISE + FX.SEAL_LIFE)
	elif _step == 3 and _cycle >= 13.0:
		_step = 4
		if not members.is_empty():
			_start("rent", player, 1.4, 1.0)

func _recover() -> void:
	_main = {}
	action = "recover"
	arena.phase = arena.Phase.RECOVER
	arena.elapsed = 0.0
	arena.locked = false

func windup_snapshot() -> Dictionary:
	if _main.is_empty() or _main.time >= 0.0:
		return {}
	return {"token":arena.attack_token,"aim":arena.aim,"remaining":-float(_main.time),"interruptible":false}

func exposed() -> bool:
	if duel: return false
	if not is_instance_valid(arena.body) or not is_instance_valid(field.player): return false
	return arena.mist_hunt and arena.phase==arena.Phase.RECOVER and arena.shots.is_empty() and field.player.position.distance_squared_to(arena.body.position)<=220.0*220.0

# The warning and the strike use the very same shapes. A wall can remain
# the main telegraph while a hand winds up beside the player.
static func inside_hand(e:Dictionary,here:Vector2) -> bool:
	match e.action:
		"hoe","claw": return not e.decoy and in_fan(e,here)
		"whip": return not e.decoy and Geometry2D.get_closest_point_to_segment(here,e.origin,e.target).distance_to(here)<=e.width
		"glean": return here.distance_to(e.target)<=e.radius
	return false

func hand_warning(here:Vector2) -> String:
	var soonest:=0.65
	var which:=""
	for e:Dictionary in state.events:
		if e.cancelled or e.action not in ["hoe","claw","whip","glean"]: continue
		var left:float=(e.flight+FX.SEED_RISE if e.action=="glean" else 0.0)-e.time
		if left>0.0 and left<=soonest and inside_hand(e,here):
			which=e.action
			soonest=left
	return which

func hint() -> String:
	if duel: return duel.hint()
	if not is_instance_valid(arena.body): return ""
	match action:
		"lord":
			if _main.get("root")=="trace": return "冷滴冰封 · 趁现在击破稻草人"
			if _main.get("root")=="haste": return "热滴灼伤 · 稻草人失去 %d%% 生命"%roundi(field.quality_battle.ROOT_BURN*100)
			return "敲杖点卯 · 击破稻草人反伤掌心眼"
		"sweep": return "横杖清场 · 闪出扇面"
		"seal": return "雾泉已起效 · 将打断封垄" if arena.spring_charge and _main.get("time",0.0)<0.0 else "划田封垄 · 穿过麦墙缺口"
		"rent":
			if not _main.is_empty() and _main.time < 0.0:
				if stained>0 and stained>=members.size(): return "全是绿穗 · 收租会反噬，先躲攻击"
				return "收租 · 绿穗反噬，金穗变盾" if stained>0 else "收租 · 快击破剩下的稻草人"
	if shield > 0.0:
		return "收租护盾 · 还能挡 %d，%.1f 秒后消散" % [ceili(shield),_ward_left]
	for member in members:
		if member.windup.is_empty() or not is_instance_valid(member.body) or member.body.cast.is_empty():
			continue
		match member.body.cast.action:
			"glean": return "麦种伏刺 · 离开落点"
			"whip": return "拦路鞭 · 横移躲避"
			"rally": return "响鞭催工 · 稻草人即将加速"
			_: return "稻草人出手 · 避开扇面"
	if arena.mist_hunt:
		if not members.is_empty() and members[0].get("root_fx",0.0)>0.0:
			return "热滴灼伤 · 追击受伤的稻草人" if show_scorch() else "冷滴冰封 · 趁现在击破稻草人"
		if exposed(): return "首领喘息 · 近身增伤 50% 生效中"
		if not members.is_empty() and stained>0:
			if stained==members.size(): return "租粮已全绿 · 不必追远，趁喘息靠近庄园主"
			return "绿穗会反噬 · 优先打身边的稻草人"
		return "首领喘息 · 靠近增伤 50%"
	return "收租前击破稻草人" if not members.is_empty() else "首领喘息 · 趁机输出"

static func in_fan(e: Dictionary, p: Vector2) -> bool:
	var delta: Vector2 = p - e.origin
	return delta.length_squared() <= e.radius * e.radius and (delta.is_zero_approx() or absf(e.aim.angle_to(delta)) <= e.half_angle)

func _strike(e: Dictionary, amount: float, heading: Vector2, hurt: Callable) -> void:
	# A thrown seed may land after its owner dies. Never redirect a counter
	# aimed at that hand to the lord or a different member.
	strike_source = null
	for m in members:
		if m.body.manor_slot == _caster_slot(e):
			strike_source = m.body
			break
	hit_by=e.action
	hurt.call(amount,heading)
	strike_source = arena.body

func _event_tick(e: Dictionary, dt: float, player: Vector2, hurt: Callable) -> void:
	var old: float = e.time
	e.time = old + dt
	var now: float = e.time
	if is_same(e,_main):
		arena.elapsed += dt
		arena.locked = now < 0.0
	if old < 0.0 and now >= 0.0:
		arena.play(arena.ATTACK)
		match e.action:
			"sweep":
				dodged_sweep = _threat and (not in_fan(e,player) or field.player.dodge > 0)
				if in_fan(e,player):
					hit_by="sweep"
					hurt.call(SWEEP_DAMAGE,e.aim)
			"rent":
				if not members.is_empty():
					_collect_rent(e)
			"backlash":
				if arena.entry.hp > 0:
					arena.entry["_manor_recoil"] = true
					field.damage_enemy(arena.entry, e.damage)
			"seal":
				if arena.spring_charge:
					arena.spring_charge = false
					e.cancelled = true
					return
			"rally":
				for member in members:
					member.body.haste = HAND.HASTE_SECONDS
			"hoe", "claw":
				if inside_hand(e,player):
					_strike(e,16.0 if e.action == "hoe" else 11.0,e.aim,hurt)
			"whip":
				if inside_hand(e,player):
					_strike(e,14.0,e.aim,hurt)
	if arena.attacks_stopped:
		return
	match e.action:
		"lord":
			# Saved three-site waves retain their original stagger and roles.
			while e.spawned < e.points.size() and now >= e.spawned * float(e.get("interval",0.22)):
				var hand:=_spawn(e.spawned,e.points[e.spawned],player)
				_root_spawn(e,hand)
				if opening_seeds>0 and _round==0:
					opening_seeds-=1
					stained=mini(stained+1,members.size())
					if opening_seeds==0: field._hero_receipt("药染租粮 ×%d"%stained,Color("94ffdf"),arena.body.position)
				e.spawned += 1
		"glean":
			var rise: float = e.flight + FX.SEED_RISE
			if old < rise and now >= rise and inside_hand(e,player):
				_strike(e,13.0,Vector2.ZERO,hurt)
		"seal":
			if now >= e.next_hit and now < e.duration:
				for line: Array in e.segments:
					if Geometry2D.get_closest_point_to_segment(player,line[0],line[1]).distance_to(player) <= e.width:
						e.next_hit = now + 0.8
						hit_by="seal"
						hurt.call(SEAL_DAMAGE,Vector2.ZERO)
						break

func _caster_slot(event: Dictionary) -> int:
	return int(event.slot) if event.has("slot") else ROLES.find(event.caster)

func _cast(mob: HAND, move: String, goal: Vector2, decoy: bool) -> void:
	var timing: Array = CAST_TIME[move]
	var e := _event(move,mob.position,mob.position.direction_to(goal),timing[0],timing[1])
	e.caster = mob.role
	e.slot = mob.manor_slot
	e.decoy = decoy
	mob.cast = e
	mob.aim = e.aim
	mob.attack_token += 1
	mob.cooldown = timing[2]
	mob.velocity = Vector2.ZERO
	_attack_gap = 0.57
	match move:
		"hoe","claw":
			e.radius = 106.0 if move == "hoe" else 78.0
			e.half_angle = 0.92 if move == "hoe" else 0.8
		"whip":
			e.width = 14.0
			e.target = mob.position + mob.aim * 210.0
		"rally":
			mob.rally_in = 6.0
			e.points = _survivors()
		"glean":
			e.radius = 59.0
			e.flight = 0.65
			e.target = goal
			e.points = [goal - Vector2(26,0),goal,goal + Vector2(26,0)]

func _move(m: Dictionary, motion: Vector2) -> void:
	var mob: HAND = m.body
	var to := mob.position + motion
	to = to.clamp(mob.travel_bounds.position,mob.travel_bounds.end)
	mob.move_and_collide(to - mob.position)

func _ground_active() -> bool:
	return not duel and arena.mist_hunt and not arena.dying and not arena.attacks_stopped and field.quality_battle != null and not field.quality_battle.root_axis.is_zero_approx()

func _root_contact(m:Dictionary) -> void:
	if m.has("root_touched") or not _ground_active(): return
	var kit=field.quality_battle
	var cold:bool=kit.root_tone=="trace"
	var tip:=GROUND.granary_tip(arena.travel_bounds,kit.root_axis,cold)
	var foot:Vector2=m.body.position
	if not GROUND.touches(cold,arena.travel_bounds.get_center(),tip,foot): return
	if not GROUND.touch(m,cold,kit.root_partner() in kit.active): return
	if cold: kit.root_ice_hits+=1
	field.burst(foot,GROUND.ICE if cold else GROUND.FIRE)
	field.ground_receipt("霜阵 · 冻结" if cold else "沾火 · 追击",GROUND.ICE if cold else GROUND.FIRE,foot)
	print("ROOT_TRAP ",kit.root_tone," wave=",_round+1," hand=",m.body.manor_slot)

func _hand_tick(m: Dictionary, dt: float, player: Vector2) -> void:
	var mob: HAND = m.body
	mob.hurt_left = maxf(0.0,mob.hurt_left - dt)
	mob.haste = maxf(0.0,mob.haste - dt)
	mob.rally_in = maxf(0.0,mob.rally_in - dt)
	for key in ["slow_left","freeze_left","root_left","root_fx"]:
		if m.has(key):
			m[key] = maxf(0.0, float(m[key]) - dt)
	mob.walking = false
	mob.velocity = Vector2.ZERO
	m.windup = {}
	if not mob.cast.is_empty() and (mob.cast.cancelled or mob.cast.time >= mob.cast.duration):
		mob.cast = {}
	var recalled: bool = action == "rent" and _main.time >= -0.85
	if not recalled: _root_contact(m)
	if recalled or m.get("freeze_left",0.0) > 0.0:
		mob.interrupt_windup(mob.attack_token,0.5)
		if recalled:
			mob.recall_alpha = clampf(-_main.time / 0.85,0.1,1.0)
		mob.update_art()
		return
	var speed := TRAITS.walk_scale(m)
	var goal := player
	if field.quality_battle:
		goal = field.quality_battle.runes.enemy_goal(m,player)
	if m.get("root_left",0.0) > 0.0:
		speed = 0.0
	var haste := 1.45 if mob.haste > 0 else 1.0
	mob.cooldown = maxf(0.0,mob.cooldown - dt * haste)
	if mob.cast.is_empty():
		var distance := mob.position.distance_to(goal)
		var reach: float = REACH[mob.role]
		var buff := mob.role == "whip" and mob.rally_in <= 0 and members.size() > 1
		mob.left = goal.x <= mob.position.x
		if _attack_gap <= 0 and mob.cooldown <= 0 and (buff or distance <= reach) and action != "rent":
			var move := "rally" if buff else mob.role
			if move == "glean" and distance < 70.0:
				move = "claw"
			_cast(mob,move,goal,goal != player)
		else:
			var heading := Vector2.ZERO
			if distance > reach * 0.72:
				var waypoint := goal
				heading = mob.position.direction_to(waypoint if waypoint.is_finite() else goal)
			# Shared field contacts resolve the whole group once after movement.
			mob.velocity = heading * (92.0 if mob.role == "hoe" else 77.0) * haste * speed
			if mob.velocity.length() > 0.1:
				# Actual travel only: neither knockback nor running into walls advances the legs.
				var before := mob.position
				_move(m,mob.velocity * dt)
				var travelled := mob.position.distance_to(before)
				mob.walking = travelled > 0.001
				mob.stride = fposmod(mob.stride + travelled,LOOK.HAND_STRIDE)
	if mob.cast.is_empty():
		mob.state = mob.State.CHASE
	else:
		mob.remaining = -mob.cast.time
		mob.state = mob.State.WINDUP if mob.remaining > 0.0 else mob.State.RECOVER
		m.windup = mob.windup_snapshot()
		if mob.cast.action == "claw" and mob.cast.time > 0.15 and mob.cast.time < 0.5:
			_move(m,-mob.aim * dt * 124.0 * speed)
	mob.update_art()

func _casting() -> bool:
	# The standing wheat continues to hurt along its original segments after the staff comes up.
	return not _main.is_empty() and not (action == "seal" and _main.time >= FX.SEAL_RISE)

func _pick_step(at: Vector2, player: Vector2) -> void:
	# Commit to one sidestep. A distant player draws him closer, a nearby one can still bait the sweep.
	var away := player.direction_to(at)
	if away.is_zero_approx():
		away = Vector2.from_angle(_walk_rng.randf_range(0.0,TAU))
	var turn := _walk_rng.randf_range(0.65,1.15) * (-1.0 if _walk_rng.randf() < 0.5 else 1.0)
	var radius := _walk_rng.randf_range(94.0,154.0)
	var bounds: Rect2 = arena.travel_bounds.grow(-arena.RADIUS)
	var goal := (player + away.rotated(turn) * radius).clamp(bounds.position,bounds.end)
	if at.distance_to(goal) < 54.0:
		goal = (player + away.rotated(-turn) * radius).clamp(bounds.position,bounds.end)
	_walk_goal = at.move_toward(goal,_walk_rng.randf_range(105.0,155.0))
	_walk_speed = _walk_rng.randf_range(132.0,168.0)

func _walk(dt: float, player: Vector2) -> void:
	var body: CharacterBody2D = arena.body
	body.velocity = Vector2.ZERO
	if _casting() or not _recoil.is_empty():
		_walk_speed = 0.0
		_pause_left = 0.0
		return
	arena.target = player
	arena.aim = body.position.direction_to(player)
	if _pause_left > 0.0:
		_pause_left = maxf(0.0,_pause_left - dt)
		return
	var at := body.position
	if _walk_speed <= 0.0:
		_pick_step(at,player)
	var pace := TRAITS.walk_scale(arena.entry)
	var collision := body.move_and_collide(at.move_toward(_walk_goal,_walk_speed * pace * dt) - at)
	body.velocity = (body.position - at) / dt
	_stride = fposmod(_stride + at.distance_to(body.position), LOOK.WALK_DISTANCE)
	if collision or body.position.distance_to(_walk_goal) < 1.0:
		_walk_speed = 0.0
		_pause_left = _walk_rng.randf_range(0.16,0.40)

func _pose() -> void:
	arena.art.position.y = 0.0
	if not _recoil.is_empty() and (not _casting() or _main.action == "lord" and _main.time > 0.45):
		LOOK.pose(arena.art,"backlash",_recoil.time + _recoil.warning)
	elif _casting():
		LOOK.pose(arena.art,action,_main.time + _main.warning)
	elif not arena.body.velocity.is_zero_approx():
		LOOK.walk(arena.art,_stride)
	else:
		LOOK.pose(arena.art,"lord",0.0)

func advance(delta: float, player, hurt: Callable, check_wall := Callable()) -> void:
	dodged_sweep = false
	strike_source = arena.body
	if not duel and _gate_due():
		_begin_duel()
	if duel:
		state.clock += delta
		duel.advance(delta,player,hurt)
		if duel and duel.stun_ended():
			_return_to_combat()
		if duel and is_instance_valid(arena.body):
			state.boss = arena.body.position
			REDRAW.request(front)
		return
	while delta > 0.000001:
		var dt := minf(delta,1.0/30.0)
		delta -= dt
		state.clock += dt
		_cycle += dt
		_attack_gap -= dt
		_ward_left = maxf(0.0,_ward_left - dt)
		if _ward_left <= 0:
			shield = 0.0
		_schedule(player.position)
		var before: Vector2 = arena.body.position
		_walk(dt,player.position)
		state.boss = arena.body.position
		if check_wall.is_valid():
			check_wall.call(before,state.boss,arena.RADIUS)
		if action == "rent" and _main.time < 0.0:
			_main.points = _survivors()
			_main.stained=stained
		# Rotate priority after each cast. A second farmer must not starve
		# the supervisor simply because his slot was inserted earlier.
		var count := members.size()
		var first := _next_caster
		for i in count:
			var index := (first + i) % count
			var available := _attack_gap <= 0.0
			_hand_tick(members[index],dt,player.position)
			if available and _attack_gap > 0.0:
				_next_caster = (index + 1) % count
		# A hit can defeat the boss, stop the room or enqueue another recoil.
		for e: Dictionary in state.events.duplicate():
			if not e.cancelled:
				_event_tick(e,dt,player.position,hurt)
			if arena.attacks_stopped or arena.dying or duel:
				return
			if e.cancelled or e.time >= e.duration:
				if is_same(e,_main):
					_recover()
				if is_same(e,_recoil):
					_recoil = {}
				state.events.erase(e)
	state.shield = shield
	_pose()
	REDRAW.request(front)

func show_scorch() -> bool:
	# A separate freeze ability can also stop a scorched hand.
	if not arena.mist_hunt or members.is_empty() or not field.quality_battle or field.quality_battle.root_tone!="haste": return false
	for m in members:
		if m.get("root_fx",0.0)>0.0: return true
	return false

func draw(canvas: CanvasItem) -> void:
	if field.manor_intro == null and _ground_active():
		var kit=field.quality_battle
		var cold:bool=kit.root_tone=="trace"
		var tip:=GROUND.granary_tip(arena.travel_bounds,kit.root_axis,cold)
		GROUND.draw_granary(canvas,arena.travel_bounds.get_center(),tip,cold,state.clock)
	FX.draw(canvas,state)
	var hot:=show_scorch()
	for m in members:
		if m.has("root_ember"):
			FX.root_mark(canvas,m.body.position,FX.SCORCH_SECONDS,false)
		elif m.get("freeze_left",0.0)>0.0 and m.has("root_touched"):
			FX.root_mark(canvas,m.body.position,minf(m.freeze_left,3.0),true)
		elif m.get("root_fx",0.0)>0:
			FX.root_mark(canvas,m.body.position,m.root_fx,not hot)

# Only value data is saved. Rebind casts to the very same events on resume.
func snapshot() -> Dictionary:
	var hands := []
	for m in members:
		var mob: HAND = m.body
		hands.append({"role":mob.role,"slot":mob.manor_slot,"at":mob.position,"hp":m.hp,"haste":mob.haste,
			"cooldown":mob.cooldown,"rally":mob.rally_in,"token":mob.attack_token,"stride":mob.stride,
			"root_touched":m.has("root_touched"),"ember":m.get("root_ember",0.0),
			"freeze":m.get("freeze_left",0.0),"root_fx":m.get("root_fx",0.0)})
		if m.get("freeze_left",0.0)>0 and m.has("freeze_total"):
			hands.back().freeze_total = m.freeze_total
	return {"duel_count":duel_count,"duel":duel.snapshot() if duel else {},"cycle":_cycle,"round":_round,"step":_step,"clock":state.clock,
		"walk":{"at":arena.body.position,"velocity":arena.body.velocity,"goal":_walk_goal,
			"speed":_walk_speed,"pause":_pause_left,"stride":_stride,"rng":_walk_rng.state},
		"stained":stained,"rent_turned":rent_turned,"returned_damage":returned_damage,
		"root_repeat":root_repeat,"opening_seeds":opening_seeds,
		"wards":shield,"ward_left":_ward_left,"gap":_attack_gap,"hands":hands,"next_caster":_next_caster,
		"events":state.events.duplicate(true),"token":arena.attack_token,
		"threat":_threat,"spring":arena.spring_charge,"quenched":arena.quenched}

func restore(data: Dictionary) -> void:
	# The oldest Wilds saves contain just HP, with no manor dictionary.
	var saved_duel: Dictionary = data.get("duel",{})
	duel_count = clampi(int(data.get("duel_count",0)),0,DUEL_GATES.size())
	if not data.has("duel_count"):
		# Pre-gate saves never replay health lines already passed. A legacy
		# ongoing encounter belonged to the 50% line (gate number two).
		for gate: float in DUEL_GATES:
			if arena.entry.hp <= arena.max_hp * gate:
				duel_count += 1
		if not saved_duel.is_empty():
			duel_count = maxi(2,duel_count)
	if data.is_empty():
		return
	_close_duel()
	_dismiss()
	_recover()
	_recoil = {}
	_cycle = data.cycle
	_round = data.round
	_step = data.step
	_threat = data.threat
	_ward_left = data.ward_left
	shield = data.wards
	stained=clampi(int(data.get("stained",0)),0,data.hands.size())
	root_repeat=bool(data.get("root_repeat",false))
	opening_seeds=clampi(int(data.get("opening_seeds",0)),0,3) if _round==0 else 0
	rent_turned=maxi(0,int(data.get("rent_turned",0)))
	returned_damage=maxf(0.0,float(data.get("returned_damage",0.0)))
	_attack_gap = data.gap
	_next_caster = maxi(0, int(data.get("next_caster", 0)))
	state.clock = data.clock
	if data.has("walk"):
		var walk: Dictionary = data.walk
		arena.body.position = walk.at
		arena.body.velocity = walk.velocity
		_walk_goal = walk.goal
		_walk_speed = walk.speed
		_pause_left = walk.pause
		_stride = walk.stride
		_walk_rng.state = walk.rng
	state.boss = arena.body.position
	state.shield = shield
	arena.spring_charge = data.spring
	arena.quenched = data.quenched
	arena.attack_token = data.token
	if not saved_duel.is_empty():
		if saved_duel.phase == "reset":
			_return_to_combat()
		else:
			_begin_duel(saved_duel)
		return
	for h: Dictionary in data.hands:
		var idx := int(h.get("slot", ROLES.find(h.role)))
		if idx < 0 or idx >= _slots.size() or ROLES[SLOT_ROLES[idx]] != h.role or _slots[idx].visible:
			continue
		var member := _spawn(idx,h.at,field.player.position)
		member.hp = h.hp
		member.freeze_left=maxf(0.0,float(h.get("freeze",0.0)))
		if member.freeze_left>0:
			# Earlier checkpoints only describe the interval remaining on resume.
			member.freeze_total = maxf(member.freeze_left,float(h.get("freeze_total",0.0)))
		member.root_fx=maxf(0.0,float(h.get("root_fx",0.0)))
		if h.get("root_touched",false):
			member.root_touched=true
			if h.get("ember",0.0)>0: member.root_ember=minf(18.0,h.ember)
		member.body.cooldown = h.cooldown
		member.body.haste = h.haste
		member.body.rally_in = h.rally
		member.body.attack_token = h.token
		member.body.stride = float(h.get("stride",0.0))
	state.events = data.events.duplicate(true)
	for e: Dictionary in state.events:
		if e.has("caster"):
			for member in members:
				if member.body.manor_slot == _caster_slot(e):
					member.body.cast = e
					member.body.aim = e.aim
					member.body.update_art()
					break
		elif e.action == "backlash":
			_recoil = e
		else:
			_main = e
			action = e.action
			arena.aim = e.aim
			arena.phase = arena.Phase.MANOR
			arena.locked = e.time < 0.0
			arena.elapsed = e.warning + e.time
	_pose()
