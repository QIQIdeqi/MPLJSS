extends SceneTree
## A player-entry contract and deterministic generation test. Purposefully fails on
## the former InfiniteField paths. Does not call itself a human gameplay/pace test.
const PROFILE := preload("res://scripts/run/profile_store.gd")
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const ROUTE := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
const FIVE := ["greyford_01","trade_road_02","manor_03","pilgrimage_04","capital_05"]
var n_ok := 0
var failed: Array[String] = []
var timings: Array[Dictionary] = []
var pick: Array = []
var mode := "entry"

func _initialize() -> void: run.call_deferred()

func check(ok: bool, msg: String) -> bool:
	if ok: n_ok += 1
	else:
		failed.append(msg)
		printerr("FIVE_V5_FAIL ",msg)
	return ok

func run() -> void:
	Engine.max_fps=120
	mode = OS.get_environment("MPL_QA_MODE")
	if mode.is_empty(): mode="entry"
	pick=["patrol_c02"] if mode=="patrol" else FIVE.duplicate()
	var single:=OS.get_environment("MPL_QA_LEVEL")
	if not single.is_empty(): pick=[single]
	for id: String in pick:
		match mode:
			"entry","boss": await entry(id)
			"seeds":
				for fixed in [26,91,98118]: await geometry(id,fixed)
			"frames": await frames(id)
			"patrol": await patrol_control()
			_: check(false,"unknown mode: "+mode)
	print("FIVE_V5_REPORT ", JSON.stringify({"mode":mode,"levels":pick,"passed":n_ok,"failed":failed,"runs":timings}))
	quit(1 if not failed.is_empty() else 0)

func entry(id:String) -> void:
	var savepath:="user://qa_five_v5_%s_%s.cfg" % [OS.get_process_id(),id]
	var fixture:=ConfigFile.new()
	var quest:=QUEST.new()
	quest.setup(load("res://stories/town_quest_plan.tres"),fixture)
	quest.refresh()
	check(quest.complete_avg_step("V01") and quest.complete_avg_step("V02"),id+" isolated quest unlock")
	check(PROFILE.write_save(fixture,savepath)==OK,id+" isolated save write")
	root.get_node("RunConfig").reset()
	var town=(load(VILLAGE) as PackedScene).instantiate()
	town.save_path=savepath
	root.add_child(town)
	current_scene=town
	await physics_frame
	town.town_candidate=town.town_fog_gate_handle
	town._activate_town_candidate()
	await process_frame
	var menu=town.entry_select_ui
	if check(menu.visible and menu.level_buttons.has(StringName(id)),id+" present at real village gate"):
		menu.level_buttons[StringName(id)].pressed.emit()
		menu.confirm_button.pressed.emit()
		if check(menu.skill_page.visible,id+" enters real loadout"):
			menu.confirm_button.pressed.emit()
			for i in 10: await physics_frame
			var stage=current_scene
			if check(stage!=town and str(stage.level_id)==id,id+" selected destination really loaded"):
				check(stage.profile_path()==savepath,id+" preserves exact profile")
				var on_disk:=ConfigFile.new()
				check(on_disk.load(savepath)==OK and on_disk.get_value("quality_run","active",{}).get("entry_level","")==id,id+" departure checkpoint saved under correct id")
				check(stage.has_method("_resident_keys") and stage.has_method("_load_chunk") and stage.get("chunks")!=null,id+" actual V5 streaming API mounted")
				if stage.has_method("_load_chunk"):
					check(stage.chunks.has(Vector2i.ZERO) and stage.world_events!=null and stage.encounter!=null,id+" live terrain, events and encounters mounted")
					timings.append({"stage":id,"source":stage.scene_file_path,"seed":stage.field_seed})
					if mode=="boss": await boss_chain(stage,id,savepath)
	await release_current()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(savepath))

