extends SceneTree
## Native start, pathfinding with the actual foot shape, real movement, F and pointer input.
## Run with --headless --fixed-fps 60 --script res://tests/greyford_riverside_smoke.gd -- --migration-test
## No save fixture, direct hand placement or battle shortcuts.

const PLAN := preload("res://scripts/hd2d/village/riverside_layout.gd")
const KEYS := preload("res://scripts/settings/controls.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")


class Bindings extends Node:
	func read_value(_section: String, _key: String, _fallback: Variant) -> Variant:
		return {"interact": KEY_X}


var town
var rig
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func verify(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		push_error("RIVERSIDE " + label)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func tap(key: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event, true)


func click(object: Control) -> void:
	var center := object.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	root.push_input(motion, true)
	for down in [true,false]:
		var button := InputEventMouseButton.new()
		button.position = center
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		root.push_input(button, true)


func move(dir: Vector2) -> void:
	for action in ["move_left","move_right","move_up","move_down"]:
		Input.action_release(action)
	if absf(dir.x) > .05:
		Input.action_press("move_right" if dir.x>0 else "move_left",absf(dir.x))
	if absf(dir.y) > .05:
		Input.action_press("move_down" if dir.y>0 else "move_up",absf(dir.y))


func spot(x: float, z: float) -> Vector2:
	return town.village_layout.to_pixel(Vector3(x,0,z))


func clear_at(p: Vector2) -> bool:
	var space: PhysicsDirectSpaceState2D = town.get_world_2d().direct_space_state
	return space.intersect_shape(town._combo_feet_query(p),1).is_empty()


func route(goal: Vector2, tolerance: float) -> Array[Vector2]:
	var start: Vector2 = town.player.position
	var queue: Array[Vector2] = [start]
	var back := {start:start}
	var result: Array[Vector2] = []
	for i in 42000:
		if i >= queue.size():
			break
		var p := queue[i]
		if p.distance_to(goal) <= tolerance:
			while p != start:
				result.push_front(p)
				p = back[p]
			break
		for direction: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			var next := p+direction*12.0
			if not back.has(next) and clear_at(next) and clear_at(p.lerp(next,0.5)):
				back[next] = p
				queue.append(next)
	return result


func walk(label: String, goal: Vector2, tolerance := 13.0) -> void:
	var steps := route(goal,tolerance-3.0)
	var index := 0
	var previous: Vector2 = town.player.position
	var stuck := 0
	for tick in 1400:
		var here: Vector2 = town.player.position
		while index < steps.size() and here.distance_to(steps[index]) < 4:
			index += 1
		if here.distance_to(goal) < tolerance or index >= steps.size():
			break
		stuck = stuck+1 if previous.distance_to(here)<0.05 else 0
		if stuck > 6:
			break
		previous = here
		move(here.direction_to(steps[index]))
		await physics_frame
	move(Vector2.ZERO)
	await frames(14)
	verify(town.player.position.distance_to(goal)<tolerance, "%s · %s → %s" % [
		label,town.player.position.round(), goal.round()])


func check_density() -> void:
	var dress = rig.scenery.riverside_art
	var counts: Array[int] = []
	for preset: Dictionary in QUALITY.PRESETS.values():
		QUALITY.set_profile(preset)
		await frames(3)
		var visible := 0
		for group: MultiMesh in dress._leaves:
			visible += group.visible_instance_count
		counts.append(visible)
	verify(counts[2] > counts[1] and counts[1] > counts[0] and counts[0] > 0,
		"Ambient detail follows each quality tier · %s" % str(counts))
	verify(rig.scenery.riverside.targets.size() == 3, "Scenery budget keeps all dummies")


func check_coverage() -> void:
	var signs := 0
	var shadows := 0
	var district: Node3D = rig.scenery.riverside.district
	for group in rig.scenery.projected_scenery.mesh_groups:
		if group.anchor.get_parent() != district:
			continue
		var id: String = group.anchor.get_meta(&"design")
		var model := group.anchor.get_node(NodePath(id)) as MeshInstance3D
		var sign := model.get_node_or_null("Inscription") as Label3D
		var shell := model.get_node_or_null("Silhouette") as MeshInstance3D
		if not sign and not shell:
			continue
		var fade = group.group_fade
		var previous := float(fade.coverage)
		fade.update(true, 0.0, true)
		if sign and is_equal_approx(sign.modulate.a, fade.occluded_coverage) \
				and is_equal_approx(sign.outline_modulate.a, fade.occluded_coverage):
			signs += 1
		if shell and shell.visible and shell.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
				and model.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadows += 1
		fade.update(false, 0.0, true)
		if sign:
			verify(is_equal_approx(sign.modulate.a, 1.0) and is_equal_approx(sign.outline_modulate.a, 1.0),
				id + " recovers both ink and outline")
		if previous < 1.0:
			fade.update(true, 0.0, true)
	verify(signs == 2, "Both inscriptions fade with their physical signs")
	verify(shadows > 0 and shadows == rig.scenery.riverside.pieces.filter(
		func(piece): return piece.get_node(NodePath(piece.get_meta(&"design"))).has_node("Silhouette")
	).size(), "All simplified shadow casters stay solid during occlusion")


func check_rebinding() -> void:
	var bindings := Bindings.new()
	root.add_child(bindings)
	KEYS.apply(bindings)
	await frames(3)
	verify(town.town_prompt.key_view.text == "X", "Live prompt displays rebound key")
	tap(KEY_F)
	await frames(3)
	verify(town.practice_yard.stage == null, "Old key is inactive")
	tap(KEY_X)
	await frames(12)
	verify(town.practice_yard.stage != null, "Rebound key starts practice")
	tap(KEY_X)
	await frames(3)
	verify(town.practice_yard.stage == null, "Rebound key stops practice")
	KEYS.apply(root.get_node("GameSettings"))
	bindings.queue_free()


func run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu.get_node("Actions/Start").pressed.emit()
	await process_frame
	menu.prologue.get_node("QuickSkip").pressed.emit()
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	var end := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < end:
		if is_instance_valid(current_scene) and current_scene != menu:
			break
		# In fixed-fps headless runs a frame counter can outrun the loader thread.
		OS.delay_msec(2)
		await process_frame
	town = current_scene
	if not is_instance_valid(town) or town.scene_file_path != "res://scenes/levels/village_greyford.tscn":
		push_error("Menu did not reach the village")
		quit(1)
		return
	rig = town.village_view.world_view
	await frames(28)
	await check_density()
	check_coverage()
	# The dock and the new belvedere are reached from different banks.
	await walk("Pier approach",spot(-3.04,1.28))
	await walk("West side of the fishing hut",spot(-3.59,2.89))
	await walk("Front edge between the two old posts",spot(-2.93,3.17))
	verify(is_equal_approx(town.village_layout.world_at(town.player.position).y,0.16),"Fishing deck remains at its original elevation")
	await walk("Return along the narrow west passage",spot(-3.48,1.74))
	await walk("West bridge entrance",spot(-7.42,-0.67))
	await walk("Mill bank",spot(-9.64,2.31))
	await walk("Orchard lookout from the east",spot(-12.04,2.22))
	verify(is_equal_approx(town.village_layout.world_at(town.player.position).y, PLAN.DECK_Y), "Feet on top of timber")
	verify(rig.dry_surface_at(Vector2(-12.04,2.22)) == &"wood", "Deck footsteps use timber")
	verify(not is_finite(rig.scenery.grass_surface.height_at(Vector2(-12.04,2.22))),"No grass through the deck")
	verify(not clear_at(spot(-12.10,1.60)) and not clear_at(spot(-13.39,2.3)), "Water rail and bench have solid footprints")
	verify(not clear_at(spot(-13.86,-1.1)) and not clear_at(spot(-11.70,0.49)), "Rock ledge and open water are blocked")
	verify(town.town_candidate.is_empty(), "Lookout adds no pretend action")
	var water: AudioStreamPlayer = rig.scenery.riverside_art.spring.cascade
	verify(water.bus == &"SFX" and water.volume_linear > 0.07 and water.volume_linear <= 0.15,
		"Cascade within earshot at the landing · %.2f dB" % water.volume_db)
	var shore_volume := water.volume_db
	tap(KEY_V)
	await frames(33)
	verify(is_equal_approx(shore_volume, water.volume_db), "Overview camera keeps the same listener")
	tap(KEY_V)
	await frames(34)
	await walk("Leave from the south",spot(-12.02,3.55))
	await walk("Orchard lane",spot(-9.60,5.32))
	await walk("Hay beside the cottage fence",spot(-8.78,5.13))
	await walk("South of original five rows",spot(-5.18,5.44))
	verify(town.town_candidate.is_empty(),"Farm scarecrow remains passive")
	await walk("Passage between the hay and stone trough",spot(-3.41,5.69))
	await walk("South bridge",spot(0.15,4.05))
	await walk("Well",spot(2.14,3.40))
	verify(not water.playing and water.volume_db < -75.0, "No waterfall leaking onto the square")
	await walk("Smith",spot(10.65,0.65))
	await walk("Yard entrance",spot(11.98,0.17))
	verify(town.town_candidate.is_empty(), "No firing prompt outside existing bolt reach")
	await walk("Firing line",spot(11.98,-1.11))
	verify(town.town_prompt.visible and town.town_prompt.action_text == "练习魔法弹","Prompt at the actual targets")
	for p: Vector3 in PLAN.TARGETS:
		verify(not clear_at(town.village_layout.to_pixel(p)), "Straw stand blocks feet at %s" % p)
	for pos: Vector3 in PLAN.TARGETS:
		var head: Vector2 = rig.camera.unproject_position(pos + Vector3.UP * 0.80)
		verify(not town.town_prompt.get_global_rect().grow(20).has_point(head),
			"Prompt leaves the straw hat visible")
	var before: String = town.save.encode_to_text()
	var quest: Dictionary = town._town_task_definition().duplicate(true)
	tap(KEY_F)
	await frames(66)
	var stage = town.practice_yard.stage
	verify(is_instance_valid(stage), "F starts the existing starter-bolt simulation")
	if is_instance_valid(stage):
		verify(stage.enemies.size()==3 and stage.enemies[1].hp < 100 and stage.enemies[0].hp==100 and stage.enemies[2].hp==100,
			"Only the nearest of three practice dummies takes damage")
		verify(stage.get_world_2d()!=town.get_world_2d() and stage.player!=town.player and stage.save!=town.save,"Test actor and physics are isolated")
		await walk("Left firing lane",spot(10.95,-1.22))
		await frames(54)
		verify(is_instance_valid(stage) and stage.enemies[0].hp < 100, "Left straw receives real hits")
		await walk("Right firing lane",spot(13.00,-1.24))
		await frames(54)
		verify(is_instance_valid(stage) and stage.enemies[2].hp < 100, "Right straw receives real hits")
		click(town.town_prompt)
		await frames(4)
		verify(town.practice_yard.stage == null and not town.has_node("StrawPractice"),"Pointer on End Practice tears down the private world")
		click(town.town_prompt)
		await frames(25)
		verify(town.practice_yard.stage != null, "Pointer also starts practice")
		tap(KEY_F)
		await frames(4)
		verify(town.practice_yard.stage == null and not rig.has_node("StrawFeedback"), "F stops practice and clears the view")
		await check_rebinding()
		tap(KEY_V)
		await frames(34)
		verify(not rig.street_view and town.town_prompt.visible, "Prompt follows overhead view")
		tap(KEY_F)
		await frames(28)
		verify(town.practice_yard.stage != null, "Overhead practice works")
		tap(KEY_F)
		tap(KEY_V)
		await frames(38)
		verify(rig.street_view and town.town_prompt.visible, "Street view restored")
		tap(KEY_F)
		await frames(10)
		await walk("Exit towards the road",spot(11.97,0.56))
		verify(town.practice_yard.stage == null and not town.town_prompt.visible,"Walking out also stops practice")
		verify(town.save.encode_to_text()==before and town._town_task_definition()==quest and town.enemies.is_empty(),
			"Inventory, story, rewards and the real town enemy list are unchanged")
		for target: Node3D in rig.scenery.riverside.targets:
			verify(is_zero_approx(target.rotation.x), "No residual recoil")
	# Proximity opens the guard's portrait and locks movement at the edge of his radius.
	await walk("Guard remains reachable",town.story_npcs.rows["npc_guard_stay"].position,town.TOWN_SOLDIER_RADIUS)
	verify(not town.entry_select_ui.visible and town.active_dialogue != null
		and town.active_dialogue.npc_id == &"npc_guard_stay" and town.town_panel.visible
		and town.town_panel.cast.has_node("guard"), "Pre-quest guard responds in the dialogue panel")
	if town.town_panel.line.visible_characters != -1:
		tap(KEY_F)
	tap(KEY_F)
	await frames(6)
	verify(not town.player.locked and town.active_dialogue == null and not town.entry_select_ui.visible,
		"Closing the guard's reply resumes exploration without opening the gate")
	move(Vector2.ZERO)
	print("GREYFORD_RIVER_SMOKE checks=",checks," failures=",failures)
	unload_current_scene()
	await process_frame
	quit(int(failures>0))
