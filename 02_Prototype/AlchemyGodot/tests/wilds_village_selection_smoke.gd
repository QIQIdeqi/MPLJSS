extends SceneTree
const PROFILE := preload("res://scripts/run/profile_store.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const DROPS := preload("res://data/materials/drop_table.gd")
const RUNTIME := preload("res://scripts/story_workbench/quest_runtime.gd")
const PLAN := "res://stories/town_quest_plan.tres"
const ID := &"greyford_wilds"
const PATH := "res://scenes/levels/greyford_wilds.tscn"
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
var total:=0
var errors:=0
var fixture: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size=Vector2i(1280,720)
	fixture="user://qa_wilds_selection_%d.cfg" % OS.get_process_id()
	var save:=ConfigFile.new()
	var rt=RUNTIME.new()
	rt.setup(load(PLAN),save)
	rt.refresh()
	check(rt.complete_avg_step("V01") and rt.complete_avg_step("V02"),"fixture uses actual story readiness")
	save.set_value("ability_inventory","split",2)
	check(PROFILE.write_save(save,fixture)==OK,"separate profile created")
	var town=(load(VILLAGE) as PackedScene).instantiate()
	town.save_path=fixture
	root.add_child(town)
	current_scene=town
	await physics_frame
	check(town.startup_complete and town.town_done(&"V02"),"actual village enables fog gate normally")
	var catalog=town.level_catalog
	var ids:Array=[]
	for dest in catalog.selectable_levels():ids.append(dest.level_id)
	var expected_ids:Array=[&"greyford_01",&"trade_road_02",&"manor_03",&"pilgrimage_04",&"capital_05",&"greyford_wilds",&"patrol_c02"]
	check(catalog.validation_errors().is_empty() and ids.size()==expected_ids.size() and expected_ids.all(func(x):return x in ids),"six normal destinations plus the separately story-gated patrol")
	check(catalog.find_level(ID).boss_level_id.is_empty() and catalog.find_level(ID).scene_path==PATH,"new ID, owns gates itself")
	town.town_candidate=town.town_fog_gate_handle
	town._activate_town_candidate()
	await process_frame
	check(town.entry_select_ui.visible and town.entry_select_ui.level_buttons.has(ID),"actual fog gate opens real menu with new card")
	if not town.entry_select_ui.level_buttons.has(ID):
		exit_test()
		return
	check(town.entry_select_ui.level_buttons.has(&"greyford_01") and town.entry_select_ui.level_buttons.has(&"capital_05"),"original entries remain in same menu")
	town.entry_select_ui.level_buttons[ID].pressed.emit()
	check(not town.entry_select_ui.skill_page.visible, "destination screen hides the loadout")
	town.entry_select_ui.confirm_button.pressed.emit()
	check(town.entry_select_ui.skill_page.visible and town.entry_select_ui.skill_list.get_child_count() == 5, "second step displays five skill slots")
	check(town.entry_select_ui.selected_level==ID and town.profile_store.ability_count("split")==2,"selecting card costs nothing until confirmation")
	town.entry_select_ui.confirm_button.pressed.emit()
	await process_frame
	var stage=current_scene
	check(stage!=town and stage.scene_file_path==PATH and stage.stage_active and stage.profile_path()==fixture,"confirmed selection publishes Wilds with village profile")
	if stage==town:
		exit_test()
		return
	check(stage.field_seed>0 and stage.world_events!=null and stage.boss_gate_progress==null,"Wilds uses its own stream/events with fresh run seed")
	check(stage.quality_battle.active == ["sk_soul_needle"] and disk().get_value("ability_inventory","split",0)==2,"equipped skill enters the wilds and old inventory stays intact")
	stage._restart(7)
	check(current_scene==stage,"no reset that evades village entry transaction")
	var gate := {}
	for x in range(7,13):
		var key:=Vector2i(x,0)
		stage._load_chunk(key)
		if stage.boss_gates.has(key):
			gate=stage.boss_gates[key]
			break
	check(not gate.is_empty(),"independent boss gate available")
	if gate.is_empty():
		exit_test()
		return
	stage.player.position=gate.position
	for i in 6: await physics_frame
	stage._unhandled_input(f_key())
	for i in 8: await physics_frame
	check(is_instance_valid(stage.boss),"production entry can enter independently placed boss")
	if not is_instance_valid(stage.boss):
		exit_test()
		return
	var retreat_at: Vector2 = stage._return_gate.position
	var starting_inventory := saved_materials()
	var before_boss: int = stage.run_manager.ledger.total()
	stage.damage_enemy(stage.boss.entry,99999.0)
	stage._unhandled_input(f_key())
	check(current_scene == stage and not stage.portal_ready and not stage.victory_summary_open(),
		"F cannot skip Boss death and victory ceremony")
	for i in 410:
		if stage.ended:
			break
		await physics_frame
	if DROPS.TEST_ALL_MATERIALS:
		check(stage.run_manager.ledger.total() == before_boss + 1, "Wilds Boss adds just one unit to prior drops")
	else:
		check(stage.run_manager.ledger.count(gate.material) >= 6, "standard Wilds Boss credits gate focus")
	var expected := starting_inventory.duplicate()
	for id: String in stage.run_manager.ledger.summary():
		expected[id] += stage.run_manager.ledger.count(id)
	check(stage.ended and stage.run_rewards_saved and saved_materials() == expected, "all actual drops durably settled to correct profile")
	check(stage.settle_run() and saved_materials() == expected,
		"repeated settlement does not multiply loot")
	check(stage.victory_return_gate and is_instance_valid(stage.portal) and not stage.player.locked
		and not stage.victory_summary_open() and not stage.get_node("Interface/RunSettlement").visible,
		"victory opens a walkable exit portal without either summary automatically appearing")
	stage.player.position = retreat_at
	stage._unhandled_input(f_key())
	check(current_scene == stage and not stage.victory_summary_open(), "F at obsolete retreat position does not leave or open results")
	stage.player.position = stage.portal_position
	stage._unhandled_input(f_key())
	check(current_scene == stage and stage.victory_summary_open() and stage.player.locked,
		"F at the village portal opens the shared confirmation, not a scene transition")
	if not stage.victory_summary_open():
		exit_test()
		return
	var panel: CanvasLayer = stage.battle_summary
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text == "取消":
			button.pressed.emit()
			break
	check(current_scene == stage and not stage.player.locked and not stage.victory_summary_open(),
		"Cancel keeps the portal and releases movement")
	stage.boss_gate_hud._process(0.0)
	check(stage.boss_gate_hud.guide.button.visible and stage.boss_gate_hud.guide.button.action_text == "返回村庄",
		"the portal uses the same contextual Return button as campaign Boss arenas")
	stage.boss_gate_hud.guide.button.pressed.emit()
	check(stage.victory_summary_open(), "shared on-screen interact reopens the confirmation")
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text == "返回村庄":
			button.pressed.emit()
			break
	for i in 12: await physics_frame
	var returned=current_scene
	check(returned.scene_file_path==VILLAGE and returned.save_path==fixture and returned.return_at_fog_gate
		and returned.player.position.distance_to(returned.village_layout.fog_gate_return_spawn()) < 1.0,
		"confirmation returns by fog gate to the real village")
	check(returned.scene_file_path==VILLAGE and saved_materials() == expected,
		"cancel, reopen and confirm never multiply rewards")
	check(not returned.town_done(&"c01_cleared"),"Wilds win does not count as C01 story clear")
	check(returned.town_done(&"V02"),"old gate readiness retained")
	exit_test()

func disk() -> ConfigFile:
	var c:=ConfigFile.new()
	c.load(fixture)
	return c

func saved_materials() -> Dictionary:
	var save := disk()
	var result := {}
	for id in MATERIALS.ids():
		result[id] = int(save.get_value("material_inventory", id, 0))
	return result

func f_key() -> InputEventKey:
	var e:=InputEventKey.new()
	e.keycode=KEY_F
	e.physical_keycode=KEY_F
	e.pressed=true
	return e

func check(ok:bool,title:String) -> void:
	total+=1
	if not ok:
		errors+=1
		push_error(title)

func exit_test() -> void:
	print("WILDS VILLAGE ENTRY %d/%d" % [total-errors,total])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture))
	quit(0 if errors==0 else 1)