func geometry(id:String,fixed:int) -> void:
	var stage=(load((load("res://levels/catalog.tres")).find_level(StringName(id)).scene_path) as PackedScene).instantiate()
	stage.field_seed=fixed
	stage.stage_active=false
	root.add_child(stage)
	current_scene=stage
	stage.process_mode=Node.PROCESS_MODE_DISABLED
	var key:="%s seed %d " % [id,fixed]
	if check(stage.startup_complete and stage.has_method("_load_chunk"),key+"is V5"):
		var home:Dictionary=stage._load_chunk(Vector2i.ZERO)
		var right:Dictionary=stage._load_chunk(Vector2i.RIGHT)
		var a:Dictionary=home.seams[Vector2i.RIGHT]
		var b:Dictionary=right.seams[Vector2i.LEFT]
		check(a.position==b.position and a.width_cells==b.width_cells and is_equal_approx(a.height_px,b.height_px),key+"seam xyz + width match")
		check(stage.lab_can_walk(a.position-Vector2(18,0),8) and stage.lab_can_walk(b.position+Vector2(18,0),8),key+"crossable on two sides")
		var space=stage._chunk_space[Vector2i.ZERO]
		var pathgrid=ROUTE.build(space,10.0)
		var start:Vector2i=space.point_cell(stage.player.position)
		for s:Dictionary in home.sites:
			check(not pathgrid.get_id_path(start,space.point_cell(s.position)).is_empty(),key+"route from spawn to event "+str(s.id))
		var digest:=hash([right.grid.open,right.sites,right.boss_candidates])
		stage._retire_chunk(Vector2i.RIGHT)
		check(not stage.chunks.has(Vector2i.RIGHT),key+"retired")
		right=stage._load_chunk(Vector2i.RIGHT)
		check(digest==hash([right.grid.open,right.sites,right.boss_candidates]),key+"rebuilt exactly")
		timings.append({"stage":id,"seed":fixed,"sites":home.sites.size(),"seam_width":a.width_cells,"digest":digest})
	await release_current()

func frames(id:String) -> void:
	var out:=OS.get_environment("MPL_QA_FRAMES")
	if not check(DisplayServer.get_name()!="headless" and out.is_absolute_path(),id+" actual renderer required"):return
	DirAccess.make_dir_recursive_absolute(out)
	root.size=Vector2i(960,540)
	var path:String=load("res://levels/catalog.tres").find_level(StringName(id)).scene_path
	var stage=(load(path) as PackedScene).instantiate()
	stage.field_seed=26
	root.add_child(stage)
	current_scene=stage
	if check(stage.startup_complete and stage.has_method("_load_chunk") and is_instance_valid(stage.hd_view),id+" production V5 renderer available"):
		for i in 42: await process_frame
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		check(image!=null and not image.is_empty() and image.save_png(out.path_join(id+".png"))==OK,id+" saved real viewport")
		timings.append({"stage":id,"seed":stage.field_seed,"renderer":RenderingServer.get_video_adapter_name(),"resolution":str(root.size)})
	await release_current()

func release_current() -> void:
	if is_instance_valid(current_scene):
		var node=current_scene
		current_scene=null
		node.queue_free()
	for i in 3: await process_frame

