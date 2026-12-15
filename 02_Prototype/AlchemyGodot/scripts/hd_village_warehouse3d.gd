extends Node3D
class_name HdVillageWarehouse3D

const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const SNOW_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const HOUSE_3D := preload("res://scripts/hd_village_house3d.gd")

const ATLAS_PNG_PATH := "res://art/village_hd/warehouse_3d_atlas.png"
const SNOW_MASK_PNG_PATH := "res://art/village_hd/warehouse_3d_snow_mask.png"
const ATLAS_JSON_PATH := "res://art/village_hd/warehouse_3d_atlas.json"

const DEFAULT_HEIGHT := 2.40
const DEFAULT_YAW_DEG := -32.0
const FADE_TARGET := 0.25
const SNOW_SLOPE_THRESHOLD := 0.38
const CONTACT_SHADOW_COLOR := Color(0.18, 0.14, 0.11, 0.25)

var roof_front_pivot: Node3D
var roof_back_pivot: Node3D
var roof_front_mesh: MeshInstance3D
var roof_back_mesh: MeshInstance3D
var front_left_wall_mesh: MeshInstance3D
var front_right_wall_mesh: MeshInstance3D
var front_lintel_mesh: MeshInstance3D
var back_wall_mesh: MeshInstance3D
var right_wall_mesh: MeshInstance3D
var left_wall_mesh: MeshInstance3D

var base_mesh: MeshInstance3D
var cargo_recess_root: Node3D
var cargo_recess_mesh: MeshInstance3D
var hoist_arm_root: Node3D
var hoist_arm_mesh: MeshInstance3D
var shadow_proxy: MeshInstance3D

var warehouse_material: ShaderMaterial
var atlas_texture: Texture2D
var snow_mask_texture: Texture2D
var manifest_data: Dictionary = {}

# Explicit top-surface triangle vertex counts (first N vertices of each roof mesh are roof top slope)
var roof_top_vertex_counts: Dictionary = {}

var part_boxes: Array[Dictionary] = []
var occluder_meshes: Array[MeshInstance3D] = []
var part_opacities: Dictionary = {}
var current_opacity := 1.0

# Cached key local dimensions for smoke inspection
var door_half_width := 0.36
var door_height := 0.90
var front_z := -0.24
var back_z := -1.32
var flat_foundation := false

