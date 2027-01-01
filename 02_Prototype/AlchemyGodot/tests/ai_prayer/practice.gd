extends SceneTree
## Editor-only, loopback-only. Settle through the common forge, equip, reload,
## and enter the native practice stage with the same bottle and its original.
const F := preload("res://tests/ai_prayer/fixture.gd")
const C := F.CATALOG
const W := F.FORGE
const DRAFT := preload("res://scripts/ai/prayer/draft.gd")
const HOST := preload("res://scripts/ai/gateway.gd")
const LOCAL := preload("res://tests/ai_prayer/loopback.gd")
const STAGE := "res://scenes/skill_test_stage.tscn"
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const WISH := "停下蓄力片刻，朝射程外沿最远的敌人打出一枚暖金色火球。第一下先击退再减速，愿意用一部分威力和节奏换射程。"
var visual := DisplayServer.get_name() != "headless"
var args := OS.get_cmdline_user_args()
var output := OS.get_environment("MPLJSS_PRAYER_OUT").simplify_path()
var report := {"checks":[],"screens":[]}
var failed := []
var slot := ""
var id := ""
var fixture
var host
var stage

func _initialize() -> void:
	var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not OS.has_feature("editor") or not "--prayer-isolated" in args \
			or not data.ends_with("/prayer-qa-data") or not OS.get_user_data_dir().simplify_path().begins_with(data+"/") \
			or not output.is_absolute_path() or not DirAccess.dir_exists_absolute(output):
		printerr("Dedicated editor test directories required")
		quit(2)
		return
	for flag in args:
		if flag not in ["--prayer-isolated","--low-render","--snapshot-only"]:
			quit(2)
			return
	slot=F.directory()+"/controlled.cfg"
	report.mode="controlled-loopback"
	report.rendered=visual
	report.engine=Engine.get_version_info().string
	report.wish=WISH
	_run.call_deferred()

func check(ok: bool, what: String) -> bool:
	report.checks.append({"ok":ok,"name":what})
	if not ok:
		failed.append(what)
	print("PASS " if ok else "FAIL ",what)
	return ok

func _shot(label: String) -> void:
	if not visual:
		return
	if "--snapshot-only" in args:
		RenderingServer.force_draw()
	else:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if check(image!=null and not image.is_empty() and image.save_png(output.path_join(label+".png"))==OK,"capture "+label):
		report.screens.append(label+".png")

func _scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec()+150000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path==path:
			await process_frame
			return true
	return false

