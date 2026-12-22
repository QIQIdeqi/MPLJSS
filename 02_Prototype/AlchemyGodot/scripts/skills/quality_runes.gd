extends "res://scripts/skills/quality_rune_inventory.gd"

# A visual observer must not consume the once-per-wave activity ledger.
signal effect_observed(host: String, rune: String, serial: int)
var observe_equipment := false

func trigger(host: String, rune: String, serial := 0) -> void:
	super.trigger(host, rune, serial)
	if (observe_equipment or rune == "burst") and rank(host, rune, serial) > 0:
		effect_observed.emit(host, rune, serial)

const SLOWFIELD_RADIUS := 128.0
const TRAP_LIFETIME := 12.0
const TRAP_PRACTICE_SEED := 84521
var trap_rng := RandomNumberGenerator.new()
var paths := preload("res://scripts/skills/rune_paths.gd").new()
var support := preload("res://scripts/skills/rune_support.gd").new()
var chases: Array[Dictionary] = []
var counts := {}
var refunds := {}
var surplus := {}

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
	if field != owner_field and is_instance_valid(owner_field) and owner_field.has_method("configure_quality_test"):
		trap_rng.seed = TRAP_PRACTICE_SEED
	field = owner_field

func _on_detach(uid: String) -> void:
	paths.detach(self,uid)
	support.detach(self,uid)
	counts.erase(uid)
	for key in counts.keys():
		if str(key).begins_with("crit/") and uid in str(key).split("/"):
			counts.erase(key)
	counts.erase("retry"+uid)
	counts.erase("latest"+uid)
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
	return param("quick","cooldown",rank(host,"quick"),1.0) * param("concentrate","cooldown",rank(host,"concentrate"),1.0)

func natural_cooldown(host: String, base: float) -> float:
	return maxf(minf(base,.35),base*cooldown_factor(host))

func time_tick_factor(_host: String) -> float:
	return 1.0

func power_factor(host: String) -> float:
	return param("concentrate","power",rank(host,"concentrate"),1.0)

func volley_focus_bonus(host: String, serial: int) -> float:
	return param("volley","focus",rank(host,"volley",serial))

func focus_factor(host: String, serial := 0) -> float:
	var tier := rank(host,"focus",serial)
	if tier<=0:
		return 1.0
	var split: float = param("split","focus",rank(host,"split",serial))
	return minf(2.65,param("focus","power",tier)+maxf(split,volley_focus_bonus(host,serial)))

func follow_radius_factor(_host: String) -> float:
	return 1.0

func _ticket(host: String,rune: String, duration := 0.0) -> Dictionary:
	return {"uid":_uid(host,rune),"host":host,"level":rank(host,rune),"end":clock+duration}

func _show_fx(event: String, uid: String, start: Vector2, target: Vector2,
		duration: float, anchors: Dictionary = {}, watched: Array = []) -> Dictionary:
	if not is_instance_valid(field) or not field.has_method("play_skill_fx") or duration <= 0:
		return {}
	# Brief co-located hit accents share a flash, independently of how many hits are paid.
	if not anchors.get("midpoint",false) and event in ["link_hit", "film_hit", "reserve_hit", "store_heal"]:
		for item in live_visuals:
			if item.event == event and item.uid == uid and clock - float(item.start) < 0.10 \
					and target.distance_squared_to(item.at) <= 64.0 and not item.state.finished:
				return item.state
	# Only the decoration is capped. All flight and contact tickets still resolve.
	var state := anchors.duplicate()
	if event in ["path_flight","path_burst","path_impact"]:
		var live := 0
		var paths_active := 0
		# Six initial wings, then up to four complete seven-shot fans with Quick.
		var limit := (34 if anchors.get("rapid_fan",false) else 12) if event=="path_flight" else 24
		for item in live_visuals:
			if item.state.finished or item.end<=clock:
				continue
			# Keep distinct damage receipts. Only coalesce the short flashes at
			# one contact point, never the projectiles that are still in flight.
			if event=="path_impact" and not anchors.has("dye") and item.event in ["path_impact","path_burst"] \
					and item.state.get("host")==anchors.get("host") \
					and clock-item.start<0.08 and target.distance_squared_to(item.at)<=24.0*24.0:
				return item.state
			if item.event!=event:
				continue
			if event=="path_burst" and clock-item.start<0.10 and target.distance_squared_to(item.at)<=16.0*16.0 \
					and item.state.get("rim",false)==anchors.get("rim",false) \
					and CHART.family(item.state.host)==CHART.family(anchors.host):
				item.state.radius = maxf(item.state.radius,anchors.radius)
				return item.state
			if event=="path_flight":
				paths_active+=1
				if item.state.get("host")!=anchors.get("host"):
					continue
			live+=1
			if live>=limit:
				state.duration = duration
				state.finished = false
				return state
		if paths_active>=8:
			state.crowded = true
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
	paths.clear(self)
	support.clear(self)
	chases.clear()
	counts.clear()
	refunds.clear()
	surplus.clear()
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
			reserved_hits, reserve_batches, previous_cast, queued_links, casts]:
		table.clear()
	traps.clear()

