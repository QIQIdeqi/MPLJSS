extends "res://scripts/skill_test_stage.gd"
const INK := preload("res://scripts/ai_alchemy/combat/runtime.gd")
const NAV := preload("res://scripts/ai_alchemy/combat/route.gd")
const STRIP := preload("res://scripts/ai_alchemy/combat/strip.gd")
var ink: INK
var ink_specs: Array = []
var book_state: Dictionary = {}
var controls: STRIP
var _leaving := false

func prepare_ink(specs: Array, state: Dictionary) -> bool:
	if specs.is_empty() or INK.C.validated_loadout(specs).size() != specs.size():
		return false
	ink_specs = specs.duplicate(true)
	book_state = state
	return true

func _ready() -> void:
	if preload("res://scripts/ai_alchemy/access.gd").block_scene(self):
		return
	save_path = ""
	super._ready()
	if not startup_complete or ink_specs.is_empty():
		return_to_menu.call_deferred()
		return
	configure_quality_test([],[],1,false,false)
	_build_panel.hide()
	practice_rack.hide()
	ink = INK.new()
	add_child(ink)
	if not ink.setup(self,ink_specs,true):
		return_to_menu.call_deferred()
		return
	controls = STRIP.new()
	$Interface.add_child(controls)
	controls.setup(self,ink,true)
	arrange(3)

func arrange(count: int) -> void:
	ink.clear()
	player.position = TEST_SPAWN
	player.velocity = Vector2.ZERO
	player._phase_endpoint = Vector2.INF
	player._gate_dodging = false
	player.dodge = 0.0
	player.knockback_time = 0.0
	player.walked_this_frame = false
	player.restore_dash_stamina(0.0,[])
	build_damage = 0.0
	set_test_dummy_count(count)
	test_basic_attack = false
	crit_chance = 0.0
	for key in ink.stats:
		ink.stats[key] = 0.0 if key in ["damage","healing"] else 0
	var first: Dictionary = ink.slots[0]
	var radius: float = first.program.radius_px
	var reach: float = first.program.reach_px
	var distance := minf(170.0,reach * 0.84)
	var angle := 0.32
	match first.spec.shape:
		"orbit":
			distance = radius
			angle = 1.2
		"ring","trail":
			distance = radius * 0.78
			angle = 1.2
		"ward":
			distance = 171.0
			angle = 0.45
		"chain":
			# 相邻间距小于最短跳距，避免五个受击数字重叠。
			angle = 0.52
		"fan":
			distance = minf(220.0,reach * 0.90)
			angle = 0.25
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		var step := (1 if i%2 == 0 else -1) * ceili(i/2.0)
		var offset := Vector2.RIGHT.rotated(step * angle) * distance
		if first.spec.shape in ["field","sigil"]:
			offset = Vector2(distance, step * minf(55.0,(radius-5.0)*0.5))
		elif first.spec.shape == "beam":
			offset = Vector2(38.0 + i*minf(51.0,(reach-44.0)/4.0),step * 10.0)
		e.body.position = TEST_SPAWN + offset
		e.anchored = false
		e.max_hp = 500.0
		e.hp = 500.0
	hp = MAX_HP * 0.5
	ink.prime_trial()

func _process(delta: float) -> void:
	if startup_complete:
		$Interface/Foot.present(project_dash_stamina_anchor(),hp,stage_active and not ended,delta)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		return_to_menu()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F5:
		get_viewport().set_input_as_handled()
		arrange(test_dummy_count)

func advance_combat_skills(delta: float, _basic_attack_enabled := true) -> void:
	super.advance_combat_skills(delta,false)
	if ink and stage_active and not ended:
		ink.tick(delta)

func clear_combat_effects() -> void:
	if is_instance_valid(ink):
		ink.clear()
	super.clear_combat_effects()

func return_to_menu() -> void:
	if _leaving:
		return
	_leaving = true
	_leave_trial.call_deferred()

func _leave_trial() -> void:
	if not NAV.back(get_tree(),book_state):
		_leaving = false
