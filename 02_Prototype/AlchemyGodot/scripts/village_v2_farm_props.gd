extends RefCounted


static func build(layout) -> void:
	var props: Node3D = layout.host._group(layout, "FarmProps", Vector3.ZERO)
	var scarecrow: Node3D = layout.host._make_prop_128(props, "Scarecrow", "prop_scarecrow.png", Vector3(-5.18, 0.030, 4.35), true)
	scarecrow.scale = Vector3.ONE * 0.96
	add_stone_trough(layout.host, props, "StoneTrough", Vector3(-5.88, 0.0, 5.49), 0.98)
	add_stone_trough(layout.host, props, "SouthTrough", Vector3(-3.83, 0.0, 6.04), 0.84)

	var bucket: Node3D = layout.host._group(props, "WaterBarrel", Vector3(-3.02, 0.019, 5.06))
	layout.host._solid(bucket, "Body", Vector3(0, 0.105, 0), Vector3(0.19, 0.21, 0.19))
	layout.host._add_contact_shadow(bucket, 0.29, 0.17)
	var oak: StandardMaterial3D = layout.host._tiled_mat("tile_bridge_plank.png", Vector3.ONE)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("#544636")
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("#508d87")
	water.roughness = 0.34
	var stave := cylinder(bucket, "OakStaves", 0.087, 0.125, 0.22, Vector3(0, 0.11, 0), oak)
	(stave.mesh as CylinderMesh).cap_top = false
	oak = oak.duplicate()
	oak.cull_mode = BaseMaterial3D.CULL_DISABLED
	stave.material_override = oak
	cylinder(bucket, "WaterSurface", 0.116, 0.116, 0.006, Vector3(0, 0.184, 0), water)
	for y: float in [0.044, 0.17]:
		var radius := lerpf(0.087, 0.125, y / 0.22) + 0.003
		var hoop := cylinder(bucket, "Hoop", radius, radius + 0.002, 0.013, Vector3(0, y, 0), iron)
		(hoop.mesh as CylinderMesh).cap_top = false
		(hoop.mesh as CylinderMesh).cap_bottom = false

	for row: Array in [
		["YoungFirWest", Vector3(-6.83, 0.0, 4.32), 0.81],
		["YoungFirEast", Vector3(-6.63, 0.0, 4.39), 0.58],
	]:
		var fir: Node3D = layout.host._group(props, row[0], row[1])
		layout.card(fir, "Card", "full_restoration/pine_short.png", Vector3.ZERO, row[2])
		layout.host._add_contact_shadow(fir, row[2] * 0.43, row[2] * 0.18)
	for point: Vector3 in [Vector3(-6.74, 0, 4.47), Vector3(-4.10, 0.031, 5.62), Vector3(-3.65, 0.031, 5.89)]:
		var flowers: Node3D = layout.host._make_prop_128(props, "FieldFlowers", "prop_bank_bush.png", point, false)
		flowers.scale = Vector3.ONE * 0.36

	var rock: StandardMaterial3D = layout.host._tiled_mat("tile_stone_bank.png", Vector3.ONE)
	for point: Vector3 in [Vector3(-6.18, 0.006, 5.03), Vector3(-6.36, 0.006, 5.07), Vector3(-6.52, 0.006, 5.02), Vector3(-6.67, 0.006, 4.96)]:
		var stone := cylinder(props, "SteppingStone", 0.076, 0.068, 0.016, point, rock)
		stone.scale.z = 0.69


static func add_stone_trough(host, props: Node3D, prop_name: String, center: Vector3, length: float) -> void:
	var trough: Node3D = host._group(props, prop_name, center)
	trough.rotation_degrees.y = -23.0
	var size := Vector3(length, length * 0.24, length * 0.32)
	var art: Texture2D = host._load_block1_tex("prop_stone_trough.png")
	# The 112 px card has 104 px of stone. Its painted bottom edge is the front rim's foot.
	var card: Sprite3D = host._make_sprite_128(trough, "Card", art, Vector3(0, 0, size.z * 0.5), true)
	card.scale = Vector3(1.0, 0.78, 1.0) * (length / (104.0 * card.pixel_size))
	host._add_contact_shadow(trough, length * 1.06, size.z * 1.12)
	var body: StaticBody3D = host._solid(props, prop_name + "Body", center + Vector3.UP * size.y * 0.5, size)
	body.rotation.y = trough.rotation.y


static func cylinder(parent: Node3D, part_name: String, bottom: float, top: float, height: float, center: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 0
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = mat
	part.position = center
	parent.add_child(part, true)
	return part
