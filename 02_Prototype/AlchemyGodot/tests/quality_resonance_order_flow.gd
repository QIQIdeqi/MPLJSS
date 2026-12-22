extends SceneTree

# Keep this test entry point for existing QA launchers. Combat slots are now fixed.
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const MANIFEST := ["sk_gravity_stone","sk_flow_baffle","sk_mist_flask","sk_thunder_salt","sk_wind_flask"]
var checks := 0
var failures := 0
var private_path := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FIXED_RESONANCE_FAIL ",detail)
	return ok

func run() -> void:
	if OS.get_cmdline_user_args().has("--migration-test"):
		root.child_entered_tree.connect(_bind_private_profile)
	for level_id in [&"greyford_01",&"greyford_wilds"]:
		await expedition(level_id)
	print("FIXED_RESONANCE_FLOW checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)

# Migration mode skips field._ready() disk I/O, including the village and resumed field.
func _bind_private_profile(scene) -> void:
	if private_path.is_empty() or not scene.has_method("profile_path") or scene.save_path != private_path:
		return
	check(ProfileStore.load_save(scene.save, private_path) == OK, "reload isolated profile at " + scene.scene_file_path)
	scene.ready.connect(func():
		if scene.profile_store != null:
			scene.profile_store.save_path = scene.save_path
	, CONNECT_ONE_SHOT)

func place_target(field) -> void:
	var enemy: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(0),field.player.position+Vector2(24,0),100.0,true)
	if not check(not enemy.is_empty(),"formal field target exists"):
		return
	enemy.hp = 1200.0
	enemy.max_hp = 1200.0
	enemy.erase("spawn_grace_left")
	enemy.invulnerable = false

