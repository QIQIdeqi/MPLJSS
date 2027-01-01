extends "res://tests/fourth_prayer_flow.gd"
## Editor-only, outside res://. Use verify_official.py with a new private output
## directory. Only the forge process may press Space on a connected workbench.
const HUB := preload("res://scripts/ai/gateway.gd")
const ARCH := preload("res://scripts/ai/prayer/archive.gd")
const RECORDS := ARCH.RECORDS
const C := ARCH.CATALOG
const BASE := "sk_fireball"
const SLOT := "user://campaign_probe.cfg"
const WISH := "想要一颗暖金色的火球，照常自动发射，第一次命中时让敌人减速。"
const MENU := "res://scenes/menu.tscn"
const STAGE := "res://scenes/skill_test_stage.tscn"
const TOWN := "res://scenes/levels/village_greyford.tscn"
const FIELD := "res://scenes/levels/greyford_01.tscn"
var phase := OS.get_environment("MPLJSS_PRAYER_PHASE")
var output := OS.get_environment("MPLJSS_PRAYER_OUT").simplify_path()
var report := {"events":[]}
var id := ""
var row := {}

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var flags := {"check":"--prayer-check","forge":"--single-official","practice":"--prayer-isolated","battle":"--prayer-isolated"}
	var home := OS.get_environment("HOME").simplify_path()
	var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not OS.has_feature("editor") or Engine.is_editor_hint() or DisplayServer.get_name()!="headless" \
			or args.size()!=1 or flags.get(phase,"")!=args[0] or not flags.has(phase) \
			or not home.is_absolute_path() or not home.ends_with("/private") or data!=home+"/prayer-qa-data" \
			or not OS.get_user_data_dir().simplify_path().begins_with(data+"/") \
			or output!=home.get_base_dir()+"/"+phase or not DirAccess.dir_exists_absolute(output) \
			or not RECORDS.claim("user://official_qa/"+phase):
		printerr("Use verify_official.py with a fresh isolated output directory")
		quit(2)
		return
	report.phase=phase
	report.engine=Engine.get_version_info().string
	_execute.call_deferred()

func _execute() -> void:
	var ok := false
	if phase in ["check","forge"]:
		var prior := root.theme
		root.theme=ART.FOLIO.theme()
		root.get_node("GameSettings").write_value("graphics","workshop_low_flash",true)
		var ui=VIEW.instantiate()
		root.add_child(ui)
		ok=await _forge(ui)
		ui.free()
		root.theme=prior
	else:
		ok=await _play()
		if is_instance_valid(current_scene): current_scene.queue_free()
	await process_frame
	await process_frame
	# Headless fixed-step time can outrun the audio mixer on teardown.
	var until := Time.get_ticks_msec()+320
	while Time.get_ticks_msec()<until:
		OS.delay_msec(4)
		await process_frame
	report.ok=ok
	var written := RECORDS.put(output.path_join("result.json"),report)
	print("PRAYER_OFFICIAL ",phase," ok=",ok," report=",written)
	quit(0 if ok and written else 1)

func _require(ok: bool, label: String) -> bool:
	if not ok:
		report.failure=label
		printerr("PRAYER_STOP ",label)
	return ok

