extends RefCounted
class_name HdVillageProps3D

const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const SNOW_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const ATLAS_PATH := "res://art/village_hd/village_props_3d_atlas.png"
const STONE_TEX := preload("res://art/cobblestone.png")
const WOOD_TEX := preload("res://art/village_hd/WoodGrain.png")

const UV_TRUNK := Rect2(0.0283, 0.0332, 0.2100, 0.4434)
const UV_LEAF_TOP := Rect2(0.2627, 0.0312, 0.2139, 0.1592)
const UV_LEAF_MID := Rect2(0.2930, 0.1904, 0.1884, 0.1446)
const UV_LEAF_BOT := Rect2(0.2598, 0.3320, 0.1816, 0.1426)
const UV_CRATE_A := Rect2(0.0312, 0.5332, 0.2061, 0.2080)
const UV_CRATE_B := Rect2(0.2646, 0.5332, 0.2071, 0.2080)
const UV_CRATE_TOP := Rect2(0.0312, 0.7666, 0.2061, 0.2051)
const UV_FENCE := Rect2(0.5342, 0.5244, 0.3545, 0.1836)
const UV_BARREL := Rect2(0.5371, 0.7031, 0.2441, 0.2686)
const UV_BARREL_LID := Rect2(0.7910, 0.6641, 0.1807, 0.1767)
const UV_BUSH := Rect2(0.7861, 0.8350, 0.1856, 0.1367)

static var _atlas_tex: Texture2D

static func _get_atlas() -> Texture2D:
	if _atlas_tex != null:
		return _atlas_tex
	var img := Image.new()
	if img.load(ProjectSettings.globalize_path(ATLAS_PATH)) == OK:
		img.generate_mipmaps()
		_atlas_tex = ImageTexture.create_from_image(img)
	else:
		_atlas_tex = load(ATLAS_PATH) as Texture2D
	return _atlas_tex

static func _make_prop_snow_mat(tint: Color = Color.WHITE, snow_thresh: float = 0.45) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SNOW_SHADER
	mat.set_shader_parameter("albedo_texture", _get_atlas())
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("surface_kind", 7)
	mat.set_shader_parameter("snow_slope_threshold", snow_thresh)
	mat.set_shader_parameter("world_snow_grain_scale", 40.8)
	mat.set_shader_parameter("shadow_floor", 0.52)
	mat.set_shader_parameter("ambient_wood_floor", 0.0)
	return mat

