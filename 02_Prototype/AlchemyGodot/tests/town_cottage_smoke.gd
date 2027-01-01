extends SceneTree
## -- --dialogue-only checks the story without walking the full HD-2D cottage.

const STATE := preload("res://scripts/cottage_interior.gd")

var failures := 0
var passes := 0
var village
var test_save_path := "user://town_cottage_smoke_%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok:
		passes += 1
		print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func make_village() -> void:
	village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	village.save_path = test_save_path
	root.add_child(village)
	current_scene = village

func key(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)

func walk(action: StringName, frames: int, diagonal: StringName = &"") -> void:
	Input.action_press(action)
	if not diagonal.is_empty():
		Input.action_press(diagonal)
	for i in frames:
		await physics_frame
	Input.action_release(action)
	if not diagonal.is_empty():
		Input.action_release(diagonal)
	await physics_frame

func walk_to(goal: Vector2) -> void:
	var actions := [&"move_right", &"move_left", &"move_down", &"move_up"]
	for i in 120:
		var offset: Vector2 = goal - village.player.position
		if offset.length() < 2.0:
			break
		var direction := offset.normalized()
		var strengths := [direction.x, -direction.x, direction.y, -direction.y]
		for j in actions.size():
			if strengths[j] > 0.0:
				Input.action_press(actions[j], strengths[j])
			else:
				Input.action_release(actions[j])
		await physics_frame
	for action in actions:
		Input.action_release(action)
	await physics_frame

func step_at(position: Vector2, delta: float) -> void:
	village.player.position = position
	village.update_town(delta)

func start_dialogue(id: StringName) -> bool:
	var dialogue: Resource = village.town_next(village.cottage.interior_t == 1.0)
	if dialogue == null or dialogue.id != id:
		check(false, String(id) + " eligible")
		return false
	# Keep indoor test positions inside the cottage footprint as well.
	var approach := Vector2(0, 64) if village.cottage.interior_t == 1.0 else Vector2(0, -80)
	step_at(dialogue.location + approach, 0.0)
	step_at(dialogue.location, 0.119)
	check(village.town_candidate.is_empty(), String(id) + " does not take input before debounce")
	village.update_town(0.002)
	key(&"interact")
	if id == &"V04":
		check(not village._town_menu_open(), "the book starts its pending story directly with F")
	var opened: bool = village.active_dialogue == dialogue and village.town_avg_playing and village.town_panel.visible and village.player.locked
	check(opened and village.town_page == 0, String(id) + " opens on page one and locks movement")
	check(not village.status.visible and not village.talent_button.visible and not village.village_view.coordinates.visible,
		String(id) + " keeps the dialogue clear of exploration controls")
	if opened and village.village_view != null:
		var world: Node = village.village_view.world_view
		world.update_town_markers(0.0)
		var card := world.town_npc_cards.get(String(dialogue.npc_id)) as Sprite3D
		var badge := card.get_node("Nameplate/StoryTargetBadge") as Sprite3D if card != null else null
		check(badge != null and not badge.visible, String(id) + " suppresses the objective badge during AVG playback")
	return opened

func complete(id: StringName, skipped: bool) -> void:
	if not start_dialogue(id):
		return
	var pages: int = village.active_dialogue.lines.size()
	if skipped:
		key(&"ui_cancel")
		key(&"ui_cancel")
		key(&"ui_cancel")
	else:
		key(&"alchemy")
		check(village.town_page == 0 and not village.workbench_ui.visible, String(id) + " blocks Q in dialogue")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		root.push_input(click)
		check(village.town_page == 0 and village.active_dialogue != null, String(id) + " first click reveals the current line")
		root.push_input(click)
		check(village.town_page == 1, String(id) + " next click advances")
		for i in range(1, pages):
			key(&"interact")
			check(village.town_page == i, String(id) + " F reveals before advancing")
			key(&"interact")
		check(village.active_dialogue == null, String(id) + " ends naturally before the residual Esc")
		key(&"ui_cancel")
	check(village.active_dialogue == null and village.town_done(id) and not village.town_panel.visible, String(id) + " settles once and survives repeated Esc")
	check(not village.town_avg_playing and village.status.visible and village.talent_button.visible,
		String(id) + " restores the exploration controls on exit")
	village.update_town(0.0)

func complete_both_ways(id: StringName) -> void:
	var before: Dictionary = village.profile_store.snapshot()
	complete(id, true)
	var skipped: Dictionary = village.profile_store.snapshot()
	village.profile_store.restore(before)
	complete(id, false)
	check(village.profile_store.snapshot() == skipped, String(id) + " normal and skipped saves match")