func setup(
	anchor_pixel: Vector2 = Vector2(754, 184),
	target_height: float = DEFAULT_HEIGHT,
	yaw_deg: float = DEFAULT_YAW_DEG,
	tint: Color = Color.WHITE,
	on_flat_site: bool = false
) -> ShaderMaterial:
	flat_foundation = on_flat_site
	position = Vector3.ZERO if flat_foundation else TERRAIN.world_at(anchor_pixel)
	rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	var scale_h := target_height / DEFAULT_HEIGHT
	var hw := 0.64 * scale_h           # half width (1.28u wide)
	var z_front := -0.24 * scale_h     # retreated north to keep BarnCart & north road clear
	var z_back := -1.32 * scale_h      # depth 1.08u
	var depth := z_front - z_back
	var base_y := 0.24 * scale_h
	var eaves_y := 1.14 * scale_h
	var ridge_y := 1.88 * scale_h      # rises clearly above Workshop3D (1.38u) & FogGate (1.12u)
	var wall_t := 0.10 * scale_h
	var roof_t := 0.095 * scale_h
	var over_x := 0.18 * scale_h
	var over_z := 0.16 * scale_h

	door_half_width = 0.34 * scale_h
	door_height = 0.88 * scale_h
	front_z = z_front
	back_z = z_back

	atlas_texture = _load_texture(ATLAS_PNG_PATH, true)
	snow_mask_texture = _load_texture(SNOW_MASK_PNG_PATH, false)
	manifest_data = _load_manifest()
	var faces: Dictionary = manifest_data.get("faces", {})

	warehouse_material = _create_warehouse_material(atlas_texture, snow_mask_texture, tint)

	var st_shadow := SurfaceTool.new()
	st_shadow.begin(Mesh.PRIMITIVE_TRIANGLES)

	var uv_roof_front := _get_rect(faces, "roof_front")
	var uv_roof_back := _get_rect(faces, "roof_back")
	var uv_front_wall := _get_rect(faces, "front_wall")
	var uv_side_wall := _get_rect(faces, "side_wall")
	var uv_door := _get_rect(faces, "door_plank")
	var uv_hoist_top := _get_rect(faces, "hoist_beam_top")
	var uv_cargo := _get_rect(faces, "cargo_sacks")
	var uv_recess := _get_rect(faces, "recess_wall")
	var uv_hoist_sack := _get_rect(faces, "hoist_sack")
	var uv_loft := _get_rect(faces, "loft_window")
	var uv_under := _get_rect(faces, "timber_underside")
	var uv_stone := _get_rect(faces, "stone_base")

	# The shingled slopes share the original winding for the directional snow mask.
	var rise := ridge_y - eaves_y
	var slope_angle := atan2(rise, hw) # ~49.1 deg -> cos = 0.654 >= 0.51
	var slope_len := sqrt((hw + over_x) * (hw + over_x) + (rise * (hw + over_x) / hw) * (rise * (hw + over_x) / hw))
	var roof_span_z := depth + over_z * 2.0
	var roof_mid_z := (z_front + z_back) * 0.5

	roof_front_pivot = Node3D.new()
	roof_front_pivot.name = "RoofFrontPivot"
	roof_front_pivot.position = Vector3(0.0, ridge_y, roof_mid_z)
	roof_front_pivot.rotation.z = -slope_angle
	add_child(roof_front_pivot)

	roof_front_mesh = _build_roof_slope_mesh(
		"RoofFrontMesh", slope_len, roof_t, roof_span_z, true,
		uv_roof_front, uv_under, uv_hoist_top,
		st_shadow, roof_front_pivot.transform
	)
	roof_front_pivot.add_child(roof_front_mesh)

	roof_back_pivot = Node3D.new()
	roof_back_pivot.name = "RoofBackPivot"
	roof_back_pivot.position = Vector3(0.0, ridge_y, roof_mid_z)
	roof_back_pivot.rotation.z = slope_angle
	add_child(roof_back_pivot)

	roof_back_mesh = _build_roof_slope_mesh(
		"RoofBackMesh", slope_len, roof_t, roof_span_z, false,
		uv_roof_back, uv_under, uv_hoist_top,
		st_shadow, roof_back_pivot.transform
	)
	roof_back_pivot.add_child(roof_back_mesh)

	# 2. Front wall split into 3 occluders bypassing the open barn doorway (doors bound to left/right wall parts)
	front_left_wall_mesh = _build_front_side_wall(
		"FrontLeftWallMesh", -hw, -door_half_width, z_front, base_y, door_height, wall_t,
		true, uv_front_wall, uv_door, uv_under, st_shadow
	)
	add_child(front_left_wall_mesh)

	front_right_wall_mesh = _build_front_side_wall(
		"FrontRightWallMesh", door_half_width, hw, z_front, base_y, door_height, wall_t,
		false, uv_front_wall, uv_door, uv_under, st_shadow
	)
	add_child(front_right_wall_mesh)

	front_lintel_mesh = _build_front_lintel_and_gable(
		hw, door_half_width, z_front, door_height, eaves_y, ridge_y, wall_t, scale_h,
		uv_front_wall, uv_loft, uv_under, st_shadow
	)
	add_child(front_lintel_mesh)

	# 3. Back, Right (clean east facade, NO SideLeanTo!), and Left solid walls
	back_wall_mesh = _build_back_wall(hw, z_back, base_y, eaves_y, ridge_y, wall_t, uv_side_wall, uv_under, st_shadow)
	add_child(back_wall_mesh)

	# At the outer face of a thick wall, the pitched roof is lower than
	# the centreline eave. Keep the top board just below the shingles.
	var wall_top := eaves_y - (rise / hw) * wall_t * 0.5 - 0.002 * scale_h
	right_wall_mesh = _build_side_wall("RightWallMesh", hw, z_front, z_back, base_y, wall_top, wall_t, true, uv_side_wall, uv_under, st_shadow)
	add_child(right_wall_mesh)

	left_wall_mesh = _build_side_wall("LeftWallMesh", -hw, z_front, z_back, base_y, wall_top, wall_t, false, uv_side_wall, uv_under, st_shadow)
	add_child(left_wall_mesh)

	# 4. Always-visible grounded cobblestone Base (not in occlusion part_boxes)
	base_mesh = _build_grounded_base(hw, door_half_width, z_front, z_back, base_y, wall_t, uv_stone, st_shadow)
	add_child(base_mesh)

	# 5. Always-visible shallow CargoRecess (dark recessed bay + stacked cream-buff grain sacks, snow_mask BLACK)
	cargo_recess_root = Node3D.new()
	cargo_recess_root.name = "CargoRecess"
	add_child(cargo_recess_root)
	cargo_recess_mesh = _build_cargo_recess(door_half_width, z_front, door_height, scale_h, uv_recess, uv_cargo, st_shadow)
	cargo_recess_root.add_child(cargo_recess_mesh)

	# 6. Always-visible West HoistArm (beam top snow WHITE, rope & hanging tied sack snow BLACK; clears Crates & Lantern)
	hoist_arm_root = Node3D.new()
	hoist_arm_root.name = "HoistArm"
	add_child(hoist_arm_root)
	hoist_arm_mesh = _build_hoist_arm(hw, z_front, eaves_y, ridge_y, scale_h, uv_hoist_top, uv_under, uv_hoist_sack, st_shadow)
	hoist_arm_root.add_child(hoist_arm_mesh)

	# 7. SHADOWS_ONLY proxy
	shadow_proxy = MeshInstance3D.new()
	shadow_proxy.name = "ShadowProxy"
	shadow_proxy.mesh = st_shadow.commit()
	var proxy_mat := StandardMaterial3D.new()
	proxy_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	proxy_mat.albedo_texture = atlas_texture
	proxy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	proxy_mat.alpha_scissor_threshold = 0.46
	shadow_proxy.material_override = proxy_mat
	shadow_proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow_proxy)

	# 8. Per-part tight occlusion boxes (ONLY roofs + solid walls/doors; doorway middle open; CargoRecess/HoistArm/Base excluded)
	var roof_front_aabb := AABB(Vector3(0.0, -roof_t - 0.02, -roof_span_z * 0.5), Vector3(slope_len, roof_t + 0.05, roof_span_z))
	var roof_back_aabb := AABB(Vector3(-slope_len, -roof_t - 0.02, -roof_span_z * 0.5), Vector3(slope_len, roof_t + 0.05, roof_span_z))
	var front_left_wall_aabb := AABB(
		Vector3(-hw - 0.02, base_y, z_front - wall_t * 0.6),
		Vector3((hw - door_half_width) + 0.03, door_height - base_y, wall_t * 1.4)
	)
	var front_left_door_aabb := AABB(
		Vector3(-door_half_width - 0.24 * scale_h, 0.04, z_front),
		Vector3(0.26 * scale_h, door_height, 0.24 * scale_h)
	)
	var front_right_wall_aabb := AABB(
		Vector3(door_half_width - 0.01, base_y, z_front - wall_t * 0.6),
		Vector3((hw - door_half_width) + 0.03, door_height - base_y, wall_t * 1.4)
	)
	var front_right_door_aabb := AABB(
		Vector3(door_half_width - 0.02, 0.04, z_front),
		Vector3(0.26 * scale_h, door_height, 0.24 * scale_h)
	)
	var front_lintel_aabb := AABB(
		Vector3(-hw - 0.02, door_height, z_front - wall_t * 0.6),
		Vector3((hw + 0.02) * 2.0, ridge_y - door_height, wall_t * 1.5)
	)
	var back_wall_aabb := AABB(
		Vector3(-hw - 0.02, base_y, z_back - wall_t * 0.6),
		Vector3((hw + 0.02) * 2.0, ridge_y - base_y, wall_t * 1.4)
	)
	var right_wall_aabb := AABB(
		Vector3(hw - wall_t * 0.6, base_y, z_back - 0.02),
		Vector3(wall_t * 1.4, eaves_y - base_y, depth + 0.04)
	)
	var left_wall_aabb := AABB(
		Vector3(-hw - wall_t * 0.6, base_y, z_back - 0.02),
		Vector3(wall_t * 1.4, eaves_y - base_y, depth + 0.04)
	)

	occluder_meshes = [
		roof_front_mesh, roof_back_mesh,
		front_left_wall_mesh, front_right_wall_mesh, front_lintel_mesh,
		back_wall_mesh, right_wall_mesh, left_wall_mesh,
	]
	part_boxes = [
		{"name": "RoofFrontMesh", "node": roof_front_mesh, "mesh": roof_front_mesh, "aabb": roof_front_aabb},
		{"name": "RoofBackMesh", "node": roof_back_mesh, "mesh": roof_back_mesh, "aabb": roof_back_aabb},
		{"name": "FrontLeftWallMesh", "node": front_left_wall_mesh, "mesh": front_left_wall_mesh, "aabb": front_left_wall_aabb},
		{"name": "FrontLeftDoorLeaf", "node": front_left_wall_mesh, "mesh": front_left_wall_mesh, "aabb": front_left_door_aabb},
		{"name": "FrontRightWallMesh", "node": front_right_wall_mesh, "mesh": front_right_wall_mesh, "aabb": front_right_wall_aabb},
		{"name": "FrontRightDoorLeaf", "node": front_right_wall_mesh, "mesh": front_right_wall_mesh, "aabb": front_right_door_aabb},
		{"name": "FrontLintelMesh", "node": front_lintel_mesh, "mesh": front_lintel_mesh, "aabb": front_lintel_aabb},
		{"name": "BackWallMesh", "node": back_wall_mesh, "mesh": back_wall_mesh, "aabb": back_wall_aabb},
		{"name": "RightWallMesh", "node": right_wall_mesh, "mesh": right_wall_mesh, "aabb": right_wall_aabb},
		{"name": "LeftWallMesh", "node": left_wall_mesh, "mesh": left_wall_mesh, "aabb": left_wall_aabb},
	]

	part_opacities.clear()
	for m: MeshInstance3D in occluder_meshes:
		part_opacities[m] = 1.0
		m.set_instance_shader_parameter("card_opacity", 1.0)
		m.set_instance_shader_parameter("alpha_hash_scale", 1.0)
	for fixed_m: MeshInstance3D in [base_mesh, cargo_recess_mesh, hoist_arm_mesh]:
		fixed_m.set_instance_shader_parameter("card_opacity", 1.0)
		fixed_m.set_instance_shader_parameter("alpha_hash_scale", 1.0)
	current_opacity = 1.0
	return warehouse_material

