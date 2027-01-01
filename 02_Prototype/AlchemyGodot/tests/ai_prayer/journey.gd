extends "res://tests/ai_prayer/practice.gd"
## Run each phase in a new editor process under a single synthetic HOME.
## Input is the exact campaign_probe.cfg left by furnace.gd. No provider.
const MENU := "res://scenes/menu.tscn"
const TOWN := "res://scenes/levels/village_greyford.tscn"
const ARCH := preload("res://scripts/ai/prayer/archive.gd")
var phase := ""
var old_run := ""
var casts: Array = []

func _run() -> void:
	phase = OS.get_environment("FIELD_CASE")
	slot = "user://campaign_probe.cfg"
	report.phase=phase
	report.mode="offline / original menu, gate, practice and campaign"
	report.quality="流畅"
	report.test_controls=["basic bolt cooldown held for attribution","auto cast and enemies at native positions"] if phase=="first" else []
	QUALITY.set_profile(QUALITY.PRESETS["流畅"])
	if await _prepare():
		if phase=="practice":
			await _playground()
		elif phase in ["first","resume"]:
			if await _original_rack() and _field_ready():
				if phase=="first":
					await _battle()
				else:
					await _resume()
		elif phase in ["damaged","settled"]:
			var p = F.reload_profile(slot)
			if phase=="damaged":
				await _missing_resource(p,p.save.get_value("quality_run","active",{}))
			else:
				check(p.has_settled(old_run) and not p.save.has_section_key("quality_run","active"),"cold return has no active checkpoint")
				check(not p.can_pack_skills([id]) and p.quality_skill_stock().get(id,0)==0,"spent bottle cannot start another expedition")
				check(p.material_count("fire_powder")==19 and p.material_count("dew")==19,"settled save still paid recipe only once")
	await _finish()

func _prepare() -> bool:
	if phase not in ["opening","practice","first","resume","settled","damaged"]:
		return check(false,"unsupported phase")
	if not check(FileAccess.file_exists(slot),"known generated sample required"):
		return false
	var p = F.reload_profile(slot)
	if not check(p!=null and p.missing_prayers.is_empty(),"cold read verified archive"):
		return false
	if phase=="opening":
		var story := preload("res://scripts/story_workbench/quest_runtime.gd").new()
		var plan=load("res://stories/town_quest_plan.tres")
		story.setup(plan,p.save)
		story.set_opening_completed(true)
		if not check(story.opening_completed() and p.save_profile(),"synthetic returning player with completed opening"):
			return false
	old_run=str(p.save.get_value("entry","last_id",""))
	id=p.save.get_value("quality_skills","receipt",{}).get("skill","")
	if not check(id.begins_with("pr1_") and C.available(id,p),"reload verified bottle, including last copy"):
		return false
	_describe()
	if old_run!="":
		report.run_digest=old_run.sha256_text()
	report.stock=p.quality_skill_stock().get(id,0)
	report.new_requests=0
	if phase in ["opening","practice","first"]:
		return check(old_run.is_empty() and report.stock==1 and p.quality_loadout()==[id] and fixture==null and host==null,"unspent preset loaded without provider")
	return check(not old_run.is_empty() and report.stock==0 and fixture==null and host==null,"last unit already paid, provider absent")

func _click(button: Button) -> void:
	var pos := button.get_global_transform_with_canvas()*(button.size/2.0)
	var motion:=InputEventMouseMotion.new()
	motion.position=pos
	motion.global_position=pos
	root.push_input(motion,true)
	var over=root.gui_get_hovered_control()
	print("CLICK ",button.name," target=",pos," hover=",over.get_path() if over!=null else "<none>"," active=",button.is_visible_in_tree())
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position=pos
		event.global_position=pos
		event.pressed=down
		event.button_index=MOUSE_BUTTON_LEFT
		root.push_input(event,true)

func _playground() -> void:
	var before := FileAccess.get_sha256(slot)
	if not check(change_scene_to_file(MENU)==OK and await _scene(MENU),"practice via ordinary menu"):
		return
	var menu = current_scene
	menu.save_path=slot
	menu.refresh_continue()
	var open: Button = menu.get_node("Actions/SkillTest")
	if not check(open.is_visible_in_tree() and not open.disabled,"practice entry available"):
		return
	_click(open)
	if not check(await _scene(STAGE),"skill exercise room opens from menu"):
		return
	await _practice()
	check(FileAccess.get_sha256(slot)==before,"no save writes from menu practice")

