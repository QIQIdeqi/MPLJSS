extends SceneTree

const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const VIEW := preload("res://scripts/hd_village_view.gd")

var failures := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		failures += 1
		printerr("FAIL ", msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := load("res://scenes/village.tscn") as PackedScene
	var village := scene.instantiate()
	root.add_child(village)
	await process_frame
	await process_frame

	if village.village_view == null:
		village.village_view = VIEW.new()
		village.add_child(village.village_view)
		village.village_view.attach(village)
	village.village_view.set_process(false)
	var hd: Node3D = village.village_view.world_view
	var house: HdVillageHouse3D = hd.get_node("VillageProps/SouthHomes/House3D_1012_565")
	_check(house != null, "House3D_1012_565 node exists")
	_check(house.get_node_or_null("Body") != null, "Body child exists")
	_check(house.get_node_or_null("Eave") != null, "Eave child exists")
	_check(house.get_node_or_null("Base") != null, "Base child exists")
	_check(house.get_node_or_null("ShadowProxy") != null, "ShadowProxy child exists")
	_check(house.body_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Body cast_shadow OFF")
	_check(house.eave_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Eave cast_shadow OFF")
	_check(house.base_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Base cast_shadow OFF")
	_check(house.shadow_proxy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "ShadowProxy SHADOWS_ONLY")

	var cam: Camera3D = hd.camera
	var body_h: float = 0.73 * hd.walker_card.scale.y

	# 1. South under-eave void (1012, 595): building is behind player -> no occlusion
	village.player.position = Vector2(1012, 595)
	hd.update_view(0.0)
	_check(not house.is_occluding_target(cam.global_position, hd.walker_card.global_position, body_h),
		"Under-eave south (1012, 595) does not trigger occlusion")
	_check(is_equal_approx(house.current_opacity, 1.0), "Opacity stays 1.0 under eave")

	# 2. East side open space beside hanging sign (1120, 565) -> sign excluded from AABB
	village.player.position = Vector2(1120, 565)
	hd.update_view(0.0)
	_check(not house.is_occluding_target(cam.global_position, hd.walker_card.global_position, body_h),
		"East side beside hanging sign does not trigger occlusion")

	# 3. North behind house (1012, 406) -> occluding, converges to 0.25 on all 3 visible parts
	village.player.position = Vector2(1012, 406)
	hd.update_view(0.0)
	_check(house.is_occluding_target(cam.global_position, hd.walker_card.global_position, body_h),
		"Behind house north (1012, 406) triggers occlusion")
	for _i in 30:
		hd.update_view(0.05)
	_check(absf(house.current_opacity - 0.25) < 0.01, "Opacity converges to 0.25 behind house")
	for part: MeshInstance3D in [house.body_mesh, house.eave_mesh, house.base_mesh]:
		var op: float = float(part.get_instance_shader_parameter("card_opacity"))
		_check(absf(op - 0.25) < 0.01, "%s card_opacity synced to 0.25" % part.name)

	# 4. Finite segment check: house behind target along ray should NOT hit
	var feet_front := TERRAIN.world_at(Vector2(1012, 620))
	var eye_front := feet_front + Vector3(0.0, 1.2, 2.5)
	_check(not house.is_occluding_target(eye_front, feet_front, body_h),
		"Finite segment does not hit house behind target")

	# 5. Leave occlusion zone -> recovers smoothly to 1.0
	village.player.position = Vector2(1012, 606)
	for _i in 40:
		hd.update_view(0.05)
	_check(absf(house.current_opacity - 1.0) < 0.01, "Opacity recovers to 1.0 after leaving")

	village.queue_free()
	await process_frame
	await process_frame
	print("HOUSE3D_OCCLUSION_SMOKE_DONE failures=", failures)
	quit(0 if failures == 0 else 1)
