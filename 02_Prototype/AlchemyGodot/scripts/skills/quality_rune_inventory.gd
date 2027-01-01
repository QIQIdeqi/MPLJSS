extends "res://scripts/skills/quality_rune_catalog.gd"

signal changed

const SAVE_VERSION := 7
# Old keys only exist at the save boundary. Prefer related effects, then
# use a legal alternative when the owner's other sockets already use it.
const RETIRED_RUNES := {
	"trail":"crit_chance", "focus":"crit_chance", "imbue":"crit_chance",
	"gather":"extract", "gild":"kill_chain", "film":"retort",
	"slowfield":"control_time", "reserve_damage":"damage_up",
	"overflow":"link", "trap":"pull",
}

var introductory := false
var hosts: Array = ["magic_bolt"]
var instances: Dictionary = {}
var slots: Dictionary = {}
var next_item := 1
var queue: Array = []
var receipts: Dictionary = {}
var refresh_left := 0
var specialization := ""
var specialization_weight := 1.0
var random := RandomNumberGenerator.new()
var marks: Dictionary = {}
var spent: Dictionary = {}
var cast_sequence := 0
var casts: Dictionary = {}
var borrowed_owner := ""
var borrowed_skill := ""

var talent_ranks: Dictionary = {}
var talent_configured := false
var _deferred_level_two := {}
var ten_bolt_slots := true
var fixed_rune := ""
var furnace_pending := false
var sealed_type := ""
var refined := false
var reforged := false
var reforge_cache := {}
var reforge_inputs: Array = []
var draft_count := 0
var partner_seen := false
var partner_misses := 0
var priority_misses := 0
var latest_host := ""

# Compiled only at loadout changes. Keep live UIDs here, levels in instances,
# and a frozen per-cast rank so in-flight shots cannot inherit an upgrade.
var _equipped := {}
var _bound_events := {}
var _event_hosts := {}
var _needs_bind := true
# This index also includes unsocketed and temporarily incompatible items.
# Keep references to the live records so upgrades do not require a rescan.
var _items_by_rune := {}
var _indexed_item_count := -1

func _init() -> void:
	slots["magic_bolt"] = _empty_slots("magic_bolt")
	changed.connect(_invalidate_bindings)

func _invalidate_bindings() -> void:
	_needs_bind = true

func _bind_loadout() -> void:
	_equipped.clear()
	_bound_events.clear()
	_event_hosts.clear()
	for owner in hosts:
		var gear := {}
		for uid in slots.get(owner, EMPTY_LIST):
			if instances.has(uid):
				gear[instances[uid].rune] = uid
		_equipped[owner] = gear
		_bound_events[owner] = TABLE.bind_events(gear)
	if _equipped.has(borrowed_owner) and not borrowed_skill.is_empty():
		var usable := {}
		var source: Dictionary = _equipped[borrowed_owner]
		for id in source:
			if supports(borrowed_skill, id):
				usable[id] = source[id]
		_equipped[borrowed_skill] = usable
		_bound_events[borrowed_skill] = TABLE.bind_events(usable)
	for host in combat_hosts():
		for event in _bound_events.get(host, EMPTY_INDEX):
			_event_hosts.get_or_add(event, []).append(host)
	_needs_bind = false

func event_hosts(event: String) -> Array:
	if _needs_bind:
		_bind_loadout()
	return _event_hosts.get(event, EMPTY_LIST)

func configure_talents(ranks: Dictionary, _empty_loadout: bool, fixed: String, furnace: bool) -> void:
	if talent_configured:
		return
	talent_configured = true
	talent_ranks = ranks.duplicate()
	refresh_left = clampi(int(ranks.get("c1",0)),0,3)
	fixed_rune = fixed if has_talent("w7") and fixed in ALL_RUNES else ""
	furnace_pending = furnace and has_talent("w5")
	specialization = ""
	specialization_weight = 1.0

func suspend_talents(actor_level: int) -> void:
	# Already rolled offers, owned runes and pity are independent of talent availability.
	talent_ranks = {}
	refresh_left = 0
	sealed_type = ""
	furnace_pending = false
	fixed_rune = ""
	specialization = ""
	specialization_weight = 1.0
	reforge_inputs.clear()
	for pending in queue:
		pending.fixed = ""
		pending.furnace = ""
	# A legacy C2 opening offer is earned at level two with talents off.
	# Save it in the original queue format, preserving any choices already rolled.
	if actor_level == 1:
		for i in queue.size():
			if reward_level(queue[i].id) == 2:
				_deferred_level_two = queue.pop_at(i)
				break

func has_talent(id: String) -> bool:
	return int(talent_ranks.get(id,0)) > 0

func _empty_slots(host: String) -> Array:
	var empty := []
	empty.resize(socket_count(host, ten_bolt_slots))
	empty.fill("")
	return empty

