extends SceneTree

const STORE := preload("res://scripts/run/profile_store.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const MAT := preload("res://data/materials/material_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const GOODS := preload("res://scripts/alchemy/workshop_catalog.gd")
const GATHER := preload("res://scripts/alchemy/quality_gathering.gd")
const WORKBENCH := preload("res://scenes/workbench_ui.tscn")
const ENTRY := preload("res://scenes/entry_select_ui.tscn")

var failures: Array[String] = []
var checks := 0

class FailingStore extends STORE:
	func save_profile() -> bool:
		return false

func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures.append(label)
		push_error(label)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_retired_skills()
	var cfg := ConfigFile.new()
	var p := STORE.new()
	p.setup(cfg)
	check(MAT.ids().size() == 16 and CATALOG.ids().size() == 44,"catalog counts")
	check(p.quality_loadout() == [FORGE.SEED_SKILL] and p.quality_skill_stock() == {FORGE.SEED_SKILL:1},"new profile")
	for id in CATALOG.ids():
		var r := FORGE.recipe(id)
		check(not r.is_empty() and r.main != r.aux and MAT.ids().has(r.main) and MAT.ids().has(r.aux),"valid inputs: "+id)
		check(FORGE.match_materials(r.main,r.aux) == id and FORGE.match_materials(r.aux,r.main) == id,"both orders resolve only this skill: "+id)
	check(FORGE.match_materials("dew","dew") == "" and FORGE.match_materials("copper_filings","shell_lime") == "" and FORGE.match_materials("","dew") == "","invalid mixtures have no output")
	var thunder := FORGE.TEACH_SKILL
	check(FORGE.preview(p,thunder).rate == 90,"pre-teaching chance")
	cfg.set_value("story_workbench","progress",{"version":1,"facts":{"c01_cleared":true}})
	p.material_inventory.fire_powder = 1
	p.material_inventory.dew = 1
	var rec := FORGE.brew(p,thunder,0,1)
	check(rec.get("learned",false) and p.material_count("fire_powder") == 0 and p.material_count("dew") == 0,"teaching guarantee")
	check(p.has_crafted_skill(thunder) and not p.has_crafted_skill(FORGE.SEED_SKILL),"first brew unlocks only its actual product")
	check(FORGE.brew(p,thunder,0,1) == rec and p.quality_skill_stock()[thunder] == 1,"replayed receipt")
	check(not p.set_quality_loadout([thunder,thunder]) and p.set_quality_loadout([]) and p.quality_loadout().is_empty(),"empty loadout allowed and duplicates rejected")
	check(p.set_quality_loadout([thunder,FORGE.SEED_SKILL]) and p.quality_loadout()[0] == thunder,"persist skill order")
	check(p.set_tracked_quality_material("slag") and p.tracked_quality_material() == "slag" and p.set_tracked_quality_material("glow_mycelium") and not p.set_tracked_quality_material("ember_core"),"track restrictions")
	for id in MAT.ids():
		p.material_inventory[id] = 200
	var epic := "sk_vital_scales"
	var base := FORGE.recipe(epic)
	var failed := 0
	var tries := 0
	while tries < 40 and failed < 3:
		var last := FORGE.preview(p,epic)
		if last.stock > 0:
			break
		var rng := RandomNumberGenerator.new()
		p.workshop.seed = tries
		rng.seed = ("%s:quality:%s:%s" % [tries,epic,last.sequence]).hash()
		tries += 1
		if rng.randf() < float(last.rate)/100.0:
			continue
		var before_main := p.material_count(base.main)
		var before_aux := p.material_count(base.aux)
		rec = FORGE.brew(p,epic,0,last.sequence)
		check(not rec.learned and not p.has_crafted_skill(epic) and not CATALOG.title(epic) in rec.message and p.material_count(base.main) == before_main-1 and p.material_count(base.aux) == before_aux,"failure costs")
		failed += 1
	check(failed == 3 and FORGE.preview(p,epic).rate == 100,"fourth brew guarantee")
	for count in 7:
		cfg.set_value("quality_skills","pity",{epic:3})
		var q := FORGE.preview(p,epic)
		check(FORGE.brew(p,epic,count,q.sequence).learned and p.quality_skill_stock()[epic] == count+1,"successful batch adds one more copy: "+str(count))
	check(FORGE.preview(p,epic).ready and FORGE.preview(p,epic).stock == 7,"more than five copies are allowed")
	var before_invalid := p.quality_skill_stock()
	check(not p.reserve_quality_skills([epic,"no_such_skill"]) and p.quality_skill_stock() == before_invalid,"invalid last slot rejects entire reservation")
	check(not p.reserve_quality_skills([epic,epic]) and p.quality_skill_stock() == before_invalid,"duplicates cannot consume a partial party")
	check(p.reserve_quality_skills([thunder,FORGE.SEED_SKILL]) and not p.quality_skill_stock().has(thunder),"last copies leave the warehouse")
	p.setup(cfg)
	check(p.has_crafted_skill(thunder) and not p.quality_skill_stock().has(FORGE.SEED_SKILL) and not FORGE.preview(p,thunder).teaching,"reloading empty slots grants neither a starter nor another teaching guarantee")
	p.save.set_value("quality_skills","pity",{thunder:3})
	var again := FORGE.preview(p,thunder)
	check(again.stock == 0 and FORGE.brew(p,thunder,0,again.sequence).learned and p.quality_skill_stock()[thunder] == 1,"known depleted skill can be crafted again")
	var failing := FailingStore.new()
	failing.setup(ConfigFile.new())
	failing.material_inventory.fire_powder = 2
	failing.material_inventory.dew = 2
	failing.save.set_value("quality_skills","pity",{thunder:3})
	var pre := failing.snapshot()
	check(not FORGE.brew(failing,thunder,0,1).ok and failing.snapshot() == pre,"failed disk write rolls back entire craft")
	check(not failing.set_tracked_quality_material("mist_moss") and failing.snapshot() == pre,"failed tracking write rolls back")
	check(GOODS.quality_entry_item("fire_ring") and not GOODS.quality_entry_item("split~fine"),"supplies and runes are distinct")
	await _exercise_codex()
	_check_known_build()
	_check_grants_and_success_receipts()
	var pool := GATHER.LANDMARKS
	check(pool.size() == 8,"natural gathering landmarks")
	# Five campaign areas and the separate patrol all supply workshop materials.
	for route in ["greyford_01","trade_road_02","manor_03","pilgrimage_04","capital_05","patrol_c02"]:
		var materials: Array = GATHER.ROUTES.get(route,[])
		check(materials.size() == 2 and materials.all(func(id):return pool.has(id)),"gathering route "+route)
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and not args[0].begins_with("--"):
		_disk_migration(args[0])
	print("QUALITY_WORKSHOP checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)

func _choose(page, id: String) -> void:
	for index in page.list.item_count:
		if page.list.get_item_metadata(index) == id:
			page.list.select(index)
			page.list.item_selected.emit(index)
			return
	check(false,"skill available in list: "+id)

func _exercise_codex() -> void:
	var p := STORE.new()
	p.setup(ConfigFile.new())
	p.material_inventory.fire_powder = 4
	p.material_inventory.dew = 4
	p.save.set_value("story_workbench","progress",{"version":1,"facts":{"c01_cleared":true}})
	var station = WORKBENCH.instantiate()
	root.add_child(station)
	station.setup(null,p)
	station.open()
	await process_frame
	var page = station.skill_page
	check(station.get_node("%Codex").is_visible_in_tree() and not page.visible and station.material_rows.size() == MAT.ids().size(),"open directly at materials and furnace")
	station.get_node("%Codex").pressed.emit()
	check(page.is_visible_in_tree() and page.list.item_count == CATALOG.ids().size(),"gallery contains all skills")
	for index in page.list.item_count:
		check(page.list.get_item_text(index) == "？？？","fresh gallery hides title "+str(index))
	_choose(page,FORGE.SEED_SKILL)
	check(page.title.text == "？？？" and page.costs.text.is_empty() and not page.recipe_button.visible and page.equip_button.disabled,"unknown entry with a granted level hides its recipe")
	check(page.slots.get_child(0).text.contains("？？？") and not page.reaction_title.text.contains("魂针") and not page.goal_button.visible,"codex slots, preview and recommendations hide the granted skill")
	page.hint_button.pressed.emit()
	check("魔法碎片" in page.costs.text and "风晶" in page.costs.text and not "魂针" in page.costs.text,"optional anonymous ingredient hint")
	page.filter.select(1)
	page._filter_changed(0)
	check(page.list.item_count == 0 and page.current.is_empty(),"filter only exposes discovered records")
	page.back_button.pressed.emit()
	station.material_rows.dew.button.pressed.emit()
	station.material_rows.fire_powder.button.pressed.emit()
	check("？？？" in station.get_node("%Forecast").text and not station.get_node("%Brew").disabled,"undiscovered forecast is anonymous")
	station.get_node("%Brew").pressed.emit()
	station._process(1.0)
	station._skip()
	station._process(2.4)
	station._process(1.8)
	station._return_to_recipe()
	check(p.has_crafted_skill(FORGE.TEACH_SKILL) and p.material_count("dew")==3 and "闪电瓶" in station.get_node("%Feedback").text,"confirm produces a real skill and reveals it once")
	station.get_node("%Codex").pressed.emit()
	_choose(page,FORGE.TEACH_SKILL)
	check("闪电瓶" in page.title.text and not page.detail.text.is_empty() and "露水" in page.costs.text and page.recipe_button.visible,"first success opens description and known recipe")
	var before := p.snapshot()
	page.recipe_button.pressed.emit()
	check(not page.visible and station.selected_skill == FORGE.TEACH_SKILL and "闪电瓶" in station.get_node("%Forecast").text and p.snapshot()==before,"known recipe fills the pot without charging materials")
	station.close()
	station.free()
	var entry = ENTRY.instantiate()
	root.add_child(entry)
	entry.setup(null,p)
	entry.open()
	entry.confirm_button.pressed.emit()
	page = entry.skill_page
	check(page.visible and page.cards.size() == 2,"entry lists crafted and granted skills")
	check("魂针" in page.cards[FORGE.SEED_SKILL].tooltip_text and page.draft == [FORGE.SEED_SKILL], "granted soul needle keeps its true name and equips at departure")
	page.cards[FORGE.TEACH_SKILL].pressed.emit()
	check(page.draft == [FORGE.SEED_SKILL,FORGE.TEACH_SKILL], "click appends the newly crafted skill")
	page.slots[1].pressed.emit()
	page.slots[0].pressed.emit()
	check(page.draft == [FORGE.TEACH_SKILL,FORGE.SEED_SKILL] and p.quality_loadout() == [FORGE.SEED_SKILL],"swap changes the draft only")
	entry._cancel()
	check(entry.visible and not page.visible and entry.destination_title.is_visible_in_tree(),"return to departure")
	entry.confirm_button.pressed.emit()
	check(page.draft == [FORGE.TEACH_SKILL,FORGE.SEED_SKILL] and p.snapshot() == before, "the draft survives a return to destinations without saving or charging")
	entry.free()
	check(p.reserve_quality_skills([FORGE.TEACH_SKILL]),"use the final salt copy")
	var book = WORKBENCH.instantiate()
	root.add_child(book)
	book.setup(null,p)
	book.open()
	book.get_node("%Codex").pressed.emit()
	page = book.skill_page
	_choose(page,FORGE.TEACH_SKILL)
	check("闪电瓶" in page.title.text and "库存 0" in page.costs.text and page.recipe_button.visible, "depleted skill keeps its revealed recipe in the codex")
	page.recipe_button.pressed.emit()
	check(book.selected_skill == FORGE.TEACH_SKILL and book.forecast.ready and book.forecast.stock == 0, "refill a depleted recipe from its codex entry")
	book.free()

func _check_retired_skills() -> void:
	const BATTLE := preload("res://scripts/run/quality_battle.gd")
	var old := CATALOG.RETIRED_LAMP
	check(CATALOG.title(old).is_empty() and FORGE.recipe(old).is_empty() and FORGE.match_materials("fire_powder","copper_filings").is_empty(),"no retired recipe or catalog item")
	check(CATALOG.recipe_index("sk_ember_flail")==8 and CATALOG.quality("sk_roasting_sieve")=="epic","no shifted recipes")
	var cfg := ConfigFile.new()
	cfg.set_value("quality_skills","version",STORE.QUALITY_SAVE_VERSION)
	cfg.set_value("quality_skills","stock",{old:2,"sk_carbon_paper":3,"sk_roasting_sieve":1})
	cfg.set_value("quality_skills","loadout",["sk_carbon_paper",old,"sk_roasting_sieve"])
	var profile := STORE.new()
	profile.setup(cfg)
	profile.setup(cfg)
	check(profile.material_count("fire_powder")==10 and profile.material_count("copper_filings")==6,"refund the old recipe exactly once")
	check(profile.quality_loadout()==["sk_carbon_paper","sk_roasting_sieve"] and profile.quality_skill_stock()=={"sk_carbon_paper":3,"sk_roasting_sieve":1},"existing crafted skills retain stock and order")
	var original := {"planned":["sk_copper_stamp",old,"sk_soul_needle","sk_crystal_spring","sk_spirit_gel"],"runes":{"slots":{old:["1"]}}}
	var updated := BATTLE.compatible_roster(original)
	check(updated.planned[1]=="sk_furnace_lens" and updated.runes.slots["sk_furnace_lens"]==["1"] and original.planned[1]==old,"restore same-family unused skill and keep rune bindings")
	check(BATTLE.compatible_roster(updated)==updated,"repeat load is stable")

	var weir := CATALOG.RETIRED_WEIR
	check(CATALOG.title(weir).is_empty() and FORGE.recipe(weir).is_empty() and FORGE.match_materials("dew","poison_sac").is_empty(), "retired weir no longer appears in recipes")
	var previous := ConfigFile.new()
	previous.set_value("quality_skills","version",STORE.QUALITY_SAVE_VERSION)
	previous.set_value("quality_skills","stock",{weir:2,old:1,"sk_flow_baffle":1})
	previous.set_value("quality_skills","loadout",[old,weir,"sk_flow_baffle"])
	var migrated := STORE.new()
	migrated.setup(previous)
	migrated.setup(previous)
	check(migrated.material_count("dew")==10 and migrated.material_count("poison_sac")==6 and migrated.material_count("fire_powder")==5, "retired recipes refund once even when both exist")
	check(migrated.quality_loadout()==["sk_flow_baffle"] and migrated.quality_skill_stock()=={"sk_flow_baffle":1}, "bubble inherits plate stock and position")
	var restored := BATTLE.compatible_roster({"planned":[old,weir,"sk_corrosive_flask","sk_flow_baffle"], "runes":{"slots":{weir:["4"]}}})
	check(restored.planned==["sk_copper_stamp","sk_gravity_stone","sk_corrosive_flask","sk_flow_baffle"] and restored.runes.slots.sk_gravity_stone==["4"],"compatible active expedition keeps existing family, order and sockets")

	var blade := CATALOG.RETIRED_BLADE
	check(CATALOG.title(blade).is_empty() and FORGE.recipe(blade).is_empty() and FORGE.match_materials("earth_core","copper_filings").is_empty(), "retired blade has no recipe or gallery entry")
	check(CATALOG.recipe_index("sk_mica_armor")==9 and CATALOG.quality("sk_iceland_prism")=="fine","crystal recipe indices stay fixed")
	var stock := ConfigFile.new()
	stock.set_value("quality_skills","version",STORE.QUALITY_SAVE_VERSION)
	stock.set_value("quality_skills","stock",{blade:2,"sk_mica_armor":1})
	stock.set_value("quality_skills","loadout",[blade,"sk_mica_armor"])
	var refunded := STORE.new()
	refunded.setup(stock)
	refunded.setup(stock)
	check(refunded.material_count("earth_core")==12 and refunded.material_count("copper_filings")==6,"refund unused blades once at original recipe cost")
	check(refunded.quality_loadout()==["sk_mica_armor"] and refunded.quality_skill_stock()=={"sk_mica_armor":1},"no retired bottle in the saved loadout")
	var roster := ["sk_iceland_prism","sk_soul_needle","sk_fire_oil","sk_dew_tonic",blade]
	var resumed := BATTLE.compatible_roster({"planned":roster,"runes":{"slots":{blade:["2"]},"marks":{"2":{"host":blade}}},
		"last":{"members":roster.duplicate()},"catalyst":{"type":"star","source":blade,"target":"sk_copper_stamp"}})
	check(resumed.planned[4]=="sk_quartz_reed" and resumed.runes.slots.sk_quartz_reed==["2"] and BATTLE.compatible_roster(resumed)==resumed, "paid expedition retains order, family, sockets and unique skills")
	check(resumed.runes.marks["2"].host=="sk_quartz_reed" and resumed.last.members==resumed.planned and resumed.catalyst.source=="sk_quartz_reed", "rune, active resonance and catalyst follow the substitute")
	roster[4] = "sk_copper_stamp"
	var pending := BATTLE.compatible_roster({"planned":roster,"catalyst":{"type":"crystal","source":"sk_copper_stamp","target":blade}})
	check(pending.catalyst.target=="sk_quartz_reed" and pending.planned==roster,"unspent catalyst points to an available crystal of equal quality")
	var borrowed := BATTLE.saved_slot_order({"version":BATTLE.VERSION,"planned":roster,"temporary_skill":blade})
	check(borrowed[4]=="sk_quartz_reed" and roster[4]=="sk_copper_stamp","borrowed retired skill gets a legal replacement without changing the paid roster")

	var wax := CATALOG.RETIRED_WAX
	check(CATALOG.title(wax).is_empty() and FORGE.recipe(wax).is_empty() and FORGE.match_materials("magic_shard","shell_lime").is_empty(), "retired wax has no recipe or gallery entry")
	check(CATALOG.recipe_index("sk_feather_draught")==10 and CATALOG.recipe_index("sk_dual_chamber_needle")==11, "aether keeps its recipe indices")
	var bottles := ConfigFile.new()
	bottles.set_value("quality_skills","version",STORE.QUALITY_SAVE_VERSION)
	bottles.set_value("quality_skills","stock",{wax:2, "sk_tuning_fork":1})
	bottles.set_value("quality_skills","loadout",[wax,"sk_tuning_fork"])
	var returned := STORE.new()
	returned.setup(bottles)
	returned.setup(bottles)
	check(returned.material_count("magic_shard")==14 and returned.material_count("shell_lime")==6, "refund unused wax at its original cost exactly once")
	check(returned.quality_loadout()==["sk_tuning_fork"] and returned.quality_skill_stock()=={"sk_tuning_fork":1}, "remove only the retired bottle")
	var expedition := ["sk_spirit_gel","sk_frost_powder","sk_fire_oil","sk_dew_tonic",wax]
	var paid := BATTLE.compatible_roster({"planned":expedition,"runes":{"slots":{wax:["1","2"]},
		"items":{"1":{"rune":"split","level":1},"2":{"rune":"burst","level":1}}},
		"catalyst":{"type":"star","source":wax,"target":"sk_copper_stamp"}})
	check(paid.planned[4]=="sk_tuning_fork" and expedition[4]==wax and paid.catalyst.source=="sk_tuning_fork", "paid wax keeps its slot and catalyst source")
	var sockets := BATTLE.RUNES.new()
	sockets.set_hosts(paid.planned)
	sockets.restore(paid.runes)
	check(sockets.slots.sk_tuning_fork[0]=="1" and sockets.reserve_ids()==["2"], "retired wax preserves fitting runes and reserves incompatible ones")
	expedition[0] = "sk_tuning_fork"
	expedition[4] = "sk_copper_stamp"
	var redirected := BATTLE.compatible_roster({"planned":expedition,"catalyst":{"type":"aether","source":"sk_copper_stamp","target":wax}})
	check(redirected.catalyst.target=="sk_pulse_bandage" and redirected.planned==expedition, "wax catalyst resolves to an unused fine aether skill")
	var guest := BATTLE.saved_slot_order({"version":BATTLE.VERSION,"planned":expedition,"temporary_skill":wax})
	check(guest[4]=="sk_pulse_bandage" and expedition[4]=="sk_copper_stamp", "retired aether guest preserves the fifth paid skill")

func _check_known_build() -> void:
	var cfg := ConfigFile.new()
	var ranks := {}
	for id in CATALOG.ids():
		ranks[id] = 2
	cfg.set_value("quality_skills","levels",ranks)
	var p := STORE.new()
	p.setup(cfg)
	var draft := ["sk_thunder_salt","sk_copper_stamp","sk_soul_needle","sk_mist_flask","sk_frost_powder"]
	p.set_quality_loadout(draft)
	var page := preload("res://scripts/alchemy/quality_workshop_panel.gd").new()
	root.add_child(page)
	page.open(p,true)
	for family in range(1,5):
		for grade in range(1,4):
			page.filter.select(family)
			page.quality_filter.select(grade)
			page._filter_changed(0)
			var counts := [6,3,2]
			check(page.list.item_count == counts[grade-1],"discovered count for %d/%d" % [family,grade])
	check(not page.goal.is_empty(),"known recipe suggests an alternative resonance")
	if page.goal.is_empty():
		page.free()
		return
	var candidate := draft.duplicate()
	candidate[int(page.goal.slot)] = page.goal.id
	var reactions := preload("res://scripts/run/quality_reactions.gd")
	var old_recipe: Dictionary = reactions.preview(draft)
	var new_recipe: Dictionary = reactions.preview(candidate)
	check(old_recipe.kind != new_recipe.kind and page.goal.text.contains(new_recipe.label),"suggestion names a reachable different resonance")
	page._filter_goal()
	page._select_slot(int(page.goal.slot))
	check(page.resonance_preview.text.contains(new_recipe.label) and page.reaction_title.text.contains(old_recipe.label),"known replacement previews both changed reactions")
	check(page.draft == draft and page.slots.get_child_count() == 5,"preview leaves five-slot build intact")
	page.free()

func _check_grants_and_success_receipts() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(STORE.SAVE_SECTION_RECIPES, "states", {"recipe_burst": STORE.RECIPE_STATE_FOUND})
	cfg.set_value(STORE.SAVE_SECTION_ABILITY, "burst~fine", 1)
	var profile := STORE.new()
	profile.setup(cfg)
	check(profile.quality_skill_stock().get(FORGE.TEACH_SKILL) == 1 and not profile.has_crafted_skill(FORGE.TEACH_SKILL), "old rune credit grants salt but does not discover its new recipe")
	check(not profile.has_crafted_skill(FORGE.SEED_SKILL), "gifted level-one needle is not a brew")
	# Simulate the last schema, which stored learned levels and one final brew receipt.
	cfg.set_value("quality_skills", "version", 1)
	cfg.erase_section_key("quality_skills", "stock")
	cfg.erase_section_key("quality_skills", "crafted")
	cfg.set_value("quality_skills", "receipt", {"ok":true, "learned":true, "skill":FORGE.TEACH_SKILL})
	cfg.set_value("quality_skills", "levels", {FORGE.TEACH_SKILL:1, FORGE.SEED_SKILL:2})
	profile.setup(cfg)
	check(profile.has_crafted_skill(FORGE.TEACH_SKILL) and profile.has_crafted_skill(FORGE.SEED_SKILL), "positive receipt and gifted skill refinement both survive migration")
	profile.setup(cfg)
	check(profile.has_crafted_skill(FORGE.TEACH_SKILL) and profile.has_crafted_skill(FORGE.SEED_SKILL) and profile.quality_skill_stock() == {FORGE.TEACH_SKILL:1,FORGE.SEED_SKILL:2}, "repeated load preserves converted stock and discoveries")

func _disk_migration(dir: String) -> void:
	var path := dir.path_join("migration-fixture-%d.cfg" % Time.get_ticks_usec())
	var old := ConfigFile.new()
	var ids := CATALOG.ids().slice(0,6)
	var ranks := {}
	for id in ids:
		ranks[id] = 2
	old.set_value("profile","schema_version",2)
	old.set_value("quality_skills","levels",ranks)
	old.set_value("quality_skills","loadout",ids)
	old.set_value("talents","ranks",{"combat_specialization":2})
	old.set_value("material_inventory","dew",15)
	old.set_value("ability_inventory","burst~fine",2)
	check(old.save(path) == OK,"seed isolated old-format file")
	var digest := FileAccess.get_sha256(path)
	var archive := "%s.before_quality_v1.%s.bak" % [path,digest.left(16)]
	var data := ConfigFile.new()
	check(STORE.load_save(data,path) == OK and FileAccess.get_sha256(archive) == digest,"exact original archived before migration")
	var profile := STORE.new()
	profile.setup(data,path)
	check(profile.quality_loadout() == ids.slice(0,5) and profile.quality_skill_stock().get(ids[5]) == 2,"overflow skill retains both copies")
	check(profile.has_crafted_skill(ids[0]) and profile.has_crafted_skill(ids[5]) and not profile.has_crafted_skill(FORGE.SEED_SKILL), "legacy craft levels backfill the book and gifted skill stays unknown")
	var record: Dictionary = data.get_value("quality_skills","migration",{})
	check(record.get("original",[]) == ids and record.get("notes",[]).size() == 1,"migration receipt preserves original order and overflow")
	check(profile.material_count("dew")==15 and profile.ability_count("burst~fine")==2 and data.get_value("talents","ranks",{}).get("combat_specialization") == 2,"old materials, rune inventory and talents preserved")
	check(profile.save_profile() and profile.save_profile() and FileAccess.get_sha256(archive) == digest,"permanent archive outlives rolling backup")
	var newer := ConfigFile.new()
	newer.set_value("quality_skills","version",STORE.QUALITY_SAVE_VERSION+1)
	var future_path := path + ".future"
	newer.save(future_path)
	var future_digest := FileAccess.get_sha256(future_path)
	check(STORE.load_save(data,future_path) == ERR_FILE_UNRECOGNIZED and STORE.write_save(data,future_path) == ERR_FILE_UNRECOGNIZED and FileAccess.get_sha256(future_path) == future_digest,"newer skill format refuses read/write and keeps file bytes")
