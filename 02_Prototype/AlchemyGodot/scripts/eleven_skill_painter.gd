extends RefCounted
## Playback of transparent upstream PixelFX frames in the battle's ground coordinates.

const HD_ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const SHEETS := preload("res://scripts/eleven_pixelfx_sheets.gd").SHEETS
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const STAR := preload("res://scripts/eleven_star_remix.gd")
const CRYSTAL := preload("res://scripts/eleven_crystal_remix.gd")
const AETHER := preload("res://scripts/eleven_aether_remix.gd")
const STAR_RECIPES := preload("res://scripts/star_recipe_fx.gd")
const CRYSTAL_RECIPES := preload("res://scripts/crystal_recipe_fx.gd")
const AETHER_RECIPES := preload("res://scripts/aether_recipe_fx.gd")
const FLOOR_HEIGHT := 7.0
const GRID := Vector2(6, 4)

var world: Node3D
var canvas: Node2D
var actor_basis := Basis.IDENTITY
var state: Dictionary
var id: String
var event_name: String
var time := 0.0
var peel_elapsed := 0.0
var peel_at := Vector2.ZERO
var peel_facing := Vector2.DOWN
var peel_layer := 0
var peel_cast_age := 0.0
var cursor := 0
var sprites: Array[Node] = []
var clipped_surfaces: Array[Node] = []
var surfaces_used := 0
var draw_order := 0
var sample_height := Callable()
var ember_light: OmniLight3D


func setup(info: Dictionary) -> void:
	sample_height = info.get("surface_y", Callable())
	id = String(info.skill_id)
	event_name = String(info.event)
	state = info.state
	peel_at = info.target
	peel_facing = state.get("facing", Vector2.DOWN)
	peel_layer = clampi(int(state.get("layers", 0)), 0, 2)
	peel_cast_age = float(state.get("age", 0.0))


func render(delta: float) -> bool:
	cursor = 0
	surfaces_used = 0
	draw_order = 0
	if canvas != null and id == "sk_mica_armor" and event_name in ["peel", "cast"]:
		var feet := peel_at if event_name == "peel" else Vector2(state.player_pos)
		canvas.position = feet + (Vector2.DOWN if _looking_at_back() else Vector2.UP)
	if event_name == "reserve_release":
		if state.get("finished", true):
			return false
		var phase := fposmod(float(state.age) * 2.4, 1.0)
		ground("crystal_mica", phase, state.pos, 18.0, state.dir * 31.0, state.dir.orthogonal() * 18.0,
			Color.WHITE)
	elif event_name == "flight" and id == "sk_vital_scales" and state.get("rune_flight") == "bounce":
		if state.get("finished", true):
			return false
		var phase := clampf(float(state.rune_progress), 0.0, 1.0)
		billboard("aether_dose", phase, state.pos, 18.0 + sin(PI * phase) * 7.0, 20.0, 20.0)
	elif event_name == "peel":
		peel_elapsed += delta
		if peel_elapsed >= 0.30:
			return false
		CRYSTAL.peel(self)
	elif event_name == "cast" and id == "sk_cinder_moths" and state.get("finished", true):
		# If a moth got the kill, the projectile ends but its landed spark can finish.
		time = maxf(time, float(state.age)) + delta
		if not STAR.moth_impact(self):
			return false
	elif event_name == "cast" and not state.get("finished", true):
		time = state.age
		match id:
			"combo_moth_lamp", "combo_hot_rivet":
				STAR_RECIPES.draw(self)
			"combo_polarizer", "combo_crystal_rollers":
				CRYSTAL_RECIPES.draw(self)
			"combo_copy_film", "combo_distilling_scales":
				AETHER_RECIPES.draw(self)
			"sk_magnesium_ribbon", "sk_cinder_moths", "sk_copper_stamp", "sk_ember_flail":
				STAR.draw(self)
			"sk_iceland_prism", "sk_geode_jaws", "sk_mica_armor", "sk_sandcrystal_die":
				CRYSTAL.draw(self)
			"sk_shadow_shuttle", "sk_wraith_whale", "sk_vital_scales":
				AETHER.draw(self)
	else:
		return false
	for index in range(cursor, sprites.size()):
		sprites[index].hide()
	for index in range(surfaces_used, clipped_surfaces.size()):
		clipped_surfaces[index].hide()
	return true


func ember(at: Vector2, height: float, energy: float, reach: float) -> void:
	# One pooled, shadowless light per cast, never a light per moth or fragment.
	if world == null or float(HD_ATLAS.QUALITY.current().decorative_density) < 0.7:
		return
	if ember_light == null:
		ember_light = OmniLight3D.new()
		ember_light.light_color = Color("#ff902d")
		ember_light.shadow_enabled = false
		ember_light.omni_attenuation = 1.6
		world.add_child(ember_light)
	ember_light.position = _point(at,height)*0.01
	ember_light.light_energy = energy
	ember_light.omni_range = reach


