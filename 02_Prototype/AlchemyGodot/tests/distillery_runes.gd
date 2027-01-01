extends SceneTree

const RUNES := preload("res://scripts/skills/quality_runes.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const FIRE_EXCLUSIONS := {
	1:["reversal","control_time","shatter"],
	2:["burst","bounce","pierce","control_time","rapid","volley","orbit"],
	3:["bounce","reversal","control_time"],
	4:["reversal","control_time"],
	5:["bounce","pierce","control_time","rapid","volley","orbit"],
	6:["burst","bounce","rapid","volley","orbit"],
	7:["bounce","reversal","pierce"],
	8:["bounce","pierce","reversal","rapid","volley","orbit"],
}
# A cast may have several traits. Verify the shipped numbers independently
# of the recipe-family expansion used to build the runtime catalog.
const NATIVE_EXCLUSIONS := {
	"pierce":[111,112,113,114,115,116,117,118,125,126,157],
	"volley":[44,114,115,132,134,153],
	"rapid":[47,49,138],
	"split":[83,174],
	"burst":[120,165],
	"kill_chain":[170],
	"follow":[26,87,96,97],
	"store":[187,188],
	"shot_speed":[80,96],
	"area_up":[47,171,172,173,174,175,176,177,178,179],
}

const ICONS := preload("res://scripts/hd2d/spell_icons.gd")

var failures := 0
var equipment := 0

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		if failures <= 12:
			push_error(label)

func _test_inventory() -> void:
	var kit := RUNES.new()
	for slot in [0,1,2,3]:
		var host := "magic_bolt" if slot==0 else CATALOG.from_number(slot)
		kit.set_hosts([] if slot==0 else [host])
		var pool := kit.compass_choices()
		_check(("tracking" in pool)==(slot==1) and ("collision" in pool)==(slot==2),"draw eligibility: "+host)
		kit.random.seed = 10+slot
		var seen := {}
		for turn in 80:
			var draft := kit._deal([],"",false,{},[],2)
			_check(kit._has_priority(draft),"guaranteed draft: "+host)
			for rune in draft:
				_check(rune in pool,"unsupported draft: "+host+"/"+rune)
				seen[rune] = true
		if slot in [1,2]:
			var key := "tracking" if slot==1 else "collision"
			_check(seen.has(key),"missing offers: "+key)
			var item := kit._create_item(key,3)
			_check(kit.relocate(item,host,0),"equip "+key)
			_check(key not in kit.compass_choices(),"maxed "+key)
			var serial := kit.start_serial(host)
			_check(kit.rank(host,key,serial)==3 and key in kit.casts[serial]._events.path,"bound "+key)
			kit.relocate(item,"",-1)
			_check(kit.rank(host,key)==0 and kit.rank(host,key,serial)==3,"in-flight "+key)
		kit = RUNES.new()
	var old := {"version":4,"slots":{"sk_fireball":["1","2","3"]},"items":{
		"1":{"rune":"focus","level":2},"2":{"rune":"imbue","level":1},"3":{"rune":"crit_chance","level":1}},
		"queue":[{"id":"q","offers":["focus","imbue","quick"],"fixed":"focus","furnace":"imbue"}],
		"forge_cache":{"2/3":["focus","imbue","quick"]},"fixed":"focus","sealed":"imbue",
		"receipts":{"a":{"uid":"1","host":"sk_fireball","rune":"focus"}},"rng":"1234"}
	var before := old.duplicate(true)
	kit.set_hosts(["sk_fireball"])
	kit.restore(old)
	var data := kit.snapshot()
	_check(old==before and data.rng=="1234","read-only migration and RNG")
	_check(data.slots==old.slots and data.items["1"].level==2 and data.items["2"].level==1,"retain UIDs and ranks")
	_check(data.receipts.a.rune==data.items["1"].rune and data.items["1"].rune!=data.items["2"].rune,"receipts and distinct replacements")
	var row: Dictionary = data.queue[0]
	_check(row.fixed==row.offers[0] and row.furnace==row.offers[1] and row.fixed!=row.furnace,"reward references")
	_check(row.offers.size()==3 and data.forge_cache["2/3"].size()==3,"draft and forge retained")
	for retired in ["focus","imbue"]:
		_check(not str(data).contains(retired) and retired not in RUNES.ALL_RUNES,"retired "+retired)
	kit.restore(data)
	_check(data==kit.snapshot(),"migration is stable")
	# A skill with a native split still has its three slots. Restoring an old
	# loadout releases just the incompatible rune, never the owned instance.
	for number in [83,174]:
		var host := CATALOG.from_number(number)
		kit = RUNES.new()
		kit.set_hosts([host])
		var equipped := kit._create_item("quick",1)
		var separate := kit._create_item("split",2)
		var legacy := kit.snapshot()
		_check(legacy.slots.has(host) and not legacy.ten,"normal slots on "+host)
		legacy.slots[host] = [separate,equipped,""]
		kit.restore(legacy)
		_check(kit.slots[host]==["",equipped,""] and kit.reserve_ids()==[separate] and kit.instances[separate].level==2,
			"unmount without losing rank or reshuffling adjacent slots "+host)
		_check("split" not in kit.compass_choices() and not kit.relocate(separate,host,0),"no stale duplicate "+host)