func set_hosts(ids: Array) -> void:
	hosts.clear()
	for id in ids:
		var host := str(id)
		if hosts.size() < 5 and host not in hosts and CHART.known(host):
			hosts.append(host)
	ten_bolt_slots = hosts.is_empty()
	if ten_bolt_slots:
		hosts.append("magic_bolt")
	if latest_host not in hosts:
		latest_host = ""
	for previous in slots.keys():
		if previous not in hosts:
			for index in slots[previous].size():
				if not str(slots[previous][index]).is_empty():
					_unbind(previous,index)
			slots.erase(previous)
	for host in hosts:
		if not slots.has(host):
			slots[host] = _empty_slots(host)
	_invalidate_bindings()

func set_borrowed_host(owner: String, guest: String) -> void:
	borrowed_owner = owner if not guest.is_empty() else ""
	borrowed_skill = guest
	_invalidate_bindings()

func combat_hosts() -> Array:
	if borrowed_skill.is_empty():
		return hosts
	var result := hosts.duplicate()
	var index := result.find(borrowed_owner)
	if index >= 0:
		result[index] = borrowed_skill
	return result

# The marker belongs to the current battle, while ranks belong to each
# equipped host. A catalyst guest can borrow only its compatible sockets.
func tracking_enabled() -> bool:
	for host: String in combat_hosts():
		if CHART.action_id(host)=="sk_fireball" and rank(host,"tracking")>0:
			return true
	return false

func _uid(host: String, rune: String) -> String:
	if _needs_bind:
		_bind_loadout()
	return _equipped.get(host, EMPTY_INDEX).get(rune, "")

func rank(host: String, rune: String, serial := 0) -> int:
	if serial > 0:
		var snapshot_cast: Dictionary = casts.get(serial, EMPTY_INDEX)
		if snapshot_cast.get("_host","") != host:
			return 0
		var rec: Dictionary = snapshot_cast.get(rune, EMPTY_INDEX)
		return int(rec.get("level",0))
	var uid := _uid(host, rune)
	return 0 if uid.is_empty() else int(instances[uid].level)

func start_serial(host: String) -> int:
	if _needs_bind:
		_bind_loadout()
	cast_sequence += 1
	var owner := borrowed_owner if host == borrowed_skill and not borrowed_skill.is_empty() else host
	var data := {"_host":host, "_owner":owner, "_events":_bound_events.get(host, EMPTY_INDEX)}
	var gear: Dictionary = _equipped.get(host, EMPTY_INDEX)
	for id in gear:
		var uid: String = gear[id]
		data[id] = {"uid":uid, "level":instances[uid].level}
	casts[cast_sequence] = data
	casts.erase(cast_sequence - 512)
	return cast_sequence

func trigger(host: String, rune: String, serial := 0) -> void:
	if host == "magic_bolt":
		return
	var cast: Dictionary = casts.get(serial, EMPTY_INDEX) if serial > 0 else EMPTY_INDEX
	var owner := str(cast.get("_owner",host)) if serial>0 else (borrowed_owner if host==borrowed_skill else host)
	var uid := _uid(owner,rune)
	if uid.is_empty() or spent.has(uid):
		return
	if serial<=0 and rank(host,rune)<=0:
		return
	if serial > 0:
		if cast.get("_host","") != host:
			return
		var snap: Dictionary = cast.get(rune,EMPTY_INDEX)
		if uid != snap.get("uid",""):
			return
	spent[uid] = true
	marks[uid] = {"host":owner}

func clear_activity() -> void:
	marks.clear()
	spent.clear()

func _legal_slots(host: String, rune: String) -> Array:
	if host not in hosts:
		return []
	return _supported_slots(host,rune)

func _supported_slots(host: String, rune: String) -> Array:
	return supported_slots(host,rune,ten_bolt_slots)

func is_maxed(rune: String) -> bool:
	if _indexed_item_count != instances.size():
		_items_by_rune.clear()
		for uid in instances:
			var item: Dictionary = instances[uid]
			_items_by_rune.get_or_add(item.rune, []).append(item)
		_indexed_item_count = instances.size()
	for item: Dictionary in _items_by_rune.get(rune, EMPTY_LIST):
		if int(item.level) >= 3:
			return true
	return false

func targets(rune: String) -> Array:
	var actions := []
	if is_maxed(rune):
		return actions
	for host in hosts:
		if not supports(_effective_host(host),rune):
			continue
		var places := _legal_slots(host,rune)
		if places.is_empty():
			continue
		var same := _uid(host,rune)
		if not same.is_empty():
			if int(instances[same].level)<3:
				actions.append({"host":host,"slot":slots[host].find(same),"kind":"upgrade","level":int(instances[same].level)+1,"old":same})
			continue
		var empty := false
		for index in places:
			if str(slots[host][index]).is_empty():
				actions.append({"host":host,"slot":index,"kind":"equip","level":1,"old":""})
				empty = true
				break
		if not empty:
			for index in places:
				actions.append({"host":host,"slot":index,"kind":"swap","level":1,"old":slots[host][index]})
	return actions

func _reward_row(key: String, offers: Array, saved: Dictionary = {}) -> Dictionary:
	return {"id":key,"offers":offers,"revision":maxi(0,int(saved.get("revision",0))),
		"priority_step":clampi(int(saved.get("priority_step",0)),0,PRIORITY_PERCENT.size()-1),
		"revealed":bool(saved.get("revealed",not offers.is_empty())),
		"fixed":str(saved.get("fixed","")),"furnace":str(saved.get("furnace",""))}

