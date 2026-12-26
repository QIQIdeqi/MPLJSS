extends SceneTree
## Battle receipts use net damage and preserve the full relay when the log grows.
const TEAM := ["sk_fire_oil","sk_magnesium_ribbon","sk_brittle_mark","sk_soul_needle","sk_spirit_gel"]
var checks := 0
var failures := 0

func check(ok:bool, note:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(note)

func _initialize() -> void:
	await process_frame
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	var stage=load("res://scenes/levels/greyford_01_boss.tscn").instantiate()
	stage.stage_active=false
	root.add_child(stage)
	current_scene=stage
	var b=stage.QUALITY_BATTLE.new()
	b.setup(null,TEAM)
	b.configure_talents({},"receipt")
	b.advance(20,true)
	check(b.last.get("shape","")=="32","three openers, two closers")
	b.record_actual(TEAM[0],"damage",16.12)
	b.record_actual(TEAM[3],"damage",4.0)
	b.infuse_stone(1)
	b.infuse_stone(1)
	for damage in [28.0,14.0,7.0]:
		check(b.coat_from_stone(),"coat once per charge")
		var extra:int=b.film_hit()
		check(extra==18 and b.film_hit()==0,"no repeated heat")
		b.record_heat(extra,28.0,damage)
	check(not b.coat_from_stone() and b.film_guard==24 and b.film_damage==22.0,"film never claims overkill")
	var lines:PackedStringArray=b.report_lines()
	var note:="\n".join(lines)
	print(note)
	check(note.contains("焰镀 ×3") and note.contains("加伤 22 已计入命中"),"film attributed exactly once")
	check(note.contains("接力收招") and note.contains("3+2") and note.contains("额外伤害 20.1"),"relay belongs to the team")
	var copy=stage.QUALITY_BATTLE.new()
	copy.setup(null,TEAM)
	copy.configure_talents({},"receipt")
	copy.restore(b.snapshot(),4)
	check(copy.report_lines()==lines,"restore the same ledger")
	copy.advance(8.0,false)
	check(copy.grant_catalyst("aether") and copy.use_catalyst(),"exchange fifth without changing the ratio")
	copy.advance(12.0,true)
	var mixed:="\n".join(copy.report_lines())
	check(copy.changed_team and mixed.contains("换技合计") and not mixed.contains("接力收招"),"swaps never miscredit previous contributions")
	stage.quality_battle=b
	var sheet=stage.BATTLE_SUMMARY.new()
	stage.add_child(sheet)
	var report:={"boss_name":"庄园主","total_kills":106,"boss_seconds":99.38,"total_materials":64,
		"kills":{"稻草人":40,"庄园主":1,"野猪":26,"骷髅":20,"史莱姆":8,"小蝙蝠":11},
		"materials":{"露水":20,"雾苔":18,"白根":1,"野莓":8,"粗盐":11,"花粉":6},
		"reactions":stage._reaction_report(),"status":"返回村庄后结算本次收获。"}
	sheet.present(report)
	stage.ENTRY_RESULTS.victory(sheet,&"greyford_01")
	for i in 5: await process_frame
	check(sheet._reaction.text==note and sheet._notes.visible,"all receipts visible")
	check(sheet._cancel.get_global_rect().end.y<=sheet.get_viewport().get_visible_rect().end.y,"buttons inside viewport")
	await capture("receipts")
	var down=InputEventKey.new()
	down.pressed=true
	down.keycode=KEY_PAGEDOWN
	root.push_input(down)
	await process_frame
	check(sheet._notes.scroll_vertical>0,"page down reaches the last line")
	await capture("receipts-bottom")
	down.keycode=KEY_PAGEUP
	root.push_input(down)
	check(sheet._notes.scroll_vertical==0,"return to the top")
	sheet.present({"boss_name":"庄园主"})
	check(not sheet._notes.visible and sheet._reaction.text.is_empty(),"no stale notes")
	current_scene=null
	stage.queue_free()
	await process_frame
	print("RECEIPTS_222 checks=",checks," failures=",failures)
	quit(int(failures>0))

func capture(name:String) -> void:
	if OS.has_environment("RECEIPT_DIR") and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var path=OS.get_environment("RECEIPT_DIR").path_join(name+".png")
		check(root.get_texture().get_image().save_png(path)==OK,"image captured")