func _test_v5_inventory() -> void:
	var retired := ["film","gather","slowfield","overflow","trap","reserve_damage","gild"]
	var kit := RUNES.new()
	var old := kit.snapshot()
	old.version = 5
	old.rng = "1024"
	old.priority_misses = 2
	old.slots.magic_bolt = ["1","2","3","4","5","6","7","8","9","10"]
	var keys := retired + ["extract","split","quick","film"]
	for i in keys.size():
		var uid := str(i+1)
		old.items[uid] = {"rune":keys[i],"level":1+i%3}
		old.receipts["gain"+uid] = {"uid":uid,"rune":keys[i]}
	old.receipts.cast = {"host":"magic_bolt","rune":"gather","level":2}
	old.queue = [{"id":"test:level:4","offers":["gild","trap","enlarge"],"fixed":"gild","furnace":"trap","revision":3}]
	old.forge_cache = {"1/2":["film","gather","gild"]}
	old.sealed = "trap"
	old.fixed = "reserve_damage"
	old.marks = {"1":{"host":"magic_bolt"}}
	old.spent = {"1":true}
	var source := old.duplicate(true)
	kit.restore(old)
	var data := kit.snapshot()
	_check(data.version == 7 and source == old and data.rng == "1024" and data.priority_misses == 2,"v5 read-only migration, RNG and guarantee")
	_check(data.items.size()==11 and data.slots==old.slots and kit.reserve_ids()==["11"],"v5 all ten sockets and reserve retained")
	for uid in old.items:
		var item: Dictionary = data.items[uid]
		_check(item.level==old.items[uid].level and RUNES.supports("magic_bolt",item.rune),"v5 levels and compatibility "+uid)
		_check(data.receipts["gain"+uid].rune==item.rune,"v5 bag receipt "+uid)
	_check(data.receipts.cast.rune==data.items["2"].rune,"v5 claim without UID")
	_check(data.marks.is_empty() and data.spent.is_empty() and data.sealed=="" and data.fixed in RUNES.ALL_RUNES,"v5 obsolete flags")
	var reward: Dictionary = data.queue[0]
	_check(reward.revision==4 and reward.fixed==reward.offers[0] and reward.furnace==reward.offers[1],"v5 pending reward references")
	for hand in [reward.offers,data.forge_cache["1/2"]]:
		_check(hand.size()==3 and hand.all(func(r): return hand.count(r)==1 and not kit.targets(r).is_empty()),"v5 distinct offers, no capped rune")
	for rune in retired:
		_check(rune not in RUNES.ALL_RUNES and not str(data).contains(rune),"absent retired rune "+rune)
	kit.restore(data)
	_check(kit.snapshot()==data,"migration stable after reload")