## The practice stage clears actors' movement and skill cooldowns in the same reset.
## Keep equipment, rewards and the current reaction accounting intact.
func reset_practice_effects() -> void:
	_clear_encounter_effects()
	trap_rng.seed = TRAP_PRACTICE_SEED

func _resume_status_visuals() -> void:
	if not resume_visuals:
		return
	resume_visuals = false
	if not shield.is_empty() and float(shield.end) > clock:
		_player_fx("film", shield.uid, float(shield.end) - clock)
	if not slowed.is_empty() and float(slowed.end) > clock:
		_player_fx("slowfield", slowed.uid, float(slowed.end) - clock, {"radius":slowed.get("radius",SLOWFIELD_RADIUS)})

func _advance_visuals() -> void:
	for i in range(live_visuals.size() - 1, -1, -1):
		var item := live_visuals[i]
		var ended: bool = item.state.finished or float(item.end) <= clock
		if not ended and item.event == "pin":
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
	refunds.erase(host)
	refunds.erase("xp_"+host)
	refunds.erase("gather_"+host)
	var w := wave(serial)
	var data: Dictionary = casts[serial]
	if data._events.has("path"):
		paths.on_cast(self,host,serial)
	for id: String in data._events.get("cast", EMPTY_LIST):
		var tier: int = data[id].level
		var effect: String = TABLE.by_id[id].effect
		match effect:
			"cooldown_scale":
				var uid: String = data[id].uid
				if previous_cast.has(uid):
					trigger(host,id,serial)
				previous_cast[uid] = true
			"shield", "slow_field", "retort":
				support.on_cast(self, host, effect, tier)
				if observe_equipment and effect != "retort":
					var status := shield if effect == "shield" else slowed
					if status.get("host") == host and status.get("start", -1.0) == clock:
						effect_observed.emit(host, id, serial)
			"link":
				var near := _near(hero,320)
				if (near.size()>=2 or (w.solo and not near.is_empty())) and _claim_shared(linked,id,host,5):
					_finish_visuals(id)
					linked = _ticket(host,id,4)
					linked.start = clock
					linked.ends = near.slice(0,int(param(id,"count",tier)))
					_sync_link_visual()
			"gather":
				_gather(host,64.0 * param(id,"reach",tier))
			"overflow":
				if not w.solo and (overflow.is_empty() or (not overflow.has("saved") and tier>=int(overflow.level))):
					overflow = _ticket(host,id,4)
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


func wave(serial: int) -> Dictionary:
	var record: Dictionary = casts.get(serial, EMPTY_INDEX)
	if not record.has("_wave"):
		if record.is_empty():
			record = {}
		var host := str(record.get("_host",""))
		var alive := 0
		var solo := false
		var reach := 512.0
		var rt = _runtime(host)
		if rt!=null:
			reach = maxf(64.0,rt.range_px()*(1.0+stat_bonus("cast_range",rank(host,"cast_range",serial))))
		elif host=="magic_bolt" and is_instance_valid(field) and field.has_method("_try_basic_bolt"):
			reach = field.BASIC_BOLT_REACH*(1.0+stat_bonus("cast_range",rank(host,"cast_range",serial)))
		for e in enemies:
			if not _living(e) or hero.distance_squared_to(e.body.position)>reach*reach:
				continue
			if is_instance_valid(field) and field.has_method("_loot_path_clear") and not field._loot_path_clear(hero,e.body.position):
				continue
			alive+=1
			solo = e.get("boss",false)
			if not solo or alive>1:
				break
		record._wave = {"start":clock,"factor":1.0,"focus":focus_factor(host,serial),
			"solo":alive == 1 and solo,"root":{},"extras":{},"copies":{},"serial":serial}
	return record._wave

func is_copy(serial: int) -> bool:
	var record: Dictionary = casts.get(serial,EMPTY_INDEX)
	return record.get("_split",false) or record.get("_chasing",false)

func split_count(host: String, serial: int) -> int:
	if rank(host,"focus",serial)>0 or host in ["sk_mica_armor","sk_renewal_flask","sk_dew_tonic",
			"sk_pulse_bandage","sk_feather_draught","sk_return_wind_powder","sk_wind_boots"]:
		return 0
	return int(param("split","copies",rank(host,"split",serial)))

func _budget(w: Dictionary, e: Dictionary, amount: float) -> float:
	var id: int = e.body.get_instance_id()
	var limit := float(w.get("base",amount))*1.8
	var used := float(w.extras.get(id,0.0))
	var pay := clampf(amount,0.0,maxf(0.0,limit-used))
	w.extras[id] = used+pay
	return pay

