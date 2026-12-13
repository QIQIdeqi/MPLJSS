extends SceneTree

const STATE := preload("res://scripts/cottage_interior.gd")
const WEATHER := preload("res://scripts/hd_village_weather.gd")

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
	if id == &"V04" and village._town_menu_open():
		var popup: PopupMenu = village.town_interaction_menu
		check(popup.item_count == 2 and popup.get_item_text(0) == "剧情对话" and popup.get_item_text(1) == "打开炼金工房", "the book offers its story alongside free access to alchemy")
		popup.hide()
		popup.id_pressed.emit(0)
	var opened: bool = village.active_dialogue == dialogue and village.town_panel.visible and village.player.locked
	check(opened and village.town_page == 0, String(id) + " opens on page one and locks movement")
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
		check(village.town_page == 1, String(id) + " accepts left click")
		for i in range(1, pages):
			key(&"interact")
		key(&"ui_cancel")
	check(village.active_dialogue == null and village.town_done(id) and not village.town_panel.visible, String(id) + " settles once and survives repeated Esc")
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
	key(&"interact")
	check(village.town_speech.message == dialogue.repeat_hint and village.town_speech.npc_id == String(dialogue.npc_id) and village.active_dialogue == null and village.profile_store.snapshot() == before, String(id) + " repeat F displays its hint without reopening or settling dialogue")

func check_locked(id: StringName, expected: String) -> void:
	var dialogue: Resource = village.town_dialogue_at(id)
	step_at(dialogue.location, 0.12)
	check(village.town_candidate == id, String(id) + " is targetable before the story gate opens")
	var before: Dictionary = village.profile_store.snapshot()
	key(&"interact")
	var first: String = village.town_speech.message
	check(first == expected and village.town_speech.duration >= 2.2, String(id) + " gives its stage-specific first hint")
	key(&"interact")
	check(village.town_speech.message != first and village.town_speech.duration < 2.2, String(id) + " repeated F gives a short hint")
	check(village.active_dialogue == null and village.profile_store.snapshot() == before, String(id) + " locked hints do not open dialogue or alter the profile")