func update_occlusion(eye_world: Vector3, feet_world: Vector3, body_height: float, delta: float) -> bool:
	var hit_by_mesh := _evaluate_hits(eye_world, feet_world, body_height)
	var any_hit := false
	var min_opacity := 1.0
	for m: MeshInstance3D in occluder_meshes:
		var occluding := bool(hit_by_mesh.get(m, false))
		any_hit = any_hit or occluding
		var target := FADE_TARGET if occluding else 1.0
		var prev := float(part_opacities.get(m, 1.0))
		var next := target if delta <= 0.0 else move_toward(prev, target, delta * (8.0 if occluding else 4.5))
		if not is_equal_approx(next, prev) or delta <= 0.0:
			part_opacities[m] = next
			m.set_instance_shader_parameter("card_opacity", next)
			m.set_instance_shader_parameter("alpha_hash_scale", 1.0)
		min_opacity = minf(min_opacity, float(part_opacities[m]))
	current_opacity = min_opacity
	return any_hit

func is_occluding_target(eye_world: Vector3, feet_world: Vector3, body_height: float) -> bool:
	var hits := _evaluate_hits(eye_world, feet_world, body_height)
	for m: MeshInstance3D in hits:
		if bool(hits[m]):
			return true
	return false

func get_occluding_part_names(eye_world: Vector3, feet_world: Vector3, body_height: float) -> Array[String]:
	var hits := _evaluate_hits(eye_world, feet_world, body_height)
	var names: Array[String] = []
	for m: MeshInstance3D in occluder_meshes:
		if bool(hits.get(m, false)):
			names.append(m.name)
	return names