func direct_amount(host: String, serial: int, e: Dictionary, base: float) -> float:
	if not casts.has(serial):
		return base
	var w := wave(serial)
	var raw := base*float(w.factor)
	w.base = maxf(float(w.get("base",0.0)),raw/float(w.focus))
	var id: int = e.body.get_instance_id()
	if not casts[serial].get("_split",false):
		w.get_or_add("targets",{})[id] = clock
		# If a lateral projectile arrived first, the center only pays the difference.
		var sideways: Dictionary = w.get("routes",EMPTY_INDEX).get("side",EMPTY_INDEX)
		if sideways.has(id):
			var paid := float(sideways[id])
			sideways.erase(id)
			w.extras[id] = maxf(0.0,float(w.extras.get(id,0.0))-paid)
			return maxf(0.0,raw-paid)
		return raw
	if host in ["sk_corrosive_flask","sk_fire_oil"] and clock-float(w.get("targets",{}).get(id,-1.0))<0.35:
		return 0.0
	if int(w.copies.get(id,serial))!=serial:
		return 0.0
	w.copies[id] = serial
	return _budget(w,e,raw*.35)

func _queue_kill(host: String, serial: int, e: Dictionary, before: float, actual: float) -> void:
	if before<=0 or actual<before:
		return
	var cast: Dictionary = casts.get(serial, EMPTY_INDEX)
	if not cast.get("_events", EMPTY_INDEX).has("kill"):
		return
	var w := wave(serial)
	var tier := rank(host,"gild",serial)
	# A summoned target can start a chase without spending the cast's gild payout.
	if tier>0 and not e.get("summoned",false) and not w.root.get("paid",false) and _uid(host,"gild")==casts[serial].gild.uid:
		_pay_reward(host,tier,e,serial)
		w.root.paid = true
	if claim_kill_chain(host,serial,before,actual):
		chases.append({"host":host,"serial":serial,"due":maxf(clock,float(w.start)+.18),
			"uid":_uid(host,"kill_chain")})

func _dispatch_chases() -> void:
	for order in chases.duplicate():
		if clock<order.due:
			continue
		chases.erase(order)
		var host: String = order.host
		if not casts.has(order.serial) or _uid(host,"kill_chain")!=order.uid or not is_instance_valid(field):
			continue
		if field.get("ended") or field.get("boss_death") or not enemies.any(_living):
			continue
		if host=="magic_bolt":
			field._try_basic_bolt(order.serial)
		else:
			var rt = _runtime(host)
			if rt != null:
				var parent := {"skill_id":host,"serial":order.serial,"resonance_serial":order.serial}
				field.alchemy_system.skills._kill_repeats.append({"runtime":rt,"family_cast":parent,"kill_chain":true})

func _pay_reward(host: String, tier: int, enemy: Dictionary, serial: int) -> void:
	if enemy.get("summoned",false) or not is_instance_valid(field) or not field.has_method("add_pickup"):
		return
	if enemy.get("boss",false):
		if enemy.get("_qr_paid",false):
			return
		enemy._qr_paid = true
	var at: Vector2 = enemy.body.position
	var gather := rank(host,"gather",serial)
	var source := hero if tier==3 or gather>0 else at
	for n in int(param("gild","coins",tier)):
		field.add_pickup(source,0)
	field.add_pickup(source,1)
	if not field.pickups.is_empty():
		field.pickups.back()["_qr_reward"] = int(param("gild","xp",tier))
	if gather>0 and tier==3:
		_gather(host,128.0,true)
	trigger(host,"gild",serial)

func _boss_bonus(host: String,serial: int,e: Dictionary,raw: float) -> void:
	if not e.get("boss",false):
		return
	var w := wave(serial)
	if not w.solo or w.get("solo_paid",false):
		return
	w.solo_paid = true
	var bonus := 0.0
	var rune := ""
	for key in casts.get(serial, EMPTY_INDEX).get("_events", EMPTY_INDEX).get("solo", EMPTY_LIST):
		var tier := rank(host,key,serial)
		if tier==0 or (key=="volley" and float(w.focus)>1.0):
			continue
		var rate := param(key,"solo_ratio",tier)
		var every := int(param(key,"solo_every",tier))
		if every > 1:
			var uid := _uid(host,key)
			counts[uid] = int(counts.get(uid,0))+1
			if int(counts[uid])%every!=0:
				continue
		if rate>bonus:
			bonus = rate
			rune = key
	counts.xp = int(counts.get("xp",0))+1
	if counts.xp%3==0:
		on_xp_pickup()
	if bonus>0 and _living(e) and _derived(e,_budget(w,e,raw*bonus),false,host)>0:
		trigger(host,rune,serial)

func path_hit(host: String,serial: int,enemy: Dictionary,amount: float,kind: String) -> float:
	if not casts.has(serial) or not _living(enemy):
		return 0.0
	var before := float(enemy.hp)
	var paid := _derived(enemy,_budget(wave(serial),enemy,amount),false,host)
	if kind in ["rapid","volley","pierce","bounce","reversal","burst","split","focus_edge"]:
		_queue_kill(host,serial,enemy,before,paid)
	return paid

