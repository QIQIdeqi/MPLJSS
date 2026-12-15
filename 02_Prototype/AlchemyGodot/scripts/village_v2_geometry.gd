extends Node3D

## Art and geometry shared by the calibration scene and the playable village.
const WATER_SHADER := preload("res://shaders/hd_village_water.gdshader")
const PIXEL_SIZE_128 := 1.0 / 128.0

## Global transform by walking Node3D parents: identical to global_transform in the tree,
## and still correct while GreyfordV2 is built off-tree on a worker (T-5 prebuild).
static func chain_xform(node: Node3D) -> Transform3D:
	var xform := node.transform
	var parent := node.get_parent() as Node3D
	while parent != null:
		xform = parent.transform * xform
		parent = parent.get_parent() as Node3D
	return xform
const CARD_TILT_DEG := -27.0

var texture_cache: Dictionary[String, Texture2D] = {}
var mat_cache: Dictionary[String, StandardMaterial3D] = {}


func _make_prop_128(parent: Node3D, prop_name: String, file_name: String, pos: Vector3, cast_shadows: bool, collider_size := Vector3.ZERO) -> Node3D:
	var g := _group(parent, prop_name, pos)
	var tex := _load_block1_tex(file_name)
	var w := float(tex.get_width()) * PIXEL_SIZE_128 if tex != null else 0.8
	_add_contact_shadow(g, w * 0.82, maxf(0.28, w * 0.36))
	_make_sprite_128(g, "Card", tex, Vector3.ZERO, cast_shadows)
	if collider_size.length_squared() > 0.001:
		_solid(g, "Body", Vector3(0.0, collider_size.y * 0.5, 0.0), collider_size)
	return g


func _make_sprite_128(parent: Node3D, node_name: String, tex: Texture2D, pos: Vector3, cast_shadows: bool) -> Sprite3D:
	var s := Sprite3D.new()
	s.name = node_name
	# Godot renames repeated siblings to @Sprite3D@…; retain the authored
	# role for the optional volumetric representation.
	s.set_meta(&"village_source", node_name)
	s.pixel_size = PIXEL_SIZE_128 # Guardrail 2: strictly locked 128 px/u
	if tex != null:
		s.texture = tex
		s.offset = Vector2(0.0, float(tex.get_height()) * 0.5 - float(tex.get_meta("foot_padding_px", 0.0)))
	s.position = pos
	s.rotation_degrees = Vector3(CARD_TILT_DEG, 0.0, 0.0) # Guardrail 3: yaw=0, tilt=-27 deg
	s.shaded = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.alpha_scissor_threshold = 0.46
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(s)
	return s


func _add_contact_shadow(parent: Node3D, w: float, d: float) -> void:
	contact_shadow(parent, w, d, 0.012)


static func contact_shadow(parent: Node3D, w: float, d: float, y_offset: float) -> void:
	# These soft footprints are linearly filtered and never use mipmaps.
	# Share the imported texture without writing to its backing Image during
	# an in-tree build or when prebuilding the same village on a worker.
	var tex := preload("res://art/village_v2/block1_sw/contact_shadow.png")
	var s := Sprite3D.new()
	s.name = "ContactShadow"
	s.texture = tex
	s.pixel_size = w / maxf(1.0, float(tex.get_width()))
	s.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	s.position = Vector3(0.0, y_offset, 0.0)
	s.scale = Vector3(1.0, d / maxf(0.01, w * (float(tex.get_height()) / maxf(1.0, float(tex.get_width())))), 1.0)
	s.shaded = false
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	parent.add_child(s)


func _textured_box(parent: Node3D, part_name: String, center: Vector3, size: Vector3, tex_file: String, solid: bool, yaw_deg: float) -> Node3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = _tiled_mat(tex_file, size)
	if solid:
		var body := _solid(parent, part_name, center, size)
		body.rotation_degrees.y = yaw_deg
		body.add_child(part)
		return body
	part.name = part_name
	part.position = center
	part.rotation_degrees.y = yaw_deg
	parent.add_child(part, true)
	return part


func _tiled_mat(tex_file: String, _size: Vector3) -> StandardMaterial3D:
	# 128 px/u world-space triplanar tiling so ground pixel density matches Sprite3D 1:1
	var key := tex_file
	if not mat_cache.has(key):
		var m := StandardMaterial3D.new()
		var tex := _load_block1_tex(tex_file)
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(1.0, 1.0, 1.0) # 128px texture covers 1.0u = 128 px/u
		m.roughness = 0.95
		mat_cache[key] = m
	return mat_cache[key]


func _load_block1_tex(file_name: String) -> Texture2D:
	if texture_cache.has(file_name):
		return texture_cache[file_name]
	var res_path := "res://art/village_v2/block1_sw/" + file_name
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	# The imported terrain tiles already include the full mip chain and
	# never need a sprite baseline. Don't read them back during prebuild.
	if tex != null and file_name.begins_with("tile_"):
		texture_cache[file_name] = tex
		return tex
	var img: Image = tex.get_image() if tex != null else null
	if img == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			img = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		push_error("Missing V2 texture: " + res_path)
		return null
	if img.is_compressed() or not img.has_mipmaps():
		img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	# Source PNGs may not have import sidecars yet; keep the same filtering contract in F6 and exports.
	if not img.has_mipmaps():
		img.fix_alpha_edges()
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	elif tex == null:
		tex = ImageTexture.create_from_image(img)
	# Ignore alpha fringes discarded by the same 0.46 threshold as the cards.
	var visible_bottom := 0
	for y in range(img.get_height() - 1, -1, -1):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a >= 0.46:
				visible_bottom = y + 1
				break
		if visible_bottom > 0:
			break
	tex.set_meta("foot_padding_px", img.get_height() - visible_bottom)
	texture_cache[file_name] = tex
	return tex


func _group(parent: Node3D, group_name: String, center: Vector3) -> Node3D:
	var group := Node3D.new()
	group.name = group_name
	group.position = center
	parent.add_child(group, true)
	return group


func _solid(parent: Node3D, body_name: String, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = center
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body, true)
	return body