func _unused_key(key: String) -> bool:
	return not key.is_empty() and not receipts.has(key) and not queue.any(func(q): return q.id == key)

func enqueue(key: String) -> void:
	if not _unused_key(key):
		return
	if key == _deferred_level_two.get("id",""):
		queue.append(_deferred_level_two)
		_deferred_level_two = {}
	else:
		queue.append(_reward_row(key,[]))
	changed.emit()

func has_pending() -> bool:
	return not queue.is_empty()

func pending_count() -> int:
	return queue.size()

func _early_reward_first(actor_level: int) -> bool:
	return actor_level == 1 and has_talent("c2") and has_pending() and reward_level(queue[0].id) == 2

func is_early_choice(actor_level: int) -> bool:
	return queue.size() == 1 and _early_reward_first(actor_level)

func prioritize_earned_rewards(actor_level: int) -> void:
	# Event rewards are due immediately. Keep the optional Lv.2 draft intact
	# behind them so finishing the event returns to battle at Lv.1.
	if queue.size() > 1 and _early_reward_first(actor_level):
		queue.append(queue.pop_front())
		changed.emit()

func _draw_one(pool: Array, weights_by_rune: Dictionary = {}) -> String:
	var weights := []
	var total := 0.0
	for rune in pool:
		var weight := float(weights_by_rune.get(rune,1.0))
		if weights_by_rune.is_empty() and rune in SPECIAL and not specialization.is_empty():
			for action in targets(rune):
				var family := CHART.family(action.host)
				if family == specialization or CHART.FAMILY_NAMES.get(family,"")==specialization:
					weight = maxf(1.0,specialization_weight)
					break
		weights.append(weight)
		total += weight
	var needle := random.randf()*total
	for index in pool.size():
		needle -= float(weights[index])
		if needle<=0:
			return pool[index]
	return pool.back()

func _effective_host(host: String) -> String:
	return borrowed_skill if host == borrowed_owner and not borrowed_skill.is_empty() else host

# Check what would actually survive the proposed swap, including temporary catalyst compatibility.
func _partner_at(rune: String, host: String, replacing: String) -> Dictionary:
	var live := _effective_host(host)
	if not supports(live,rune):
		return {}
	for uid in slots[host]:
		if uid == "" or uid == replacing:
			continue
		var other: String = instances[uid].rune
		var hint := pair_hint(rune,other,live)
		if not hint.is_empty() and supports(live,other):
			return {"host":host,"mate":NAMES[other],"hint":hint,"swap":replacing}
	if rune != "shatter":
		return {}
	for candidate in hosts:
		if candidate == host:
			continue
		var source := _effective_host(candidate)
		if CHART.action_id(source) not in NO_DAMAGE:
			return {"host":host,"mate":host_name(source),"hint":"击中有裂痕的敌人，打出碎片","swap":replacing}
	return {}

func partner_for(rune: String, host := "", replacing := "", equipped := false) -> Dictionary:
	if equipped:
		return _partner_at(rune,host,"") if host in hosts else {}
	var best := {}
	for action in targets(rune):
		if (host!="" and action.host!=host) or (replacing!="" and action.old!=replacing) or action.kind=="upgrade":
			continue
		var link := _partner_at(rune,action.host,action.old)
		if link.is_empty():
			continue
		if action.host == latest_host:
			return link
		if best.is_empty() or (best.swap != "" and action.old == ""):
			best = link
	return best

func _pick(pool: Array, selected: Array, partners: Dictionary = {}) -> String:
	var legal := pool.filter(func(r): return r not in selected)
	if legal.is_empty():
		return ""
	var weights := {}
	for rune in legal:
		var weight: int = _weight[rune]
		weights[rune] = weight * int(partners.get(rune,1))
	return _draw_one(legal,weights)

func _want_partner() -> bool:
	return not partner_seen or partner_misses >= 2 or random.randf() < 0.60

func _has_priority(offers: Array) -> bool:
	return offers.any(func(r): return r in PRIORITY_RUNES)

func _priority_pick(candidates: Array, step: int) -> String:
	if candidates.is_empty() or random.randi_range(1,100) > PRIORITY_PERCENT[step]:
		return ""
	return candidates[random.randi_range(0,candidates.size()-1)]

