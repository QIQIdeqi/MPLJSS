extends SceneTree

const BATTLE := preload("res://scripts/run/quality_battle.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const CAPTION := preload("res://scripts/hd2d/skill_caption.gd")
const SOCKETS := preload("res://scripts/skills/quality_rune_catalog.gd").SOCKET_COUNT
const STOCK := ["sk_fireball", "sk_mist_flask", "sk_ground_spike", "sk_soul_needle", "sk_fire_hammer"]
const LOADOUT := [
	["quick","burst","split"],
	["follow","control_time","zone_time"],
	["area_up","quick","split"],
	["pierce","shot_speed","quick"],
	["burst","damage_up","split"]
]
const STEP := 0.05
var stage
var hud
var meter
var rack
var battle
var folder := ""
var checks := 0
var failures := 0
var pointer_entered := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("RACK_FAIL ", message)
	return ok

func run() -> void:
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--capture-dir="):
			folder = opt.trim_prefix("--capture-dir=").replace("\\","/")
	if not folder.is_empty() and not check(DisplayServer.get_name() != "headless" and DirAccess.make_dir_recursive_absolute(folder) == OK, "capture needs a display and writable directory"):
		quit(1)
		return
	if not await enter_field():
		quit(1)
		return
	hud = stage.get_node("Interface/CombatHUD")
	hud.set_process(false)
	tick()
	meter = hud.quality_meter
	rack = meter.rack
	check(rack.is_visible_in_tree() and not hud.has_node("Bottom"), "formal rack replaces the legacy tray")
	check(SOCKETS==3 and rack._rune_hits.size()==STOCK.size()*SOCKETS, "three hit areas for each of five skills")
	await partial_loadouts()
	for level in range(1,5):
		if level > 1:
			stage.xp = stage.xp_needed()
			stage._physics_process(0.016)
			# Let the production delay expire and consume each queued reward.
			if not stage.skill_alchemy_open():
				stage._maybe_open_level_alchemy(2.0)
			if check(stage.skill_alchemy_open() and paused and battle.runes.has_pending(), "level-up opens a compulsory reward"):
				var offers: Array = battle.runes.current_offers()
				check(offers.size() == 3 and preload("res://tests/support/rune_draft_fixture.gd").equip_then_remove(stage.quality_rune_panel), "equip a choice, then free its socket for the HUD fixture")
				check(not paused and not battle.runes.has_pending(), "resume after awarding the last card")
			stage.level_feedback.advance(stage.level_feedback.DURATION)
		tick()
		check(stage.level == level and battle.active == STOCK, "active bottles at level %d" % level)
		for i in 5:
			check(rack.get_node("Stream%d" % i).visible, "connected neighbour %d at level %d" % [i, level])
	if not equip_runes():
		quit(1)
		return
	check_colors(STOCK)
	await actions()
	await rune_paths()
	# Keep the HUD targets out of streaming and despawn checks during the level-up ticks.
	var row = stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME)
	for offset in [Vector2(-92,36),Vector2(118,-16),Vector2(158,36)]:
		var enemy: Dictionary = stage.add_enemy_at(row,stage.player.position+offset,500.0)
		check(not enemy.is_empty(),"create a live target at the inspection site")
	check(battle.effects.can_release(false),"a nearby enemy is reachable before the recording")
	if is_instance_valid(stage.hd_view):
		stage.hd_view.world_view.update_view(0)
	await inspect_hover()
	await catalyst()
	print("APOTHECARY_HUD checks=%d failures=%d display=%s" % [checks,failures,DisplayServer.get_name()])
	quit(0 if failures == 0 else 1)