func check_ground_contact(world: Node3D) -> void:
	var art = world.cottage_art
	var layout: Node3D = world.scenery.full_layout
	var ground_triangles := PackedVector3Array()
	var terrace_triangles := PackedVector3Array()
	for name in ["NorthBank", "AlchemyTerrace", "AlchemyWestStair", "AlchemyEastStair"]:
		var mesh := layout.get_node(name) as MeshInstance3D
		for vertex: Vector3 in mesh.mesh.get_faces():
			var point := mesh.to_global(vertex)
			ground_triangles.append(point)
			if name == "AlchemyTerrace":
				terrace_triangles.append(point)
	check_exterior_support(art.exterior, terrace_triangles)
	check_painted_exterior(world, art.exterior, layout.get_node("AlchemyTerrace"))
	var stones: MeshInstance3D = art.stone_support
	var vertices: PackedVector3Array = stones.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var max_joint_gap := 0.0
	var max_ground_gap := 0.0
	var max_positive_gap := 0.0
	var painted := PackedVector3Array()
	var built := PackedVector3Array()
	for pixel: Vector2 in art.STONE_EDGE:
		painted.append(art.stone_anchor(pixel))
	for index in range(0, vertices.size(), 6):
		var left := stones.to_global(vertices[index])
		var right := stones.to_global(vertices[index + 1])
		if not built.is_empty():
			max_joint_gap = maxf(max_joint_gap, left.distance_to(built[-1]))
		for point: Vector3 in [left, right]:
			var nearest := INF
			for i in painted.size() - 1:
				nearest = minf(nearest, point.distance_to(Geometry3D.get_closest_point_to_segment(point, painted[i], painted[i + 1])))
			max_joint_gap = maxf(max_joint_gap, nearest)
			built.append(point)
		var bottom_left := stones.to_global(vertices[index + 2])
		var bottom_right := stones.to_global(vertices[index + 4])
		# A terrace edge has two valid heights at its shared X/Z. Sample inside each face.
		for fraction in [0.01, 0.25, 0.5, 0.75, 0.99]:
			var bottom := bottom_left.lerp(bottom_right, fraction)
			var gap := bottom.y - ground_height(bottom, ground_triangles)
			max_ground_gap = maxf(max_ground_gap, absf(gap))
			max_positive_gap = maxf(max_positive_gap, gap)
	for corner in painted:
		var nearest := INF
		for p in built:
			nearest = minf(nearest, corner.distance_to(p))
		max_joint_gap = maxf(max_joint_gap, nearest)
	check(not built.is_empty() and max_joint_gap < 0.027, "stone support overlaps both painted front edges within %.4f world units" % max_joint_gap)
	check(max_ground_gap < 0.025, "stone support base tracks the rendered terrain within %.4f world units" % max_ground_gap)
	check(max_positive_gap <= 0.001, "stone support remains planted across every seam; highest gap %.4f" % max_positive_gap)

	var step: MeshInstance3D = art.door_step
	vertices = step.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var step_contact := true
	for i in range(0, vertices.size(), 12):
		for j in [8, 10, 11]:
			var foot := step.to_global(vertices[i + j])
			var gap := foot.y - ground_height(foot, ground_triangles)
			step_contact = step_contact and gap <= 0.0 and gap > -0.02
	check(step_contact and vertices.size() == 192, "both stone treads land on the rendered terrain")
	var door_center: Vector3 = world.mapping.world_at(STATE.DOOR)
	var a: Vector3 = art.stone_anchor(art.STONE_EDGE[1])
	var b: Vector3 = art.stone_anchor(art.STONE_EDGE[2])
	var painted_edge := a.lerp(b, inverse_lerp(a.x, b.x, door_center.x))
	var step_edge := step.to_global(vertices[4 * 12])
	check(step_edge.distance_to(painted_edge) < 0.045, "upper tread joins the painted base at the door centerline")

func check_exterior_support(exterior: Node3D, terrace: PackedVector3Array) -> void:
	for part in ["PlankedGallery", "VialTableFrame", "StillCounterFrame"]:
		var surface := exterior.get_node(part) as MeshInstance3D
		var vertices: PackedVector3Array = surface.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var bottom := surface.mesh.get_aabb().position.y
		var samples := 0
		var worst_gap := 0.0
		var worst_point := Vector3.ZERO
		for vertex in vertices:
			# Both surfaces of every plank must fit. For each counter, sample its feet.
			if part != "PlankedGallery" and vertex.y > bottom + 0.001:
				continue
			var point := surface.to_global(vertex)
			var gap := absf(point.y - ground_height(point, terrace))
			samples += 1
			if gap > worst_gap:
				worst_gap = gap
				worst_point = point
		check(samples > 0 and worst_gap <= 0.055,
			"%s stays on the rendered terrace: largest gap %.4f at %s" % [part, worst_gap, worst_point])

func painted_vertices(surface: MeshInstance3D) -> Dictionary[Vector2i, Vector3]:
	var arrays := surface.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var art: Texture2D = (surface.material_override as ShaderMaterial).get_shader_parameter("albedo_texture")
	var result: Dictionary[Vector2i, Vector3] = {}
	for i in vertices.size():
		result[Vector2i((uv[i] * art.get_size()).round())] = surface.to_global(vertices[i])
	return result