# Keep already revealed or scripted cards. Only the priority roll can add a priority rune.
func _deal(avoid: Array = [], excluded := "", first := false, partners: Dictionary = {},
		kept: Array = [], step := 0) -> Array:
	var offers := kept.duplicate()
	var primary := []
	var swaps := []
	var upgrades := []
	var priority := []
	for rune in ALL_RUNES:
		if rune == excluded or rune in avoid or rune in kept:
			continue
		var choices := targets(rune)
		if choices.is_empty():
			continue
		if rune in PRIORITY_RUNES:
			priority.append(rune)
			continue
		if choices.any(func(a): return a.kind=="upgrade"):
			upgrades.append(rune)
		if choices.any(func(a): return a.kind!="swap"):
			primary.append(rune)
		else:
			swaps.append(rune)
		if not first:
			var link := partner_for(rune)
			if not link.is_empty():
				partners[rune] = 2 if link.host == latest_host else 1

	# A reduced pool may have only priority cards left. A missed roll must
	# not produce an empty hand or an impossible refresh/seal in this case.
	var forced := primary.is_empty() and swaps.is_empty()
	var featured := "" if _has_priority(offers) else _priority_pick(priority, PRIORITY_PERCENT.size() - 1 if forced else step)
	var limit := 3 if featured.is_empty() else 2
	var pool := primary if not primary.is_empty() else swaps
	if offers.size() < limit:
		var visible: Array = SHAPE_RUNES if first else PLAY_RUNES
		var lead := _pick(pool.filter(func(r): return r in visible),offers)
		if lead.is_empty():
			lead = _pick(pool.filter(func(r): return r in PLAY_RUNES),offers)
		if not lead.is_empty():
			offers.append(lead)
	if offers.size() < limit:
		var second := ""
		if first:
			second = _pick(pool.filter(func(r): return r in GENERAL),offers)
		elif not offers.any(func(r): return partners.has(r)):
			if not partners.is_empty() and _want_partner():
				var linked := partners.keys().filter(func(r): return r in primary)
				second = _pick(linked if not linked.is_empty() else partners.keys(),offers,partners)
			elif partners.is_empty():
				second = _pick(pool.filter(func(r): return r in PLAY_RUNES or r in upgrades),offers)
		if not second.is_empty():
			offers.append(second)
	while offers.size()<limit:
		var next := _pick(primary,offers)
		if next.is_empty():
			next = _pick(swaps,offers)
		if next.is_empty():
			break
		offers.append(next)
	if not featured.is_empty():
		offers.insert(offers.size() if first else random.randi_range(kept.size(),offers.size()),featured)
	return offers

func _record_offer(offers: Array, partners: Dictionary, count_miss: bool) -> void:
	if partners.is_empty():
		return
	if offers.any(func(r): return partners.has(r)):
		partner_seen = true
		partner_misses = 0
	elif count_miss:
		partner_misses = mini(2,partner_misses+1)

func reward_level(key: String) -> int:
	if not key.contains(":level:"):
		return 0
	var level := key.get_slice(":level:",1)
	return int(level) if level.is_valid_int() else 0

func compass_choices(exclude: Array = []) -> Array:
	var choices := []
	for rune in ALL_RUNES:
		if rune != sealed_type and rune not in exclude and not targets(rune).is_empty():
			choices.append(rune)
	return choices

## The reserve is a view over the existing instances, including locked reforge inputs.
func reserve_ids() -> Array:
	var equipped := {}
	for row in slots.values():
		for uid in row:
			if uid != "":
				equipped[uid] = true
	return instances.keys().filter(func(uid): return not equipped.has(uid))

func _create_item(rune: String, level: int) -> String:
	var uid := str(next_item)
	next_item += 1
	instances[uid] = {"rune":rune,"level":level}
	_indexed_item_count = -1
	return uid

func _award_reserve(key: String, rune: String, level: int) -> void:
	var uid := _create_item(rune,level)
	receipts[key] = {"uid":uid,"rune":rune,"level":level}
	changed.emit()

func grant_bag(key: String, rune: String) -> bool:
	if not _unused_key(key) or rune not in ALL_RUNES:
		return false
	_award_reserve(key,rune,1)
	return true

func _record_priority(q: Dictionary, offers: Array, first_reveal: bool) -> void:
	if reward_level(q.id)<2:
		return
	if _has_priority(offers):
		priority_misses = 0
	elif first_reveal and PRIORITY_RUNES.any(func(r): return r != sealed_type and not targets(r).is_empty()):
		priority_misses = mini(priority_misses+1,PRIORITY_PERCENT.size()-1)

func _prune_maxed_offers() -> void:
	# An event may finish a rune while an already revealed Lv.2 draft waits
	# behind it. Expire its callbacks now, but draw replacements only on open.
	for q: Dictionary in queue:
		var kept: Array = q.offers.filter(func(r): return not is_maxed(r))
		if kept.size() == q.offers.size():
			continue
		q.offers = kept
		q.revision += 1
		if q.fixed not in kept:
			q.fixed = ""
		if not q.furnace.is_empty() and q.furnace not in kept:
			q.furnace = ""
			furnace_pending = true
	for pair in reforge_cache:
		if reforge_cache[pair] is Array:
			reforge_cache[pair] = reforge_cache[pair].filter(func(r): return r is String and r in ALL_RUNES and not is_maxed(r))

