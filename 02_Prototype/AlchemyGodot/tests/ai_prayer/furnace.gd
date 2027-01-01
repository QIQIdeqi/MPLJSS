extends "res://tests/fourth_prayer_flow.gd"
## Actual workbench controls, original minigame and receipts, loopback only.
const LOCAL := preload("res://tests/ai_prayer/loopback.gd")
const F := preload("res://tests/ai_prayer/fixture.gd")
const HUB := preload("res://scripts/ai/gateway.gd")
const WISH := "停下蓄力片刻，朝射程外沿最远的敌人打出一枚暖金色火球。第一下先击退再减速，愿意用一部分威力和节奏换射程。"
var fixture
var service
var ui
var oven: Button
var input: LineEdit
var profile
var slot := ""
var report := {}
var campaign := "--prayer-campaign" in OS.get_cmdline_user_args()

func _exercise() -> void:
	if campaign:
		var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
		if not OS.has_feature("editor") or not data.ends_with("/prayer-qa-data") or not OS.get_user_data_dir().simplify_path().begins_with(data+"/") \
				or FileAccess.file_exists("user://campaign_probe.cfg"):
			_check(false,"campaign requires new isolated test profile")
			return
	fixture = LOCAL.new()
	fixture.mode = "kinetic"
	root.add_child(fixture)
	if not fixture.open():
		_check(false,"isolated HTTP host")
		return
	service = HUB.shared(self)
	_check(service==HUB.shared(self) and service.connection_tag().is_empty(),"one initially offline application queue")
	service.use_connection(fixture.transport())
	root.get_node("GameSettings").write_value("graphics","workshop_low_flash",true)
	ui = VIEW.instantiate()
	root.add_child(ui)
	oven = ui.get_node("%Brew")
	input = ui.prayer.get_node("Frame/Wish")
	await _fresh()
	await _primary()
	if campaign:
		_check(fixture.requests==[WISH] and report.has("primary"),"campaign used exactly one local return")
	else:
		await _recovery()
		await _potions()
		await _cut_wire()
		await _change_slot()
		await _exit_while_pending()
	_check(fixture.errors.is_empty(),"every HTTP envelope uses the closed game schema")
	print("FURNACE ",JSON.stringify(report)," requests=",fixture.requests.size()," errors=",_errors)
	if is_instance_valid(ui): ui.free()
	service.free()
	fixture.free()

func _fresh() -> void:
	slot = "user://campaign_probe.cfg" if campaign else F.directory()+"/fixture.cfg"
	profile = F.stocked(slot)
	profile.save.set_value("quality_skills","manor_formulas",true)
	for ingredient in FORGE.POTION_RECIPES.shape:
		profile.material_inventory[ingredient] = 4
	_check(profile.save_profile(),"isolated initial write")
	ui.setup(null,profile)
	ui.open()
	ui.set_process(false)
	await process_frame
	ui._select_material("fire_powder")
	ui._drop_on_tray(1,"dew")
	ui._process(1.0)
	await process_frame
	_check(ui.stage=="idle" and ui.forecast.ready and not oven.disabled and ui.selected_skill==F.BASE,"stocked recipe through original input")

func _wish(text: String) -> void:
	var prior: int = fixture.requests.size()
	var saved := FileAccess.get_sha256(slot)
	_click(ui.get_node("%Prayer"))
	_check(input.has_focus() and ui.prayer.visible,"mouse opens the real dialog")
	input.clear()
	input.insert_text_at_caret(text)
	_click(ui.prayer.get_node("Frame/Confirm"))
	_check(not ui.prayer.visible and ui.prayer.confirmed_wish()==text,"explicit confirmation")
	_check(saved==FileAccess.get_sha256(slot) and fixture.requests.size()==prior and ui.stage=="idle","no save or dispatch on confirmation")

func _start(keyboard := false) -> void:
	var n: int = fixture.requests.size()
	if keyboard:
		oven.grab_focus()
		_key(KEY_ENTER)
	else:
		_click(oven)
	_click(oven)
	_check(ui.stage=="pour" and ui.prayer.confirmed_wish().is_empty(),"one accepted pour")
	ui._process(1.0)
	_check(ui.stage=="play" and ui.receipt.is_empty() and fixture.requests.size()==n,"wait for original gesture")
	_key(KEY_SPACE)
	_key(KEY_SPACE)

func _wait(phase: String, count: int) -> bool:
	var until := Time.get_ticks_msec()+8000
	while Time.get_ticks_msec()<until and (ui.stage!=phase or fixture.requests.size()<count):
		await process_frame
	var ok: bool = ui.stage==phase and fixture.requests.size()==count
	_check(ok,"stage %s, exactly %d loopback requests, got %s and %d" % [phase,count,ui.stage,fixture.requests.size()])
	return ok

