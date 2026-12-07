extends RefCounted

const GARDEN := preload("res://scripts/village_v2_mill_garden.gd")
const BLOOMS := preload("res://scripts/village_v2_fishing_bank.gd")
const OAK := preload("res://art/village_hd/generated/Oak.png")
const HERB_RACK := preload("res://art/village_hd/HerbRack.png")
const PANORAMA := preload("res://art/village_v2/1796136164845-4e597154.jpg")
const HEDGE := "block1_sw/prop_hedge_border.png"
const SHRUB := "block1_sw/prop_bank_bush.png"


static func build(full) -> void:
	var garden: Node3D = full.host._group(full, "AlchemyGarden", Vector3.ZERO)
	build_cellar_wall(full, garden)
	var beds: Node3D = full.host._group(garden, "TerraceHerbs", Vector3.ZERO)
	# The planting strip is at the foot of the retaining wall. Keep the door
	# landing above it and the paths to both stair mouths free.
	var bed_outline := PackedVector2Array([Vector2(-11.08, -1.76), Vector2(-9.16, -1.79),
		Vector2(-8.92, -1.53), Vector2(-9.35, -1.24), Vector2(-10.24, -1.34), Vector2(-10.99, -1.56)])
	beds.set_meta(&"grass_exclusion_xz", bed_outline)
	full.build_dirt_surface(bed_outline, full.host._tiled_mat("tile_dirt_road.png", Vector3.ONE),
		0.009, "HerbBedSoil", "HerbBedSoilFringe")
	GARDEN.fence(full, beds, [Vector2(-11.1, -1.74), Vector2(-11.00, -1.55),
		Vector2(-10.33, -1.36), Vector2(-9.96, -1.32)])
	GARDEN.fence(full, beds, [Vector2(-9.62, -1.27), Vector2(-9.37, -1.24), Vector2(-8.94, -1.49)])

	var grove: Node3D = full.host._group(garden, "EastHerbGrove", Vector3.ZERO)
	GARDEN.fence(full, grove, [Vector2(-7.50, -2.62), Vector2(-6.75, -2.39),
		Vector2(-6.11, -2.15), Vector2(-5.54, -1.85)])
	GARDEN.fence(full, grove, [Vector2(-5.12, -2.05), Vector2(-4.83, -2.21), Vector2(-4.37, -2.55)])
	var rack_at := Vector3(-4.83, 0.0, -2.76)
	var rack: Sprite3D = full.host._make_sprite_128(grove, "DryingHerbs", HERB_RACK, rack_at, true)
	# The source is a 512 px canvas; the last opaque foot pixel is at y=485.
	rack.offset.y = 230.0
	rack.scale = Vector3.ONE * (0.72 / (414.0 * rack.pixel_size))
	full.host._solid(grove, "DryingRackFrame", rack_at + Vector3.UP * 0.30, Vector3(0.72, 0.60, 0.17))

	# Low, overlapping clumps along the terrace; a deeper irregular border
	# behind the east fence leaves the grass visible through the open gateway.
	for row: Vector3 in [Vector3(-10.82, -1.65, 0.22), Vector3(-10.28, -1.62, 0.26),
			Vector3(-9.75, -1.60, 0.30), Vector3(-9.23, -1.56, 0.24),
			Vector3(-7.43, -2.90, 0.39), Vector3(-6.83, -2.64, 0.43),
			Vector3(-6.20, -2.43, 0.35), Vector3(-5.67, -2.19, 0.32), Vector3(-4.39, -2.72, 0.34)]:
		var hedge: Sprite3D = full.card(garden, "HerbBorder", HEDGE, Vector3(row.x, 0.011, row.y), row.z)
		hedge.flip_h = int(absf(row.x) * 10.0) % 2 == 0
	BLOOMS.add_flowers(full, garden, Rect2(8, 4, 35, 33), 2, Color("#ca91dc"), [
		Vector3(-10.82, -1.57, 0.31), Vector3(-10.59, -1.54, 0.24), Vector3(-9.84, -1.49, 0.32),
		Vector3(-9.52, -1.43, 0.23), Vector3(-9.21, -1.49, 0.26), Vector3(-7.31, -2.72, 0.41),
		Vector3(-6.59, -2.46, 0.34), Vector3(-5.89, -2.15, 0.38), Vector3(-4.40, -2.68, 0.37)], true)
	BLOOMS.add_flowers(full, garden, Rect2(65, 8, 26, 30), 0, Color("#fff2dc"), [
		Vector3(-10.67, -1.59, 0.24), Vector3(-10.20, -1.54, 0.30), Vector3(-9.89, -1.43, 0.22),
		Vector3(-9.39, -1.49, 0.29), Vector3(-6.97, -2.55, 0.36), Vector3(-6.38, -2.42, 0.39),
		Vector3(-5.63, -2.14, 0.32), Vector3(-4.55, -2.61, 0.34)], true)
	BLOOMS.add_flowers(full, garden, Rect2(95, 4, 32, 35), 1, Color("#e5bb43"), [
		Vector3(-10.94, -1.64, 0.22), Vector3(-10.39, -1.48, 0.29), Vector3(-9.63, -1.54, 0.28),
		Vector3(-9.12, -1.61, 0.21), Vector3(-7.04, -2.71, 0.40), Vector3(-6.21, -2.34, 0.32),
		Vector3(-5.74, -2.21, 0.34), Vector3(-4.89, -2.43, 0.31)], true)

	# Broadleaf silhouettes fill the gaps between the mapped conifers, at
	# different distances from the walking plane so the canopy has depth.
	for row: Vector3 in [Vector3(-13.36, -3.10, 1.43), Vector3(-12.58, -4.55, 2.05),
			Vector3(-11.33, -4.89, 2.17), Vector3(-10.05, -4.36, 1.74),
			Vector3(-8.09, -3.72, 1.55), Vector3(-7.48, -4.48, 2.13),
			Vector3(-6.49, -3.45, 1.43), Vector3(-5.48, -3.72, 1.76)]:
		var tree: Node3D = full.host._group(grove, "HerbWoodland", Vector3(row.x, 0.0, row.y))
		var crown: Sprite3D = full.host._make_sprite_128(tree, "Canopy", OAK, Vector3.ZERO, true)
		crown.scale = Vector3.ONE * row.z / (OAK.get_height() * crown.pixel_size)
		crown.flip_h = row.z < 1.76
		crown.set_meta(&"village_alchemy_canopy", true)
		full.host._add_contact_shadow(tree, row.z * 0.48, row.z * 0.21)
		full.host._solid(tree, "HerbTreeTrunk", Vector3.UP * 0.20, Vector3(row.z * 0.10, 0.40, row.z * 0.10))
	for row: Vector3 in [Vector3(-13.07, -2.83, 0.52), Vector3(-12.95, -3.32, 0.67),
			Vector3(-8.23, -3.39, 0.59), Vector3(-7.62, -3.20, 0.67),
			Vector3(-6.57, -2.98, 0.62), Vector3(-5.60, -2.80, 0.49)]:
		full.card(grove, "WoodlandShrub", SHRUB, Vector3(row.x, 0.0, row.y), row.z)


