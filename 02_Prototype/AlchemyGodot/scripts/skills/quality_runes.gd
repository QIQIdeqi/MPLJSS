extends "res://scripts/skills/quality_rune_inventory.gd"

# A visual observer must not consume the once-per-wave activity ledger.
signal effect_observed(host: String, rune: String, serial: int)
var observe_equipment := false

func trigger(host: String, rune: String, serial := 0) -> void:
	super.trigger(host, rune, serial)
	if (observe_equipment or rune == "burst") and rank(host, rune, serial) > 0:
		effect_observed.emit(host, rune, serial)

var paths := preload("res://scripts/skills/rune_paths.gd").new()
var support := preload("res://scripts/skills/rune_support.gd").new()
var chases: Array[Dictionary] = []
var counts := {}
var refunds := {}

var field
var fire_lock: Dictionary = {}
var clock := 0.0
var hero := Vector2.ZERO
var enemies: Array = []
var link_guard := {}
var healing := {}
var linked := {}
var shadows := {}
var cooldowns := {}
var previous_cast := {}
var flights: Array = []
var queued_links: Dictionary = {}
## Presentation handles live only in this encounter. Combat tickets remain serializable.
var live_visuals: Array[Dictionary] = []
var resume_visuals := false

func setup(owner_field) -> void:
	if is_instance_valid(field) and field != owner_field:
		_clear_encounter_effects()
	field = owner_field

func _on_detach(uid: String) -> void:
	paths.detach(self,uid)
	support.detach(self,uid)
	counts.erase(uid)
	for key in counts.keys():
		if str(key).begins_with("crit/") and uid in str(key).split("/"):
			counts.erase(key)
	_finish_visuals("", uid)
	for effect in [link_guard, linked]:
		if effect.get("uid","") == uid:
			effect.clear()
	healing.erase(uid)
	previous_cast.erase(uid)
	for key in shadows.keys():
		if shadows[key].uid == uid:
			shadows.erase(key)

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

func follow_radius_factor(_host: String) -> float:
	return 1.0

func _ticket(host: String,rune: String, duration := 0.0) -> Dictionary:
	return {"uid":_uid(host,rune),"host":host,"level":rank(host,rune),"end":clock+duration}

func _show_fx(event: String, uid: String, start: Vector2, target: Vector2,
		duration: float, anchors: Dictionary = {}, watched: Array = []) -> Dictionary:
	if not is_instance_valid(field) or not field.has_method("play_skill_fx") or duration <= 0:
		return {}
	# Brief co-located hit accents share a flash, independently of how many hits are paid.
	if not anchors.get("midpoint",false) and event in ["link_hit", "link_guard_hit", "store_heal"]:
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
	fire_lock = {}
	clear_visuals()
	paths.clear(self)
	support.clear(self)
	chases.clear()
	counts.clear()
	refunds.clear()
	for flight in flights:
		if flight.has("visual"):
			flight.visual.finished = true
	flights.clear()
	for e in enemies:
		e.erase("_qr_pin_until")
	enemies = []
	for table in [link_guard, healing, linked, shadows, cooldowns, previous_cast, queued_links, casts]:
		table.clear()

## The practice stage clears actors' movement and skill cooldowns in the same reset.
## Keep equipment, rewards and the current reaction accounting intact.
func reset_practice_effects() -> void:
	_clear_encounter_effects()

func _resume_status_visuals() -> void:
	if not resume_visuals:
		return
	resume_visuals = false
	if not link_guard.is_empty() and link_guard.end > clock:
		_player_fx("link_guard", link_guard.uid, link_guard.end - clock)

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
			"retort":
				support.on_cast(self, host)
			"link":
				var near := _near(hero,320)
				if (near.size()>=2 or (w.solo and not near.is_empty())) and _claim_shared(linked,id,host,5):
					_finish_visuals(id)
					linked = _ticket(host,id,4)
					linked.start = clock
					linked.ends = near.slice(0,int(param(id,"count",tier)))
					_sync_link_visual()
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
		record._wave = {"start":clock,"factor":1.0,
			"solo":alive == 1 and solo,"extras":{},"copies":{},"serial":serial}
	return record._wave

