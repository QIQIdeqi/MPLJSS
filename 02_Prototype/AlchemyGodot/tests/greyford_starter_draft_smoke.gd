extends SceneTree
const UPGRADES := preload("res://scripts/upgrade/upgrade_manager.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func expect(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(title)
func get_ids(cards: Array) -> Array:
	return cards.map(func(card: Dictionary) -> StringName: return StringName(card.skill_id))
func has_sweep(ids: Array) -> bool:
	return ids.any(func(id: StringName) -> bool: return UPGRADES.OPENING_SWEEP_SKILLS.has(id))
func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	# New expeditions use the rune editor. Keep the original draft assertions
	# on a real legacy handoff, as in skill_alchemy_panel_smoke.
	var live := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	root.add_child(live)
	current_scene = live
	live.set_physics_process(false)
	live.player.set_physics_process(false)
	live.stage_active=true
	expect(live.quality_battle!=null and not live.can_roll_skill_draft(),"new expeditions cannot roll retired skill cards")
	expect(live.toggle_skill_alchemy() and live.quality_rune_panel.visible and paused,"live empty build opens the rune editor")
	if live.skill_alchemy_open(): live.toggle_skill_alchemy()
	live.queue_free()
	await process_frame
	paused=false
	field.incoming_run=preload("res://tests/legacy_combo_checkpoint.gd").create("greyford_starter_legacy")
	root.add_child(field)
	current_scene = field
	field.stage_active=true
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	expect(field.alchemy_system.skills.runtimes.is_empty(), "the free first skill is not silently equipped")
	field.skill_points = 2
	expect(field.toggle_skill_alchemy() and paused and field.roll_skill_draft(), "live Q and a charged point generate a draft")
	var old := get_ids(field.skill_draft)
	expect(old.size() == 3 and has_sweep(old) and field.skill_points == 1, "starter contains one or more real clear skills and costs one point")
	expect(field.roll_skill_draft(), "reroll spends the other point")
	var fresh := get_ids(field.skill_draft)
	expect(fresh.size() == 3 and has_sweep(fresh) and not fresh.any(func(id: StringName) -> bool: return old.has(id)),
		"reroll remains diverse and preserves the starter option")
	expect(fresh.size()==3 and field.learn_draft_skill(fresh[1]) and field.skill_points == 0, "any authored card remains selectable and does not charge a second point")
	field.alchemy_system.skills.runtimes.clear()
	var manager = field.alchemy_system.upgrades
	var positions := {}
	var candidates := {}
	for seed in 96:
		manager.rng.seed = seed
		var ids := get_ids(manager.roll_new([], true))
		expect(ids.size() == 3 and has_sweep(ids) and ids[0] != ids[1] and ids[0] != ids[2] and ids[1] != ids[2], "96 deterministic seeds retain 3 unique options")
		for i in ids.size():
			if UPGRADES.OPENING_SWEEP_SKILLS.has(ids[i]):
				positions[i] = true
				candidates[ids[i]] = true
	expect(positions.size() == 3 and candidates.size() >= 4, "the starter option is not always in the same slot or always the same skill")
	print("GREYFORD_STARTER_DRAFT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
