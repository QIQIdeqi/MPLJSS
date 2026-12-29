extends SceneTree

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const MENU_PATH := "res://scenes/menu.tscn"
const STAGE_PATH := "res://scenes/skill_test_stage.tscn"
const STEP := 1.0 / 60.0

var _stage
var _skills: SkillManager
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Skill test stage smoke requires --migration-test.")
		quit(1)
		return
	var run_config := root.get_node("RunConfig")
	var campaign_ability: StringName = run_config.selected_ability
	var campaign_level: StringName = run_config.selected_level_id
	var load_error := change_scene_to_file(MENU_PATH)
	if not _check(load_error == OK and await _wait_for_scene(MENU_PATH), "Main menu loads through the project entry point"):
		_finish()
		return
	var entry := current_scene.get_node_or_null("Actions/SkillTest") as Button
	if not _check(entry != null and entry.is_visible_in_tree() and not entry.disabled, "Skill test button is accessible from the main menu"):
		_finish()
		return
	entry.pressed.emit()
	if not _check(await _wait_for_scene(STAGE_PATH), "Menu button opens the dedicated skill test stage"):
		_finish()
		return
	_stage = current_scene
	if not _check(_stage.has_method("test_skills"), "Dedicated stage initializes its testing controller"):
		_finish()
		return
	_check(_stage._build_panel.is_visible_in_tree(), "Menu starts in the five-slot range")
	_check(_stage._build_panel.find_child("LegacyMode",true,false)==null, "Only the live test stage opens")
	_stage.set_physics_process(false)
	_stage.crit_chance = 0.0
	_stage.player.set_physics_process(false)
	_skills = _stage.test_skills()
	if not _check(_skills != null, "The range uses a live production SkillManager"):
		_finish()
		return
	_check(_stage.profile_path().is_empty() and _stage.profile_store == null and _stage.run_manager == null,
		"The test stage has no campaign profile writer or run ledger")
	_check(not _stage.test_basic_attack, "Basic attack starts disabled for isolated skill tests")
	_test_panel()
	_test_layouts()
	_test_rune_controls()
	_test_health_and_controls()
	_stage.return_to_menu()
	_check(await _wait_for_scene(MENU_PATH), "The test stage returns directly to the main menu")
	_check(run_config.selected_ability == campaign_ability and run_config.selected_level_id == campaign_level,
		"Changing test alchemy and gear preserves campaign selections")
	_finish()


func _wait_for_scene(path: String) -> bool:
	for _frame in range(12):
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _test_panel() -> void:
	var panel = _stage._build_panel
	_check(panel.picks.size() == 5, "Five skill slots")
	for pick: OptionButton in panel.picks:
		_check(pick.item_count == 201, "All 200 registered skills and blank option")
		for i in range(1, pick.item_count):
			_check(pick.get_item_metadata(i) == CATALOG.from_number(i), "Selector entry %03d" % i)
	_check(panel.practice.host_menu.item_count == 201, "All skills and empty-loadout bolt in rune trial")
	_check(panel.recipe_menu.item_count == 21, "Twenty recipes")
	panel._select(panel.filter_menu,"crystal")
	panel._filter_recipes()
	_check(panel.recipe_menu.item_count == 6, "Filtered crystal recipes")
	panel._select(panel.recipe_menu,"sk_mica_armor")
	panel._select(panel.potion_menu,"mechanism")
	panel._refresh_picks()
	var pick: OptionButton = panel.picks[4]
	_check(pick.item_count == 4, "A recipe and one potion yield three testable outcomes")
	for i in range(1,4):
		var id := str(pick.get_item_metadata(i))
		_check(CATALOG.potion(id)=="mechanism" and CATALOG.base_id(id)=="sk_mica_armor",id)
	panel._pick_changed(3,4)
	_check(panel.roster.back()=="sk_mica_armor_v6" and _stage.quality_battle.active==panel.roster, "Filtered pick starts a trial")
	panel._select(panel.filter_menu,"")
	panel._select(panel.potion_menu,"*")
	panel._select(panel.recipe_menu,"")
	panel._filter_recipes()
	_check(_stage.BUILD_PRESETS.size()==24, "Four full resonance sets")
	for key in _stage.BUILD_PRESETS:
		var ids: Array = _stage.BUILD_PRESETS[key]
		_check(_stage.configure_quality_test(ids,[]), "resonance "+key)
		_check(_stage.quality_battle.active == ids and ids.size()==5, "active "+key)

