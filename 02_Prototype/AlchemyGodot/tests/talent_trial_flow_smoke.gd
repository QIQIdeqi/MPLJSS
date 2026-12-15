extends SceneTree
## Exercise the playable talent trial through the production menu, gate and Q controls.
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const MENU_PATH := "res://scenes/menu.tscn"
var regular_path := ""
var trial_path := ""
var original_save := PackedByteArray()
var capture_dir := ""
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		printerr("TALENT_TRIAL_FAIL ", message)
	return ok

func press(button: Button) -> bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,
			"interactive button: " + (str(button.name) if is_instance_valid(button) else "(missing)")):
		return false
	button.pressed.emit()
	return true

func tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func capture(label: String) -> void:
	if capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(capture_dir.path_join(label + ".png")) == OK, "screenshot " + label)

func run() -> void:
	root.size = Vector2i(1280, 720)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir=") and DisplayServer.get_name() != "headless":
			capture_dir = arg.trim_prefix("--capture-dir=")
			if not check(capture_dir.is_absolute_path() and DirAccess.make_dir_recursive_absolute(capture_dir) == OK, "capture folder"):
				await finish()
				return
	if not check(not OS.get_cmdline_user_args().has("--migration-test"), "fixture uses actual isolated persistence"):
		await finish()
		return
	regular_path = "user://talent_flow_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	trial_path = regular_path.get_basename() + ".talents-demo.cfg"
	var sentinel := ConfigFile.new()
	sentinel.set_value("village", "coins", 79)
	if not check(ProfileStore.write_save(sentinel, regular_path) == OK, "separate ordinary profile"):
		await finish()
		return
	original_save = FileAccess.get_file_as_bytes(regular_path)
	var menu = load(MENU_PATH).instantiate()
	menu.save_path = regular_path
	root.add_child(menu)
	current_scene = menu
	press(menu.get_node("Actions/Talents"))
	var village = current_scene
	if not check(village != menu and village.save_path == trial_path and village.startup_complete, "menu loads the independent trial village"):
		await finish()
		return
	var chart = village.talent_tree_ui
	if not check(chart.visible and village.talent_service.gold() == 450 and village.profile_store.material_count("dew") > 0,
			"trial opens the G screen with its gold and materials"):
		await finish()
		return
	# Learn each real prerequisite and stop at the first refresh rank.
	for node: Dictionary in TALENTS.COMBAT_ROUTE:
		var id: StringName = node.id
		press(chart._node_buttons[id])
		if not press(chart._purchase):
			await finish()
			return
		check(village.talent_service.node_info(id).rank == 1, "purchased " + str(id))
		if id == &"combat_reroll":
			break
	check(village.talent_service.gold() == 350, "nine purchases on the route cost 100 trial coins")
	press(chart._node_buttons[&"combat_specialization"])
	await process_frame
	await capture("01-talents")
	tap(KEY_G)
	await process_frame
	if not check(not chart.visible, "G closes the chart"):
		await finish()
		return
	village.player.position = village.GATE
	for _frame in range(30):
		await physics_frame
		if village.town_candidate == village.town_fog_gate_handle:
			break
	if not check(village.town_candidate == village.town_fog_gate_handle, "gate prompt settles while the player is in range"):
		await finish()
		return
	tap(KEY_F)
	await process_frame
	var prep = village.entry_select_ui
	if not check(prep.visible, "F at the actual village gate opens preparation"):
		await finish()
		return
	check(prep.get_node("%Subtitle").is_visible_in_tree() and prep.get_node("%Subtitle").text.contains("入场赠送 2 个技能点"),
		"trial preparation explains the starting balance before the first level-up")
	if prep.compact:
		press(prep.get_node("%LoadoutTab"))
	press(prep.get_node("%SelectAttribute"))
	press(prep.picker.options.get_node("Choice_tide"))
	check(prep.picker.description.text.contains("×2.00"), "rank one doubles the selected attribute's draw weight")
	press(prep.picker.apply_button)
	press(prep.get_node("%SelectStarter"))
	press(prep.picker.options.get_node("Choice_sk_soul_needle"))
	press(prep.picker.apply_button)
	check(prep.talent_choices == {"attribute":"tide","opening_skill":"sk_soul_needle"}, "cross-attribute draft")
	check(village.profile_store.last_talent_choices().attribute == "", "picking does not save before departure")
	await process_frame
	await capture("02-preparation")
	press(prep.confirm_button)
	await process_frame
	var battle = current_scene
	if not check(battle != village and battle.combat and battle.level_id == &"greyford_01", "goes into actual Greyford combat"):
		await finish()
		return
	check(battle.profile_store.last_talent_choices() == {"attribute":"tide","opening_skill":"sk_soul_needle"}
			and battle.talent_effects.attribute == "tide" and battle.skill_points == 2, "entry saves choices and grants two trial points")
	var starter: SkillRuntime = battle.alchemy_system.skills.runtime_for(&"sk_soul_needle")
	check(starter != null and starter.level == 1 and battle.alchemy_system.skills.runtimes == [starter]
			and battle.level == 1 and battle.skill_points == 2 and battle.skill_draft.is_empty(),
			"first frame in combat has the equipped level-one starter without spending skill points or drafting")
	tap(KEY_Q)
	await process_frame
	var desk = battle.skill_alchemy_panel
	if not check(desk.visible, "Q opens drafting on the actual stage") or not press(desk.find_child("RollDraft", true, false)):
		await finish()
		return
	await process_frame
	var before := card_ids(battle.skill_draft)
	check(before.size() == 3 and not before.has("sk_soul_needle") and battle.skill_points == 1
		and before.any(func(s): return UpgradeManager.OPENING_SWEEP_SKILLS.has(StringName(s))), "first paid draft excludes the equipped starter and retains a sweep card")
	await capture("03-skill-draft")
	var reroll: Button = desk.find_child("RerollDraft", true, false)
	if not check(is_instance_valid(reroll) and reroll.text.contains("免费"), "first reroll is visibly free") or not press(reroll):
		await finish()
		return
	await process_frame
	var after := card_ids(battle.skill_draft)
	check(after.size() == 3 and not after.has("sk_soul_needle") and after.any(func(s): return not before.has(s))
			and battle.skill_points == 1 and battle.alchemy_system.upgrades.free_rerolls == 0, "reroll changes the free slots without taking a skill point")
	check(FileAccess.get_file_as_bytes(regular_path) == original_save, "real campaign profile bytes are untouched")
	await finish()

func card_ids(cards: Array) -> Array:
	return cards.map(func(card: Dictionary): return str(card.skill_id))

func finish() -> void:
	paused = false
	if current_scene:
		current_scene.queue_free()
	await process_frame
	await process_frame
	for path in [regular_path, trial_path]:
		if not path.is_empty():
			for suffix in ["", ".bak", ".tmp"]:
				var absolute := ProjectSettings.globalize_path(path + suffix)
				if FileAccess.file_exists(absolute):
					DirAccess.remove_absolute(absolute)
	print("TALENT_TRIAL_FLOW checks=%d failures=%d" % [checks, failed])
	quit(1 if failed else 0)
