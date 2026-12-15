extends SceneTree
## Exercise the real Q controls and deterministic small pools without using player saves.
const SKILLS := preload("res://data/skills/skill_data.gd")
const UPGRADES := preload("res://scripts/upgrade/upgrade_manager.gd")
const SOUL := &"sk_soul_needle"
const ACID := &"sk_corrosive_flask"

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(title)

func _ids(cards: Array) -> Array:
	return cards.map(func(card: Dictionary) -> StringName: return StringName(card.skill_id))

func _has_sweep(ids: Array) -> bool:
	return ids.any(func(id: StringName) -> bool: return UPGRADES.OPENING_SWEEP_SKILLS.has(id))

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	_test_small_pool()
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	var effects := {"attribute":"tide", "spec_rank":2, "opening_rank":1, "opening_skill":String(SOUL), "reroll_rank":1}
	field.talent_effects = effects
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var manager: UpgradeManager = field.alchemy_system.upgrades
	var panel: Control = field.skill_alchemy_panel
	var skills: SkillManager = field.alchemy_system.skills
	var starter := skills.runtime_for(SOUL)
	check(field.level == 1 and field.skill_points == 0 and skills.runtimes.size() == 1 and starter != null and starter.level == 1,
		"Fresh departure equips the level-one starter in one normal slot before earning a point")
	var dummy: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(0), field.player.position + Vector2.RIGHT * 35.0, 5.0)
	var hp_before := float(dummy.hp)
	for frame in 60:
		field.alchemy_system.tick(1.0 / 60.0, field.player.position, [dummy], field.damage_brew_enemy)
	check(dummy.hp < hp_before and field.skill_points == 0, "Preselected soul needle attacks an enemy in ordinary auto-combat at zero points")
	check(not field.toggle_skill_alchemy(), "Free rerolls alone cannot pay for a first draft")
	field.skill_points = 1
	check(field.toggle_skill_alchemy(), "Q opens when the first draft is affordable")
	var make := panel.find_child("RollDraft", true, false) as Button
	check(make.text == "炼制 · 1 点", "Reroll talent leaves the first-roll button paid")
	make.pressed.emit()
	if field.skill_draft.size() != 3:
		check(false, "Paid draft must contain three cards")
		field.free()
		quit(1)
		return
	var before := _ids(field.skill_draft)
	var summary := panel.find_child("DraftTalentSummary", true, false) as Label
	check(summary != null and summary.text.contains("潮汐Ⅱ"), "Q shows the selected specialization")
	check(not before.has(SOUL) and _has_sweep(before) and field.skill_points == 0 and manager.free_rerolls == 1,
		"Equipped starter is excluded and a non-sweep starter still qualifies for a Greyford clear")
	var revision := manager.draft_revision
	var free := panel.find_child("RerollDraft", true, false) as Button
	check(not free.disabled and free.text.contains("免费刷新"), "Paid cards can be refreshed at zero points")
	free.pressed.emit()
	var after := _ids(field.skill_draft)
	check(not after.has(SOUL) and _has_sweep(after) and not after.any(func(id): return before.has(id)),
		"Free refresh rotates all three options and still offers a crowd clearer")
	check(field.skill_points == 0 and manager.free_rerolls == 0 and manager.draft_revision == revision + 1,
		"Successful free refresh consumes exactly one use")
	var state_after_roll := manager.rng.state
	check(not field.learn_draft_skill(after[0], &"", revision) and not field.roll_skill_draft(revision)
		and manager.rng.state == state_after_roll, "Stale learn and refresh buttons cannot spend, learn or advance RNG")
	check((panel.find_child("RerollDraft", true, false) as Button).disabled
		and (panel.find_child("PickDraft1", true, false) as Button).disabled == false, "Zero points still allow claiming a paid draft")
	var progress := manager.snapshot_draft_talents()
	field.toggle_skill_alchemy()
	var checkpoint: Dictionary = field.capture_run()
	var boss: Node2D = field.prepare_stage(&"greyford_01_boss", checkpoint)
	check(boss != null and _ids(boss.skill_draft) == after and boss.skill_points == 0
		and boss.alchemy_system.upgrades.snapshot_draft_talents() == progress and boss.alchemy_system.skills.runtimes.size() == 1
		and boss.alchemy_system.skills.runtime_for(SOUL).cooldown_left == starter.cooldown_left
		and boss.alchemy_system.upgrades.rng.state == state_after_roll, "Boss handoff preserves paid cards, skill cooldown, free charges and RNG")
	if boss:
		boss.free()
	field.toggle_skill_alchemy()
	check(field.learn_draft_skill(after[1]) and skills.runtimes.size() == 2, "Paid draft is claimable alongside the pre-equipped starter")
	field.toggle_skill_alchemy()
	var replacement := &"sk_thunder_salt" if after[1] != &"sk_thunder_salt" else ACID
	check(skills.replace_skill(SOUL, replacement), "Starter is replaceable like any other skill")
	var switched: Node2D = field.prepare_stage(&"greyford_01_boss", field.capture_run())
	check(switched != null and not switched.alchemy_system.skills.has_skill(SOUL) and switched.alchemy_system.skills.has_skill(replacement),
		"Boss does not re-grant a replaced starter")
	if switched:
		switched.free()
	var legacy := checkpoint.duplicate(true)
	legacy.skills = []
	legacy.skill_draft = [manager.new_skill_card(SKILLS.by_id(SOUL))]
	legacy.draft_talents.opening_skill = String(SOUL)
	var resumed: Node2D = field.prepare_stage(&"greyford_01", legacy)
	check(resumed != null and resumed.alchemy_system.skills.runtimes.is_empty() and _ids(resumed.skill_draft) == [SOUL],
		"A legacy run resumes its already-paid soul needle without changing its roster or card order")
	if resumed:
		resumed.free()
	_check_entry_variants(field)
	field.free()
	print("TALENT_SKILL_DRAFT checks=%d failures=%d" % [checks,failures])
	quit(int(failures > 0))