func partial_loadouts() -> void:
	var last_width := 0.0
	for count in 5:
		var subset := BATTLE.new()
		subset.setup(stage, STOCK.slice(0,count))
		subset.advance(21.0,true)
		meter.refresh(hud,subset,STEP)
		check(subset.active.size()==count and subset.beat==0 and rack._recipe.is_empty(), "partial lineup has no charge or resonance %d" % count)
		check(rack.get_node("OrbHit").visible and not hud.get_node("Right/ControlsLegend").visible,"empty flask and compact footer")
		check(rack.get_node("BoltHit").visible==(count==0), "empty loadout gives the basic attack its own edit target")
		check(subset.runes.slots.has("magic_bolt")==(count==0), "bolt slots match the visible edit target")
		for i in 5:
			check(rack.get_node("BottleHit%d"%i).visible==(i<count), "only active skills have targets")
			check(not rack.get_node("Stream%d"%i).visible, "partial slots have no connections")
		var span: float = rack.orb_rect().get_center().x-rack.bottle_rect(0).get_center().x
		if count>1:
			check(span>last_width,"shorter roster uses less space")
		last_width = span
		await still("编成-%d招"%count)
		if count>0:
			point_at("BottleHit%d"%(count-1))
			meter.refresh(hud,subset,.4)
			check(rack._count.is_visible_in_tree() and rack._count.text=="符文 0 / 3","empty skill shows three available sockets")
			for j in SOCKETS:
				check(rack.get_node("RuneHit%d_%d"%[count-1,j]).visible, "last skill has three inspectable sockets")
			point_at("RuneHit%d_%d"%[count-1,SOCKETS-1])
			check(rack.tip_title.text=="空符文位" and rack._detail.text.contains("符文位 3 / 3"),"empty last socket can be inspected")
			point_at("BottleHit%d"%(count-1))
			if count==1:
				await still("编成-单招悬停")
		else:
			point_at("BoltHit")
			check(rack._detail.text.contains("符文 0 / 10"),"empty roster shows ten bolt sockets without talents")
			check(hud._equipped_rune_text(subset.runes,"magic_bolt").contains("符文 0/10"),"empty bolt count on resonance folio")
		point_at("OrbHit")
		meter.refresh(hud,subset,.4)
		check(rack.tip_title.text=="空瓶" and rack.tip_body.text.contains("携带五个"),"empty bottle explains requirement")
		mouse(Vector2(200,325))
	tick()
	check(rack._recipe.label=="流焰变方" and rack.orb_rect().get_center().x-rack.bottle_rect(0).get_center().x>last_width,"five skills restore full recipe and links")
	point_at("OrbHit")
	tick(.3)
	check(rack.tip_title.text=="流焰变方" and rack.tip_body.text.contains("副剂") and rack.tip_body.text.contains(BATTLE.REACTIONS.blend_title("star",battle.recipe.accent)),"hover displays current blend")
	check(rack.tip_body.get_parsed_text().contains("蓄能 20 秒  ·  触发后强化 8 秒") and not rack.tip_body.text.contains("点击查看"),"mixed flask explains both real intervals without action prompts: "+rack.tip_body.get_parsed_text())
	await still("05-流焰变方")
	# Swapping battle instances clears the rack focus. Move off first so the
	# same bottle receives a real mouse_entered event in the next fixture.
	mouse(Vector2(200,325))
	var boosted := BATTLE.new()
	boosted.setup(stage,STOCK)
	boosted.recipe = boosted.cycle.preview(boosted.recipe,1,"tide")
	boosted.elapsed = 17.99
	meter.refresh(hud,boosted,STEP)
	check(rack._warned_beat==-1,"strong cue held until final two seconds")
	boosted.elapsed = 18.0
	meter.refresh(hud,boosted,STEP)
	point_at("OrbHit")
	meter.refresh(hud,boosted,STEP)
	check(rack._warned_beat==boosted.beat and rack.has_node("StrongResonanceCue"),"strong bottle warning and sound share a threshold")
	var borrowed := BATTLE.REACTIONS.blend_title("star",boosted.recipe.extra)
	check(rack.tip.visible and rack.tip_body.text.contains("蒸汽爆开") and rack.tip_body.text.contains("借用") and not borrowed.is_empty() and rack.tip_body.text.contains(borrowed) and rack.tip_body.text.contains("强效"),"boosted tooltip names both ingredients: "+rack.tip_body.text)
	meter.refresh(hud,boosted,.30)
	await process_frame
	meter.refresh(hud,boosted,STEP)
	check(rack.tip.get_rect().end.y < rack.bottle_rect(0).position.y,"borrowed reagent tooltip leaves the skill bar visible: %s"%rack.tip.get_rect())
	await still("05b-强效双星")
	tick()
	mouse(Vector2(200,325))

func enter_field() -> bool:
	var cfg := ConfigFile.new()
	var save_path := "user://hud-proof-%d.cfg" % Time.get_ticks_usec()
	var profile := ProfileStore.new()
	profile.setup(cfg,save_path)
	var stock := {}
	for host in STOCK:
		stock[host] = 1
	cfg.set_value("quality_skills","stock",stock)
	cfg.set_value("tutorial","brew_introduced",true)
	if not check(profile.set_quality_loadout(STOCK) and profile.save_profile(), "five carried skills"):
		return false
	stage = load("res://scenes/levels/greyford_01.tscn").instantiate()
	stage.save_path = save_path
	stage.save = cfg
	stage.field_seed = 813598
	stage.stage_active = false
	change_scene_to_node(stage)
	await scene_changed
	if not check(stage.startup_complete and stage._commit_skill_departure(&"greyford_01",STOCK),"formal field departure transaction"):
		return false
	stage.activate_stage()
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	await physics_frame
	await process_frame
	battle = stage.quality_battle
	return check(battle != null and battle.planned == STOCK, "formal field owns the requested build")

