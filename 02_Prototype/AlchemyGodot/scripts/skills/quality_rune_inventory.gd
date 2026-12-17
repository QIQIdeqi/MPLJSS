extends "res://scripts/skills/quality_rune_catalog.gd"

signal changed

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
var ten_bolt_slots := false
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
var latest_host := ""

const SHAPE_RUNES := ["pierce","bounce","reversal","follow","orbit","decoy","pull","push_distance"]
const PLAY_RUNES := SHAPE_RUNES + ["split","rapid","volley","kill_chain","spread","burst","shatter","retort",
	"link","overflow","pin","imbue","slowfield","focus","trap","store","reserve_damage"]

func _init() -> void:
	slots["magic_bolt"] = _empty_slots("magic_bolt")

func configure_talents(ranks: Dictionary, empty_loadout: bool, fixed: String, furnace: bool) -> void:
	if talent_configured:
		return
	talent_configured = true
	talent_ranks = ranks.duplicate()
	refresh_left = clampi(int(ranks.get("c1",0)),0,3)
	ten_bolt_slots = empty_loadout and has_talent("c9")
	fixed_rune = fixed if has_talent("w7") and fixed in GENERAL+SPECIAL else ""
	furnace_pending = furnace and has_talent("w5")
	specialization = ""
	specialization_weight = 1.0
	if ten_bolt_slots:
		while slots["magic_bolt"].size() < socket_count("magic_bolt", true):
			slots["magic_bolt"].append("")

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
		if hosts.size() < 5 and host != "magic_bolt" and host not in hosts and supports(host,"split"):
			hosts.append(host)
	hosts.append("magic_bolt")
	for previous in slots.keys():
		if previous not in hosts:
			for index in slots[previous].size():
				if not str(slots[previous][index]).is_empty():
					_unbind(previous,index)
			slots.erase(previous)
	for host in hosts:
		if not slots.has(host):
			slots[host] = _empty_slots(host)

func set_borrowed_host(owner: String, guest: String) -> void:
	borrowed_owner = owner if not guest.is_empty() else ""
	borrowed_skill = guest

func combat_hosts() -> Array:
	if borrowed_skill.is_empty():
		return hosts
	var result := hosts.duplicate()
	var index := result.find(borrowed_owner)
	if index >= 0:
		result[index] = borrowed_skill
	return result

func _uid(host: String, rune: String) -> String:
	if not borrowed_skill.is_empty() and borrowed_skill == host:
		if not supports(host,rune):
			return ""
		host = borrowed_owner
	for uid in slots.get(host,[]):
		if instances.has(uid) and instances[uid].rune == rune:
			return str(uid)
	return ""

func rank(host: String, rune: String, serial := 0) -> int:
	if serial > 0:
		var snapshot_cast: Dictionary = casts.get(serial,{})
		if snapshot_cast.get("_host","") != host:
			return 0
		var rec: Dictionary = snapshot_cast.get(rune,{})
		return int(rec.get("level",0))
	return int(instances.get(_uid(host,rune),{}).get("level",0))

func start_serial(host: String) -> int:
	cast_sequence += 1
	var owner := borrowed_owner if host == borrowed_skill and not borrowed_skill.is_empty() else host
	var data := {"_host":host,"_owner":owner}
	for uid in slots.get(owner,[]):
		if instances.has(uid) and supports(host,instances[uid].rune):
			data[instances[uid].rune] = {"uid":uid, "level":instances[uid].level}
	casts[cast_sequence] = data
	casts.erase(cast_sequence - 512)
	return cast_sequence

func trigger(host: String, rune: String, serial := 0) -> void:
	var owner := str(casts.get(serial,{}).get("_owner",host)) if serial>0 else (borrowed_owner if host==borrowed_skill else host)
	var uid := _uid(owner,rune)
	if uid.is_empty() or spent.has(uid) or host == "magic_bolt":
		return
	if serial<=0 and rank(host,rune)<=0:
		return
	if serial > 0:
		if casts.get(serial,{}).get("_host","") != host:
			return
		var snap: Dictionary = casts.get(serial,{}).get(rune,{})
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

func targets(rune: String) -> Array:
	var actions := []
	for host in hosts:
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
		"revealed":bool(saved.get("revealed",not offers.is_empty())),
		"fixed":str(saved.get("fixed","")),"furnace":str(saved.get("furnace",""))}

func _unused_key(key: String) -> bool:
	return not key.is_empty() and not receipts.has(key) and not queue.any(func(q): return q.id == key)

