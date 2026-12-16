extends "res://scripts/skills/quality_rune_inventory.gd"

const SLOWFIELD_RADIUS := 128.0
const TRAP_LIFETIME := 18.0

var field
var clock := 0.0
var hero := Vector2.ZERO
var enemies: Array = []
var shield := {}
var healing := {}
var overflow := {}
var linked := {}
var slowed := {}
var shadows := {}
var cooldowns := {}
var stored_damage := {}
var charged_cast := {}
var reserved_hits := {}
var reserve_batches := {}
var previous_cast := {}
var traps: Array = []
var flights: Array = []
var attracted: Array = []
var queued_links: Dictionary = {}
## Presentation handles live only in this encounter. Combat tickets remain serializable.
var live_visuals: Array[Dictionary] = []
var resume_visuals := false

func setup(owner_field) -> void:
	if is_instance_valid(field) and field != owner_field:
		_clear_encounter_effects()
	field = owner_field

func _on_detach(uid: String) -> void:
	_finish_visuals("", uid)
	for effect in [shield,overflow,linked,slowed]:
		if effect.get("uid","") == uid:
			effect.clear()
	stored_damage.erase(uid)
	healing.erase(uid)
	reserve_batches.erase(uid)
	previous_cast.erase(uid)
	for key in shadows.keys():
		if shadows[key].uid == uid:
			shadows.erase(key)
	for drop in attracted.duplicate():
		if drop.get("_qr_gather","") == uid:
			attracted.erase(drop)
			drop.erase("_qr_gather")
			drop.erase("_qr_host")
			drop.erase("_qr_pulled")
	traps = traps.filter(func(t): return t.uid != uid)

func _drops() -> Array:
	if not is_instance_valid(field):
		return []
	var result: Array = []
	result.append_array(field.pickups)
	result.append_array(field.material_drops)
	return result

func _living(e: Dictionary) -> bool:
	return is_instance_valid(e.get("body")) and not e.body.is_queued_for_deletion() and float(e.get("hp",0))>0

func _near(at: Vector2, reach: float, except: Array = []) -> Array:
	var result := []
	for e: Dictionary in enemies:
		if _living(e) and e not in except and at.distance_squared_to(e.body.position) <= reach*reach:
			result.append(e)
	result.sort_custom(func(a,b): return at.distance_squared_to(a.body.position)<at.distance_squared_to(b.body.position))
	return result

func cooldown_factor(host: String) -> float:
	return [1.0,1.70,1.56,1.40][rank(host,"split")] * [1.0,.85,.78,.70][rank(host,"quick")] * (1.25 if rank(host,"concentrate")>0 else 1.0)

func time_tick_factor(host: String) -> float:
	return 0.0 if rank(host,"stride")>0 else 1.0

func power_factor(host: String) -> float:
	return [1.0,1.30,1.45,1.60][rank(host,"concentrate")]

func focus_factor(host: String) -> float:
	return [1.0,1.30,1.55,1.80][rank(host,"focus")]

func follow_radius_factor(host: String) -> float:
	return [1.0,.60,.75,.90][rank(host,"follow")]

func _ticket(host: String,rune: String, duration := 0.0) -> Dictionary:
	return {"uid":_uid(host,rune),"host":host,"level":rank(host,rune),"end":clock+duration}

func _show_fx(event: String, uid: String, start: Vector2, target: Vector2,
		duration: float, anchors: Dictionary = {}, watched: Array = []) -> Dictionary:
	if not is_instance_valid(field) or not field.has_method("play_skill_fx") or duration <= 0:
		return {}
	# Brief co-located hit accents share a flash, independently of how many hits are paid.
	if event in ["link_hit", "film_hit", "reserve_hit", "store_heal"]:
		for item in live_visuals:
			if item.event == event and item.uid == uid and clock - float(item.start) < 0.10 \
					and target.distance_squared_to(item.at) <= 64.0 and not item.state.finished:
				return item.state
	var state := anchors.duplicate()
	state.duration = duration
	state.finished = false
	live_visuals.append({"event":event, "uid":uid, "state":state, "start":clock,
		"end":clock + duration, "at":target, "watched":watched})
	field.play_skill_fx({"skill_id":"quality_rune_fx", "event":event,
		"from":start, "target":target, "state":state})
	return state