func check_repeat(id: StringName) -> void:
	var dialogue: Resource = village.town_dialogue_at(id)
	step_at(dialogue.location, 0.12)
	var before: Dictionary = village.profile_store.snapshot()
	if village.active_dialogue != null:
		key(&"ui_cancel")
	key(&"interact")
	check(village.active_dialogue != null and village.active_dialogue.npc_id == dialogue.npc_id
		and not village.town_avg_playing and village.town_panel.visible and village.town_panel.line.text == dialogue.repeat_hint,
		String(id) + " repeat F opens a single reply without replaying the AVG")
	if id == &"V05":
		check(village.town_panel.cast.has_node("captain_wounded"), "repeated V05 keeps the captain's wounded outfit")
	key(&"interact")
	key(&"interact")
	check(village.active_dialogue == null and village.profile_store.snapshot() == before, String(id) + " repeat leaves progress untouched")

func check_locked(id: StringName, expected: String) -> void:
	var dialogue: Resource = village.town_dialogue_at(id)
	step_at(dialogue.location, 0.12)
	check(village.town_candidate == id, String(id) + " is targetable before the story gate opens")
	var before: Dictionary = village.profile_store.snapshot()
	if id == &"npc_guard_stay":
		check(village.town_panel.visible and village.town_panel.line.text == expected, "approaching guard gives the stage-specific line")
		key(&"ui_cancel")
	key(&"interact")
	var first: String = village.town_panel.line.text
	check(first == expected and village.town_panel.visible and village.player.locked, String(id) + " gives its stage-specific first hint")
	key(&"ui_cancel")
	village.update_town(0.2)
	key(&"interact")
	check(village.town_panel.visible and village.town_panel.line.text != first and village.town_panel.line.text.length() < first.length(),
		String(id) + " repeated F gives a short hint")
	key(&"ui_cancel")
	check(village.active_dialogue == null and not village.player.locked and village.profile_store.snapshot() == before,
		String(id) + " locked hints restore control and preserve progress")


func check_voxel_door(world: Node3D) -> void:
	var exterior: Node3D = world.cottage_art.exterior
	var shell := exterior.get_node("VoxelApothecary") as MeshInstance3D
	var sill := exterior.get_node("DoorSill") as MeshInstance3D
	var door: Vector3 = world.mapping.world_at(STATE.DOOR)
	check(shell.is_visible_in_tree() and sill.is_visible_in_tree() and not world.cottage_art.voxel_room.visible,
		"outside view shows the complete apothecary and hides its cutaway")
	check(sill.global_position.distance_to(door) < 0.05, "the voxel sill shares the gameplay threshold")
	var doorway := shell.mesh.generate_triangle_mesh()
	for height in [0.18, 0.42, 0.61]:
		var foot := door + Vector3.UP * float(height)
		var hit := doorway.intersect_segment(shell.to_local(foot + Vector3.BACK * 0.32), shell.to_local(foot + Vector3.FORWARD * 0.22))
		check(hit.is_empty(), "the voxel shell leaves the center of the door clear at %.2f m" % height)

func check_door_tracking() -> void:
	var state := STATE.new()
	state.update(Vector2(370, 240), 0.25, 0.0, false)
	state.update(Vector2(374, 255), 0.0, 0.0, false)
	state.update(Vector2(380, 258), 0.25, 0.0, false)
	check(state.interior_t == 1.0 and state._crossed_outward, "leaving the door X band in the dead band retains the outward crossing")
	state.update(Vector2(383, 261), 0.25, 0.0, false)
	check(state.interior_t == 0.0 and state.active_building_id.is_empty(), "outward exit completes beyond the door X band")
	state.update(Vector2(341, 220), 0.25, 0.0, false)
	state.update(Vector2(280, 256), 0.25, 0.0, false)
	check(state.interior_t == 1.0 and not state._crossed_outward, "crossing the door Y outside the threshold does not register as a door crossing")
	state.update(Vector2(280, 272), 0.25, 0.0, false)
	check(state.interior_t == 0.0 and state.active_building_id.is_empty(), "leaving the cottage footprint clears indoor state without a recorded crossing")
	state.update(Vector2(341, 115), 0.25, 0.0, false)
	check(state.active_building_id.is_empty(), "the door X band north of the cottage cannot trigger entry")

