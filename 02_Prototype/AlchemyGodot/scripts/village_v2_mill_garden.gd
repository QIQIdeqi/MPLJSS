extends RefCounted

## West bridge's south landing. All planting anchors use the reference's world XZ.
const BLOOMS := preload("res://scripts/village_v2_fishing_bank.gd")
const BEDS := preload("res://scenes/village_v2_farm_edge_sample.tscn")
const ROCKS := preload("res://art/village_hd/BankRocks.png")
const TOMATO := preload("res://art/village_hd/generated/GardenPlantTomato.png")
const STONE := "tile_stone_bank.png"
const WOOD := "tile_bridge_plank.png"


static func build(full) -> void:
	var yard: Node3D = full.host._group(full, "MillForecourt", Vector3.ZERO)
	# A gate in the front fence lines up with the mill door. The east end turns
	# towards the wheel, leaving the river path open on the other side.
	fence(full, yard, [Vector2(-9.10, 2.36), Vector2(-9.10, 2.60), Vector2(-8.38, 2.89)])
	fence(full, yard, [Vector2(-7.76, 3.15), Vector2(-6.90, 3.51), Vector2(-6.59, 3.13)])
	yard.set_meta(&"grass_exclusion_xz", PackedVector2Array([Vector2(-9.14, 2.18), Vector2(-8.41, 2.14),
		Vector2(-6.56, 2.77), Vector2(-6.54, 3.14), Vector2(-6.87, 3.55), Vector2(-9.14, 2.63)]))
	full.build_dirt_surface(PackedVector2Array([Vector2(-8.43, 3.21), Vector2(-8.36, 2.88),
		Vector2(-8.19, 2.74), Vector2(-7.89, 2.83), Vector2(-7.80, 2.96), Vector2(-7.90, 3.44)]),
		full.host._tiled_mat("tile_dirt_road.png", Vector3.ONE), 0.012, "MillDoorPath", "MillDoorFringe")
	# Stonework breaks at the wheel's outlet, with just low rocks at water level.
	for row: Vector3 in [Vector3(-9.33, 1.74, 0.31), Vector3(-9.07, 1.84, 0.39), Vector3(-8.82, 1.92, 0.26),
			Vector3(-7.18, 2.37, 0.45), Vector3(-6.91, 2.48, 0.34), Vector3(-6.58, 2.62, 0.44),
			Vector3(-6.30, 2.74, 0.33), Vector3(-6.07, 2.85, 0.29), Vector3(-5.84, 2.97, 0.28)]:
		var rocks: Sprite3D = full.host._make_sprite_128(yard, "WheelBankStones", ROCKS, Vector3(row.x, -0.17, row.y), true)
		rocks.scale = Vector3(1.26, 0.86, 1.0) * row.z / (416.0 * rocks.pixel_size)
		rocks.flip_h = row.z < 0.35
	for position: Vector2 in [Vector2(-9.16, 2.24), Vector2(-6.36, 3.10), Vector2(-5.27, 3.47)]:
		stone_pier(full, yard, position)
	# Two short courses carry the bank beside the waterwheel. Short gaps expose
	# the loose stones and leave the waterwheel outlet visible.
	for row: Vector3 in [Vector3(-6.21, 3.12, 0.23), Vector3(-5.99, 3.20, 0.20),
			Vector3(-5.68, 3.30, 0.25), Vector3(-5.44, 3.40, 0.22)]:
		full.host._textured_box(yard, "LowQuayStone", Vector3(row.x, 0.062, row.y),
			Vector3(row.z, 0.13, 0.13), STONE, false, -22.0)
	for wave: Vector3 in [Vector3(-8.99, 2.32, 0.31), Vector3(-8.62, 2.43, 0.34),
			Vector3(-7.68, 3.0, 0.23), Vector3(-7.37, 3.14, 0.28), Vector3(-6.27, 3.08, 0.23)]:
		full.card(yard, "MillHedge", "block1_sw/prop_hedge_border.png", Vector3(wave.x, 0, wave.y), wave.z)
	BLOOMS.add_flowers(full, yard, Rect2(8, 4, 35, 33), 2, Color("#9eabeb"), [
		Vector3(-8.89, 2.54, 0.29), Vector3(-8.65, 2.62, 0.23), Vector3(-8.47, 2.70, 0.28),
		Vector3(-7.63, 3.12, 0.25), Vector3(-7.43, 3.20, 0.29), Vector3(-7.28, 3.26, 0.20)], true)
	BLOOMS.add_flowers(full, yard, Rect2(65, 8, 26, 30), 0, Color("#fff2db"), [
		Vector3(-8.91, 2.39, 0.27), Vector3(-8.54, 2.55, 0.21), Vector3(-7.49, 3.11, 0.25),
		Vector3(-7.34, 3.15, 0.23), Vector3(-6.88, 3.42, 0.16), Vector3(-6.23, 3.02, 0.21)], true)
	BLOOMS.add_flowers(full, yard, Rect2(95, 4, 32, 35), 1, Color("#ffd65d"), [
		Vector3(-9.01, 2.42, 0.26), Vector3(-7.54, 3.05, 0.19), Vector3(-6.90, 3.34, 0.28),
		Vector3(-7.28, 3.25, 0.24), Vector3(-6.21, 2.93, 0.25), Vector3(-6.02, 3.03, 0.24)], true)
	build_wheel_tailrace(full, yard)
	build_kitchen_garden(full)


