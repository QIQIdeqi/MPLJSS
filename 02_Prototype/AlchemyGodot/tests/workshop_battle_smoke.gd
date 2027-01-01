extends SceneTree

const KIT := preload("res://scripts/alchemy/workshop_combat.gd")
const CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const DROPS := preload("res://data/materials/drop_table.gd")

class StationaryPlayer extends Node2D:
	var walked_this_frame := false
	var forced_motion := false
	var locked := false

var failures := 0
var player := StationaryPlayer.new()
var enemies: Array[Dictionary] = []
var ended := false
var boss_death = null
var fx_count := 0
var alchemy_system: Dictionary

func damage_enemy(target: Dictionary, amount: float) -> float:
	strike_enemy(target, amount)
	return amount

func _loot_path_clear(_a: Vector2, _b: Vector2) -> bool:
	return true

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("WORKSHOP_BATTLE: " + label)

func play_skill_fx(_event: Dictionary) -> void:
	fx_count += 1

func strike_enemy(target: Dictionary, amount: float) -> void:
	target.hp -= amount

func brew_hit(target: Dictionary, amount: float, _seconds: float, _slow: float, _color: Color) -> void:
	strike_enemy(target, amount)

func kit_for(key: String) -> KIT:
	var kit := KIT.new()
	kit.equip(key)
	return kit

func run() -> void:
	root.add_child(player)
	for distance in [40, 80, 180]:
		var body := Node2D.new()
		body.position = Vector2(distance, 0)
		root.add_child(body)
		enemies.append({"body":body, "hp":1000.0})
	var skills := SkillManager.new()
	skills.setup(&"initial", self)
	check(CATALOG.validate(), "catalog refers to existing effects")
	var ring := kit_for("fire_ring")
	ring.advance(7.99, self, skills)
	check(enemies[0].hp == 1000.0, "ring waits for eight seconds")
	ring.advance(0.02, self, skills)
	check(enemies[0].hp == 982.0 and enemies[1].hp == 982.0 and enemies[2].hp == 1000.0,
		"ring hits all and only enemies inside 96")
	var spark := kit_for("spark")
	spark.advance(0.1, self, skills)
	var boss_spark := kit_for(spark.item_key)
	boss_spark.restore(spark.snapshot())
	boss_spark.advance(20.0, self, skills)
	check(enemies[0].hp == 970.0 and enemies[1].hp == 982.0, "common item does not repeat in boss room")
	var venom := kit_for("venom_wind")
	venom.advance(10.0, self, skills)
	venom.advance(3.01, self, skills)
	check(enemies[0].hp == 946.0 and enemies[1].hp == 982.0, "poison ticks three times on nearest living target")
	var flawed := kit_for("split~flawed~tempo")
	flawed.advance(9.0, self, skills)
	check(flawed.flawed_started_at < 0.0 and is_equal_approx(skills.cooldown_scale, 4.0 / 3.0), "idle does not spend flawed; stamp advances")
	skills.basic_skill_cast.connect(flawed.on_basic_cast)
	skills.add_skill(&"sk_blast_flask")
	skills.cast_equipped(0.0, Vector2.ZERO, enemies, brew_hit)
	check(flawed.flawed_started_at == 9.0 and skills.active.size() == 1, "first real cast starts the split window")
	var boss_kit := kit_for(flawed.item_key)
	boss_kit.restore(flawed.snapshot())
	boss_kit.advance(6.1, self, skills)
	check(boss_kit.spent and skills.ability_id == &"initial", "flawed window expires across rooms")
	var strong := kit_for("split~q2~aftershock")
	strong.advance(3.0, self, skills)
	check(is_equal_approx(skills.cooldown_scale, 0.90), "quench shortens basic recast")
	var hp_before := float(enemies[0].hp + enemies[1].hp + enemies[2].hp)
	skills.basic_skill_hit.connect(strong.on_basic_hit.bind(self))
	var plain_damage := skills.runtimes[0].damage() * 0.6
	skills._hit(skills.runtimes[0], enemies[0], brew_hit, 0.6)
	skills._hit(skills.runtimes[0], enemies[1], brew_hit, 0.6)
	var hp_after := float(enemies[0].hp + enemies[1].hp + enemies[2].hp)
	check(is_equal_approx(hp_before - hp_after, 10.0 + plain_damage * 2.0), "first actual basic hit adds ten exactly once")
	var next_room := kit_for(strong.item_key)
	next_room.restore(strong.snapshot())
	next_room.advance(28.0, self, skills)
	check(next_room.aftershock_used and is_equal_approx(skills.cooldown_scale, 1.0), "quench and aftershock expire without replay")
	var stamped := kit_for("fire_ring~flawed~rush")
	stamped.advance(0.01, self, skills)
	check(stamped.spent and is_equal_approx(skills.damage_scale, 1.15), "single pulse does not consume the independent stamp")
	stamped.advance(8.0, self, skills)
	check(is_equal_approx(skills.damage_scale, 0.85), "second stamp phase incurs penalty")
	check(DROPS.MUSHROOM_BONUS[0].material_id == "poison_sac" and DROPS.BOSS_DROPS.any(
		func(d: Dictionary) -> bool: return d.material_id == "ember_core" and d.chance == 1.0), "both new drop sources")
	var profile := ProfileStore.new()
	profile.setup(ConfigFile.new(), "")
	profile.workshop.tracked = "recipe_fire_ring"
	profile.material_inventory = {"fire_powder":1}
	profile.workshop.residue = {"state":"bound", "tag":"fire", "run_id":"A"}
	var ledger := RunMaterialLedger.new()
	ledger.run_id = "A"
	var tracking := kit_for("initial")
	tracking.begin_tracking(profile)
	tracking.refresh_tracking(profile, ledger)
	check("火×1" in tracking.tracking_text and "0/1" in tracking.tracking_text, "compass uses village snapshot; residue counts only picked materials")
	ledger.add_material("ember_core", 1)
	tracking.refresh_tracking(profile, ledger)
	check("已备齐" in tracking.tracking_text and "1/1" in tracking.tracking_text, "same-tag pickup satisfies both")
	var piercer := SkillManager.new()
	piercer.setup(&"pierce", self)
	# V0.3 soul needles only pierce when the host has the matching rune.
	var runes := preload("res://scripts/skills/quality_runes.gd").new()
	alchemy_system = {"skills":piercer}
	runes.setup(self)
	runes.set_hosts(["sk_soul_needle"])
	runes.random.seed = 9107
	runes.configure_talents({"w7":1}, false, "pierce", true)
	runes.enqueue("draft:level:2")
	check("pierce" in runes.current_offers(), "pierce offer available")
	check(runes.claim("draft:level:2", "pierce", "sk_soul_needle", 0, "", runes.offer_revision()), "pierce socket")
	piercer.quality_runes = runes
	piercer.set_quality_skills(["sk_soul_needle"])
	enemies[0].body.position = Vector2(40, 0)
	enemies[1].body.position = Vector2(75, 2)
	enemies[2].body.position = Vector2(80, 40)
	var behind_hp := float(enemies[1].hp)
	var side_hp := float(enemies[2].hp)
	for frame in 25:
		piercer.cast_equipped(1.0 / 60.0, Vector2.ZERO, enemies, brew_hit)
	check(enemies[1].hp < behind_hp and is_equal_approx(enemies[2].hp, side_hp), "pierce hits behind the primary and respects line width")
	for enemy in enemies:
		enemy.body.free()
	player.free()
	print("WORKSHOP_BATTLE_%s" % ("PASS" if failures == 0 else "FAIL"))
	quit(int(failures > 0))