func current_offers() -> Array:
	if not has_pending():
		return []
	var q: Dictionary = queue[0]
	var level := reward_level(q.id)
	var excluded := sealed_type if level > 0 else ""
	var offers: Array = q.offers.filter(func(r): return r != excluded and not targets(r).is_empty())
	var partners := {}
	var first_reveal: bool = not q.revealed
	if first_reveal:
		q.priority_step = priority_misses if level >= 2 else 0
		if level == 2 and not fixed_rune.is_empty() and fixed_rune != excluded and not targets(fixed_rune).is_empty():
			if fixed_rune not in offers:
				offers.push_front(fixed_rune)
				offers.resize(mini(3,offers.size()))
			q.fixed = fixed_rune
		elif introductory and level == 2 and offers.is_empty():
			# Teach a simple first card without hard-coding a priority winner.
			for key in ["area_up","damage_up","heal_up","concentrate"]:
				if key != excluded and not targets(key).is_empty():
					offers.append(key)
					break
	if offers.size()<3:
		var state_before := random.state
		var size_before := offers.size()
		offers = _deal([],excluded,draft_count==0,partners,offers,q.priority_step)
		if offers.size() == size_before:
			random.state = state_before
	if level >= 3 and furnace_pending and (first_reveal or offers != q.offers):
		var eligible := offers.filter(func(r): return targets(r).any(func(action): return action.kind!="upgrade"))
		if not eligible.is_empty():
			q.furnace = _draw_one(eligible)
			furnace_pending = false
	if first_reveal:
		_record_offer(offers,partners,true)
		draft_count += 1
		q.revealed = true
	elif offers != q.offers:
		q.revision = offer_revision() + 1
		for bonus in ["fixed", "furnace"]:
			if q[bonus] not in offers:
				q[bonus] = ""
	if offers != q.offers or first_reveal:
		_record_priority(q,offers,first_reveal)
		q.offers = offers
		changed.emit()
	return offers.duplicate()

func reward_actions(rune: String) -> Array:
	var actions := targets(rune)
	if has_pending() and queue[0].get("furnace","") == rune:
		for action in actions:
			if action.kind != "upgrade":
				action.level = 2
	return actions

func can_refresh() -> bool:
	if refresh_left<=0 or not has_pending() or (talent_configured and reward_level(queue[0].id)<2):
		return false
	return not compass_choices(queue[0].offers).is_empty()

func offer_revision() -> int:
	return int(queue[0].get("revision",0)) if has_pending() else -1

func refresh(expected_key := "", expected_revision := -1) -> bool:
	if not can_refresh() or (expected_key != "" and queue[0].id != expected_key) or (expected_revision >= 0 and expected_revision != offer_revision()):
		return false
	var previous := current_offers()
	if expected_revision >= 0 and expected_revision != offer_revision():
		return false
	var state_before := random.state
	var partners := {}
	var fresh := _deal(previous,sealed_type,false,partners,[],queue[0].priority_step)
	if fresh.is_empty() or fresh.all(func(r): return r in previous):
		random.state = state_before
		return false
	# A small build can exhaust new ordinary cards. Never recycle a priority card.
	for rune in previous:
		if fresh.size()>=3:
			break
		if rune not in PRIORITY_RUNES and rune != sealed_type and rune not in fresh:
			fresh.append(rune)
	_record_offer(fresh,partners,false)
	_record_priority(queue[0],fresh,false)
	queue[0].offers = fresh
	queue[0].revision = offer_revision()+1
	queue[0].fixed = ""
	queue[0].furnace = ""
	refresh_left -= 1
	changed.emit()
	return true

func can_seal(key: String, rune: String) -> bool:
	if not has_talent("c8") or not sealed_type.is_empty() or not has_pending():
		return false
	var q: Dictionary = queue[0]
	if q.id != key or reward_level(key) < 2 or rune not in q.offers or q.offers.any(is_maxed):
		return false
	var alternatives := compass_choices(q.offers)
	if rune not in PRIORITY_RUNES and _has_priority(q.offers):
		return alternatives.any(func(r): return r not in PRIORITY_RUNES)
	return not alternatives.is_empty()

func seal(key: String, rune: String, expected_revision := -1) -> bool:
	if not can_seal(key,rune) or (expected_revision >= 0 and expected_revision != offer_revision()):
		return false
	var q: Dictionary = queue[0]
	var index: int = q.offers.find(rune)
	var keep: Array = q.offers.duplicate()
	keep.remove_at(index)
	var choices := _deal([],rune,false,{},keep,q.priority_step)
	if choices.size()<=keep.size():
		return false
	q.offers[index] = choices.back()
	_record_priority(q,q.offers,false)
	if not partner_for(q.offers[index]).is_empty():
		_record_offer(q.offers,{q.offers[index]:1},false)
	q.revision = offer_revision()+1
	sealed_type = rune
	if q.get("fixed","") == rune:
		q.fixed = ""
	if q.get("furnace","") == rune:
		q.furnace = ""
	changed.emit()
	return true

func refine_targets() -> Array:
	var result := []
	if refined or not has_talent("c6") or not has_pending() or reward_level(queue[0].id)<2:
		return result
	for host in hosts:
		for uid in slots[host]:
			if instances.has(uid) and int(instances[uid].level)==1:
				result.append({"uid":uid,"host":host})
	return result

func refine(key: String, uid: String) -> bool:
	if not has_pending() or queue[0].id != key or not refine_targets().any(func(a): return a.uid==uid):
		return false
	refined = true
	instances[uid].level = 2
	receipts[key] = {"refined":uid,"level":2}
	queue.pop_front()
	changed.emit()
	return true

func reforge_material(uid: String) -> bool:
	if not has_talent("c10") or reforged or not instances.has(uid) or int(instances[uid].level)!=1:
		return false
	return not slots.values().any(func(equipped): return uid in equipped)