func is_copy(serial: int) -> bool:
	var record: Dictionary = casts.get(serial,EMPTY_INDEX)
	return record.get("_split",false) or record.get("_chasing",false)

func split_count(host: String, serial: int) -> int:
	if CHART.base_id(host) in ["sk_mica_armor","sk_renewal_flask","sk_feather_draught"]:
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
	w.base = maxf(float(w.get("base",0.0)),raw)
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
	if CHART.base_id(host) == "sk_corrosive_flask" and clock-float(w.get("targets",{}).get(id,-1.0))<0.35:
		return 0.0
	if int(w.copies.get(id,serial))!=serial:
		return 0.0
	w.copies[id] = serial
	return _budget(w,e,raw*.35)

func _queue_kill(host: String, serial: int, before: float, actual: float) -> void:
	if before<=0 or actual<before:
		return
	var cast: Dictionary = casts.get(serial, EMPTY_INDEX)
	if not cast.get("_events", EMPTY_INDEX).has("kill"):
		return
	var w := wave(serial)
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

func _boss_bonus(host: String,serial: int,e: Dictionary,raw: float) -> void:
	if not e.get("boss",false):
		return
	var w := wave(serial)
	if not w.solo or w.get("solo_paid",false):
		return
	w.solo_paid = true
	var bonus := 0.0
	var applied: Array[String] = []
	for key in casts.get(serial, EMPTY_INDEX).get("_events", EMPTY_INDEX).get("solo", EMPTY_LIST):
		var tier := rank(host,key,serial)
		if tier==0:
			continue
		var rate := param(key,"solo_ratio",tier)
		var every := int(param(key,"solo_every",tier))
		if every > 1:
			var uid := _uid(host,key)
			counts[uid] = int(counts.get(uid,0))+1
			if int(counts[uid])%every!=0:
				continue
		if rate > 0.0:
			bonus += rate
			applied.append(key)
	counts.xp = int(counts.get("xp",0))+1
	if counts.xp%3==0:
		on_xp_pickup()
	# Multiple solo conversions share a single hit and the normal extra-damage budget.
	if bonus <= 0.0 or not _living(e):
		return
	var at: Vector2 = e.body.position
	if _derived(e, _budget(w, e, raw * bonus), false, host) <= 0.0:
		return
	for rune in applied:
		trigger(host, rune, serial)
	if applied.size() > 1:
		_show_fx("path_impact", _uid(host, applied[0]), hero, at, 0.2, {"host":host})

func path_hit(host: String,serial: int,enemy: Dictionary,amount: float,kind: String) -> float:
	if not casts.has(serial) or not _living(enemy):
		return 0.0
	var before := float(enemy.hp)
	var paid := _derived(enemy,_budget(wave(serial),enemy,amount),false,host)
	if kind in ["rapid","volley","pierce","bounce","reversal","burst","split"]:
		_queue_kill(host,serial,before,paid)
	return paid

func _grant_link_guard(host: String, level: int) -> void:
	if float(link_guard.get("end", 0.0)) > clock and link_guard.amount >= 1 + level:
		return
	link_guard = _ticket(host, "link", 2.0)
	link_guard.amount = 1 + level
	_finish_visuals("link_guard")
	_player_fx("link_guard", link_guard.uid, 2.0)
	trigger(host, "link")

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

func _refund(host: String, fraction: float, seconds := 0.0) -> bool:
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
	var used := float(refunds.get(host,0.0))
	var cap := total * 0.5
	var amount := minf(minf(cap-used,left),total*fraction+seconds)
	if amount<=0.0 or not _cooldown_progress(host,amount):
		return false
	refunds[host] = used+amount
	return true

func on_xp_pickup() -> void:
	for host in event_hosts("xp"):
		var level := rank(host,"extract")
		if level>0 and _refund(host,param("extract","ratio",level)+(.04 if level==3 and not refunds.has("xp_"+host) else 0.0)):
			refunds["xp_"+host] = true
			trigger(host,"extract")