func _test_v6_inventory() -> void:
	var attack := CATALOG.from_number(41)
	for number in range(91,101):
		var mist := CATALOG.from_number(number)
		for mixed in [false,true]:
			var kit := RUNES.new()
			kit.set_hosts([mist,attack] if mixed else [mist])
			kit.configure_talents({"c10":1,"w7":1},false,"",false)
			var old := kit.snapshot()
			old.version = 6
			old.rng = "6041"
			old.priority_misses = 2
			old.items = {"1":{"rune":"enlarge","level":2},"2":{"rune":"shrink","level":1},"3":{"rune":"stride","level":1},
				"4":{"rune":"link","level":1},"5":{"rune":"concentrate","level":1}}
			old.slots[mist] = ["1","3","2"]
			old.marks = {"1":{"host":mist}}
			old.receipts = {"quest":{"uid":"1","rune":"enlarge","level":2}}
			old.fixed = "enlarge"
			old.queue = [{"id":"v6:level:2","offers":["enlarge","shrink","quick"],"fixed":"enlarge","furnace":"shrink","revision":4}]
			old.forge_cache = {"4/5":["enlarge","shrink","quick"]}
			old.forge_inputs = ["4","5"]
			var source := old.duplicate(true)
			kit.restore(old)
			var data := kit.snapshot()
			_check(data.version==7 and old==source and data.rng=="6041" and data.priority_misses==2,"v6 immutable migration and pity "+mist)
			_check(data.slots[mist]==["","3",""] and kit.reserve_ids()==["1","2","4","5"] and data.items==old.items,"v6 release only incompatible sizes "+mist)
			_check(data.receipts==old.receipts and data.marks.is_empty(),"v6 no stale activation or duplicate reward "+mist)
			_check(not kit.relocate("1",mist,0) and not kit.relocate("2",mist,2),"v6 cannot return to mist "+mist)
			var reward: Dictionary = data.queue[0]
			_check(reward.fixed==data.fixed and reward.fixed==reward.offers[0] and reward.furnace==reward.offers[1],"v6 flags match replacements "+mist)
			_check(reward.revision==(4 if mixed else 5) and kit.current_offers()==reward.offers,"v6 revealed hand stable "+mist)
			_check(kit.preview_reforge("5","4")==data.forge_cache["4/5"] and kit.snapshot().rng==old.rng,"v6 cached reforge kept without reroll "+mist)
			for hand in [reward.offers,data.forge_cache["4/5"]]:
				_check(hand.size()==3 and hand.all(func(r): return hand.count(r)==1 and not kit.targets(r).is_empty()),"v6 usable choices "+mist)
				_check((hand==old.queue[0].offers)==mixed,"v6 only replace unsupported offers "+mist)
			kit.restore(data)
			_check(kit.snapshot()==data,"v7 stable after reload "+mist)
			if mixed:
				_check(kit.relocate("1",attack,0) and kit.relocate("2",attack,1) and kit.rank(attack,"enlarge")==2,"v6 stored sizes still usable "+mist)