func _forge(ui) -> bool:
	if not _require(not FileAccess.file_exists(SLOT) and not FileAccess.file_exists(SLOT+".bak") \
			and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(RECORDS.ROOT)),"fresh slot required"):
		return false
	var p := STORE.new()
	p.setup(ConfigFile.new(),SLOT)
	p.workshop.seed=119
	p.save.set_value("profile","workshop_seed",119)
	p.save.set_value("quality_skills","pity",{BASE:3})
	p.material_inventory.fire_powder=20
	p.material_inventory.dew=20
	if not _require(p.save_profile(),"initial save"): return false
	var before := FileAccess.get_sha256(SLOT)
	var owner := ARCH.scope(p)
	var operation := HUB.operation_id(owner,"alchemy",1)
	var path := HUB.location(owner,operation)
	var service=HUB.shared(self)
	if not _require(service!=null and service.get_script()==HUB,"application gateway"): return false
	service.changed.connect(func(op: String, state: String): report.events.append(state if op==operation else "foreign"))
	report.connected=not service.connection_tag().is_empty()
	ui.setup(null,p)
	ui.open()
	ui.set_process(false)
	await process_frame
	ui._select_material("fire_powder")
	ui._drop_on_tray(1,"dew")
	ui._process(1.0)
	await process_frame
	var oven: Button=ui.get_node("%Brew")
	var plan := FORGE.forecast_prayer(p,BASE,0,1,1,0,"")
	if not _require(not oven.disabled and ui.selected_skill==BASE and ui.batch_count==1 \
			and ui.forecast==plan.get("forecast") and plan.get("actions")==[BASE] \
			and ARCH.RESOURCES.ready_for([BASE]),"single real recipe and assets"): return false
	_click(ui.get_node("%Prayer"))
	var edit: LineEdit=ui.prayer.get_node("Frame/Wish")
	if not _require(edit.has_focus() and ui.prayer.visible,"prayer dialog"): return false
	edit.insert_text_at_caret(WISH)
	_click(ui.prayer.get_node("Frame/Confirm"))
	if not _require(not ui.prayer.visible and ui.prayer.has_prayer() and ui.stage=="idle" \
			and report.events.is_empty() and before==FileAccess.get_sha256(SLOT),"local confirmation"): return false
	report.wish=WISH
	if phase=="check":
		report.no_dispatch=report.events.is_empty() and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path))
		return report.no_dispatch
	if not _require(report.connected,"dedicated connection unavailable"): return false
	_click(oven)
	if not _require(ui.stage=="pour" and not ui.prayer.has_prayer(),"accepted pour"): return false
	ui._process(1.0)
	if not _require(ui.stage=="play" and ui.receipt.is_empty() and report.events.is_empty() \
			and before==FileAccess.get_sha256(SLOT),"no early request or payment"): return false
	var order=ui._operation
	if not _require(order!=null and order.text()==WISH,"captured modifier"): return false
	# The sole dispatch point is the player's normal skip-gesture control.
	_key(KEY_SPACE)
	var until := Time.get_ticks_msec()+120000
	while ui.stage=="prayer" and Time.get_ticks_msec()<until:
		await process_frame
	var receipt: Dictionary=order.receipt()
	report.state=receipt.get("state","unknown")
	report.wire_claimed=DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path+"/wire"))
	report.save_unchanged=before==FileAccess.get_sha256(SLOT)
	for k in ["model","usage","response","operation"]:
		if receipt.has(k): report[k]=receipt[k]
	var result: Dictionary=ui.receipt
	if not _require(ui.stage=="brew" and result.get("learned",false) and result.get("prayer")==operation \
			and report.state==HUB.SUCCESS and report.wire_claimed and report.events.count("connecting")==1 \
			and report.events.count(HUB.SUCCESS)==1 and not report.events.has("foreign"),"no verified product, never resend"): return false
	id=result.skill
	var after := FileAccess.get_sha256(SLOT)
	if not _require(result.outputs=={id:1} and p.quality_skill_stock().get(id,0)==1 \
			and not p.save.get_value("quality_skills","stock",{}).has(id) and not p.save.encode_to_text().contains(WISH) \
			and FORGE.brew_batch(p,BASE,0,1,1,0)==result and after==FileAccess.get_sha256(SLOT),"one forge receipt"): return false
	ui._process(ui.CHANT_TIME)
	if not _require(ui.stage=="result" and p.set_quality_loadout([id]),"reveal and equip"): return false
	var restored := _read()
	if restored==null: return false
	var ref: Dictionary=restored.save.get_value(ARCH.SECTION,"records",{})[id]
	var item := RECORDS.read(ARCH.asset_path(owner,ref.sha))
	var audit := ARCH.PLAN.RECIPE.MODULES.receipt(BASE,item.design)
	if not _require(ref.operation==operation and ref.response==receipt.response and audit==item.balance \
			and audit.spent<=audit.allowance and receipt.model in HUB.PROVIDER.MODELS,"verified origin and budget"): return false
	report.design=item.design
	report.balance=audit
	report.compiled=item.compiled
	report.automatic_slow=item.design.contact=="slow" and item.design.when=="ready" and item.design.charge=="instant"
	report.warm=item.design.tone=="dawn"
	var icon := ARCH.RESOURCES.ICONS.glyph(id).get_image()
	var flask := ARCH.RESOURCES.ICONS.flask(id).get_image()
	return _require(icon!=null and flask!=null and ARCH.RESOURCES._pixels(icon)==item.resources.glyph_sha \
			and ARCH.RESOURCES._pixels(flask)==item.resources.vial_sha and icon.save_png(output+"/glyph.png")==OK \
			and flask.save_png(output+"/flask.png")==OK,"verified local art")