# Resolve the converging edge on the same tick as the main strike. Use the
# pre-focus base, never a critical, stored hit or a second native skill cast.
func _focus_edge(host: String, serial: int, primary: Dictionary, at: Vector2, raw: float, w: Dictionary) -> void:
	if not w.has("gather_radius") or w.has("gather_done"):
		return
	w.gather_done = true
	var level := rank(host,"area_up",serial)
	var amount := raw / maxf(float(w.focus),1.0) * 0.35
	var remaining := level + 1
	for other in _near(at,w.gather_radius,[primary]):
		if not trap_path_clear(at,other.body.position):
			continue
		if path_hit(host,serial,other,amount,"focus_edge")>0:
			remaining -= 1
			if remaining==0:
				break
	if remaining < level+1:
		trigger(host,"area_up",serial)

func _short_shield(host: String, rune: String, level: int) -> void:
	if not shield.is_empty() and float(shield.get("amount",0.0))>=1+level:
		return
	_finish_visuals("film")
	shield = _ticket(host,rune,2.0)
	shield.amount = 1+level
	shield.start = clock
	shield.rune = rune
	_player_fx("film",shield.uid,2.0)
	trigger(host,rune)

func _gather(host: String, reach: float, only_xp := false) -> void:
	var count := 0
	for d: Dictionary in _drops():
		if d.has("_qr_gather") or d.has("landing") or int(d.get("kind",1))==0 or not is_instance_valid(d.get("sprite")):
			continue
		if only_xp and (d.has("_qr_reward") or not d.has("motes")):
			continue
		if d.sprite.position.distance_to(hero)<=reach and field._loot_path_clear(d.sprite.position,hero):
			d._qr_gather = _uid(host,"gather")
			d._qr_host = host
			d._qr_batch = cast_sequence
			attracted.append(d)
			count+=1
	if count==0 and not only_xp and wave(cast_sequence).solo and clock>=float(cooldowns.get("gather",0)):
		cooldowns.gather = clock+4.0
		_short_shield(host,"gather",rank(host,"gather"))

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
	var w := wave(parent_serial)
	if chasing:
		child._chasing = true
		var next := wave(serial)
		next.root = w.root
		next.factor = 1.0 if ticket.get("level",0)==3 and ticket.get("step",0)==6 else .60
		paths.on_cast(self,host,serial)
	else:
		child._split = true
		child._chasing = casts.get(parent_serial,{}).get("_chasing",false)
		child._wave = w
		paths.on_cast(self,host,serial)
	trigger(host, "kill_chain" if chasing else "split", parent_serial)

func _runtime(host: String):
	if is_instance_valid(field) and field.get("alchemy_system") and field.alchemy_system.skills:
		return field.alchemy_system.skills.runtime_for(host)
	return null

func recharge_reaction(active_skills: Array, seconds: float) -> void:
	var selected := ""
	var longest := 0.0
	for id in active_skills:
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

func _refund(host: String, fraction: float, seconds := 0.0, gather_bonus := false) -> bool:
	if not is_instance_valid(field):
		return false
	var total := 0.0
	var left := 0.0
	if host=="magic_bolt":
		total = natural_cooldown(host,float(field.ORDINARY_PRESSURE.BOLT_INTERVAL))
		left = float(field.until_attack)
	else:
		var rt = _runtime(host)
		if rt!=null:
			total = float(rt.cooldown_total)
			left = float(rt.cooldown_left)
	# A qualifying pickup batch earns its own 5% once per natural cooldown.
	# Keep the ordinary movement / XP budget independent of pickup order.
	var key := "gather_"+host if gather_bonus else host
	var used := float(refunds.get(key,0.0))
	var cap := total * (0.05 if gather_bonus else 0.5)
	var amount := minf(minf(cap-used,left),total*fraction+seconds)
	if amount<=0.0 or not _cooldown_progress(host,amount):
		return false
	refunds[key] = used+amount
	return true

func on_xp_pickup() -> void:
	for host in event_hosts("xp"):
		var level := rank(host,"extract")
		if level>0 and _refund(host,param("extract","ratio",level)+(.04 if level==3 and not refunds.has("xp_"+host) else 0.0)):
			refunds["xp_"+host] = true
			trigger(host,"extract")

func on_loot_collected(drop: Dictionary) -> void:
	var host := str(drop.get("_qr_host",""))
	if drop.get("_qr_pulled",false) and drop.get("_qr_gather","") == _uid(host,"gather"):
		trigger(host,"gather")
		if drop.has("motes") and not drop.has("_qr_reward") and rank(host,"extract")>0:
			var rec: Dictionary = casts.get(drop.get("_qr_batch",-1),{})
			rec._collected = int(rec.get("_collected",0))+1
			if rec._collected==3 and _refund(host,.05,0.0,true):
				trigger(host,"extract")
	if drop.has("_qr_gather"):
		attracted.erase(drop)

