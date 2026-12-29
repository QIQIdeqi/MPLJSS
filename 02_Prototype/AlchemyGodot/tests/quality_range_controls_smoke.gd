extends SceneTree

# Exercise the player's actual selectors and real casts. Frame captures use the
# same scene and input path with the production HD renderer enabled.
const MENU := "res://scenes/menu.tscn"
const STAGE := "res://scenes/skill_test_stage.tscn"
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const ICONS := preload("res://scripts/hd2d/spell_icons.gd")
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
	check(slot.item_count == 201, "picker offers all 200 skills and an empty slot")
	if not screenshot_dir.is_empty():
		stage.hd_view.world_view.attack_effects.child_entered_tree.connect(_hd_effect)
		await _capture("five-slot-controls")
	for i in range(4, 0, -1):
		choose(control("SkillSlot%d" % (i+1)), "")
	for id: String in ["sk_fireball_v2","sk_blast_flask_v5","sk_ground_spike_v7","sk_soul_needle_v1","sk_renewal_flask","sk_wave"]:
		hd_events.clear()
		if not check(choose(slot, id) and stage.quality_battle.active == [id], "immediate loadout " + id):
			continue
		var item_index := slot.selected
		check(slot.get_item_icon(item_index) == ICONS.badge(CATALOG.potion(id)) and slot.get_item_text(item_index) == CATALOG.title(id), "name and recipe mark " + id)
		var old_hp: float = stage.hp
		var captured := false
		for step in 240:
			stage._physics_process(1.0/30.0)
			if not screenshot_dir.is_empty() and not captured and hd_events.has(id) and step >= 3:
				await _capture(id)
				captured = true
		check(int(stage.build_casts.get(id,0)) > 0 and stage.build_last_cast == id, "observed live source " + id)
		if id == "sk_renewal_flask":
			check(stage.hp > old_hp, "flask heals a wounded player")
		else:
			check(stage.build_damage > 0, "observed real hit " + id)
		if not screenshot_dir.is_empty():
			check(captured, "production HD effect bound to " + id)
		print("RANGE_SKILL ", id, " casts=", stage.build_casts.get(id,0), " damage=", stage.build_damage, " hp=", stage.hp, " hd=", hd_events.get(id,0))
	choose(slot, "")
	for i in 120:
		stage._physics_process(1.0/30.0)
	check(stage.test_skills().runtimes.is_empty() and stage.quality_battle.runes.ten_bolt_slots
		and stage.build_casts.size()==1 and stage.build_casts.has("magic_bolt"), "clearing the last skill activates only the ten-socket bolt")
	choose(slot, "sk_fireball_v1")
	choose(control("SkillSlot2"), "sk_renewal_flask")
	choose(control("SkillSlot3"), "sk_fireball")
	check(stage.quality_battle.active == ["sk_fireball_v1","sk_renewal_flask","sk_fireball"], "all three skills start together")
	check(stage.quality_battle.recipe.is_empty(), "three skills do not activate resonance")
	choose(slot, "sk_fireball")
	check(stage.quality_battle.active == ["sk_fireball","sk_renewal_flask","sk_fireball_v1"], "picking an equipped skill swaps active slots")
	control("SoloPreview").pressed.emit()
	check(stage.quality_battle.active == ["sk_fireball"], "single-skill preview isolates the selected skill")
	control("SoloPreview").pressed.emit()
	check(stage.quality_battle.active.size() == 3, "preview restores original build")
	control("RetryBuild").pressed.emit()
	check(stage.quality_battle.active[0] == "sk_fireball", "retry keeps own loadout")
	var tabs := control("TestTabs") as TabBar
	tabs.current_tab = 1
	control("SwitchRuneEditor").pressed.emit()
	var sockets := control("RuneSocket") as OptionButton
	check(sockets.is_visible_in_tree() and sockets.item_count == 3 and sockets.get_item_text(2).contains("3/3"),
		"manual editor shows three socket choices")
	choose(control("RuneHost"), "sk_fireball")
	choose(control("RuneChoice"), "split")
	var rank_box := control("RuneTier") as OptionButton
	rank_box.get_popup().index_pressed.emit(2)
	check(stage.quality_battle.runes.rank("sk_fireball", "split") == 3, "rune and rank applied without restarting")
	control("RemoveRune").pressed.emit()
	check(stage.quality_battle.runes.rank("sk_fireball", "split") == 0, "removing rune applies immediately")
	control("RuneSocket").get_popup().index_pressed.emit(1)
	check(choose(control("RuneChoice"), "shot_speed") and stage.quality_battle.runes.rank("sk_fireball", "shot_speed") == 1, "shot speed rune equips through actual second-slot selector")
	rank_box.get_popup().index_pressed.emit(2)
	check(stage.quality_battle.runes.rank("sk_fireball", "shot_speed") == 3, "shot speed rune can be raised to tier three in the test UI")
	check(not choose(control("RuneChoice"), "heal_up"), "incompatible healing rune hidden from fireball")
	sockets.get_popup().index_pressed.emit(2)
	check(choose(control("RuneChoice"),"quick") and sockets.get_item_text(2).contains("速炼")
		and stage.quality_battle.runes.rank("sk_fireball","quick")==1,"third manual socket applies immediately")
	check(not choose(control("RuneHost"),"magic_bolt") and sockets.item_count==3 and sockets.selected==2,
		"a nonempty loadout only offers active skill slots")
	choose(control("RuneHost"),"sk_fireball")
	control("RemoveRune").pressed.emit()
	sockets.get_popup().index_pressed.emit(1)
	if not screenshot_dir.is_empty():
		await _capture("numeric-rune-selection")
	await check_base_rune_trials(tabs)
	control("RemoveRune").pressed.emit()
	control("Fold").pressed.emit()
	check(control("ActiveSkills").is_visible_in_tree(), "folded view still identifies the actual build")
	control("Fold").pressed.emit()
	tabs.current_tab = 2
	for family in ["star", "tide", "crystal", "aether"]:
		control("Demo_" + family).pressed.emit()
		check(stage.quality_battle.active == [panel.FAMILY_EXAMPLE[family]], "family representative " + family)
		check(observe_family(family), "visible family behavior " + family)
	control("ReturnBuild").pressed.emit()
	check(stage.quality_battle.active == ["sk_fireball", "sk_renewal_flask", "sk_fireball_v1"], "family demos restore the player build")
	check(control("LegacyMode") == null, "only the current build and rune trial are available")
	change_scene_to_file(STAGE)
	await scene_changed
	check(current_scene.quality_battle != null and current_scene._build_panel.is_visible_in_tree(), "running the range scene directly opens the five-slot controls")
	_finish()

