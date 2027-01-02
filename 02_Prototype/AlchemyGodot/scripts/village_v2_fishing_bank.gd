extends RefCounted

const WOOD := "tile_bridge_plank.png"


static func build(layout) -> void:
	var garden: Node3D = layout.host._group(layout, "FishingBankGarden", Vector3.ZERO)
	# Each planting stores X, its setback from the water, and its world height.
	for row: Vector3 in [Vector3(-5.58, 0.92, 1.43), Vector3(-4.36, 1.04, 1.14),
			Vector3(-1.47, 1.49, 1.14)]:
		var tree: Node3D = layout.host._group(garden, "BankOak", bank_point(layout, row.x, row.y))
		var design := "common/oak_b" if row.x > -5 else "common/oak"
		layout.host.preview_model(tree, "Canopy", design, Vector3.ZERO, row.z, true, row.x * 37.)


	for bed: Vector3 in [Vector3(-6.53, 0.46, 0.23), Vector3(-6.02, 0.51, 0.28),
			Vector3(-5.28, 0.56, 0.28), Vector3(-4.72, 0.57, 0.24), Vector3(-4.16, 0.49, 0.22),
			Vector3(-1.42, 0.47, 0.22), Vector3(-1.09, 0.55, 0.27), Vector3(-0.74, 0.62, 0.23)]:
		layout.host.preview_model(garden, "BankHedge", "common/bush", bank_point(layout, bed.x, bed.y), bed.z)

	add_flowers(layout, garden, 0, [
		Vector3(-6.58, 0.28, 0.36), Vector3(-6.31, 0.49, 0.43), Vector3(-6.16, 0.13, 0.28),
		Vector3(-4.25, 0.28, 0.39), Vector3(-4.04, 0.22, 0.29),
		Vector3(-1.47, 0.26, 0.48), Vector3(-1.34, 0.16, 0.33)])
	add_flowers(layout, garden, 1, [
		Vector3(-6.01, 0.29, 0.36), Vector3(-5.81, 0.45, 0.49), Vector3(-5.59, 0.18, 0.33),
		Vector3(-4.46, 0.19, 0.31), Vector3(-0.85, 0.51, 0.40)])
	add_flowers(layout, garden, 2, [
		Vector3(-5.37, 0.27, 0.46), Vector3(-5.13, 0.46, 0.56), Vector3(-4.86, 0.15, 0.39),
		Vector3(-1.29, 0.41, 0.52), Vector3(-1.05, 0.30, 0.47), Vector3(-0.97, 0.17, 0.34)])

	# Separate short runs leave both bridge mouths and the ramp beside the hut open.
	for xs: Array in [[-6.69, -6.20, -5.71], [-5.38, -4.85, -4.20], [-1.58, -1.31, -1.04]]:
		add_fence(layout, garden, xs)


static func bank_point(layout, x: float, setback: float) -> Vector3:
	return Vector3(x, 0.0, layout.north_bank_z(x) - setback)


static func add_flowers(layout, garden: Node3D, species: int, clumps: Array, world_xz := false) -> void:
	var design: String = ["common/flowers", "common/sunflower", "common/foxglove"][species]
	for i in clumps.size():
		var row: Vector3 = clumps[i]
		var pos := Vector3(row.x, 0., row.y) if world_xz else bank_point(layout, row.x, row.y)
		pos.y += .017
		layout.host.preview_model(garden, "Wildflowers", design, pos, row.z, false, i * 43.)


static func add_fence(layout, garden: Node3D, xs: Array) -> void:
	var fence: Node3D = layout.host._group(garden, "WillowFence", Vector3.ZERO)
	var last := Vector3.ZERO
	for i in xs.size():
		var post := bank_point(layout, xs[i], 0.19)
		var height := 0.40 if i == 1 else 0.44
		layout.host._textured_box(fence, "Post", post + Vector3.UP * height * 0.5,
				Vector3(0.067, height, 0.07), WOOD, false, 0.0)
		if i > 0:
			var axis := post - last
			var mid := (post + last) * 0.5
			var yaw := -rad_to_deg(atan2(axis.z, axis.x))
			for rail_y: float in [0.14, 0.325]:
				layout.host._textured_box(fence, "Rail", mid + Vector3.UP * rail_y,
						Vector3(axis.length(), 0.047, 0.036), WOOD, false, yaw)
			var body: StaticBody3D = layout.host._solid(fence, "BankFenceBody", mid + Vector3.UP * 0.20,
					Vector3(axis.length() + 0.067, 0.40, 0.07))
			body.rotation_degrees.y = yaw
		last = post