func _initialize() -> void:
	_test_inventory()
	_test_v5_inventory()
	_test_v6_inventory()
	_check(RUNES.tier_hint("pierce",2,"sk_fireball_v5")=="沿途伤害85%" and RUNES.tier_hint("pierce",2) != "沿途伤害85%","wire damage hint")
	_check("再炸" in RUNES.pair_hint("reversal","pierce","sk_fireball_v5"),"wire return hint")
	_check(CATALOG.ids().size() == 200, "skill count")
	_check(RUNES.ALL_RUNES.size() == 36, "rune count")
	for level in [1,2,3]:
		_check(is_equal_approx(RUNES.stat_bonus("enlarge",level),[.25,.4,.55][level-1]),"size up tier")
		_check(is_equal_approx(RUNES.stat_bonus("shrink",level),[.2,.3,.4][level-1]),"size down tier")
	var seen_icons := {}
	var seen_runes := {}
	var kit := RUNES.new()
	kit.set_hosts([])
	_check(kit.slots.magic_bolt.size() == 10, "ten empty-loadout sockets")
	_check(kit.relocate(kit._create_item("enlarge",1),"magic_bolt",0) and kit.relocate(kit._create_item("shrink",2),"magic_bolt",1),"bolt supports simultaneous size changes")
	for id: String in CATALOG.ids():
		var n := CATALOG.number(id)
		_check(CATALOG.from_number(n) == id, id)
		var expected_damage := not (n in range(91,101) or n in range(141,151) or n >= 181)
		_check(RUNES.supports(id,"damage_up") == expected_damage, "damage: "+id)
		var projectile := n <= 10 or n in range(71,81) or n in range(111,131) or n in range(151,171)
		_check(RUNES.supports(id,"orbit") == (projectile and n not in [2,5,6,8,74,80,128,168]), "orbit: "+id)
		for key in NATIVE_EXCLUSIONS:
			if n in NATIVE_EXCLUSIONS[key]:
				_check(not RUNES.supports(id,key),"native trait: "+id+"/"+key)
		if n in [8,74,80,128,133]:
			for key in ["pierce","bounce","reversal","volley","rapid","orbit"]:
				_check(not RUNES.supports(id,key),"fixed location: "+id+"/"+key)
		var controlled := n in [37,105,156,184,190] or n in range(91,101)
		_check(RUNES.supports(id,"control_time")==controlled,"native control: "+id)
		for key in ["enlarge","shrink"]:
			_check(RUNES.supports(id,key)==expected_damage and (id in RUNES.WHITELIST[key])==expected_damage,"attack size: "+id+"/"+key)
		if n in range(41,51) or n in range(131,141):
			_check(not RUNES.supports(id,"rapid") and not RUNES.supports(id,"volley"),"no secondary ray projectiles: "+id)
		if n==180:
			_check(RUNES.supports(id,"area_up"),"pulse width")
		_check(RUNES.supports(id,"tracking")==(n==1),"tracking: "+id)
		_check(RUNES.supports(id,"collision")==(n==2),"collision: "+id)
		if n<=10:
			for key in ["bounce","reversal","shatter","burst","pierce","rapid","volley","orbit"]:
				_check(RUNES.supports(id,key)==(key not in FIRE_EXCLUSIONS.get(n,[])),"fire: "+id+"/"+key)
		if n==168:
			_check(RUNES.supports(id,"area_up"),"star field area")
			for key in ["pierce","bounce","volley","reversal","rapid","orbit","shot_speed","follow"]:
				_check(not RUNES.supports(id,key),"stationary field cannot use "+key)
		var field := n in range(21,31) or n in range(81,101) or n == 186
		_check(RUNES.supports(id,"follow") == (field and n not in NATIVE_EXCLUSIONS.follow), "follow: "+id)
		_check(RUNES.supports(id,"pin") == (n == 147), "pin: "+id)
		var glyph := ICONS.glyph(id)
		_check(glyph != null, "icon: "+id)
		if glyph != null:
			var mark := glyph.get_image()
			_check(mark != null and not mark.is_invisible(), "blank icon: "+id)
			if mark:
				var key := hash(mark.get_data())
				_check(not seen_icons.has(key), "duplicate icon: "+id)
				seen_icons[key] = id
		_check(ICONS.flask(id) != null, "flask: "+id)
		kit = RUNES.new()
		kit.set_hosts([id])
		_check(kit.hosts == [id] and kit.slots[id].size() == 3 and not kit.slots.has("magic_bolt"), "slots: "+id)
		var pool := kit.compass_choices()
		for rune: String in RUNES.ALL_RUNES:
			var allowed := RUNES.supports(id,rune)
			_check((rune in pool) == allowed, "pool: "+id+"/"+rune)
			var item := kit._create_item(rune,1)
			var equipped := kit.relocate(item,id,0)
			_check(equipped == allowed, "equip: "+id+"/"+rune)
			if equipped:
				equipment += 1
				seen_runes[rune] = true
				_check(kit.rank(id,rune) == 1, "bound: "+id+"/"+rune)
				_check(kit.relocate(item,"",-1), "remove: "+id+"/"+rune)
		var routes := RUNES.recommendations(id)
		_check(routes.size() == 2, "presets: "+id)
		for pair: Array in routes:
			_check(pair.size()==2 and pair[0] != pair[1], "pair: "+id)
			for rune in pair:
				_check(RUNES.supports(id,rune), "invalid preset: "+id+"/"+rune)
	_check(seen_runes.size()==36, "unreachable rune")
	print("distillery_runes: hosts=%d icons=%d pairs=%d allowed=%d errors=%d" % [
		CATALOG.ids().size(),seen_icons.size(),CATALOG.ids().size()*RUNES.ALL_RUNES.size(),equipment,failures])
	quit(1 if failures else 0)