func _read() -> ProfileStore:
	var cfg := ConfigFile.new()
	if not _require(STORE.load_save(cfg,SLOT)==OK,"load isolated slot"): return null
	var p := STORE.new()
	p.setup(cfg,SLOT)
	var saved: String=cfg.get_value("quality_skills","receipt",{}).get("skill","")
	if not _require(saved.begins_with("pr1_") and (id.is_empty() or id==saved) and p.missing_prayers.is_empty() \
			and p.quality_loadout()==[saved] and C.available(saved,p) and p.quality_skill_stock().get(saved,0)==1 \
			and p.material_count("fire_powder")==19 and p.material_count("dew")==19,"verified reload and payments"): return null
	id=saved
	row=C.definition(id)
	report.skill={"id":id,"name":row.name,"damage":row.base_damage,"cooldown":row.cooldowns,
		"range_px":row.range_units*64,"hold_ms":row.hold_ms,"contact":row.get("contact","native"),"trade":row.trade}
	return p

func _scene(path: String) -> bool:
	var until := Time.get_ticks_msec()+150000
	while Time.get_ticks_msec()<until:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path==path:
			await process_frame
			return true
	return _require(false,"scene transition")

func _play() -> bool:
	if not _require(not OS.has_environment("MPLJSS_PRAYER_OPENAI_API_KEY"),"offline process required"): return false
	var p := _read()
	if p==null: return false
	const QUALITY := preload("res://scripts/settings/quality_profile.gd")
	QUALITY.set_profile(QUALITY.PRESETS["流畅"])
	if phase=="battle":
		var story = load("res://scripts/story_workbench/quest_runtime.gd").new()
		story.setup(load("res://stories/town_quest_plan.tres"),p.save)
		story.set_opening_completed(true)
		if not _require(story.opening_completed() and p.save_profile(),"returning player setup"): return false
	var before := FileAccess.get_sha256(SLOT)
	if change_scene_to_file(MENU)!=OK or not await _scene(MENU): return false
	var menu=current_scene
	menu.save_path=SLOT
	menu.refresh_continue()
	if phase=="practice":
		_click(menu.get_node("Actions/SkillTest"))
		if not await _scene(STAGE): return false
		var stage=current_scene
		var picker: OptionButton=stage._build_panel.picks[0]
		var option := -1
		for i in picker.item_count:
			if picker.get_item_metadata(i)==id: option=i
		if not _require(option>=0,"owned skill in practice picker"): return false
		picker.select(option)
		picker.item_selected.emit(option)
		if not _require(stage.quality_battle.active==[id] and stage._build_panel.focused==id,"practice selection"): return false
		stage.set_test_dummy_count(3)
		if not _require(stage.configure_quality_test([id],[],1,false,false),"practice loadout"): return false
		stage.test_basic_attack=false
		stage.critical_hits.start(0)
		if stage._build_panel.scroll.visible: _key(KEY_TAB)
		stage.reset_test_cooldowns()
		if not _require(stage.enemies.size()==3,"practice dummies"): return false
		stage.enemies[0].body.position=stage.player.position+Vector2(112,92)
		stage.enemies[1].body.position=stage.player.position+Vector2(389,-38)
		stage.enemies[2].body.position=stage.player.position+Vector2(236,120)
		if not await _observe(stage,stage.test_skills()): return false
		return _require(before==FileAccess.get_sha256(SLOT),"practice did not edit the save")
	_click(menu.get_node("Actions/Continue"))
	if is_instance_valid(menu) and is_instance_valid(menu.prologue):
		menu.prologue.finish_prologue()
	if not await _scene(TOWN): return false
	var town=current_scene
	for i in 50: await physics_frame
	if town._story_queue_overlay_open():
		_key(KEY_ESCAPE)
		for i in 240:
			if not town._story_queue_overlay_open(): break
			await process_frame
		await physics_frame
		await process_frame
	if not _require(town.profile_store.save_path==SLOT and not town._story_queue_overlay_open(),"correct village slot"): return false
	var gate=town.entry_select_ui
	gate.open()
	gate.select_level(&"greyford_01")
	await physics_frame
	await process_frame
	if not _require(gate.visible and not gate.resuming and not gate.confirm_button.disabled,"ordinary departure"): return false
	_click(gate.confirm_button)
	await process_frame
	var rack=gate.skill_page
	if not _require(rack.visible and rack.draft==[id] and rack.stock.get(id,0)==1 and not gate.confirm_button.disabled,"preset still owned"): return false
	seed(813598)
	_click(gate.confirm_button)
	if not await _scene(FIELD): return false
	var field=current_scene
	field.until_attack=120.0 # Attribute the first hit to the only equipped skill.
	if not await _observe(field,field.alchemy_system.skills): return false
	if not _require(field.until_attack>0,"no basic bolt during observation"): return false
	field._save_quality_checkpoint()
	var cfg := ConfigFile.new()
	if not _require(STORE.load_save(cfg,SLOT)==OK,"read checkpoint"): return false
	var restored := STORE.new()
	restored.setup(cfg,SLOT)
	var active: Dictionary=cfg.get_value("quality_run","active",{})
	return _require(active.get("run_id")==field.run_manager.run_id and active.state.quality_battle.planned==[id] \
			and restored.missing_prayers.is_empty() and restored.quality_skill_stock().get(id,0)==0 \
			and restored.material_count("dew")==19 and restored.material_count("fire_powder")==19,"last bottle spent once")