func check_dialogue_copy() -> void:
	var guard: Resource = village.town_dialogue_at(&"npc_guard_stay")
	check(village.story_npcs.ordered_steps.size() == 5 and guard.lines.is_empty() and guard.speakers.is_empty(), "the plan supplies five AVG steps and the guard independently uses a catalog notice button")
	var v01: Resource = village.town_dialogue_at(&"V01")
	check(v01.npc_id == &"npc_captain" and v01.repeat_hint == "有格蕾丝的消息立刻报上来，别乱跑。", "V01 NPC ID and repeat hint match the dialogue table verbatim")
	check(v01.speakers == PackedStringArray(["队长", "莉莉塔", "队长"]) and v01.lines == PackedStringArray(["格蕾丝去哪了？买药的人名单在哪？", "我早上起来她就不在了，我也在找她。", "（翻检药柜后收队）查无所获。别乱跑，有消息立刻报上来。"]), "V01 speakers and pages match the dialogue table verbatim")
	var v02: Resource = village.town_dialogue_at(&"V02")
	check(v02.npc_id == &"npc_villager_01" and v02.repeat_hint == "雾门就在东边，路上当心。", "V02 NPC ID and repeat hint match the dialogue table verbatim")
	check(v02.speakers == PackedStringArray(["莉莉塔", "村民", "莉莉塔"]) and v02.lines == PackedStringArray(["您见过妈妈吗？", "没见着人……倒是村东几户还在等你们原先配好的药。", "药柜里还缺一味近郊草药。我先去采回来，再等她消息。"]), "V02 speakers and pages match the dialogue table verbatim")
	var v03: Resource = village.town_dialogue_at(&"V03")
	check(v03.npc_id == &"npc_captain" and v03.repeat_hint == "路线已经记下了，我这就带队去查。", "V03 NPC ID and repeat hint match the dialogue table verbatim")
	check(v03.speakers == PackedStringArray(["莉莉塔", "队长", "莉莉塔"]) and v03.lines == PackedStringArray(["近郊路上出现怪物了，以前从来没有。", "路线说清楚。留人守村，我带队亲自去查。", "（暗想）危险的事，还是交给穿盔甲的人吧。"]), "V03 speakers and pages match the dialogue table verbatim")
	var v04: Resource = village.town_dialogue_at(&"V04")
	check(v04.npc_id == &"npc_raziel_bench" and v04.repeat_hint == "还愣着干什么？按 F 或 Q 开始炼药！", "V04 NPC ID and repeat hint match the dialogue table verbatim")
	check(v04.speakers == PackedStringArray(["旧书", "莉莉塔", "拉结尔"]) and v04.lines == PackedStringArray(["手法太糙！把那味露水挪开，你在侮辱这本伟大的典籍！", "书会说话？照你说的做，能配出有用的药吗？", "哼，看好了——先用你带回来的材料试一次！"]), "V04 speakers and pages match the dialogue table verbatim")
	var v05: Resource = village.town_dialogue_at(&"V05")
	check(v05.npc_id == &"npc_captain" and v05.speakers == PackedStringArray(["村民", "等药的村民", "队长", "莉莉塔", "队长", "村民", "莉莉塔"]) and v05.lines.size() == 7,
		"V05 opens with the villager even though the captain hosts the exchange")
	var soldier: Resource = village.town_dialogue_at(&"npc_guard_stay")
	check(soldier.npc_id == &"npc_guard_stay" and soldier.repeat_hint == "队长带队出去还没回，村口我们顶着，别走太远。", "soldier NPC ID and repeat hint match the dialogue table verbatim")

func check_main_dialogue() -> void:
	village.set_physics_process(false)
	village.player.set_physics_process(false)
	step_at(Vector2(341, 218), STATE.DURATION)
	complete_both_ways(&"V01")
	check_repeat(&"V01")
	step_at(Vector2(341, 280), STATE.DURATION)
	complete_both_ways(&"V02")
	check_repeat(&"V02")
	# Simulate only the two expedition boundaries. All dialogue uses real village input.
	village.story_quest.set_fact("c01_cleared")
	village.update_town(0.0)
	complete_both_ways(&"V03")
	step_at(Vector2(341, 218), STATE.DURATION)
	await check_teaching_handoff()
	village.story_quest.set_fact("c02_cleared")
	step_at(Vector2(341, 280), STATE.DURATION)
	complete_both_ways(&"V05")
	check_repeat(&"V05")