func _check_entry_variants(field: Node) -> void:
	for choices: Dictionary in [{}, {"opening_rank":0, "opening_skill":String(SOUL)},
			{"opening_rank":1, "opening_skill":""}, {"opening_rank":1, "opening_skill":"removed_skill"}]:
		var empty_start: Node = field.prepare_stage(&"greyford_01", {}, choices)
		check(empty_start != null and empty_start.alchemy_system.skills.runtimes.is_empty() and empty_start.skill_points == 0,
			"Empty, unlearned or obsolete starter does not grant a skill or a point: %s" % str(choices))
		if empty_start:
			empty_start.free()
	var acid: Node = field.prepare_stage(&"greyford_01", {}, {"opening_rank":1, "opening_skill":String(ACID)})
	if acid == null:
		check(false, "Greyford starts with a selected crowd-clearing skill")
		return
	acid.stage_active = true
	acid.skill_points = 1
	check(acid.alchemy_system.skills.has_skill(ACID) and acid.toggle_skill_alchemy(), "Acid flask is equipped before the first draft")
	var manager: UpgradeManager = acid.alchemy_system.upgrades
	var ordinary: Array = []
	# Pick a deterministic ordinary roll with no additional sweep to distinguish the rules.
	for seed_value in 64:
		manager.rng.seed = seed_value
		ordinary = _ids(manager.roll_new())
		if not _has_sweep(ordinary):
			manager.rng.seed = seed_value
			break
	check(not _has_sweep(ordinary) and acid.roll_skill_draft() and _ids(acid.skill_draft) == ordinary,
		"An equipped crowd clearer satisfies the safeguard without reserving an extra slot")
	acid.toggle_skill_alchemy()
	acid.free()

func _small_pool(legal: Array) -> UpgradeManager:
	var skills := SkillManager.new()
	skills.max_skill_slots = SKILLS.ROWS.size()
	for row: Dictionary in SKILLS.ROWS:
		if not legal.has(StringName(row.id)):
			skills.add_skill(StringName(row.id))
	var manager := UpgradeManager.new()
	manager.setup(skills)
	return manager

func _test_small_pool() -> void:
	var manager := _small_pool([ACID, SOUL])
	var thresholds := true
	# ACID precedes SOUL in the authored table. With these two cards, the first
	# free slot lands on ACID exactly below weight/(weight+1).
	for rank in 3:
		manager.configure_draft_talents({"attribute":"tide", "spec_rank":rank})
		var weight: float = [1.0, 2.0, 2.3][rank]
		for seed_value in 96:
			manager.rng.seed = seed_value
			var first_is_acid := manager.rng.randf() <= weight / (weight + 1.0)
			manager.rng.seed = seed_value
			var ids := _ids(manager.roll_new())
			thresholds = thresholds and ids.size() == 2 and ids[0] != ids[1] and (ids[0] == ACID) == first_is_acid
	check(thresholds, "Two-card free / rank I / rank II draws follow 1 / 2.0 / 2.3 attribute weights")
	manager.configure_draft_talents({"reroll_rank":2})
	var initial := manager.issue_draft([], 1, true, 0)
	var cards: Array = initial.cards
	check(cards.size() == 2 and _ids(cards).has(ACID) and _ids(cards).has(SOUL) and initial.cost == 1,
		"A small legal pool returns each remaining card once")
	var old_rng := manager.rng.state
	check(not manager.can_issue_draft(cards, 0) and manager.issue_draft(cards, 1, true).is_empty()
		and manager.free_rerolls == 2 and manager.rng.state == old_rng, "No unseen ID means no change, cost or RNG draw")
	var repaired := manager.restore_draft_cards([cards[1], {"skill_id":"removed"}, cards[1]])
	check(_ids(repaired) == [StringName(cards[1].skill_id)], "Duplicate and obsolete offers are removed on load")
	manager = _small_pool([ACID, SOUL, &"sk_mica_armor", &"sk_thunder_salt"])
	manager.configure_draft_talents({"reroll_rank":1})
	var first: Array = manager.issue_draft([], 1, true).cards
	var refreshed: Array = manager.issue_draft(first, 0, true).cards
	var before := _ids(first)
	var after := _ids(refreshed)
	check(after.has(ACID) and after.any(func(id: StringName) -> bool: return not before.has(id)),
		"With one spare card, a different card is always offered alongside the required clear")