func equip_runes(loadout: Array = LOADOUT) -> bool:
	for i in STOCK.size():
		var host: String = STOCK[i]
		check(not rack.has_node("RuneHit%d_3"%i) and not rack.has_node("RuneHit%d_4"%i), "no stale HUD targets")
		for j in SOCKETS:
			var rune: String = loadout[i][j]
			var key := "%s-%d" % [host,j]
			var kit = battle.runes
			if not check(kit.grant_bag(key,rune) and kit.relocate(kit.receipts[key].uid,host,j), "equip %s %s @%d" % [host,rune,j]):
				return false
			check(rack.has_node("RuneHit%d_%d" % [i,j]), "visible socket target")
			check(rack.get_node("RuneHit%d_%d"%[i,j]).get_rect()==rack.rune_rect(i,j), "HUD hit box matches its drawing")
		check(is_equal_approx(rack.rune_rect(i,1).get_center().x,rack.bottle_rect(i).get_center().x),"centered sockets")
		check(hud._equipped_rune_text(battle.runes,host).contains("符文 3/3"),"full host count on resonance folio")
	check(battle.runes.hosts==STOCK and not battle.runes.slots.has("magic_bolt") and not rack.get_node("BoltHit").visible, "full roster has no extra bolt binding or control")
	return true

func tick(delta := STEP) -> void:
	hud._process(delta)

func check_colors(order: Array) -> void:
	for i in 5:
		var expected: Color = CATALOG.COLORS[CATALOG.family(order[i])]
		var shader_color: Color = rack.get_node("Stream%d" % i).material.get_shader_parameter("source_tint")
		check(rack.segment_color(i).is_equal_approx(expected) and shader_color.is_equal_approx(expected), "segment %d follows the bottle at its left, %s" % [i,order[i]])

