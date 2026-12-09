extends SceneTree

# Exercise the player's actual selectors and real casts. Frame captures use the
# same scene and input path with the production HD renderer enabled.
const MENU := "res://scenes/menu.tscn"
const STAGE := "res://scenes/skill_test_stage.tscn"
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const QUALITY := preload("res://scripts/upgrade/skill_quality_visual.gd")
var checks := 0
var failures: Array[String] = []
var screenshot_dir := ""
var stage
var panel
var hd_events := {}

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("RANGE_CONTROLS_FAIL ", message)
	return ok

func choose(box: OptionButton, value: String) -> bool:
	for i in box.item_count:
		if str(box.get_item_metadata(i)) == value:
			box.get_popup().index_pressed.emit(i)
			return true
	return false

func control(id: String) -> Control:
	return panel.find_child(id, true, false) as Control

func _hd_effect(node: Node) -> void:
	var id := String(node.get_meta("skill_id", ""))
	if not id.is_empty():
		hd_events[id] = int(hd_events.get(id, 0)) + 1

func _capture(name: String) -> void:
	panel._update_status()
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame != null and frame.save_png(screenshot_dir.path_join(name + ".png")) == OK, "capture " + name)

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			screenshot_dir = arg.trim_prefix("--capture-dir=")
	if not screenshot_dir.is_empty() and DisplayServer.get_name() == "headless":
		quit(2)
		return
	change_scene_to_file(MENU)
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	if not check(stage.scene_file_path == STAGE and stage.startup_complete, "menu opens working range"):
		_finish()
		return
	panel = stage.get_node("Interface/QualitySkillTestControls")
	if not check(panel.is_visible_in_tree() and stage.quality_battle != null, "five-slot range is the default"):
		_finish()
		return
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var slot := control("SkillSlot1") as OptionButton
	if not check(slot != null and slot.is_visible_in_tree(), "first live selector is visible"):
		_finish()
		return
	check(slot.item_count == 49, "picker offers all 48 skills and an empty slot")
	if not screenshot_dir.is_empty():
		stage.hd_view.world_view.attack_effects.child_entered_tree.connect(_hd_effect)
		await _capture("five-slot-controls")
	for i in range(4, 0, -1):
		choose(control("SkillSlot%d" % (i+1)), "")
	for id: String in CATALOG.NEW_IDS:
		hd_events.clear()
		if not check(choose(slot, id) and stage.quality_battle.active == [id], "immediate loadout " + id):
			continue
		var item_index := slot.selected
		check(slot.get_item_icon(item_index) == QUALITY.MARKS[CATALOG.quality(id)].icon, "quality badge " + id)
		var old_hp: float = stage.hp
		var captured := false
		for step in 240:
			stage._physics_process(1.0/30.0)
			if not screenshot_dir.is_empty() and not captured and hd_events.has(id) and step >= 3:
				await _capture(id)
				captured = true
		check(int(stage.build_casts.get(id,0)) > 0 and stage.build_last_cast == id, "observed live source " + id)
		if id == "sk_pulse_bandage":
			check(stage.hp > old_hp, "bandage heals a wounded player")
		else:
			check(stage.build_damage > 0, "observed real hit " + id)
		if not screenshot_dir.is_empty():
			check(captured, "production HD effect bound to " + id)
		print("RANGE_SKILL ", id, " casts=", stage.build_casts.get(id,0), " damage=", stage.build_damage, " hp=", stage.hp, " hd=", hd_events.get(id,0))
	choose(slot, "")
	for i in 120:
		stage._physics_process(1.0/30.0)
	check(stage.test_skills().runtimes.is_empty() and stage.build_casts.is_empty(), "empty build cannot cast previous skill")
	choose(slot, "sk_dual_chamber_needle")
	choose(control("SkillSlot2"), "sk_pulse_bandage")
	choose(control("SkillSlot3"), "sk_calcite_anvil")
	var level := control("ActorLevel") as OptionButton
	level.get_popup().index_pressed.emit(0)
	check(stage.quality_battle.active == ["sk_dual_chamber_needle","sk_pulse_bandage"], "actor level immediately controls active seats")
	level.get_popup().index_pressed.emit(3)
	check(stage.quality_battle.active.size() == 3, "higher actor level enables third slot")
	choose(slot, "sk_calcite_anvil")
	check(stage.quality_battle.planned == ["sk_calcite_anvil","sk_pulse_bandage","sk_dual_chamber_needle"], "picking an equipped skill swaps slots")
	control("SoloPreview").pressed.emit()
	check(stage.quality_battle.active == ["sk_calcite_anvil"], "single-skill preview isolates the selected skill")
	control("SoloPreview").pressed.emit()
	check(stage.quality_battle.active.size() == 3, "preview restores original build")
	control("RetryBuild").pressed.emit()
	check(stage.quality_battle.active[0] == "sk_calcite_anvil", "retry keeps own loadout")
	var tabs := control("TestTabs") as TabBar
	tabs.current_tab = 1
	choose(control("RuneHost"), "sk_calcite_anvil")
	choose(control("RuneChoice"), "split")
	var rank_box := control("RuneTier") as OptionButton
	rank_box.get_popup().index_pressed.emit(2)
	check(stage.quality_battle.runes.rank("sk_calcite_anvil", "split") == 3, "rune and rank applied without restarting")
	control("RemoveRune").pressed.emit()
	check(stage.quality_battle.runes.rank("sk_calcite_anvil", "split") == 0, "removing rune applies immediately")
	control("Fold").pressed.emit()
	check(control("ActiveSkills").is_visible_in_tree(), "folded view still identifies the actual build")
	control("Fold").pressed.emit()
	tabs.current_tab = 2
	for family in ["star", "tide", "crystal", "aether"]:
		control("Demo_" + family).pressed.emit()
		check(stage.quality_battle.active == [panel.FAMILY_EXAMPLE[family]], "family representative " + family)
		check(observe_family(family), "visible family behavior " + family)
	control("ReturnBuild").pressed.emit()
	check(stage.quality_battle.active == ["sk_calcite_anvil", "sk_pulse_bandage", "sk_dual_chamber_needle"], "family demos restore the player build")
	control("LegacyMode").pressed.emit()
	check(stage.quality_battle == null and stage._panel.is_visible_in_tree(), "legacy practice remains accessible")
	change_scene_to_file(STAGE)
	await scene_changed
	check(current_scene.quality_battle != null and current_scene._build_panel.is_visible_in_tree(), "running the range scene directly opens the five-slot controls")
	_finish()