func get_part_opacity(part_name: String) -> float:
	for m: MeshInstance3D in occluder_meshes:
		if m.name == part_name:
			return float(part_opacities.get(m, 1.0))
	return 1.0

func _evaluate_hits(eye_world: Vector3, feet_world: Vector3, body_height: float) -> Dictionary:
	var samples := [
		feet_world + Vector3(0.0, body_height * 0.84, 0.0),
		feet_world + Vector3(0.0, body_height * 0.54, 0.0),
	]
	var hit_by_mesh: Dictionary = {}
	for m: MeshInstance3D in occluder_meshes:
		hit_by_mesh[m] = false
	for entry: Dictionary in part_boxes:
		var mesh: MeshInstance3D = entry["mesh"]
		if bool(hit_by_mesh.get(mesh, false)):
			continue
		var node: Node3D = entry["node"]
		var box: AABB = entry["aabb"]
		var inv := node.global_transform.affine_inverse()
		var local_eye := inv * eye_world
		for sample: Vector3 in samples:
			var local_sample := inv * sample
			if HOUSE_3D.segment_hits_aabb(local_eye, local_sample, box):
				hit_by_mesh[mesh] = true
				break
	return hit_by_mesh

func _build_roof_slope_mesh(
	node_name: String,
	slope_len: float,
	thickness: float,
	span_z: float,
	positive_x: bool,
	uv_top: Rect2,
	uv_under: Rect2,
	uv_edge: Rect2,
	st_shadow: SurfaceTool,
	pivot_xform: Transform3D
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var x0 := 0.0 if positive_x else -slope_len
	var x1 := slope_len if positive_x else 0.0
	var z0 := -span_z * 0.5
	var z1 := span_z * 0.5
	var y_top := 0.0
	var y_bot := -thickness

	# First 6 vertices = roof top slope (strict Godot CW winding from +Y -> FRONT_FACING == true!)
	var top_uv := PackedVector2Array([
		Vector2(uv_top.position.x, uv_top.position.y),
		Vector2(uv_top.position.x, uv_top.position.y + uv_top.size.y),
		Vector2(uv_top.position.x + uv_top.size.x, uv_top.position.y + uv_top.size.y),
		Vector2(uv_top.position.x + uv_top.size.x, uv_top.position.y),
	])
	if positive_x:
		var top_v := [Vector3(x0, y_top, z0), Vector3(x1, y_top, z0), Vector3(x1, y_top, z1), Vector3(x0, y_top, z1)]
		_add_quad_with_shadow(st, st_shadow, pivot_xform, top_v, top_uv, Vector3.UP)
	else:
		var top_v := [Vector3(x1, y_top, z1), Vector3(x0, y_top, z1), Vector3(x0, y_top, z0), Vector3(x1, y_top, z0)]
		_add_quad_with_shadow(st, st_shadow, pivot_xform, top_v, top_uv, Vector3.UP)

	# Record exact vertex count of top surface for exhaustive CW smoke validation
	roof_top_vertex_counts[node_name] = 6

	# Underside planks (CW from -Y, snow_mask BLACK)
	var under_uv := _rect_to_quad_uv(uv_under)
	var bot_v := [Vector3(x0, y_bot, z0), Vector3(x0, y_bot, z1), Vector3(x1, y_bot, z1), Vector3(x1, y_bot, z0)]
	_add_quad_with_shadow(st, st_shadow, pivot_xform, bot_v, under_uv, Vector3.DOWN)

	# Timber fascia and verge
	var edge_uv := _rect_to_quad_uv(uv_edge)
	var eave_x := x1 if positive_x else x0
	var eave_n := Vector3(1, 0, 0) if positive_x else Vector3(-1, 0, 0)
	var eave_v := (
		[Vector3(eave_x, y_top, z1), Vector3(eave_x, y_top, z0), Vector3(eave_x, y_bot, z0), Vector3(eave_x, y_bot, z1)]
		if positive_x else
		[Vector3(eave_x, y_top, z0), Vector3(eave_x, y_top, z1), Vector3(eave_x, y_bot, z1), Vector3(eave_x, y_bot, z0)]
	)
	_add_quad_with_shadow(st, st_shadow, pivot_xform, eave_v, edge_uv, eave_n)

	var front_v := [Vector3(x0, y_top, z1), Vector3(x1, y_top, z1), Vector3(x1, y_bot, z1), Vector3(x0, y_bot, z1)]
	var back_v := [Vector3(x1, y_top, z0), Vector3(x0, y_top, z0), Vector3(x0, y_bot, z0), Vector3(x1, y_bot, z0)]
	_add_quad_with_shadow(st, st_shadow, pivot_xform, front_v, edge_uv, Vector3(0, 0, 1))
	_add_quad_with_shadow(st, st_shadow, pivot_xform, back_v, edge_uv, Vector3(0, 0, -1))

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_front_side_wall(
	node_name: String,
	x0: float,
	x1: float,
	z_front: float,
	base_y: float,
	door_h: float,
	wall_t: float,
	is_left: bool,
	uv_wall: Rect2,
	uv_door: Rect2,
	uv_under: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Solid wall pillar beside open doorway
	var w := x1 - x0
	var cx := (x0 + x1) * 0.5
	var wall_h := door_h - base_y
	_add_box_local(st, st_shadow, Vector3(cx, base_y + wall_h * 0.5, z_front), Vector3(w, wall_h, wall_t), uv_wall, uv_under)

	# Heavy timber doorframe jamb at doorway edge
	var jamb_x := x1 - 0.03 if is_left else x0 + 0.03
	_add_box_local(st, st_shadow, Vector3(jamb_x, door_h * 0.5, z_front + 0.025), Vector3(0.065, door_h, wall_t + 0.05), uv_under, uv_under)

	# Swung-open heavy barn door leaf bound to its own wall MeshInstance3D so door & wall fade together
	var leaf_w := 0.28
	var leaf_t := 0.042
	var leaf_h := door_h - 0.04
	var hinge_x := x1 if is_left else x0
	var hinge_z := z_front + wall_t * 0.5
	# Angled outward (~128 deg open, folded back slightly onto front wall)
	var swing_dir := Vector3(-0.74, 0.0, 0.67) if is_left else Vector3(0.74, 0.0, 0.67)
	var leaf_center := Vector3(hinge_x, 0.04 + leaf_h * 0.5, hinge_z) + swing_dir * (leaf_w * 0.5)
	var leaf_yaw := atan2(swing_dir.x, swing_dir.z) - PI * 0.5
	_add_rotated_box_local(st, st_shadow, leaf_center, Vector3(leaf_w, leaf_h, leaf_t), leaf_yaw, uv_door, uv_under)

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_front_lintel_and_gable(
	hw: float,
	door_hw: float,
	z_front: float,
	door_h: float,
	eaves_y: float,
	ridge_y: float,
	wall_t: float,
	scale_h: float,
	uv_wall: Rect2,
	uv_loft: Rect2,
	uv_under: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Horizontal wall band above doorway up to eaves
	var band_h := eaves_y - door_h
	var band_uv := Rect2(uv_wall.position, Vector2(uv_wall.size.x, uv_wall.size.y * band_h / (hw * 2.0)))
	_add_box_local(st, st_shadow, Vector3(0.0, door_h + band_h * 0.5, z_front), Vector3(hw * 2.0, band_h, wall_t), band_uv, uv_under)

	# Heavy timber lintel beam spanning doorway
	_add_box_local(st, st_shadow, Vector3(0.0, door_h + 0.03 * scale_h, z_front + 0.025), Vector3(door_hw * 2.0 + 0.14 * scale_h, 0.08 * scale_h, wall_t + 0.06), uv_under, uv_under)

	# Front gable triangle (outer +Z & inner -Z)
	var z_out := z_front + wall_t * 0.5
	var z_in := z_front - wall_t * 0.5
	var gable_uv := PackedVector2Array([
		Vector2(uv_wall.position.x, uv_wall.position.y + uv_wall.size.y * 0.55),
		Vector2(uv_wall.position.x + uv_wall.size.x * 0.5, uv_wall.position.y),
		Vector2(uv_wall.position.x + uv_wall.size.x, uv_wall.position.y + uv_wall.size.y * 0.55),
	])
	# Outer front (+Z) CW from +Z: (-hw, eaves) -> (0, ridge) -> (+hw, eaves)
	_add_tri_local(st, st_shadow, [Vector3(-hw, eaves_y, z_out), Vector3(0.0, ridge_y, z_out), Vector3(hw, eaves_y, z_out)], gable_uv, Vector3(0, 0, 1))
	_add_tri_local(st, st_shadow, [Vector3(hw, eaves_y, z_in), Vector3(0.0, ridge_y, z_in), Vector3(-hw, eaves_y, z_in)], gable_uv, Vector3(0, 0, -1))

	# Upper gable loft shutter window (recessed relief box on front gable)
	_add_box_local(
		st, st_shadow,
		Vector3(0.0, eaves_y + (ridge_y - eaves_y) * 0.36, z_out + 0.018),
		Vector3(0.28 * scale_h, 0.26 * scale_h, 0.045 * scale_h),
		uv_loft, uv_under
	)

	var mi := MeshInstance3D.new()
	mi.name = "FrontLintelMesh"
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_back_wall(
	hw: float,
	z_back: float,
	base_y: float,
	eaves_y: float,
	ridge_y: float,
	wall_t: float,
	uv_wall: Rect2,
	uv_under: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_add_box_local(st, st_shadow, Vector3(0.0, (base_y + eaves_y) * 0.5, z_back), Vector3(hw * 2.0, eaves_y - base_y, wall_t), uv_wall, uv_under)
	var z_out := z_back - wall_t * 0.5
	var z_in := z_back + wall_t * 0.5
	var gable_uv := PackedVector2Array([
		Vector2(uv_wall.position.x, uv_wall.position.y + uv_wall.size.y * 0.55),
		Vector2(uv_wall.position.x + uv_wall.size.x * 0.5, uv_wall.position.y),
		Vector2(uv_wall.position.x + uv_wall.size.x, uv_wall.position.y + uv_wall.size.y * 0.55),
	])
	_add_tri_local(st, st_shadow, [Vector3(hw, eaves_y, z_out), Vector3(0.0, ridge_y, z_out), Vector3(-hw, eaves_y, z_out)], gable_uv, Vector3(0, 0, -1))
	_add_tri_local(st, st_shadow, [Vector3(-hw, eaves_y, z_in), Vector3(0.0, ridge_y, z_in), Vector3(hw, eaves_y, z_in)], gable_uv, Vector3(0, 0, 1))

	var mi := MeshInstance3D.new()
	mi.name = "BackWallMesh"
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_side_wall(
	node_name: String,
	wall_x: float,
	z_front: float,
	z_back: float,
	base_y: float,
	eaves_y: float,
	wall_t: float,
	_is_right: bool,
	uv_wall: Rect2,
	uv_under: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var depth := z_front - z_back
	_add_box_local(st, st_shadow, Vector3(wall_x, (base_y + eaves_y) * 0.5, (z_front + z_back) * 0.5), Vector3(wall_t, eaves_y - base_y, depth), uv_wall, uv_under)

	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_grounded_base(
	hw: float,
	door_hw: float,
	z_front: float,
	z_back: float,
	base_y: float,
	wall_t: float,
	uv_stone: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Grounded stone wall footing around perimeter (split across front doorway so floor stays open)
	var sides := [
		{"a": Vector3(-hw - wall_t * 0.5, base_y, z_front + wall_t * 0.5), "b": Vector3(-door_hw, base_y, z_front + wall_t * 0.5), "n": Vector3(0, 0, 1)},
		{"a": Vector3(door_hw, base_y, z_front + wall_t * 0.5), "b": Vector3(hw + wall_t * 0.5, base_y, z_front + wall_t * 0.5), "n": Vector3(0, 0, 1)},
		{"a": Vector3(hw + wall_t * 0.5, base_y, z_back - wall_t * 0.5), "b": Vector3(-hw - wall_t * 0.5, base_y, z_back - wall_t * 0.5), "n": Vector3(0, 0, -1)},
		{"a": Vector3(-hw - wall_t * 0.5, base_y, z_back - wall_t * 0.5), "b": Vector3(-hw - wall_t * 0.5, base_y, z_front + wall_t * 0.5), "n": Vector3(-1, 0, 0)},
		{"a": Vector3(hw + wall_t * 0.5, base_y, z_front + wall_t * 0.5), "b": Vector3(hw + wall_t * 0.5, base_y, z_back - wall_t * 0.5), "n": Vector3(1, 0, 0)},
	]
	for side: Dictionary in sides:
		var a: Vector3 = side["a"]
		var b: Vector3 = side["b"]
		var n: Vector3 = side["n"]
		var segs := maxi(4, ceili(a.distance_to(b) / 0.12))
		for i in segs:
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var g0 := _local_ground_y(p0) - 0.035
			var g1 := _local_ground_y(p1) - 0.035
			var u0 := lerpf(uv_stone.position.x, uv_stone.position.x + uv_stone.size.x, t0)
			var u1 := lerpf(uv_stone.position.x, uv_stone.position.x + uv_stone.size.x, t1)
			# The whole swatch covers a broad stone wall. The low plinth
			# exposes just the upper courses, following the local ground.
			var vt := uv_stone.position.y
			var vb0 := vt + uv_stone.size.y * clampf((base_y - g0) / hw, 0.0, 1.0)
			var vb1 := vt + uv_stone.size.y * clampf((base_y - g1) / hw, 0.0, 1.0)
			var quad_v := [p0, p1, Vector3(p1.x, g1, p1.z), Vector3(p0.x, g0, p0.z)]
			var quad_uv := PackedVector2Array([Vector2(u0, vt), Vector2(u1, vt), Vector2(u1, vb1), Vector2(u0, vb0)])
			_add_quad_local(st, st_shadow, quad_v, quad_uv, n)

	# Low stone threshold slab across doorway
	var thresh_gy := _local_ground_y(Vector3(0.0, 0.0, z_front))
	_add_box_local(st, st_shadow, Vector3(0.0, thresh_gy + 0.02, z_front + 0.02), Vector3(door_hw * 2.08, 0.07, 0.16), uv_stone, uv_stone)

	var mi := MeshInstance3D.new()
	mi.name = "BaseMesh"
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_cargo_recess(
	door_hw: float,
	z_front: float,
	door_h: float,
	scale_h: float,
	uv_recess: Rect2,
	uv_cargo: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Shallow dark interior recess bay (0.42u deep behind doorway, snow_mask BLACK on all faces!)
	var rec_d := 0.42 * scale_h
	var z_inner := z_front - rec_d
	var gy := _local_ground_y(Vector3(0.0, 0.0, z_front - rec_d * 0.5))
	var top_y := door_h - 0.01

	# Back wall, left wall, right wall, ceiling, floor of recess (all facing inward into the open bay)
	var rec_uv := _rect_to_quad_uv(uv_recess)
	_add_quad_local(st, null, [Vector3(-door_hw, top_y, z_inner), Vector3(door_hw, top_y, z_inner), Vector3(door_hw, gy, z_inner), Vector3(-door_hw, gy, z_inner)], rec_uv, Vector3(0, 0, 1))
	_add_quad_local(st, null, [Vector3(-door_hw, top_y, z_front), Vector3(-door_hw, top_y, z_inner), Vector3(-door_hw, gy, z_inner), Vector3(-door_hw, gy, z_front)], rec_uv, Vector3(1, 0, 0))
	_add_quad_local(st, null, [Vector3(door_hw, top_y, z_inner), Vector3(door_hw, top_y, z_front), Vector3(door_hw, gy, z_front), Vector3(door_hw, gy, z_inner)], rec_uv, Vector3(-1, 0, 0))
	_add_quad_local(st, null, [Vector3(-door_hw, top_y, z_front), Vector3(door_hw, top_y, z_front), Vector3(door_hw, top_y, z_inner), Vector3(-door_hw, top_y, z_inner)], rec_uv, Vector3(0, -1, 0))
	# Recess wooden floor (CW from +Y)
	_add_quad_local(st, null, [Vector3(-door_hw, gy + 0.02, z_inner), Vector3(door_hw, gy + 0.02, z_inner), Vector3(door_hw, gy + 0.02, z_front), Vector3(-door_hw, gy + 0.02, z_front)], rec_uv, Vector3(0, 1, 0))

	# Stacked plump warm cream-buff grain sacks inside CargoRecess (strictly snow_mask BLACK!)
	var sack_specs := [
		# Back bottom tier
		{"c": Vector3(-0.18 * scale_h, gy + 0.14 * scale_h, z_front - 0.27 * scale_h), "sz": Vector3(0.24 * scale_h, 0.24 * scale_h, 0.20 * scale_h), "yaw": 0.12},
		{"c": Vector3(0.06 * scale_h, gy + 0.14 * scale_h, z_front - 0.28 * scale_h), "sz": Vector3(0.24 * scale_h, 0.24 * scale_h, 0.20 * scale_h), "yaw": -0.08},
		{"c": Vector3(0.22 * scale_h, gy + 0.12 * scale_h, z_front - 0.18 * scale_h), "sz": Vector3(0.20 * scale_h, 0.22 * scale_h, 0.22 * scale_h), "yaw": 0.22},
		# Front lower sack peeking toward open doorway for crisp parallax
		{"c": Vector3(-0.14 * scale_h, gy + 0.11 * scale_h, z_front - 0.10 * scale_h), "sz": Vector3(0.23 * scale_h, 0.18 * scale_h, 0.18 * scale_h), "yaw": -0.15},
		# Upper stacked tier
		{"c": Vector3(-0.08 * scale_h, gy + 0.34 * scale_h, z_front - 0.26 * scale_h), "sz": Vector3(0.25 * scale_h, 0.21 * scale_h, 0.20 * scale_h), "yaw": 0.07},
		{"c": Vector3(0.14 * scale_h, gy + 0.31 * scale_h, z_front - 0.24 * scale_h), "sz": Vector3(0.21 * scale_h, 0.19 * scale_h, 0.19 * scale_h), "yaw": -0.18},
	]
	for sp: Dictionary in sack_specs:
		_add_rotated_box_local(st, st_shadow, sp["c"], sp["sz"], float(sp["yaw"]), uv_cargo, uv_cargo)

	var mi := MeshInstance3D.new()
	mi.name = "CargoRecessMesh"
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_hoist_arm(
	hw: float,
	z_front: float,
	eaves_y: float,
	ridge_y: float,
	scale_h: float,
	uv_beam_top: Rect2,
	uv_under: Rect2,
	uv_sack: Rect2,
	st_shadow: SurfaceTool
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# West timber hoist arm mounted high on west wall corner, clearing Crates(718,166) & Lantern(704,177)
	var arm_z := z_front - 0.14 * scale_h
	var beam_y := eaves_y + 0.28 * scale_h
	var arm_reach := 0.34 * scale_h
	var wall_x := -hw - 0.04 * scale_h

	# Vertical wall timber post anchored to west wall
	_add_box_local(st, st_shadow, Vector3(wall_x - 0.03 * scale_h, beam_y - 0.32 * scale_h, arm_z), Vector3(0.08 * scale_h, 0.72 * scale_h, 0.08 * scale_h), uv_under, uv_beam_top)

	# Horizontal projecting timber beam: top face uses uv_beam_top (WHITE snow_mask -> light snow cap!), sides/underside dark wood
	_add_box_local(
		st, st_shadow,
		Vector3(wall_x - arm_reach * 0.5, beam_y, arm_z),
		Vector3(arm_reach + 0.10 * scale_h, 0.085 * scale_h, 0.085 * scale_h),
		uv_under, uv_beam_top
	)

	# Diagonal timber knee brace beneath arm
	var brace_a := Vector3(wall_x - 0.04 * scale_h, beam_y - 0.26 * scale_h, arm_z)
	var brace_b := Vector3(wall_x - arm_reach * 0.68, beam_y - 0.02 * scale_h, arm_z)
	var brace_mid := (brace_a + brace_b) * 0.5
	var brace_len := brace_a.distance_to(brace_b)
	_add_box_local(st, st_shadow, brace_mid, Vector3(brace_len * 0.72, 0.065 * scale_h, 0.065 * scale_h), uv_under, uv_under)

	# Hanging braided rope + plump tied burlap sack (kept high >= 0.88u above ground, strictly snow_mask BLACK!)
	var hook_x := wall_x - arm_reach + 0.03 * scale_h
	var rope_len := 0.22 * scale_h
	_add_box_local(st, null, Vector3(hook_x, beam_y - 0.04 * scale_h - rope_len * 0.5, arm_z), Vector3(0.028 * scale_h, rope_len, 0.028 * scale_h), uv_sack, uv_sack)

	# Hanging sack body (bottom sits around y ~= 0.90u, completely clear of Lantern & Crates below)
	var sack_h := 0.28 * scale_h
	var sack_cy := beam_y - 0.04 * scale_h - rope_len - sack_h * 0.5
	_add_box_local(st, st_shadow, Vector3(hook_x, sack_cy, arm_z), Vector3(0.21 * scale_h, sack_h, 0.21 * scale_h), uv_sack, uv_sack)
	# Tapered tied neck on top of sack
	_add_box_local(st, null, Vector3(hook_x, sack_cy + sack_h * 0.5 + 0.025 * scale_h, arm_z), Vector3(0.11 * scale_h, 0.05 * scale_h, 0.11 * scale_h), uv_sack, uv_sack)

	var mi := MeshInstance3D.new()
	mi.name = "HoistArmMesh"
	mi.mesh = st.commit()
	mi.material_override = warehouse_material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _create_warehouse_material(atlas_tex: Texture2D, mask_tex: Texture2D, tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SNOW_SHADER
	mat.set_shader_parameter("albedo_texture", atlas_tex)
	mat.set_shader_parameter("snow_mask_texture", mask_tex)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("surface_kind", 7)
	mat.set_shader_parameter("snow_slope_threshold", SNOW_SLOPE_THRESHOLD)
	mat.set_shader_parameter("world_snow_grain_scale", 40.8)
	mat.set_shader_parameter("shadow_floor", 0.54)
	mat.set_shader_parameter("ambient_wood_floor", 0.0)
	mat.set_shader_parameter("contact_shadow_color", CONTACT_SHADOW_COLOR)
	mat.set_shader_parameter("skylight_uv_rect", Vector4.ZERO)
	mat.set_shader_parameter("eave_shadow_y_band", Vector2.ZERO)
	mat.set_shader_parameter("eave_shadow_xz_rect", Vector4.ZERO)
	return mat

func _local_ground_y(local_pt: Vector3) -> float:
	if flat_foundation:
		return 0.0
	var world_pt := position + basis * Vector3(local_pt.x, 0.0, local_pt.z)
	return TERRAIN.rendered_ground_y(world_pt) - position.y

func _load_texture(path: String, mipmaps: bool) -> Texture2D:
	var img := Image.new()
	if img.load(ProjectSettings.globalize_path(path)) == OK:
		if mipmaps:
			img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return load(path) as Texture2D

func _load_manifest() -> Dictionary:
	var f := FileAccess.open(ATLAS_JSON_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}

func _get_rect(faces: Dictionary, face_name: String) -> Rect2:
	if not faces.has(face_name):
		return Rect2(0.0, 0.0, 0.1, 0.1)
	var quad: Array = faces[face_name].get("uv_quad_tl_tr_br_bl", [])
	if quad.size() < 3:
		return Rect2(0.0, 0.0, 0.1, 0.1)
	var tl := Vector2(float(quad[0][0]), float(quad[0][1]))
	var br := Vector2(float(quad[2][0]), float(quad[2][1]))
	return Rect2(tl, br - tl)

func _rect_to_quad_uv(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([
		r.position,
		Vector2(r.position.x + r.size.x, r.position.y),
		r.position + r.size,
		Vector2(r.position.x, r.position.y + r.size.y),
	])

func _add_quad_with_shadow(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	pivot_xform: Transform3D,
	verts: Array,
	uvs: PackedVector2Array,
	normal: Vector3
) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	if st_shadow != null:
		var wn := (pivot_xform.basis * normal).normalized()
		for k in [0, 1, 2, 0, 2, 3]:
			st_shadow.set_normal(wn)
			st_shadow.set_uv(uvs[k])
			st_shadow.add_vertex(pivot_xform * verts[k])

func _add_quad_local(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	verts: Array,
	uvs: PackedVector2Array,
	normal: Vector3
) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_normal(normal)
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	if st_shadow != null:
		for k in [0, 1, 2, 0, 2, 3]:
			st_shadow.set_normal(normal)
			st_shadow.set_uv(uvs[k])
			st_shadow.add_vertex(verts[k])

func _add_tri_local(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	verts: Array,
	uvs: PackedVector2Array,
	normal: Vector3
) -> void:
	for k in [0, 1, 2]:
		st.set_normal(normal)
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])
	if st_shadow != null:
		for k in [0, 1, 2]:
			st_shadow.set_normal(normal)
			st_shadow.set_uv(uvs[k])
			st_shadow.add_vertex(verts[k])

func _add_box_local(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	c: Vector3,
	sz: Vector3,
	r_side: Rect2,
	r_top: Rect2
) -> void:
	_add_rotated_box_local(st, st_shadow, c, sz, 0.0, r_side, r_top)

func _add_rotated_box_local(
	st: SurfaceTool,
	st_shadow: SurfaceTool,
	c: Vector3,
	sz: Vector3,
	yaw_rad: float,
	r_side: Rect2,
	r_top: Rect2
) -> void:
	var hx := sz.x * 0.5
	var hy := sz.y * 0.5
	var hz := sz.z * 0.5
	var rot := Basis(Vector3.UP, yaw_rad)
	var uv_s := _rect_to_quad_uv(r_side)
	var uv_t := _rect_to_quad_uv(r_top)
	var sides := [
		{"v": [Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)], "n": Vector3(0, 0, 1), "uv": uv_s},
		{"v": [Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz)], "n": Vector3(0, 0, -1), "uv": uv_s},
		{"v": [Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz)], "n": Vector3(-1, 0, 0), "uv": uv_s},
		{"v": [Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)], "n": Vector3(1, 0, 0), "uv": uv_s},
		{"v": [Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)], "n": Vector3(0, 1, 0), "uv": uv_t},
	]
	for s_info: Dictionary in sides:
		var vs: Array = []
		for pt: Vector3 in s_info["v"]:
			vs.append(c + rot * pt)
		var wn := (rot * (s_info["n"] as Vector3)).normalized()
		_add_quad_local(st, st_shadow, vs, s_info["uv"], wn)
