extends SceneTree

const GATHER := preload("res://scripts/alchemy/quality_gathering.gd")
const STORE := preload("res://scripts/run/profile_store.gd")
var checks := 0
var bad: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		bad.append(label)

func _run() -> void:
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	check(stage.quality_battle != null and stage._build_panel.visible and not stage._panel.visible,"open from actual map")
	stage.set_test_half_health(true)
	stage._process(0.25)
	var dash = stage.get_node("Interface/DashStamina")
	dash._process(0.25)
	check(dash.visible and dash.foot==stage.get_node("Interface/Foot") and is_equal_approx(dash.foot.ratio,0.5),"practice projects the same two gauges and half-life preset")
	stage.set_test_half_health(false)
	var console = stage._build_panel
	console.find_child("PresetTenBolt",true,false).pressed.emit()
	check(stage.quality_battle.runes.ten_bolt_slots and stage.test_basic_attack and console.slot_menu.item_count==10,"ten-bolt practice preset uses the real socket policy")
	console.slot_menu.select(9)
	console._refresh_runes()
	console._select(console.rune_menu,"pierce")
	console._bind()
	check(stage.quality_battle.runes.rank("magic_bolt","pierce")==1 and stage.quality_battle.runes.slots.magic_bolt[9]!="" and console.stock_label.text.contains("10 穿透Ⅰ"),"equip special in tenth socket with two-row summary")
	var hud = load("res://scenes/combat_hud.tscn").instantiate()
	hud.field = stage
	root.add_child(hud)
	hud.open_panel("bag")
	var grid = hud.actions.find_children("*","GridContainer",true,false)[0]
	check(grid.columns==5 and grid.get_child_count()==10 and grid.get_child(9).text.contains("穿透Ⅰ"),"normal combat bag shows all ten cells in two rows")
	hud.close_panel()
	hud.free()
	console.slot_menu.select(0)
	console._refresh_runes()
	var menu_types := []
	for i in console.rune_menu.item_count:
		menu_types.append(console.rune_menu.get_item_metadata(i))
	check("pierce" not in menu_types and "follow" not in menu_types and "gild" in menu_types,"ten-slot list filters duplicates and incompatible runes")
	console._select(console.rune_menu,"quick")
	console._bind()
	console._select(console.picks[0],"sk_soul_needle")
	console.picks[0].item_selected.emit(console.picks[0].selected)
	check(console.slot_menu.item_count==3 and not stage.quality_battle.runes.slots.has("magic_bolt")
		and stage.quality_battle.runes.instances.is_empty() and console.host_menu.item_count==1
		and console.pending_label.text.contains("恢复十孔配置"),"leaving the empty loadout parks all ten bolt sockets, including the first")
	console._select(console.picks[0],"")
	console.picks[0].item_selected.emit(console.picks[0].selected)
	check(stage.quality_battle.runes.ten_bolt_slots and stage.test_basic_attack and console.slot_menu.item_count==10
		and stage.quality_battle.runes.rank("magic_bolt","quick")==1 and stage.quality_battle.runes.rank("magic_bolt","pierce")==1,
		"clearing the last skill restores the full empty-loadout draft without any talent")
	console._preset_ten_bolt()
	check(stage.quality_battle.runes.slots.magic_bolt[9]!="" and stage.quality_battle.runes.rank("magic_bolt","pierce")==1,
		"reopening ten-bolt restores its original tenth socket")
	check(stage.BUILD_PRESETS.size()==24,"all four families have six practice recipes")
	for key in stage.BUILD_PRESETS:
		console._preset(key)
		var state = stage.quality_battle
		check(not state.runes.ten_bolt_slots and console.slot_menu.item_count==3 and state.active.size()==5
			and state.runes.slots.size()==5 and not state.runes.slots.has("magic_bolt")
			and state.runes.slots.values().all(func(row): return row.size()==3),"five-skill preset restores three sockets per skill only")
		check(state.recipe.get("kind","")==key,"preset resolves to "+key)
		state.advance(19.9,true)
		for frame in 380:
			stage._physics_process(1.0/60.0)
		check(state.last.get("kind","") == key,"actual clock triggers "+key)
		check(stage.build_hits > 0,"actual skill hits on "+key)
		await process_frame
	console.tabs.current_tab = 2
	console._preset("star_2111")
	# Direct clock advance does not tick the stage's dummy revival loop.
	# Keep legal targets through both rounds, including all five steam hits.
	for dummy in stage.enemies:
		dummy.hp = 1000.0
		dummy.max_hp = 1000.0
	var strength: OptionButton = console.find_child("ResonanceMode",true,false)
	var accent: OptionButton = console.find_child("ResonanceAccent",true,false)
	check(strength.selected==0 and accent.visible and accent.item_count==4,"arena offers automatic selection and the three legal secondary families")
	strength.select(2)
	console._select(accent,"tide")
	console.charge.pressed.emit()
	var blend = stage.quality_battle
	check(blend.last.get("strong",false) and blend.last.accent=="tide" and blend.last.extra in ["crystal","aether"],"manual strong charge borrows a different ingredient")
	check(console.pending_label.text.contains("蒸汽爆开") and console.status.tooltip_text.contains("借用") and console.charge.disabled,"strong preview describes both ingredients and prevents double release")
	blend.advance(blend.WINDOW,true)
	console._update_status()
	check(not console.charge.disabled and blend.window_left==0.0 and blend.effects.can_release(false),"second round has live targets and the first window has finished")
	strength.select(1)
	console._select(accent,"crystal")
	console.charge.pressed.emit()
	check(blend.beat==2 and not blend.last.get("strong",true) and blend.last.accent=="crystal" and blend.last.extra.is_empty() and console.pending_label.text.contains("熔晶飞散"),"ordinary charge only uses the selected ingredient: "+console.pending_label.text)
	strength.select(0)
	console._preset("star_221")
	check(not accent.visible and console.recipe_details.text.contains("水流鞭带队"),"joint preset identifies the single guiding skill and hides ingredient overrides")
	console._preset("tide_41")
	var trial = stage.quality_battle
	check(console.find_child("MoveSkillEarlier",true,false)==null and not stage.has_method("apply_resonance_order"),"practice has no live reorder command")
	console.tabs.current_tab = 2
	console._select(console.catalyst_kind,"crystal")
	console.grant_bottle.pressed.emit()
	var before: Dictionary = trial.catalyst_preview()
	check(before.get("usable",false) and before.before.kind=="tide_41" and before.after.kind=="tide_311","deterministic typed bottle previews both recipes")
	console.inspect_bottle.pressed.emit()
	var modal = console.get_node_or_null("CatalystPreview")
	check(paused and modal!=null,"real fifth-slot preview pauses the practice battle")
	if modal:
		await _capture_preview()
		var esc := InputEventAction.new()
		esc.action = "ui_cancel"
		esc.pressed = true
		modal._input(esc)
		await process_frame
	check(not paused and trial.catalyst_preview().get("target","")==before.target,"Esc keeps the pre-drawn bottle")
	var first_id: String = trial.active[0]
	var first_runtime = stage.test_skills().runtime_for(first_id)
	first_runtime.cooldown_left = 1.75
	console.inspect_bottle.pressed.emit()
	modal = console.get_node_or_null("CatalystPreview")
	if modal:
		modal.confirm.pressed.emit()
		await process_frame
	check(not paused and trial.active[4]==before.target and trial.planned==stage.BUILD_PRESETS.tide_41,"real use temporarily replaces slot five")
	check(trial.catalyst.is_empty() and is_same(first_runtime,stage.test_skills().runtime_for(first_id)) and is_equal_approx(first_runtime.cooldown_left,1.75),"bottle used once and other slots keep their runtime")
	console.charge.pressed.emit()
	check(trial.last.get("kind","")=="tide_311" and trial.window_left>0,"practice release enters the regular eight-second window")
	trial.advance(trial.WINDOW,true)
	console._update_status()
	check(trial.active==trial.planned and trial.temporary_skill.is_empty() and console.status.text.contains(trial.recipe.label),"original fifth skill and recipe return when resonance ends")
	var picked: Array = ["sk_soul_needle","sk_dual_chamber_needle","sk_pulse_bandage","sk_siphon_tube","sk_calcite_anvil"]
	check(stage.configure_quality_test(picked,[{"host":"sk_soul_needle","rune":"pierce","level":3,"slot":2}]),"accept matching pierce rune in third socket")
	check(stage.quality_battle.runes.rank("sk_soul_needle","pierce")==3,"actual scoped rune III")
	var retained = stage.quality_battle
	for id in ["sk_soul_needle","magic_bolt"]:
		for index in ([10,11] if id=="magic_bolt" else [3,4]):
			var invalid := [{"host":id,"rune":"pierce","level":3,"slot":index}]
			check(not stage.configure_quality_test(picked,invalid) and is_same(retained,stage.quality_battle),
				"reject invalid slot %d without changing the stage" % (index+1))
			check(not stage.configure_rune_trial(id,invalid,true,"boss",false,false) and is_same(retained,stage.quality_battle),
				"bare comparisons cannot bypass capacity")
	check(not stage.configure_quality_test(picked,[],1,true) and is_same(retained,stage.quality_battle),
		"ten-bolt preset requires an empty skill loadout")
	for index in [0,1,2,9]:
		var bolt := [{"host":"magic_bolt","rune":"quick","level":1,"slot":index}]
		check(not stage.configure_quality_test(picked,bolt) and is_same(retained,stage.quality_battle),
			"a normal build cannot bind a rune to its basic attack")
	var full := []
	for id in picked:
		for index in 3:
			full.append({"host":id, "rune":["split","quick","film"][index], "level":1, "slot":index})
	check(stage.configure_quality_test(picked,full) and stage.quality_battle.runes.instances.size()==15,
		"each of five skills has its own three slots")
	full.append({"host":"sk_soul_needle","rune":"pierce","level":1,"slot":3})
	retained = stage.quality_battle
	check(not stage.configure_quality_test(picked,full) and is_same(retained,stage.quality_battle),
		"reject an entire overfull loadout instead of truncating it")
	check(not stage.configure_quality_test(picked,[{"host":"sk_soul_needle","rune":"follow","level":1,"slot":1}]),"reject incompatible rune")
	check(stage.configure_quality_test(picked,[],1) and stage.quality_battle.active==picked,"all five equipped from level one")
	check(stage.configure_quality_test(picked,[],4) and stage.quality_battle.active==picked,"actor level never limits the build")
	var d: Dictionary = stage.enemies[0]
	d.hp = 5
	check(stage.damage_enemy(d,1000) == 5 and d.hp == 0 and stage.build_dummy_kills == 1,"overkill sees actual five HP")
	stage._physics_process(.6)
	check(stage.enemies.has(d) and d.hp > 0 and stage.build_dummy_kills == 1,"revive keeps totals")
	stage.practice_hurt()
	check(stage.hp < stage.MAX_HP,"player takes test damage")
	stage.close_quality_test()
	check(stage.quality_battle == null and not stage.test_skills().quality_mode and stage._panel.visible,"legacy mode restored")
	stage.apply_family_preset(stage.SKILLS.ATTRIBUTE_STARFIRE)
	check(stage.family_preset == stage.SKILLS.ATTRIBUTE_STARFIRE,"legacy trait demonstration")
	# Use the same stage machinery but an isolated profile/ledger to verify real pickups.
	stage.profile_store = STORE.new()
	stage.profile_store.setup(ConfigFile.new())
	check(stage.profile_store.set_tracked_quality_material("slag"), "retired slag exchange is covered by targeted gathering")
	stage.level_id = "greyford_01"
	stage.combat = true
	var g := GATHER.new()
	stage.add_child(g)
	g.setup(stage)
	g._physics_process(.016)
	check(g.sites[0].has("position"),"reachable first landmark")
	stage.player.position = g.sites[0].position
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	var before_drops: int = stage.material_drops.size()
	g._input(press)
	g._input(press)
	check(stage.material_drops.size() == before_drops+1 and g.sites[0].harvested,"landmark generates exactly one physical pickup")
	for i in 31:
		g.defeated({"boss":false},stage.player.position)
	g.defeated({"boss":false,"summoned":true},stage.player.position)
	check(g.eligible_kills == 30 and g.paid == 2 and stage.material_drops.size() == before_drops+3,"two tracked pickups only")
	check(stage.material_drops.filter(func(drop): return drop.material_id == "slag" and str(drop.get("quality_source", "")).begins_with("kill_")).size() == 2, "kills 12 and 30 provide two real slag pickups")
	var state := g.snapshot()
	g.free()
	g = GATHER.new()
	stage.add_child(g)
	g.setup(stage,state)
	check(g.paid == 2 and g.sites[0].harvested and g.target == "slag","tracking and sites survive restore")
	stage.free()
	print("QUALITY_TEST_ARENA checks=%d failures=%d" % [checks,bad.size()])
	quit(0 if bad.is_empty() else 1)

func _capture_preview() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-png="):
			if DisplayServer.get_name()=="headless":
				check(false,"proof PNG needs the rendering display")
				return
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var target: String = arg.trim_prefix("--proof-png=")
			check(root.get_texture().get_image().save_png(target)==OK,"save catalyst preview proof")
			return