func _player_fx(event: String, uid: String, duration: float, anchors: Dictionary = {}) -> void:
	if not is_instance_valid(field) or not field.get("player") is Node2D:
		return
	var body: Node2D = field.player
	var tracking := anchors.merged({"source_body":body})
	_show_fx(event, uid, body.position, body.position, duration, tracking)

func _finish_visuals(event: String, uid: String = "") -> void:
	for item in live_visuals:
		if (event.is_empty() or item.event == event) and (uid.is_empty() or item.uid == uid):
			item.state.finished = true

func clear_visuals() -> void:
	_finish_visuals("")
	live_visuals.clear()
	resume_visuals = false

func _clear_encounter_effects() -> void:
	clear_visuals()
	for flight in flights:
		if flight.has("visual"):
			flight.visual.finished = true
	flights.clear()
	for drop in attracted:
		drop.erase("_qr_gather")
		drop.erase("_qr_host")
		drop.erase("_qr_pulled")
	attracted.clear()
	for e in enemies:
		e.erase("_qr_pin_until")
	enemies = []
	for table in [shield, healing, overflow, linked, slowed, shadows, cooldowns, stored_damage,
			charged_cast, reserved_hits, reserve_batches, previous_cast, queued_links, casts]:
		table.clear()
	traps.clear()

## The practice stage clears actors' movement and skill cooldowns in the same reset.
## Keep equipment, rewards and the current reaction accounting intact.
func reset_practice_effects() -> void:
	_clear_encounter_effects()

func _resume_status_visuals() -> void:
	if not resume_visuals:
		return
	resume_visuals = false
	if not shield.is_empty() and float(shield.end) > clock:
		_player_fx("film", shield.uid, float(shield.end) - clock)
	if not slowed.is_empty() and float(slowed.end) > clock:
		_player_fx("slowfield", slowed.uid, float(slowed.end) - clock, {"radius":SLOWFIELD_RADIUS})

func _sync_link_visual() -> void:
	if linked.is_empty():
		return
	var ends: Array = linked.ends
	if not _living(ends[0]) or not _living(ends[1]):
		_finish_visuals("link", linked.uid)
		return
	for item in live_visuals:
		if item.event == "link" and item.uid == linked.uid and not item.state.finished:
			return
	_show_fx("link", linked.uid, ends[0].body.position, ends[1].body.position, float(linked.end) - clock,
		{"source_body":ends[0].body, "target_body":ends[1].body})

func _advance_visuals() -> void:
	for i in range(live_visuals.size() - 1, -1, -1):
		var item := live_visuals[i]
		var ended: bool = item.state.finished or float(item.end) <= clock
		if not ended and item.event == "decoy":
			ended = true
			for enemy in item.watched:
				if _living(enemy):
					var shadow: Dictionary = shadows.get(enemy.body.get_instance_id(), {})
					if shadow.get("uid","") == item.uid and shadow.get("pos") == item.at and is_equal_approx(float(shadow.end), float(item.end)):
						ended = false
						break
		elif not ended and item.event == "pin":
			var enemy: Dictionary = item.watched[0]
			ended = not _living(enemy) or float(enemy.get("root_left", 0)) <= 0
		if ended:
			item.state.finished = true
			live_visuals.remove_at(i)

func _claim_shared(effect: Dictionary, rune: String, host: String, interval: float) -> bool:
	if float(cooldowns.get(rune,0))>clock:
		if effect.is_empty() or not is_equal_approx(float(effect.get("start",-1)),clock):
			return false
		var tier := rank(host,rune)
		return tier>int(effect.level) or (tier==int(effect.level) and int(_uid(host,rune))<int(effect.uid))
	cooldowns[rune] = clock+interval
	return true