func absorb_damage(amount: float, toward_source := Vector2.ZERO) -> float:
	return support.absorb_damage(self,amount,toward_source)

func on_heal(host: String, amount: float, serial := 0, base_amount := -1.0) -> float:
	if is_copy(serial) and host in ["sk_dual_chamber_needle","sk_vital_scales"]:
		return 0.0
	var restored: float = support.on_heal(self,host,amount,serial,base_amount)
	if observe_equipment and restored > 0.0 and rank(host, "heal_up", serial) > 0:
		effect_observed.emit(host, "heal_up", serial)
	return restored

func on_player_hurt(lost: float) -> void:
	support.on_player_hurt(self,lost)

func on_displace(host: String, enemy: Dictionary, distance: float, serial := 0, unused := 0.0) -> void:
	support.on_displace(self,host,enemy,distance,serial,unused)

func on_mobility(host: String, start: Vector2, serial := 0) -> void:
	support.on_mobility(self,host,start,serial)

func enemy_goal(e: Dictionary, default_goal: Vector2) -> Vector2:
	return support.enemy_goal(self,e,default_goal)

func projectile_speed_scale(at: Vector2, existing_scale := 1.0) -> float:
	return support.projectile_speed_scale(self,at,existing_scale)

func enemy_speed_scale(e: Dictionary, existing_scale := 1.0) -> float:
	return support.enemy_speed_scale(self,e,existing_scale)

func trap_radius(level: int, speed := 0) -> float:
	return 64.0 * (param("trap","radius",level,1.5) + param("shot_speed","trap_radius",speed))

func trap_placement_radius(level := 0) -> float:
	return 4.0 * 64.0 * (1.0 + stat_bonus("cast_range", level))

func trap_path_clear(from: Vector2, to: Vector2) -> bool:
	return not is_instance_valid(field) or not field.has_method("_loot_path_clear") or field._loot_path_clear(from, to)

func trap_origin(host: String, serial: int, seal: Vector2, victim: Vector2) -> Vector2:
	# Keep the short-range snap on the seal. A distant activation sends the original spell to its target.
	if host in ["sk_thunder_salt", "sk_frost_powder", "sk_rift_wedge"] or rank(host, "focus", serial) > 0:
		return victim
	return seal if seal.distance_squared_to(victim) <= 32.0 * 32.0 else victim

func can_place_trap(host: String, single := false) -> bool:
	var level := rank(host,"trap")
	if level<=0:
		return true
	var own := traps.filter(func(t): return t.uid==_uid(host,"trap"))
	# Natural casts need room for the whole split group. A queued copy or chase adds one seal.
	var group_size := 1 + split_count(host,0)
	return own.size() + (1 if single else group_size) <= maxi(int(param("trap","count",level)), group_size)

func place_trap(host: String, at: Vector2, release: Callable, serial := 0) -> bool:
	if rank(host,"trap")==0:
		return false
	var uid := _uid(host,"trap")
	var radius := trap_radius(rank(host, "trap", serial), rank(host, "shot_speed", serial))
	if hero.distance_to(at) > trap_placement_radius() + 0.01:
		trigger(host, "cast_range", serial)
	var marker := _show_fx("trap", uid, at, at, TRAP_LIFETIME, {"radius":radius})
	var group := int(wave(serial).serial)
	traps.append({"host":host,"uid":uid,"pos":at,"end":clock+TRAP_LIFETIME,"release":release,
		"marker":marker,"group":group,"serial":serial,"armed":-1.0,"radius":radius,
		"ready":float(wave(serial).start)+(.18 if split_count(host,serial)>0 and not casts.get(serial,{}).get("_chasing",false) else 0.0)})
	return true

func _remove_trap(trap: Dictionary) -> void:
	if not trap.marker.is_empty():
		trap.marker.finished = true
	traps.erase(trap)

func _tick_traps() -> void:
	for t in traps.duplicate():
		if float(t.end)<=clock or not t.release.is_valid():
			_remove_trap(t)
			continue
		if clock<t.ready:
			continue
		var linked_trap: bool = t.armed>=0.0
		if linked_trap and clock<t.armed:
			continue
		var near := _near(t.pos, 256.0 if linked_trap else float(t.radius))
		var victim := {}
		for candidate in near:
			if t.host == "sk_frost_powder" and support.immune(candidate) and not support.targets_immune(self, t.host):
				continue
			if trap_path_clear(t.pos, candidate.body.position):
				victim = candidate
				break
		if victim.is_empty():
			if linked_trap:
				t.armed = -1.0
			continue
		_remove_trap(t)
		if not linked_trap:
			if t.pos.distance_to(victim.body.position) > trap_radius(rank(t.host, "trap", t.serial)):
				trigger(t.host, "shot_speed", t.serial)
			var delay := .12
			var other := {}
			var nearest := 128.0
			for sibling in traps:
				if sibling.uid!=t.uid or sibling.armed>=0 or not trap_path_clear(t.pos, sibling.pos):
					continue
				if sibling.group==t.group:
					sibling.armed = clock+delay
					delay+=.12
				elif rank(t.host,"trap")==3 and t.pos.distance_to(sibling.pos)<=nearest:
					other = sibling
					nearest = t.pos.distance_to(sibling.pos)
			if not other.is_empty():
				other.armed = clock+delay
		var center := trap_origin(t.host, t.serial, t.pos, victim.body.position)
		_show_fx("trap_fire", t.uid, t.pos, center, 0.30)
		support.pull(self, t.host, t.serial, center)
		t.release.call(victim)
		trigger(t.host,"trap")