func _tap(key: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode=key
		event.physical_keycode=key
		event.pressed=down
		root.push_input(event,true)

func _run() -> void:
	if "--low-render" in args:
		QUALITY.set_profile(QUALITY.PRESETS["流畅"])
		report.quality = "流畅"
	if await _forge():
		await _practice()
	await _finish()

func _forge() -> bool:
	fixture=LOCAL.new()
	fixture.mode="kinetic"
	root.add_child(fixture)
	if not check(fixture.open(),"controlled fixture"):
		return false
	host=HOST.new(fixture.transport())
	root.add_child(host)
	var p := F.stocked(slot)
	if not check(p.save_profile(),"initial isolated slot"):
		return false
	var draft := DRAFT.new(p,host)
	var edit := draft.begin_edit()
	if not check(draft.confirm_edit(edit.ticket,WISH) and draft.has_prayer() and fixture.requests.is_empty(),"confirm is local"):
		return false
	if not check(draft.begin_brew(1)=={"ok":true,"prayer":true} and fixture.requests.is_empty(),"lock accepted recipe only"):
		return false
	var product := await draft.refine(F.BASE,0,1,1,0)
	if not check(product.ok and product.learned and fixture.requests.size()==1 and not draft.has_prayer(),"one local verified product"):
		return false
	id=product.skill
	_describe()
	var stock: Dictionary=p.quality_skill_stock()
	if not check(stock.get(id)==1 and p.material_count("dew")==19 and p.material_count("fire_powder")==19,"one original recipe payment"):
		return false
	var replay := await draft.refine(F.BASE,0,1,1,0)
	if not check(replay==product and fixture.requests.size()==1 and p.writes==2 and p.quality_skill_stock()==stock,"same receipt on replay"):
		return false
	if not check(p.set_quality_loadout([id]) and p.quality_skill_stock()==stock,"equip without extra payment"):
		return false
	var restored := F.reload_profile(slot)
	if not check(restored!=null and restored.quality_loadout()==[id] and C.available(id,restored),"verified cold reload"):
		return false
	report.forge={"requests":fixture.requests.size(),"recipe":F.BASE,"stock":stock.get(id),"equipped":restored.quality_loadout(),"dew":p.material_count("dew"),"fire_powder":p.material_count("fire_powder")}
	draft.close()
	return true

func _describe() -> void:
	var row := C.definition(id)
	var body := {"id":id,"name":row.name,"action":row.origin_action,"number":row.number,"family":row.family,"when":row.cast_when,
		"hold_ms":row.hold_ms,"contact":row.get("contact","native"),"aim":row.target_order,"range":row.range_units,"cooldown":row.cooldowns,"power":row.base_damage,"trade":row.trade,
		"tone":row.fx_tint.to_html(false),"description":row.description}
	report.skill = body
	check(body.action==F.BASE and body.when=="still" and body.hold_ms==360 and body.aim=="far","wish timing and target")
	var cost := F.PLAN.RECIPE.BALANCE.quote(C.definition(F.BASE),{"when":"still","charge":"held","aim":"far","focus":"reach","contact":"push_slow"})
	report.quote = cost
	check(body.contact=="push_slow" and body.power==cost.values.base_damage and body.range==cost.values.range_units
		and body.cooldown==cost.values.cooldowns and body.power<18 and body.range>6 and body.cooldown>2.15,"wish order and tradeoff")
	print("SKILL ",JSON.stringify(body))
	var icons = preload("res://scripts/hd2d/spell_icons.gd")
	var glyph: Image = icons.glyph(id).get_image()
	check(glyph!=null and glyph.get_size()==Vector2i(48,48) and glyph.save_png(output.path_join("glyph.png"))==OK,"actual product glyph")

func _practice() -> void:
	var unchanged := FileAccess.get_sha256(slot)
	if current_scene==null or current_scene.scene_file_path!=STAGE:
		var lesson = load(STAGE).instantiate()
		lesson.save_path = slot
		lesson.use_practice_archive(slot)
		if not check(change_scene_to_node(lesson)==OK and await _scene(STAGE),"direct practice scene"):
			return
	stage=current_scene
	if not check(stage.startup_complete and stage.profile_store==null and stage.run_manager==null,"sandbox stage ready"):
		return
	var picker: OptionButton = stage._build_panel.picks[0]
	var option := -1
	for i in picker.item_count:
		if picker.get_item_metadata(i)==id: option=i
	if not check(option>=0 and id in stage.practice_ids(),"owned bottle in native skill picker"):
		return
	picker.select(option)
	picker.item_selected.emit(option)
	if not check(stage.quality_battle.active==[id] and stage._build_panel.focused==id and FileAccess.get_sha256(slot)==unchanged,"ordinary selection without saving"):
		return
	stage.set_test_dummy_count(3)
	if not check(stage.configure_quality_test([id],[],1,false,false),"shared training loadout accepts restored projection"):
		return
	stage.test_basic_attack=false
	stage.critical_hits.start(0)
	if stage._build_panel.scroll.visible:
		_tap(KEY_TAB)
	stage.reset_test_cooldowns()
	var rt: SkillRuntime = stage.test_skills().runtime_for(id)
	if not check(rt!=null and stage.quality_battle.active==[id] and stage.enemies.size()==3,"single equipped skill, three targets"):
		return
	var start: Vector2=stage.player.position
	var near: Dictionary=stage.enemies[0]
	var far: Dictionary=stage.enemies[1]
	var middle: Dictionary=stage.enemies[2]
	near.body.position=start+Vector2(112,92)
	far.body.position=start+Vector2(389,-38)
	middle.body.position=start+Vector2(236,120)
	var mid_hp: float=middle.hp
	var near_hp: float=near.hp
	var far_hp: float=far.hp
	# Audio runs on a real mix clock, even for fixed-step screenshots.
	# A short cue can end between the hit and the next physics sample.
	var feedback: AudioStreamPlayer = stage.enemy_hit_sound
	var finished_at: Array[int] = []
	var stop_event := func(): finished_at.append(Engine.get_physics_frames())
	feedback.finished.connect(stop_event)
	var previous := 0
	var quiet := false
	var audio_bus := AudioServer.get_bus_index("SFX")
	var effect_slot := AudioServer.get_bus_effect_count(audio_bus)
	var meter := AudioEffectCapture.new()
	meter.buffer_length = 0.75
	rt.cooldown_left=0.08
	Input.action_press("move_down")
	for i in 12:
		await physics_frame
	Input.action_release("move_down")
	var moved: float=start.distance_to(stage.player.position)
	var walking_casts: int=stage.build_casts.get(id,0)
	check(moved>12.0 and walking_casts==0,"real movement delays cast")
	var sampled := false
	var charged := false
	var release := -1
	var fixed: Vector2 = far.body.position
	for i in 160:
		await physics_frame
		if not charged and rt.prepared_for>0.14:
			charged = true
			await _shot("04a-hold")
		if release<0 and stage.build_casts.get(id,0)>0:
			release = i+1
		if not sampled and release>0 and i-release>=18:
			sampled=true
			await _shot("04-flight")
			if visual:
				AudioServer.add_bus_effect(audio_bus,meter,effect_slot)
		if stage.build_hits>0:
			break
		# The arena can still be draining a cue from its opening preset.
		# Only sample the SFX bus from the last frame before this hit.
		if sampled:
			previous = finished_at.size()
			quiet = not feedback.playing and stage.hit_sound_cooldown<=0
			if visual:
				meter.clear_buffer()
	report.practice={"release_frame":release,"slow_remaining":far.get("slow_left",0.0),"speed_factor":far.get("slow_factor",1.0),
		"anchored_drift":fixed.distance_to(far.body.position),"moved":moved,"walking_casts":walking_casts,"casts":stage.build_casts.get(id,0),"hits":stage.build_hits,
		"damage":stage.build_damage,"near_loss":near_hp-near.hp,"middle_loss":mid_hp-middle.hp,"far_loss":far_hp-far.hp,"far_distance":stage.player.position.distance_to(far.body.position)}
	check(stage.build_casts.get(id,0)>0 and stage.build_hits>0 and stage.build_damage>0,"auto cast deals real damage")
	check(far.hp<far_hp and near.hp==near_hp and middle.hp==mid_hp and report.practice.far_distance>384,"farthest visible target beyond base range")
	check(is_equal_approx(report.practice.far_loss,report.quote.values.base_damage),"ordinary contact with seed 0")
	check(charged and release>=21 and release<=25,"continuous windup before launch")
	check(report.practice.slow_remaining>report.quote.contact.slow_ms*0.001-0.05 and is_equal_approx(report.practice.speed_factor,1.0-report.quote.contact.slow)
		and report.practice.anchored_drift<0.01,"slow applied, anchored dummy cannot be displaced")
	report.contact_sound={"route":String(feedback.bus),"asset":feedback.stream.resource_path.get_file(),
		"seconds":feedback.stream.get_length(),"cooldown":stage.hit_sound_cooldown,
		"graphical":visual,"playing_when_sampled":feedback.playing}
	await _shot("05-hit")
	if visual:
		for i in 14:
			await physics_frame
		await _shot("06-feedback")
	feedback.finished.disconnect(stop_event)
	var peak := 0.0
	var frames := 0
	if visual and sampled:
		frames = meter.get_frames_available()
		if frames>0:
			for pair: Vector2 in meter.get_buffer(frames):
				peak = maxf(peak,maxf(absf(pair.x),absf(pair.y)))
		AudioServer.remove_bus_effect(audio_bus,effect_slot)
	var ended := finished_at.size()-previous
	report.contact_sound.merge({"quiet_before_contact":quiet,"prior_finished":previous,
		"finished_before_followup":ended,"finish_frames":finished_at,"peak":peak,"frames":frames})
	print("CONTACT_AUDIO ",JSON.stringify(report.contact_sound))
	var played: bool = report.contact_sound.playing_when_sampled or ended==1
	check(feedback.bus==&"SFX" and feedback.stream==preload("res://audio/S_EnemyHit.wav")
		and feedback.stream.get_length()>0 and report.contact_sound.cooldown>0 and quiet
		and played==visual and ended<=1 and (peak>0.0001)==visual,"actual native contact cue and sound budget")
	print("PRACTICE ",JSON.stringify(report.practice))
	await _mobile()
	await _critical()
	await _ordinary()
	check(FileAccess.get_sha256(slot)==unchanged,"training never writes stock or run state")

func _critical() -> void:
	stage.set_test_dummy_count(1)
	if not check(stage.configure_quality_test([id],[],1,false,false),"same bottle for native critical comparison"):
		return
	stage.test_basic_attack = false
	# With 10% native crit chance the first draw for run 18 crits. Leave
	# the real engine roll, hit cap, multiplier and skill definition intact.
	stage.critical_hits.start(18)
	var enemy: Dictionary = stage.enemies[0]
	enemy.body.position = stage.player.position+Vector2(175,0)
	var health: float = enemy.hp
	var rt: SkillRuntime = stage.test_skills().runtime_for(id)
	rt.cooldown_left=0
	for i in 95:
		await physics_frame
		if enemy.hp<health:
			break
	report.critical={"seed":18,"chance":stage.critical_chance(),"multiplier":stage.critical_multiplier(),
		"base":rt.damage(),"actual":health-enemy.hp}
	check(is_equal_approx(rt.damage(),report.quote.values.base_damage) and is_equal_approx(report.critical.chance,0.1)
		and is_equal_approx(report.critical.multiplier,1.5) and is_equal_approx(health-enemy.hp,1.5*rt.damage()),"native critical hit uses 1.5 multiplier")

func _mobile() -> void:
	stage.set_test_dummy_count(1)
	if not check(stage.configure_quality_test([id],[],1,false,false),"equip same skill for moving targets"):
		return
	stage.test_basic_attack = false
	stage.critical_hits.start(0)
	var at: Vector2 = stage.player.position
	stage.enemies[0].body.position = at+Vector2(470,0)
	stage._start_test_pursuit(at,110.0)
	if not check(stage._test_pursuers.size()==2,"training pursuers spawned"):
		return
	var rt: SkillRuntime = stage.test_skills().runtime_for(id)
	rt.cooldown_left = 0
	var previous := {}
	var result := {}
	for i in 125:
		for e in stage._test_pursuers:
			previous[e.body] = e.body.position
		await physics_frame
		for e in stage._test_pursuers:
			if e.hp<100.0 and previous.has(e.body):
				var before: Vector2 = previous[e.body]
				result = {"frame":i+1,"actual":100.0-e.hp,"step_px":before.distance_to(e.body.position),
					"outward_px":at.distance_to(e.body.position)-at.distance_to(before),
					"speed_factor":e.get("slow_factor",1.0),"left":e.get("slow_left",0.0)}
				break
		if not result.is_empty():
			break
	report.mobile = result
	print("MOBILE ",JSON.stringify(result))
	check(result.get("outward_px",0.0)>report.quote.contact.pixels-4.0 and result.get("outward_px",0.0)<=report.quote.contact.pixels+0.1
		and result.get("left",0)>report.quote.contact.slow_ms*0.001-0.05 and is_equal_approx(result.get("speed_factor",1.0),1.0-report.quote.contact.slow),"live moving target pushed and slowed")
	await _shot("07-push")
	for i in ceili(report.quote.contact.slow_ms*0.06)+6:
		await physics_frame
	var clean := true
	for e in stage._test_pursuers:
		clean = clean and e.get("slow_left",0.0)<=0.0
	check(clean and not stage._test_pursuers.is_empty(),"slow expires without reapplication")

func _ordinary() -> void:
	stage.set_test_dummy_count(3)
	if not check(stage.configure_quality_test([F.BASE],[],1,false,false),"ordinary fireball control"):
		return
	stage.test_basic_attack = false
	stage.critical_hits.start(0)
	var start: Vector2 = stage.player.position
	var near: Dictionary = stage.enemies[0]
	var far: Dictionary = stage.enemies[1]
	var mid: Dictionary = stage.enemies[2]
	near.body.position = start+Vector2(112,92)
	far.body.position = start+Vector2(389,-38)
	mid.body.position = start+Vector2(236,120)
	var rt: SkillRuntime = stage.test_skills().runtime_for(F.BASE)
	rt.cooldown_left = 0.08
	Input.action_press("move_down")
	for i in 12:
		await physics_frame
	Input.action_release("move_down")
	var walking: int = stage.build_casts.get(F.BASE,0)
	for i in 65:
		await physics_frame
		if stage.build_hits>0:
			break
	report.control = {"walking_casts":walking,"range_px":rt.range_px(),"base_damage":rt.damage(),
		"cooldown":rt.cooldown_total,"near_loss":100-near.hp,"middle_loss":100-mid.hp,"far_loss":100-far.hp}
	print("CONTROL ",JSON.stringify(report.control))
	check(walking==1 and is_equal_approx(100.0-near.hp,18.0) and far.hp==100.0 and mid.hp==100.0,"ordinary casts while walking and hits nearest")
	check(is_equal_approx(rt.damage(),18.0) and is_equal_approx(rt.range_px(),384.0)
		and is_equal_approx(rt.cooldown_total,2.15) and not rt.base.has("contact"),"ordinary definition unchanged")
	await _shot("08-ordinary")

func _finish() -> void:
	if is_instance_valid(host):
		host.queue_free()
	if is_instance_valid(fixture):
		fixture.queue_free()
	report.failures=failed
	var file := FileAccess.open(output.path_join("play.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("PRAYER PRACTICE checks=",report.checks.size()," failed=",failed)
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await process_frame
	await process_frame
	# With --fixed-fps, two headless frames can elapse before the audio thread
	# processes the last stop. Give it real mix periods to retire the playback.
	var flush_until := Time.get_ticks_msec()+maxi(90,ceili(AudioServer.get_time_to_next_mix()*3000.0))
	while Time.get_ticks_msec()<flush_until:
		await process_frame
	quit(0 if failed.is_empty() else 1)
