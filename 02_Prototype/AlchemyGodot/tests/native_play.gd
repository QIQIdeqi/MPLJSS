extends SceneTree

# Run through tools/native_play.py. Never write to a player's profile.
const STAGE := "res://scenes/skill_test_stage.tscn"
const MENU := "res://scenes/menu.tscn"
var out := OS.get_environment("ALCHEMY_TEST_OUT")
var skill := OS.get_environment("ALCHEMY_TEST_SKILL")
var distance := int(OS.get_environment("ALCHEMY_TEST_DISTANCE"))
var visual := DisplayServer.get_name() != "headless"
var stage
var checks := []
var samples := []
var shots := []
var actions := []
var started := Time.get_ticks_msec()
var tick := 0
var laps := int(OS.get_environment("ALCHEMY_TEST_LAPS"))
var hud: Label
var task := "准备移动"
var recording := false
var failure := ""

func _initialize() -> void:
	var base := out.replace("\\", "/").simplify_path()
	var user := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if not base.is_absolute_path() or not user.begins_with(base + "/profile/") or not FileAccess.file_exists(base + "/running"):
		printerr("No isolated profile. Use tools/native_play.py")
		quit(2)
		return
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	checks.append({"ok":ok, "name":label})
	print("PASS " if ok else "FAIL ",label)
	if not ok and failure.is_empty():
		failure = label
	return ok

func _scene(path: String) -> bool:
	for i in 240:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path:
			await process_frame
			return true
	return false

func _shot(label: String) -> void:
	if visual:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if _check(not image.is_empty() and image.save_png(out.path_join(label + ".png")) == OK, "截图 " + label):
			shots.append(label + ".png")

func _click(button: Button) -> void:
	var pos := button.get_global_transform_with_canvas() * (button.size / 2.0)
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e,true)
	actions.append({"op":"click", "node":"Actions/SkillTest", "x":pos.x, "y":pos.y})

func _make_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 120
	root.add_child(layer)
	hud = Label.new()
	layer.add_child(hud)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.position = Vector2(480,14)
	hud.add_theme_font_size_override("font_size",18)
	hud.add_theme_color_override("font_color", Color("f3fbef"))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("132431e8")
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(12)
	hud.add_theme_stylebox_override("normal",bg)
	hud.text = "自动试玩    /    正在打开技能测试场"


func _sample() -> void:
	if not recording:
		return
	if visual:
		hud.text = "自动试玩   /   %s     坐标 %d, %d     施法 %d     命中 %d     伤害 %.1f" % [
			task, stage.player.position.x, stage.player.position.y, stage.build_casts.get(skill,0),
			stage.build_hits, stage.build_damage]
	var pos: Vector2 = stage.player.position
	samples.append({"tick":tick,"engine_frame":Engine.get_physics_frames(),"ms":Time.get_ticks_msec()-started,
		"x":pos.x,"y":pos.y,"hp":stage.hp,"enemies":stage.enemies.size(),
		"casts":stage.build_casts.get(skill,0),"hits":stage.build_hits,"damage":stage.build_damage,
		"left":Input.is_action_pressed("move_left"),"right":Input.is_action_pressed("move_right")})
	tick += 1

func _move(action: String, target: float, sign_x: int) -> bool:
	var first := tick
	var from_x: float = stage.player.position.x
	task = "向右移动" if sign_x > 0 else "返回起点"
	Input.action_press(action)
	for frame in 120:
		await physics_frame
		if (stage.player.position.x-target)*sign_x >= -1.0:
			break
	Input.action_release(action)
	var end_x: float = stage.player.position.x
	# A teleport to the same endpoint must not count as walking.
	var moving_frames := 0
	for i in range(first+1,tick):
		var dx := float(samples[i].x)-float(samples[i-1].x)
		if dx*sign_x > 0.01:
			moving_frames += 1
		if absf(dx)>8.0:
			return false
	actions.append({"op":action,"from":from_x,"to":end_x,"target":target,"ticks":tick-first})
	return moving_frames>=5 and absf(end_x-target)<=6.0 and (end_x-from_x)*sign_x>distance*0.75