# A dry streak belongs to these two equipped instances, not the whole player.
func _streak_key(host: String, serial: int) -> String:
	var snapshot_cast: Dictionary = casts.get(serial,EMPTY_INDEX)
	var chance := str(snapshot_cast.get("crit_chance",EMPTY_INDEX).get("uid",""))
	var damage := str(snapshot_cast.get("crit_damage",EMPTY_INDEX).get("uid",""))
	if chance.is_empty() or damage.is_empty() or _uid(host,"crit_chance")!=chance or _uid(host,"crit_damage")!=damage:
		return ""
	return "crit/"+chance+"/"+damage

func guaranteed_critical(host: String, serial: int) -> bool:
	return int(counts.get(_streak_key(host,serial),0))>=3

func _record_critical(host: String,serial: int,critical: bool,w: Dictionary) -> void:
	if not w.has("opening_crit"):
		w.opening_crit = critical and rank(host,"crit_chance",serial)>0
	if rank(host,"crit_chance",serial)+rank(host,"crit_damage",serial)==0:
		return
	var key := _streak_key(host,serial)
	if not key.is_empty():
		counts[key] = 0 if critical else mini(3,1+int(counts.get(key,0)))
	if critical:
		trigger(host,"crit_chance",serial)
		trigger(host,"crit_damage",serial)

func before_hit(host: String, e: Dictionary, raw: float, serial := 0) -> float:
	if is_copy(serial) or not _living(e):
		return raw
	raw = support.before_hit(self,host,serial,e,raw)
	var cast: Dictionary = casts.get(serial, EMPTY_INDEX)
	if serial > 0 and not cast.get("_events", EMPTY_INDEX).has("before_hit"):
		return raw
	if serial>0 and rank(host,"damage_up",serial)>0 and rank(host,"pull",serial)>0:
		var pulled: Dictionary = wave(serial).get("pulled_ids",{})
		if pulled.erase(e.body.get_instance_id()):
			raw *= 1.30
	var level := rank(host,"reserve_damage",serial)
	if level == 0 or raw <= 0:
		return raw
	var owner := str(cast.get("_owner",host))
	var uid := _uid(owner,"reserve_damage")
	if uid.is_empty():
		return raw
	if serial>0 and cast.get("reserve_damage", EMPTY_INDEX).get("uid","")!=uid:
		return raw
	var w: Dictionary = reserve_batches.get_or_add(uid,{}) if serial == 0 else wave(serial)
	var saved := 0.0
	if not w.get("consumed",false):
		saved = float(stored_damage.get(uid,0.0))
		if rank(host,"rapid",serial)>0 and not w.get("rapid_retry",false) and not counts.has("retry"+uid):
			w.rapid_reserve = saved
			saved = 0.0
	reserved_hits[e.body.get_instance_id()] = {"uid":uid,"raw":raw,"bonus":saved,"wave":w}
	return raw+saved

