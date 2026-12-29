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

func _initialize() -> void:
	_test_inventory()
	_check(RUNES.tier_hint("pierce",2,"sk_fireball_v5")=="沿途伤害85%" and RUNES.tier_hint("pierce",2) != "沿途伤害85%","wire damage hint")
	_check("再炸" in RUNES.pair_hint("reversal","pierce","sk_fireball_v5"),"wire return hint")
	_check(CATALOG.ids().size() == 200, "skill count")
	_check(RUNES.ALL_RUNES.size() == 41, "rune count")
	var seen_icons := {}
	var seen_runes := {}
	var kit := RUNES.new()
	kit.set_hosts([])
	_check(kit.slots.magic_bolt.size() == 10, "ten empty-loadout sockets")
	for id: String in CATALOG.ids():
		var n := CATALOG.number(id)
		_check(CATALOG.from_number(n) == id, id)
		var expected_damage := not (n in range(91,101) or n in range(141,151) or n >= 181)
		_check(RUNES.supports(id,"damage_up") == expected_damage, "damage: "+id)
		_check(RUNES.supports(id,"orbit") == ((n <= 10 and n not in [2,5,6]) or n in range(71,81) or n in range(111,131) or (n in range(151,171) and n!=168)), "orbit: "+id)
		_check(RUNES.supports(id,"tracking")==(n==1),"tracking: "+id)
		_check(RUNES.supports(id,"collision")==(n==2),"collision: "+id)
		if n<=10:
			for key in ["bounce","reversal","control_time","shatter","burst","pierce","rapid","volley","orbit"]:
				_check(RUNES.supports(id,key)==(key not in FIRE_EXCLUSIONS.get(n,[])),"fire: "+id+"/"+key)
		if n==168:
			_check(RUNES.supports(id,"area_up"),"star field area")
			for key in ["pierce","bounce","volley","reversal","rapid","orbit","shot_speed","follow"]:
				_check(not RUNES.supports(id,key),"stationary field cannot use "+key)
		_check(RUNES.supports(id,"follow") == (n in range(21,31) or n in range(81,101) or n == 186), "follow: "+id)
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
		for rune: String in RUNES.ALL_RUNES:
			var allowed := RUNES.supports(id,rune)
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
	_check(seen_runes.size()==41, "unreachable rune")
	print("distillery_runes: hosts=%d icons=%d pairs=%d allowed=%d errors=%d" % [
		CATALOG.ids().size(),seen_icons.size(),CATALOG.ids().size()*RUNES.ALL_RUNES.size(),equipment,failures])
	quit(1 if failures else 0)