# Isolated event-to-gate contract, not a pacing/human test: teleport between
# REAL generated sockets, steer the real objective clock while combat is paused.
# Never inject an event kind/offer, a completed event, a gate, or a quest fact.
# The isolated completion contract uses test damage for combat objectives and
# Boss. Difficulty, event pacing and physical input timing are separately tested.
func boss_chain(stage,id:String,savepath:String) -> void:
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var e=stage.world_events
	var played:Array=[]
	var tested_retry:=false
	check(not stage.portal_ready and stage.boss_gate_progress.completed.is_empty(),id+" no gate or event-progress ledger at departure")
	for ci in 60:
		if stage.portal_ready:break
		var k:=Vector2i(ci%10,ci/10)
		var ck:Dictionary=stage._load_chunk(k)
		for site:Dictionary in ck.sites:
			if site.get("major",false): continue
			stage.player.position=site.position
			e.tick(0.)
			if e.state!=e.State.OFFERED or e.center!=site.position:continue
			var before:int=stage.boss_gate_progress.completed.size()
			if not await begin_event(stage,e):continue
			if not tested_retry:
				tested_retry=true
				var before_fail_drops:int=stage.material_drops.size()
				var previous_kind:int=e.kind
				stage.player.position=site.position+Vector2(e.activity_range()+120.0,0.0)
				e.tick(1.0/60.0)
				if not check(e.state==e.State.RESULT and stage.boss_gate_progress.completed.size()==before and stage.material_drops.size()==before_fail_drops,id+" failed attempt adds neither progression nor payout"):return
				stage.player.position=site.position
				e.tick(5.0)
				e.tick(0.0)
				if not check(e.state==e.State.OFFERED and e.center==site.position and e.kind==previous_kind,id+" retry retains same socket and kind"):return
				if not check(await begin_event(stage,e),id+" explicit restart starts that same socket"):return
			await clear_event(stage,e)
			if e.state!=e.State.RESULT or not str(e.result).begins_with("精通达成") and not str(e.result).begins_with("事件完成"):
				e.finish(false,"test-reset")
				e.tick(5.)
				continue
			played.append([k.x,k.y,e.kind,e.result])
			if not check(stage.boss_gate_progress.completed.size()==before+1,id+" real successful event records one progression at "+str(k)):
				return
			var committed:int=stage.boss_gate_progress.completed.size()
			var drops_before:int=stage.material_drops.size()
			e.finish(true)
			if not check(stage.boss_gate_progress.completed.size()==committed and stage.material_drops.size()==drops_before,id+" replayed success cannot duplicate progression or payout"):return
			e.tick(5.)
			break
		if not stage.portal_ready and k!=Vector2i.ZERO:stage._retire_chunk(k)
	timings.append({"stage":id,"actual_successful_objectives":played})
	if not check(stage.portal_ready,id+" a finite number of valid generated completions opens Boss gate"):return
	await process_frame
	var committed_gate:=ConfigFile.new()
	if check(committed_gate.load(savepath)==OK,id+" reads durable open-gate checkpoint"):
		var persisted:Dictionary=committed_gate.get_value("quality_run","active",{}).get("state",{}).get("event_gate",{})
		check(persisted.get("position",Vector2.INF)==stage.portal_position,id+" exact opened gate location is persisted")
	var f:=InputEventAction.new()
	f.action=&"interact"
	f.pressed=true
	stage.player.position=stage.portal_position+Vector2(240.0,0.0)
	stage._unhandled_input(f)
	check(not stage.portal_dialog.visible and stage.portal_ready,id+" F at a distance never spends or enters the Boss gate")
	stage.player.position=stage.portal_position
	stage._unhandled_input(f)
	if not check(stage.portal_dialog.visible,id+" F at opened gate requests Boss confirmation"):return
	stage.portal_dialog.confirmed.emit()
	for i in 16:
		await physics_frame
		if current_scene!=stage:break
	var bossfield=current_scene
	if not check(bossfield!=stage and str(bossfield.level_id)==id+"_boss" and is_instance_valid(bossfield.boss),id+" action enters its own region Boss"):return
	check(bossfield.save_path==savepath,id+" Boss uses same profile")
	var runid:String=bossfield.run_manager.run_id
	var bossname:String=bossfield.boss.display_name
	preload("res://tests/support/manor_finish.gd").finish(bossfield, 100000.0)
	for i in 800:
		await physics_frame
		if bossfield.victory_return_gate:break
	if not check(bossfield.victory_return_gate,id+" standard victory portal exists"):return
	bossfield.player.position=bossfield.portal_position
	bossfield._unhandled_input(f)
	if not check(bossfield.victory_summary_open(),id+" F shows return confirmation"):return
	var pressed:=false
	for btn:Button in bossfield.battle_summary.find_children("*","Button",true,false):
		if btn.text=="返回村庄":
			btn.pressed.emit()
			pressed=true
			break
	if not check(pressed,id+" return control exists"):return
	for i in 60:await physics_frame
	var town=current_scene
	if check(town!=bossfield and town.scene_file_path==VILLAGE,id+" return lands in real village"):
		check(town.save_path==savepath and town.profile_store.has_settled(runid),id+" exact original profile marked settled")
		timings.append({"stage":id,"boss":bossname,"return":town.scene_file_path,"run_id":runid})