func absorb_damage(amount: float, toward_source := Vector2.ZERO) -> float:
	if amount <= 0.0 or link_guard.is_empty() or link_guard.end <= clock:
		return amount
	var used := minf(amount, link_guard.amount)
	link_guard.amount -= used
	_player_fx("link_guard_hit", link_guard.uid, 0.24, {"direction":toward_source.normalized()})
	if link_guard.amount <= 0.0:
		link_guard.clear()
		_finish_visuals("link_guard")
	return amount - used

func on_heal(host: String, amount: float, serial := 0, base_amount := -1.0) -> float:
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
	return raw

func after_hit(host: String,e: Dictionary,hp_before: float,effective: float,actual: float,serial := 0,raw := -1.0,critical := false,step := 0) -> void:
	if not is_instance_valid(e.get("body")):
		return
	var id: int = e.body.get_instance_id()
	if actual<=0:
		return
	if observe_equipment and rank(host, "damage_up", serial) > 0:
		effect_observed.emit(host, "damage_up", serial)
	var at: Vector2 = e.body.position
	var w := wave(serial)
	if raw<0.0:
		raw = effective
	if not w.has("base"):
		w.base = raw
	var copy := is_copy(serial)
	if not copy:
		_record_critical(host,serial,critical,w)
	_queue_kill(host,serial,hp_before,actual)
	if not copy:
		if not linked.is_empty() and clock<float(linked.end) and e in linked.ends:
			if linked.ends.size()==1:
				if clock>=float(linked.get("next",0.0)):
					linked.next = clock+1.0
					_grant_link_guard(linked.host, linked.level)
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
	paths.on_hit(self,host,serial,e,raw,actual,step)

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

func tick(delta: float, player_pos: Vector2, visible_enemies: Array) -> void:
	clock += delta
	hero = player_pos
	enemies = visible_enemies
	_resume_status_visuals()
	paths.tick(self,delta)
	support.tick(self,delta)
	if not chases.is_empty():
		_dispatch_chases()
	for effect in [link_guard, linked]:
		if not effect.is_empty() and float(effect.end) <= clock:
			effect.clear()
	if not shadows.is_empty():
		for id in shadows.keys():
			if float(shadows[id].end)<=clock:
				shadows.erase(id)
	if not queued_links.is_empty():
		_flush_links()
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
	data.combat = {"clock":clock,"refunds":refunds.duplicate(),"counts":counts.duplicate(),"link_guard":link_guard.duplicate(true),
		"cooldowns":cooldowns.duplicate(true),"healing":healing.duplicate(true),"quick":previous_cast.duplicate(true),"serial":cast_sequence}
	return data

func restore(data: Dictionary) -> void:
	_clear_encounter_effects()
	super.restore(data)
	var combat: Dictionary = data.get("combat",{})
	clock = float(combat.get("clock",0.0))
	refunds = combat.get("refunds",{}).duplicate()
	counts = combat.get("counts",{}).duplicate()
	# Older saves kept the solo link guard among other short-lived barriers.
	var old: Dictionary = combat.get("shield", {})
	if old.get("rune", "") != "link":
		old = combat.get("bonus_shields", {}).get("link", {})
	link_guard = combat.get("link_guard", old).duplicate(true)
	if not link_guard.is_empty():
		var bound := _uid(str(link_guard.get("host", "")), "link")
		if bound.is_empty() or bound != link_guard.get("uid") or float(link_guard.get("end", 0.0)) <= clock:
			link_guard.clear()
	healing = combat.get("healing",{}).duplicate(true)
	cooldowns = combat.get("cooldowns",{}).duplicate(true)
	# Old pickup refunds and delayed damage retries must not travel with converted sockets.
	for key in refunds.keys():
		if str(key).begins_with("gather_"):
			refunds.erase(key)
	for key in counts.keys():
		if str(key).begins_with("retry") or str(key).begins_with("latest"):
			counts.erase(key)
	for key in RETIRED_RUNES:
		cooldowns.erase(key)
	previous_cast = combat.get("quick",{}).duplicate(true)
	cast_sequence = int(combat.get("serial",0))
	# A rune moved to the reserve on load cannot retain a live shield or charge.
	for uid in reserve_ids():
		_on_detach(uid)
	resume_visuals = not link_guard.is_empty()