static func build_kitchen_garden(full) -> void:
	var garden: Node3D = full.host._group(full, "WestKitchenGarden", Vector3.ZERO)
	var nw := Vector2(-9.46, 3.26)
	var ne := Vector2(-7.28, 4.08)
	var reach := Vector2(-0.96, 0.97)
	var sw := nw + reach
	var se := ne + reach
	var soil_outline := PackedVector2Array([nw, ne, se, sw])
	garden.set_meta(&"grass_exclusion_xz", soil_outline)
	full.build_dirt_surface(soil_outline, full.host._tiled_mat("tile_dirt_road.png", Vector3.ONE),
		0.007, "KitchenGardenSoil", "KitchenGardenSoilFringe")
	# Gate -> central earth aisle; the fence encloses the three beds together.
	fence(full, garden, [nw.lerp(ne, 0.55), nw, sw, se, ne, nw.lerp(ne, 0.79)])
	var crops := [
		["cabbage", "carrot_top", "lettuce", "sprout"],
		["staked_tomato", "herb", "carrot_top", "staked_tomato"],
		["herb", "lettuce", "carrot_top", "cabbage"]]
	var widths := [Vector2(0.04, 0.28), Vector2(0.35, 0.58), Vector2(0.74, 0.96)]
	for i in crops.size():
		var span: Vector2 = widths[i]
		var left := nw.lerp(ne, span.x)
		var right := nw.lerp(ne, span.y)
		var corners := PackedVector3Array()
		for p: Vector2 in [left + reach * 0.91, left + reach * 0.12, right + reach * 0.12, right + reach * 0.91]:
			corners.append(Vector3(p.x, 0, p.y))
		var plants := []
		for depth in 5:
			for across in 2:
				plants.append({"id": crops[i][(depth + across) % 4], "along": 0.27 + 0.43 * across,
					"depth": 0.09 + 0.194 * depth, "flip": (depth + across) % 2 == 0})
		var bed = BEDS.instantiate()
		bed.name = "KitchenBed%d" % (i + 1)
		bed.auto_build_on_ready = false
		garden.add_child(bed)
		bed.build(full.host, corners, {"crop_layout": plants, "furrow_count": 2, "crop_scale": 0.84,
			"berm_width": 0.029, "edge_details": false, "fence_north": false, "fence_west": false, "fence_east": false})
	BLOOMS.add_flowers(full, garden, Rect2(95, 4, 32, 35), 1, Color("#e6ba51"), [
		Vector3(-9.92, 3.88, 0.26), Vector3(-9.70, 3.61, 0.21), Vector3(-9.23, 3.41, 0.30),
		Vector3(-8.98, 3.53, 0.19), Vector3(-9.15, 4.53, 0.29), Vector3(-8.34, 4.84, 0.33),
		Vector3(-8.50, 4.85, 0.21), Vector3(-7.53, 4.17, 0.28)], true)
	for row: Vector3 in [Vector3(0.04, 0.24, 0.21), Vector3(0.08, 0.72, 0.28), Vector3(0.27, 0.93, 0.22),
			Vector3(0.47, 0.89, 0.25), Vector3(0.94, 0.77, 0.26), Vector3(0.88, 0.09, 0.23)]:
		var foot := nw.lerp(ne, row.x) + reach * row.y
		full.card(garden, "FenceHerbs", "block1_sw/prop_hedge_border.png", Vector3(foot.x, 0.018, foot.y), row.z)
	for row: Vector3 in [Vector3(0.04, 0.42, 0.39), Vector3(0.14, 0.88, 0.46), Vector3(0.29, 0.90, 0.37),
			Vector3(0.42, 0.74, 0.43), Vector3(0.80, 0.88, 0.37), Vector3(0.94, 0.58, 0.45)]:
		var foot := nw.lerp(ne, row.x) + reach * row.y
		var plant: Sprite3D = full.host._make_sprite_128(garden, "RipeTomatoes", TOMATO, Vector3(foot.x, 0.025, foot.y), false)
		plant.scale = Vector3.ONE * row.z / (TOMATO.get_height() * plant.pixel_size)
		plant.flip_h = row.y > 0.8