func check_painted_exterior(world: Node3D, exterior: Node3D, terrace: MeshInstance3D) -> void:
	# The southernmost rim segment is the long stone frontage above the garden.
	var rim: PackedVector2Array = terrace.get_meta("ground_outline_xz")
	var front := Vector3.ZERO
	var front_ends := PackedVector3Array()
	var south := -INF
	var terrace_y := terrace.get_aabb().end.y
	for i in rim.size():
		var a := terrace.to_global(Vector3(rim[i].x, terrace_y, rim[i].y))
		var next := rim[(i + 1) % rim.size()]
		var b := terrace.to_global(Vector3(next.x, terrace_y, next.y))
		if (a.z + b.z) * 0.5 > south:
			south = (a.z + b.z) * 0.5
			front = a.direction_to(b)
			front_ends = PackedVector3Array([a, b])
	var roof := painted_vertices(exterior.get_node("TiledRoof"))
	var left := Vector2i(77, 204)
	var right := Vector2i(179, 216)
	var eave: Vector3 = roof.get(right, Vector3.ZERO) - roof.get(left, Vector3.ZERO)
	check(roof.has_all([left, right]) and absf(eave.y) <= 0.01 and absf(eave.normalized().dot(front)) >= cos(deg_to_rad(2.0)),
		"painted eave is level and parallel to the rendered southern terrace edge (rise %.4f)" % eave.y)

	var boards := exterior.get_node("PlankedGallery") as MeshInstance3D
	var beam := painted_vertices(exterior.get_node("CanopyBeam"))
	var board := boards.get_aabb()
	var lines := {
		"roof eave": [roof[left], roof[right]],
		"shop canopy": [beam[Vector2i(197,199)], beam[Vector2i(309,187)]],
		"wooden porch": [boards.to_global(Vector3(board.position.x, board.end.y, board.end.z)), boards.to_global(board.end)],
		"terrace front": front_ends}
	check_street_door(world, exterior, lines)
	var deck := PackedVector3Array()
	for vertex in boards.mesh.get_faces():
		deck.append(boards.to_global(vertex))
	var feet := {
		"VialTable": [Vector2i(124, 270), Vector2i(136, 275), Vector2i(158, 278), Vector2i(172, 276)],
		"StillCounter": [Vector2i(204, 280), Vector2i(227, 286), Vector2i(257, 280)],
		"GlassReceiver": [Vector2i(265, 278), Vector2i(272, 281), Vector2i(284, 278)],
		"PorchPost": [Vector2i(247, 264), Vector2i(253, 263)]}
	for part: String in feet:
		var points := painted_vertices(exterior.get_node(part))
		var gap := 0.0
		for texel: Vector2i in feet[part]:
			if not points.has(texel):
				gap = INF
				break
			var point: Vector3 = points[texel]
			gap = maxf(gap, absf(point.y - ground_height(point, deck)))
		check(gap <= 0.01, "%s painted feet meet the plank tops (largest gap %.4f)" % [part, gap])

func doorway_obstruction(exterior: Node3D, start: Vector3, finish: Vector3) -> String:
	for surface: MeshInstance3D in exterior.faces:
		if not surface.is_visible_in_tree():
			continue
		var a := surface.to_local(start)
		var b := surface.to_local(finish)
		if surface.get_aabb().grow(0.001).intersects_segment(a, b) == null:
			continue
		var tris := surface.mesh.get_faces()
		for i in range(0, tris.size(), 3):
			if Geometry3D.segment_intersects_triangle(a, b, tris[i], tris[i+1], tris[i+2]) != null:
				return String(surface.name)
	return ""