func cast_started(host: String) -> int:
	var serial := start_serial(host)
	_resume_status_visuals()
	if is_instance_valid(field) and is_instance_valid(field.player):
		hero = field.player.position
		enemies = field.enemies
	if rank(host,"quick")>0:
		var uid := _uid(host,"quick")
		if previous_cast.has(uid):
			trigger(host,"quick",serial)
		previous_cast[uid] = true
	if rank(host,"film")>0 and _claim_shared(shield,"film",host,5):
		_finish_visuals("film")
		shield = _ticket(host,"film",2)
		shield.start = clock
		shield.amount = [4.0,7.0,10.0][int(shield.level)-1]
		_player_fx("film", shield.uid, float(shield.end) - clock)
	if rank(host,"slowfield")>0 and _claim_shared(slowed,"slowfield",host,6):
		_finish_visuals("slowfield")
		slowed = _ticket(host,"slowfield",2)
		slowed.start = clock
		_player_fx("slowfield", slowed.uid, float(slowed.end) - clock, {"radius":SLOWFIELD_RADIUS})
	if rank(host,"link")>0:
		var near := _near(hero,320)
		if near.size()>=2 and _claim_shared(linked,"link",host,6):
			_finish_visuals("link")
			linked = _ticket(host,"link",3)
			linked.start = clock
			linked.ends = [near[0],near[1]]
			_sync_link_visual()
	if rank(host,"gather")>0:
		var reach: float = [160.0,256.0,384.0][rank(host,"gather")-1]
		for d: Dictionary in _drops():
			if d.has("_qr_gather") or d.has("landing") or int(d.get("kind",1))==0 or not is_instance_valid(d.get("sprite")):
				continue
			if d.sprite.position.distance_to(hero)<=reach:
				d._qr_gather = _uid(host,"gather")
				d._qr_host = host
				attracted.append(d)
	if rank(host,"overflow")>0:
		if overflow.is_empty() or (is_equal_approx(float(overflow.get("start",-1)),clock) and (rank(host,"overflow")>int(overflow.level) or (rank(host,"overflow")==int(overflow.level) and int(_uid(host,"overflow"))<int(overflow.uid)))):
			overflow = _ticket(host,"overflow")
			overflow.start = clock
	return serial

func on_primary_effect(host: String, serial := 0) -> void:
	trigger(host,"concentrate",serial)

# The cast snapshot, not the host or kill frame, owns the one available
# follow-up. A late zone tick cannot claim the next natural cast's ticket.
func claim_kill_chain(host: String, serial: int, hp_before: float, actual: float) -> bool:
	if serial <= 0 or hp_before <= 0.0 or actual < hp_before:
		return false
	var record: Dictionary = casts.get(serial,{})
	var ticket: Dictionary = record.get("kill_chain",{})
	if ticket.is_empty() or record._host != host or ticket.get("claimed",false):
		return false
	if ticket.uid != _uid(host,"kill_chain") or int(ticket.get("step",1)) >= chain_limit(int(ticket.level)):
		return false
	ticket.claimed = true
	return true


func record_repeat(host: String, parent_serial: int, serial: int, chasing: bool) -> void:
	var parent: Dictionary = casts.get(parent_serial,{}).get("kill_chain",{})
	var child: Dictionary = casts.get(serial,{})
	if child.get("_host","") != host:
		return
	var ticket: Dictionary = child.get("kill_chain",{})
	if not ticket.is_empty():
		if parent.get("uid","") != ticket.uid:
			child.erase("kill_chain")
		elif chasing:
			# The limit is fixed at the start of a chain, even across a level-up.
			ticket.level = parent.level
			ticket.step = int(parent.get("step",1)) + 1
		else:
			# The split copy shares the original's claim, including a spent one.
			child.kill_chain = parent
	trigger(host, "kill_chain" if chasing else "split", parent_serial)

func _runtime(host: String):
	if is_instance_valid(field) and field.alchemy_system and field.alchemy_system.skills:
		return field.alchemy_system.skills.runtime_for(host)
	return null

func recharge_reaction(active_skills: Array, seconds: float) -> void:
	var selected := ""
	var longest := 0.0
	for id in active_skills:
		if rank(id,"stride")>0:
			continue
		var runtime = _runtime(id)
		if runtime != null and float(runtime.cooldown_left)>longest:
			longest = float(runtime.cooldown_left)
			selected = id
	if not selected.is_empty():
		_cooldown_progress(selected,seconds)

func _cooldown_progress(host: String, seconds: float) -> bool:
	if not is_instance_valid(field):
		return false
	if host=="magic_bolt":
		var old := float(field.until_attack)
		field.until_attack = maxf(0.0,old-seconds)
		return old>0
	var rt = _runtime(host)
	if rt == null or float(rt.cooldown_left)<=0:
		return false
	rt.cooldown_left = maxf(0.0,float(rt.cooldown_left)-seconds)
	return true

