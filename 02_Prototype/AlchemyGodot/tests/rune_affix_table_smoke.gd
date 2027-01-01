extends SceneTree

const Catalog := preload("res://scripts/skills/quality_rune_catalog.gd")
const Kit := preload("res://scripts/skills/quality_runes.gd")
const Affixes := preload("res://scripts/skills/combat_affix_table.gd")
const NEEDLE := "sk_soul_needle"
const MIST := "sk_mist_flask"
const GUEST := "sk_renewal_flask"
const BOLT := "magic_bolt"
var checked := 0
var failed := 0


func _check(ok: bool, reason: String) -> void:
	checked += 1
	if not ok:
		failed += 1
		push_error(reason)


func _initialize() -> void:
	_check_catalog()
	_check_binding()
	_check_lookup()
	print("rune_affix_table_smoke %d/%d" % [checked - failed, checked])
	quit(1 if failed else 0)


func _check_catalog() -> void:
	var table := Catalog.TABLE
	_check(table.validate().is_empty(), "invalid rune resource")
	_check(table.compile_index() and table.by_id.size() == 36, "incomplete rune index")
	_check(Catalog.GENERAL + Catalog.SPECIAL == Catalog.ALL_RUNES, "draft order")
	_check(Catalog.PRIORITY_RUNES.size() == 10, "priority pool")
	_check(Catalog.chain_limit(1) == 4 and Catalog.chain_limit(3) == 6, "level data")
	var last_slot := -1
	for rune in Catalog.ALL_RUNES:
		var slot: int = table.by_id[rune].pool_slot
		_check(slot > last_slot and slot not in [2,3,5,9,16,19,20,21,38], "%s stable draft slot" % rune)
		last_slot = slot
	var hosts: Array = Catalog.CHART.SKILLS.keys() + [BOLT]
	for row: Dictionary in table.rows:
		var id: String = row.id
		_check(row == table.by_id[id] and id in table.by_effect[row.effect], id)
		_check(id in Catalog.ALL_RUNES, "%s draft pool" % id)
		for tag in row.tag:
			_check(id in table.by_tag[tag], "%s tag %s" % [id, tag])
		for event in row.trigger:
			_check(id in table.by_trigger[event], "%s event %s" % [id, event])
		for host in row.get("except", []):
			_check(host in hosts and host not in row.get("hosts", []), "%s excluded host %s" % [id, host])
		if "damage_only" in row.tag:
			var attacks := hosts.filter(func(host): return host not in Catalog.NO_DAMAGE and host not in row.get("except", []))
			_check(Catalog.WHITELIST.get(id,[]) == attacks, "%s common attack whitelist" % id)
		for host in hosts:
			var expected: bool = "general" in row.tag or host in row.get("hosts", [])
			expected = expected or ("damage_only" in row.tag and host not in Catalog.NO_DAMAGE)
			expected = expected and host not in row.get("except", [])
			_check(Catalog.supports(host, id) == expected, "%s support %s" % [id, host])
	var bad := Affixes.new()
	bad.rows.append({"id": "x", "trigger": ["hit"], "effect": "burst", "tag": ["general"]})
	bad.rows.append(bad.rows[0].duplicate(true))
	bad.rows[1].trigger.clear()
	_check(bad.validate().size() >= 2, "duplicate id and missing trigger not caught")


func _check_binding() -> void:
	var kit := Kit.new()
	kit.set_hosts([NEEDLE, MIST])
	var pierce := kit._create_item("pierce", 2)
	var stride := kit._create_item("stride", 1)
	var extract := kit._create_item("extract", 1)
	_check(kit.relocate(pierce, NEEDLE, 0), "equip pierce")
	_check(kit.relocate(stride, NEEDLE, 1), "equip stride")
	_check(kit.relocate(extract, NEEDLE, 2), "equip extract")
	var serial := kit.start_serial(NEEDLE)
	_check(kit.casts[serial]._events.get("path") == ["pierce"], "active path")
	_check(kit.event_hosts("walk") == [NEEDLE] and kit.event_hosts("xp") == [NEEDLE], "listeners")
	kit.instances[pierce].level = 3
	kit.changed.emit()
	_check(kit.rank(NEEDLE, "pierce") == 3 and kit.rank(NEEDLE, "pierce", serial) == 2, "in-flight rank")
	kit.set_borrowed_host(NEEDLE, GUEST)
	_check(kit.rank(GUEST, "pierce") == 0 and kit.rank(GUEST, "stride") == 1, "borrowed host filter")
	_check(kit.event_hosts("xp") == [GUEST], "borrowed host listeners")
	kit.set_borrowed_host("", "")
	_check(kit.relocate(stride, MIST, 1) and kit.event_hosts("walk") == [MIST], "transfer")
	_check(kit.relocate(pierce, "", -1) and kit.rank(NEEDLE, "pierce") == 0, "detach")
	_check(kit.casts[serial]._events.get("path") == ["pierce"], "detachment changed in-flight events")
	var data := kit.snapshot()
	_check(kit.relocate(stride, "", -1) and kit.event_hosts("walk").is_empty(), "stale listeners")
	kit.restore(data)
	_check(kit.event_hosts("walk") == [MIST] and kit.event_hosts("xp") == [NEEDLE], "restore")


func _scan_rank(kit: Kit, id: String) -> int:
	for uid in kit.slots[BOLT]:
		if kit.instances.has(uid) and kit.instances[uid].rune == id:
			return int(kit.instances[uid].level)
	return 0


func _check_lookup() -> void:
	var kit := Kit.new()
	kit.set_hosts([])
	var socket := 0
	for id in Catalog.ALL_RUNES:
		if Catalog.supports(BOLT, id):
			_check(kit.relocate(kit._create_item(id, 1), BOLT, socket), "bolt slot %d" % socket)
			socket += 1
			if socket == 10:
				break
	_check(socket == 10, "empty loadout capacity")
	var indexed := 0
	var baseline := 0
	var ids: Array = Catalog.ALL_RUNES
	kit.rank(BOLT, "split")
	var start := Time.get_ticks_usec()
	for i in 20000:
		indexed += kit.rank(BOLT, ids[i % ids.size()])
	var elapsed := Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	for i in 20000:
		baseline += _scan_rank(kit, ids[i % ids.size()])
	var scan := Time.get_ticks_usec() - start
	_check(baseline > 0 and baseline == indexed, "socket lookup mismatch")
	print("bolt 10 slots 20000 mixed rank lookups indexed_us=%d scan_us=%d" % [elapsed, scan])
