extends RefCounted
## Scoping, material reuse and occlusion updates for village and world chunks.
## Gameplay continues to use original placement and collision objects.

const MESH_GROUP := preload("res://scripts/projected_scenery/mesh_occluder.gd")
const BATTLE_CARD_TILT := deg_to_rad(-27.0)
const BATTLE_UP := Vector3(0.0, cos(BATTLE_CARD_TILT), sin(BATTLE_CARD_TILT))
const PROFILE := preload("res://scripts/projected_scenery/profile.gd")
const GEOMETRY := preload("res://scripts/projected_scenery/card_geometry.gd")
const OBJECT := preload("res://scripts/projected_scenery/card_object.gd")
const VILLAGE_MATERIAL := preload("res://scripts/hd_village_prop_snow.gdshader")
const VILLAGE_CARD_MATERIAL := preload("res://shaders/village_painted_card.gdshader")
const BLOSSOM_SHADER := preload("res://shaders/village_v2_bank_blossoms.gdshader")

var occluded_coverage := preload("res://scripts/projected_object_fade.gd").OCCLUDED_COVERAGE
var mesh_groups: Array[MESH_GROUP] = []
var objects: Array[OBJECT] = []
var geometry := GEOMETRY.new()
var _shadow_materials: Dictionary[Texture2D, StandardMaterial3D] = {}
var _fallback_materials: Dictionary = {}
var _converted_materials: Dictionary[ShaderMaterial, ShaderMaterial] = {}


func project(card: Sprite3D, role: String, shading: ShaderMaterial = null,
		uniform_fade := false, occludes := true, authored: Dictionary = {}) -> OBJECT:
	if card.texture == null or card.region_enabled or not card.visible:
		return null
	var kind := PROFILE.choose(role, card.texture, StringName(card.get_meta("projected_profile", &"")))
	var data := authored
	if data.is_empty():
		data = geometry.build(card, kind)
	else:
		kind = &"painted_facets"
	if data.is_empty():
		return null
	var material := shading if shading else card.material_override as ShaderMaterial
	if material == null:
		material = village_material(card, kind)
	if material.shader == VILLAGE_MATERIAL:
		material = adapt_village_card(material)
		card.material_override = material
	if material.shader == VILLAGE_CARD_MATERIAL:
		material.set_shader_parameter("preserve_painted_lighting", true)
	var node := OBJECT.new()
	node.name = card.name + "Depth"
	card.get_parent().add_child(node, true)
	var fade_uniform := &"card_opacity" if uniform_fade else (
			&"material_card_opacity" if material.shader == VILLAGE_CARD_MATERIAL else &"")
	node.build(card, data, geometry.image_for(card.texture), material, shadow_for(card.texture),
			kind, fade_uniform, occludes and material.shader != BLOSSOM_SHADER)
	node.group_fade.occluded_coverage = occluded_coverage
	objects.append(node)
	return node



func adapt_village_card(original: ShaderMaterial) -> ShaderMaterial:
	if not _converted_materials.has(original):
		var ink := ShaderMaterial.new()
		ink.shader = VILLAGE_CARD_MATERIAL
		ink.render_priority = original.render_priority
		for entry: Dictionary in ink.shader.get_shader_uniform_list():
			var key: StringName = entry.name
			var value: Variant = original.get_shader_parameter(key)
			if value != null:
				ink.set_shader_parameter(key, value)
		_converted_materials[original] = ink
	return _converted_materials[original]

func village_material(card: Sprite3D, kind: StringName) -> ShaderMaterial:
	var key := [card.texture, kind, card.modulate]
	if not _fallback_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = VILLAGE_CARD_MATERIAL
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


func register_mesh_group(anchor: Node3D, translucent: Shader) -> void:
	var group := MESH_GROUP.new()
	group.group_fade.occluded_coverage = occluded_coverage
	group.setup(anchor, translucent)
	mesh_groups.append(group)


func remove_scope(scope: Node) -> void:
	for i in range(mesh_groups.size() - 1, -1, -1):
		var anchor := mesh_groups[i].anchor
		if not is_instance_valid(anchor) or anchor == scope or scope.is_ancestor_of(anchor):
			mesh_groups.remove_at(i)
	for i in range(objects.size() - 1, -1, -1):
		if not is_instance_valid(objects[i]) or scope.is_ancestor_of(objects[i]):
			objects.remove_at(i)


func update_battle(eye: Vector3, feet: Vector3, height: float, delta: float) -> void:
	_update_coverage(eye, feet, height, delta, BATTLE_UP)


func update(eye: Vector3, feet: Vector3, height: float, delta: float) -> void:
	_update_coverage(eye, feet, height, delta, Vector3.UP)


func _update_coverage(eye: Vector3, feet: Vector3, height: float, delta: float, actor_up: Vector3) -> void:
	if delta <= 0.0:
		return
	var samples: Array[Vector3] = [feet + Vector3.UP * height * 0.84,
		feet + Vector3(-0.12, height * 0.54, 0), feet + Vector3(0.12, height * 0.54, 0)]
	if not mesh_groups.is_empty():
		# Two successive crowns or a rail on a downhill approach can mask just
		# the skirt and feet. Check each solid independently, also below the
		# shoulders. Painted cards keep their original three sightlines.
		var solid: Array[Vector3]
		# At a low camera angle the tilted head projects above the vertical
		# probes. Keep the two shoulder rays and follow the actual card axis.
		if actor_up == Vector3.UP:
			solid = [samples[0], samples[1], samples[2], feet + Vector3.UP * height * 0.36,
				feet + Vector3.UP * height * 0.14, feet + Vector3.UP * height * 0.58]
		else:
			var rise := actor_up * height
			solid = [feet + rise * 0.89, samples[1], samples[2], feet + rise * 0.34,
				feet + rise * 0.15, feet + rise * 0.52, feet + rise * 0.73]
		# Every test segment lies inside this box. Reject distant scenery before
		# computing inverse transforms, but let recovering fades finish.
		var sight := AABB(eye, Vector3.ZERO)
		for point in solid:
			sight = sight.expand(point)
		sight = sight.grow(0.001)
		for group in mesh_groups:
			if not group.overlaps_sight(sight):
				if group.group_fade.coverage < 1.0:
					group.group_fade.update(false, delta)
				continue
			var blocked := group.blocks(eye, solid if group.has_voxels() else samples)
			group.group_fade.update(blocked, delta)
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
