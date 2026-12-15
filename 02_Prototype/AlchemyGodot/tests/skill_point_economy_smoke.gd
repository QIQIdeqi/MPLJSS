extends SceneTree
## Run with -- --migration-test. Exercises both fresh-run balances and real UI callbacks.
const STARTER := &"sk_soul_needle"
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SKILL_POINT_ECONOMY_FAIL ", label)

func new_field(is_trial: bool) -> Node:
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.save_path = "user://economy.talents-demo.cfg" if is_trial else "user://economy.cfg"
	# Give both fixtures the same playtest setting to check that only the trial can use it.
	field.save.set_value("playtest", "talent_start_points", 2)
	field.talent_effects = {"opening_rank":1, "opening_skill":String(STARTER), "reroll_rank":1}
	field.field_seed = 4306
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	return field

func first_level_up(field: Node, balance: int) -> void:
	var skills: SkillManager = field.alchemy_system.skills
	check(field.level == 1 and field.skill_points == balance and field.upgrades_chosen == 0
		and skills.runtimes.size() == 1 and skills.runtime_for(STARTER).level == 1,
		"new run starts with the designated balance and one free starter")
	field.xp = field.xp_needed()
	field._physics_process(1.0 / 60.0)
	field._physics_process(1.0 / 60.0)
	check(field.level == 2 and field.skill_points == balance + 1 and field.upgrades_chosen == 0,
		"first XP threshold adds exactly one point across successive battle frames")

func test_paid_group() -> void:
	var field := new_field(false)
	first_level_up(field, 0)
	var panel: Control = field.skill_alchemy_panel
	var skills: SkillManager = field.alchemy_system.skills
	var upgrades: UpgradeManager = field.alchemy_system.upgrades
	check(field.toggle_skill_alchemy(), "one earned point opens Q")
	var roll: Button = panel.find_child("RollDraft", true, false)
	roll.pressed.emit()
	roll.pressed.emit()
	check(field.skill_points == 0 and field.skill_draft.size() == 3
		and upgrades.draft_revision == 1 and upgrades.free_rerolls == 1, "a repeated initial click pays once")
	var previous: Array = field.skill_draft.duplicate(true)
	var obsolete: Button = panel.find_child("PickDraft1", true, false)
	var reroll: Button = panel.find_child("RerollDraft", true, false)
	reroll.pressed.emit()
	reroll.pressed.emit()
	obsolete.pressed.emit()
	check(field.skill_points == 0 and upgrades.free_rerolls == 0 and upgrades.draft_revision == 2
		and field.skill_draft.size() == 3 and previous != field.skill_draft
		and skills.runtimes.size() == 1, "free refresh replaces the group once and stale callbacks grant nothing")
	var picks := []
	for i in range(1, 4):
		picks.append(panel.find_child("PickDraft%d" % i, true, false))
	for pick: Button in picks:
		pick.pressed.emit()
	check(field.skill_draft.is_empty() and skills.runtimes.size() == 2 and field.upgrades_chosen == 1,
		"pressing each of the three displayed offers learns only the first")
	check(not field.spend_skill_point_upgrade(STARTER) and not field.toggle_skill_alchemy()
		and field.skill_points == 0, "spent point cannot be reused by a different control")
	field.free()

func test_upgrades_and_learning(is_trial: bool) -> void:
	var field := new_field(is_trial)
	first_level_up(field, 2 if is_trial else 0)
	var skills: SkillManager = field.alchemy_system.skills
	var hud := field.get_node("Interface/CombatHUD")
	hud.update_slots()
	var hud_plus: Button = hud.skill_upgrade_buttons[0]
	check(hud_plus.visible and not hud_plus.disabled, "the earned point enables the HUD upgrade")
	hud_plus.pressed.emit()
	check(skills.runtime_for(STARTER).level == 2 and field.skill_points == (2 if is_trial else 0),
		"one HUD upgrade consumes one point")
	if is_trial:
		check(field.toggle_skill_alchemy(), "two remaining trial points open Q")
		var panel: Control = field.skill_alchemy_panel
		var plus: Button = panel.find_child("UpgradeSlot1", true, false)
		plus.pressed.emit()
		check(field.skill_points == 1 and skills.runtime_for(STARTER).level == 3,
			"Q and HUD upgrades share the same balance")
		var roll: Button = panel.find_child("RollDraft", true, false)
		roll.pressed.emit()
		var pick: Button = panel.find_child("PickDraft1", true, false)
		pick.pressed.emit()
		check(field.upgrades_chosen == 3 and skills.runtimes.size() == 2 and field.skill_points == 0,
			"two trial points plus the first level-up pay for exactly three gains")
	hud_plus.pressed.emit()
	check(not field.toggle_skill_alchemy() and not field.spend_skill_point_upgrade(STARTER)
		and field.skill_points == 0 and field.upgrades_chosen == (3 if is_trial else 1),
		"repeat press at zero cannot upgrade or buy another draft")
	field.free()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	test_paid_group()
	test_upgrades_and_learning(false)
	test_upgrades_and_learning(true)
	print("SKILL_POINT_ECONOMY checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
