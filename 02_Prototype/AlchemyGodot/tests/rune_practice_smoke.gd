extends SceneTree

const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
var logger := LOG.new()
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
var failures := PackedStringArray()
var checks := 0
var stage
var panel
var practice

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _click(key: String) -> void:
	var control: Button = panel.find_child(key,true,false)
	check(control.is_visible_in_tree() and not control.disabled,key+" accessible")
	control.pressed.emit()

func _select(menu: OptionButton, value: String) -> void:
	for i in menu.item_count:
		if menu.get_item_metadata(i) == value:
			menu.get_popup().index_pressed.emit(i)
			return
	check(false,"missing "+value)

func _rank(rune: String) -> int:
	return stage.quality_battle.runes.rank(practice.host,rune)

func _capacity(count: int) -> bool:
	return practice.socket_grid.columns == mini(count, 5) \
		and practice.sockets.filter(func(button): return button.is_visible_in_tree()).size() == count \
		and practice.socket_status.text.contains("/%d 孔" % count) \
		and stage.quality_battle.runes.slots[practice.host].size() == count

func _run() -> void:
	OS.add_logger(logger)
	stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	panel = stage._build_panel
	practice = panel.practice
	_select(panel.picks[0],"sk_soul_needle")
	_select(panel.picks[1],"sk_blast_flask")
	var count: int = stage.test_dummy_count
	var original: Array = panel.roster.duplicate()
	_click("InspectSlot1")
	check(practice.active and practice.host=="sk_soul_needle" and stage.quality_battle.active==["sk_soul_needle"],"trial isolates selected slot")
	check(practice.host_menu.item_count==201,"all hosts")
	check(_capacity(3) and practice.socket_status.text.contains("0/3"),"single row of three empty sockets")
	_click("TrialRune_pierce")
	_click("TrialRune_bounce")
	check(_rank("pierce")==1 and _rank("bounce")==1 and practice.detail.text.contains("穿透"),"real linked pair")
	_click("TrialRune_burst")
	_click("TrialSocket3")
	check(_rank("burst")==2 and practice.socket_status.text.contains("3/3"),"third socket can be raised")
	var full = stage.quality_battle
	_click("TrialRune_split")
	check(is_same(full,stage.quality_battle) and _rank("split")==0 and panel.pending_label.text.contains("孔已满"),
		"fourth rune displays a reason and does not restart or displace the three selected runes")
	var routes_before: Array = practice.routes.duplicate(true)
	practice.routes[0] = ["pierce","bounce","burst","split"]
	practice._load_route(0)
	check(is_same(full,stage.quality_battle) and _rank("burst")==2 and panel.pending_label.text.contains("不适用"),
		"invalid preset never silently truncates to three")
	practice.routes = routes_before
	_click("TrialRune_burst")
	_click("TrialRune_burst")
	check(_rank("burst")==1 and stage.quality_battle.runes.slots[practice.host][2]!="","reusing the newly opened third socket")
	_click("TrialSocket1")
	check(_rank("pierce")==2,"raise level")
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	practice.sockets[0].gui_input.emit(event)
	check(_rank("pierce")==1,"lower level")
	_select(practice.fixture,"group")
	for i in 40:
		stage._physics_process(1.0/60.0)
	check(stage.build_hits > 0 and stage.trial_breakdown().contains("01　"),"real damage readout")
	await process_frame
	await process_frame
	panel._update_status()
	# Compare in the same logical canvas, including when a headless renderer has a 64px window.
	check(panel.panel.get_global_rect().end.x < panel.size.x*0.5,"console stays clear of targets: %s / %s" % [panel.panel.get_global_rect(),panel.size])
	check(practice.get_global_rect().end.y <= panel.scroll.get_global_rect().end.y+2,"quick choices fit")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path := arg.trim_prefix("--capture-dir=").path_join("rune-practice.png")
			check(root.get_texture().get_image().save_png(path)==OK,"capture")
	_click("TrialAll3")
	check(_rank("pierce")==3 and _rank("bounce")==3 and _rank("burst")==3,"one click selects maximum tier")
	_click("TrialAll1")
	check(_rank("pierce")==1 and _rank("bounce")==1,"return to tier one")
	_click("TrialCompare")
	check(practice.bare and _rank("pierce")==0 and _rank("burst")==0 and practice.socket_status.text.contains("未启用 3/3") and stage.enemies.size()==5,"bare comparison")
	panel.apply_draft()
	check(practice.bare and stage.build_hits==0 and _rank("pierce")==0,"F5 replays same setup")
	_click("TrialCompare")
	check(not practice.bare and _rank("pierce")==1 and _rank("bounce")==1 and _rank("burst")==1,"restore runes")
	_select(practice.fixture,"boss")
	check(stage.enemies.size()==1 and stage.enemies[0].boss and stage.critical_chance()==0.0,"isolated boss")
	_click("TrialRune_pierce")
	check(_rank("pierce")==0 and _rank("bounce")==1,"remove one")
	_click("TrialClear")
	check(_rank("bounce")==0,"remove all on current host")
	_click("TrialRune_crit_chance")
	_click("TrialRune_crit_damage")
	_click("TrialAll3")
	check(stage.trial_summary().contains("60% · 爆伤300%"),"tier 3 local stats")
	practice.force_crit.set_pressed_no_signal(true)
	_click("TrialCritical")
	for i in 70:
		stage._physics_process(1.0/60.0)
	panel._update_status()
	await process_frame
	check(stage.trial_summary().contains("!") and stage.trial_summary().contains("100% · 爆伤300%"),"forced crit damage preview")
	check(panel.panel.get_global_rect().end.x < panel.size.x*0.5,"crit trial fits")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path := arg.trim_prefix("--capture-dir=").path_join("rune-crit-preview.png")
			check(root.get_texture().get_image().save_png(path)==OK,"capture crit")
	practice.force_crit.set_pressed_no_signal(false)
	_click("TrialCritical")
	_click("TrialClear")
	check(stage.critical_chance()==0.0,"trial resets")
	_select(practice.fixture,"weak")
	check(stage.enemies.size()==6 and stage.enemies[0].hp==1.0,"low-health setup")
	_select(practice.fixture,"auto")
	for i in practice.host_menu.item_count:
		var host: String = practice.host_menu.get_item_metadata(i)
		_select(practice.host_menu,host)
		check(practice.host==host and stage.test_basic_attack==(host in ["magic_bolt","sk_bubble_v9"]),"select "+host)
		if host=="sk_corrosive_flask_v9":
			var splashed := false
			for tick in 72:
				stage._physics_process(1./60.)
				for area in stage.test_skills().active:
					if area.has("splash_at"): splashed = true
			check(splashed and not stage.test_basic_attack,"exit fixture triggers splash without a basic attack")
		check(_capacity(10 if host=="magic_bolt" else 3),"practice capacity "+host)
		for rune in practice.choices:
			check(practice.choices[rune].visible == RUNES.supports(host,rune),"filter "+host+" "+rune)
		var routes := RUNES.recommendations(host)
		for j in 2:
			check(routes[j].size() <= 3 and practice._valid_route(j),"legal preset %s %d" % [host,j])
			_click("TrialRoute%d" % (j+1))
			check(_rank(routes[j][0])==1 and _rank(routes[j][1])==1 and practice._bindings().size()==2,"route %s %d" % [host,j])
		await process_frame
	_select(practice.host_menu,"sk_soul_needle")
	_click("TrialRoute1")
	_click("TrialCompare")
	panel.tabs.current_tab = 0
	check(stage.quality_battle.active==original and stage.test_dummy_count==count and _rank("pierce")==1
		and not stage.quality_battle.runes.slots.has("magic_bolt"),"restore group and trial edits without the standalone bolt runes")
	_click("InspectSlot2")
	_click("SwitchRuneEditor")
	check(panel.manual.visible and stage.quality_battle.active==original and panel._value(panel.host_menu)=="sk_blast_flask","manual group editor")
	_click("PresetTenBolt")
	_click("SwitchRuneEditor")
	check(stage.quality_battle.runes.ten_bolt_slots and _capacity(10) and practice.sockets[9].visible,"ten-slot preset support")
	_select(practice.host_menu,"sk_soul_needle")
	check(_capacity(3) and not stage.quality_battle.runes.ten_bolt_slots,"single skill never borrows empty-loadout sockets")
	_select(practice.host_menu,"magic_bolt")
	check(_capacity(10),"return to the ten-bolt trial")
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	check(logger.errors==0,"no engine errors while switching fixtures")
	print("RUNE_PRACTICE checks=",checks," failed=",failures.size()," engine_errors=",logger.errors)
	quit(0 if failures.is_empty() else 1)