func on_xp_pickup() -> void:
	for host in combat_hosts():
		var level := rank(host,"extract")
		if level==0:
			continue
		var total := 0.0
		if host == "magic_bolt":
			total = float(field.ORDINARY_PRESSURE.BOLT_INTERVAL)*cooldown_factor(host)
		else:
			var rt = _runtime(host)
			if rt != null:
				total = float(rt.cooldown_total)
		if total>0 and _cooldown_progress(host,total * [.05,.08,.10][level-1]):
			trigger(host,"extract")

func on_loot_collected(drop: Dictionary) -> void:
	var host := str(drop.get("_qr_host",""))
	if drop.get("_qr_pulled",false) and drop.get("_qr_gather","") == _uid(host,"gather"):
		trigger(host,"gather")
	if drop.has("_qr_gather"):
		attracted.erase(drop)

func absorb_damage(amount: float, toward_source := Vector2.ZERO) -> float:
	if shield.is_empty() or float(shield.end)<=clock:
		return amount
	var used := minf(amount,float(shield.amount))
	shield.amount = float(shield.amount)-used
	if used>0:
		trigger(shield.host,"film")
		_player_fx("film_hit", shield.uid, 0.24, {"direction":toward_source.normalized()})
	if float(shield.amount)<=0:
		_finish_visuals("film", shield.uid)
		shield.clear()
	return amount-used

func on_heal(host: String, amount: float, serial := 0, base_amount := -1.0) -> float:
	if not is_instance_valid(field) or amount<=0:
		return 0.0
	var level := rank(host,"store",serial)
	if float(field.hp)>=float(field.max_health()) and level>0:
		var owner := str(casts.get(serial,{}).get("_owner",borrowed_owner if host==borrowed_skill else host))
		var uid := _uid(owner,"store")
		var is_bound: bool = not uid.is_empty() and (serial==0 or casts.get(serial,{}).get("store",{}).get("uid","")==uid)
		if is_bound and not healing.has(uid):
			var stored := amount if base_amount<0.0 else minf(base_amount,amount)
			healing[uid] = {"host":owner,"amount":stored * [.6,.8,1.0][level-1]}
			if stored > 0:
				_player_fx("store", uid, 0.48)
		return 0.0
	var actual := float(field.heal_player(amount))
	if actual>0:
		on_primary_effect(host,serial)
	return actual

func on_player_hurt(lost: float) -> void:
	if lost<=0 or float(field.hp)<=0:
		return
	for uid in healing.keys():
		var h: Dictionary = healing[uid]
		if _uid(h.host,"store")!=str(uid):
			healing.erase(uid)
			continue
		if float(field.heal_player(h.amount))>0:
			trigger(h.host,"store")
			_finish_visuals("store", uid)
			_player_fx("store_heal", uid, 0.48)
			healing.erase(uid)

func on_displace(host: String, enemy: Dictionary, distance: float) -> void:
	var level := rank(host,"pin")
	if distance<=0.01 or level<=0 or enemy.get("elite",false) or enemy.get("boss",false):
		return
	if float(enemy.get("_qr_pin_until",0.0))>clock:
		return
	var duration: float = [.6,1.0,1.4][level-1]
	if float(enemy.get("root_left",0))>=duration:
		return
	enemy.root_left = duration
	enemy._qr_pin_until = clock+duration+2
	trigger(host,"pin")
	if _living(enemy):
		_show_fx("pin", _uid(host,"pin"), enemy.body.position, enemy.body.position,
			duration, {"target_body":enemy.body}, [enemy])

func on_mobility(host: String, start: Vector2) -> void:
	var level := rank(host,"decoy")
	if level==0:
		return
	var affected := []
	var effect := _ticket(host,"decoy",1.5)
	effect.pos = start
	for e in _near(start,320):
		if e.get("boss",false) or e.get("elite",false):
			continue
		shadows[e.body.get_instance_id()] = effect
		affected.append(e)
		if affected.size()>=level*2:
			break
	if not affected.is_empty():
		for item in live_visuals:
			if item.event == "decoy" and item.uid == effect.uid and item.at == start:
				item.state.finished = true
		_show_fx("decoy", effect.uid, start, start, float(effect.end) - clock, {}, affected)

func enemy_goal(e: Dictionary, default_goal: Vector2) -> Vector2:
	if not is_instance_valid(e.get("body")):
		return default_goal
	var shadow: Dictionary = shadows.get(e.body.get_instance_id(),{})
	if shadow.is_empty() or float(shadow.end)<=clock or default_goal.is_equal_approx(shadow.pos):
		return default_goal
	trigger(shadow.host,"decoy")
	return shadow.pos

