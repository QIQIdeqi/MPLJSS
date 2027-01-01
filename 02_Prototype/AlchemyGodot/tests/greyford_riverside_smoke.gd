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
var probe_grid:=AStarGrid2D.new()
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
	var steps := survey_route(goal,tolerance-3.0) if town.village_layout.layout.has("markers") else route(goal,tolerance-3.0)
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
	var signed_ids:Dictionary={}
	var district: Node3D = rig.scenery.riverside.district
	for group in rig.scenery.projected_scenery.mesh_groups:
		if group.anchor.get_parent() != district:
			continue
		var id: String = group.anchor.get_meta(&"design")
		var model := group.anchor.get_node(NodePath(id.get_file())) as MeshInstance3D
		var sign := id in ["yard_sign", "falls_sign"]
		var shell := model.get_node_or_null("Silhouette") as MeshInstance3D
		if not sign and not shell:
			continue
		var fade = group.group_fade
		var previous := float(fade.coverage)
		fade.update(true, 0.0, true)
		if sign:
			var mat := model.material_override as ShaderMaterial
			if model.mesh.has_meta("carved_relief") and model.mesh.has_meta("solid_cells") \
					and model.find_children("*", "Label3D", true, false).is_empty() \
					and mat != null and mat.shader == preload("res://shaders/hd2d/voxel_fade.gdshader") \
					and is_equal_approx(mat.get_shader_parameter("card_opacity"), fade.occluded_coverage):
				signs += 1
				signed_ids[id] = true
		if shell and shell.visible and shell.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY \
				and model.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadows += 1
		fade.update(false, 0.0, true)
		if sign:
			verify(model.material_override.shader == preload("res://shaders/hd2d/voxel.gdshader"),
				id + " recovers its opaque relief")
		if previous < 1.0:
			fade.update(true, 0.0, true)
	var expected: int = rig.scenery.full_layout.layout.props.filter(func(row):
		return row.model in ["yard_sign", "falls_sign"]).size()
	verify(signs == expected and signed_ids.has("yard_sign") and signed_ids.has("falls_sign"),
		"Training and overlook reliefs are solid, text-free and fade with their posts")
	verify(shadows > 0 and shadows == rig.scenery.riverside.pieces.filter(
		func(piece): return piece.get_node(NodePath(str(piece.get_meta(&"design")).get_file())).has_node("Silhouette")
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
	if town.has_node("StoryQueueOverlay"):
		town.get_node("StoryQueueOverlay/Skip").pressed.emit()
		for i in 120:
			await process_frame
			if not town.has_node("StoryQueueOverlay"):
				break
	if town.has_node("StoryQueueOverlay") or town.player.locked or not town.stage_active:
		push_error("The live opening did not return control to the player")
		quit(1)
		return
	rig = town.village_view.world_view
	await frames(28)
	await check_density()
	check_coverage()
	var current:bool=town.village_layout.layout.has("markers")
	if current:
		await high_gate_shore()
	else:
		# Historical V2 illustration-space calibration, not new-map world coordinates.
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
	verify(town.town_prompt.visible and town.town_prompt.action_text.is_empty() and town.town_prompt.key_view.text == "F" and town.town_candidate == town.practice_yard.HANDLE,"Prompt at the actual targets")
	var reviewed_targets:Array=town.village_layout.practice_targets if current else PLAN.TARGETS
	for p: Vector3 in reviewed_targets:
		verify(not clear_at(town.village_layout.to_pixel(p)), "Straw stand blocks feet at %s" % p)
	for pos: Vector3 in reviewed_targets:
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
		await walk("Left firing lane",firing(0) if current else spot(10.95,-1.22))
		await frames(54)
		verify(is_instance_valid(stage) and stage.enemies[0].hp < 100, "Left straw receives real hits")
		await walk("Right firing lane",firing(2) if current else spot(13.00,-1.24))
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
		await walk("Exit towards the road",road_tip("TrainingEast",0) if current else spot(11.97,0.56))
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

## The high gate moves practices, bank orientations and timber landings. Verify
## their same player-visible contracts from the real spawn and physical footprints,
## without moving the player or editing the save. The legacy route remains above.
func survey_route(goal:Vector2,tolerance:float)->Array[Vector2]:
	var m=town.village_layout
	if probe_grid.region.size==Vector2i.ZERO:
		var ext:=Rect2(m.to_pixel(Vector3(-18,0,-12)),Vector2.ZERO).expand(m.to_pixel(Vector3(18,0,12))).grow(100)
		var lo:=Vector2i((ext.position/12.).floor());var hi:=Vector2i((ext.end/12.).ceil())
		probe_grid.region=Rect2i(lo,hi-lo+Vector2i.ONE);probe_grid.cell_size=Vector2(12,12)
		probe_grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES;probe_grid.update()
		var q:=PhysicsShapeQueryParameters2D.new();var circle:=CircleShape2D.new()
		circle.radius=town.player.get_node("Feet").shape.radius+2.;q.shape=circle;q.collision_mask=town.player.collision_mask;q.exclude=[town.player.get_rid()]
		var space:PhysicsDirectSpaceState2D=town.player.get_world_2d().direct_space_state
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				q.transform=Transform2D(0,Vector2(x,y)*12.)
				if not space.intersect_shape(q,1).is_empty():probe_grid.set_point_solid(Vector2i(x,y))
	var here:Vector2=town.player.position;var a:=Vector2i((here/12.).round());var b:=Vector2i((goal/12.).round())
	var beg:=Vector2i.MAX;var fin:=Vector2i.MAX;var bd:=INF;var dd:=INF
	for y in range(-5,6):
		for x in range(-5,6):
			var c:=a+Vector2i(x,y);var v:=Vector2(c)*12.
			if probe_grid.region.has_point(c) and not probe_grid.is_point_solid(c) and here.distance_to(v)<bd and not town.player.test_move(Transform2D(0,here),v-here):
				beg=c;bd=here.distance_to(v)
			c=b+Vector2i(x,y);v=Vector2(c)*12.
			if probe_grid.region.has_point(c) and not probe_grid.is_point_solid(c) and goal.distance_to(v)<dd:
				fin=c;dd=goal.distance_to(v)
	var out:Array[Vector2]=[]
	if beg==Vector2i.MAX or fin==Vector2i.MAX:return out
	var physical:=probe_grid.get_point_path(beg,fin)
	if physical.is_empty():return out
	physical.insert(0,here)
	if not town.player.test_move(Transform2D(0,physical[-1]),goal-physical[-1]):physical.append(goal)
	var i:=0
	while i<physical.size()-1:
		var far:=i+1
		for j in range(i+1,physical.size()):
			if town.player.test_move(Transform2D(0,physical[i]),physical[j]-physical[i]):break
			far=j
		out.append(physical[far]);i=far
	return out
func road_tip(key:String,index:int)->Vector2:
	var m=town.village_layout
	for r in m.layout.roads:
		if r.id==key:return m.to_pixel(m.vec(r.points[index]))
	return Vector2.INF
func firing(i:int)->Vector2:
	return town.village_layout.to_pixel(town.village_layout.practice_targets[i]+Vector3(0,0,.70))
func check_road_post(label: String, foot: Vector2) -> void:
	# The scenery itself still has no action. Only the nearby working post does.
	var target: Dictionary = town.town_prop
	var found: bool = target.get("kind") == "lamp" and target.position.distance_to(foot) < .1
	verify(found and town.town_prompt.visible, label + " offers only the nearby lamp")
	if not found:
		return
	var post = rig.road_lamps.posts[target.id]
	var before: bool = post.lit
	tap(KEY_F)
	verify(post.lit != before and town.town_prompt.action_text.is_empty() and town.town_prop.id == target.id,
		label + " F toggles the lamp without labelling the action")
	tap(KEY_F)
	verify(post.lit == before, label + " F restores the lamp")

func high_gate_shore()->void:
	var m=town.village_layout
	var br:Dictionary=m.layout.bridges[0];var a:Vector3=m.vec(br.a);var b:Vector3=m.vec(br.b)
	await walk("Travel from west settlement to river bridge",m.to_pixel(a))
	await walk("Traverse the actual span",m.to_pixel(a.lerp(b,.5)))
	verify(rig.dry_surface_at(Vector2((a.x+b.x)*.5,(a.z+b.z)*.5))==&"wood","Timber bridge footsteps")
	await walk("East bank of the crossing",m.to_pixel(b))
	var full=rig.scenery.full_layout
	var pier:Node3D=full.get_node("FishingHut/Landing")
	var top:Vector3=pier.to_global(Vector3(-.50,.033,.63));var deck:Vector2=m.to_pixel(top)
	await walk("Working timber wharf, approached from the east bank",deck,25)
	verify(absf(m.world_at(town.player.position).y-top.y)<.09,"Feet sit on the rebuilt real fishing deck")
	var p:Vector2=Vector2(top.x,top.z)
	verify(rig.dry_surface_at(p)==&"wood" and not is_finite(rig.scenery.grass_surface.height_at(p)),"Deck footsteps and no grass through timber")
	var side:=Vector2(-(b.z-a.z),b.x-a.x).normalized();var mid:=a.lerp(b,.5)
	verify(not clear_at(m.to_pixel(mid+Vector3(side.x,0,side.y)*float(br.width)*.51)),"Bridge rail is physically solid")
	var watermid:Vector3=m.vec(m.layout.paths.north_bank[4]).lerp(m.vec(m.layout.paths.south_bank[4]),.5)
	verify(not clear_at(m.to_pixel(watermid)),"Open river remains impassable off bridge/deck")
	var spring=rig.scenery.riverside_art.spring;var source:Vector3=spring.pool
	var listening:=Vector2.INF
	for radius in [1.35,1.6,1.9,2.1]:
		for n in 16:
			var dir:=Vector2.DOWN.rotated(TAU*n/16.)
			var requested:Vector2=m.to_pixel(source+Vector3(dir.x,0,dir.y)*float(radius))
			if not clear_at(requested):continue
			var candidate:=survey_route(requested,9.)
			if not candidate.is_empty() and candidate[-1].distance_to(requested)<6.:
				listening=requested;break
		if listening.is_finite():break
	verify(listening.is_finite(),"A physical dry listening place reachable near the actual waterfall")
	if listening.is_finite():await walk("Actual spring listening position",listening,16)
	var water:AudioStreamPlayer=spring.cascade
	verify(water.bus==&"SFX" and water.volume_linear>.035 and water.volume_linear<=.16,"Waterfall audible only by its new high-bank origin")
	var db:=water.volume_db;tap(KEY_V);await frames(35);verify(is_equal_approx(db,water.volume_db),"Overview leaves the player listener in place")
	tap(KEY_V);await frames(35)
	await walk("Shared well hub",m.to_pixel(m.vec(m.layout.markers["03"])),20)
	verify(not water.playing and water.volume_db< -75.,"No distant waterfall leaks onto central square")
	await walk("Low-bank crop rows",road_tip("LowBankLoop",2),20)
	check_road_post("Farm entrance", spot(-1.4842, 4.6814))
	await walk("Into the low-bank garden", spot(-.45, 6.13))
	var crop: Dictionary = town.town_prop
	verify(crop.get("kind") == "crop" and crop.prompt == "拔胡萝卜", "A real carrot, not the farm itself")
	if crop.get("kind") == "crop":
		var before: String = town.save.encode_to_text()
		tap(KEY_F)
		verify(rig.scenery.voxel_village.garden.crops[crop.id].picked and town.save.encode_to_text() == before,
			"F pulls the targeted carrot without granting goods")
	await walk("Two-entry quiet terrace",m.to_pixel(m.vec(m.layout.markers["09"])),6)
	verify(town.town_candidate.is_empty(),"Lookout is passive and freely accessible")
	await walk("Approach the west terrace lamp", spot(9.91, 1.36))
	check_road_post("Terrace", spot(9.6107, 1.6912))
	await walk("Training street approach",road_tip("TrainingEast",0),18)
	verify(town.town_candidate.is_empty(),"No firing prompt outside working range")
	await walk("Physical middle target's firing line",firing(1),11)