func check_street_door(world: Node3D, exterior: Node3D, lines: Dictionary) -> void:
	var center: Vector3 = world.mapping.world_at(STATE.DOOR)
	var west := exterior.get_node_or_null("DoorJambWest") as MeshInstance3D
	var east := exterior.get_node_or_null("DoorJambEast") as MeshInstance3D
	if west != null and east != null:
		var west_inner := west.to_global(Vector3(west.get_aabb().end.x, 0, 0))
		var east_inner := east.to_global(Vector3(east.get_aabb().position.x, 0, 0))
		var left: Vector2 = world.mapping.to_pixel(west_inner)
		var right: Vector2 = world.mapping.to_pixel(east_inner)
		check(left.distance_to(Vector2(STATE.DOOR_LEFT, STATE.DOOR.y)) < 3.0 and right.distance_to(Vector2(STATE.DOOR_RIGHT, STATE.DOOR.y)) < 3.0,
			"visible doorposts frame both edges of the playable door band")
	else:
		check(false, "two visible jambs frame the playable door")
	var blocked := ""
	for x in [-0.18, 0.0, 0.18]:
		for y in [0.16, 0.43, 0.69]:
			var sample := center + Vector3(x, y, 0)
			blocked = doorway_obstruction(exterior, sample + Vector3.BACK * 0.35, sample + Vector3.FORWARD * 0.23)
			if not blocked.is_empty():
				break
		if not blocked.is_empty():
			break
	check(blocked.is_empty(), "real doorway has a clear passage at Lilita's feet, chest, and head (blocker '%s')" % blocked)
	var original: Vector2 = village.player.position
	var street: bool = world.street_view
	var weather_id: int = world.weather.current
	var forecast: Array = world.weather.upcoming.duplicate()
	world.street_view = true
	world.weather.upcoming.assign([WEATHER.Kind.CLEAR, WEATHER.Kind.RAIN, weather_id])
	for at: Vector3 in [Vector3(-9.35, 0, -2.03), Vector3(-8.31, 0, -2.06)]:
		world.preview_next_weather()
		village.player.position = world.mapping.to_pixel(at)
		world.update_view(0.0)
		var camera: Camera3D = world.camera
		var scale_to_1280 := 1280.0 / camera.get_viewport().get_visible_rect().size.x
		for label: String in lines:
			var a := camera.unproject_position(lines[label][0])
			var b := camera.unproject_position(lines[label][1])
			var rise := absf(a.y - b.y) * scale_to_1280
			check(rise <= 1.25 and absf(a.x-b.x)*scale_to_1280 > 28.0, "%s at X %.2f is horizontal in the street view (%.2f px over visible edge)" % [label, at.x, rise])
		blocked = doorway_obstruction(exterior, camera.global_position, center + Vector3(0, 0.39, -0.04))
		check(blocked.is_empty(), "street view at X %.2f in weather %d sees inside the doorway (blocker '%s')" % [at.x, world.weather.current, blocked])
	world.preview_next_weather()
	world.weather.upcoming.assign(forecast)
	world.street_view = street
	village.player.position = original
	world.update_view(0.0)