func projectile_speed_scale(at: Vector2, existing_scale := 1.0) -> float:
	if slowed.is_empty() or float(slowed.end)<=clock or hero.distance_to(at)>SLOWFIELD_RADIUS:
		return 1.0
	var factor: float = [0.75,0.60,0.45][int(slowed.level)-1]
	if factor>=existing_scale:
		return 1.0
	trigger(slowed.host,"slowfield")
	return factor

func enemy_speed_scale(e: Dictionary, existing_scale := 1.0) -> float:
	if not is_instance_valid(e.get("body")) or float(e.get("root_left",0))>0 or float(e.get("freeze_left",0))>0:
		return 1.0
	return projectile_speed_scale(e.body.position,existing_scale)

func place_trap(host: String, at: Vector2, release: Callable) -> bool:
	var level := rank(host,"trap")
	if level==0:
		return false
	var uid := _uid(host,"trap")
	var own := traps.filter(func(t): return t.uid==uid)
	if own.size()>=level:
		_remove_trap(own.front())
	var marker := _show_fx("trap", uid, at, at, TRAP_LIFETIME)
	traps.append({"host":host,"uid":uid,"pos":at,"end":clock + TRAP_LIFETIME,"release":release,"marker":marker})
	return true

func _remove_trap(trap: Dictionary) -> void:
	if not trap.marker.is_empty():
		trap.marker.finished = true
	traps.erase(trap)

func before_hit(host: String, e: Dictionary, raw: float, serial := 0) -> float:
	var level := rank(host,"reserve_damage",serial)
	var owner := str(casts.get(serial,{}).get("_owner",host))
	var uid := _uid(owner,"reserve_damage")
	if level==0 or uid.is_empty() or raw<=0 or not is_instance_valid(e.get("body")):
		return raw
	if serial>0 and casts.get(serial,{}).get("reserve_damage",{}).get("uid","") != uid:
		return raw
	var event := Vector2i(serial, Engine.get_physics_frames())
	if reserve_batches.get(uid,{}).get("event",Vector2i(-1,-1)) != event:
		reserve_batches[uid] = {"event":event,"old":float(stored_damage.get(uid,0.0)),"paid":false,"highest":0.0}
	var batch: Dictionary = reserve_batches[uid]
	var saved := 0.0 if batch.paid else float(batch.old)
	reserved_hits[e.body.get_instance_id()] = {"uid":uid,"raw":raw,"bonus":saved,"event":event}
	return raw+saved

