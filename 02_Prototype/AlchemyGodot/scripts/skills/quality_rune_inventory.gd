extends "res://scripts/skills/quality_rune_catalog.gd"

signal changed

var hosts: Array = ["magic_bolt"]
var instances: Dictionary = {}
var slots: Dictionary = {"magic_bolt":["",""]}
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

func set_hosts(ids: Array) -> void:
	hosts.clear()
	for id in ids:
		var host := str(id)
		if hosts.size() < 5 and host != "magic_bolt" and host not in hosts and supports(host,"split"):
			hosts.append(host)
	hosts.append("magic_bolt")
	for previous in slots.keys():
		if previous not in hosts:
			for index in 2:
				if not str(slots[previous][index]).is_empty():
					_unbind(previous,index)
			slots.erase(previous)
	for host in hosts:
		if not slots.has(host):
			slots[host] = ["",""]

func _uid(host: String, rune: String) -> String:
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
	var data := {"_host":host}
	for uid in slots.get(host,[]):
		if instances.has(uid):
			data[instances[uid].rune] = {"uid":uid, "level":instances[uid].level}
	casts[cast_sequence] = data
	casts.erase(cast_sequence - 512)
	return cast_sequence

func trigger(host: String, rune: String, serial := 0) -> void:
	var uid := _uid(host,rune)
	if uid.is_empty() or spent.has(uid) or host == "magic_bolt" or not hosts.has(host):
		return
	var level := rank(host,rune)
	if serial > 0:
		if casts.get(serial,{}).get("_host","") != host:
			return
		var snap: Dictionary = casts.get(serial,{}).get(rune,{})
		if uid != snap.get("uid",""):
			return
		level = int(snap.level)
	spent[uid] = true
	marks[uid] = {"host":host, "value":[5,8,12][level-1]}

func take_contributions() -> Dictionary:
	var results := {}
	for m in marks.values():
		if hosts.has(m.host):
			results[m.host] = int(results.get(m.host,0)) + int(m.value)
	marks.clear()
	spent.clear()
	return results

func _legal_slots(host: String, rune: String) -> Array:
	if host not in hosts or not supports(host,rune):
		return []
	if rune in SPECIAL:
		return [1]
	return [0,1] if host in TWO_GENERAL else [0]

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

func enqueue(key: String) -> void:
	if key.is_empty() or receipts.has(key):
		return
	for q in queue:
		if q.id == key:
			return
	queue.append({"id":key,"offers":[]})
	changed.emit()

func has_pending() -> bool:
	return not queue.is_empty()

func pending_count() -> int:
	return queue.size()

func _draw_one(pool: Array) -> String:
	var weights := []
	var total := 0.0
	for rune in pool:
		var weight := 1.0
		if rune in SPECIAL and not specialization.is_empty():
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

func _deal(avoid: Array = []) -> Array:
	var primary := []
	var swaps := []
	var offers := []
	for rune in GENERAL+SPECIAL:
		var choices := targets(rune)
		if choices.is_empty():
			continue
		if choices.any(func(a): return a.kind!="swap"):
			primary.append(rune)
		else:
			swaps.append(rune)
	for category in [GENERAL,SPECIAL,GENERAL+SPECIAL]:
		var pool := primary.filter(func(r): return category.has(r) and not offers.has(r))
		var fresh := pool.filter(func(r): return not avoid.has(r))
		if not pool.is_empty():
			offers.append(_draw_one(fresh if not fresh.is_empty() else pool))
	while offers.size()<3:
		var pool := primary.filter(func(r): return not offers.has(r))
		if pool.is_empty():
			pool = swaps.filter(func(r): return not offers.has(r))
		if pool.is_empty():
			break
		var fresh := pool.filter(func(r): return not avoid.has(r))
		offers.append(_draw_one(fresh if not fresh.is_empty() else pool))
	return offers

func current_offers() -> Array:
	if not has_pending():
		return []
	var q: Dictionary = queue[0]
	var valid: Array = q.offers.filter(func(r): return not targets(r).is_empty())
	if valid.size() < 3:
		for r in _deal(valid):
			if r not in valid and valid.size()<3:
				valid.append(r)
		if valid != q.offers:
			q.offers = valid
			changed.emit()
	return valid.duplicate()

func refresh() -> bool:
	if refresh_left<=0 or not has_pending():
		return false
	var previous := current_offers()
	var fresh := _deal(previous)
	if fresh.size()!=3 or fresh.all(func(r): return r in previous):
		return false
	queue[0].offers = fresh
	refresh_left -= 1
	changed.emit()
	return true

func decline(key: String) -> bool:
	if not has_pending() or queue[0].id != key:
		return false
	queue.pop_front()
	receipts[key] = "declined"
	changed.emit()
	return true

func claim(key: String, rune: String, host: String, index: int, expected_old: String) -> bool:
	if not has_pending() or queue[0].id != key or rune not in queue[0].offers:
		return false
	for action in targets(rune):
		if action.host != host or int(action.slot)!=index or action.old!=expected_old:
			continue
		if action.kind == "upgrade":
			instances[expected_old].level = action.level
		else:
			var uid := str(next_item)
			next_item += 1
			instances[uid] = {"rune":rune,"level":1}
			if not expected_old.is_empty():
				_unbind(host,index)
			slots[host][index] = uid
		receipts[key] = {"host":host,"rune":rune,"level":action.level}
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
	if not instances.has(uid):
		return false
	var rune: String = instances[uid].rune
	if not host.is_empty():
		if index not in _legal_slots(host,rune) or not _uid(host,rune).is_empty():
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
	if source_slot>=0:
		_unbind(source,source_slot)
	if not host.is_empty():
		if slots[host][index] != "":
			_unbind(host,index)
		slots[host][index] = uid
	changed.emit()
	return true

func snapshot() -> Dictionary:
	return {"version":1,"slots":slots.duplicate(true),"items":instances.duplicate(true),"next":next_item,
		"queue":queue.duplicate(true),"receipts":receipts.duplicate(true),"refresh":refresh_left,"rng":str(random.state),
		"marks":marks.duplicate(true),"spent":spent.duplicate(true),"spec":specialization,"weight":specialization_weight}

func restore(data: Dictionary) -> void:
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
			slots[host] = ["",""]
			for index in mini(2,saved_slots[key].size()):
				var uid := str(saved_slots[key][index])
				if not instances.has(uid) or equipped.has(uid):
					continue
				var rune: String = instances[uid].rune
				if not supports(host,rune) or (index==0 and rune in SPECIAL) or (index==1 and rune in GENERAL and host not in TWO_GENERAL) or not _uid(host,rune).is_empty():
					continue
				slots[host][index] = uid
				equipped[uid] = true
	for host in hosts:
		if not slots.has(host):
			slots[host] = ["",""]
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
			queue.append({"id":str(row.id),"offers":offers})
			pending[row.id] = true
	marks = data.marks.duplicate(true) if data.get("marks") is Dictionary else {}
	for uid in marks.keys():
		if not equipped.has(uid) or not marks[uid] is Dictionary or not slots.get(marks[uid].get("host",""),[]).has(uid):
			marks.erase(uid)
	spent = data.spent.duplicate(true) if data.get("spent") is Dictionary else {}
	refresh_left = maxi(0,int(data.get("refresh",0)))
	specialization = str(data.get("spec",""))
	specialization_weight = float(data.get("weight",1))
	if data.has("rng"):
		random.state = int(data.rng)