func enqueue(key: String) -> void:
	if not _unused_key(key):
		return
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
		var hint := pair_hint(rune,other)
		if not hint.is_empty() and supports(live,other):
			return {"host":host,"mate":NAMES[other],"hint":hint,"swap":replacing}
	if rune not in ["imbue","shatter","gather","extract"]:
		return {}
	for candidate in hosts:
		if candidate == host:
			continue
		var source := _effective_host(candidate)
		if rune == "imbue" and source in WHITELIST.zone_time:
			return {"host":host,"mate":host_name(source),"hint":"穿过药区，命中时带出药性。","swap":replacing}
		if rune == "shatter" and source not in NO_DAMAGE:
			return {"host":host,"mate":host_name(source),"hint":"攻击带裂痕的敌人，打出碎片。","swap":replacing}
		var complement := "extract" if rune == "gather" else "gather"
		if rune in ["gather","extract"] and not _uid(source,complement).is_empty():
			return {"host":host,"mate":NAMES[complement],"hint":"%s协作，摄取经验球推进萃能冷却。"%host_name(source),"swap":replacing}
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

func _pick(pool: Array, avoid: Array, selected: Array, weights: Dictionary = {}) -> String:
	var legal := pool.filter(func(r): return r not in selected)
	if legal.is_empty():
		return ""
	var fresh := legal.filter(func(r): return r not in avoid)
	return _draw_one(fresh if not fresh.is_empty() else legal,weights)

func _want_partner() -> bool:
	return not partner_seen or partner_misses >= 2 or random.randf() < 0.60

func _deal(avoid: Array = [], excluded := "", first := false, partners: Dictionary = {}) -> Array:
	var primary := []
	var swaps := []
	var offers := []
	var upgrades := []
	for rune in GENERAL+SPECIAL:
		if rune == excluded:
			continue
		var choices := targets(rune)
		if choices.is_empty():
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
	# A refresh must not repeat a sole partner from the previous hand when three fresh choices exist.
	var fresh := primary.filter(func(r): return r not in avoid)
	if not avoid.is_empty() and fresh.size()>=3:
		primary = fresh
		for rune in avoid:
			partners.erase(rune)
	var pool := primary if not primary.is_empty() else swaps
	var visible: Array = SHAPE_RUNES if first else PLAY_RUNES
	var lead := _pick(pool.filter(func(r): return r in visible),avoid,offers)
	if lead.is_empty():
		lead = _pick(pool.filter(func(r): return r in PLAY_RUNES),avoid,offers)
	if not lead.is_empty():
		offers.append(lead)
	var second := ""
	if first:
		second = _pick(pool.filter(func(r): return r in GENERAL),avoid,offers)
	elif not partners.has(lead):
		if not partners.is_empty() and _want_partner():
			var linked := partners.keys().filter(func(r): return r in primary)
			second = _pick(linked if not linked.is_empty() else partners.keys(),avoid,offers,partners)
		elif partners.is_empty():
			second = _pick(pool.filter(func(r): return r in PLAY_RUNES or r in upgrades),avoid,offers)
	if not second.is_empty():
		offers.append(second)
	while offers.size()<3:
		var next := _pick(primary,avoid,offers)
		if next.is_empty():
			next = _pick(swaps,avoid,offers)
		if next.is_empty():
			break
		offers.append(next)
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
	for rune in GENERAL+SPECIAL:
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
	return uid

func _award_reserve(key: String, rune: String, level: int) -> void:
	var uid := _create_item(rune,level)
	receipts[key] = {"uid":uid,"rune":rune,"level":level}
	changed.emit()

func grant_bag(key: String, rune: String) -> bool:
	if not _unused_key(key) or rune not in GENERAL+SPECIAL:
		return false
	_award_reserve(key,rune,1)
	return true