func after_hit(host: String, e: Dictionary, hp_before: float, effective: float, actual: float, serial := 0) -> void:
	if not is_instance_valid(e.get("body")):
		return
	if actual<=0:
		reserved_hits.erase(e.body.get_instance_id())
		return
	var at: Vector2 = e.body.position
	var level := rank(host,"reserve_damage",serial)
	var hit: Dictionary = reserved_hits.get(e.body.get_instance_id(),{})
	if level>0 and not hit.is_empty() and reserve_batches.get(hit.uid,{}).get("event",Vector2i(-1,-1))==hit.event:
		var batch: Dictionary = reserve_batches[hit.uid]
		batch.paid = true
		var base_effective := effective * float(hit.raw)/maxf(.001,float(hit.raw)+float(hit.bonus))
		var base_loss := minf(hp_before,base_effective)
		if float(hit.bonus)>0 and actual>base_loss:
			trigger(host,"reserve_damage",serial)
			_show_fx("reserve_hit", hit.uid, at, at, 0.28)
		batch.highest = maxf(float(batch.highest),base_loss)
		stored_damage[hit.uid] = float(batch.highest) * [.15,.25,.35][level-1]
		reserved_hits.erase(e.body.get_instance_id())
	var dead := hp_before>0 and float(e.get("hp",0.0))<=0
	if dead and rank(host,"gild",serial)>0:
		var tier := rank(host,"gild",serial)
		for n in (2 if tier==3 else 1):
			field.add_pickup(at,0)
		for n in (1 if tier==1 else 2):
			field.add_pickup(at,1)
		trigger(host,"gild",serial)
	if dead and effective>hp_before and not overflow.is_empty():
		var near := _near(at,192,[e])
		if not near.is_empty():
			var src := str(overflow.host)
			var source_uid := str(overflow.uid)
			var destination: Vector2 = near[0].body.position
			var excess: float = (effective-hp_before)*[.5,.75,1.0][int(overflow.level)-1]
			overflow.clear()
			if _derived(near[0],excess)>0:
				trigger(src,"overflow")
				var anchors := {"target_body":near[0].body} if _living(near[0]) else {}
				_show_fx("overflow", source_uid, at, destination, 0.30, anchors)
	if not linked.is_empty() and clock<float(linked.end) and e in linked.ends:
		var key := "%s/%d/%d"%[host,serial,Engine.get_physics_frames()]
		if not queued_links.has(key):
			queued_links[key] = {"link":linked.duplicate(false),"events":{},"from":at,"source":e}
		queued_links[key].events[e.body.get_instance_id()] = actual
	var identity := "%s/%d"%[host,serial]
	if charged_cast.has(identity):
		return
	var burst := rank(host,"burst",serial)
	var bounce := rank(host,"bounce",serial)
	if burst+bounce==0:
		return
	charged_cast[identity] = clock
	if burst>0:
		var radius: float = 54.0*[1.5,1.7,2.0][burst-1]
		field.play_skill_fx({"skill_id":"sk_alchemy_burst","event":"impact","from":at,"target":at,"radius":radius,"impact_radius":radius,"color":Color("#ffac55")})
		for target in _near(at,radius,[e]):
			if _derived(target,effective*.30)>0:
				trigger(host,"burst",serial)
	if bounce>0:
		flights.append({"host":host,"from":at,"left":bounce,"visited":[e],"target":{},"damage":effective*.65,"serial":serial})

func _derived(e: Dictionary, amount: float) -> float:
	if not _living(e) or amount<=0 or not is_instance_valid(field):
		return 0
	return float(field.damage_enemy(e,amount))

func _advance_flights(delta: float) -> void:
	for f in flights.duplicate():
		if not _living(f.target):
			if f.has("visual"):
				f.visual.finished = true
			var candidates := _near(f.from,150,f.visited).filter(func(e): return field._loot_path_clear(f.from,e.body.position))
			if candidates.is_empty():
				flights.erase(f)
				continue
			f.target = candidates[0]
			var dir := Vector2(f.from).direction_to(f.target.body.position)
			f.elapsed = 0.0
			f.duration = maxf(.14,Vector2(f.from).distance_to(f.target.body.position)/540)
			f.remaining = 150.0
			f.visual = {"kind":"projectile","rune_flight":"bounce","pos":f.from,"direction":dir,"rune_progress":0.0,"finished":false}
			field.play_skill_fx({"skill_id":f.host,"event":"flight","from":f.from,"target":f.target.body.position,"state":f.visual,"color":Color("#b494d4"),"speed":540.0})
		var point: Vector2 = f.target.body.position
		var start: Vector2 = f.from
		var time_left := maxf(delta,float(f.duration)-float(f.elapsed))
		var step := minf(minf(delta*540,float(f.remaining)),start.distance_to(point)*delta/time_left)
		var next := start.move_toward(point,step)
		if not field._loot_path_clear(start,next):
			f.visual.finished = true
			flights.erase(f)
			continue
		f.elapsed += delta
		f.from = next
		f.remaining -= start.distance_to(next)
		f.visual.pos = next
		f.visual.direction = start.direction_to(point)
		f.visual.rune_progress = minf(1.0,float(f.elapsed)/float(f.duration))
		if next.is_equal_approx(point):
			f.visual.finished = true
			f.visited.append(f.target)
			if _derived(f.target,float(f.damage))>0:
				trigger(f.host,"bounce",f.serial)
				field.play_skill_fx({"skill_id":f.host,"event":"impact","from":start,"target":next,"state":f.visual,"radius":12.0,"color":Color("#b494d4")})
			f.left = int(f.left)-1
			f.target = {}
			if int(f.left)<=0:
				flights.erase(f)
		elif float(f.remaining)<=.001:
			f.visual.finished = true
			flights.erase(f)