static func build_cellar_wall(full, garden: Node3D) -> void:
	# Keep the cellar opening registered to the terrace frontage.
	var west: Vector3 = full.vec(full.layout.platform[3])
	var east: Vector3 = full.vec(full.layout.platform[2])
	var along := west.direction_to(east)
	var outward := along.cross(Vector3.UP)
	var foot := west.lerp(east, 0.56)
	foot.y = 0.012
	var cellar := SurfaceTool.new()
	cellar.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Only the arched doorway, jambs and little timber hood use the panoramic
	# artwork. Masonry stays exposed between the arch and each climbing vine.
	var arch := PackedVector2Array([Vector2(236, 337), Vector2(236, 324), Vector2(238, 318),
		Vector2(243, 314), Vector2(248, 312), Vector2(256, 313), Vector2(263, 317),
		Vector2(266, 324), Vector2(266, 339), Vector2(260, 339), Vector2(258, 337)])
	wall_cutout(cellar, arch, Vector2(251, 338), foot + outward * 0.027, along, outward, Vector2(0.014, 0.015))
	var hood := PackedVector2Array([Vector2(224, 306), Vector2(230, 302), Vector2(268, 306),
		Vector2(271, 307), Vector2(269, 314), Vector2(225, 309)])
	wall_cutout(cellar, hood, Vector2(251, 338), foot + outward * 0.073, along, outward, Vector2(0.014, 0.015))
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = PANORAMA
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.98
	var door := MeshInstance3D.new()
	door.name = "CellarArch"
	door.mesh = cellar.commit()
	door.material_override = paint
	garden.add_child(door)

	var ivy := SurfaceTool.new()
	ivy.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left := PackedVector2Array([Vector2(191, 333), Vector2(192, 322), Vector2(190, 317),
		Vector2(193, 310), Vector2(191, 303), Vector2(194, 299), Vector2(191, 295),
		Vector2(192, 290), Vector2(200, 291), Vector2(202, 295), Vector2(199, 303),
		Vector2(202, 310), Vector2(199, 316), Vector2(200, 325), Vector2(199, 334)])
	var right := PackedVector2Array([Vector2(273, 337), Vector2(271, 329), Vector2(274, 322),
		Vector2(271, 314), Vector2(274, 309), Vector2(272, 304), Vector2(275, 300),
		Vector2(278, 303), Vector2(279, 310), Vector2(277, 317), Vector2(281, 322),
		Vector2(279, 329), Vector2(280, 337)])
	for row: Vector3 in [Vector3(-1.19, 0.013, 0.012), Vector3(-0.93, 0.016, 0.013),
			Vector3(-0.64, 0.014, 0.016), Vector3(-0.42, 0.016, 0.012),
			Vector3(0.32, 0.014, 0.015), Vector3(0.54, 0.017, 0.012)]:
		var use_left := row.y < 0.015
		wall_cutout(ivy, left if use_left else right, Vector2(196, 334) if use_left else Vector2(276, 337),
			foot + along * row.x + outward * 0.036, along, outward, Vector2(row.y, row.z))
	var leaves := ShaderMaterial.new()
	leaves.shader = preload("res://shaders/village_v2_bank_blossoms.gdshader")
	leaves.set_shader_parameter("paint", PANORAMA)
	leaves.set_shader_parameter("crop_uv", Vector4(0, 0, 1, 1))
	leaves.set_shader_parameter("species", 2)
	var climbers := MeshInstance3D.new()
	climbers.name = "WallClimbers"
	climbers.mesh = ivy.commit()
	climbers.material_override = leaves
	garden.add_child(climbers)


static func wall_cutout(tool: SurfaceTool, pixels: PackedVector2Array, pivot: Vector2,
		foot: Vector3, along: Vector3, normal: Vector3, meters_per_pixel: Vector2) -> void:
	# Triangulation is CCW in source pixels; flipping the source Y to world
	# height gives Godot's front-face winding on the outward-facing wall.
	for index in Geometry2D.triangulate_polygon(pixels):
		var p := pixels[index]
		var offset := (p - pivot) * meters_per_pixel
		tool.set_normal(normal)
		tool.set_uv((p + Vector2(0.5, 0.5)) / Vector2(PANORAMA.get_size()))
		tool.add_vertex(foot + along * offset.x - Vector3.UP * offset.y)
