extends SceneTree

const SCENE := preload("res://scenes/village_v2_whitebox.tscn")

var village: Node3D
var walker: CharacterBody3D
var checks := 0
var failures := 0
var peak := 0.0
var lowest := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0).timeout.connect(_timed_out)
	village = SCENE.instantiate()
	village.full_village_enabled = false
	root.add_child(village)
	current_scene = village
	walker = village.get_node("Walker")
	await _frames(8)

	# 1. Walker settles on Block 1 SW ground
	var capsule: CapsuleShape3D = village.get_node("Walker/Collision").shape
	_check(is_equal_approx(capsule.height, 0.80) and walker.is_on_floor(), "0.80u capsule settles on Block 1 ground")

	# 2. SouthwestRiverbank module & 3 shared seam Marker3D anchors
	var sw := village.get_node("SouthwestRiverbank")
	for anchor_name in ["Anchor_WestBridgeSW", "Anchor_SouthBridgeSW", "Anchor_WatermillBase"]:
		var m := sw.get_node_or_null("Anchors/" + anchor_name) as Marker3D
		_check(m != null, "seam anchor exists: " + anchor_name)
		if m != null:
			print("SEAM_ANCHOR %s = %s" % [anchor_name, m.global_position])

	var house := sw.get_node("ForegroundL4/SWCornerHouse") as Node3D
	var house_full := house.get_node("corner") as MeshInstance3D
	var contact := house.get_node("ContactShadow") as MeshInstance3D
	var se_canopy := sw.get_node("ForegroundL4/SECanopyFoot/oak_b") as MeshInstance3D
	var scarecrow := sw.get_node("PropsL3/Scarecrow/scarecrow") as MeshInstance3D
	_check(sw.find_children("*", "Sprite3D", true, false).is_empty(), "no 2D environment proxies")
	for part: MeshInstance3D in [house_full, se_canopy, scarecrow]:
		_check(part.get_aabb().get_volume() > .01 and part.mesh.has_meta("solid_cells")
				and part.get_parent().has_node("Footprint"), "visible solid and base " + part.name)
	_check(village.has_node("AlpineRange/DistantFirs"), "mountain meshes and distant firs present")
	var crop_count := 0
	var bush_count := 0
	for child in sw.get_node("PropsL3").get_children():
		if child.has_node("cabbage"):
			crop_count += 1
			_check(is_equal_approx(child.position.y, .038) and not child.has_node("Footprint"), "walkable planted cabbage")
		if child.name.begins_with("BankBush") and child.has_node("bush"):
			bush_count += 1
			_check(child.has_node("ContactShadow") and not child.has_node("Footprint"), "bank bush shadow and clearance")
	_check(crop_count == 9 and bush_count == 4, "nine crops and four bushes")
	for prop_path in ["PropsL3/Barrels", "PropsL3/StoneTrough", "PropsL3/FlowerBedA", "PropsL3/FlowerBedB", "ForegroundL4/SECanopyFoot"]:
		var shadow := sw.get_node(prop_path + "/ContactShadow") as MeshInstance3D
		_check(shadow.mesh is PlaneMesh and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"only contact shading is projected to the floor at " + prop_path)

	var camera: Camera3D = village.get_node("Camera")
	var street_pitch := rad_to_deg(atan2(2.90, 6.24))
	_check(camera.current and village.street_mode and is_equal_approx(camera.fov, 47.0)
		and absf(camera.rotation_degrees.x + street_pitch) < 0.25, "opens in legacy street follow camera")
	var overlay: TextureRect = village.get_node("HUD/Reference")
	_check(not overlay.visible and overlay.texture != null, "overlay hidden & texture ready")
	var original_focus: Vector3 = village.camera_focus
	await _key(KEY_O)
	await _frames(3)
	_check(overlay.visible and village.street_mode
		and village.camera_focus.distance_to(original_focus) < 0.03, "O enables overlay without changing focus")
	await _key(KEY_O)
	await _frames(3)
	_check(not overlay.visible and village.street_mode, "O hides overlay without changing mode")
	var foot_before := walker.position
	await _key(KEY_V)
	await _key(KEY_V, true)
	await _frames(4)
	_check(not village.street_mode and is_equal_approx(camera.fov, 38.0)
		and absf(camera.rotation_degrees.x + 33.5) < 0.25
		and walker.position.distance_to(foot_before) < 0.02, "V selects schematic, ignores echo, preserves feet")
	await _key(KEY_V)
	await _frames(4)
	_check(village.street_mode and is_equal_approx(camera.fov, 47.0), "V returns to street follow camera")

	# 5. Walkability: garden -> SW corner house behind (test Guardrail 1 smooth fade) -> restore
	await _drive(3.65, Vector3.AXIS_Z)
	await _drive(-7.75, Vector3.AXIS_X)
	await _frames(32)
	_check(absf(coverage(house_full) - .28) < .02, "whole house smoothly fades behind the player")
	_check(contact.visible and contact.material_override == null, "contact stays fixed during fade")
	await _drive(-5.4, Vector3.AXIS_X)
	await _frames(35)
	_check(coverage(house_full) > .98, "whole house restores after leaving")

	# 6. Bidirectional bridgehead tests (South Arch Bridge ramp & West Flat Bridge approach)
	await _drive(3.65, Vector3.AXIS_Z)
	await _drive(-0.60, Vector3.AXIS_X)
	await _drive(0.10, Vector3.AXIS_X)
	_check(walker.position.x > -0.05 and peak > 0.08, "South bridge SW ramp climbs cleanly")
	await _drive(-1.5, Vector3.AXIS_X)
	_check(walker.position.x < -1.4 and absf(walker.position.y) < 0.05, "South bridge SW ramp descends cleanly")

	# Also test SECanopy foreground fade
	await _drive(3.85, Vector3.AXIS_Z)
	await _drive(-0.95, Vector3.AXIS_X)
	await _frames(32)
	_check(absf(coverage(se_canopy) - .28) < .02, "canopy smoothly fades")

	# Toggle back to schematic view & reset
	await _key(KEY_V, false)
	await _frames(3)
	_check(not village.street_mode and is_equal_approx(camera.fov, 38.0), "V returns to schematic calibration camera")
	await _key(KEY_R)
	await _frames(5)
	_check(walker.position.distance_to(Vector3(-5.2, 0.0, 2.3)) < 0.08, "R returns walker to Block 1 spawn")

	print("village_v2_whitebox_smoke: %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)


func coverage(part: MeshInstance3D) -> float:
	var mat := part.material_override as ShaderMaterial
	return float(mat.get_shader_parameter("card_opacity")) if mat.shader == preload("res://scripts/hd2d/voxel.gd").FADE else 1.0


func _drive(destination: float, axis: int) -> void:
	var direction := signf(destination - walker.position[axis])
	peak = walker.position.y
	lowest = peak
	var heading := Vector3.ZERO
	heading[axis] = direction
	_set_heading(heading)
	for tick in range(210):
		await physics_frame
		await process_frame
		peak = maxf(peak, walker.position.y)
		lowest = minf(lowest, walker.position.y)
		if (destination - walker.position[axis]) * direction <= 0.03:
			_set_heading(Vector3.ZERO)
			await _frames(4)
			return
	_set_heading(Vector3.ZERO)
	_check(false, "axis %d to %.2f got %s" % [axis, destination, walker.position])


func _set_heading(world_heading: Vector3) -> void:
	var strengths := [-world_heading.x, world_heading.x, -world_heading.z, world_heading.z]
	var actions := ["move_left", "move_right", "move_up", "move_down"]
	for index in range(actions.size()):
		if strengths[index] > 0.0:
			Input.action_press(actions[index], strengths[index])
		else:
			Input.action_release(actions[index])


func _frames(count: int) -> void:
	for tick in range(count):
		await physics_frame
		await process_frame


func _key(code: Key, is_echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.echo = is_echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
	if not is_echo:
		var release := event.duplicate() as InputEventKey
		release.pressed = false
		Input.parse_input_event(release)
		Input.flush_buffered_events()
		await process_frame


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)


func _timed_out() -> void:
	push_error("Village smoke timed out")
	quit(1)