func preview_reforge(first: String, second: String) -> Array:
	if first==second or not reforge_material(first) or not reforge_material(second):
		return []
	var pair := [first,second]
	pair.sort()
	var key := "/".join(pair)
	if not reforge_inputs.is_empty() and reforge_inputs != pair:
		return []
	var excluded := [instances[first].rune,instances[second].rune]
	var cached: Array = reforge_cache.get(key,[])
	var choices := cached.filter(func(r): return r not in excluded and not targets(r).is_empty())
	if choices.size()<3:
		# Reforge uses base odds and never advances or spends a level guarantee.
		choices = _deal(excluded,"",false,{},choices)
	if choices.is_empty():
		return []
	reforge_cache[key] = choices
	reforge_inputs = pair
	changed.emit()
	return reforge_cache[key].duplicate()

func cancel_reforge() -> void:
	if not reforge_inputs.is_empty():
		reforge_inputs.clear()
		changed.emit()

func confirm_reforge(rune: String) -> bool:
	if reforge_inputs.size()!=2 or not _unused_key("talent:reforge") or targets(rune).is_empty():
		return false
	for uid in reforge_inputs:
		if not reforge_material(uid) or instances[uid].rune == rune:
			return false
	if rune not in reforge_cache.get("/".join(reforge_inputs),[]):
		return false
	for uid in reforge_inputs:
		instances.erase(uid)
		marks.erase(uid)
		spent.erase(uid)
	reforge_inputs.clear()
	reforge_cache.clear()
	reforged = true
	_award_reserve("talent:reforge",rune,1)
	return true

func decline(key: String) -> bool:
	if not has_pending() or queue[0].id != key:
		return false
	queue.pop_front()
	receipts[key] = "declined"
	changed.emit()
	return true

func _matches_offer(key: String, rune: String, revision: int) -> bool:
	return has_pending() and queue[0].id == key and not receipts.has(key) \
		and (revision == -1 or revision == offer_revision()) and rune in queue[0].offers

func claim(key: String, rune: String, host: String, index: int, expected_old: String, expected_revision := -1) -> bool:
	if not _matches_offer(key,rune,expected_revision):
		return false
	for action in reward_actions(rune):
		if action.host != host or action.old != expected_old:
			continue
		# Clicking the bottle uses the suggested first vacancy. A direct drop
		# may address another legal vacancy, never a different occupied slot.
		if action.kind == "equip":
			if index not in _legal_slots(host,rune) or slots[host][index] != "":
				continue
		elif int(action.slot) != index:
			continue
		if action.kind == "upgrade":
			instances[expected_old].level = action.level
		else:
			var uid := _create_item(rune,action.level)
			if not expected_old.is_empty():
				_unbind(host,index)
			slots[host][index] = uid
		receipts[key] = {"host":host,"rune":rune,"level":action.level}
		if action.kind != "upgrade":
			latest_host = host
		queue.pop_front()
		if action.level == 3:
			_prune_maxed_offers()
		changed.emit()
		return true
	return false

func _unbind(host: String, index: int) -> void:
	var uid: String = slots[host][index]
	marks.erase(uid)
	_on_detach(uid)
	slots[host][index] = ""

func _on_detach(_uid_value: String) -> void:
	pass

func relocate(uid: String, host: String, index: int) -> bool:
	if not instances.has(uid) or uid in reforge_inputs:
		return false
	var rune: String = instances[uid].rune
	if not host.is_empty():
		var same := _uid(host,rune)
		if index not in _legal_slots(host,rune) or (not same.is_empty() and same != uid):
			return false
	var source := ""
	var source_slot := -1
	for key in slots:
		var found: int = slots[key].find(uid)
		if found>=0:
			source = key
			source_slot = found
			break
	if host.is_empty() and source.is_empty():
		return false
	if source == host and source_slot == index:
		return false
	if source == host:
		# Moving a rune in the same skill preserves its live effects and cast credit.
		slots[source][source_slot] = ""
	elif source_slot>=0:
		_unbind(source,source_slot)
	if not host.is_empty():
		if slots[host][index] != "":
			_unbind(host,index)
		slots[host][index] = uid
		if source != host:
			latest_host = host
	changed.emit()
	return true

func snapshot() -> Dictionary:
	var saved_queue := queue.duplicate(true)
	if not _deferred_level_two.is_empty():
		saved_queue.append(_deferred_level_two.duplicate(true))
	return {"version":SAVE_VERSION,"talents":talent_ranks.duplicate(),"configured":talent_configured,"ten":ten_bolt_slots,
		"draft_count":draft_count,"partner_seen":partner_seen,"partner_misses":partner_misses,"latest_host":latest_host,
		"priority_misses":priority_misses,
		"fixed":fixed_rune,"furnace":furnace_pending,"sealed":sealed_type,"refined":refined,"reforged":reforged,
		"forge_cache":reforge_cache.duplicate(true),"forge_inputs":reforge_inputs.duplicate(),"slots":slots.duplicate(true),"items":instances.duplicate(true),"next":next_item,
		"queue":saved_queue,"receipts":receipts.duplicate(true),"refresh":refresh_left,"rng":str(random.state),
		"marks":marks.duplicate(true),"spent":spent.duplicate(true),"spec":specialization,"weight":specialization_weight}