func run() -> void:
	var save_path := ProjectSettings.globalize_path(test_save_path)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	make_village()
	check_dialogue_copy()
	if "--dialogue-only" in OS.get_cmdline_user_args():
		await check_main_dialogue()
		await finish_test(save_path, "TOWN_COTTAGE_DIALOGUE")
		return
	check_door_tracking()
	await physics_frame
	village.player.position = Vector2(341, 298)
	await physics_frame
	await walk(&"move_up", 30)
	for i in 5:
		await physics_frame
	var at: Vector2 = village.player.position
	check(at.y < STATE.DOOR.y - STATE.DOOR_HYSTERESIS, "real WASD enters through the door: " + str(at))
	check(village.cottage.interior_t == 1.0, "real crossing reaches fully indoors")
	await walk_to(STATE.WORKBENCH_APPROACH)
	check(village.player.position.distance_to(STATE.WORKBENCH_APPROACH) < 2.0 and
			village.player.position.distance_to(STATE.WORKBENCH) < STATE.INTERACTION_RADIUS,
			"real WASD reaches the workbench interaction from the walkable side")
	await walk(&"move_up", 12)
	check(village.player.position.y >= 191.3 and village.player.position.y < STATE.WORKBENCH_APPROACH.y,
			"feet stop on the near edge of the desk before the living book")
	await walk(&"move_down", 35)
	var at_south: Vector2 = village.player.position
	check(at_south.y < 260.0 and village.cottage.interior_t == 1.0, "south wall stops a straight walk from the workbench: " + str(at_south))
	await walk(&"move_up", 9)
	await walk(&"move_right", 24)
	await walk(&"move_down", 32)
	for i in 6:
		await physics_frame
	check(village.player.position.y > 260.0 and village.cottage.active_building_id.is_empty(), "real WASD exits after turning right from the workbench")
	village.player.position = Vector2(358, 218)
	for i in 16:
		await physics_frame
	check(village.cottage.interior_t == 1.0, "diagonal path starts fully indoors")
	await walk(&"move_down", 39, &"move_right")
	check(village.player.position.x > STATE.DOOR_RIGHT and village.player.position.y > STATE.EXIT_Y and village.cottage.active_building_id.is_empty(), "real diagonal input restores outdoors: " + str(village.player.position))
	for door_x in [311.0, 374.0]:
		village.player.position = Vector2(door_x, 220)
		for i in 16:
			await physics_frame
		check(village.cottage.interior_t == 1.0, "jamb path starts fully indoors at x=" + str(door_x))
		await walk(&"move_down", 37)
		check(village.player.position.y > 260.0 and village.cottage.active_building_id.is_empty(), "real WASD exits with cleared interior state at x=" + str(door_x))
	village.player.position = Vector2(280, 301)
	await physics_frame
	await walk(&"move_up", 27)
	check(village.player.position.y >= 270.0, "west wall keeps player outside")
	village.player.position = Vector2(400, 305)
	await physics_frame
	await walk(&"move_up", 27)
	check(village.player.position.y >= 265.0, "east wall keeps player outside")
	# A circle starting outside the trigger band cannot slip around the door corner.
	village.player.position = Vector2(378, 301)
	await physics_frame
	await walk(&"move_up", 26)
	check(village.player.position.y >= 244.0 or village.cottage.active_building_id == &"Cottage", "door jamb covers the full enter threshold")
	step_at(Vector2(341, 280), STATE.DURATION)
	village.player.set_physics_process(false)
	village.set_physics_process(false)
	village.village_view.set_process(false)
	var world: Node3D = village.village_view.world_view
	var phases := {&"V01": 0, &"V02": 1, &"soldier": 2, &"V04": 3}
	var atlas_paths := {}
	for id: StringName in phases:
		var card := world.town_markers.get(id) as Sprite3D
		if card == null or card.texture == null:
			check(false, String(id) + " has a textured Sprite3D")
			continue
		var image := card.texture.get_image()
		atlas_paths[card.texture.resource_path] = true
		check(image.get_size() == Vector2i(640, 112) and card.hframes == 4 and card.vframes == 1, String(id) + " uses a four-cell 640x112 atlas")
		var expected_offset := 19.0 if id == &"V04" else 47.0
		check(card.texture.resource_path.begins_with("res://art/village_hd/npcs/") and is_equal_approx(card.offset.y, expected_offset) and card.get_node_or_null("Nameplate") is Label3D, String(id) + " uses a fixed baseline and has a nameplate")
		for frame in 4:
			var used := image.get_region(Rect2i(frame * 160, 0, 160, 112)).get_used_rect()
			check(used.has_area(), "%s cell %d has visible pixels" % [id, frame])
			if id != &"V04":
				check(used.end.y == 103, "%s cell %d has the shared foot baseline" % [id, frame])
			else:
				check(used.end.y == [104, 106, 104, 102][frame], "Raziel cell %d encodes the ±2 px bob" % frame)
	check(atlas_paths.size() == 4 and world.town_markers.size() == 4, "four NPCs use four atlases and exactly one captain node")
	# The harness stopped processing the view immediately after stepping outside.
	world.update_view(0.0)
	check_voxel_door(world)
	var captain := world.town_markers[&"V01"] as Sprite3D
	var captain_label := captain.get_node("Nameplate") as Label3D
	world.update_town_markers(0.0)
	check(not captain.visible and world.town_markers[&"V02"].visible and world.town_markers[&"soldier"].visible, "fresh outdoor scene shows the villager and guard from the start")
	var gate_anchor: Vector3 = world.mapping.anchors["Runegate"]
	check(world.mapping.world_at(village.town_dialogue_at(&"npc_guard_stay").location).distance_to(gate_anchor + Vector3(0.84, 0, 0.73)) < 0.02, "guard is stationed southeast of the V2 fog gate")
	check_locked(&"V02", "队长在西北边的药屋，你先去找他。")
	check_locked(&"npc_guard_stay", "东边先别去，有事先问村里的乡亲。")
	step_at(Vector2(341, 280), 0.12)
	for id: StringName in [&"V01", &"V02", &"V03", &"V04", &"V05"]:
		check(not village.town_dialogue_at(id).repeat_hint.is_empty(), String(id) + " has repeat copy")
	var boundary := village.get_node("WalkBoundaries/V2Collision") as StaticBody2D
	var river_sections := boundary.find_children("River*", "CollisionPolygon2D", false, false)
	var bench_on_land := not river_sections.is_empty()
	for water: CollisionPolygon2D in river_sections:
		bench_on_land = bench_on_land and not Geometry2D.is_point_in_polygon(water.to_local(STATE.WORKBENCH), water.polygon)
	check(bench_on_land and boundary.has_node("WellRim"), "workbench remains on land and V2 plaza retains its well collision")
	world.street_view = false
	world.update_view(0.01)
	var fov: float = world.camera.fov
	var scale_y: float = world.walker_card.scale.y
	world.night_amount = 0.25
	step_at(Vector2(341, 243), 0.10)
	var t: float = village.cottage.interior_t
	check(is_equal_approx(t, 0.352) and village.cottage.transitioning(), "0.25 s smoothstep enters from doorway")
	key(&"interact")
	key(&"alchemy")
	key(&"ui_cancel")
	var debug := InputEventKey.new()
	debug.physical_keycode = KEY_V
	debug.pressed = true
	root.push_input(debug)
	check(not village.player.locked and village.active_dialogue == null and not village.workbench_ui.visible and current_scene == village, "transition swallows F/Q/Esc while movement remains available")
	world.night_amount = 1.0
	step_at(Vector2(341, STATE.DOOR.y + 3), 0.0)
	check(is_equal_approx(village.cottage.interior_t, t), "door dead band does not reverse an entering player")
	step_at(Vector2(341, 261), 0.0)
	check(village.cottage.interior_t == t, "reverse starts at the current eased value")
	step_at(Vector2(341, 261), 0.025)
	check(village.cottage.interior_t < t, "exit reverses toward zero")
	var exit_t: float = village.cottage.interior_t
	step_at(Vector2(341, STATE.DOOR.y - 3), 0.0)
	check(is_equal_approx(village.cottage.interior_t, exit_t), "door dead band does not reverse an exiting player")
	step_at(Vector2(341, 243), 0.025)
	check(is_equal_approx(village.cottage.interior_t, t), "re-entry restores the same eased value")
	village.village_view._process(0.025)
	check(is_equal_approx(world.cottage_art.lamp.omni_range, 2.6) and is_equal_approx(world.cottage_art.lamp.light_energy, 0.84 * village.cottage.interior_t), "warm light follows the room transition")
	check(world.camera.fov == fov and world.walker_card.scale.y == scale_y and not world.street_view, "FOV, scale.y and street_view stay frozen")
	step_at(Vector2(341, 220), 0.15)
	village.village_view._process(0.0)
	check(is_equal_approx(village.cottage.mask_alpha(), 0.545), "mask stays at entry-time alpha even after night changes")
	check(not world.cottage_art.exterior.visible and world.cottage_art.voxel_room.is_visible_in_tree()
		and world.cottage_art.voxel_room.material_override == world.cottage_art.room_surface,
		"the voxel room takes over from the whole exterior at full opacity")
	check(world.cottage_art.lamp.visible and world.cottage_art.exit_beacon.visible, "lamp and exit beacon are visible")
	check(not world.lens.dof_blur_near_enabled and not world.lens.dof_blur_far_enabled and is_zero_approx(world.lens.dof_blur_amount),
		"indoor camera bypasses outdoor depth of field")
	var span: PackedVector2Array = world.cottage_art.project_hull(world.camera)
	for material: ShaderMaterial in world.weather.cutaway_materials:
		check(material.get_shader_parameter("shelter_hull") == span and material.get_shader_parameter("shelter_amount") == 1.0,
			"active weather clips to the projected indoor cutaway only")
	world.scenery.set_snow_cover(1.0)
	check(world.scenery.snow_cover == 1.0 and world.cottage_art.room_surface.get_shader_parameter("exposure_to_weather") == 0.0,
		"winter snow covers the village while the room stays sheltered")
	world.scenery.set_snow_cover(0.0)
	check(captain.visible and world.town_markers[&"V04"].visible, "captain and dormant book appear before V01 indoors")
	var captain_badge := captain_label.get_node("StoryTargetBadge") as Sprite3D
	check(captain_label.text == "队长" and captain_badge.texture != null and captain_badge.visible, "tracked captain has a separate icon and plain name even before proximity")
	check(captain_badge.texture.resource_path == "res://ui/story_ui/quest_target.svg"
		and captain_badge.billboard == BaseMaterial3D.BILLBOARD_ENABLED
		and world.camera.unproject_position(captain_badge.global_position).y < world.camera.unproject_position(captain_label.global_position).y - 8.0,
		"target icon uses common etched artwork, faces the camera and clears the name")
	check(not world.town_markers[&"V02"].get_node("Nameplate/StoryTargetBadge").visible,
		"untracked villager keeps the name without an objective badge")
	var captain_row: Dictionary = village.story_npcs.rows["npc_captain"]
	captain_row["alpha"] = 0.47
	world.update_town_markers(0.0)
	check(is_equal_approx(captain_badge.modulate.a, captain.modulate.a) and is_equal_approx(captain_badge.modulate.a, 0.47),
		"objective badge shares the actor alpha")
	captain_row["alpha"] = 1.0
	world.update_town_markers(0.0)
	step_at(STATE.WORKBENCH_APPROACH, 0.13)
	var fresh_story: Dictionary = village.profile_store.snapshot()
	key(&"interact")
	check(village.workbench_ui.visible and village.profile_store.snapshot() == fresh_story, "new players can use F at the dormant book without advancing or paying for a quest")
	village.workbench_ui.close()
	var free_focus: Vector3 = world.mapping.world_at(village.player.position) + Vector3(0, 0.42, -0.24)
	var house_focus: Vector3 = world.mapping.world_at(STATE.CAMERA_CENTER) + Vector3(0, 0.42, -0.24)
	world.update_view(0.0)
	var feet: Vector2 = world.project_story_player_feet()
	var expected_feet: Vector2 = world.camera.unproject_position(world.walker_card.global_position)
	var projected_point: Vector2 = world.project_story_ground(STATE.CAPTAIN)
	var expected_point: Vector2 = world.camera.unproject_position(world.mapping.world_at(STATE.CAPTAIN))
	check(feet.is_equal_approx(expected_feet) and projected_point.is_equal_approx(expected_point),
		"direction UI shares logical pixels with the HD ground and actual walker feet")
	check(world.focus.is_equal_approx(free_focus.lerp(house_focus, 0.85)), "interior camera weights the house center by 0.85")
	var book := world.town_markers[&"V04"] as Sprite3D
	var book_position := book.position
	var book_height := book.pixel_size * 112.0
	var book_ground: Vector3 = world.mapping.world_at(STATE.WORKBENCH)
	check(book_height >= 0.38 and book_height <= 0.44 and book_position.y - book_ground.y >= 0.34 and book_position.y - book_ground.y <= 0.38, "Raziel uses the specified scale and table lift")
	world.town_idle_time = 0.0
	for tick in 4:
		world.update_town_markers(0.0 if tick == 0 else 0.25)
		for id: StringName in phases:
			var expected: int = 0 if id == &"V04" else (tick + int(phases[id])) % 4
			check(world.town_markers[id].frame == expected, "%s phase at %d ms" % [id, tick * 250])
	check(book.position == book_position and book.get_node("Nameplate").text.is_empty(), "dormant Raziel stays fixed without a floating facility title")
	check(book.get_node("Nameplate").modulate == Color("#fff3de"), "targeted dormant book has the proximity highlight")
	check(village.town_dialogue_at(&"V01").location == STATE.CAPTAIN and village.town_dialogue_at(&"V04").location == STATE.WORKBENCH, "both indoor interaction points match the cottage layout")
	var hull := world.cottage_art.project_hull(world.camera) as PackedVector2Array
	var twice_area := 0.0
	for i in hull.size():
		twice_area += hull[i].cross(hull[(i + 1) % hull.size()])
	check(hull.size() >= 4 and hull.size() <= 6 and twice_area > 0.0, "projected room hull winding matches the mask shader")
	var beacon := world.cottage_art.exit_beacon as MeshInstance3D
	var half_size := (beacon.mesh as QuadMesh).size * 0.5
	for x in [-half_size.x, half_size.x]:
		for y in [-half_size.y, half_size.y]:
			var corner: Vector2 = world.camera.unproject_position(beacon.to_global(Vector3(x, y, 0)))
			check(Geometry2D.is_point_in_polygon(corner, hull), "exit beacon corner %s projects inside the hull" % Vector2(x, y))
	var day_state := STATE.new()
	day_state.update(Vector2(341, 243), 0.25, 0.0, false)
	var night_state := STATE.new()
	night_state.update(Vector2(341, 243), 0.25, 1.0, false)
	check(is_equal_approx(day_state.mask_alpha(), 0.50) and is_equal_approx(night_state.mask_alpha(), 0.68), "mask day and night endpoints match 0.50 and 0.68")
	complete_both_ways(&"V01")
	check_repeat(&"V01")
	var villager := world.town_markers[&"V02"] as Sprite3D
	world.update_town_markers(0.249)
	check(villager.visible and villager.frame == 0 and world.town_markers[&"V01"].frame == 3, "resident villager stays at the offset for tick 3 before the 250 ms boundary")
	world.update_town_markers(0.001)
	check(villager.visible and villager.frame == 1 and world.town_markers[&"V01"].frame == 0, "resident villager advances across the shared 3-to-0 wrap")
	step_at(Vector2(341, 280), 0.1)
	world.update_town_markers(0.0)
	check(village.town_captain_post == &"V01" and captain.position.is_equal_approx(world.mapping.world_at(STATE.CAPTAIN)), "V01 captain stays inside until the exit fade completes")
	step_at(Vector2(341, 280), 0.15)
	world.update_town_markers(0.0)
	check(village.town_captain_post == &"V03" and captain.visible and captain.position.distance_to(gate_anchor + Vector3(-0.84, 0, 0.65)) < 0.02, "the same captain takes the eastern post after the fade reaches zero")
	check_locked(&"V03", "先去广场问村民，打听一下缺的草药。")
	check(villager.visible and villager.frame == 1, "villager stays in phase after the wrap")
	step_at(village.GATE, 0.12)
	key(&"interact")
	check(not village.entry_select_ui.visible and not village.town_notice.visible and village.active_dialogue != null
		and village.active_dialogue.npc_id == "npc_guard_stay" and village.town_panel.line.text == "外面危险，现在千万别出去。",
		"F at fog gate before V02 opens guard dialogue")
	key(&"ui_cancel")
	key(&"alchemy")
	check(village.workbench_ui.visible and not village.town_done(&"V04"), "outdoor Q opens the workshop before V04")
	village.workbench_ui.close()
	complete_both_ways(&"V02")
	check_repeat(&"V02")
	check_locked(&"V03", "从东边雾门出去，去近郊补齐草药再回来。")
	step_at(village.GATE + Vector2.DOWN * 200.0, 0.12)
	step_at(village.town_dialogue_at(&"npc_guard_stay").location, 0.12)
	check(village.town_panel.visible and village.town_panel.line.text == "雾门外路不好走，备齐东西再去采药。", "pre-V03 guard proximity uses stage copy")
	key(&"ui_cancel")
	step_at(village.GATE, 0.12)
	key(&"interact")
	check(village.entry_select_ui.visible, "V02 opens fog-gate preparation")
	world.update_town_markers(0.0)
	check(not world.town_gate_badge.visible, "departure configuration suppresses the fog-gate objective marker")
	village.entry_select_ui.close()
	world.update_town_markers(0.0)
	check(world.town_gate_badge.visible and world.town_gate_marker.text.is_empty(), "fog gate keeps the objective icon without a floating name")

	var boss = load("res://scenes/levels/greyford_01_boss.tscn").instantiate()
	boss.save_path = village.save_path
	root.add_child(boss)
	boss.set_physics_process(false)
	boss.finish(true)
	boss.finish(true)
	var clear_saved: bool = boss.town_done(&"c01_cleared") and boss.profile_store.material_count("fire_powder") == 1 and boss.profile_store.material_count("dew") == 1
	check(clear_saved and boss.settle_run(), "real C01 victory earns teaching materials once")
	boss.queue_free()
	village.queue_free()
	await process_frame
	make_village()
	village.set_physics_process(false)
	village.player.set_physics_process(false)
	check(village.town_done(&"V01") and village.town_done(&"V02") and village.town_done(&"c01_cleared"), "returning to village reloads durable stage progress")
	var east_captain: Vector2 = village.town_dialogue_at(&"V03").location
	step_at(village.GATE.lerp(east_captain, 0.45), 0.12)
	check(village.town_candidate == &"gate", "fog gate wins nearest overlap before V03")
	step_at(village.GATE.lerp(east_captain, 0.65), 0.119)
	check(village.town_candidate == &"gate", "previous candidate remains during overlap debounce")
	step_at(village.GATE.lerp(east_captain, 0.65), 0.002)
	check(village.town_candidate == &"V03", "nearer captain takes overlap after 0.12 s")
	step_at(village.town_dialogue_at(&"npc_guard_stay").location, 0.0)
	check(village.town_candidate.is_empty() or village.town_candidate == &"V03", "out-of-range gate highlight clears immediately")
	if village.active_dialogue != null:
		key(&"ui_cancel")
	step_at(village.GATE + Vector2.DOWN * 200.0, 0.12)
	village.village_view.set_process(false)
	check(village.town_captain_post == &"V03", "returning from C01 places the captain on the east road")
	complete_both_ways(&"V03")
	check(village.town_captain_post == &"V03", "the captain holds his post after the V03 dialogue")
	step_at(village.GATE + Vector2.DOWN * 200.0, 0.12)
	step_at(village.town_dialogue_at(&"npc_guard_stay").location, 0.12)
	check(village.town_candidate == &"npc_guard_stay" and village.town_panel.visible and village.town_panel.line.text == "队长马上带人出村，村口我来守。", "guard acknowledges the captain is still on duty after V03")
	key(&"ui_cancel")
	village.update_town(0.1)
	check(village.active_dialogue == null, "standing by the guard does not reopen his dialogue")
	key(&"interact")
	check(village.town_panel.visible and village.town_panel.line.text == "队长马上带人出村，村口我来守。", "guard interaction agrees with his proximity copy while the captain is present")
	key(&"ui_cancel")
	step_at(village.GATE, 0.12)
	key(&"interact")
	check(village.entry_select_ui.visible, "remaining guard never steals fog-gate F")
	village.entry_select_ui.close()

	step_at(Vector2(341, 218), 0.1)
	check(village.town_captain_post == &"V03", "V03 captain holds his post during the entry fade")
	step_at(Vector2(341, 218), 0.15)
	check(village.town_captain_post.is_empty(), "V03 captain leaves once the camera is indoors")
	if village.village_view != null:
		world = village.village_view.world_view
		world.town_idle_time = 0.0
		world.update_town_markers(0.25)
		check(not world.town_markers[&"V01"].visible and world.town_markers[&"V04"].visible, "captain is gone and Raziel is visible after entering")
		var raziel_name := world.town_markers[&"V04"].get_node("Nameplate") as Label3D
		var raziel_badge := raziel_name.get_node("StoryTargetBadge") as Sprite3D
		check(world.town_markers[&"V04"].frame == 0 and raziel_name.text == "拉结尔" and raziel_badge.visible,
			"V03 unlocks Raziel's plain label and separate objective badge")
		world.update_town_markers(0.25)
		check(world.town_markers[&"V04"].frame == 1, "awake Raziel animates at 4 FPS")
	await check_teaching_handoff()
	await check_movement_after_teaching(save_path)

