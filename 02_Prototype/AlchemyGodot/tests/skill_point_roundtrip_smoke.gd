extends SceneTree
const CATALOG := preload("res://levels/catalog.tres")
const FORGE := preload("res://scripts/upgrade/skill_alchemy_panel.gd")
const SKILLS := preload("res://data/skills/skill_data.gd")
const QUICK := preload("res://scripts/run/quick_alchemy.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SKILL_POINTS_FAIL ", label)
func field_for(seed: int, state := {}) -> Node2D:
	var field := (load(CATALOG.find_level(&"greyford_01").scene_path) as PackedScene).instantiate()
	field.field_seed = seed
	field.stage_active = false
	field.incoming_run = state
	root.add_child(field)
	current_scene = field
	field.stage_active = true
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.until_spawn = 999.0
	for mob in field.enemies:
		mob.body.queue_free()
	field.enemies.clear()
	return field
func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	var field := field_for(1001)
	var panel := field.skill_alchemy_panel as FORGE
	var skills: SkillManager = field.alchemy_system.skills
	expect(panel != null and not panel.visible and not field.toggle_skill_alchemy(), "unearned point cannot open panel")
	expect(not field.roll_skill_draft() and field.skill_points == 0, "no free rolls")
	field.hp = 30.0
	field.xp = field.xp_needed()
	field._physics_process(0.02)
	expect(field.hp == field.MAX_HP and field.skill_points == 1 and field.level == 2 and not panel.visible and not paused,
		"XP grants skill point, heals and does not pause")
	field._physics_process(0.20)
	var q := InputEventAction.new()
	q.action = &"alchemy"
	q.pressed = true
	root.push_input(q)
	expect(panel.visible and paused and field.level_feedback.is_active(), "real Q opens immediately inside the one-second window")
	expect(not field.capture_run().level_alchemy_pending, "successful manual open cancels the scheduled opening")
	field.toggle_skill_alchemy()
	await panel.closed
	field._physics_process(1.1)
	expect(not panel.visible and not paused, "closing manual open does not trigger a second popup after the deadline")
	expect(field.toggle_skill_alchemy() and paused, "manual reopen remains available while a point is unspent")
	expect(field.skill_draft.is_empty(), "opening does not spend a point or reveal cards")
	expect(field.roll_skill_draft() and field.skill_points == 0 and field.skill_draft.size() == 3, "one point pays for three cards")
	for entry: Dictionary in field.skill_draft:
		var data: Dictionary = SKILLS.by_id(entry.skill_id)
		expect(is_equal_approx(entry.cooldown_seconds, float(data.cooldowns[0])) and not entry.effect_desc.is_empty(),
			"paid candidate has one structured base cooldown and effect")
		expect(not entry.effect_desc.contains("\n冷却 ") and not String(entry.category).is_empty()
			and not String(entry.attribute).is_empty(), "candidate comparison fields don't repeat the footer in the effect")
	var issued: Array = field.skill_draft.duplicate(true)
	expect(not field.roll_skill_draft() and field.skill_draft == issued, "no points cannot replace paid cards")
	expect(not field.learn_draft_skill(&"not_a_skill"), "arbitrary skill not offered cannot be learned")
	field.toggle_skill_alchemy()
	await panel.closed
	expect(not paused and not panel.visible and field.skill_draft == issued, "close resumes battle without losing a paid roll")
	expect(field.toggle_skill_alchemy() and paused, "last-point roll can reopen at zero")
	var first := StringName(issued[0].skill_id)
	expect(field.learn_draft_skill(first) and skills.runtimes.size() == 1 and field.skill_points == 0 and field.skill_draft.is_empty(),
		"learn into empty slot at no further charge")
	field.toggle_skill_alchemy()
	await panel.closed
	expect(not paused and not field.toggle_skill_alchemy(), "once last paid roll used, zero balance cannot reopen")
	field.skill_points = 2
	var run_skill := skills.runtime_for(first)
	var starting := run_skill.level
	expect(field.spend_skill_point_upgrade(first) and field.skill_points == 1 and run_skill.level == starting + 1 and not paused,
		"direct upgrade increments live skill once, spends one and never opens modal")
	run_skill.level = UpgradeManager.MAX_SKILL_LEVEL
	expect(not field.spend_skill_point_upgrade(first) and field.skill_points == 1, "maxed skill cannot consume a point")
	var deck_slot := 2
	for row: Dictionary in SKILLS.ROWS:
		if skills.runtimes.size() >= skills.max_skill_slots:
			break
		skills.add_skill(StringName(row.id))
	var old := skills.runtimes[deck_slot].skill_id
	var prior_level: int = field.level
	var prior_points: int = field.skill_points
	field.hp = field.MAX_HP - 12.0
	field.xp = field.xp_needed()
	field._physics_process(0.02)
	field._physics_process(1.02)
	expect(field.level == prior_level + 1 and field.skill_points == prior_points + 1 and field.hp == field.MAX_HP,
		"a full roster still levels, heals and receives the skill point")
	expect(not field.skill_alchemy_open() and not paused and not field.capture_run().level_alchemy_pending,
		"a full roster skips auto-opening after the one-second delay")
	field.skill_points = 3
	expect(field.toggle_skill_alchemy() and field.roll_skill_draft(), "six-slot roster can still roll new skills")
	var before: Array = field.skill_draft.map(func(card: Dictionary) -> StringName: return StringName(card.skill_id))
	expect(field.skill_points == 2 and before.all(func(id: StringName) -> bool: return not skills.has_skill(id)),
		"draft never includes an equipped skill")
	expect(field.roll_skill_draft() and field.skill_points == 1 and field.skill_draft.size() == 3
		and field.skill_draft.all(func(card: Dictionary) -> bool: return not before.has(StringName(card.skill_id))),
		"paid reroll changes all offers when enough new skills exist")
	var incoming := StringName(field.skill_draft[0].skill_id)
	expect(not field.learn_draft_skill(incoming) and not field.learn_draft_skill(incoming, &"no_slot"), "full belt needs a valid explicit replace target")
	expect(field.learn_draft_skill(incoming, old) and not skills.has_skill(old) and skills.runtimes[deck_slot].skill_id == incoming
		and skills.runtimes[deck_slot].level == 1 and skills.runtimes.size() == 6 and field.skill_points == 1,
		"replacement keeps the chosen slot and charges nothing beyond the roll")
	expect(not field.learn_draft_skill(incoming, old), "repeated selection cannot spend or grant again")
	expect(field.roll_skill_draft() and field.skill_points == 0, "paid replacement draft stays actionable at zero")
	field.toggle_skill_alchemy()
	await panel.closed
	var state: Dictionary = field.capture_run()
	var boss: Node2D = field.prepare_stage(&"greyford_01_boss", state)
	expect(boss != null and boss.skill_points == 0 and boss.skill_draft == field.skill_draft
		and boss.alchemy_system.skills.runtime_for(incoming).level == 1,
		"boss handoff retains unresolved offers and equipped roster")
	if boss:
		boss.free()
	field.queue_free()
	await process_frame
	expect(int(QUICK.resume_state({"reward":"level", "state":{}}).skill_points) == 1,
		"an old unresolved quick-alchemy reward recovers as exactly one point")
	expect(not QUICK.resume_state({"reward":"level","state":{"level":2},"selected":{"skill_id":first}}).has("skill_points"),
		"an already-resolved legacy reward does not receive an extra point")
	print("SKILL_POINTS checks=%d failures=%d" % [checks,failures])
	quit(int(failures > 0))