func _art(saved, id: String) -> void:
	const A := F.ARCHIVE
	const I := A.RESOURCES.ICONS
	if saved==null:
		_check(false,"no profile for art")
		return
	var sha: String = saved.save.get_value(A.SECTION,"records",{}).get(id,{}).get("sha","")
	var record := F.RECORDS.read(A.asset_path(A.scope(saved),sha))
	var mark := I.glyph(id)
	var vial := I.flask(id)
	_check(record.has("resources") and mark!=null and vial!=null,"published inventory art")
	if not record.has("resources") or mark==null or vial==null:
		return
	var img := mark.get_image()
	var bottle := vial.get_image()
	_check(img.get_size()==Vector2i(48,48) and A.RESOURCES._pixels(img)==record.resources.glyph_sha,"48px inventory pixels after flask")
	_check(bottle.get_size()==Vector2i(160,160) and A.RESOURCES._pixels(bottle)==record.resources.vial_sha,"160px flask pixels after reload")

func _primary() -> void:
	var digest := FileAccess.get_sha256(slot)
	var initial_stock: Dictionary = profile.quality_skill_stock().duplicate(true)
	_wish(WISH)
	if not _folder.is_empty(): await _capture("01-confirmed")
	_click(ui.get_node("%Prayer"))
	if not _folder.is_empty(): await _capture("02-modal")
	input.text = "不采用的修改"
	_key(KEY_ESCAPE)
	_check(ui.prayer.confirmed_wish()==WISH,"escape preserves original wish")
	profile.material_inventory.dew -= 1
	_click(oven)
	_check(ui.stage=="idle" and ui.prayer.confirmed_wish()==WISH and fixture.requests.is_empty(),"stale stock keeps prayer armed")
	profile.material_inventory.fire_powder += 1
	_click(oven)
	_check(ui.stage=="idle" and ui.prayer.confirmed_wish()==WISH and fixture.requests.is_empty(),"non-limiting stock changes also require reconfirmation")
	profile.material_inventory.dew += 1
	profile.material_inventory.fire_powder -= 1
	_click(oven)
	_check(ui.stage=="idle" and ui.prayer.confirmed_wish()==WISH and fixture.requests.is_empty(),"restocked batch reconfirmed")
	fixture.hold = true
	_start()
	if not await _wait("prayer",1):
		fixture.hold=false
		return
	_check(fixture.requests==[WISH] and FileAccess.get_sha256(slot)==digest,"uncharged until verified reply")
	_check(ui._writing and ui.receipt.is_empty() and not ui.get_node("%Skip").visible,"pending has no speculative result")
	for i in 3:
		_key(KEY_ENTER)
		_key(KEY_SPACE)
		ui._settle(2)
		ui._brew()
		await process_frame
	_check(fixture.requests==[WISH] and profile.quality_skill_stock()==initial_stock,"reentry cannot award stock or send again")
	fixture.hold = false
	if not await _wait("brew",1): return
	var result: Dictionary = ui.receipt
	if not result.get("learned",false):
		_check(false,"missing result")
		return
	var id: String = result.skill
	_check(id.begins_with("pr1_") and result.outputs=={id:1} and result.base==F.BASE and result.buff==0,"real prayer receipt")
	_check(profile.material_count("dew")==19 and profile.material_count("fire_powder")==19,"deduct one pair exactly")
	var after := FileAccess.get_sha256(slot)
	_check(FORGE.brew_batch(profile,F.BASE,0,1,1,0)==result and after==FileAccess.get_sha256(slot),"idempotent forge replay")
	_check(not profile.save.encode_to_text().contains(WISH) and not profile.save.get_value("quality_skills","stock",{}).has(id),"wish absent and namespaces separate")
	var row := FORGE.SKILLS.definition(id)
	_check(row.hold_ms==360 and row.contact=="push_slow" and row.move_px>0 and row.slow_fraction>0 and row.base_damage<18 and row.range_units>6,"priced composed outcome")
	_check(profile.set_quality_loadout([id]),"normal equip")
	var restored := F.reload_profile(slot)
	_check(restored!=null and restored.quality_loadout()==[id] and restored.quality_inventory_ids().has(id),"cold reload and ordinary inventory")
	_check(FORGE.SKILLS.definition(id)==row,"no rebalance on reload")
	_art(restored,id)
	ui._process(ui.CHANT_TIME)
	ui._process(0.8)
	await process_frame
	if not _folder.is_empty(): await _capture("03-product")
	_back_to_recipe(ui)
	_check(ui.prayer.confirmed_wish().is_empty(),"fresh batch has no prayer")
	report.primary={"id":id,"damage":row.base_damage,"range_px":row.range_units*64,"cooldown":row.cooldowns,
		"hold_ms":row.hold_ms,"push":row.move_px,"slow":row.slow_fraction,"seconds":row.slow_seconds}
	if campaign: return
	# An ordinary brew in the same workbench must not inherit the prior modifier.
	_click(oven)
	ui._process(1.0)
	_key(KEY_SPACE)
	_check(ui.stage=="brew" and ui.receipt.sequence==2 and not ui.receipt.has("prayer") and fixture.requests.size()==1,"next ordinary resolve stays synchronous")