func check_teaching_handoff() -> void:
	var before: Dictionary = village.profile_store.snapshot()
	step_at(STATE.WORKBENCH_APPROACH, 0.13)
	key(&"alchemy")
	check(village.workbench_ui.visible and village.profile_store.snapshot() == before and village.town_dialogue_ready(&"V04"), "Q opens the workshop without consuming the pending V04 teaching conversation")
	village.workbench_ui.close()
	complete(&"V04", false)
	await process_frame
	check(village.workbench_ui.visible and village.profile_store.recipe_state("recipe_burst") != "found", "V04 opens the furnace without teaching a retired item")
	check(not village.profile_store.has_crafted_skill("sk_fireball") and village.workbench_ui.get_node("%Brew").disabled, "teaching leaves discovery and first brew to the player")
	key(&"ui_cancel")
	check(village.workbench_ui.visible, "deferred workbench ignores residual Esc")
	village.update_town(0.201)
	key(&"ui_cancel")
	check(not village.workbench_ui.visible, "workbench accepts Esc after 0.2 s")
	village.profile_store.restore(before)
	step_at(Vector2(341, 218), 0.0)
	complete(&"V04", true)
	await process_frame
	check(not village.workbench_ui.visible and village.town_notice.remaining == 2.2 and not village.profile_store.has_crafted_skill("sk_fireball"), "V04 skip shows a 2.2 s hint and leaves the skill undiscovered")
	check(village.profile_store.material_count("dew") == 1 and village.profile_store.material_count("fire_powder") == 1, "normal and skipped V04 never duplicate first-clear materials")
	step_at(STATE.WORKBENCH_APPROACH, 0.13)
	var finished_story: Dictionary = village.profile_store.snapshot()
	key(&"interact")
	check(village.workbench_ui.visible and village.profile_store.snapshot() == finished_story, "F still opens the workbench after teaching without granting a second reward")
	village.workbench_ui.close()
	key(&"alchemy")
	check(village.workbench_ui.visible, "Q can open workbench manually after V04 skip")
	village.workbench_ui.close()