func current_offers() -> Array:
	if not has_pending():
		return []
	var q: Dictionary = queue[0]
	var level := reward_level(q.id)
	var excluded := sealed_type if level > 0 else ""
	var offers: Array = q.offers.filter(func(r): return r != excluded and not targets(r).is_empty())
	var partners := {}
	var changed_offer := false
	if introductory and level == 2 and not q.revealed and offers.is_empty() and fixed_rune.is_empty():
		for key in ["area_up","pierce","quick","damage_up"]:
			if key != excluded and not targets(key).is_empty():
				offers.append(key)
			if offers.size() == 3: break
	if offers.size()<3:
		var state_before := random.state
		var size_before := offers.size()
		for r in _deal(offers,excluded,draft_count==0,partners):
			if r not in offers and offers.size()<3:
				offers.append(r)
		if offers.size() == size_before:
			random.state = state_before
	if not q.get("revealed",false):
		if level == 2 and fixed_rune != excluded and not fixed_rune.is_empty() and not targets(fixed_rune).is_empty():
			if fixed_rune not in offers:
				offers.push_front(fixed_rune)
				offers.resize(mini(3,offers.size()))
			q.fixed = fixed_rune
		if level >= 3 and furnace_pending:
			var eligible := offers.filter(func(r): return targets(r).any(func(action): return action.kind!="upgrade"))
			if not eligible.is_empty():
				q.furnace = _draw_one(eligible)
				furnace_pending = false
		_record_offer(offers,partners,true)
		draft_count += 1
		q.revealed = true
		changed_offer = true
	elif offers != q.offers:
		# Revalidating an old draft can replace an unavailable card after a load.
		q.revision = offer_revision() + 1
		for bonus in ["fixed", "furnace"]:
			if q[bonus] not in offers:
				q[bonus] = ""
	if offers != q.offers or changed_offer:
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
	var fresh := _deal(previous,sealed_type,false,partners)
	if fresh.is_empty() or fresh.all(func(r): return r in previous):
		var alternatives := compass_choices(previous)
		if alternatives.is_empty() or fresh.is_empty():
			random.state = state_before
			return false
		fresh[fresh.size()-1] = _draw_one(alternatives)
	_record_offer(fresh,partners,false)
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
	return q.id == key and reward_level(key)>=2 and rune in q.offers and not compass_choices(q.offers).is_empty()

func seal(key: String, rune: String, expected_revision := -1) -> bool:
	if not can_seal(key,rune) or (expected_revision >= 0 and expected_revision != offer_revision()):
		return false
	var q: Dictionary = queue[0]
	var index: int = q.offers.find(rune)
	q.offers[index] = _draw_one(compass_choices(q.offers))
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
	if not reforge_cache.has(key):
		var excluded := [instances[first].rune,instances[second].rune]
		var pool := []
		for rune in GENERAL+SPECIAL:
			if rune not in excluded and not targets(rune).is_empty():
				pool.append(rune)
		if pool.is_empty():
			return []
		var choices := []
		while choices.size()<3 and not pool.is_empty():
			var rune := _draw_one(pool)
			choices.append(rune)
			pool.erase(rune)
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

func claim_reserve(key: String, rune: String, expected_revision: int) -> bool:
	if expected_revision < 0 or not _matches_offer(key,rune,expected_revision) or targets(rune).is_empty():
		return false
	# A stored reward always creates its own instance, even if a host could upgrade.
	var level := 2 if queue[0].get("furnace","") == rune else 1
	queue.pop_front()
	_award_reserve(key,rune,level)
	return true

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
	return {"version":4,"talents":talent_ranks.duplicate(),"configured":talent_configured,"ten":ten_bolt_slots,
		"draft_count":draft_count,"partner_seen":partner_seen,"partner_misses":partner_misses,"latest_host":latest_host,
		"fixed":fixed_rune,"furnace":furnace_pending,"sealed":sealed_type,"refined":refined,"reforged":reforged,
		"forge_cache":reforge_cache.duplicate(true),"forge_inputs":reforge_inputs.duplicate(),"slots":slots.duplicate(true),"items":instances.duplicate(true),"next":next_item,
		"queue":queue.duplicate(true),"receipts":receipts.duplicate(true),"refresh":refresh_left,"rng":str(random.state),
		"marks":marks.duplicate(true),"spent":spent.duplicate(true),"spec":specialization,"weight":specialization_weight}

# Migrate the removed rune by instance, preserving slot, rank, receipts and draw RNG.
# Pick a different compatible alternative if the preferred one is already mounted.
func _replacement(host: String, avoid: Array) -> String:
	for replacement in ["crit_chance","stride","quick","film","gather","slowfield","link","extract","concentrate","split","overflow"]:
		if replacement not in avoid and supports(host,replacement):
			return replacement
	return "stride"