func observe_family(family: String) -> bool:
	var target: Dictionary = stage.enemies[0]
	var neighbor: Dictionary = stage.enemies[1]
	var saw_mark := false
	var saw_shell := false
	var old_hp: float = stage.hp
	for frame in 480:
		var positions: Array[Vector2] = []
		for enemy in stage._test_pursuers:
			positions.append(enemy.body.position)
		stage._physics_process(1.0 / 30.0)
		match family:
			"star":
				saw_mark = saw_mark or target.get("family_fire_mark", false)
				if saw_mark and not target.get("family_fire_mark", false) and neighbor.hp < neighbor.max_hp:
					return true
			"tide":
				for enemy in stage._test_pursuers:
					if stage.FAMILY_HITS.walk_scale(enemy) < 1.0:
						return true
			"crystal":
				saw_shell = saw_shell or stage.test_skills().crystal_trait.remaining > 0
				if saw_shell and stage.test_skills().crystal_trait.remaining == 0:
					for index in mini(positions.size(), stage._test_pursuers.size()):
						if positions[index].distance_to(stage._test_pursuers[index].body.position) >= stage.SKILLS.CRYSTAL_PUSH_DISTANCE - 2.0:
							return true
			"aether":
				if stage.hp > old_hp:
					return true
	return false

func _finish() -> void:
	print("QUALITY_RANGE_CONTROLS checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