func after_hit(host: String,e: Dictionary,hp_before: float,effective: float,actual: float,serial := 0,raw := -1.0,critical := false,step := 0) -> void:
	if not is_instance_valid(e.get("body")):
		return
	var id: int = e.body.get_instance_id()
	var hit: Dictionary = reserved_hits.get(id,EMPTY_INDEX)
	reserved_hits.erase(id)
	if actual<=0:
		return
	if observe_equipment and rank(host, "damage_up", serial) > 0:
		effect_observed.emit(host, "damage_up", serial)
	var at: Vector2 = e.body.position
	var w := wave(serial)
	if raw<0.0:
		raw = effective
	if not w.has("base"):
		w.base = raw/maxf(1.0,float(w.focus))
	var copy := is_copy(serial)
	if not copy:
		_record_critical(host,serial,critical,w)
	if not copy and not hit.is_empty() and rank(host,"reserve_damage",serial)>0:
		var batch: Dictionary = hit.wave
		batch.consumed = true
		var loss := minf(hp_before,effective*float(hit.raw)/maxf(.001,float(hit.raw)+float(hit.bonus)))
		if float(hit.bonus)>0:
			counts.erase("retry"+str(hit.uid))
			trigger(host,"reserve_damage",serial)
			_show_fx("reserve_hit",hit.uid,at,at,.28)
		batch.highest = maxf(float(batch.get("highest",0.0)),loss)
		if serial>=int(counts.get("latest"+str(hit.uid),0)):
			counts["latest"+str(hit.uid)] = serial
			stored_damage[hit.uid] = float(batch.highest)*param("reserve_damage","ratio",rank(host,"reserve_damage",serial))
	if e.get("boss",false) and rank(host,"gild",serial)>int(e.get("_qr_gild",{}).get("tier",0)):
		e._qr_gild = {"host":host,"tier":rank(host,"gild",serial),"uid":_uid(host,"gild")}
	_queue_kill(host,serial,e,hp_before,actual)
	if not copy:
		if hp_before>0 and actual>=hp_before and effective>hp_before and not overflow.is_empty() and not overflow.has("saved"):
			var candidate := {"at":at,"source":e,"excess":effective-hp_before,"own":host==overflow.host}
			if surplus.is_empty() or (candidate.own and not surplus.own) or (candidate.own==surplus.own and candidate.excess>surplus.excess):
				surplus = candidate
		elif overflow.has("saved") and clock<overflow.end and _living(e):
			_transfer(e,float(overflow.saved),hero)
			overflow.clear()
		if not linked.is_empty() and clock<float(linked.end) and e in linked.ends:
			if linked.ends.size()==1:
				if clock>=float(linked.get("next",0.0)):
					linked.next = clock+1.0
					_short_shield(linked.host,"link",linked.level)
			else:
				var key := "%s/%d/%d"%[host,serial,Engine.get_physics_frames()]
				if not queued_links.has(key):
					queued_links[key] = {"link":linked.duplicate(false),"events":{},"highest":0.0}
				var batch: Dictionary = queued_links[key]
				batch.events[id] = actual
				if actual>batch.highest:
					batch.highest = actual
					batch.from = at
					batch.source = e
		support.on_hit(self,host,serial,e,actual)
		_boss_bonus(host,serial,e,raw)
	# Each chase owns a new wave. Split copies still share the parent's edge.
	if not casts.get(serial,EMPTY_INDEX).get("_split",false):
		_focus_edge(host,serial,e,at,raw,w)
	paths.on_hit(self,host,serial,e,raw,actual,step)

func _transfer(target: Dictionary, amount: float, source: Vector2) -> void:
	var to: Vector2 = target.body.position
	if _derived(target,amount,true,overflow.host)>0:
		trigger(overflow.host,"overflow")
		_show_fx("overflow",overflow.uid,source,to,.30,{"target_body":target.body} if _living(target) else {})

func _flush_overflow() -> void:
	var event := surplus
	surplus = {}
	if event.is_empty() or overflow.is_empty() or overflow.has("saved"):
		return
	var targets := []
	if not linked.is_empty() and event.source in linked.ends:
		targets = linked.ends.filter(_living)
		targets.sort_custom(func(a,b): return a.hp>b.hp)
	if targets.is_empty():
		targets = _near(event.at,320.0,[event.source]).filter(func(v): return field._loot_path_clear(event.at,v.body.position))
	var amount: float = float(event.excess)*param("overflow","ratio",int(overflow.level))
	if targets.is_empty():
		overflow.saved = amount
		overflow.end = clock+3.0
		return
	var total := mini(targets.size(),2 if overflow.level==3 else 1)
	for i in total:
		_transfer(targets[i],amount/total,event.at)
	overflow.clear()

func _derived(e: Dictionary, amount: float, settled := false, host := "") -> float:
	if not _living(e) or amount<=0 or not is_instance_valid(field):
		return 0
	e._qr_side = true
	e._qr_source = host
	if settled:
		e._qr_settled = true
	var actual := float(field.damage_enemy(e,amount))
	e.erase("_qr_side")
	e.erase("_qr_source")
	e.erase("_qr_settled")
	return actual

func _sync_link_visual() -> void:
	if linked.is_empty():
		return
	var ends: Array = linked.ends.filter(_living)
	if ends.is_empty():
		_finish_visuals("link",linked.uid)
		return
	if ends.size()==int(linked.get("drawn",0)):
		return
	_finish_visuals("link",linked.uid)
	linked.drawn = ends.size()
	if linked.ends.size()==1 and is_instance_valid(field) and is_instance_valid(field.player):
		ends.append({"body":field.player})
	for i in ends.size()-1:
		var a = ends[i].body
		var b = ends[i+1].body
		_show_fx("link",linked.uid,a.position,b.position,float(linked.end)-clock,{"source_body":a,"target_body":b})

