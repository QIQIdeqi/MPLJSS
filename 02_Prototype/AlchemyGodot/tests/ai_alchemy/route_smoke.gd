extends SceneTree
## 独立边野回路。跳转到真实生成的首领门，用固定残血夹具验证咒语击杀、仪式与结算。
## 不测自然寻路和整场难度。普通出战路径另由 book_journey 测。
const NAV := preload("res://scripts/ai_alchemy/combat/route.gd")
const EXAMPLES := preload("res://scripts/ai_alchemy/book/samples.gd").PAGES
const C := preload("res://scripts/ai_alchemy/compiler.gd")
const SEED := 983031855
var checks := 0
var failures := 0

func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr("AI_ROUTE_FAIL ",label)
		failures += 1
	return ok

func key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ev.physical_keycode = code
	return ev

func wait_stage(name_: String) -> bool:
	for frame in 200:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.name==name_:
			if name_=="InkWilds" and current_scene.get("ink")!=null:
				return true
			if name_!="InkWilds" and current_scene.has_node("Spellbook"):
				return true
	return false

func ready_after(previous: int, seed_: int) -> bool:
	for frame in 80:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.get_instance_id()!=previous:
			return current_scene.name=="InkWilds" and current_scene.field_seed==seed_ and not current_scene.ended
	return false

func finish() -> void:
	if is_instance_valid(current_scene):
		unload_current_scene()
	for i in 5: await process_frame
	print("AI_ROUTE checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func run() -> void:
	root.size=Vector2i(1280,720)
	if not check(NAV.start(self,[],{},false,SEED) and await wait_stage("InkWilds"),"empty deployment"):
		await finish()
		return
	var stage = current_scene
	check(stage.profile_path()=="" and stage.quality_battle.active.is_empty() and stage.ink.slots.is_empty(),"empty means bolt only")
	var before: int = stage.get_instance_id()
	stage.finish(false)
	check(stage.ended and stage.get_node("Interface/RunSettlement/Panel/Summary/Return").text.contains("魔法书"),"death summary")
	stage._unhandled_input(key(KEY_F6))
	if not check(await ready_after(before,SEED),"F6 same seed"):
		await finish()
		return
	stage = current_scene
	before = stage.get_instance_id()
	stage._unhandled_input(key(KEY_F7))
	if not check(await ready_after(before,SEED+1),"F7 next seed"):
		await finish()
		return
	stage=current_scene
	stage.finish(false)
	stage._unhandled_input(key(KEY_F))
	if not check(await wait_stage("MainMenu"),"F defeat to book"):
		await finish()
		return
	var sample := C.compile(EXAMPLES[1].raw)
	if not check(NAV.start(self,[sample.spec],{},false,SEED) and await wait_stage("InkWilds"),"real archived chain"):
		await finish()
		return
	stage=current_scene
	check(stage.boss_gate_hud.get_script().resource_path.ends_with("ai_alchemy/combat/gate.gd"),"isolated gate")
	var snapshot: Dictionary = stage.profile_store.snapshot()
	var gate := {}
	for x in range(7,14):
		var grid := Vector2i(x,0)
		stage._load_chunk(grid)
		if stage.boss_gates.has(grid):
			gate=stage.boss_gates[grid]
			break
	if not check(not gate.is_empty(),"generated gate"):
		await finish()
		return
	stage.player.position=gate.position
	for i in 6: await physics_frame
	stage._unhandled_input(key(KEY_F))
	for i in 6: await physics_frame
	if not check(is_instance_valid(stage.boss),"enter live chamber"):
		await finish()
		return
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.place_player_for_gate(stage.boss.body.position+Vector2(0,132))
	stage.boss.preparation=0.0
	stage.crit_chance=0
	stage.boss.entry.hp=5.0
	stage.ink.slots[0].left=0.0
	var controls: int = stage.ink.stats.control
	var damage: float = stage.ink.stats.damage
	for i in 220:
		stage.ink.tick(1.0/60)
		if stage.boss_death: break
	print("AI_ROUTE_BOSS hp_fixture=5 actual=",stage.ink.stats.damage-damage," controlled=",stage.ink.stats.control-controls)
	if not check(stage.boss_death!=null and stage.ink.stats.damage>damage and stage.ink.stats.control==controls,"ink kill and boss immunity"):
		await finish()
		return
	stage.set_physics_process(true)
	stage.player.set_physics_process(true)
	stage._unhandled_input(key(KEY_F))
	check(current_scene==stage and not stage.victory_summary_open(),"cannot skip ceremony")
	for i in 560:
		if stage.ended: break
		await physics_frame
	if not check(stage.ended and stage.victory_return_gate and stage._return_gate.label=="返回书页","victory opens book exit"):
		await finish()
		return
	check(stage.ink.active.is_empty() and stage.ink.fx.active_count()==0,"combat effects end")
	check(stage.run_manager.ledger.total()>0 and stage.profile_store.snapshot()==snapshot,"loot stays in ledger")
	stage.player.position=stage.portal_position
	await process_frame
	await process_frame
	check(stage.boss_gate_hud.return_button.action_text=="返回书页","gate wording")
	stage._unhandled_input(key(KEY_F))
	if not check(stage.victory_summary_open(),"F victory report"):
		await finish()
		return
	var report = stage.battle_summary
	check(report._reaction.text.contains("AI 炼金") and report._status.text.contains("不带回"),"report names local-only rewards")
	report._cancel.pressed.emit()
	check(not stage.victory_summary_open() and not stage.player.locked,"stay")
	stage.request_victory_return()
	for b in report.find_children("*","Button",true,false):
		if b.text=="返回魔法书":
			b.pressed.emit()
			break
	check(await wait_stage("MainMenu"),"confirm to book")
	await finish()
