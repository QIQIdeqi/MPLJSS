extends SceneTree

const TALENTS := preload("res://scripts/talents/talent_service.gd")
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const STORY_ACTION := preload("res://scripts/story_workbench/action_executor.gd")
const FIRST := &"combat_hp_1"
const SECOND := &"combat_move_1"
const SPECIALIZATION := &"combat_specialization"
const WORKSHOP_FIRST := &"workshop_pickup_1"
const GRAPH := "Overlay/Layout/Body/Map/Graph/"
const DETAILS := "Overlay/Layout/Body/Details/Scroll/Content/"

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("TALENT_TREE_FAIL: ", message)
	return condition


func run() -> void:
	check_routes_and_prices()
	check_invalid_progress()
	if check(not OS.get_cmdline_user_args().has("--migration-test"), "disk persistence enabled"):
		var folder := "res://.godot/talent_tree_smoke_%d" % OS.get_process_id()
		var absolute_folder := ProjectSettings.globalize_path(folder)
		if check(DirAccess.make_dir_recursive_absolute(absolute_folder) == OK, "isolated fixture directory exists"):
			var save_path := folder + "/profile.cfg"
			await check_village(save_path)
			for suffix: String in ["", ".bak", ".tmp"]:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path + suffix))
			DirAccess.remove_absolute(absolute_folder)
	print("TALENT_TREE_%s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)


func prepare_store(coins: int) -> ProfileStore:
	var data := ConfigFile.new()
	data.set_value("village", "coins", coins)
	var store := ProfileStore.new()
	store.setup(data)
	return store


func check_routes_and_prices() -> void:
	var unstarted := TALENTS.new(prepare_store(0))
	check(unstarted.gold() == 0 and unstarted.node_info(TALENTS.ROOT_ID).rank == 1, "empty profile starts with a free root")
	check(unstarted.node_info(FIRST).price == 5 and unstarted.node_info(WORKSHOP_FIRST).price == 5, "both starter nodes display prices")
	check(unstarted.node_info(SECOND).status == &"locked", "second node displays a prerequisite lock")
	var short := TALENTS.new(prepare_store(4))
	check(short.purchase(FIRST, 0) == &"no_gold" and short.gold() == 4 and short.node_info(FIRST).rank == 0,
		"one gold short keeps balance and rank")
	var tree := TALENTS.new(prepare_store(449))
	check(tree.purchase(SPECIALIZATION, 0) == &"locked", "gold cannot bypass prerequisites")
	check(tree.purchase(TALENTS.SEALED_ID, 0) == &"invalid" and tree.gold() == 449, "sealed route cannot consume gold")
	var seen: Dictionary = {}
	var expected_costs := {
		TALENTS.COMBAT: [[5], [5], [10, 15], [8], [8], [15], [12], [12], [25, 30, 40], [16], [16], [35]],
		TALENTS.WORKSHOP: [[5], [5], [10], [8], [8], [15], [12], [12], [25, 30], [16], [16], [35]],
	}
	for route: StringName in [TALENTS.COMBAT, TALENTS.WORKSHOP]:
		var ids: Array[StringName] = tree.ordered_ids(route)
		if not check(ids.size() == 12, "route has twelve learnable nodes: %s" % route):
			return
		var prerequisite: StringName = TALENTS.ROOT_ID
		for i in ids.size():
			var id := ids[i]
			var prices: Array = expected_costs[route][i]
			var first_info: Dictionary = tree.node_info(id)
			check(not seen.has(id) and first_info.route == route and first_info.parent == prerequisite,
				"unique ID with correct route and prerequisite: %s" % id)
			seen[id] = true
			check(first_info.max_rank == prices.size() and first_info.large == (i % 3 == 2), "node type and rank count: %s" % id)
			for rank in prices.size():
				var previous_gold: int = tree.gold()
				check(tree.node_info(id).price == prices[rank] and tree.purchase(id, rank) == &"purchased"
					and tree.gold() == previous_gold - prices[rank] and tree.node_info(id).rank == rank + 1,
					"charge one configured rank: %s level %d" % [id, rank + 1])
				if id == SPECIALIZATION and rank == 0:
					check(tree.node_info(ids[i + 1]).status == &"ready", "rank one opens downstream before the prerequisite is maxed")
					check(tree.purchase(id, rank) == &"stale" and tree.gold() == previous_gold - prices[rank], "replayed rank request does not buy rank two")
			check(tree.node_info(id).status == &"maxed", "maxed node stops offering upgrades: %s" % id)
			prerequisite = id
		if route == TALENTS.COMBAT:
			check(tree.node_info(WORKSHOP_FIRST).rank == 0 and tree.node_info(&"workshop_xp_1").status == &"locked",
				"upgrades do not propagate to a different route")
	check(seen.size() == 24 and tree.gold() == 0, "the whole tree costs exactly 449 gold")
	check(tree.purchase(TALENTS.SEALED_ID, 0) == &"invalid", "fully purchased tree does not unseal the third route")


func check_invalid_progress() -> void:
	var store := prepare_store(100)
	store.save.set_value("talents", "ranks", "invalid section value")
	var tree := TALENTS.new(store)
	check(tree.node_info(FIRST).rank == 0 and tree.gold() == 100, "non-dictionary rank data is ignored")
	store.save.set_value("talents", "ranks", {
		"combat_hp_1": 99,
		"combat_move_1": "1",
		"combat_specialization": 2,
		"workshop_pickup_1": -1,
		"sealed": 99,
		"unknown": 1,
	})
	tree = TALENTS.new(store)
	check(tree.node_info(FIRST).rank == 1 and tree.node_info(SECOND).rank == 0,
		"rank is clamped to max and a string rank is ignored")
	check(tree.node_info(SPECIALIZATION).rank == 0 and tree.node_info(SPECIALIZATION).status == &"locked"
		and tree.node_info(WORKSHOP_FIRST).rank == 0, "blocked downstream and negative ranks are ignored")
	check(tree.purchase(TALENTS.SEALED_ID, 0) == &"invalid" and tree.purchase(&"unknown", 0) == &"invalid"
		and tree.gold() == 100, "forged IDs cannot make a purchase")


func check_village(save_path: String) -> void:
	var village_scene := load("res://scenes/levels/village_greyford.tscn") as PackedScene
	if not check(village_scene != null, "registered village scene loads after autoloads"):
		return
	var fixture := ConfigFile.new()
	fixture.set_value("village", "coins", 35)
	fixture.set_value("material_inventory", "dew", 4)
	fixture.set_value("ability_inventory", "split", 2)
	fixture.set_value("recipe_state", "states", {"split": "found"})
	if not check(ProfileStore.write_save(fixture, save_path) == OK, "legacy fixture persisted without ranks"):
		return
	var disk_before := FileAccess.get_file_as_string(save_path)
	var village = village_scene.instantiate()
	if not check("save_path" in village, "registered village has its field script"):
		village.free()
		return
	village.save_path = save_path
	root.add_child(village)
	current_scene = village
	if not check(village.startup_complete and is_instance_valid(village.talent_tree_ui), "registered village starts and provides talent UI"):
		village.free()
		return
	village._physics_process(0.0)
	var hud_button := village.get_node_or_null("Interface/TalentButton") as Button
	if not check(hud_button != null and not hud_button.disabled, "village HUD provides an enabled talent button"):
		village.free()
		return
	var panel = village.talent_tree_ui
	var tree = village.talent_service
	check(not panel.visible and tree.gold() == 35 and tree.node_info(FIRST).rank == 0, "old save opens at rank zero")
	await process_frame
	key_event(KEY_G, true)
	await process_frame
	check(panel.visible, "G opens talent UI in the actual village")
	key_event(KEY_G, true, true)
	await process_frame
	check(panel.visible, "holding G does not toggle twice")
	key_event(KEY_G, false)
	village.player.position = village.GATE
	village._physics_process(0.0)
	check(village.player.locked, "open talent screen locks player movement")
	tap(KEY_Q)
	tap(KEY_F)
	await process_frame
	check(panel.visible and not village.workbench_ui.visible and not village.entry_select_ui.visible, "talent screen blocks workbench and gate UI")
	check(FileAccess.get_file_as_string(save_path) == disk_before, "opening UI does not modify a legacy save")
	tap(KEY_ESCAPE)
	await process_frame
	village._physics_process(0.0)
	check(current_scene == village and not panel.visible and not village.player.locked, "Esc closes only talents and restores movement")
	check(hud_button.has_focus(), "closing the panel returns focus to its village button")
	tap(KEY_SPACE)
	await process_frame
	check(not panel.visible, "the dodge key does not activate the focused HUD button")
	# Advance only the dialogue gates in this input-priority fixture; actual
	# recipe/reward transactions are covered by story_workbench_migration_smoke.
	var quest := QUEST.new()
	var seed_effect := func(_action: Dictionary, _context: Dictionary) -> Dictionary:
		return STORY_ACTION.result(STORY_ACTION.DONE)
	quest.setup(village.story_plan, village.save, {
		"grant_materials":seed_effect, "unlock_recipe":seed_effect, "notice":seed_effect,
	})
	quest.refresh()
	check(quest.complete_avg_step("V01") and quest.complete_avg_step("V02"), "fixture completes village AVG gates in order")
	quest.set_fact("c01_cleared")
	quest.refresh()
	check(quest.complete_avg_step("V03") and quest.complete_avg_step("V04", "skip"), "fixture reaches workbench gate without opening it")
	village._physics_process(0.2)
	tap(KEY_Q)
	await process_frame
	tap(KEY_G)
	await process_frame
	check(village.workbench_ui.visible and not panel.visible, "Q opens workbench and G cannot interrupt it")
	tap(KEY_ESCAPE)
	await process_frame
	village._physics_process(0.2)
	tap(KEY_F)
	await process_frame
	tap(KEY_G)
	await process_frame
	check(village.entry_select_ui.visible and not panel.visible, "F opens entry preparation and G cannot interrupt it")
	tap(KEY_ESCAPE)
	await process_frame
	hud_button.pressed.emit()
	await process_frame
	check(panel.visible, "HUD button opens the same talent interface")
	var first_button := panel.get_node_or_null(GRAPH + String(FIRST)) as Button
	var second_button := panel.get_node_or_null(GRAPH + String(SECOND)) as Button
	var specialization_button := panel.get_node_or_null(GRAPH + String(SPECIALIZATION)) as Button
	var purchase_button := panel.get_node_or_null(DETAILS + "Purchase") as Button
	var feedback := panel.get_node_or_null(DETAILS + "Feedback") as Label
	var balance := panel.get_node_or_null("Overlay/Layout/Header/Gold") as Label
	if not check(first_button != null and second_button != null and specialization_button != null
			and purchase_button != null and feedback != null and balance != null, "visible talent controls are present"):
		village.free()
		return
	first_button.pressed.emit()
	check(purchase_button.text.contains("5 金币") and not purchase_button.disabled, "first node shows its actual purchase price")
	var blocked_path := ProjectSettings.globalize_path(save_path + ".tmp")
	if check(DirAccess.make_dir_absolute(blocked_path) == OK, "fixture blocks the actual temporary save file"):
		purchase_button.pressed.emit()
		check(feedback.text.contains("保存失败") and tree.gold() == 35 and tree.node_info(FIRST).rank == 0
			and tree.node_info(SECOND).status == &"locked", "failed write rolls back rank, unlock, and gold")
		check(FileAccess.get_file_as_string(save_path) == disk_before, "failed write leaves original disk bytes intact")
		check(DirAccess.remove_absolute(blocked_path) == OK, "fixture restores writable temp path")
	purchase_button.pressed.emit()
	check(tree.node_info(FIRST).rank == 1 and tree.gold() == 30 and balance.text.contains("30"),
		"retry spends 5 gold and updates the visible balance")
	second_button.pressed.emit()
	purchase_button.pressed.emit()
	check(tree.node_info(SECOND).rank == 1 and tree.gold() == 25, "5 gold opens the second node")
	specialization_button.pressed.emit()
	await process_frame
	await process_frame
	click(purchase_button)
	await process_frame
	check(tree.node_info(SPECIALIZATION).rank == 1 and tree.gold() == 15, "mouse click spends 10 gold for specialization rank one")
	click(purchase_button, true)
	await process_frame
	check(not purchase_button.disabled and purchase_button.text.contains("15 金币")
		and tree.node_info(SPECIALIZATION).rank == 1 and tree.gold() == 15, "double-click does not accidentally buy available rank two")
	tap(KEY_G)
	await process_frame
	check(not panel.visible, "second G press returns to village")
	village.free()
	await process_frame
	var reopened = village_scene.instantiate()
	reopened.save_path = save_path
	root.add_child(reopened)
	current_scene = reopened
	if check(reopened.startup_complete and is_instance_valid(reopened.talent_service), "fresh village reloads the saved profile"):
		var reloaded_tree = reopened.talent_service
		check(reloaded_tree.gold() == 15 and reloaded_tree.node_info(SPECIALIZATION).rank == 1
			and reloaded_tree.node_info(&"combat_attack_1").status == &"ready", "gold, rank and downstream state persist after reload")
		check(reopened.profile_store.material_count("dew") == 4 and reopened.profile_store.ability_count("split") == 2
			and reopened.profile_store.recipe_state("split") == "found", "talent writes preserve material, ability and recipe data")
	reopened.free()
	await process_frame


func tap(code: Key) -> void:
	key_event(code, true)
	key_event(code, false)


func key_event(code: Key, pressed: bool, repeated := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = repeated
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func click(button: Button, double := false) -> void:
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		event.double_click = double and pressed
		root.push_input(event, true)
