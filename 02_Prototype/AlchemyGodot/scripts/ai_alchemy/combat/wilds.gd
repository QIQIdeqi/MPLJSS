extends "res://scripts/expedition_rebuild/field_v5.gd"
## 继承独立的无垠边野入口。空原版编成只留魔法弹与它的符文，不带战役装备。
const INK := preload("res://scripts/ai_alchemy/combat/runtime.gd")
const NAV := preload("res://scripts/ai_alchemy/combat/route.gd")
const STRIP := preload("res://scripts/ai_alchemy/combat/strip.gd")
var ink_specs: Array = []
var book_state: Dictionary = {}
var ink: INK
var controls: STRIP
var _leaving := false

func prepare_ink(specs: Array, state: Dictionary) -> bool:
	if INK.C.validated_loadout(specs).size() != specs.size():
		return false
	ink_specs = specs.duplicate(true)
	book_state = state
	return true

func profile_path() -> String:
	return ""

func setup_combat_skills(_loadout: Variant) -> void:
	super.setup_combat_skills([])

func _ready() -> void:
	if preload("res://scripts/ai_alchemy/access.gd").block_scene(self):
		return
	from_village_selection = false
	save_path = "user://ai_alchemy_v1/sandbox.cfg"
	_gate_loadout = []
	save.set_value("quality_skills","version",ProfileStore.QUALITY_SAVE_VERSION)
	save.set_value("quality_skills","stock",{})
	save.set_value("quality_skills","loadout",[])
	save.set_value("tutorial","brew_introduced",true)
	super._ready()
	if not startup_complete or not quality_battle or not quality_battle.active.is_empty():
		leave_run()
		return
	ink = INK.new()
	add_child(ink)
	if not ink.setup(self,ink_specs,false):
		leave_run()
		return
	preload("res://scripts/ai_alchemy/combat/rune_view.gd").new().install_on(quality_rune_panel,ink_specs.size())
	controls = STRIP.new()
	$Interface.add_child(controls)
	controls.setup(self,ink,false)

func _queue_quality_checkpoint() -> void:
	# 只持久化编成与藏书。探索、掉落和符文留在本局。
	pass

func advance_combat_skills(delta: float, basic_attack_enabled := true) -> void:
	super.advance_combat_skills(delta,basic_attack_enabled)
	if ink and stage_active and not ended and not boss_death:
		ink.tick(delta)

func clear_combat_effects() -> void:
	if is_instance_valid(ink):
		ink.clear()
	super.clear_combat_effects()

func settle_run() -> bool:
	# 没有需要向战役提交的进度。保留本局账本供结算界面查看。
	return ended and not boss_death and not is_instance_valid(boss_victory)

func _result_line() -> String:
	if not ink:
		return "AI 炼金"
	return "AI 炼金  ·  施放 %d 次    命中 %d 次    伤害 %.1f    治疗 %.1f" % [ink.stats.casts,ink.stats.hits,ink.stats.damage,ink.stats.healing]

func request_victory_return() -> void:
	super.request_victory_return()
	if not victory_summary_open():
		return
	battle_summary.set_status("本局掉落不带回，收藏和编成已保留。")
	battle_summary._reaction.text = _result_line()
	battle_summary._reaction.tooltip_text = _result_line()
	battle_summary._reaction.show()
	if not battle_summary.has_meta("ink_labels"):
		battle_summary.set_meta("ink_labels",true)
		for item in battle_summary.find_children("*","Label",true,false):
			if item.text=="返回村庄确认":
				item.text="返回魔法书确认"
			elif item.text=="材料收获":
				item.text="本局材料"
		for button in battle_summary.find_children("*","Button",true,false):
			if button.text=="返回村庄":
				button.text="返回魔法书"

func finish(victory: bool) -> void:
	if ended:
		return
	super.finish(victory)
	if victory_return_gate:
		_return_gate.label = "返回书页"
	if ended and not victory:
		var summary := $Interface/RunSettlement/Panel/Summary
		summary.get_node("Status").text = _result_line()+"\n探索结束，收藏和编成已保留。"
		summary.get_node("Return").text = BINDINGS.label("interact") + " 返回魔法书   ·   F6 原种子重开   ·   F7 换种子"

func _restart(new_seed: int) -> void:
	if _leaving:
		return
	_leaving = true
	if not NAV.start(get_tree(),ink_specs,book_state,false,new_seed):
		_leaving = false

func _leave_to_menu() -> void:
	leave_run(true)

func leave_run(_to_menu := false) -> void:
	if _leaving:
		return
	_leaving = true
	_leave_ink.call_deferred()

func _leave_ink() -> void:
	if not NAV.back(get_tree(),book_state):
		_leaving = false