func _recovery() -> void:
	await _fresh()
	var n: int = fixture.requests.size()
	const RECOVER := "火球第一次打伤敌人时将它击退，给我回一点血。"
	fixture.mode = "recovery"
	_wish(RECOVER)
	_check(ui.prayer.has_prayer() and fixture.requests.size()==n,"arm one recovery wish")
	_start()
	if not await _wait("brew",n+1): return
	var result: Dictionary = ui.receipt
	var id: String = result.get("skill","")
	_check(id.begins_with("pr1_") and fixture.requests[n]==RECOVER,"one confirmed recovery request")
	if not id.begins_with("pr1_"): return
	var row := FORGE.SKILLS.definition(id)
	_check(row.contact=="push_heal" and row.move_px>0 and row.contact_heal>0 and row.base_damage<18,"mixed health effects")
	_check("回复自身" in row.description and "击退" in row.description,"both parts readable")
	_check(profile.set_quality_loadout([id]),"equip recovery")
	var digest := FileAccess.get_sha256(slot)
	var reopened := F.reload_profile(slot)
	_check(reopened!=null and reopened.quality_loadout()==[id] and FORGE.SKILLS.definition(id)==row,"identical after opening save")
	_art(reopened,id)
	_check(FORGE.brew_batch(profile,F.BASE,0,1,1,0)==result and digest==FileAccess.get_sha256(slot),"same receipt after equipping")
	_check(profile.material_count("dew")==19 and profile.material_count("fire_powder")==19,"one recovery pair")
	report.recovery={"damage":row.base_damage,"push":row.move_px,"heal":row.contact_heal}

func _potions() -> void:
	await _fresh()
	var n: int = fixture.requests.size()
	_wish(WISH)
	_click(ui.potion_tab)
	_check(ui.potion_mode and ui.forecast.ready and ui.formula_kind=="shape","original second page")
	_click(oven)
	ui._process(0.65)
	_check(FORGE.potion_stock(profile).shape==11 and profile.material_count("husk_gold")==3 and fixture.requests.size()==n,"independent potion receipt")
	_click(ui.use_potion)
	_check(not ui.potion_mode and ui.brew_potion=="shape" and ui.prayer.confirmed_wish()==WISH and fixture.requests.size()==n,"take back to skill page, no dispatch")
	ui._set_batch(5)
	ui._process(0.6)
	fixture.mode="ok"
	_start(true)
	if not await _wait("brew",n+1): return
	var receipt: Dictionary=ui.receipt
	_check(receipt.count==5 and receipt.potion=="shape" and receipt.outputs.size()>1,"one response for the batch of variants")
	var total := 0
	for id: String in receipt.outputs:
		var row := FORGE.SKILLS.definition(id)
		_check(row.potion=="shape" and row.origin_action in FORGE.candidates(F.BASE,"shape"),"variant preserved")
		total += int(receipt.outputs[id])
	_check(total==receipt.successes and FORGE.potion_stock(profile).shape==11-total,"only successes consume modifier")
	var digest := FileAccess.get_sha256(slot)
	_check(FORGE.brew_batch(profile,F.BASE,0,1,5,0,"shape")==receipt and FileAccess.get_sha256(slot)==digest,"variant replay")
	report.potion={"count":5,"produced":total,"distinct":receipt.outputs.size()}

func _cut_wire() -> void:
	await _fresh()
	var n: int = fixture.requests.size()
	var digest := FileAccess.get_sha256(slot)
	_wish(WISH)
	fixture.mode="drop"
	_start()
	if not await _wait("idle",n+1): return
	_check(ui.receipt.get("state")=="unknown" and FileAccess.get_sha256(slot)==digest,"uncertain result cannot commit")
	ui._process(0.5) # Complete the original skip debounce.
	_wish(WISH)
	fixture.mode="ok"
	_start()
	if not await _wait("idle",n+1): return
	_check(ui.receipt.get("state")=="unknown" and FileAccess.get_sha256(slot)==digest,"uncertain result never reissued")
	report.unknown_requests = fixture.requests.size()-n

func _change_slot() -> void:
	await _fresh()
	var n: int = fixture.requests.size()
	_wish(WISH)
	profile.load_profile()
	_click(oven)
	_check(ui.stage=="idle" and ui.prayer.confirmed_wish().is_empty() and fixture.requests.size()==n,"same object, new session drops old wish")
	_wish(WISH)
	var old := slot
	var digest := FileAccess.get_sha256(old)
	fixture.hold=true
	_start()
	if not await _wait("prayer",n+1):
		fixture.hold=false
		return
	await _fresh()
	var other := FileAccess.get_sha256(slot)
	fixture.hold=false
	for i in 60: await process_frame
	_check(FileAccess.get_sha256(slot)==other and FileAccess.get_sha256(old)==digest,"late response cannot mutate either save")
	_check(ui.stage=="idle" and not ui._writing and ui.receipt.is_empty() and fixture.requests.size()==n+1,"late response cannot overwrite a new opening")

func _exit_while_pending() -> void:
	var n: int = fixture.requests.size()
	var digest := FileAccess.get_sha256(slot)
	_wish(WISH)
	fixture.hold=true
	_start()
	if not await _wait("prayer",n+1):
		fixture.hold=false
		return
	ui.free()
	fixture.hold=false
	for i in 60: await process_frame
	_check(FileAccess.get_sha256(slot)==digest and fixture.requests.size()==n+1,"exit invalidates operation")