func mouse(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	if not pointer_entered and DisplayServer.get_name()=="headless":
		root.notify_mouse_entered()
		pointer_entered = true
	root.push_input(motion,true)

func over(control: Control) -> Vector2:
	var point: Vector2 = control.get_global_transform_with_canvas() * (control.size*0.5)
	mouse(point)
	return point

func click(control: Control) -> void:
	var point := over(control)
	var fallback := DisplayServer.get_name() == "headless" and root.gui_get_hovered_control() != control
	if fallback and control is BaseButton:
		control.pressed.emit()
	else:
		for down in [true,false]:
			var btn := InputEventMouseButton.new()
			btn.position = point
			btn.global_position = point
			btn.button_index = MOUSE_BUTTON_LEFT
			btn.pressed = down
			if fallback:
				control.gui_input.emit(btn)
			else:
				root.push_input(btn,true)
	await process_frame
	tick()

func actions() -> void:
	stage.run_time = 77.0
	stage.kills += 3
	stage.coins += 5
	tick()
	check(hud.get_node("Top/Time").text == "01:17" and hud.get_node("Right/Kills").text == str(stage.kills) and hud.get_node("Right/Coins").text == str(stage.coins), "live counter and timer labels")
	check(hud.get_node("Right/CoinsFrame").highlight > 0.0, "coin increase lights brass")
	check(not meter.footer.has_node("Runes") and not meter.footer.has_node("Bag"), "no obsolete footer controls")
	for action in ["alchemy","skill_bag"]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = true
		hud._unhandled_input(event)
		check(not paused and not stage.skill_alchemy_open() and hud.panel.is_empty(), "retired combat shortcut ignored: "+action)
	point_at("BottleHit0")
	tick(.3)
	check(not paused and rack.tip.is_visible_in_tree() and rack._is_hot(0) and not rack.tip_body.text.contains("点击调整符文"), "hover inspects the skill without prompting or opening a second button")
	await click(rack.get_node("BottleHit0"))
	check(stage.skill_alchemy_open() and paused and not rack.is_visible_in_tree(), "skill click opens the rune editor")
	if stage.skill_alchemy_open():
		check(stage.quality_rune_panel.mode=="build" and stage.quality_rune_panel.preferred==STOCK[0], "skill click focuses the selected host")
		stage.quality_rune_panel.close()
		await process_frame
		tick()
	await click(rack.get_node("OrbHit"))
	check(hud.panel == "resonance" and not rack.is_visible_in_tree() and hud.title.text.contains("流焰变方"), "resonance bottle opens the current reaction")
	await still("06-共鸣详情")
	hud.close_panel()
	await process_frame
	tick()
	check(rack.is_visible_in_tree(), "closing resonance details restores rack")

func rune_paths() -> void:
	for i in 5:
		for j in SOCKETS:
			point_at("BottleHit%d"%i)
			tick(.3)
			var source: Vector2 = rack.bottle_rect(i).get_center()
			var dest: Vector2 = rack.rune_rect(i,j).get_center()
			for step in range(1,13):
				mouse(rack.get_global_transform_with_canvas()*source.lerp(dest,step/12.0))
			check(rack.hovered_slot==i and rack.hovered_rune==j, "pointer reaches rune %d / %d"%[i,j])
		if i==4:
			tick(.2)
			await still("07-第五招符文")
	mouse(Vector2(220,460))
	tick()
	check(not rack.tip.visible and rack.hovered_slot<0,"leaving the tray closes the popover")

func inspect_hover() -> void:
	mouse(Vector2(220,460))
	battle.advance(18.2-battle.elapsed,true)
	tick()
	await still("01-战斗常态")
	var first_beat: int = battle.beat
	for frame in 76:
		match frame:
			7: point_at("BottleHit0")
			32: point_at("RuneHit0_0")
			60: mouse(Vector2(220,460))
		battle.advance(STEP,true)
		# The fixture holds world physics still. Advance each real skill clock
		# at the same rate as the captured HUD and its resonance clock.
		for host in STOCK:
			var runtime = stage.alchemy_system.skills.runtime_for(host)
			runtime.tick(STEP)
		tick()
		if frame == 15:
			check(rack.hovered_slot == 0 and rack.hovered_rune == -1 and rack.tip_title.text.contains("火球") and rack.tip_body.text.replace("\n","").contains(CAPTION.description(STOCK[0])), "real mouse hover shows skill data")
			check(rack._count.text=="符文 3 / 3" and rack._detail.text=="星火 · 基础技能" and not rack._icon.visible,"source and fitted sockets occupy separate fields")
			await still("02-悬停火球")
		if frame == 40:
			check(rack.hovered_rune == 0 and rack.tip_title.text=="速炼 Ⅰ" and rack._effect.text=="冷却时间" and rack._value.text=="−20%" and rack._status.text=="已装 3 / 3", "real mouse hover shows bound rune tier and host sockets")
			check(rack._icon.is_visible_in_tree() and rack._icon.texture!=null and rack._stats.is_visible_in_tree() and rack._is_hot(0,0) and not rack._is_hot(0), "only the hovered socket glows and the tooltip shows its icon and value")
			await still("03-悬停速炼")
		if not folder.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			# Use the visible HUD anchors at the current render size.
			var sx := shot.get_width()/1280.0
			var sy := shot.get_height()/720.0
			var crop := Rect2i(roundi(212*sx),roundi(374*sy),roundi(804*sx),roundi(346*sy))
			check(shot.get_region(crop).save_png(folder.path_join("rack-%03d.png" % frame)) == OK,"captured HUD animation")
	check(battle.beat == first_beat+1 and battle.window_left > 0.0,"recording crosses the production mixed resonance beat")

func point_at(node_name: String) -> void:
	var hit: Control = rack.get_node(node_name)
	over(hit)
	if DisplayServer.get_name()=="headless" and root.gui_get_hovered_control()!=hit:
		hit.mouse_entered.emit()

func catalyst() -> void:
	var expected: float = battle.elapsed + battle.window_left
	battle.advance(battle.window_left,false)
	check(is_zero_approx(battle.window_left) and is_equal_approx(battle.elapsed,expected),"out-of-combat interval finishes the mixed window and charges the next one")
	check(battle.grant_catalyst("crystal"),"obtain crystal catalyst for orange fifth bottle")
	tick()
	await click(rack.get_node("OrbHit"))
	if not check(hud.actions.has_node("InspectCatalyst"),"resonance details expose the held catalyst"):
		return
	await click(hud.actions.get_node("InspectCatalyst"))
	var modal = hud.get_node_or_null("CatalystPreview")
	if not check(is_instance_valid(modal) and paused, "catalyst button opens actual preview"):
		return
	await click(modal.confirm)
	if not check(not paused and not battle.temporary_skill.is_empty(), "confirm releases modal and replaces the skill"):
		return
	var order: Array = battle.slot_order()
	check(order.slice(0,4) == STOCK.slice(0,4) and CATALOG.family(order[4])=="crystal","only fifth bottle changes")
	check_colors(order)
	mouse(Vector2(220,460))
	await still("04-催化换色")
	await click(rack.get_node("BottleHit4"))
	if check(stage.skill_alchemy_open(), "catalyzed skill still opens the editor"):
		check(stage.quality_rune_panel.preferred==STOCK[4], "catalysis edits the original host")
		stage.quality_rune_panel.close()
		await process_frame
		tick()
	battle.advance(battle.PERIOD-battle.elapsed,true)
	battle.advance(battle.window_left,true)
	tick()
	check(battle.slot_order()==STOCK,"expiry restores original fifth reagent")
	check_colors(STOCK)

func still(name_tag: String) -> void:
	if folder.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join(name_tag+".png"))==OK,"captured "+name_tag)
