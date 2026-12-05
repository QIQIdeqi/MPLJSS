extends Node3D

const FOLDER := "res://art/village_hd/native_facets/"
const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const HOUSE_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const COVERAGE := 0.25
const CUTOUT := 0.46

var material: ShaderMaterial
var _atlas_image: Image
var _parts: Array[MeshInstance3D] = []
var _triangles: Array[Array] = []
var _coverage := PackedFloat32Array([1.0, 1.0])
var _flat_foundation := false

func build(height: float, depth_scale: float, tint: Color, on_flat_site := false) -> bool:
	_flat_foundation = on_flat_site
	var mesh_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "north_cottage_facets.json"))
	var texture_path := FOLDER + "north_cottage.png"
	var atlas := load(texture_path) as Texture2D if ResourceLoader.exists(texture_path, "Texture2D") else null
	if atlas != null:
		_atlas_image = atlas.get_image()
	else:
		_atlas_image = Image.load_from_file(texture_path)
		if _atlas_image != null and not _atlas_image.is_empty():
			_atlas_image.generate_mipmaps()
			atlas = ImageTexture.create_from_image(_atlas_image)
	if not mesh_data is Dictionary or atlas == null or _atlas_image == null or _atlas_image.is_empty():
		push_warning("Could not load the old-town facet sample")
		return false

	var metrics: Dictionary = mesh_data["metrics"]
	# Preserve the original placement and footprint; the Demo data is centered.
	var scale_in_town := Vector3(height / float(metrics["width_x"]), height / float(metrics["ridge_height_y"]), height * depth_scale / float(metrics["depth_z"]))
	var vertices := PackedVector3Array()
	for point in mesh_data["vertices"]:
		var vertex := Vector3(point[0], point[1], point[2]) * scale_in_town
		vertex.z -= height * depth_scale * 0.5
		vertices.append(vertex)

	material = ShaderMaterial.new()
	material.shader = HOUSE_SHADER
	material.set_shader_parameter("albedo_texture", atlas)
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("surface_kind", 7)
	material.set_shader_parameter("facet_front_faces_only", true)

	var shadow_builder := SurfaceTool.new()
	shadow_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for group in ["WallMesh", "RoofEaveMesh"]:
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		var faces: Array[Dictionary] = []
		for face: Dictionary in mesh_data["faces"]:
			if face["group"] != group:
				continue
			var index: Array = face["indices"]
			var uv: Array = face["uv"]
			var raw_normal: Array = face["normal"]
			var normal := (Vector3(raw_normal[0], raw_normal[1], raw_normal[2]) / scale_in_town).normalized()
			var reverse := (vertices[index[2]] - vertices[index[0]]).cross(vertices[index[1]] - vertices[index[0]]).dot(normal) < 0.0
			for i in range(1, index.size() - 1):
				var triangle := PackedVector3Array()
				var coords := PackedVector2Array()
				for k: int in ([0, i + 1, i] if reverse else [0, i, i + 1]):
					triangle.append(vertices[index[k]])
					coords.append(Vector2(uv[k][0], uv[k][1]))
				_add_triangle(builder, triangle, coords, normal)
				if face["id"] != "eave_soffit":
					_add_triangle(shadow_builder, triangle, coords, normal)
				faces.append({"v": triangle, "uv": coords, "normal": normal})
			if group == "WallMesh":
				# Extend the atlas's stone bottom row to the actual terrain.
				var a: Vector3 = vertices[index[-2]]
				var b: Vector3 = vertices[index[-1]]
				var uv_a := Vector2(uv[-2][0], uv[-2][1]) - Vector2(0.0, 0.5 / _atlas_image.get_height())
				var uv_b := Vector2(uv[-1][0], uv[-1][1]) - Vector2(0.0, 0.5 / _atlas_image.get_height())
				var segments := maxi(1, ceili(a.distance_to(b) / 0.08))
				for segment in range(segments):
					var t0 := float(segment) / segments
					var t1 := float(segment + 1) / segments
					var top_a := a.lerp(b, t0)
					var top_b := a.lerp(b, t1)
					var low_a := _terrain_bottom(top_a)
					var low_b := _terrain_bottom(top_b)
					var u0 := uv_a.lerp(uv_b, t0)
					var u1 := uv_a.lerp(uv_b, t1)
					for skirt: Array in [[top_a, top_b, low_b, u0, u1, u1], [top_a, low_b, low_a, u0, u1, u0]]:
						var ground_triangle := PackedVector3Array([skirt[0], skirt[1], skirt[2]])
						var ground_uv := PackedVector2Array([skirt[3], skirt[4], skirt[5]])
						if (ground_triangle[2] - ground_triangle[0]).cross(ground_triangle[1] - ground_triangle[0]).dot(normal) < 0.0:
							ground_triangle.reverse()
							ground_uv.reverse()
						_add_triangle(builder, ground_triangle, ground_uv, normal)
						_add_triangle(shadow_builder, ground_triangle, ground_uv, normal)
		var part := MeshInstance3D.new()
		part.name = group
		part.mesh = builder.commit()
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
		_parts.append(part)
		_triangles.append(faces)

	# Match the town's shadow-only caster so dither affects visibility, not the shadow.
	var caster := MeshInstance3D.new()
	caster.name = "ShadowProxy"
	caster.mesh = shadow_builder.commit()
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var shadow_material := StandardMaterial3D.new()
	shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow_material.albedo_texture = atlas
	shadow_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	shadow_material.alpha_scissor_threshold = CUTOUT
	caster.material_override = shadow_material
	add_child(caster)
	return true