static func build_wheel_tailrace(full, yard: Node3D) -> void:
	var channel: Node3D = full.host._group(yard, "WheelTailrace", Vector3.ZERO)
	# The first run is just beneath the paddle tips. The last step clears the
	# stone lip of the south bank and meets the actual river at Y -0.13.
	var centers := PackedVector3Array([Vector3(-7.22, 0.134, 3.14), Vector3(-7.02, 0.124, 3.17),
		Vector3(-6.82, 0.102, 3.13), Vector3(-6.64, 0.083, 3.01), Vector3(-6.48, 0.064, 2.82),
		Vector3(-6.43, 0.053, 2.62), Vector3(-6.40, -0.108, 2.55), Vector3(-6.39, -0.124, 2.43)])
	var widths := PackedFloat32Array([0.22, 0.32, 0.29, 0.26, 0.23, 0.22, 0.28, 0.34])
	var stream := SurfaceTool.new()
	stream.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last_left := Vector3.ZERO
	var last_right := Vector3.ZERO
	var distance := 0.0
	var footprint := PackedVector2Array()
	var opposite := PackedVector2Array()
	for i in centers.size():
		var tangent := centers[mini(i + 1, centers.size() - 1)] - centers[maxi(0, i - 1)]
		var side := Vector3(-tangent.z, 0, tangent.x).normalized() * widths[i] * 0.5
		var left := centers[i] - side
		var right := centers[i] + side
		footprint.append(Vector2(left.x, left.z))
		opposite.append(Vector2(right.x, right.z))
		if i > 0:
			var to := distance + centers[i - 1].distance_to(centers[i])
			var uvs := PackedVector2Array([Vector2(0,distance), Vector2(1,distance), Vector2(0,to),
				Vector2(1,distance), Vector2(1,to), Vector2(0,to)])
			var vertices := PackedVector3Array([last_left,last_right,left,last_right,right,left])
			for j in 6:
				stream.set_uv(uvs[j])
				stream.set_normal(Vector3.UP)
				stream.add_vertex(vertices[j])
			if i <= 5:
				for rim: Array in [[last_left, left], [last_right, right]]:
					var a: Vector3 = rim[0]
					var b: Vector3 = rim[1]
					var middle := (a + b) * 0.5
					var axis := b - a
					full.host._textured_box(channel, "ChuteRim", middle, Vector3(axis.length() + 0.018, 0.084, 0.054),
						WOOD, false, -rad_to_deg(atan2(axis.z, axis.x)))
			distance = to
		last_left = left
		last_right = right
	opposite.reverse()
	footprint.append_array(opposite)
	channel.set_meta(&"grass_exclusion_xz", footprint)
	var water := MeshInstance3D.new()
	water.name = "Outflow"
	water.mesh = stream.commit()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/village_mill_tailrace.gdshader")
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	channel.add_child(water)

	var spray := CPUParticles3D.new()
	spray.name = "PaddleSpray"
	spray.amount = 12
	spray.lifetime = 0.30
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(0.074, 0.012, 0.042)
	spray.direction = Vector3(0.36, 0.93, 0.12)
	spray.spread = 37
	spray.gravity = Vector3(0, -3.7, 0)
	spray.initial_velocity_min = 0.43
	spray.initial_velocity_max = 1.0
	spray.scale_amount_min = 0.66
	spray.scale_amount_max = 1.1
	var bead := BoxMesh.new()
	bead.size = Vector3(0.017, 0.024, 0.018)
	var pearl := StandardMaterial3D.new()
	pearl.albedo_color = Color("#e0f2df")
	bead.material = pearl
	spray.mesh = bead
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	channel.add_child(spray)
	spray.position = centers[1] + Vector3.UP * 0.012


static func fence(full, parent: Node3D, points: Array) -> void:
	var previous: Vector2 = points[0]
	for index in range(1, points.size()):
		var end: Vector2 = points[index]
		var direction := end - previous
		var yaw := -rad_to_deg(direction.angle())
		var center := previous.lerp(end, 0.5)
		var intervals := ceili(direction.length() / 0.59)
		for j in range(0 if index == 1 else 1, intervals + 1):
			var p := previous.lerp(end, float(j) / intervals)
			full.host._textured_box(parent, "FencePost", Vector3(p.x, 0.19, p.y), Vector3(0.060, 0.38, 0.064), WOOD, false, yaw)
		for y: float in [0.12, 0.28]:
			full.host._textured_box(parent, "FenceRail", Vector3(center.x, y, center.y), Vector3(direction.length(), 0.045, 0.034), WOOD, false, yaw)
		var body: StaticBody3D = full.host._solid(parent, "GardenFenceBody", Vector3(center.x, 0.18, center.y),
			Vector3(direction.length() + 0.06, 0.36, 0.066))
		body.rotation_degrees.y = yaw
		previous = end


static func stone_pier(full, yard: Node3D, position: Vector2) -> void:
	var p := Vector3(position.x, 0, position.y)
	for i in 3:
		full.host._textured_box(yard, "MasonryCourse", p + Vector3.UP * (0.072 + 0.139 * i),
			Vector3(0.19, 0.131, 0.18), STONE, false, -19.0 + 3.0 * i)
	full.host._textured_box(yard, "StoneCap", p + Vector3.UP * 0.438, Vector3(0.23, 0.056, 0.21), STONE, false, -17.0)
	var body: StaticBody3D = full.host._solid(yard, "MasonryPierBody", p + Vector3.UP * 0.23, Vector3(0.21, 0.46, 0.20))
	body.rotation_degrees.y = -17.0