# Migrate retired runes by instance, preserving slot, rank, receipts and draw RNG.
# Pick a different compatible alternative if the preferred one is already mounted.
func _replacement(old: String, host: String, avoid: Array, owned: Array = []) -> String:
	var owners := [host] if host in hosts else hosts
	var fallback := ""
	var preferred := [RETIRED_RUNES.get(old, "")]
	# Preserve the pre-v5 attack/support fallback order for older saves.
	if old in ["trail","focus","imbue"]:
		preferred.append_array(["stride","quick","link","extract","concentrate","split"])
	for replacement in preferred + ALL_RUNES:
		if replacement in avoid:
			continue
		for owner in owners:
			if supports(owner, replacement):
				if replacement not in owned:
					return replacement
				if fallback.is_empty():
					fallback = replacement
	return fallback

# Repair revealed hands in place without rolling the RNG or spending pity.
# Keep priority cards in their original class when the roster allows it.
func _repair_legacy_hand(hand: Array, blocked: Array) -> Dictionary:
	var updates := {}
	for i in hand.size():
		var old = hand[i]
		if not old is String:
			continue
		if old not in blocked and hosts.any(func(host): return supports(host,old)):
			continue
		var avoid := hand + blocked
		var replacement := ""
		if old in PRIORITY_RUNES:
			for rune in PRIORITY_RUNES:
				if rune not in avoid and hosts.any(func(host): return supports(host,rune)):
					replacement = rune
					break
		if replacement.is_empty():
			replacement = _replacement(old,"",avoid,PRIORITY_RUNES)
		hand[i] = replacement
		updates[old] = replacement
	return updates

func _migrate_inventory(original: Dictionary) -> Dictionary:
	var data := original.duplicate(true)
	var items = data.get("items",{})
	var saved_slots = data.get("slots",{})
	var mounted := {}
	var converted := {}
	var by_owner := {}
	var maxed := []
	var owned := []
	if saved_slots is Dictionary:
		for host in saved_slots:
			if saved_slots[host] is Array:
				for uid in saved_slots[host]:
					mounted[str(uid)] = str(host) if host in hosts else CHART.migrate_id(str(host))
	if items is Dictionary:
		for item in items.values():
			if item is Dictionary and item.get("rune") in ALL_RUNES:
				owned.append(item.rune)
		for uid in items:
			var item = items[uid]
			if not item is Dictionary or item.get("rune","") not in RETIRED_RUNES:
				continue
			var host: String = mounted.get(str(uid),"")
			var avoid := []
			for other in mounted:
				if host in hosts and mounted[other]==host and items.get(other) is Dictionary:
					avoid.append(items[other].get("rune",""))
			var old: String = item.rune
			item.rune = _replacement(old,host,avoid,owned)
			owned.append(item.rune)
			by_owner.get_or_add(host,{})[old] = item.rune
			converted[str(uid)] = item.rune
			for section in ["marks","spent"]:
				if data.get(section) is Dictionary:
					data[section].erase(uid)
		for item in items.values():
			if item is Dictionary and item.get("rune") in ALL_RUNES and int(item.get("level",1))>=3:
				maxed.append(item.rune)
	if data.get("receipts") is Dictionary:
		for receipt in data.receipts.values():
			if receipt is Dictionary and receipt.get("rune") in RETIRED_RUNES:
				var host := str(receipt.get("host",""))
				var replacement: String = converted.get(str(receipt.get("uid","")),"")
				if replacement.is_empty():
					replacement = by_owner.get(host,{}).get(receipt.rune,"")
				receipt.rune = replacement if not replacement.is_empty() else _replacement(receipt.rune,host,[])
	# Size runes from v6 still exist. Restore keeps their UID and rank,
	# leaving them unbound if their old mist-flask socket no longer fits.
	# Only offers without another compatible host need a new choice.
	var no_attacks := not hosts.any(func(host): return supports(host,"enlarge"))
	var size_keys := ["enlarge","shrink"] if no_attacks else []
	if data.get("sealed") in RETIRED_RUNES or data.get("sealed") in size_keys:
		data.sealed = ""
	if data.get("queue") is Array:
		for row in data.queue:
			if not row is Dictionary or not row.get("offers") is Array:
				continue
			var updates := _repair_legacy_hand(row.offers,maxed+[data.get("sealed","")])
			if row.get("fixed") in updates and data.get("fixed") == row.fixed:
				data.fixed = updates[row.fixed]
			for flag in ["fixed","furnace"]:
				if row.get(flag) in updates or row.get(flag) in RETIRED_RUNES:
					row[flag] = updates.get(row[flag],"")
			if not updates.is_empty():
				row.revision = int(row.get("revision",0))+1
	if data.get("fixed") in RETIRED_RUNES or data.get("fixed") in size_keys:
		data.fixed = _replacement(data.fixed,"",maxed+[data.get("sealed","")],PRIORITY_RUNES)
	if data.get("forge_cache") is Dictionary:
		for key in data.forge_cache:
			var choices = data.forge_cache[key]
			if not choices is Array:
				continue
			var avoid := maxed.duplicate()
			if items is Dictionary:
				for uid in str(key).split("/"):
					if items.get(uid) is Dictionary:
						avoid.append(items[uid].get("rune",""))
			_repair_legacy_hand(choices,avoid)
	return data

