extends SceneTree

const STEP := 1.0 / 60.0
const FX := "quality_rune_fx"
const NEEDLE := "sk_soul_needle"
var failures := 0
var checks := 0
var shots := ""
var stage

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("RUNE_SCENE_FAIL ", label)
	return ok

func visual(event: String) -> Node:
	var parent: Node = stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects
	for effect in parent.get_children():
		if effect.get_meta("skill_id","") != FX or effect.is_queued_for_deletion():
			continue
		if effect.art.event_name == event and not effect.art.state.get("finished",false):
			return effect
	return null

func step_until(event: String, limit := 180) -> Node:
	for frame in limit:
		stage.advance_combat_skills(STEP, false)
		var fx := visual(event)
		if fx:
			return fx
	return null

func inspect_fx(event: String, fx: Node) -> void:
	if not check(is_instance_valid(fx), event + " reached the current scene"):
		return
	fx.art.render(0.06)
	check(fx.art.sprites.any(func(s): return s.visible and s.texture != null and s.region_rect.has_area()), event + " drew PixelFX frames")

func capture(label: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(shots.path_join(label+".png")) == OK, label + " screenshot")

func configure(host: String, rune: String, slot: int) -> bool:
	return check(stage.configure_quality_test([host],[{"host":host,"rune":rune,"level":1,"slot":slot}]), host + " equips " + rune)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			shots = arg.trim_prefix("--capture-dir=")
	if not shots.is_empty() and DisplayServer.get_name() == "headless":
		quit(2)
		return
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._build_panel.hide()
	stage._panel.hide()
	if configure(NEEDLE,"link",0):
		var cord := step_until("link")
		inspect_fx("link",cord)
		var pulse := step_until("link_hit")
		inspect_fx("link_hit",pulse)
		if cord and pulse:
			check(stage.enemies.filter(func(e): return e.hp < e.max_hp).size() >= 2,"two practice targets lost health")
			var receiver: Node2D = pulse.art.state.target_body
			var old_at := receiver.position
			receiver.position += Vector2(20,8)
			cord.art.render(0.01)
			pulse.art.render(0.01)
			check(pulse.art.aim == receiver.position and receiver.position in [cord.art.aim,cord.art.source],
					"the strand and traveling pulse track the moving recipient together")
			receiver.position = old_at
			await capture("arena-link")
	for host in ["sk_roasting_sieve","sk_carbon_paper","sk_wash_bottle","sk_iceland_prism"]:
		if configure(host,"focus",1):
			var cast := step_until("focus")
			inspect_fx(host + " focus",cast)
			if host == "sk_roasting_sieve":
				await capture("arena-focus")
			inspect_fx(host + " focus impact",step_until("focus_hit"))
			check(stage.enemies.filter(func(e): return e.hp < e.max_hp).size() == 1,host + " damaged only the focused target")
	if configure("sk_copper_stamp","trap",1):
		var mine := step_until("trap")
		inspect_fx("trap",mine)
		var planted_at: Vector2 = stage.player.position
		stage.player.position = planted_at + Vector2(38,0)
		await capture("arena-trap")
		stage.player.position = planted_at
		for i in 180:
			stage._physics_process(STEP)
			if visual("trap_fire"):
				break
		inspect_fx("trap trigger",visual("trap_fire"))
		check(visual("trap") == null,"triggered trap no longer armed")
	for aura in ["film","slowfield"]:
		if configure(NEEDLE,aura,0):
			var effect := step_until(aura)
			inspect_fx(aura,effect)
			if effect:
				var before: Vector2 = stage.player.position
				stage.player.position = before + Vector2(35,-10)
				check(effect.art.state.source_body.position == stage.player.position, aura + " follows its bearer")
				await capture("arena-" + aura)
	stage.close_quality_test()
	check(visual("link") == null and visual("trap") == null,"switching to legacy clears active rune art")
	await _field()
	print("RUNE_SCENE checks=%d failures=%d display=%s" % [checks,failures,DisplayServer.get_name()])
	quit(1 if failures else 0)

func _field() -> void:
	var profile := ProfileStore.new()
	var file := ConfigFile.new()
	var path := "user://rune-visual-%d.cfg" % Time.get_ticks_usec()
	profile.setup(file,path)
	file.set_value("quality_skills","stock",{NEEDLE:1})
	file.set_value("tutorial","brew_introduced",true)
	if not check(profile.set_quality_loadout([NEEDLE]),"prepare a real skill in the village"):
		return
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	village.save_path = path
	change_scene_to_node(village)
	await scene_changed
	village.on_entry_confirmed(&"greyford_01",[])
	stage = current_scene
	if not check(stage != village and stage.quality_battle != null,"village enters Greyford outskirts"):
		return
	if not check(stage.quality_battle.active == [NEEDLE],"the field loaded the prepared skill"):
		return
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var runes = stage.quality_battle.runes
	var uid := str(runes.next_item)
	runes.next_item += 1
	runes.instances[uid] = {"rune":"link","level":1}
	check(runes.relocate(uid,NEEDLE,0),"bind link through the field's inventory")
	var row = stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME)
	var at: Vector2 = stage.player.position
	stage.add_enemy_at(row,at+Vector2(64,-29),5.0)
	stage.add_enemy_at(row,at+Vector2(-75,35),5.0)
	inspect_fx("field link",step_until("link"))
	inspect_fx("field transfer",step_until("link_hit"))
	await capture("field-link")