func tick(delta: float, player_pos: Vector2, visible_enemies: Array) -> void:
	clock += delta
	hero = player_pos
	enemies = visible_enemies
	_resume_status_visuals()
	for effect in [shield,slowed,linked]:
		if not effect.is_empty() and float(effect.end)<=clock:
			effect.clear()
	for id in shadows.keys():
		if float(shadows[id].end)<=clock:
			shadows.erase(id)
	for key in charged_cast.keys():
		if clock-float(charged_cast[key])>20:
			charged_cast.erase(key)
	for batch in queued_links.values():
		if batch.events.size()!=1:
			continue
		var shape: Dictionary = batch.link
		for target in shape.ends:
			if _living(target) and not batch.events.has(target.body.get_instance_id()):
				var dealt: float = float(batch.events.values()[0])*[.2,.35,.5][int(shape.level)-1]
				var destination: Vector2 = target.body.position
				if _derived(target,dealt)>0 and _uid(shape.host,"link")==shape.uid:
					trigger(shape.host,"link")
					var anchors := {}
					if _living(batch.source):
						anchors.source_body = batch.source.body
					if _living(target):
						anchors.target_body = target.body
					_show_fx("link_hit", shape.uid, batch.from, destination, 0.24, anchors)
	queued_links.clear()
	_advance_flights(delta)
	for t in traps.duplicate():
		if float(t.end)<=clock or not t.release.is_valid():
			_remove_trap(t)
			continue
		var near := _near(t.pos,48)
		if not near.is_empty():
			_remove_trap(t)
			_show_fx("trap_fire", t.uid, t.pos, t.pos, 0.30)
			t.release.call(near[0])
			trigger(t.host,"trap")
	for drop in attracted.duplicate():
		if not is_instance_valid(drop.get("sprite")) or drop.sprite.is_queued_for_deletion():
			attracted.erase(drop)
		elif field._loot_path_clear(drop.sprite.position,hero):
			var before: Vector2 = drop.sprite.position
			drop.sprite.position = before.move_toward(hero,delta*420)
			if not before.is_equal_approx(drop.sprite.position):
				drop._qr_pulled = true
	_sync_link_visual()
	_advance_visuals()
	if not is_instance_valid(field) or not is_instance_valid(field.player):
		return
	var player = field.player
	if not player.walked_this_frame or player.forced_motion or player.locked:
		return
	var distance: float = Vector2(player.walk_from).distance_to(hero)
	for host in combat_hosts():
		var level := rank(host,"stride")
		if level==0:
			continue
		var restore_seconds: float = distance / (float(player.WALK_SPEED)*[.75,.65,.55][level-1])
		var base_progress := restore_seconds
		var before := 0.0
		if field.get("quality_battle") != null:
			var runtime = _runtime(host)
			before = runtime.cooldown_left if runtime != null else 0.0
			restore_seconds *= field.quality_battle.effects.cooldown_factor(host)
		if _cooldown_progress(host,restore_seconds):
			if restore_seconds > base_progress and before > 0.0:
				field.quality_battle.effects.cooldown_receipt(host,before,_runtime(host).cooldown_left,base_progress,"急流步进提前秒")
			var ready: bool = field.until_attack<=0 if host=="magic_bolt" else _runtime(host).cooldown_left<=0
			if ready:
				trigger(host,"stride")

func snapshot() -> Dictionary:
	var data := super.snapshot()
	data.combat = {"clock":clock,"shield":shield.duplicate(true),"cooldowns":cooldowns.duplicate(true),
		"healing":healing.duplicate(true),"overflow":overflow.duplicate(true),"slowed":slowed.duplicate(true),
		"stored":stored_damage.duplicate(true),"quick":previous_cast.duplicate(true),"serial":cast_sequence}
	return data

func restore(data: Dictionary) -> void:
	_clear_encounter_effects()
	super.restore(data)
	var combat: Dictionary = data.get("combat",{})
	clock = float(combat.get("clock",0.0))
	shield = combat.get("shield",{}).duplicate(true)
	healing = combat.get("healing",{}).duplicate(true)
	slowed = combat.get("slowed",{}).duplicate(true)
	overflow = combat.get("overflow",{}).duplicate(true)
	cooldowns = combat.get("cooldowns",{}).duplicate(true)
	stored_damage = combat.get("stored",{}).duplicate(true)
	previous_cast = combat.get("quick",{}).duplicate(true)
	cast_sequence = int(combat.get("serial",0))
	resume_visuals = not shield.is_empty() or not slowed.is_empty()
