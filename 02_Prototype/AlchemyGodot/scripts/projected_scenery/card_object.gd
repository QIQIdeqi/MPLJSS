extends Node3D
## Single scenery piece and its original artwork. The hidden Sprite3D remains
## an anchor for legacy collision/layout and editor previews.

const FADE := preload("res://scripts/projected_object_fade.gd")
var source: Sprite3D
var art: MeshInstance3D
var shadow: MeshInstance3D
var recipe: Dictionary
var profile: StringName
var group_fade := FADE.new()
var alpha: Image
var surface_material: ShaderMaterial
var temporary_material: ShaderMaterial
var fade_uniform: StringName
var occludes := true
var _bounds: AABB


func build(card: Sprite3D, data: Dictionary, bitmap: Image, shading: ShaderMaterial,
		shadow_material: StandardMaterial3D, kind: StringName, material_fade: StringName, check_occlusion: bool) -> void:
	source = card
	recipe = data
	alpha = bitmap
	profile = kind
	surface_material = shading
	fade_uniform = material_fade
	occludes = check_occlusion
	transform = source.transform
	art = MeshInstance3D.new()
	art.name = "Surface"
	art.mesh = data.mesh
	art.material_override = shading
	art.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Preserve Sprite3D reflection eligibility even for shallow/short cards.
	# Set the marker before SceneTree.node_added notices this visual child.
	art.set_meta("projected_world_card", true)
	art.layers = source.layers
	add_child(art)
	if not fade_uniform.is_empty():
		group_fade.register_piece(art, _set_material_opacity)
	elif occludes:
		group_fade.register_piece(art)
	if source.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and shadow_material:
		shadow = MeshInstance3D.new()
		shadow.name = "StableShadow"
		shadow.mesh = art.mesh
		shadow.material_override = shadow_material
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(shadow)
	_bounds = art.get_aabb().grow(0.001)
	source.hide()


func _set_material_opacity(opacity: float) -> void:
	if is_equal_approx(opacity, 1.0):
		art.material_override = surface_material
		temporary_material = null
	else:
		if temporary_material == null:
			temporary_material = surface_material.duplicate()
			art.material_override = temporary_material
		temporary_material.set_shader_parameter(fade_uniform, opacity)


func blocks(eye: Vector3, world_samples: Array[Vector3]) -> bool:
	if not occludes or not is_visible_in_tree():
		return false
	var inverse := global_transform.affine_inverse()
	var ray_from := inverse * eye
	var mesh_points: PackedVector3Array = recipe.vertices
	var uv_points: PackedVector2Array = recipe.uvs
	var index: PackedInt32Array = recipe.indices
	for sample in world_samples:
		var ray_to := inverse * sample
		if _bounds.intersects_segment(ray_from, ray_to) == null:
			continue
		for i in range(0, index.size(), 3):
			var a := index[i]
			var b := index[i + 1]
			var c := index[i + 2]
			var hit: Variant = Geometry3D.segment_intersects_triangle(ray_from, ray_to,
					mesh_points[a], mesh_points[b], mesh_points[c])
			if hit == null:
				continue
			var w := Geometry3D.get_triangle_barycentric_coords(hit, mesh_points[a], mesh_points[b], mesh_points[c])
			var uv := uv_points[a] * w.x + uv_points[b] * w.y + uv_points[c] * w.z
			var pixel := Vector2i(uv * Vector2(alpha.get_size())).clamp(Vector2i.ZERO, alpha.get_size() - Vector2i.ONE)
			if alpha.get_pixelv(pixel).a >= 0.46:
				return true
	return false
