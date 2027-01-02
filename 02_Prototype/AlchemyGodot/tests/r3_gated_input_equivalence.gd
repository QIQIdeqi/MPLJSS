extends SceneTree
## R3 gate regression from a saved 2/3-herb boundary, not a full tutorial replay.
## Run with a fresh r3h1-qa-* sandbox as HOME/XDG_DATA_HOME/XDG_CONFIG_HOME
## (or APPDATA/LOCALAPPDATA) and ALCHEMY_QA_HOME. Do not use --migration-test:
## normal profile writes, real viewport inputs and scene transitions are required.
const PROFILE := preload("res://scripts/run/profile_store.gd")
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const GATHER := preload("res://scripts/alchemy/quality_gathering.gd")
const SCALE := preload("res://scripts/village_v2_gameplay_runtime.gd")
const TRIAL := preload("res://scripts/trial_battle.gd")
const RELEASE := preload("res://tests/support/release_fixture.gd")
const STARTER := "sk_soul_needle"
var checks := 0
var failures: Array[String] = []
var observation: Array[Dictionary] = []
var pointer := Vector2.ZERO
var pointer_entered := false
var path := "user://r3h1_gate_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var locked_path := path + ".locked"

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		push_error("R3_GATE " + label)
	return ok

func _wait_for(predicate: Callable, seconds := 30.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return false

func _other_scene_ready(previous_id: int) -> bool:
	return is_instance_valid(current_scene) and current_scene.get_instance_id() != previous_id and current_scene.get("startup_complete") == true

func _settle_frames() -> void:
	# Let real village physics, the candidate debounce and camera/prompt settle.
	for frame in 4:
		await physics_frame
	await create_timer(.40, true).timeout
	await process_frame
	await process_frame

func _tap(key: int, physical := true, logical := true) -> bool:
	var matched := false
	for down in [true, false]:
		var event := InputEventKey.new()
		if physical:
			event.physical_keycode = key
		if logical:
			event.keycode = key
		event.pressed = down
		if down:
			matched = event.is_action_pressed("interact")
		root.push_input(event, true)
	return matched

func _aim(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = point - pointer
	motion.position = point
	motion.global_position = point
	pointer = point
	root.push_input(motion, true)

func _click(control: Control, wait_for_owner := false) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return check(false, "requested visible pointer target missing")
	if control is BaseButton and control.disabled:
		return check(false, "requested visible pointer target disabled")
	if not pointer_entered:
		root.notify_mouse_entered()
		pointer_entered = true
	var point := control.get_global_transform_with_canvas() * (control.size * .5)
	_aim(point)
	await process_frame
	if wait_for_owner:
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		# The settlement card was just shown. Let the containers finish sorting
		# before sending the single press at the real visible action label.
		var until := Time.get_ticks_msec() + 5000
		var owned := false
		while Time.get_ticks_msec() < until and is_instance_valid(control) and control.is_visible_in_tree():
			point = control.get_global_transform_with_canvas() * (control.size * .5)
			_aim(point)
			await process_frame
			if not is_instance_valid(control) or not control.is_visible_in_tree():
				break
			var center := control.get_global_transform_with_canvas() * (control.size * .5)
			var visible_point := root.get_visible_rect().has_point(point) and control.size.x > 0.0 and control.size.y > 0.0
			if visible_point and point.is_equal_approx(center) and root.gui_get_hovered_control() == control:
				owned = true
				break
		var target := root.gui_get_hovered_control()
		observation.append({"settlement_aim":str(point), "hovered":str(target.get_path()) if target else "", "owns_pointer":owned})
		if not check(owned, "settlement return owns the visible and laid-out pointer position"):
			return false
	# The prompt test below separately checks hover ownership. Other controls
	# may include child art; they still receive a genuine root pointer input.
	if is_instance_valid(current_scene) and "town_prompt" in current_scene and control == current_scene.town_prompt:
		if not check(root.gui_get_hovered_control() == control, "pointer reaches the SAME visible town prompt"):
			return false
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		root.push_input(click, true)
	return true

func _seed(target: String, unlock: bool) -> bool:
	if FileAccess.file_exists(target) or FileAccess.file_exists(target + ".bak") or FileAccess.file_exists(target + ".tmp"):
		return check(false, "unique fixture somehow already exists; refusing overwrite")
	var save := ConfigFile.new()
	save.set_value("quality_skills", "version", PROFILE.QUALITY_SAVE_VERSION)
	var quest = QUEST.new()
	quest.setup(load("res://stories/town_quest_plan.tres"), save)
	quest.set_opening_completed()
	quest.refresh()
	if not check(quest.complete_avg_step("V01"), "fixture completes V01 through quest runtime"):
		return false
	if unlock and not check(quest.complete_avg_step("V02"), "fixture completes V02 through quest runtime"):
		return false
	if unlock:
		save.set_value("trial", "starter", STARTER)
		save.set_value("trial", "herb_count", 2)
		# Two separate actual expeditions can consume exactly one named copy each.
		save.set_value("quality_skills", "stock", {STARTER: 3})
		save.set_value("quality_skills", "loadout", [STARTER])
	var profile := PROFILE.new()
	profile.setup(save, target)
	return check(profile.save_profile(), "current profile and its material balances saved to unique fixture")

func _disk(target: String) -> ConfigFile:
	var saved := ConfigFile.new()
	check(PROFILE.load_save(saved, target) == OK, "reload actual isolated profile")
	return saved

func _town(target: String):
	var old := current_scene
	root.get_node("RunConfig").reset()
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var menu_id: int = menu.get_instance_id()
	menu.save_path = target
	root.add_child(menu)
	current_scene = menu
	if is_instance_valid(old):
		root.remove_child(old)
		old.queue_free()
	if not await _wait_for(func(): return not menu.get_node("Actions/Continue").disabled):
		check(false, "normal Continue never became available")
		return null
	if not await _click(menu.get_node("Actions/Continue")):
		return null
	if not await _wait_for(_other_scene_ready.bind(menu_id), 60.0):
		check(false, "normal Continue did not mount the village")
		return null
	await _settle_frames()
	return current_scene if check(current_scene.level_id == &"village_greyford" and current_scene.save_path == target, "real village loaded same saved profile") else null

func _gate_standing(town, point: Vector2) -> bool:
	return point.distance_to(town.GATE) <= 90.0 and town.village_layout.is_in_walk_area(point) \
		and town.get_world_2d().direct_space_state.intersect_shape(town._combo_feet_query(point), 1).is_empty()

func _position_gate(town, returned := false) -> bool:
	# Use the actual return spawn whenever its physics-safe standing point is
	# in range; earlier village spawn is a controlled fixture relocation.
	var origin: Vector2 = town.player.position
	if returned:
		observation.append({"return_position": str(origin), "gate_distance": origin.distance_to(town.GATE)})
	await physics_frame
	if not _gate_standing(town, origin):
		var anchor: Vector2 = town.village_layout.fog_gate_return_spawn()
		if _gate_standing(town, anchor):
			town.player.position = anchor
		else:
			# Search the real layout around its gate; require actual feet
			# collision clearance and a clear route from the authored return.
			var found := false
			for radius in [36.0, 54.0, 72.0, 88.0]:
				for i in 24:
					var point: Vector2 = town.GATE + Vector2.RIGHT.rotated(i * TAU / 24.0) * radius
					if _gate_standing(town, point) and town._valid_dodge_destination(anchor, point):
						town.player.position = point
						found = true
						break
				if found:
					break
			if not check(found, "fixture has no legal feet position reachable from authored gate return"):
				return false
	await _settle_frames()
	if not check(_gate_standing(town, town.player.position), "actual settled feet in walk area, collider clear, gate within reach"):
		return false
	observation.append({"gate_fixture_staged": not town.player.position.is_equal_approx(origin), "standing_distance_px": town.player.position.distance_to(town.GATE)})
	return check(await _wait_for(func(): return town.town_candidate == town.town_fog_gate_handle and town.town_prompt.is_visible_in_tree() and town.town_prompt.target_id == town.town_fog_gate_handle),
		"after real frames the SAME fog-gate candidate/prompt is visible")

func _cancel_gate(town, label: String) -> bool:
	var ui = town.entry_select_ui
	if not await _click(ui.back_button):
		return check(false, label + " visible Cancel unavailable")
	if not check(await _wait_for(func(): return not ui.visible), label + " cancel closes gate"):
		return false
	await _settle_frames()
	return await _position_gate(town)

func _probe_gate(town, kind: String, required: bool) -> bool:
	var ui = town.entry_select_ui
	var prior_prompt: bool = town.town_prompt.is_visible_in_tree()
	var prior_target: String = str(town.town_candidate)
	var matched := false
	if kind == "mouse":
		if not await _click(town.town_prompt):
			return false
	else:
		matched = _tap(KEY_F, kind != "logical", kind != "physical")
	await _settle_frames()
	var opened: bool = ui.visible
	observation.append({"input": kind, "before_prompt":prior_prompt, "before_target":prior_target, "delivery": "synthetic viewport input (not OS hardware)", "input_map_match": matched if kind != "mouse" else null,
		"gate_opened": opened, "target": str(town.town_candidate), "prompt_visible": town.town_prompt.visible})
	print("R3_GATE_INPUT ", JSON.stringify(observation.back()))
	if required or matched:
		if not check(opened, kind + " reaches the same real gate"):
			return false
	# A logical-only synthetic event may not match the physical InputMap.
	# Record the result, not an unproved explanation of the user's device.
	if opened:
		return await _cancel_gate(town, kind)
	return true

func _other_modal(town) -> bool:
	_tap(KEY_Q)
	if not check(await _wait_for(func(): return town.workbench_ui.visible), "real Q opened ordinary workshop"):
		return false
	_tap(KEY_F, true, false)
	await _settle_frames()
	if not check(not town.entry_select_ui.visible and town.workbench_ui.visible, "workshop owns input: F cannot open the fog gate"):
		return false
	_tap(KEY_ESCAPE)
	if not check(await _wait_for(func(): return not town.workbench_ui.visible), "Esc closes workshop"):
		return false
	await _settle_frames()
	return await _position_gate(town)

func _materials(saved: ConfigFile) -> Dictionary:
	var values := {}
	if saved.has_section("material_inventory"):
		for key in saved.get_section_keys("material_inventory"):
			values[key] = saved.get_value("material_inventory", key)
	return values

func _depart(town):
	var town_id: int = town.get_instance_id()
	var before := _disk(path)
	var stock: Dictionary = before.get_value("quality_skills", "stock", {})
	var previous: String = before.get_value("entry", "last_id", "")
	var ui = town.entry_select_ui
	_tap(KEY_F, true, false)
	if not check(await _wait_for(func(): return ui.visible), "physical F opens the actual gate for departure"):
		return null
	if not check(ui.level_buttons.has(&"greyford_01"), "ordinary Greyford is offered"):
		return null
	if not await _click(ui.level_buttons[&"greyford_01"]):
		return null
	await process_frame
	if not ui.skill_page.visible:
		if not await _click(ui.confirm_button):
			return null
	if not check(await _wait_for(func(): return ui.skill_page.visible), "real gate confirmation opens loadout"):
		return null
	if ui.skill_page.draft.is_empty():
		if not check(ui.skill_page.cards.has(STARTER), "owned starter shown") or not await _click(ui.skill_page.cards[STARTER]):
			return null
	if not check(ui.skill_page.draft == [STARTER], "one owned skill selected, no hidden cost"):
		return null
	if not await _click(ui.confirm_button):
		return null
	if not check(await _wait_for(_other_scene_ready.bind(town_id), 60.0), "one actual submit mounts a new battle"):
		return null
	var battle = current_scene
	var committed := _disk(path)
	var id: String = committed.get_value("entry", "last_id", "")
	var active: Dictionary = committed.get_value("quality_run", "active", {})
	var after: Dictionary = committed.get_value("quality_skills", "stock", {})
	var expected := stock.duplicate()
	expected[STARTER] = int(stock.get(STARTER, 0)) - 1
	observation.append({"entry_id":id,"copies_before":stock.get(STARTER,0),"copies_after":after.get(STARTER,0),"materials_unchanged":_materials(committed)==_materials(before)})
	check(battle.level_id == &"greyford_01" and battle.save_path == path and id != previous and not id.is_empty(), "ordinary Greyford new receipt in same profile")
	check(active.get("run_id") == id and battle.run_manager.run_id == id and committed.get_value("entry", "skill_copies", []) == [STARTER], "one actual run/entry/checkpoint binding")
	check(after == expected and _materials(committed) == _materials(before), "only one starter copy charged")
	return battle

func _dew_far(battle) -> bool:
	var g = battle.quality_gathering
	if not check(is_instance_valid(g) and g.first_trip and g.sites.size() == 3 and TRIAL.herb_count(battle.save) == 2, "saved 2/3 first-trip boundary restored"):
		return false
	if not check(await _wait_for(func(): return g.sites[2].has("position"), 20.0), "real reachable dew marker spawned"):
		return false
	# 0.7m is 70px in this project; real interaction reach is 60px.
	var site: Vector2 = g.sites[2].position
	var distance: float = .7 * SCALE.PIXELS_PER_METER
	if not check(distance > GATHER.REACH, "0.7m is beyond actual gathering reach"):
		return false
	var found := false
	for i in 16:
		var point := site + Vector2.RIGHT.rotated(i * TAU / 16.0) * distance
		if battle._gate_walk_clear(point, site):
			battle.player.position = point
			found = true
			break
	if not check(found, "fixture found a clear 0.7m approach without moving the actual dew site"):
		return false
	await physics_frame
	if not check(absf(battle.player.position.distance_to(site) - distance) < 2.0, "actual player still at 0.7m"):
		return false
	var trace: int = g.trace
	var ledger: int = battle.run_manager.ledger.total()
	var matched := _tap(KEY_F, true, false)
	await process_frame
	observation.append({"dew_distance_px": battle.player.position.distance_to(site), "reach_px": GATHER.REACH,
		"physical_match": matched, "trace_before": trace, "trace_after": g.trace})
	return check(matched and g.trace == trace and not g.sites[2].get("harvested", false) and battle.run_manager.ledger.total() == ledger and not battle.get_node_or_null("Interface/NovicePage"), "0.7m F correctly cannot collect dew or advance clue")

func _return(battle):
	var battle_id: int = battle.get_instance_id()
	var id: String = battle.run_manager.run_id
	# Controlled battle end, not a claim of real combat completion. The return
	# button runs the normal settlement/scene transition against real disk.
	battle.finish(false)
	var button = battle.get_node_or_null("Interface/RunSettlement/Panel/Summary/Return")
	if not check(is_instance_valid(button) and button.visible, "ordinary settlement return is present"):
		return null
	if not await _click(button, true):
		return null
	if not check(await _wait_for(_other_scene_ready.bind(battle_id), 60.0), "real settlement click returned to village"):
		return null
	var town = current_scene
	await _settle_frames()
	check(town.level_id == &"village_greyford" and town.save_path == path and town.profile_store.has_settled(id), "same save and exactly this run's settlement")
	observation.append({"settled_id":id,"recorded":town.profile_store.has_settled(id),"v02":town.town_done(&"V02")})
	check(TRIAL.herb_count(town.save) == 2 and town.town_done(&"V02"), "returned profile retains V02 and 2/3 herb state")
	return town

func _exercise() -> void:
	if not _seed(locked_path, false):
		return
	var town = await _town(locked_path)
	if not is_instance_valid(town) or not await _position_gate(town):
		return
	_tap(KEY_F, true, false)
	await _settle_frames()
	if not check(not town.town_done(&"V02") and not town.entry_select_ui.visible, "V02-not-complete correctly blocks gate"):
		return
	if not _seed(path, true):
		return
	town = await _town(path)
	if not is_instance_valid(town) or not await _position_gate(town):
		return
	var initial := _disk(path)
	if not check(initial.get_value("quality_skills", "version", 0) == PROFILE.QUALITY_SAVE_VERSION and int(initial.get_value("quality_skills", "stock", {}).get(STARTER, 0)) == 3, "ordinary current-version fixture starts with all three copies"):
		return
	if not check(town.town_done(&"V02") and TRIAL.herb_count(initial) == 2, "actual saved V02 + 2/3"):
		return
	for visit in 3:
		if not await _probe_gate(town, "physical", true):
			return
		if not await _probe_gate(town, "logical", false):
			return
		if not await _probe_gate(town, "mouse", true):
			return
		if not await _other_modal(town):
			return
		var unchanged := _disk(path)
		if not check(unchanged.get_value("quality_skills", "stock", {}) == initial.get_value("quality_skills", "stock", {}) and unchanged.get_value("entry", "last_id", "") == initial.get_value("entry", "last_id", "") and _materials(unchanged) == _materials(initial), "open/cancel/probes/modal cause zero entry charge"):
			return
		if visit == 2:
			break
		var battle = await _depart(town)
		if not is_instance_valid(battle):
			return
		if visit == 0 and not await _dew_far(battle):
			return
		town = await _return(battle)
		if not is_instance_valid(town) or not await _position_gate(town, true):
			return
		initial = _disk(path)

func _run() -> void:
	var sandbox := OS.get_environment("ALCHEMY_QA_HOME").replace("\\", "/").simplify_path()
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if OS.get_cmdline_user_args().has("--migration-test") or not sandbox.is_absolute_path() or not sandbox.get_file().begins_with("r3h1-qa-") or not user.begins_with(sandbox + "/"):
		push_error("Use a fresh r3h1-qa-* user-data sandbox, set ALCHEMY_QA_HOME; no --migration-test.")
		quit(4)
		return
	await _exercise()
	# Do not erase either isolated fixture; evidence owner can inspect it.
	await RELEASE.finish(self)
	print("R3_GATED_INPUT checks=%d failures=%d evidence=%s" % [checks, failures.size(), JSON.stringify(observation)])
	quit(int(not failures.is_empty()))