func begin_event(stage,e) -> bool:
	if not e.interact():return false
	var novice:Node=stage.get_node_or_null("Interface/NovicePage")
	if novice:
		var direct:=novice.find_child("NoDrop",true,false) as Button
		if not direct:return false
		direct.pressed.emit()
		await process_frame
	return e.state==e.State.ACTIVE

func clear_event(stage,e) -> void:
	for frame in 5400:
		if e.state!=e.State.ACTIVE:return
		if e.kind in [e.C.Kind.INTERACT,e.C.Kind.ALTARS] and e.interaction.is_empty():
			if e.kind==e.C.Kind.INTERACT and e.all_finished(): stage.player.position=e.center
			for index in e.targets.size():
				if not e.done[index]:
					stage.player.position=e.targets[index]
					e.interact()
					break
		if e.kind==e.C.Kind.SECTORS:
			for index in e.targets.size():
				if not e.done[index]:
					stage.player.position=e.targets[index]
					break
		if e.kind==e.C.Kind.RECOVER and e.interaction.is_empty() and not e.tokens.is_empty():
			stage.player.position=e.tokens[0]
			e.interact()
		for mob in e.mobs():
			if e.state!=e.State.ACTIVE:break
			stage.damage_enemy(mob,100000.0)
		e.tick(1.0/60.0)
		# Cloud workers prepare production pack paths independently; let their
		# result reach the main thread rather than burning the simulated timer.
		if frame % 30 == 29: await process_frame


func patrol_input(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)

func check_patrol_dialogue(stage: Node2D, who: String, words: String, skip: bool) -> void:
	var witness: Node = stage.quality_gathering.witness
	witness._process(0.0)
	if not check(stage.active_dialogue != null and paused and stage.town_panel.visible, who + " pauses combat for dialogue"):
		return
	var panel: CanvasLayer = stage.town_panel
	check(stage.player.locked and not stage.get_node("Interface").visible and panel.speaker.text == who
		and words in panel.line.text, who + " takes control and shows the current line")
	if who == "队长":
		check(panel.cast.has_node("captain_wounded"), "rescued captain appears wounded")
	elif who == "哨兵":
		check(panel.cast.has_node("guard"), "patrol scout has a soldier portrait")
	if skip:
		patrol_input(&"ui_cancel")
	else:
		patrol_input(&"interact")
		check(stage.active_dialogue != null and panel.line.visible_characters == -1, "patrol F reveals before it closes")
		patrol_input(&"interact")
	witness._process(0.01)
	check(not paused and stage.active_dialogue == null and stage.get_node("Interface").visible,
		"clearing a patrol line restores combat and the same line cannot trap the player")