func ground_height(point: Vector3, triangles: PackedVector3Array) -> float:
	var top := Vector3(point.x, 3.0, point.z)
	var bottom := Vector3(point.x, -2.0, point.z)
	var height := -INF
	for index in range(0, triangles.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(top, bottom, triangles[index], triangles[index + 1], triangles[index + 2])
		if hit != null:
			height = maxf(height, hit.y)
	return height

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
	check(village.story_npcs.ordered_steps.size() == 4 and guard.lines.is_empty() and guard.speakers.is_empty(), "the plan supplies four AVG steps; guard independently uses a catalog notice button")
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
	var soldier: Resource = village.town_dialogue_at(&"npc_guard_stay")
	check(soldier.npc_id == &"npc_guard_stay" and soldier.repeat_hint == "队长带队出去还没回，村口我们顶着，别走太远。", "soldier NPC ID and repeat hint match the dialogue table verbatim")

func run() -> void:
	var save_path := ProjectSettings.globalize_path(test_save_path)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	make_village()
	check_dialogue_copy()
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
	await walk_to(STATE.WORKBENCH)
	check(village.player.position.distance_to(STATE.WORKBENCH) < 2.0, "real WASD reaches the workbench footpoint")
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
	check_ground_contact(world)
	var captain := world.town_markers[&"V01"] as Sprite3D
	var captain_label := captain.get_node("Nameplate") as Label3D
	world.update_town_markers(0.0)
	check(not captain.visible and world.town_markers[&"V02"].visible and world.town_markers[&"soldier"].visible, "fresh outdoor scene shows the villager and guard from the start")
	var gate_anchor: Vector3 = world.mapping.anchors["Runegate"]
	check(world.mapping.world_at(village.town_dialogue_at(&"npc_guard_stay").location).distance_to(gate_anchor + Vector3(0.84, 0, 0.73)) < 0.02, "guard is stationed southeast of the V2 fog gate")
	check_locked(&"V02", "队长在西北边的药屋，你先去找他。")
	check_locked(&"npc_guard_stay", "东边先别去，有事先问村里的乡亲。")
	step_at(Vector2(341, 280), 0.12)
	for id: StringName in [&"V01", &"V02", &"V03", &"V04"]:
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
	check(is_equal_approx(world.cottage_art.lamp.omni_range, 2.6) and is_equal_approx(world.cottage_art.lamp.light_energy, 1.15 * village.cottage.interior_t), "warm light range and transition energy match the specification")
	check(world.camera.fov == fov and world.walker_card.scale.y == scale_y and not world.street_view, "FOV, scale.y and street_view stay frozen")
	step_at(Vector2(341, 220), 0.15)
	village.village_view._process(0.0)
	check(is_equal_approx(village.cottage.mask_alpha(), 0.545), "mask stays at entry-time alpha even after night changes")
	for face: MeshInstance3D in world.cottage_art.exterior.faces:
		check(not face.visible and is_zero_approx(face.get_instance_shader_parameter("card_opacity")), "outdoor art disappears indoors: " + str(face.name))
	check(is_equal_approx(world.cottage_art.interior_front.modulate.a, 0.28) and world.cottage_art.lamp.visible and world.cottage_art.exit_beacon.visible, "interior front wall reaches 0.28, lamp and exit beacon are visible")
	check(world.cottage_art.foundation.visible and world.cottage_art.foundation.modulate.a == 1.0, "the foundation and contact shadow are visible at full interior opacity")
	check(not world.lens.dof_blur_near_enabled and not world.lens.dof_blur_far_enabled and is_zero_approx(world.lens.dof_blur_amount),
		"indoor camera bypasses outdoor depth of field for painted slices")
	var span: PackedVector2Array = world.cottage_art.project_hull(world.camera)
	for material: ShaderMaterial in world.weather.cutaway_materials:
		check(material.get_shader_parameter("shelter_hull") == span and material.get_shader_parameter("shelter_amount") == 1.0,
			"active weather clips to the projected indoor cutaway only")
	world.scenery.set_snow_cover(1.0)
	check(world.scenery.snow_receivers[0].material_overlay == world.scenery.snow_surface
		and world.scenery.snow_surface.render_priority < world.cottage_art.foundation.render_priority
		and world.scenery.snow_surface.render_priority < world.cottage_art.base.render_priority,
		"winter snow still covers outdoor terrain but composites before the room")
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
	step_at(STATE.WORKBENCH, 0.13)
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
	check(world.cottage_art.stone_support.visible and world.cottage_art.door_step.visible, "stone support and door treads appear indoors")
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
	check(book.position == book_position and book.get_node("Nameplate").text == "药台", "dormant Raziel is fixed and named 药台")
	check(book.get_node("Nameplate").modulate == Color("#fff3de"), "targeted dormant book has the proximity highlight")
	check(village.town_dialogue_at(&"V01").location == STATE.CAPTAIN and village.town_dialogue_at(&"V04").location == STATE.WORKBENCH, "both indoor interaction points match the cottage layout")
	var hull := world.cottage_art.project_hull(world.camera) as PackedVector2Array
	var twice_area := 0.0
	for i in hull.size():
		twice_area += hull[i].cross(hull[(i + 1) % hull.size()])
	check(hull.size() == 6 and twice_area > 0.0, "six-vertex hull winding matches the mask shader")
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
	check(not village.entry_select_ui.visible and not village.town_notice.visible and village.town_speech.npc_id == "npc_guard_stay" and village.town_speech.message == "外面危险，现在千万别出去。", "F at fog gate before V02 gives the guard bubble")
	key(&"alchemy")
	check(village.workbench_ui.visible and not village.town_done(&"V04"), "outdoor Q opens the workshop before V04")
	village.workbench_ui.close()
	complete_both_ways(&"V02")
	check_repeat(&"V02")
	check_locked(&"V03", "从东边雾门出去，去近郊补齐草药再回来。")
	step_at(village.GATE + Vector2.DOWN * 200.0, 0.12)
	step_at(village.town_dialogue_at(&"npc_guard_stay").location, 0.12)
	check(village.town_speech.message == "雾门外路不好走，备齐东西再去采药。", "pre-V03 guard proximity uses stage copy")
	step_at(village.GATE, 0.12)
	key(&"interact")
	check(village.entry_select_ui.visible, "V02 opens fog-gate preparation")
	world.update_town_markers(0.0)
	check(not world.town_gate_badge.visible, "departure configuration suppresses the fog-gate objective marker")
	village.entry_select_ui.close()
	world.update_town_markers(0.0)
	check(world.town_gate_badge.visible and world.town_gate_marker.text == "雾门", "ordinary fog gate reuses the icon and shows a plain label outside modals")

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
	step_at(village.GATE + Vector2.DOWN * 200.0, 0.12)
	village.village_view.set_process(false)
	check(village.town_captain_post == &"V03", "returning from C01 places the captain on the east road")
	complete_both_ways(&"V03")
	check(village.town_captain_post == &"V03", "the captain holds his post after the V03 dialogue")
	step_at(village.GATE + Vector2.DOWN * 200.0, 0.12)
	step_at(village.town_dialogue_at(&"npc_guard_stay").location, 0.12)
	check(village.town_candidate == &"npc_guard_stay" and village.town_speech.message == "队长马上带人出村，村口我来守。" and village.town_speech.age == 0.0, "guard acknowledges the captain is still on duty after V03")
	village.update_town(0.1)
	check(village.town_speech.age > 0.0, "standing by the guard does not retrigger his bubble")
	key(&"interact")
	check(village.town_speech.message == "队长马上带人出村，村口我来守。", "guard interaction agrees with his proximity copy while the captain is present")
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
	var before: Dictionary = village.profile_store.snapshot()
	step_at(STATE.WORKBENCH, 0.13)
	key(&"interact")
	if village._town_menu_open():
		var choices: PopupMenu = village.town_interaction_menu
		choices.hide()
		choices.id_pressed.emit(1)
	check(village.workbench_ui.visible and village.profile_store.snapshot() == before and village.town_dialogue_ready(&"V04"), "choosing the workshop at V04 preserves the pending teaching conversation")
	village.workbench_ui.close()
	complete(&"V04", false)
	await process_frame
	check(village.workbench_ui.visible and village.profile_store.recipe_state("recipe_burst") != "found", "V04 opens the furnace without teaching a retired item")
	check(not village.profile_store.has_crafted_skill("sk_thunder_salt") and village.workbench_ui.get_node("%Brew").disabled, "teaching leaves discovery and first brew to the player")
	key(&"ui_cancel")
	check(village.workbench_ui.visible, "deferred workbench ignores residual Esc")
	village.update_town(0.201)
	key(&"ui_cancel")
	check(not village.workbench_ui.visible, "workbench accepts Esc after 0.2 s")
	village.profile_store.restore(before)
	step_at(Vector2(341, 218), 0.0)
	complete(&"V04", true)
	await process_frame
	check(not village.workbench_ui.visible and village.town_notice.remaining == 2.2 and not village.profile_store.has_crafted_skill("sk_thunder_salt"), "V04 skip shows a 2.2 s hint and leaves the skill undiscovered")
	check(village.profile_store.material_count("dew") == 1 and village.profile_store.material_count("fire_powder") == 1, "normal and skipped V04 never duplicate first-clear materials")
	step_at(STATE.WORKBENCH, 0.13)
	var finished_story: Dictionary = village.profile_store.snapshot()
	key(&"interact")
	check(village.workbench_ui.visible and village.profile_store.snapshot() == finished_story, "F still opens the workbench after teaching without granting a second reward")
	village.workbench_ui.close()
	key(&"alchemy")
	check(village.workbench_ui.visible, "Q can open workbench manually after V04 skip")
	village.workbench_ui.close()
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
	village.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	print("TOWN_COTTAGE_SMOKE: %d passed, %d failed" % [passes, failures])
	quit(0 if failures == 0 else 1)
