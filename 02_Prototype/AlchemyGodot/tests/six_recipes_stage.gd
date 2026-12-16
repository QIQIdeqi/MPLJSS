extends SceneTree
## Level-one recipes through the real practice controls, battle loop, HUD and boss handoff.

const DATA := preload("res://data/skills/skill_data.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
const LEGACY := preload("res://tests/legacy_combo_checkpoint.gd")
const FUSE := &"combo_moth_lamp"
const STAR := &"combo_hot_rivet"
const CAGE := &"combo_polarizer"
const CORE := &"combo_crystal_rollers"
const ZIPPER := &"combo_copy_film"
const SCALES := &"combo_distilling_scales"
const RECIPES := [FUSE, STAR, CAGE, CORE, ZIPPER, SCALES]
const STEP := 1.0 / 60.0

var checks := 0
var failures := 0
var basic_casts := 0


class RuntimeLog extends Logger:
	var errors := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _why: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors += 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		printerr("Run with --migration-test and an isolated APPDATA directory.")
		quit(1)
		return
	var logger := RuntimeLog.new()
	OS.add_logger(logger)
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	stage.start_in_legacy_demo = true
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.crit_chance = 0.0
	if stage.has_method("test_skills") and stage.startup_complete:
		stage.player.set_physics_process(false)
		stage.test_skills().basic_skill_cast.connect(_count_cast)
		_practice(stage)
	else:
		_expect(false, "practice scene starts")
	stage.free()
	_battle()
	_expect(logger.errors == 0, "Godot reports no runtime errors")
	OS.remove_logger(logger)
	print("SIX_RECIPES_STAGE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _expect(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", note)


func _count_cast() -> void:
	basic_casts += 1


func _advance(field, frames: int, practice := false) -> void:
	for i in frames:
		if practice:
			field._physics_process(STEP)
		else:
			field.advance_combat_skills(STEP, false)


func _visual(field, id: StringName) -> Dictionary:
	for node in field.effects.get_children():
		if not node.is_queued_for_deletion() and node.get_meta("skill_id", &"") == id:
			return node.art.state
	return {}


func _parents_quiet(manager: SkillManager, id: StringName, initial_casts: int) -> bool:
	var recipe := DATA.combo_by_id(id)
	for ingredient in recipe.parents:
		var rt := manager.runtime_for(ingredient)
		if rt == null or rt.level != 1 or rt.cooldown_left > 0.0 or rt.cooldown_total > 0.0 or manager.fusion_for(rt).get("id") != id:
			return false
	return basic_casts == initial_casts


func _demo(stage, id: StringName) -> bool:
	var panel = stage._panel
	panel._tabs.current_tab = 1
	var button: Button = panel._combo_buttons.get(id)
	_expect(button != null, "%s has a practice combo button" % id)
	if not button:
		return false
	button.pressed.emit()
	var skills: SkillManager = stage.test_skills()
	var pair: Array = DATA.combo_by_id(id).parents
	var valid := skills.runtimes.size() == 2
	for ingredient in pair:
		var rt := skills.runtime_for(ingredient)
		valid = valid and rt != null and rt.level == 1
	_expect(valid, "%s selects its two actual level-one ingredients" % id)
	_expect(panel._test_condition_button.visible, "%s provides a clickable demonstration" % id)
	panel._test_condition_button.pressed.emit()
	return valid


func _practice(stage) -> void:
	for id: StringName in RECIPES:
		if not _demo(stage, id):
			continue
		var initial_casts := basic_casts
		var health: float = stage.hp
		var gap := _gap(stage)
		_advance(stage, 2, true)
		var state := _visual(stage, id)
		_expect(not state.is_empty(), "%s real practice cast spawns its PixelFX playback" % id)
		if state.is_empty():
			continue
		match id:
			FUSE:
				_advance(stage, 31, true)
				_expect(stage.enemies[0].hp == 72 and stage.enemies[1].hp == 100,
					"the fire head reaches the front before the second bend")
				_advance(stage, 46, true)
				_expect(_health(stage) == [72.0, 72.0, 72.0], "fixed burning wire passes each practice anchor once")
			STAR:
				_advance(stage, 38, true)
				_expect(stage.enemies[0].hp == 72 and stage.enemies[2].hp == 100 and state.children.size() == 3,
					"single mother star impacts the front before the three children arrive")
				_advance(stage, 31, true)
				_expect(_health(stage) == [72.0, 80.0, 80.0, 80.0, 100.0], "three rear lanes are hit and side target is safe")
			CAGE:
				_advance(stage, 20, true)
				_expect(stage.crystal_recipes.holds(stage.enemies[1]) and not stage.crystal_recipes.holds(stage.enemies[0]),
					"closed prison holds an elite inside its walls and leaves the outside dummy free")
				_advance(stage, 34, true)
				_expect(_health(stage) == [100.0, 64.0, 64.0] and not stage.crystal_recipes.holds(stage.enemies[1]),
					"collapse hits the occupants once and frees them")
			CORE:
				_advance(stage, 26, true)
				_expect(stage.enemies[0].hp == 76 and stage.enemies[2].hp == 100, "rolling core bites the front first")
				_advance(stage, 34, true)
				_expect(_health(stage) == [76.0, 76.0, 76.0] and state.tier == 2, "two growths let the core reach both offset rear dummies")
			ZIPPER:
				_advance(stage, 20, true)
				_expect(_gap(stage) < gap - 4.0 and stage.enemies[0].hp == 100, "zipper pulls the pair together before the clasp")
				_advance(stage, 25, true)
				_expect(_gap(stage) < 5.0 and _health(stage) == [68.0, 68.0, 100.0], "clasp damages the two pulled dummies and spares the outsider")
			SCALES:
				_advance(stage, 43, true)
				_expect(stage.aether_recipes.is_guarding() and stage.hp == health, "filled scales wait for the actual incoming hit")
				_advance(stage, 38, true)
				_expect(stage.hp == health - 6.0 and state.absorbed == 12.0 and state.landed,
					"real eighteen-damage demonstration loses six HP and expels the stored pressure")
				_expect(_health(stage) == [76.0, 100.0, 100.0], "counter-steam hits the marked front enemy for twenty-four")
		_expect(_parents_quiet(stage.test_skills(), id, initial_casts), "%s parents remain fully ready and emit no cast events" % id)
		_expect(float(stage.test_skills().chain_cooldowns.get(id, 0.0)) > 0, "%s owns the remaining cooldown" % id)


func _gap(stage) -> float:
	return stage.enemies[0].body.position.distance_to(stage.enemies[1].body.position)


func _health(stage) -> Array:
	return stage.enemies.map(func(e: Dictionary) -> float: return e.hp)


func _battle() -> void:
	var field = load("res://scenes/battle.tscn").instantiate()
	field.field_seed = 22147
	field.incoming_run = LEGACY.create("six_recipes_campaign")
	root.add_child(field)
	field.set_physics_process(false)
	if not field.has_method("advance_combat_skills") or not field.startup_complete:
		_expect(false, "production field starts")
		field.free()
		return
	field.player.set_physics_process(false)
	for i in 3:
		if field.enemies.size() < 3:
			field.spawn_enemy(ENEMY.Kind.SKELETON)
	if field.enemies.size() < 3:
		_expect(false, "production field supplies three live opponents")
		field.free()
		return
	var manager: SkillManager = field.alchemy_system.skills
	manager.basic_skill_cast.connect(_count_cast)
	var origin: Vector2 = field.player.position
	# Keep the formal arena test close to spawn, with the same three living targets throughout.
	for id: StringName in RECIPES:
		field.clear_combat_effects()
		manager.clear()
		_place(field, origin)
		for ingredient in DATA.combo_by_id(id).parents:
			manager.add_skill(ingredient)
		var initial_casts := basic_casts
		var health: float = field.hp
		_advance(field, 2)
		var state := _visual(field, id)
		_expect(not state.is_empty(), "%s automatically casts in the production battle" % id)
		if id == SCALES:
			_advance(field, 26)
			field.hurt_cooldown = 0
			field.hurt(18.0, Vector2.ZERO, field.enemies[0].body)
			_expect(field.hp == health - 6.0, "production hurt pipeline pays only the six remaining damage")
		_advance(field, 90)
		_expect(field.enemies.any(func(e: Dictionary) -> bool: return e.hp < 500.0), "%s actually damages a production enemy" % id)
		_expect(_parents_quiet(manager, id, initial_casts), "%s production ingredients neither cast nor spend their cooldown" % id)
		var hud = field.get_node("Interface/CombatHUD")
		hud.update_slots()
		var caption: String = hud.get_node("Bottom/Slot0").tooltip_text
		_expect(hud.slot_cooldowns[0].shown_skill == id and hud.slot_cooldowns[0].seconds.visible
			and hud.slot_cooldowns[1].skill_name.text == "素材" and caption.contains(DATA.combo_by_id(id).name)
			and caption.contains("融合技"), "%s is named as a fusion with its own active cooldown in the combat HUD" % id)
	_fusion_card(field, manager)
	_mica_transition(field, manager, origin)
	_legacy(field, manager, origin)
	_handoff(field, manager, origin)


func _place(field, origin: Vector2) -> void:
	field.player.position = origin
	for i in field.enemies.size():
		var entry: Dictionary = field.enemies[i]
		entry.hp = 500.0
		entry.max_hp = 500.0
		entry.body.position = origin + Vector2(33.0 + i * 20.0, 1.0 if i == 1 else 0.0)


func _fusion_card(field, manager: SkillManager) -> void:
	manager.clear()
	for id: StringName in [&"sk_iceland_prism", &"sk_thunder_salt", &"sk_soul_needle",
			&"sk_gravity_stone", &"sk_fire_oil", &"sk_wind_boots"]:
		manager.add_skill(id)
	manager.active_runes = {&"echo": {}, &"reserve": {}}
	field.skill_draft.assign([field.alchemy_system.upgrades.new_skill_card(DATA.by_id(&"sk_mica_armor"))])
	var panel: Control = field.skill_alchemy_panel
	if field.toggle_skill_alchemy():
		var hint := panel.find_child("ActiveRuneHint", true, false) as Label
		_expect(hint != null and hint.text.contains("回响符文"), "Candidate shows the rune of the prospective fusion")
		panel._pick(&"sk_mica_armor")
		panel._select_outgoing(&"sk_iceland_prism")
		hint = panel.find_child("ActiveRuneHint", true, false) as Label
		_expect(hint != null and hint.text.contains("蓄放符文") and panel.find_child("SkillCombinationHint", true, false) == null,
			"Replacing the fusion partner previews standalone mica's rune")
		panel._select_outgoing(&"sk_thunder_salt")
		hint = panel.find_child("ActiveRuneHint", true, false) as Label
		_expect(hint != null and hint.text.contains("回响符文"), "Keeping prism restores the cage rune")
		field.toggle_skill_alchemy()
	else:
		_expect(false, "Paid candidate opens the production skill alchemy desk")
	field.skill_draft.clear()
	manager.active_runes.clear()


func _mica_transition(field, manager: SkillManager, origin: Vector2) -> void:
	field.clear_combat_effects()
	manager.clear()
	_place(field, origin)
	manager.add_skill(&"sk_mica_armor")
	_advance(field, 2)
	_expect(manager.mica_layers() == 3, "standalone mica casts and gives three real layers")
	var before := _visual(field, &"sk_mica_armor")
	manager.add_skill(&"sk_iceland_prism")
	_expect(manager.mica_layers() == 0 and not before.is_empty() and before.finished,
		"adding prism during active mica protection ends its visible and mechanical layers immediately")
	var rt := manager.runtime_for(&"sk_mica_armor")
	manager.runtimes.erase(manager.runtime_for(&"sk_iceland_prism"))
	_advance(field, ceili((rt.cooldown_left + 0.05) / STEP))
	_expect(manager.mica_layers() == 3 and manager.fusion_for(rt).is_empty(), "removing partner restores independent mica at the next legal cast")


func _legacy(field, manager: SkillManager, origin: Vector2) -> void:
	field.clear_combat_effects()
	manager.clear()
	_place(field, origin)
	var id := &"combo_thunder_coat"
	for ingredient in DATA.combo_by_id(id).parents:
		manager.add_skill(ingredient)
	var count := basic_casts
	_advance(field, 70)
	_expect(manager.combo_rules.scale(id) == 1.0 and basic_casts >= count + 2, "existing thunder coat stays independent and both parents cast")
	for rt in manager.runtimes:
		_expect(manager.fusion_for(rt).is_empty() and rt.cooldown_total > 0.0, "legacy parent keeps its individual cooldown")


func _handoff(field, manager: SkillManager, origin: Vector2) -> void:
	field.clear_combat_effects()
	manager.clear()
	_place(field, origin)
	for ingredient in DATA.combo_by_id(STAR).parents:
		manager.add_skill(ingredient)
	_advance(field, 4)
	var active := _visual(field, STAR)
	var remaining := float(manager.chain_cooldowns.get(STAR, 0.0))
	var snapshot: Dictionary = field.capture_run()
	var next = field.prepare_stage(&"greyford_01_boss", snapshot)
	if next == null:
		_expect(false, "boss room is prepared from a real campaign snapshot")
		field.free()
		return
	field.publish_stage(next)
	var restored: SkillManager = next.alchemy_system.skills
	_expect(not active.is_empty() and active.finished and _visual(next, STAR).is_empty(),
		"room handoff ends the in-flight cast and creates no duplicate in the boss room")
	_expect(remaining > 0.0 and is_equal_approx(float(restored.chain_cooldowns.get(STAR, 0)), remaining) and
		restored.unlocked_chains().any(func(row: Dictionary) -> bool: return row.id == STAR),
		"the two equipped ingredients and exact remaining fusion cooldown survive the room change")
	next.free()