static func _make_solid_mat(color: Color, tex: Texture2D = null, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = tex
	m.roughness = 0.94
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	if emissive:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.65
	return m

static func build_prop(kind: String, at_pixel: Vector2, height: float, snow_materials: Array[ShaderMaterial], yaw_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = kind + "3D"
	root.position = TERRAIN.world_at(at_pixel)
	root.rotation_degrees.y = yaw_deg
	match kind:
		"Oak":
			_build_oak(root, height, snow_materials)
		"Bush":
			_build_bush(root, height, snow_materials)
		"Crates":
			_build_crates(root, height, snow_materials)
		"Barrel":
			_build_barrel(root, height, snow_materials)
		"Fence":
			_build_fence(root, height, snow_materials)
		"Lantern":
			_build_lantern(root, height, snow_materials)
		"Bench":
			_build_bench(root, height, snow_materials)
		"Cross":
			_build_cross(root, height, snow_materials)
		"BankRock":
			_build_bank_rock(root, height, snow_materials)
		_:
			return null
	return root

static func build_fence_polyline(points: Array, height: float, snow_materials: Array[ShaderMaterial]) -> Node3D:
	if points.size() < 2:
		return null
	var root := Node3D.new()
	root.name = "FencePolyline3D"
	var mat := _make_prop_snow_mat()
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var post_w := height * 0.16
	var h := height * 0.94
	var rail_h := height * 0.14
	var rail_t := post_w * 0.58

	var world_pts: Array[Vector3] = []
	for pt: Vector2 in points:
		var wp := TERRAIN.world_at(pt)
		wp.y = TERRAIN.rendered_ground_y(wp)
		world_pts.append(wp)

	# Shared corner posts grounded via rendered_ground_y()
	for wp: Vector3 in world_pts:
		_add_uv_box(st, wp + Vector3(0.0, h * 0.46, 0.0), Vector3(post_w, h + 0.04, post_w), 0.0, UV_TRUNK, UV_TRUNK, UV_CRATE_TOP)

	# Intermediate posts + sloped rails connecting exact post heights
	for i in range(world_pts.size() - 1):
		var a: Vector3 = world_pts[i]
		var b: Vector3 = world_pts[i + 1]
		var seg_len := Vector2(b.x - a.x, b.z - a.z).length()
		var sub_count := maxi(1, roundi(seg_len / 0.58))
		for s_idx in sub_count:
			var t0 := float(s_idx) / sub_count
			var t1 := float(s_idx + 1) / sub_count
			var pa := a.lerp(b, t0)
			var pb := a.lerp(b, t1)
			pa.y = TERRAIN.rendered_ground_y(pa)
			pb.y = TERRAIN.rendered_ground_y(pb)
			if s_idx > 0:
				_add_uv_box(st, pa + Vector3(0.0, h * 0.46, 0.0), Vector3(post_w * 0.92, h + 0.04, post_w * 0.92), 0.0, UV_TRUNK, UV_TRUNK, UV_CRATE_TOP)
			for ry in [h * 0.72, h * 0.36]:
				_add_sloped_beam(st, pa + Vector3(0.0, ry, 0.0), pb + Vector3(0.0, ry, 0.0), rail_h, rail_t, UV_FENCE)

	var mi := MeshInstance3D.new()
	mi.name = "FencePolylineMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return root

static func build_stone_wall_polyline(points: Array, height: float, snow_materials: Array[ShaderMaterial], thickness_ratio: float = 0.62) -> Node3D:
	if points.size() < 2:
		return null
	var root := Node3D.new()
	root.name = "StoneWallPolyline3D"
	var mat := ShaderMaterial.new()
	mat.shader = SNOW_SHADER
	mat.set_shader_parameter("albedo_texture", STONE_TEX)
	mat.set_shader_parameter("tint", Color("#b8afa2"))
	mat.set_shader_parameter("surface_kind", 7)
	mat.set_shader_parameter("snow_slope_threshold", 0.42)
	mat.set_shader_parameter("world_snow_grain_scale", 40.8)
	mat.set_shader_parameter("shadow_floor", 0.54)
	mat.set_shader_parameter("ambient_wood_floor", 0.0)
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var wall_t := height * thickness_ratio
	var uv_full := Rect2(0.0, 0.0, 1.0, 1.0)
	for i in range(points.size() - 1):
		var wa := TERRAIN.world_at(points[i])
		var wb := TERRAIN.world_at(points[i + 1])
		var seg_len := Vector2(wb.x - wa.x, wb.z - wa.z).length()
		var steps := maxi(1, ceili(seg_len / 0.35))
		for s_idx in steps:
			var pa := wa.lerp(wb, float(s_idx) / steps)
			var pb := wa.lerp(wb, float(s_idx + 1) / steps)
			pa.y = TERRAIN.rendered_ground_y(pa) - 0.04
			pb.y = TERRAIN.rendered_ground_y(pb) - 0.04
			_add_sloped_beam(st, pa + Vector3(0.0, height * 0.5, 0.0), pb + Vector3(0.0, height * 0.5, 0.0), height + 0.04, wall_t, uv_full)

	var mi := MeshInstance3D.new()
	mi.name = "StoneWallMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)
	return root

static func _build_oak(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	var mat := _make_prop_snow_mat(Color.WHITE, 0.42)
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. 8-sided tapered trunk + 3 forked upper branches (true 3D volume visible through foliage gaps)
	var trunk_h := height * 0.62
	var r_bot := height * 0.135
	var r_top := height * 0.075
	_add_cylinder(st, Vector3(0.0, -0.05, 0.0), Vector3(0.0, trunk_h, 0.0), r_bot, r_top, 8, UV_TRUNK)
	var branch_base := Vector3(0.0, trunk_h * 0.72, 0.0)
	_add_cylinder(st, branch_base, Vector3(-height * 0.24, height * 0.74, height * 0.10), r_top * 0.78, r_top * 0.35, 6, UV_TRUNK)
	_add_cylinder(st, branch_base, Vector3(height * 0.26, height * 0.78, -height * 0.08), r_top * 0.75, r_top * 0.32, 6, UV_TRUNK)
	_add_cylinder(st, branch_base, Vector3(height * 0.04, height * 0.86, height * 0.16), r_top * 0.65, r_top * 0.28, 6, UV_TRUNK)

	# 2. 5 layered dome-bent jagged pixel foliage clusters (air gaps reveal branches on camera pan)
	var clusters := [
		{"pos": Vector3(-height * 0.22, height * 0.66, height * 0.14), "w": height * 0.56, "h": height * 0.40, "yaw": -22.0, "tilt": -18.0, "uv": UV_LEAF_BOT},
		{"pos": Vector3(height * 0.24, height * 0.68, height * 0.10), "w": height * 0.54, "h": height * 0.38, "yaw": 24.0, "tilt": -16.0, "uv": UV_LEAF_MID},
		{"pos": Vector3(-height * 0.14, height * 0.76, -height * 0.18), "w": height * 0.58, "h": height * 0.40, "yaw": 155.0, "tilt": -15.0, "uv": UV_LEAF_BOT},
		{"pos": Vector3(height * 0.16, height * 0.78, -height * 0.16), "w": height * 0.54, "h": height * 0.38, "yaw": -145.0, "tilt": -15.0, "uv": UV_LEAF_MID},
		{"pos": Vector3(0.0, height * 0.88, 0.02), "w": height * 0.64, "h": height * 0.44, "yaw": 6.0, "tilt": -26.0, "uv": UV_LEAF_TOP},
	]
	for c: Dictionary in clusters:
		_add_dome_leaf_card(st, c["pos"], float(c["w"]), float(c["h"]), float(c["yaw"]), float(c["tilt"]), c["uv"])

	var mi := MeshInstance3D.new()
	mi.name = "OakMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

static func _build_bush(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	var mat := _make_prop_snow_mat(Color.WHITE, 0.40)
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := height * 1.35
	var h := height * 0.95
	for yaw in [0.0, 58.0, -58.0]:
		_add_dome_leaf_card(st, Vector3(0.0, h * 0.46, 0.0), w, h, yaw, -12.0, UV_BUSH)
	var mi := MeshInstance3D.new()
	mi.name = "BushMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

static func _build_crates(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	var mat := _make_prop_snow_mat()
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s1 := height * 0.86
	_add_uv_box(st, Vector3(-s1 * 0.25, s1 * 0.48, 0.0), Vector3(s1, s1, s1), 12.0, UV_CRATE_A, UV_CRATE_B, UV_CRATE_TOP)
	var s2 := height * 0.62
	_add_uv_box(st, Vector3(s1 * 0.48, s2 * 0.48, s1 * 0.14), Vector3(s2, s2, s2), -24.0, UV_CRATE_B, UV_CRATE_A, UV_CRATE_TOP)
	var mi := MeshInstance3D.new()
	mi.name = "CratesMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

static func _build_barrel(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	var mat := _make_prop_snow_mat()
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_end := height * 0.34
	var r_mid := height * 0.40
	var h := height * 0.96
	_add_cylinder(st, Vector3(0.0, -0.02, 0.0), Vector3(0.0, h * 0.5, 0.0), r_end, r_mid, 10, Rect2(UV_BARREL.position.x, UV_BARREL.position.y + UV_BARREL.size.y * 0.5, UV_BARREL.size.x, UV_BARREL.size.y * 0.5))
	_add_cylinder(st, Vector3(0.0, h * 0.5, 0.0), Vector3(0.0, h, 0.0), r_mid, r_end, 10, Rect2(UV_BARREL.position.x, UV_BARREL.position.y, UV_BARREL.size.x, UV_BARREL.size.y * 0.5))
	_add_cap(st, Vector3(0.0, h, 0.0), r_end, 10, UV_BARREL_LID)
	var mi := MeshInstance3D.new()
	mi.name = "BarrelMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

static func _build_fence(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	var mat := _make_prop_snow_mat()
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var span := height * 1.55
	var post_w := height * 0.16
	var h := height * 0.92
	_add_uv_box(st, Vector3(-span * 0.42, h * 0.48, 0.0), Vector3(post_w, h, post_w), 0.0, UV_TRUNK, UV_TRUNK, UV_CRATE_TOP)
	_add_uv_box(st, Vector3(span * 0.42, h * 0.48, 0.0), Vector3(post_w, h, post_w), 0.0, UV_TRUNK, UV_TRUNK, UV_CRATE_TOP)
	_add_uv_box(st, Vector3(0.0, h * 0.72, 0.0), Vector3(span, height * 0.14, post_w * 0.55), 0.0, UV_FENCE, UV_TRUNK, UV_FENCE)
	_add_uv_box(st, Vector3(0.0, h * 0.36, 0.0), Vector3(span, height * 0.14, post_w * 0.55), 0.0, UV_FENCE, UV_TRUNK, UV_FENCE)
	var mi := MeshInstance3D.new()
	mi.name = "FenceMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

static func _build_lantern(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	var wood_mat := _make_prop_snow_mat()
	snow_materials.append(wood_mat)
	var st_wood := SurfaceTool.new()
	st_wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var post_w := height * 0.085
	var post_h := height * 0.98
	_add_uv_box(st_wood, Vector3(0.0, post_h * 0.48, 0.0), Vector3(post_w, post_h, post_w), 0.0, UV_TRUNK, UV_TRUNK, UV_CRATE_TOP)
	_add_uv_box(st_wood, Vector3(height * 0.13, post_h * 0.92, 0.0), Vector3(height * 0.30, post_w * 0.7, post_w * 0.7), 0.0, UV_TRUNK, UV_TRUNK, UV_CRATE_TOP)
	var post_mi := MeshInstance3D.new()
	post_mi.name = "LanternPost"
	post_mi.mesh = st_wood.commit()
	post_mi.material_override = wood_mat
	root.add_child(post_mi)

	# 4-sided iron lantern frame (occludes glowing core from side angles for real 3D parallax)
	var iron_mat := _make_solid_mat(Color("#3a3532"))
	var lx := height * 0.24
	var ly := post_h * 0.78
	var ls := height * 0.11
	var hood := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = ls * 0.25
	cone.bottom_radius = ls * 0.95
	cone.height = ls * 0.65
	cone.radial_segments = 4
	hood.mesh = cone
	hood.material_override = iron_mat
	hood.position = Vector3(lx, ly + ls * 0.85, 0.0)
	hood.rotation_degrees.y = 45.0
	root.add_child(hood)

	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(ls * 0.18, ls * 1.15, ls * 0.18)
		bar.mesh = bm
		bar.material_override = iron_mat
		bar.position = Vector3(lx + corner.x * ls * 0.52, ly, corner.y * ls * 0.52)
		root.add_child(bar)

	# Independent glowing amber core inside the 4-bar frame
	var core := MeshInstance3D.new()
	core.name = "LanternCore"
	var cm := BoxMesh.new()
	cm.size = Vector3(ls * 0.76, ls * 0.92, ls * 0.76)
	core.mesh = cm
	core.material_override = _make_solid_mat(Color("#ffbe5c"), null, true)
	core.position = Vector3(lx, ly, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)

static func _build_bench(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	var mat := _make_prop_snow_mat()
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := height * 1.65
	var d := height * 0.56
	var seat_y := height * 0.44
	_add_uv_box(st, Vector3(0.0, seat_y, 0.0), Vector3(w, height * 0.12, d), 0.0, UV_FENCE, UV_TRUNK, UV_CRATE_TOP)
	_add_uv_box(st, Vector3(0.0, seat_y + height * 0.34, -d * 0.42), Vector3(w, height * 0.24, height * 0.10), 0.0, UV_FENCE, UV_TRUNK, UV_FENCE)
	for sx in [-w * 0.40, w * 0.40]:
		_add_uv_box(st, Vector3(sx, seat_y * 0.48, 0.0), Vector3(height * 0.12, seat_y, d * 0.85), 0.0, UV_TRUNK, UV_TRUNK, UV_TRUNK)
	var mi := MeshInstance3D.new()
	mi.name = "BenchMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	root.add_child(mi)

static func _build_cross(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	# Landmark timber roadside cross on stone plinth for LanternRest triangle island
	var stone_mi := MeshInstance3D.new()
	var plinth := BoxMesh.new()
	plinth.size = Vector3(height * 0.44, height * 0.20, height * 0.44)
	stone_mi.mesh = plinth
	stone_mi.material_override = _make_solid_mat(Color("#8c8376"), STONE_TEX)
	stone_mi.position = Vector3(0.0, height * 0.08, 0.0)
	root.add_child(stone_mi)

	var mat := _make_prop_snow_mat()
	snow_materials.append(mat)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := height * 0.14
	_add_uv_box(st, Vector3(0.0, height * 0.56, 0.0), Vector3(t, height * 0.92, t), 0.0, UV_TRUNK, UV_TRUNK, UV_CRATE_TOP)
	_add_uv_box(st, Vector3(0.0, height * 0.74, 0.0), Vector3(height * 0.58, t * 0.95, t * 0.95), 0.0, UV_FENCE, UV_TRUNK, UV_FENCE)
	var cross_mi := MeshInstance3D.new()
	cross_mi.name = "CrossMesh"
	cross_mi.mesh = st.commit()
	cross_mi.material_override = mat
	root.add_child(cross_mi)

static func _build_bank_rock(root: Node3D, height: float, snow_materials: Array[ShaderMaterial]) -> void:
	# Warm-grey lit & snow-capped chamfered rock cluster (no dark coal-lump silhouettes)
	var mat := ShaderMaterial.new()
	mat.shader = SNOW_SHADER
	mat.set_shader_parameter("albedo_texture", STONE_TEX)
	mat.set_shader_parameter("tint", Color("#b8afa2"))
	mat.set_shader_parameter("surface_kind", 7)
	mat.set_shader_parameter("snow_slope_threshold", 0.38)
	mat.set_shader_parameter("world_snow_grain_scale", 40.8)
	mat.set_shader_parameter("shadow_floor", 0.54)
	mat.set_shader_parameter("ambient_wood_floor", 0.0)
	snow_materials.append(mat)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var specs := [
		{"pos": Vector3(0.0, height * 0.24, 0.0), "r_bot": height * 0.62, "r_top": height * 0.42, "h": height * 0.52, "yaw": 18.0},
		{"pos": Vector3(height * 0.50, height * 0.16, height * 0.24), "r_bot": height * 0.42, "r_top": height * 0.26, "h": height * 0.36, "yaw": -32.0},
		{"pos": Vector3(-height * 0.44, height * 0.14, -height * 0.16), "r_bot": height * 0.38, "r_top": height * 0.24, "h": height * 0.30, "yaw": 44.0},
	]
	var uv_full := Rect2(0.0, 0.0, 1.0, 1.0)
	for sp: Dictionary in specs:
		var c: Vector3 = sp["pos"]
		var hh := float(sp["h"]) * 0.5
		_add_cylinder(st, c - Vector3(0.0, hh + 0.05, 0.0), c + Vector3(0.0, hh, 0.0), float(sp["r_bot"]), float(sp["r_top"]), 6, uv_full)
		_add_cap(st, c + Vector3(0.0, hh, 0.0), float(sp["r_top"]), 6, uv_full)
	var mi := MeshInstance3D.new()
	mi.name = "BankRockMesh"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

static func _add_sloped_beam(st: SurfaceTool, a: Vector3, b: Vector3, h: float, thickness: float, r: Rect2) -> void:
	var dir := b - a
	var horiz := Vector3(dir.x, 0.0, dir.z)
	if horiz.length_squared() < 1e-6:
		return
	var fwd := horiz.normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x) * (thickness * 0.5)
	var up := Vector3.UP * (h * 0.5)
	var a_tl := a - right + up
	var a_tr := a + right + up
	var a_bl := a - right - up
	var a_br := a + right - up
	var b_tl := b - right + up
	var b_tr := b + right + up
	var b_bl := b - right - up
	var b_br := b + right - up
	var u0 := r.position
	var u1 := Vector2(r.position.x + r.size.x, r.position.y)
	var u2 := r.position + r.size
	var u3 := Vector2(r.position.x, r.position.y + r.size.y)
	var n_left := -right.normalized()
	var n_right := right.normalized()
	# Left side, right side, top cap
	_emit_tri(st, a_tl, b_tl, b_bl, u0, u1, u2, n_left, n_left, n_left)
	_emit_tri(st, a_tl, b_bl, a_bl, u0, u2, u3, n_left, n_left, n_left)
	_emit_tri(st, b_tr, a_tr, a_br, u0, u1, u2, n_right, n_right, n_right)
	_emit_tri(st, b_tr, a_br, b_br, u0, u2, u3, n_right, n_right, n_right)
	_emit_tri(st, a_tl, a_tr, b_tr, u0, u1, u2, Vector3.UP, Vector3.UP, Vector3.UP)
	_emit_tri(st, a_tl, b_tr, b_tl, u0, u2, u3, Vector3.UP, Vector3.UP, Vector3.UP)

static func _add_dome_leaf_card(st: SurfaceTool, center: Vector3, w: float, h: float, yaw_deg: float, tilt_deg: float, uv: Rect2) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg)) * Basis(Vector3.RIGHT, deg_to_rad(tilt_deg))
	var hw := w * 0.5
	var hh := h * 0.5
	var bulge := minf(w, h) * 0.16
	# 4-quad slightly convex dome prevents flat pancake silhouette from side angles
	var pts: Array[Vector3] = [
		Vector3(-hw, hh, 0.0), Vector3(0.0, hh, bulge * 0.6), Vector3(hw, hh, 0.0),
		Vector3(-hw, 0.0, bulge * 0.5), Vector3(0.0, 0.0, bulge), Vector3(hw, 0.0, bulge * 0.5),
		Vector3(-hw, -hh, 0.0), Vector3(0.0, -hh, bulge * 0.4), Vector3(hw, -hh, 0.0),
	]
	var uvs: Array[Vector2] = []
	for iy in 3:
		for ix in 3:
			uvs.append(Vector2(uv.position.x + uv.size.x * (ix * 0.5), uv.position.y + uv.size.y * (iy * 0.5)))
	for qy in 2:
		for qx in 2:
			var i0 := qy * 3 + qx
			var i1 := i0 + 1
			var i2 := i0 + 4
			var i3 := i0 + 3
			for k in [i0, i1, i2, i0, i2, i3]:
				var wp := center + b * pts[k]
				# Slightly upward-biased spherical normal for clean snow cap & soft leaf lighting
				var n := (b * (pts[k].normalized() * 0.45 + Vector3(0.0, 0.85, 0.25))).normalized()
				st.set_normal(n)
				st.set_uv(uvs[k])
				st.add_vertex(wp)

static func _add_cylinder(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, segs: int, uv: Rect2) -> void:
	var axis := (p1 - p0)
	var up := axis.normalized()
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var t1 := up.cross(ref).normalized()
	var t2 := up.cross(t1).normalized()
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var d0 := t1 * cos(a0) + t2 * sin(a0)
		var d1 := t1 * cos(a1) + t2 * sin(a1)
		var v00 := p0 + d0 * r0
		var v10 := p0 + d1 * r0
		var v11 := p1 + d1 * r1
		var v01 := p1 + d0 * r1
		var u0 := uv.position.x + uv.size.x * (float(i) / segs)
		var u1 := uv.position.x + uv.size.x * (float(i + 1) / segs)
		var vt := uv.position.y
		var vb := uv.position.y + uv.size.y
		_emit_tri(st, v01, v11, v10, Vector2(u0, vt), Vector2(u1, vt), Vector2(u1, vb), d0, d1, d1)
		_emit_tri(st, v01, v10, v00, Vector2(u0, vt), Vector2(u1, vb), Vector2(u0, vb), d0, d1, d0)

static func _add_cap(st: SurfaceTool, center: Vector3, r: float, segs: int, uv: Rect2) -> void:
	var uc := uv.position + uv.size * 0.5
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var v0 := center + Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var v1 := center + Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var uv0 := uc + Vector2(cos(a0) * uv.size.x * 0.48, sin(a0) * uv.size.y * 0.48)
		var uv1 := uc + Vector2(cos(a1) * uv.size.x * 0.48, sin(a1) * uv.size.y * 0.48)
		_emit_tri(st, center, v1, v0, uc, uv1, uv0, Vector3.UP, Vector3.UP, Vector3.UP)

static func _add_uv_box(st: SurfaceTool, center: Vector3, size: Vector3, yaw_deg: float, uv_fb: Rect2, uv_lr: Rect2, uv_top: Rect2) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var faces := [
		{"v": [Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)], "n": Vector3(0, 0, 1), "uv": uv_fb},
		{"v": [Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz)], "n": Vector3(0, 0, -1), "uv": uv_fb},
		{"v": [Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz)], "n": Vector3(-1, 0, 0), "uv": uv_lr},
		{"v": [Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz)], "n": Vector3(1, 0, 0), "uv": uv_lr},
		{"v": [Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz)], "n": Vector3(0, 1, 0), "uv": uv_top},
	]
	for f: Dictionary in faces:
		var vs: Array = f["v"]
		var n: Vector3 = (b * (f["n"] as Vector3)).normalized()
		var r: Rect2 = f["uv"]
		var p0 := center + b * (vs[0] as Vector3)
		var p1 := center + b * (vs[1] as Vector3)
		var p2 := center + b * (vs[2] as Vector3)
		var p3 := center + b * (vs[3] as Vector3)
		var u0 := r.position
		var u1 := Vector2(r.position.x + r.size.x, r.position.y)
		var u2 := r.position + r.size
		var u3 := Vector2(r.position.x, r.position.y + r.size.y)
		_emit_tri(st, p0, p1, p2, u0, u1, u2, n, n, n)
		_emit_tri(st, p0, p2, p3, u0, u2, u3, n, n, n)

static func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	st.set_normal(na); st.set_uv(ua); st.add_vertex(a)
	st.set_normal(nb); st.set_uv(ub); st.add_vertex(b)
	st.set_normal(nc); st.set_uv(uc); st.add_vertex(c)