func _original_rack() -> bool:
	if not check(change_scene_to_file(MENU)==OK and await _scene(MENU),"launch ordinary menu"):
		return false
	var menu = current_scene
	menu.save_path=slot
	menu.refresh_continue()
	var action: Button = menu.get_node("Actions/Continue")
	if not check(not action.disabled,"Continue available"):
		return false
	_click(action)
	if is_instance_valid(menu) and is_instance_valid(menu.prologue):
		menu.prologue.finish_prologue()
	if not check(await _scene(TOWN) and current_scene.startup_complete,"Continue reads the village"):
		return false
	var town=current_scene
	for i in 50:
		await physics_frame
	if town._story_queue_overlay_open():
		_tap(KEY_ESCAPE)
		for i in 240:
			if not town._story_queue_overlay_open():
				break
			await process_frame
		await physics_frame
		await process_frame
	var p=town.profile_store
	if not check(p!=null and p.save_path==slot and not town._story_queue_overlay_open() and p.missing_prayers.is_empty(),"village owns correct synthetic profile"):
		return false
	var key := "greyford_01"
	var checkpoint: Dictionary = town.quality_resume_record()
	var gate=town.entry_select_ui
	gate.open()
	gate.select_level(StringName(key))
	await physics_frame
	await process_frame
	if not check(gate.visible and not gate.confirm_button.disabled and gate.resuming==(phase=="resume"),"ordinary gate enters correct phase"):
		return false
	if phase=="first":
		if not check(checkpoint.is_empty() and p.quality_loadout()==[id] and p.can_pack_skills([id]),"preset reads one paid-for bottle"):
			return false
		_click(gate.confirm_button)
		await process_frame
		var rack=gate.skill_page
		report.rack={"combined_inventory":id in p.quality_inventory_ids(),"visible":rack.visible,"draft_present":rack.draft==[id],"stock":rack.stock.get(id,0),"inventory_card":rack.cards.has(id),"slot_visible":rack.slots[0].visible}
		print("RACK ",JSON.stringify(report.rack))
		if not check(rack.visible and rack.draft==[id] and rack.stock.get(id,0)==1 and rack.cards.has(id) and rack.slots[0].visible,"original gate keeps preset and stock"):
			return false
	else:
		if not check(checkpoint.get("run_id")==old_run and checkpoint.get("scene_level")==key and checkpoint.state.quality_battle.planned==[id],"matching saved checkpoint before Continue"):
			return false
	if phase=="first":
		check(id in p.quality_inventory_ids(),"owned item in the domain inventory enumerator")
	else:
		report.resume_button=gate.confirm_button.text
		check(report.resume_button=="继续本局" and p.quality_skill_stock().get(id,0)==0,"gate offers resume when the last copy has been paid")
	if not check(not gate.confirm_button.disabled and gate.visible,"final confirmation available"):
		return false
	await _shot("07-rack" if phase=="first" else "09-resume")
	if phase=="first": seed(813598)
	_click(gate.confirm_button)
	var opened := await _scene("res://scenes/levels/greyford_01.tscn")
	return check(opened and current_scene.startup_complete and current_scene.stage_active,"original confirmation and transition")

func _field_ready() -> bool:
	var field = current_scene
	report.field_seed=field.field_seed
	var q=field.quality_battle
	if not check(q!=null and q.active==[id] and q.planned==[id],"campaign restores the same paid projection"):
		return false
	var rt: SkillRuntime=field.alchemy_system.skills.runtime_for(id)
	if not check(rt!=null and rt.base.number==1 and is_equal_approx(rt.damage(),report.quote.values.base_damage) and is_equal_approx(rt.range_px(),report.quote.values.range_units*64.0),"ordinary runtime and ability parameters"):
		return false
	var entry: String = field.run_manager.run_id
	report.run_digest=entry.sha256_text()
	var stored: Dictionary=field.save.get_value("quality_run","active",{})
	if not check(stored.get("run_id")==entry and stored.get("state",{}).get("quality_battle",{}).get("planned",[])==[id],"native checkpoint includes generated ID"):
		return false
	return check(field.profile_store.quality_skill_stock().get(id,0)==0 and field.save.get_value("entry","skill_copies",[])==[id],"exactly one bottle deducted")

