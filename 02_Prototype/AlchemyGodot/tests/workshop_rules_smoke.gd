extends SceneTree

const ITEMS := preload("res://scripts/alchemy/workshop_catalog.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const SPLIT := ["fire_powder", "earth_core"]
const BURST := ["fire_powder", "dew"]
var profile: ProfileStore
var service: AlchemyService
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
	var ranks := {}
	# Exercise the frozen two-slot recipes using their original rank table.
	for node in TALENTS.LEGACY_ROUTES[1]:
		ranks[String(node[0])] = node[1].size()
	data.set_value("talents", "ranks", ranks)
	for material in MATERIALS.ids():
		data.set_value("material_inventory", material, 20)
	profile = ProfileStore.new()
	profile.setup(data)
	service = AlchemyService.new()
	service.setup(profile)

func brew(pair: Array, roll := 0.1, ms := 0, stamp := "", purpose := "battle") -> Dictionary:
	return service.commit_brew(pair, purpose, ms, stamp, profile.workshop.next_sequence,
		{"success_roll":roll, "return_roll":0.1, "grade_roll":0.0})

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
	check(profile.material_count("magic_shard") == 23 and profile.material_count("wind_crystal") == 23
		and brew(["magic_shard", "wind_crystal"]).ability_id == "spark", "No double refund; retired ingredients use general recipe")
	reset_fixture()
	var reversal := service.preview(["earth_core", "wind_crystal"])
	check(reversal.recipe_id == "recipe_reversal" and is_equal_approx(reversal.rate, 0.6)
		and brew(["wind_crystal", "earth_core"]).ability_id == "reversal", "折返沿用旧配方和成功率")
	var reserve := service.preview(["dew", "magic_shard"])
	check(reserve.recipe_id == "recipe_reserve" and is_equal_approx(reserve.rate, 0.6)
		and brew(["magic_shard", "dew"]).ability_id == "reserve", "蓄放双料、成功率及库存")
	_test_reversal_migration()
	reset_fixture()
	var same := ["fire_powder", "fire_powder"]
	profile.material_inventory.fire_powder = 1
	check(not service.preview(same).valid, "A01 double portions require two actual units")
	profile.material_inventory.fire_powder = 2
	check(service.preview(same).valid and brew(same, 0.99).spent == {"fire_powder":1}, "A02 same ID loses exactly one")
	var mixed := ["ember_core", "fire_powder"]
	check(service.preview(mixed).known and brew(mixed, 0.99).returned == "ember_core", "A02 same tags share discovery and protect actual higher tier")
	reset_fixture()
	var snapshot := profile.snapshot()
	var first := brew(BURST, 0.99)
	profile.restore(snapshot)
	var reverse := ["dew", "fire_powder"]
	var replay := brew(reverse, 0.99)
	check(first.returned == replay.returned and first.ability_id == replay.ability_id, "A03 reversal retains seeded refund and reward")
	profile.restore(snapshot)
	var other := service.commit_brew(BURST, "battle", 0, "", 1, {"success_roll":0.99,"return_roll":0.9})
	check(other.returned != first.returned, "A03 opposite random bit can retain the other equal-tier input")
	var later := brew(reverse, 0.99)
	check(other.outcome == "failure" and other.quantity == 0 and later.outcome == "failure"
		and later.quantity == 0 and profile.material_count("slag") == 20,
		"A04 first and later misses consume material and yield no product or slag")
	reset_fixture()
	for fixture in [SPLIT, ["earth_core","magic_shard"], ["ember_core","magic_shard"]]:
		for miss in 3:
			brew(fixture, 0.99)
	check(profile.workshop.pity == [3,3,3], "A05 three independent loss tiers")
	check(brew(["slag","slag"]).outcome == "general", "A06 two slag make exactly one usable common item")
	check(brew(SPLIT, 0.0, 0, "", "blueprint").ok and not service.preview(SPLIT, "blueprint").valid, "A06 one permanent blueprint per pair")
	check(profile.workshop.pity == [3,3,3], "A06 deterministic modes preserve all counters")
	var slag := profile.material_count("slag")
	var guarantee := brew(SPLIT, 0.99, 750, "rush")
	check(guarantee.ability_id == "split" and profile.workshop.pity == [0,3,3] and profile.material_count("slag") == slag, "A05 guarantee overrides all processing, clears only its tier")
	var mid := brew(["earth_core","magic_shard"], 0.99, 1450)
	var high := brew(["ember_core","magic_shard"], 0.99)
	check(mid.mode == "guaranteed" and high.mode == "guaranteed" and mid.grade == "common"
		and high.grade == "common" and profile.workshop.pity == [0,0,0], "A05 medium and high guarantees resolve independently")
	reset_fixture()
	for window in [[599,"normal"],[600,"steady"],[899,"steady"],[900,"normal"],[1149,"normal"],[1150,"quench1"],[1349,"quench1"],[1350,"quench2"],[1449,"quench2"],[1450,"over"]]:
		check(service.preview(SPLIT,"battle",window[0]).mode == window[1], "A08 window at %d ms" % window[0])
	slag = profile.material_count("slag")
	check(brew(SPLIT, 0.1, 600).ok and profile.material_count("slag") == slag, "A07 first steady attempt is free")
	check(brew(SPLIT, 0.1, 899).ok and profile.material_count("slag") == slag - 1, "A07 next steady attempt consumes one slag")
	profile.material_inventory.slag = 0
	check(service.preview(SPLIT,"battle",750).mode == "normal", "A07 insufficient processing fee falls back to ordinary")
	var sealed_item := brew(SPLIT, 0.1, 1500, "rush")
	check(sealed_item.ability_id == "split~flawed~rush" and sealed_item.spent.size() == 2 and profile.workshop.pity == [0,0,0], "A09 sealing takes both and produces one stamped item")
	var over := brew(SPLIT, 0.1, 1450)
	check(over.outcome == "failure" and over.quantity == 0 and over.spent == {"fire_powder":1}
		and profile.workshop.residue.is_empty() and profile.workshop.pity == [0,0,0],
		"A09 deliberate overpressure yields nothing and grants no progress")
	reset_fixture()
	var sequence := int(profile.workshop.next_sequence)
	var loss := brew(SPLIT, 0.99)
	var stock := profile.material_inventory.duplicate()
	var retry := service.commit_brew(["earth_core","fire_powder"], "battle", 0, "", sequence)
	check(loss == retry and stock == profile.material_inventory and loss.quantity == 0, "A11 receipt survives reordered duplicate submission")
	check(profile.commit_entry_ability("initial", "greyford_01", "trial1"), "A10 bind wall residue using the free ability")
	var manager := RunManager.new()
	manager.setup(profile)
	manager.start_run("trial1")
	manager.collect_material("earth_core", 1)
	check(manager.settle_run_materials("return") and profile.workshop.residue.get("state") == "ready", "A10 actual returned loot makes residue ready")
	check(brew(SPLIT).ability_id == "split~aftershock" and profile.workshop.residue.is_empty(), "A10 matching natural success consumes residue exactly once")
	check(brew(SPLIT).ability_id == "split", "A10 subsequent ordinary item does not inherit residue")
	reset_fixture()
	brew(SPLIT, 0.99)
	profile.commit_entry_ability("initial", "greyford_01", "miss")
	profile.commit_run_materials("miss", {"wind_crystal":1})
	check(profile.workshop.residue.is_empty(), "A10 unrelated loot cannot satisfy residue")
	check(brew(["poison_sac","wind_crystal"]).ability_id == "spark", "Undiscovered corrosion craft falls back to spark")
	brew(["earth_core","magic_shard"], 0.0, 0, "", "blueprint")
	check(not service.preview(["poison_sac","wind_crystal"]).known
		and brew(["poison_sac","wind_crystal"],0.99).outcome == "failure", "Corrosion unlock grants its own first attempt")
	reset_fixture()
	for fixture in [[0.0,"common","small_success"], [0.75,"fine","success"], [0.95,"superior","great_success"]]:
		var result := service.commit_brew(SPLIT, "battle", 0, "", profile.workshop.next_sequence,
			{"success_roll":0.0, "grade_roll":fixture[0]})
		check(result.outcome == fixture[2] and result.quantity == 1
			and ITEMS.item(result.ability_id).grade == fixture[1]
			and profile.ability_count(result.ability_id) == 1, "Separate inventory for " + fixture[1])
	profile.load_profile()
	var before_replay := profile.snapshot()
	var replay_grade := service.commit_brew(SPLIT, "battle", 0, "", profile.workshop.next_sequence - 1,
		{"success_roll":0.99, "grade_roll":0.0})
	check(replay_grade.grade == "superior" and profile.snapshot() == before_replay,
		"Reloaded receipt replays the same graded item only once")
	reset_fixture()
	check(service.exchange_slag().ok and profile.material_count("fire_powder") == 18
		and profile.material_count("slag") == 21, "Exchange consumes two fire powder and adds one slag")
	profile.load_profile()
	check(profile.material_count("fire_powder") == 18 and profile.material_count("slag") == 21,
		"Exchange persists")
	profile.material_inventory.fire_powder = 1
	check(not service.exchange_slag().ok and profile.material_count("fire_powder") == 1
		and profile.material_count("slag") == 21, "Insufficient fire powder cannot be exchanged")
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