func _test_rune_controls() -> void:
	var bindings := []
	for key in ["rapid","volley","orbit"]:
		bindings.append({"host":"sk_fireball","rune":key,"slot":bindings.size(),"level":1})
	_check(_stage.configure_rune_trial("sk_fireball",bindings,false,"auto",false,false), "Combined route")
	_advance(50)
	for bind in bindings:
		_check(_stage.quality_battle.runes.rank(bind.host,bind.rune)==1,"Equipped "+str(bind.rune))
	_check(_stage.configure_rune_trial("sk_fireball",bindings,true,"auto",false,false), "Compare bare")
	_check(_stage.quality_battle.runes.rank("sk_fireball","orbit")==0, "Bare mode is isolated")
	bindings.append({"host":"sk_fireball","rune":"burst","slot":3,"level":1})
	_check(not _stage.configure_quality_test(["sk_fireball"],bindings),"No fourth socket")
	_check(not _stage.configure_quality_test(["sk_fireball"],[{"host":"magic_bolt","rune":"quick","slot":0,"level":1}]),"No regular bolt socket")
	_check(_stage.configure_quality_test([],[{"host":"magic_bolt","rune":"quick","slot":9,"level":1}]),"Empty loadout opens tenth socket")
	for key in _stage._build_panel.BASE_RUNE_EXAMPLES:
		_check(RUNES.supports(_stage._build_panel.BASE_RUNE_EXAMPLES[key],key),"Base rune example "+key)


func _test_layouts() -> void:
	for count in [1, 5, 3]:
		_stage.set_test_dummy_count(count)
		_check(_stage.test_dummy_count == count and _stage.enemies.size() == count, "The range supports %d dummies" % count)
		var positions := _dummy_positions()
		_check(positions.size() == count, "All %d dummies occupy separate target positions" % count)


func _test_health_and_controls() -> void:
	_stage.set_test_dummy_count(3)
	_stage.configure_quality_test(["sk_fireball"],[])
	var fx = _stage.contact_feedback
	_check(is_instance_valid(fx) and is_instance_valid(_stage.enemy_hit_sound) and is_instance_valid(_stage.enemy_death_sound),
		"The range uses production contacts, hit sounds and death sounds")
	var victim: Dictionary = _stage.enemies.front()
	var feet: Vector2 = victim.body.position
	var rest: Vector2 = victim.body.art.position
	_stage.damage_enemy(victim, 1.0, true)
	_check(victim.body.position == feet and victim.body.art.position != rest, "Recoil never changes collision or targeting")
	_check(fx.contacts.back().at == feet and fx.contacts.back().critical and fx.contacts.back().grade == fx.Weight.HEAVY,
		"Critical contact is attached to the damaged dummy")
	victim.body._process(.18)
	_check(victim.body.art.position == rest and victim.body.art.modulate == Color.WHITE, "Dummy returns to its original anchor and color")
	_stage.reset_test_cooldowns()
	_check(fx.contacts.is_empty() and fx.shake_offset().is_zero_approx(), "Restart clears all previous contact art and kicks")
	for entry in _stage.enemies.duplicate():
		_stage.damage_enemy(entry,1.0e9)
	_check(_stage.enemies.is_empty() and _stage._reviving.size()==3,"Lethal hits schedule dummy revivals")
	_check(_stage.kills == 0 and _stage.pickups.is_empty() and _stage.material_drops.is_empty(),"No campaign rewards")
	_advance(45)
	_check(_stage.enemies.size()==3,"Dummies return after lethal hits")
	_stage.configure_quality_test([],[])
	_stage.set_test_basic_attack(true)
	_check(_stage.test_basic_attack, "Basic attack can be enabled for comparison")
	var fired := false
	for _frame in 35:
		_advance(1)
		if not _stage.basic_projectiles.is_empty():
			fired = true
			break
	_check(fired, "The toggle enables a real basic projectile")
	_stage.set_test_basic_attack(false)
	_check(not _stage.test_basic_attack, "Basic attack can be disabled again")
	_stage.set_test_half_health(true)
	var half := float(_stage.MAX_HP) * 0.5
	_check(is_equal_approx(float(_stage.hp), half), "Half-health control creates a missing-health target")
	_stage.configure_quality_test(["sk_renewal_flask"],[])
	_advance(43)
	_check(float(_stage.hp) > half and float(_stage.hp) < float(_stage.MAX_HP), "A real recovery pool heals the player")
	var recovery := _skills.runtime_for(&"sk_renewal_flask")
	_check(not recovery.ready(), "Recovery actually runs its base cooldown")
	_stage.reset_test_cooldowns()
	_check(_skills.runtime_for(&"sk_renewal_flask").ready(), "Cooldown reset readies base skills")
	_stage.set_test_half_health(false)
	_check(is_equal_approx(float(_stage.hp), float(_stage.MAX_HP)), "Full-health control restores the test player")


func _advance(frames: int) -> void:
	for _frame in frames:
		_stage._physics_process(STEP)


func _dummy_positions() -> Dictionary:
	var positions := {}
	for entry: Dictionary in _stage.enemies:
		positions[entry.body.position] = entry.body
	return positions


func _check(ok: bool, label: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("SKILL_TEST_STAGE: " + label)
	return ok


func _finish() -> void:
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await process_frame
	await create_timer(0.25, true, false, true).timeout
	print("SKILL_TEST_STAGE checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))
