extends RefCounted
## Playback of transparent upstream PixelFX frames in the battle's ground coordinates.

const HD_ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const SHEETS := preload("res://scripts/eleven_pixelfx_sheets.gd").SHEETS
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const FLOOR_HEIGHT := 7.0
const GRID := Vector2(6, 4)

var world: Node3D
var canvas: Node2D
var state: Dictionary
var id: String
var event_name: String
var time := 0.0
var cursor := 0
var sprites: Array[Node] = []
var clipped_surfaces: Array[Node] = []
var surfaces_used := 0
var draw_order := 0
var sample_height := Callable()
var rune_projectile # Lazily allocated for redirected distillery bodies only.


func billboard(key: String, phase: float, at: Vector2, height: float, width: float,
		visible_height: float, tint := Color.WHITE, angle := 0.0) -> void:
	var rx := _axis()
	var dy := _down()
	var right := rx * cos(angle) + dy * sin(angle)
	var down := dy * cos(angle) - rx * sin(angle)
	quad(key, phase, _point(at, height), right * width, down * visible_height, tint)


func ground(key: String, phase: float, at: Vector2, height: float, axis: Vector2,
		cross_axis: Vector2, tint := Color.WHITE) -> void:
	quad(key, phase, _point(at, height), _ground(axis), _ground(cross_axis), tint)

func ground_texture(texture: Texture2D, at: Vector2, height: float, axis: Vector2,
		cross_axis: Vector2, tint: Color) -> void:
	_textured_quad(texture, Rect2(Vector2.ZERO, texture.get_size()), _point(at, height),
			_ground(axis), _ground(cross_axis), tint, Vector2i.ONE)


func _sheet(key: String) -> Texture2D:
	return SHEETS[key]


func _region(tex: Texture2D, phase: float) -> Rect2:
	var cell := tex.get_size() / GRID
	var frame := clampi(floori(phase * 24), 0, 23)
	return Rect2(Vector2(frame % 6, floori(frame / 6.0)) * cell, cell)


func _draw_clipped(tex: Texture2D, polygon: PackedVector2Array, uv: PackedVector2Array,
		indices: PackedInt32Array, heights: PackedFloat32Array, tint: Color) -> void:
	tex = PALETTE.texture_for(tex, id)
	if surfaces_used == clipped_surfaces.size():
		if world != null:
			var surface := MeshInstance3D.new()
			surface.mesh = ImmediateMesh.new()
			surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(surface)
			clipped_surfaces.append(surface)
		else:
			var surface := Polygon2D.new()
			surface.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			canvas.add_child(surface)
			clipped_surfaces.append(surface)
	var surface = clipped_surfaces[surfaces_used]
	surfaces_used += 1
	draw_order += 1
	surface.show()
	if world != null:
		surface.material_override = HD_ATLAS.sheet(tex, Vector2i(GRID), 0, mini(draw_order, 64))
		var mesh: ImmediateMesh = surface.mesh
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		mesh.surface_set_color(tint)
		for index in indices:
			mesh.surface_set_uv(uv[index] / tex.get_size())
			mesh.surface_add_vertex(_point(polygon[index], heights[index]) * 0.01)
		mesh.surface_end()
	else:
		var flat := PackedVector2Array()
		for index in polygon.size():
			flat.append(_flat(_point(polygon[index], heights[index])))
		var faces: Array[PackedInt32Array] = []
		for index in range(0, indices.size(), 3):
			faces.append(indices.slice(index, index + 3))
		surface.texture = tex
		surface.color = tint
		surface.polygon = flat
		surface.polygons = faces
		surface.uv = uv
		surface.z_index = mini(draw_order, 64)


func quad(key: String, phase: float, center: Vector3, right: Vector3, down: Vector3,
		tint := Color.WHITE) -> void:
	var tex := PALETTE.texture_for(_sheet(key), id)
	_textured_quad(tex, _region(tex, phase), center, right, down, tint)

func _textured_quad(tex: Texture2D, region: Rect2, center: Vector3, right: Vector3, down: Vector3,
		tint: Color, grid := Vector2i(GRID)) -> void:
	if right.cross(down).length_squared() < 0.00001 or tint.a <= 0.005:
		return
	var cell := region.size
	if cursor == sprites.size():
		if world != null:
			var sprite := Sprite3D.new()
			sprite.pixel_size = 0.01
			sprite.shaded = false
			sprite.double_sided = true
			sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			sprite.region_enabled = true
			world.add_child(sprite)
			sprites.append(sprite)
		else:
			var sprite := Sprite2D.new()
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sprite.region_enabled = true
			sprite.region_filter_clip_enabled = true
			canvas.add_child(sprite)
			sprites.append(sprite)
	var sprite = sprites[cursor]
	cursor += 1
	draw_order += 1
	sprite.show()
	# A path can alternate between a glass/stone shader and a PixelFX
	# accent in the same slot. Never leak a custom shader onto the next sheet.
	if rune_projectile != null and sprite.texture != tex:
		if world != null:
			sprite.material_override = null
		else:
			sprite.material = null
	sprite.texture = tex
	sprite.region_rect = region
	sprite.modulate = tint
	var x := right / cell.x
	var y := down / cell.y
	if world != null:
		sprite.transform = Transform3D(Basis(x, -y, x.cross(-y).normalized()), center * 0.01)
		sprite.render_priority = mini(draw_order, 64)
		HD_ATLAS.dress(sprite, grid)
	else:
		sprite.transform = Transform2D(_flat(x), _flat(y), _flat(center) - canvas.position)
		sprite.z_index = mini(draw_order, 64)


func _point(at: Vector2, height: float = 0.0) -> Vector3:
	return Vector3(at.x, height + FLOOR_HEIGHT + floor_elevation(at), at.y)


func floor_elevation(at: Vector2) -> float:
	return float(sample_height.call(at)) if world != null and sample_height.is_valid() else 0.0


func _ground(v: Vector2) -> Vector3:
	return Vector3(v.x, 0, v.y)


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z - v.y)


func _axis() -> Vector3:
	# A projectile can paint frame zero before its world is attached.
	if world != null and world.is_inside_tree():
		var cam := world.get_viewport().get_camera_3d()
		if cam != null:
			return cam.global_basis.x.normalized()
	return Vector3.RIGHT


func _down() -> Vector3:
	if world != null and world.is_inside_tree():
		var cam := world.get_viewport().get_camera_3d()
		if cam != null:
			return -cam.global_basis.y.normalized()
	return Vector3.DOWN