func check_movement_after_teaching(save_path: String) -> void:
	village.set_physics_process(true)
	village.player.set_physics_process(true)
	await physics_frame
	await physics_frame
	print("V04 resume feet=%s inside=%s phase=%.3f active_dialogue=%s" % [village.player.position, village.cottage._inside, village.cottage._phase, village.active_dialogue])
	check(village.active_dialogue == null and not village.player.locked and village.cottage._inside and village.cottage._phase == 1.0, "first resumed V04 physics frame unlocks movement and preserves the indoor phase")
	village.player.position = Vector2(341, 225)
	await walk(&"move_down", 33)
	check(village.cottage.active_building_id.is_empty(), "first exit after V04 clears the interior state")
	await walk_to(Vector2(341, 225))
	for i in 16:
		await physics_frame
	check(village.player.position.distance_to(Vector2(341, 225)) < 2.0 and village.cottage.interior_t == 1.0, "real input re-enters at the diagonal route start after V04")
	await walk(&"move_down", 39, &"move_right")
	for i in 16:
		await physics_frame
	check(village.player.position.x > STATE.DOOR_RIGHT and village.cottage.interior_t == 0.0 and village.cottage.active_building_id.is_empty(), "second exit after V04 restores outdoors on diagonal input: " + str(village.player.position))
	village.set_physics_process(false)
	village.player.set_physics_process(false)
	step_at(village.town_dialogue_at(&"npc_guard_stay").location, 0.12)
	check_repeat(&"npc_guard_stay")
	village.queue_free()
	await process_frame
	make_village()
	check(village.town_done(&"V03") and village.town_captain_post.is_empty(), "reloading after V03 initializes the captain as already departed")
	await finish_test(save_path, "TOWN_COTTAGE_SMOKE")

func finish_test(save_path: String, test_name: String) -> void:
	village.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	print("%s: %d passed, %d failed" % [test_name, passes, failures])
	quit(0 if failures == 0 else 1)