func _flush_links() -> void:
	for batch in queued_links.values():
		if batch.events.is_empty() or _uid(batch.link.host,"link")!=batch.link.uid:
			continue
		var shape: Dictionary = batch.link
		if batch.events.size()==shape.ends.size():
			var center := Vector2.ZERO
			for endpoint in shape.ends:
				if is_instance_valid(endpoint.get("body")):
					center+=Vector2(endpoint.body.position)/shape.ends.size()
			for endpoint in shape.ends:
				if is_instance_valid(endpoint.get("body")):
					_show_fx("link_hit",shape.uid,center,endpoint.body.position,.24,{"midpoint":true})
			continue
		for target in shape.ends:
			if _living(target) and not batch.events.has(target.body.get_instance_id()):
				var dealt: float = float(batch.highest)*param("link","ratio",int(shape.level))
				var destination: Vector2 = target.body.position
				if _derived(target,dealt,true,shape.host)>0 and _uid(shape.host,"link")==shape.uid:
					trigger(shape.host,"link")
					var anchors := {}
					if _living(batch.source):
						anchors.source_body = batch.source.body
					if _living(target):
						anchors.target_body = target.body
					_show_fx("link_hit", shape.uid, batch.from, destination, 0.24, anchors)
	queued_links.clear()

func _pull_drops(delta: float) -> void:
	for drop in attracted.duplicate():
		if not is_instance_valid(drop.get("sprite")) or drop.sprite.is_queued_for_deletion():
			attracted.erase(drop)
		elif field._loot_path_clear(drop.sprite.position,hero):
			var before: Vector2 = drop.sprite.position
			drop.sprite.position = before.move_toward(hero,delta * param("gather","speed",rank(drop._qr_host,"gather"),448.0))
			if not before.is_equal_approx(drop.sprite.position):
				drop._qr_pulled = true

func tick(delta: float, player_pos: Vector2, visible_enemies: Array) -> void:
	clock += delta
	hero = player_pos
	enemies = visible_enemies
	_resume_status_visuals()
	paths.tick(self,delta)
	support.tick(self,delta)
	if not chases.is_empty():
		_dispatch_chases()
	if not surplus.is_empty():
		_flush_overflow()
	for effect in [shield,slowed,linked,overflow]:
		if not effect.is_empty() and float(effect.get("end",0.0))<=clock:
			effect.clear()
	if not shadows.is_empty():
		for id in shadows.keys():
			if float(shadows[id].end)<=clock:
				shadows.erase(id)
	if not queued_links.is_empty():
		_flush_links()
	if not traps.is_empty():
		_tick_traps()
	if not attracted.is_empty():
		_pull_drops(delta)
	_sync_link_visual()
	_advance_visuals()
	if not is_instance_valid(field) or not is_instance_valid(field.player):
		return
	var player = field.player
	if not player.walked_this_frame or player.forced_motion or player.locked:
		return
	var distance: float = Vector2(player.walk_from).distance_to(hero)
	for host in event_hosts("walk"):
		var level := rank(host,"stride")
		if level==0:
			continue
		var restore_seconds: float = distance / 64.0 * param("stride","seconds",level)
		var previous := float(refunds.get(host,0.0))
		if not _refund(host,0.0,restore_seconds):
			continue
		trigger(host,"stride")
		if field.get("quality_battle")!=null and host!="magic_bolt":
			# Resonance is accounted separately from the two rune refunds.
			var bonus: float = (field.quality_battle.effects.cooldown_factor(host)-1.0)*(float(refunds[host])-previous)
			var rt = _runtime(host)
			if bonus>0.0 and rt!=null:
				var before := float(rt.cooldown_left)
				_cooldown_progress(host,bonus)
				field.quality_battle.effects.cooldown_receipt(host,before,rt.cooldown_left,0.0,"急流步进提前秒")

func snapshot() -> Dictionary:
	var data := super.snapshot()
	data.combat = {"clock":clock,"refunds":refunds.duplicate(),"counts":counts.duplicate(),"shield":shield.duplicate(true),"cooldowns":cooldowns.duplicate(true),
		"healing":healing.duplicate(true),"overflow":overflow.duplicate(true),"slowed":slowed.duplicate(true),
		"stored":stored_damage.duplicate(true),"quick":previous_cast.duplicate(true),"serial":cast_sequence,
		"trap_rng":str(trap_rng.state)}
	return data

func restore(data: Dictionary) -> void:
	_clear_encounter_effects()
	super.restore(data)
	var combat: Dictionary = data.get("combat",{})
	clock = float(combat.get("clock",0.0))
	refunds = combat.get("refunds",{}).duplicate()
	counts = combat.get("counts",{}).duplicate()
	shield = combat.get("shield",{}).duplicate(true)
	healing = combat.get("healing",{}).duplicate(true)
	slowed = combat.get("slowed",{}).duplicate(true)
	overflow = combat.get("overflow",{}).duplicate(true)
	cooldowns = combat.get("cooldowns",{}).duplicate(true)
	stored_damage = combat.get("stored",{}).duplicate(true)
	previous_cast = combat.get("quick",{}).duplicate(true)
	cast_sequence = int(combat.get("serial",0))
	if combat.has("trap_rng"):
		trap_rng.state = int(combat.trap_rng)
	# A rune moved to the reserve on load cannot retain a live shield or charge.
	for uid in reserve_ids():
		_on_detach(uid)
	resume_visuals = not shield.is_empty() or not slowed.is_empty()