func _migrate_trail(original: Dictionary) -> Dictionary:
	var data := original.duplicate(true)
	var items = data.get("items",{})
	var saved_slots = data.get("slots",{})
	var mounted := {}
	var converted := {}
	if saved_slots is Dictionary:
		for host in saved_slots:
			if saved_slots[host] is Array:
				for uid in saved_slots[host]:
					mounted[str(uid)] = str(host)
	if items is Dictionary:
		for uid in items:
			var item = items[uid]
			if not item is Dictionary or item.get("rune","")!="trail":
				continue
			var host: String = mounted.get(str(uid),"magic_bolt")
			var avoid := []
			for other in mounted:
				if mounted[other]==host and items.get(other) is Dictionary:
					avoid.append(items[other].get("rune",""))
			item.rune = _replacement(host,avoid)
			converted[str(uid)] = item.rune
			for section in ["marks","spent"]:
				if data.get(section) is Dictionary:
					data[section].erase(uid)
	if data.get("receipts") is Dictionary:
		for receipt in data.receipts.values():
			if receipt is Dictionary and receipt.get("rune")=="trail":
				var host := str(receipt.get("host","magic_bolt"))
				receipt.rune = converted.get(str(receipt.get("uid","")),_replacement(host,[]))
	if data.get("sealed")=="trail":
		data.sealed = ""
	if data.get("fixed")=="trail":
		data.fixed = "crit_chance"
	if data.get("queue") is Array:
		for row in data.queue:
			if not row is Dictionary or not row.get("offers") is Array:
				continue
			var replacement := _replacement("magic_bolt",row.offers)
			for i in row.offers.size():
				if row.offers[i]=="trail":
					row.offers[i]=replacement
			for flag in ["fixed","furnace"]:
				if row.get(flag)=="trail":
					row[flag] = replacement
	if data.get("forge_cache") is Dictionary:
		for key in data.forge_cache:
			var choices = data.forge_cache[key]
			if not choices is Array:
				continue
			var avoid: Array = choices.duplicate()
			if items is Dictionary:
				for uid in str(key).split("/"):
					if items.get(uid) is Dictionary:
						avoid.append(items[uid].get("rune",""))
			for i in choices.size():
				if choices[i]=="trail":
					choices[i]=_replacement("magic_bolt",avoid)
	return data

func restore(data: Dictionary) -> void:
	if int(data.get("version",0))<4:
		data = _migrate_trail(data)
	talent_ranks = data.get("talents",{}).duplicate() if data.get("talents") is Dictionary else {}
	talent_configured = data.get("configured",false)
	ten_bolt_slots = data.get("ten",false) and has_talent("c9")
	fixed_rune = str(data.get("fixed",""))
	furnace_pending = data.get("furnace",false)
	sealed_type = str(data.get("sealed",""))
	refined = data.get("refined",false)
	reforged = data.get("reforged",false)
	reforge_cache = data.get("forge_cache",{}).duplicate(true) if data.get("forge_cache") is Dictionary else {}
	reforge_inputs = data.get("forge_inputs",[]).duplicate() if data.get("forge_inputs") is Array else []
	instances.clear()
	slots.clear()
	next_item = maxi(1,int(data.get("next",1)))
	var items = data.get("items",{})
	if items is Dictionary:
		for uid in items:
			var item = items[uid]
			if not item is Dictionary or not str(uid).is_valid_int() or int(uid)<1 or item.get("rune","") not in GENERAL+SPECIAL:
				continue
			instances[str(uid)] = {"rune":str(item.rune),"level":clampi(int(item.get("level",1)),1,3)}
			next_item = maxi(next_item,int(uid)+1)
	var equipped: Dictionary = {}
	var saved_slots = data.get("slots",{})
	if saved_slots is Dictionary:
		for key in saved_slots:
			var host := str(key)
			if not supports(host,"split") or not saved_slots[key] is Array:
				continue
			slots[host] = _empty_slots(host)
			# Keep existing positions. Old extra sockets fill vacancies in order,
			# and unbound instances remain available through reserve_ids().
			var row: Array = slots[host]
			for index in saved_slots[key].size():
				var target: int = index if index < row.size() else row.find("")
				if target < 0:
					break
				var uid := str(saved_slots[key][index])
				if not instances.has(uid) or equipped.has(uid):
					continue
				var rune: String = instances[uid].rune
				if target not in _supported_slots(host,rune) or not _uid(host,rune).is_empty():
					continue
				row[target] = uid
				equipped[uid] = true
	for host in hosts:
		if not slots.has(host):
			slots[host] = _empty_slots(host)
	if reforge_inputs.size() != 2 or reforge_inputs[0] == reforge_inputs[1] or not reforge_material(str(reforge_inputs[0])) or not reforge_material(str(reforge_inputs[1])):
		reforge_inputs.clear()
	elif not reforge_cache.get("/".join(reforge_inputs)) is Array:
		reforge_inputs.clear()
	queue.clear()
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
					if offers.size()<3 and candidate in GENERAL+SPECIAL and candidate not in offers:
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
	latest_host = str(data.get("latest_host",""))
	specialization = "" if talent_configured else str(data.get("spec",""))
	specialization_weight = 1.0 if talent_configured else float(data.get("weight",1))
	if data.has("rng"):
		random.state = int(data.rng)