func restore(data: Dictionary) -> void:
	if int(data.get("version",0))<SAVE_VERSION:
		data = _migrate_inventory(data)
	talent_ranks = data.get("talents",{}).duplicate() if data.get("talents") is Dictionary else {}
	talent_configured = data.get("configured",false)
	ten_bolt_slots = hosts == ["magic_bolt"]
	fixed_rune = str(data.get("fixed",""))
	furnace_pending = data.get("furnace",false)
	sealed_type = str(data.get("sealed",""))
	refined = data.get("refined",false)
	reforged = data.get("reforged",false)
	reforge_cache = data.get("forge_cache",{}).duplicate(true) if data.get("forge_cache") is Dictionary else {}
	reforge_inputs = data.get("forge_inputs",[]).duplicate() if data.get("forge_inputs") is Array else []
	instances.clear()
	_items_by_rune.clear()
	_indexed_item_count = -1
	slots.clear()
	next_item = maxi(1,int(data.get("next",1)))
	var items = data.get("items",{})
	if items is Dictionary:
		for uid in items:
			var item = items[uid]
			if not item is Dictionary or not str(uid).is_valid_int() or int(uid)<1 or item.get("rune","") not in ALL_RUNES:
				continue
			instances[str(uid)] = {"rune":str(item.rune),"level":clampi(int(item.get("level",1)),1,3)}
			next_item = maxi(next_item,int(uid)+1)
	var equipped: Dictionary = {}
	var saved_slots = data.get("slots",{})
	if saved_slots is Dictionary:
		for key in saved_slots:
			var host := str(key)
			if host not in hosts:
				host = CHART.migrate_id(host)
			if host not in hosts or not saved_slots[key] is Array:
				continue
			if not slots.has(host):
				slots[host] = _empty_slots(host)
			# Keep existing positions. Old extra sockets fill vacancies in order,
			# and unbound instances remain available through reserve_ids().
			var row: Array = slots[host]
			var occupied := {}
			for equipped_uid in row:
				if instances.has(equipped_uid):
					occupied[instances[equipped_uid].rune] = true
			for index in saved_slots[key].size():
				var target: int = index if index < row.size() and row[index] == "" else row.find("")
				if target < 0:
					break
				var uid := str(saved_slots[key][index])
				if not instances.has(uid) or equipped.has(uid):
					continue
				var rune: String = instances[uid].rune
				if target not in _supported_slots(host,rune) or occupied.has(rune):
					continue
				row[target] = uid
				occupied[rune] = true
				equipped[uid] = true
	_invalidate_bindings()
	for host in hosts:
		if not slots.has(host):
			slots[host] = _empty_slots(host)
	if reforge_inputs.size() != 2 or reforge_inputs[0] == reforge_inputs[1] or not reforge_material(str(reforge_inputs[0])) or not reforge_material(str(reforge_inputs[1])):
		reforge_inputs.clear()
	elif not reforge_cache.get("/".join(reforge_inputs)) is Array:
		reforge_inputs.clear()
	queue.clear()
	_deferred_level_two = {}
	receipts = data.receipts.duplicate(true) if data.get("receipts") is Dictionary else {}
	var pending := {}
	var saved_queue = data.get("queue",[])
	if saved_queue is Array:
		for row in saved_queue:
			if not row is Dictionary or str(row.get("id","")).is_empty() or receipts.has(row.id) or pending.has(row.id):
				continue
			var offers: Array = []
			if row.get("offers") is Array:
				for candidate in row.offers:
					if offers.size()<3 and candidate in ALL_RUNES and candidate not in offers:
						offers.append(candidate)
			queue.append(_reward_row(str(row.id),offers,row))
			pending[row.id] = true
	marks = data.marks.duplicate(true) if data.get("marks") is Dictionary else {}
	for uid in marks.keys():
		if not equipped.has(uid) or not marks[uid] is Dictionary or not slots.get(marks[uid].get("host",""),[]).has(uid):
			marks.erase(uid)
	spent = data.spent.duplicate(true) if data.get("spent") is Dictionary else {}
	refresh_left = maxi(0,int(data.get("refresh",0)))
	var legacy_progress := 1 if not receipts.is_empty() or queue.any(func(q): return q.revealed) else 0
	draft_count = maxi(0,int(data.get("draft_count",legacy_progress)))
	partner_seen = bool(data.get("partner_seen",false))
	partner_misses = clampi(int(data.get("partner_misses",0)),0,2)
	priority_misses = clampi(int(data.get("priority_misses",0)),0,PRIORITY_PERCENT.size()-1)
	latest_host = str(data.get("latest_host",""))
	if latest_host not in hosts:
		latest_host = ""
	specialization = "" if talent_configured else str(data.get("spec",""))
	specialization_weight = 1.0 if talent_configured else float(data.get("weight",1))
	if data.has("rng"):
		random.state = int(data.rng)
	_prune_maxed_offers()
