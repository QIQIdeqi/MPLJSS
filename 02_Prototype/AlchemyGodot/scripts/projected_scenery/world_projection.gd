extends RefCounted
## Scoping, material reuse and occlusion updates for village and world chunks.
## Gameplay continues to use original placement and collision objects.

const PROFILE := preload("res://scripts/projected_scenery/profile.gd")
const GEOMETRY := preload("res://scripts/projected_scenery/card_geometry.gd")
const OBJECT := preload("res://scripts/projected_scenery/card_object.gd")
const VILLAGE_MATERIAL := preload("res://scripts/hd_village_prop_snow.gdshader")
const BLOSSOM_SHADER := preload("res://shaders/village_v2_bank_blossoms.gdshader")

var objects: Array[OBJECT] = []
var geometry := GEOMETRY.new()
var _shadow_materials: Dictionary[Texture2D, StandardMaterial3D] = {}
var _fallback_materials: Dictionary = {}


func project(card: Sprite3D, role: String, shading: ShaderMaterial = null,
		uniform_fade := false, occludes := true) -> OBJECT:
	if card.texture == null or card.region_enabled or not card.visible:
		return null
	var kind := PROFILE.choose(role, card.texture)
	var data := geometry.build(card, kind)
	if data.is_empty():
		return null
	var material := shading if shading else card.material_override as ShaderMaterial
	if material == null:
		material = village_material(card, kind)
	var node := OBJECT.new()
	node.name = card.name + "Depth"
	node.set_meta("projected_world_card", true)
	card.get_parent().add_child(node, true)
	node.build(card, data, geometry.image_for(card.texture), material, shadow_for(card.texture),
			kind, uniform_fade, occludes and material.shader != BLOSSOM_SHADER)
	objects.append(node)
	return node


func village_material(card: Sprite3D, kind: StringName) -> ShaderMaterial:
	var key := [card.texture, kind, card.modulate]
	if not _fallback_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = VILLAGE_MATERIAL
		material.set_shader_parameter("albedo_texture", card.texture)
		material.set_shader_parameter("tint", card.modulate)
		material.set_shader_parameter("surface_kind", 0 if kind in [&"canopy", &"plant", &"bush"] else 8)
		material.set_shader_parameter("facet_screen_dither", true)
		_fallback_materials[key] = material
	return _fallback_materials[key]


func shadow_for(texture: Texture2D) -> StandardMaterial3D:
	if not _shadow_materials.has(texture):
		var shadow := StandardMaterial3D.new()
		shadow.cull_mode = BaseMaterial3D.CULL_DISABLED
		shadow.albedo_texture = texture
		shadow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		shadow.alpha_scissor_threshold = 0.46
		_shadow_materials[texture] = shadow
	return _shadow_materials[texture]


func remove_scope(scope: Node) -> void:
	for i in range(objects.size() - 1, -1, -1):
		if not is_instance_valid(objects[i]) or scope.is_ancestor_of(objects[i]):
			objects.remove_at(i)


func update(eye: Vector3, feet: Vector3, height: float, delta: float) -> void:
	if delta <= 0.0:
		return
	var samples: Array[Vector3] = [feet + Vector3.UP * height * 0.84,
		feet + Vector3(-0.12, height * 0.54, 0), feet + Vector3(0.12, height * 0.54, 0)]
	for piece in objects:
		if not is_instance_valid(piece):
			continue
		var blocked := piece.occludes and piece.global_position.distance_squared_to(feet) < 25.0 \
				and piece.blocks(eye, samples)
		piece.group_fade.update(blocked, delta)


func sync_snow(amount: float) -> void:
	for piece in objects:
		if is_instance_valid(piece) and piece.temporary_material:
			piece.temporary_material.set_shader_parameter("snow_cover", amount)
