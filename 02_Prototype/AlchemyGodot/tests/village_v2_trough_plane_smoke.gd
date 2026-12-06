extends SceneTree

const TROUGH := preload("res://scripts/village_v2_stone_trough.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(pass_check: bool, message: String) -> void:
	checks += 1
	if not pass_check:
		failures += 1
		push_error(message)


func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	var field = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(field)
	await physics_frame
	var view: Node = field.village_view
	var layout: Node3D = view.world_view.scenery.full_layout
	var specs := {
		"StoneTrough": [Vector3(-5.88, 0.0, 5.49), 0.98],
		"SouthTrough": [Vector3(-3.83, 0.0, 6.04), 0.84],
	}
	for id: String in specs:
		var trough := layout.get_node("FarmProps/" + id) as TROUGH
		if trough == null:
			check(false, id + " should be an authored trough")
			continue
		var center: Vector3 = specs[id][0]
		var length: float = specs[id][1]
		check(trough.position.is_equal_approx(center) and is_equal_approx(trough.rotation_degrees.y, -23.0),
				id + " visual origin and yaw must retain the existing placement")
		var blocker := layout.get_node("FarmProps/" + id + "Body") as StaticBody3D
		var shape := blocker.get_child(0).shape as BoxShape3D
		check(shape.size.is_equal_approx(Vector3(length, length * 0.24, length * 0.32))
				and blocker.position.is_equal_approx(center + Vector3.UP * shape.size.y * 0.5)
				and is_equal_approx(blocker.rotation.y, trough.rotation.y),
				id + " collision volume, center and orientation must not change")
		check(not trough.has_node("Card") and layout.landmark_facets.has(trough), id + " is not a bent card; shares grouped fade")
		var rim_y := length * trough.rim_height_fraction
		var water_y := length * trough.water_height_fraction
		var surface := trough.get_node("Liquid") as MeshInstance3D
		var water_points := vertices(trough.facets["WaterSurface"])
		check(water_points.size() == 6 and rim_y > water_y, id + " has a recessed rectangular water plane")
		check(surface.has_meta("projected_world_card"), id + " retains its reflection registration")
		for point: Vector3 in water_points:
			check(is_equal_approx(trough.to_global(point).y, center.y + water_y),
					id + " water vertices share one world-space elevation")
		for i in range(4):
			var stone_points := vertices(trough.facets["StoneRim%d" % i])
			var lining_points := vertices(trough.facets["BasinLining%d" % i])
			var rim_is_flat := stone_points.size() == 6
			for vertex: Vector3 in stone_points:
				rim_is_flat = rim_is_flat and is_equal_approx(vertex.y, rim_y)
			check(rim_is_flat, id + " stone coping is flat and welded around the water")
			for p: Vector3 in water_points:
				if lining_points.has(p):
					check(is_equal_approx(p.y, water_y), id + " lining meets the water without gaps")
		var shadow := trough.get_node("ContactShadow") as Sprite3D
		check(shadow != null and shadow.visible, id + " has the authored local contact shadow")
		check(trough.get_node("StableShadow").cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				and not surface.material_override.shader.code.contains("instance uniform"),
				id + " water batch avoids a per-face shader buffer and never casts a water shadow")
		var water_material := surface.material_override as ShaderMaterial
		check(is_equal_approx(float(water_material.get_shader_parameter("snow_slope_threshold")), 1.0),
				id + " liquid does not accumulate roof snow")
	print("FARM_TROUGH rigid planes %d/%d" % [checks - failures, checks])
	quit(int(failures > 0))


func vertices(facet: Dictionary) -> PackedVector3Array:
	var points := PackedVector3Array()
	for triangle: PackedVector3Array in facet.triangles:
		points.append_array(triangle)
	return points