# The old generic five-region test misapplies the regular gate/Boss contract to
# patrol_c02. The authored patrol outcome is scout -> ambush -> rescue -> settle.
# Seeded socket/instant combat fixture only; no claim that a person cleared it.
func patrol_control() -> void:
	var saved:="user://qa_patrol_%s.cfg"%OS.get_process_id()
	var data:=ConfigFile.new()
	var q:=QUEST.new()
	# Instantiate the host-owned port for the isolated preparation fixture.
	# The stock battle still owns its own production quest and save ports.
	var grant:=func(action:Dictionary,_ctx:Dictionary) -> Dictionary:
		for id in action.materials:
			data.set_value("material_inventory",id,int(data.get_value("material_inventory",id,0))+int(action.materials[id]))
		return {"status":"done"}
	var note:=func(_action:Dictionary,_ctx:Dictionary) -> Dictionary: return {"status":"done"}
	q.setup(load("res://stories/town_quest_plan.tres"),data,{"grant_materials":grant,"notice":note})
	q.refresh()
	for id in ["V01","V02"]: check(q.complete_avg_step(id),"patrol prerequisite "+id)
	check(q.set_fact("c01_cleared"),"patrol prerequisite cleared first section")
	q.refresh()
	check(q.complete_avg_step("V03"),"patrol prerequisite V03")
	check(q.complete_avg_step("V04","skip"),"patrol prerequisite V04")
	check(q.active_step().get("id","")=="town_c02_gate","patrol availability gate matches story plan")
	check(PROFILE.write_save(data,saved)==OK,"isolated patrol save write")
	var conf=root.get_node("RunConfig")
	conf.reset()
	var spec=load("res://levels/catalog.tres").find_level(&"patrol_c02")
	check(spec.boss_level_id==&"","patrol authored route has no independent Boss")
	var stage=(load(spec.scene_path) as PackedScene).instantiate()
	stage.field_seed=77
	stage.save_path=saved
	root.add_child(stage)
	current_scene=stage
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	if not check(stage.startup_complete and stage.world_events!=null,"legacy patrol actual scene initializes"):
		await release_current()
		return
	check(not stage.has_method("is_campaign_stream"),"patrol is not one of five migrated IDs")
	var ev=stage.world_events
	var origin:Vector2=stage.player.position
	var first:=true
	var centers:Array[Vector2]=[]
	for k in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
		var size:Vector2i=stage.infinite_layout.preset.chunk_size
		var center:=Vector2(k*size)+Vector2(size)*0.5
		stage.player.position=center
		stage.stream_field()
		var site:Vector2=ev.Placement.choose(stage,Vector2.RIGHT,ev.used,ev.rng,ev.Placement.ARENA,{},ev.peek_next_kind())
		if not site.is_finite() or centers.has(site) or stage.boss_gate_progress.completed.has(stage.chunk_at(site)): continue
		ev.offer(site)
		stage.player.position=site
		ev.tick(0.0)
		if first:
			check_patrol_dialogue(stage, "哨兵", "队长还在林子里", false)
		if not ev.interact(): continue
		var novice:Node=stage.get_node_or_null("Interface/NovicePage")
		if novice:
			var direct:=novice.find_child("NoDrop",true,false) as Button
			if direct:direct.pressed.emit()
			await process_frame
		if not check(ev.state==ev.State.ACTIVE,"patrol real event starts from offer"):break
		if first:
			check_patrol_dialogue(stage, "哨兵", "别动，让药液浸透刻痕", true)
			for target:Vector2 in ev.targets.duplicate():
				stage.player.position=target
				ev.interact()
				for frame in 300:
					ev.tick(1./60.)
					if ev.state!=ev.State.ACTIVE or ev.interaction.is_empty():break
		else:
			for frame in 1500:
				for mob in ev.mobs(): stage.damage_enemy(mob,100000.0)
				ev.tick(1./60.)
				if ev.state!=ev.State.ACTIVE:break
		if not check(ev.state==ev.State.RESULT,"patrol finishes "+("scout" if first else "ambush")):break
		centers.append(site)
		if first:
			check(stage.boss_gate_progress.completed.size()==1 and not stage.patrol_safe() and not stage.portal_ready,"scout records one objective, no premature rescue or portal")
			stage.player.position = site
			check_patrol_dialogue(stage, "哨兵", "我听见他们了", false)
			first=false
			ev.tick(4.)
		else:
			check(stage.boss_gate_progress.completed.size()==2 and stage.patrol_safe() and not stage.portal_ready,"ambush unlocks rescue, not a Boss")
			check_patrol_dialogue(stage, "队长", "先看看我的人", true)
			ev.tick(4.75)
			check(not stage.ended,"rescue witness receives five-second handoff")
			ev.tick(0.3)
			check(stage.ended and stage.run_victory and stage.run_rewards_saved,"patrol ends and settles automatically")
			var saved_disk:=ConfigFile.new()
			var restored:=QUEST.new()
			check(saved_disk.load(saved)==OK,"patrol disk reloads")
			restored.setup(load("res://stories/town_quest_plan.tres"),saved_disk)
			check(restored.fact("c02_cleared"),"patrol rescue fact present on disk")
			break
	check(centers.size()==2 and not stage.portal_ready,"both patrol objectives resolved, no independent arena")
	timings.append({"level":str(stage.level_id),"launch":str(stage.scene_file_path),"seed":stage.field_seed,"centers":centers,"origin":str(origin)})
	await release_current()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(saved))