func _run() -> void:
	if not _check(change_scene_to_file(MENU)==OK and await _scene(MENU),"载入游戏主菜单"):
		_finish()
		return
	var button := current_scene.get_node_or_null("Actions/SkillTest") as Button
	if not _check(button!=null and button.is_visible_in_tree() and not button.disabled,"技能测试场入口可用"):
		_finish()
		return
	if visual:
		_make_hud()
		await create_timer(0.8).timeout
	await _shot("01-menu")
	_click(button)
	if not _check(await _scene(STAGE),"点击菜单后进入技能测试场"):
		_finish()
		return
	stage=current_scene
	if not _check(stage.startup_complete and stage.profile_path().is_empty() and stage.profile_store==null and stage.run_manager==null,"测试场就绪且未连接战役存档"):
		_finish()
		return
	# Fixture only. Let the live skill manager aim, cast and deal damage.
	if not _check(stage.configure_quality_test([skill],[]),"装入初始技能 "+skill):
		_finish()
		return
	stage.test_basic_attack = false
	if not _check(not stage.test_basic_attack and stage.quality_battle.active==[skill] and not stage.enemies.is_empty(),"单技能、无普攻、有靶子"):
		_finish()
		return
	var folded: bool = stage._build_panel.scroll.visible
	if folded:
		for down in [true,false]:
			var event := InputEventKey.new()
			event.keycode=KEY_TAB
			event.pressed=down
			root.push_input(event,true)
		actions.append({"op":"Tab"})
	_check(not stage._build_panel.scroll.visible,"测试面板已收起")
	recording = true
	physics_frame.connect(_sample)
	await physics_frame
	var start: Vector2=stage.player.position
	await _shot("02-arena")
	for lap in laps:
		if not _check(await _move("move_right",start.x+distance,1),"第 %d 轮向右移动至目标" % (lap+1)):
			break
		if lap==0:
			await _shot("03-right")
		if not _check(await _move("move_left",start.x,-1),"第 %d 轮返回起点" % (lap+1)):
			break
	task = "停止移动，检查伤害"
	for i in 300:
		await physics_frame
		if i>=(90 if visual else 30) and stage.build_hits>0 and stage.build_damage>0 and stage.build_casts.get(skill,0)>0:
			break
	_check(samples.size()==samples[-1].engine_frame-samples[0].engine_frame+1,"连续记录物理帧")
	_check(stage.player.position.distance_to(start)<7.0 and stage.player.velocity.length()<1.0,"松键后停在起点附近")
	_check(stage.build_casts.get(skill,0)>0,"技能管理器触发施法")
	_check(stage.build_hits>0 and stage.build_damage>0,"靶子受到有效伤害")
	_check(stage.hp>0 and not stage.player.dead,"角色存活")
	recording = false
	physics_frame.disconnect(_sample)
	await _shot("04-combat")
	if visual:
		hud.text = "自动试玩   /   已结束，正在生成报告"
	stage.return_to_menu()
	_check(await _scene(MENU),"返回主菜单")
	if visual:
		await create_timer(1.5).timeout
	_finish()

func _finish() -> void:
	for action in ["move_left","move_right"]:
		Input.action_release(action)
	var report := {"passed":failure.is_empty(),"failure":failure,"checks":checks,"actions":actions,
		"shots":shots,"game":ProjectSettings.get_setting("application/config/version"),
		"engine":Engine.get_version_info().string,"skill":skill,"physics_hz":Engine.physics_ticks_per_second,
		"elapsed_ms":Time.get_ticks_msec()-started,"samples":samples}
	var file := FileAccess.open(out.path_join("result.json"),FileAccess.WRITE)
	if file==null:
		quit(2)
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	quit(0 if failure.is_empty() else 1)