func check_base_rune_trials(tabs: TabBar) -> void:
	var original_skills: Array = stage.quality_battle.active.duplicate()
	if not check(tabs.tab_count > 3, "base runes have a dedicated tab"):
		return
	tabs.current_tab = 3
	var choices := control("BaseRuneChoice") as OptionButton
	var tiers := control("BaseRuneTier") as OptionButton
	if not check(choices != null and tiers != null and choices.is_visible_in_tree() and tiers.is_visible_in_tree(),
			"base rune selectors visible without selecting a host or socket"):
		tabs.current_tab = 1
		return
	check(tiers.selected == 1 and tiers.item_count == 4, "trials start at tier one and offer an unruned baseline")
	for rune: String in ["quick", "damage_up", "area_up", "heal_up", "control_time", "cast_range", "zone_time", "push_distance", "shot_speed"]:
		if not check(choose(choices, rune) and stage.quality_battle.active.size() == 1, "opens single-skill trial for " + rune):
			continue
		var host: String = stage.quality_battle.active[0]
		var inventory = stage.quality_battle.runes
		var slot: int = inventory.slots[host].find(inventory._uid(host, rune))
		check(inventory.rank(host, rune) == 1 and slot in RUNES.supported_slots(host, rune, false),
			"trial equips tier one in a compatible socket for " + rune)
		if rune == "area_up":
			check_trial_hits(host, 2, "tier one blast flask reaches the closer edge dummy")
			if not screenshot_dir.is_empty():
				await _capture("base-rune-area-trial")
		elif rune == "cast_range":
			check_trial_hits(host, 1, "tier one casting range reaches a stationary target")
		tiers.get_popup().index_pressed.emit(0)
		check(stage.quality_battle.active == [host] and stage.quality_battle.runes.rank(host, rune) == 0,
			"baseline removes the rune and preserves the trial skill for " + rune)
		if rune == "area_up":
			check_trial_hits(host, 1, "baseline blast flask hits only the central dummy")
		elif rune == "cast_range":
			check_trial_hits(host, 0, "baseline casting range cannot reach any stationary target")
		tiers.get_popup().index_pressed.emit(3)
		check(stage.quality_battle.active == [host] and stage.quality_battle.runes.rank(host, rune) == 3,
			"tier three reaches the live trial for " + rune)
		if rune == "area_up":
			check_trial_hits(host, 3, "tier three blast flask reaches both edge dummies")
		tiers.get_popup().index_pressed.emit(1)
	tabs.current_tab = 1
	check(stage.quality_battle.active == original_skills and stage.quality_battle.runes.rank("sk_fireball", "shot_speed") == 3,
		"leaving trials restores the original skills and equipped rune")
	var choices_restored := control("RuneChoice") as OptionButton
	var restored_slot := control("RuneSocket") as OptionButton
	check(restored_slot.selected == 1 and choices_restored.selected >= 0
		and choices_restored.get_item_metadata(choices_restored.selected) == "shot_speed",
		"leaving trials restores the selected manual socket")

func check_trial_hits(host: String, expected: int, message: String) -> void:
	var targets: Array = stage.enemies.duplicate()
	var before := PackedFloat64Array()
	for target: Dictionary in targets:
		before.append(float(target.hp))
	# Long enough for the initial cast to land, shorter than either host's next cast.
	for frame in 45:
		stage._physics_process(1.0 / 30.0)
	var struck := 0
	for i in targets.size():
		if float(targets[i].hp) < before[i]:
			struck += 1
	var casts := int(stage.build_casts.get(host, 0))
	check(struck == expected and casts == (0 if expected == 0 else 1),
		"%s (%d targets hit, %d casts)" % [message, struck, casts])

func observe_family(family: String) -> bool:
	var old_hp: float = stage.hp
	for frame in 360:
		stage._physics_process(1.0 / 30.0)
		if family == "aether" and stage.hp > old_hp:
			return true
		for enemy: Dictionary in stage.enemies:
			if family == "star" and enemy.get("family_burn_left",0.0) > 0.0:
				return true
			if family == "tide" and stage.FAMILY_HITS.walk_scale(enemy) < 1.0:
				return true
			if family == "crystal" and enemy.get("fracture_left",0.0) > 0.0:
				return true
	return false

func _finish() -> void:
	if is_instance_valid(current_scene):
		current_scene.free()
	await process_frame
	print("QUALITY_RANGE_CONTROLS checks=%d failures=%d" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