func _terrain_bottom(point: Vector3) -> Vector3:
	if _flat_foundation:
		return Vector3(point.x, minf(point.y - 0.015, -0.025), point.z)
	var world := to_global(point)
	world.y = minf(world.y - 0.015, TERRAIN.rendered_ground_y(world) - 0.025)
	return to_local(world)

func _add_triangle(builder: SurfaceTool, points: PackedVector3Array, uv: PackedVector2Array, normal: Vector3) -> void:
	for index in range(3):
		builder.set_normal(normal)
		builder.set_uv(uv[index])
		builder.add_vertex(points[index])

func update_occlusion(eye_world: Vector3, feet_world: Vector3, body_height: float, delta: float) -> void:
	var eye := to_local(eye_world)
	var head := to_local(feet_world + Vector3.UP * (body_height * 0.84))
	var chest := to_local(feet_world + Vector3.UP * (body_height * 0.54))
	for i in range(_parts.size()):
		var occluded := _covers(eye, head, _triangles[i]) or _covers(eye, chest, _triangles[i])
		var target := COVERAGE if occluded else 1.0
		var next := target if delta <= 0.0 else move_toward(_coverage[i], target, delta * (8.0 if occluded else 4.5))
		if next != _coverage[i]:
			_coverage[i] = next
			_parts[i].set_instance_shader_parameter("card_opacity", next)

func _covers(eye: Vector3, sample: Vector3, triangles: Array) -> bool:
	for triangle: Dictionary in triangles:
		var v: PackedVector3Array = triangle["v"]
		var normal: Vector3 = triangle["normal"]
		if normal.dot(eye - v[0]) <= 0.0:
			continue
		var hit: Variant = Geometry3D.segment_intersects_triangle(eye, sample, v[0], v[1], v[2])
		if hit == null:
			continue
		var weights := Geometry3D.get_triangle_barycentric_coords(hit, v[0], v[1], v[2])
		var uv: PackedVector2Array = triangle["uv"]
		var sample_uv := uv[0] * weights.x + uv[1] * weights.y + uv[2] * weights.z
		var pixel := Vector2i(sample_uv * Vector2(_atlas_image.get_size())).clamp(Vector2i.ZERO, _atlas_image.get_size() - Vector2i.ONE)
		if _atlas_image.get_pixelv(pixel).a >= CUTOUT:
			return true
	return false