func _battle() -> void:
	var field=current_scene
	var rt: SkillRuntime=field.alchemy_system.skills.runtime_for(id)
	rt.cast_started.connect(func(): casts.append(Engine.get_physics_frames()))
	# Suppress only the separate basic attack. Do not reposition anyone or invoke
	# damage, skill, spawning or movement functions from this test.
	field.until_attack=120.0
	var observations: Array = []
	var waiting := false
	var hp_delta := {}
	var bodies := 0
	var start: int=Engine.get_physics_frames()
	for i in 1500:
		await physics_frame
		if field.ended or field.boss_death:
			break
		if rt.prepared_for>0 and not waiting:
			waiting=true
			report.first_hold=Engine.get_physics_frames()-start
		for observation in observations:
			var subject: Dictionary=observation.enemy
			var current_hp: float = subject.get("hp",observation.hp)
			if current_hp<observation.hp and not casts.is_empty():
				hp_delta={"before":observation.hp,"after":current_hp,"physics_frame":Engine.get_physics_frames()-start,"distance_prior":observation.distance}
				break
		if not hp_delta.is_empty():
			break
		observations.clear()
		for foe: Dictionary in field.enemies:
			if not is_instance_valid(foe.get("body")) or float(foe.hp)<=0:
				continue
			observations.append({"enemy":foe,"hp":float(foe.hp),"distance":field.player.position.distance_to(foe.body.position)})
		bodies=maxi(bodies,observations.size())
	report.encounter={"level":String(field.level_id),"observed_bodies_peak":bodies,"casts":casts.size(),"first_cast":casts[0]-start if not casts.is_empty() else -1,"hit":hp_delta,"cooldown":rt.cooldown_total,"basic_remaining":field.until_attack}
	print("ENCOUNTER ",JSON.stringify(report.encounter))
	if not check(bodies>0 and waiting and casts.size()>0 and not hp_delta.is_empty() and field.until_attack>0 and is_equal_approx(rt.cooldown_total,report.quote.values.cooldowns),"native spawns, windup, cast and HP loss without a basic bolt"):
		return
	check(fixture==null and host==null,"neither provider nor generation in campaign process")
	await _shot("08-campaign-hit")
	field._save_quality_checkpoint()
	var reopened=F.reload_profile(slot)
	var active: Dictionary=reopened.save.get_value("quality_run","active",{})
	check(active.get("run_id")==field.run_manager.run_id and active.state.quality_battle.planned==[id] and not reopened.has_settled(field.run_manager.run_id),"unsettled checkpoint committed to disk")
	check(reopened.quality_skill_stock().get(id,0)==0 and reopened.material_count("fire_powder")==19 and reopened.material_count("dew")==19,"materials and last bottle committed once")

func _resume() -> void:
	var field=current_scene
	if not check(field.run_manager.run_id==old_run and not field.incoming_run.is_empty() and field.incoming_run.quality_battle.planned==[id],"resumed same run without new departure"):
		return
	var p=field.profile_store
	check(not p.has_settled(old_run),"run unsettled on resume")
	if not check(field.settle_run(),"common settlement"):
		return
	var first: String = FileAccess.get_sha256(slot)
	var done: bool=field.settle_run()
	check(done and not first.is_empty() and FileAccess.get_sha256(slot)==first,"settlement replay has no second write")
	var p2=F.reload_profile(slot)
	if not check(p2!=null and p2.has_settled(old_run) and not p2.save.has_section_key("quality_run","active"),"checkpoint cleared once"):
		return
	var settled: Array=p2.save.get_value("settled_runs","ids",[])
	check(settled.count(old_run)==1 and p2.quality_skill_stock().get(id,0)==0,"one settled run, no duplicate refund")
	check(p2.material_count("fire_powder")==19 and p2.material_count("dew")==19,"recipe unchanged through resume and settlement")

func _missing_resource(p, checkpoint: Dictionary) -> void:
	var original_save := FileAccess.get_sha256(slot)
	if not check(not original_save.is_empty() and checkpoint.get("run_id")==old_run and checkpoint.state.quality_battle.planned==[id],"isolated active run before missing-asset check"):
		return
	check(not ARCH.set_retired(p,id) and FileAccess.get_sha256(slot)==original_save,"no retirement of a paid checkpoint dependency")
	var ref: Dictionary = p.save.get_value(ARCH.SECTION,"records",{})[id]
	var path := ARCH.asset_path(ARCH.scope(p),ref.sha)
	if not check(path.begins_with("user://prayer_v1/") and FileAccess.get_sha256(path)==ref.sha,"matching synthetic asset before interruption"):
		return
	var intact := ProjectSettings.globalize_path(path)
	var held := intact+".test_hold"
	if not check(not FileAccess.file_exists(held) and DirAccess.rename_absolute(intact,held)==OK,"temporarily hold immutable synthetic asset"):
		return
	var damaged=F.reload_profile(slot)
	check(damaged!=null and id in damaged.missing_prayers and not C.available(id,damaged),"missing only for affected profile session")
	var blocked=load("res://scenes/levels/greyford_01.tscn").instantiate()
	blocked.stage_active=false
	blocked.process_mode=Node.PROCESS_MODE_DISABLED
	blocked.incoming_run=checkpoint.state.duplicate(true)
	blocked.field_seed=checkpoint.state.stage_seed
	blocked.save_path=slot
	root.add_child(blocked)
	check(not blocked.startup_complete and blocked.quality_battle==null and blocked.startup_error.contains("资源缺失"),"actual field rejects missing projection before activation")
	report.blocked_reason=blocked.startup_error
	blocked.queue_free()
	await process_frame
	check(FileAccess.get_sha256(slot)==original_save and not damaged.has_settled(old_run),"failed resume preserves paid checkpoint")
	var restored: bool=ARCH.repair(damaged,id)
	var identical: bool = restored and FileAccess.get_sha256(path)==ref.sha and FileAccess.get_sha256(held)==ref.sha
	report.identical_repair=identical
	check(identical and C.available(id,damaged) and damaged.missing_prayers.is_empty(),"explicit offline repair reproduces original bytes")
	check(FileAccess.get_sha256(slot)==original_save and damaged.quality_skill_stock().get(id,0)==0,"repair retains zero spare copies and never writes profile")
	check(host==null and fixture==null,"no provider available during repair")