func _observe(field, manager) -> bool:
	var rt: SkillRuntime=manager.runtime_for(id)
	if not _require(rt!=null and field.quality_battle.active==[id] and is_equal_approx(rt.damage(),row.base_damage) \
			and is_equal_approx(rt.range_px(),row.range_units*64.0),"same equipped projection"): return false
	var casts := []
	rt.cast_started.connect(func(): casts.append(Engine.get_physics_frames()))
	# Keep the preceding dictionaries even if the hit removes the enemy.
	var previous := []
	for i in 1500:
		await physics_frame
		if field.ended or field.boss_death: break
		for sample in previous:
			var e: Dictionary=sample.enemy
			if not casts.is_empty() and e.get("hp",sample.hp)<sample.hp:
				report.hit={"frame":i+1,"casts":casts.size(),"before":sample.hp,"after":e.hp,
					"slow_left":e.get("slow_left",0.0),"factor":e.get("slow_factor",1.0)}
				if phase=="practice" and row.get("slow_fraction",0.0)>0:
					return _require(report.hit.slow_left>0 and is_equal_approx(report.hit.factor,1.0-row.slow_fraction),"observed slow")
				return true
		previous.clear()
		for foe: Dictionary in field.enemies:
			if is_instance_valid(foe.get("body")) and foe.hp>0:
				previous.append({"enemy":foe,"hp":float(foe.hp)})
	return _require(false,"no observed hit")