func expedition(level_id: StringName) -> void:
	var cfg := ConfigFile.new()
	var profile := ProfileStore.new()
	var path := "user://fixed_slot_%s_%d.cfg" % [level_id,Time.get_ticks_usec()]
	private_path = path
	profile.setup(cfg,path)
	var stock := {}
	for id in MANIFEST:
		stock[id] = 1
	cfg.set_value("quality_skills","stock",stock)
	if not check(profile.set_quality_loadout(MANIFEST) and profile.save_profile(),"save departure"):
		return
	var town = load(VILLAGE).instantiate()
	town.save_path = path
	root.add_child(town)
	current_scene = town
	town.on_entry_confirmed(level_id,[])
	var field = current_scene
	if not check(field != town and field.quality_battle != null,"enter formal field "+str(level_id)):
		return
	field.set_physics_process(false)
	var battle = field.quality_battle
	check(battle.active == MANIFEST and field.profile_store.quality_skill_stock().is_empty(),"five active, paid once: %s / %s / %s" % [battle.active,battle.planned,field.profile_store.quality_skill_stock()])
	var event := InputEventKey.new()
	event.physical_keycode = KEY_R
	event.keycode = KEY_R
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)
	check(not field.has_method("apply_resonance_order") and not paused,"R does not expose a combat editor")
	battle.advance(5.0,true)
	check(battle.last.is_empty() and is_equal_approx(battle.elapsed,5.0),"immediate charge at level one")
	for lvl in range(2,5):
		field.xp = field.xp_needed()
		field._physics_process(.016)
		if not check(field.level == lvl and battle.active == MANIFEST,"level %d does not change active skills, actual %d, slots %s" % [lvl,field.level,battle.active]):
			return
		field._physics_process(field.LEVEL_ALCHEMY_AUTO_DELAY)
		if not check(paused and field.skill_alchemy_open(), "upgrade opens rune picker"):
			return
		field.quality_rune_panel._process(1.3)
		if not check(preload("res://tests/support/rune_draft_fixture.gd").equip_then_remove(field.quality_rune_panel)
				and not paused and not battle.runes.has_pending(), "equip and remove a reward before comparing resonance"):
			return
	check(battle.recipe.label == "急流配方","ready four-tide recipe")
	var manager: SkillManager = field.alchemy_system.skills
	var rt := manager.runtime_for(MANIFEST[4])
	rt.cooldown_total = rt.cooldown()
	rt.cooldown_left = rt.cooldown_total *.65
	var first := manager.runtime_for(MANIFEST[0])
	var old_clock: float = battle.elapsed
	field.talent_complete_site("test_interaction", false)
	check(battle.catalyst.is_empty(), "a non-combat interaction preserves the guaranteed first bottle")
	field.talent_complete_site("test_encounter")
	check(not battle.catalyst.is_empty(),"first completed encounter awards an actual flask")
	if not battle.catalyst.is_empty():
		check(field.discard_resonance_catalyst(),"discard through field")
	if not check(battle.grant_catalyst("crystal"),"crystal flask available"):
		return
	var preview: Dictionary = battle.catalyst_preview()
	var hud = field.get_node("Interface/CombatHUD")
	hud.open_catalyst()
	check(paused and battle.catalyst_preview().target == preview.target,"opening the HUD shows a stable result and pauses")
	check(not field.open_rune_editor(MANIFEST[4]) and paused, "cannot edit through a catalyst preview")
	hud.close_panel()
	if not check(field.use_resonance_catalyst(),"accept the preview"):
		return
	check(battle.recipe.label == "随身漩涡" and battle.active == MANIFEST.slice(0,4)+[preview.target],"replacement changes recipe and fifth slot")
	var guest := manager.runtime_for(preview.target)
	if not check(guest!=null and manager.runtime_for(MANIFEST[4])==null and is_same(manager.runtime_for(MANIFEST[0]),first),"real runtime replacement preserves the other four"):
		return
	check(is_equal_approx(guest.cooldown_left / guest.cooldown_total,.65) and is_equal_approx(old_clock,battle.elapsed),"fifth cooldown fraction and gauge preserved")
	check(field.open_rune_editor(preview.target) and paused and field.quality_rune_panel.preferred == MANIFEST[4], "temporary fifth opens its owner's rune slots")
	check(not field.can_handle_resonance_catalyst(), "cannot open a second modal while editing")
	field.quality_rune_panel.close()
	check(not paused and battle.runes.borrowed_owner == MANIFEST[4], "editing preserves temporary fifth ownership")
	place_target(field)
	battle.advance(20.0-battle.elapsed,true)
	check(battle.last.get("label","")=="随身漩涡" and is_equal_approx(battle.window_left,8.0),"20-second trigger opens mixed window")
	battle.advance(1.25,false)
	check(is_equal_approx(battle.window_left,6.75) and is_equal_approx(battle.elapsed,1.25),"both clocks continue during exploration")
	battle.advance(1.25,true)
	check(is_equal_approx(battle.window_left,5.5) and is_equal_approx(battle.elapsed,2.5),"both clocks keep their cadence in combat")
	field._save_quality_checkpoint()
	var village = load(VILLAGE).instantiate()
	village.save_path=path
	root.add_child(village)
	current_scene=village
	root.remove_child(field)
	field.queue_free()
	village.on_entry_confirmed(level_id,[])
	var resumed = current_scene
	if not check(resumed!=village and resumed.quality_battle!=null,"continue from village"):
		return
	resumed.set_physics_process(false)
	var recovered=resumed.quality_battle
	check(recovered.active[4]==preview.target and recovered.planned==MANIFEST and is_equal_approx(recovered.window_left,5.5),"guest, paid manifest and window restore")
	place_target(resumed)
	recovered.advance(5.5,true)
	check(recovered.active==MANIFEST and recovered.temporary_skill.is_empty() and recovered.beat==1,"restore original after one mixed ultimate")
	check(resumed.profile_store.quality_skill_stock().is_empty(),"no guest added to permanent stock")
	var legacy: Dictionary=resumed.capture_run()
	legacy.quality_battle.version=1
	legacy.quality_battle.active_order=MANIFEST.duplicate()
	legacy.quality_battle.active_order.reverse()
	legacy.quality_battle.elapsed=5.9
	legacy.quality_battle.shares={MANIFEST[0]:100}
	var migrated=resumed.prepare_stage(level_id,legacy)
	if check(migrated!=null and migrated.startup_complete,"accept legacy v1"):
		check(migrated.quality_battle.active==MANIFEST and is_zero_approx(migrated.quality_battle.elapsed),"ignore old in-run order and charges")
		migrated.queue_free()
	root.remove_child(resumed)
	resumed.queue_free()
	await process_frame