func _looking_at_back() -> bool:
	var facing: Vector2 = peel_facing if event_name == "peel" else state.facing
	return facing.y < 0.0 and absf(facing.y) >= absf(facing.x)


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


# Use the faceted top of PixelFX ice-crystal, cutting at its broad belt.
# The belt stays embedded in the floor. Only the tip rises and rotates,
# so there is no flat transparent sheet bridging separate crystals.
func _ground_shard(foot: Vector2, lean: Vector2, rise: float, breadth: float, light: Color) -> void:
	if rise <= 0.1 or breadth <= 0.1:
		return
	var tex := PALETTE.texture_for(_sheet("crystal_prism"), id)
	var region := _region(tex, 0.42)
	region = Rect2(region.position + Vector2(11.0, 7.0), Vector2(20.0, 23.0))
	var spine := _ground(lean) + Vector3.UP * rise
	var root := _point(foot, -3.0)
	_textured_quad(tex, region, root + spine * 0.5, _axis() * breadth, -spine, light)


func _sheet(key: String) -> Texture2D:
	if key == "stone_fault":
		return preload("res://art/vfx/simple_family/stone_fault.png")
	return SHEETS[key]


func _region(tex: Texture2D, phase: float) -> Rect2:
	var cell := tex.get_size() / GRID
	var frame := clampi(floori(phase * 24), 0, 23)
	return Rect2(Vector2(frame % 6, floori(frame / 6.0)) * cell, cell)


## Mask the source frame with the same wall-clipped footprint used by combat.
func ground_clipped(key: String, phase: float, at: Vector2, height: float, axis: Vector2,
		cross_axis: Vector2, outline: PackedVector2Array, tint := Color.WHITE, height_delta := 0.0) -> void:
	var det := axis.cross(cross_axis)
	if outline.size() < 3 or absf(det) < 0.001 or tint.a <= 0.005:
		return
	var corner := at - (axis + cross_axis) * 0.5
	var rect := PackedVector2Array([corner, corner + axis, corner + axis + cross_axis, corner + cross_axis])
	if Geometry2D.is_polygon_clockwise(rect):
		rect.reverse()
	var tex: Texture2D = _sheet(key)
	var region := _region(tex, phase)
	for polygon in Geometry2D.intersect_polygons(rect, outline):
		var indices := Geometry2D.triangulate_polygon(polygon)
		if indices.is_empty():
			continue
		var uv := PackedVector2Array()
		var heights := PackedFloat32Array()
		for point in polygon:
			var rel: Vector2 = point - corner
			var frac := Vector2(rel.cross(cross_axis), axis.cross(rel)) / det
			heights.append(height + (frac.y - 0.5) * height_delta)
			uv.append(region.position + Vector2(0.5, 0.5) + frac.clamp(Vector2.ZERO, Vector2.ONE) * (region.size - Vector2.ONE))
		_draw_clipped(tex, polygon, uv, indices, heights, tint)


func _draw_clipped(tex: Texture2D, polygon: PackedVector2Array, uv: PackedVector2Array,
		indices: PackedInt32Array, heights: PackedFloat32Array, tint: Color) -> void:
	tex = PALETTE.texture_for(tex, id)
	if surfaces_used == clipped_surfaces.size():
		if world != null:
			var surface := MeshInstance3D.new()
			surface.mesh = ImmediateMesh.new()
			if not HD_ATLAS.ART.enabled():
				var material := StandardMaterial3D.new()
				material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				material.cull_mode = BaseMaterial3D.CULL_DISABLED
				material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				surface.material_override = material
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
		var hd := HD_ATLAS.ART.enabled()
		if hd:
			surface.material_override = HD_ATLAS.sheet(tex, Vector2i(GRID), 0, mini(draw_order, 64))
		else:
			var material: StandardMaterial3D = surface.material_override
			material.albedo_texture = tex
			material.albedo_color = tint
			material.render_priority = mini(draw_order, 64)
		var mesh: ImmediateMesh = surface.mesh
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		if hd:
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
	sprite.texture = tex
	sprite.region_rect = region
	sprite.modulate = tint
	var x := right / cell.x
	var y := down / cell.y
	var behind_player := id == "sk_mica_armor"
	if world != null:
		sprite.transform = Transform3D(Basis(x, -y, x.cross(-y).normalized()), center * 0.01)
		sprite.render_priority = draw_order - 32 if behind_player else mini(draw_order, 64)
		HD_ATLAS.dress(sprite, grid)
	else:
		sprite.transform = Transform2D(_flat(x), _flat(y), _flat(center) - canvas.position)
		sprite.z_index = 0 if behind_player else mini(draw_order, 64)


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
