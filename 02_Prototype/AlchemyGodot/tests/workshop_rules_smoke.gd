extends SceneTree

const ITEMS := preload("res://scripts/alchemy/workshop_catalog.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const SHOP := preload("res://scripts/alchemy/quality_workshop.gd")
const CAT := SHOP.SKILLS
var profile: ProfileStore
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func reset_fixture() -> void:
	var data := ConfigFile.new()
	for material in MATERIALS.ids():
		data.set_value("material_inventory", material, 20)
	profile = ProfileStore.new()
	profile.setup(data)

func run() -> void:
	reset_fixture()
	check(ITEMS.validate(), "Recipe and effect references resolve")
	var old_data := profile.save
	old_data.set_value("ability_inventory", "homing", 2)
	old_data.set_value("ability_inventory", "homing~flawed~rush", 1)
	old_data.set_value("ability_inventory", "pierce", 4)
	old_data.set_value("workshop", "state", {"favorite":"recipe_homing", "tracked":"recipe_homing",
		"discoveries":{"recipe_homing":{}, "recipe_pierce":{}}, "next_sequence":8,
		"receipt":{"sequence":7, "result":{"recipe_id":"recipe_homing"}}})
	profile.load_profile()
	check(profile.ability_count("homing") == 0 and profile.ability_count("pierce") == 4
		and profile.material_count("magic_shard") == 23 and profile.material_count("wind_crystal") == 23,
		"Retired homing stock including variants is refunded without changing other runes")
	check(profile.workshop.favorite == "" and profile.workshop.tracked == "" and profile.workshop.receipt.is_empty()
		and profile.workshop.next_sequence == 8 and profile.workshop.discoveries.keys() == ["recipe_pierce"],
		"Removed recipe references are cleared without replaying an earlier brew")
	profile.save_profile()
	profile.load_profile()
	check(profile.material_count("magic_shard") == 23 and profile.material_count("wind_crystal") == 23, "No double refund on reload")
	_test_reversal_migration()
	_test_modifiers()
	_test_bottle_migration()
	print("WORKSHOP_RULES checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func _test_reversal_migration() -> void:
	reset_fixture()
	var old_data := profile.save
	old_data.set_value("ability_inventory", "collision", 2)
	old_data.set_value("ability_inventory", "reversal", 1)
	old_data.set_value("ability_inventory", "collision~flawed~rush", 1)
	old_data.set_value("ability_inventory", "collision~q2~aftershock", 3)
	old_data.set_value("recipe_state", "states", {"recipe_collision":"found"})
	old_data.set_value("entry", "items", ["collision~q2~aftershock", "echo", "collision"])
	old_data.set_value("entry", "ability_id", "collision")
	old_data.set_value("entry", "last_id", "old_entry")
	old_data.set_value("entry", "level_id", "greyford_01")
	old_data.set_value("workshop", "state", {"favorite":"recipe_collision", "tracked":"recipe_collision",
		"discoveries":{"recipe_collision":{"version":2, "last":"漏封的冲撞符文·急引章"}},
		"next_sequence":8,"receipt":{"sequence":7, "result":{"recipe_id":"recipe_collision",
			"ability_id":"collision~flawed~rush","message":"漏封的冲撞符文·急引章"}}})
	profile.load_profile()
	profile.load_profile()
	check(profile.ability_count("reversal") == 3 and profile.ability_count("reversal~flawed~rush") == 1
		and profile.ability_count("reversal~q2~aftershock") == 3 and profile.ability_count("collision") == 0,
		"Load merges old and new stock once and preserves every workshop variant")
	check(profile.workshop.favorite == "recipe_reversal" and profile.workshop.tracked == "recipe_reversal"
		and profile.workshop.discoveries.get("recipe_reversal", {}).get("last") == "漏封的折返符文·急引章"
		and profile.recipe_state("recipe_reversal") == "found" and not profile.recipe_states.has("recipe_collision"),
		"Recipe journal, labels, tracking and pin survive rune replacement")
	check(profile.workshop.receipt.result.ability_id == "reversal~flawed~rush" and profile.workshop.next_sequence == 8
		and profile.workshop.receipt.sequence == 7 and profile.workshop.receipt.result.recipe_id == "recipe_reversal",
		"Migration preserves the prior workshop receipt and transaction sequence")
	check(profile.commit_entry_items(["reversal~q2~aftershock", "echo", "reversal"], "greyford_01", "old_entry")
		and profile.ability_count("reversal") == 3 and old_data.get_value("entry", "ability_id") == "reversal",
		"Retry of a migrated entry preserves slot order and never charges again")
	profile.save_profile()
	profile.load_profile()
	check(profile.ability_count("reversal") == 3 and not old_data.has_section_key("ability_inventory", "collision")
		and old_data.get_value("workshop", "state").tracked == "recipe_reversal", "Migrated save reloads idempotently")

func _test_modifiers() -> void:
	reset_fixture()
	var seen := {}
	var initial := SHOP.potion_stock(profile)
	check(initial == {"shape":0,"mechanism":0,"trigger":0},"A new campaign starts without boss potions")
	for base: String in CAT.ids():
		if CAT.base_id(base) != base:
			continue
		var formula := SHOP.recipe(base)
		check(SHOP.match_materials(formula.main,formula.aux) == base and SHOP.match_materials(formula.aux,formula.main) == base,base+" both orders")
		for kind: String in [""] + SHOP.POTIONS.keys():
			var options := SHOP.candidates(base,kind)
			check(options.size() == (1 if kind == "" else 3),base+" possible outcomes")
			for id: String in options:
				check(not seen.has(id) and SHOP.recipe(id).potion == kind and CAT.base_id(id) == base, id+" unique")
				seen[id] = true
			profile.material_inventory[formula.main] = 60
			profile.material_inventory[formula.aux] = 60
			profile.save.set_value("quality_skills","potions",{"shape":60,"mechanism":60,"trigger":60})
			profile.workshop.seed = 1729
			var preview := SHOP.preview(profile,base,kind)
			check(preview.ready and preview.max_batch == 60 and preview.options == options,base+" preview")
			var result := SHOP.brew_batch(profile,base,preview.stock,preview.sequence,60,SHOP.Buff.NONE,kind)
			check(result.ok and result.learned and result.outputs.size() == options.size(),base+" outputs")
			if not result.ok: continue
			for id: String in options:
				check(result.outputs.get(id,0) > 0 and profile.has_crafted_skill(id) and profile.can_pack_skills([id]),id+" available at gate")
			var supply := SHOP.potion_stock(profile)
			if kind == "":
				check(supply.shape + supply.mechanism + supply.trigger == 180 and result.gained.is_empty(),base+" no potion from base brewing")
			else:
				check(supply[kind] == 60-result.successes and result.after == result.before,base+" only successes consume potion")
			var state := profile.snapshot()
			check(SHOP.brew_batch(profile,base,preview.stock,preview.sequence,60,SHOP.Buff.NONE,kind) == result and profile.snapshot() == state,base+" idempotent")
	check(seen.size()==200,"Twenty formulas produce all two hundred skills")
	reset_fixture()
	profile.save.set_value("quality_skills","potions",{"trigger":1})
	var rejected := profile.snapshot()
	check(not SHOP.brew(profile,"sk_fireball_v1",0,1).ok and not SHOP.brew(profile,"sk_fireball",0,1,"bad").ok,"No targeted or forged brew")
	check(not SHOP.brew_batch(profile,"sk_fireball",0,1,2,0,"trigger").ok and profile.snapshot() == rejected,"Reserve enough potions before batch")
	profile.save.set_value("quality_skills","pity",{"sk_fireball":3})
	var twins := SHOP.brew_batch(profile,"sk_fireball",0,1,1,SHOP.Buff.TWINS,"trigger")
	check(twins.produced == 2 and twins.outputs.size() == 1 and SHOP.potion_stock(profile).trigger == 0,"Twins duplicate the rolled product")
	check(not SHOP.preview(profile,"sk_fireball","trigger").ready and SHOP.preview(profile,"sk_fireball").ready,"Exhausted potion does not block base")
	profile.load_profile()
	check(SHOP.potion_stock(profile).trigger == 0 and profile.reserve_quality_skills([twins.skill]),"Stock and potion charges survive reload")

func _test_bottle_migration() -> void:
	var old_levels := ConfigFile.new()
	old_levels.set_value("quality_skills","levels",{"sk_thunder_salt":5,"sk_cinder_moths":9})
	profile.setup(old_levels)
	profile.load_profile()
	check(profile.quality_skill_stock().get("sk_fireball") == 10, "Old ranks are capped per bottle before merging")
	var legacy := ConfigFile.new()
	legacy.set_value("quality_skills","version",ProfileStore.QUALITY_SAVE_VERSION)
	legacy.set_value("quality_skills","stock",{"sk_thunder_salt":4,"sk_fire_oil":2,"sk_soul_needle":1})
	legacy.set_value("quality_skills","crafted",{"sk_thunder_salt":true})
	legacy.set_value("quality_skills","loadout",["sk_fire_oil","sk_thunder_salt"])
	legacy.set_value("star_workshop","state",{"personal":{"sk_thunder_salt":3},"samples":{"sk_fire_oil":1}})
	legacy.set_value("trial","starter","sk_fire_oil")
	profile.setup(legacy)
	profile.load_profile()
	check(profile.quality_loadout() == ["sk_firewall","sk_fireball"] and profile.quality_skill_stock() == {"sk_fireball":4,"sk_firewall":2,"sk_soul_needle":1},"Old stock and order survive reload")
	check(profile.has_crafted_skill("sk_fireball") and legacy.get_value("trial","starter") == "sk_firewall","Discovery and starter survive reload")
	var ledger := SHOP.STAR_WORKSHOP.state(profile)
	check(ledger.personal == {"sk_fireball":3} and ledger.samples == {"sk_firewall":1},"Talent provenance follows each bottle")
