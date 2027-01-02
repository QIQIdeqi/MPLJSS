extends RefCounted
## Southeast street models are grounded at the surveyed fence and doorway feet.

const FENCE_YAW := -36.0
# House-side main row (§1): F01 = first 2, F02 = last 2. Not the river-side +nrm run.
const FENCE_HOUSE_SEGS := [
	Vector3(5.6482, 0.0, 4.0384), # F01
	Vector3(6.1851, 0.0, 4.5049), # F01
	Vector3(6.6560, 0.0, 4.9674), # F02
	Vector3(7.1518, 0.0, 5.3443), # F02
]
const FENCE_F03_SEGS := [
	Vector3(6.453, 0.0, 3.856),
	Vector3(6.987, 0.0, 4.244),
]
const FENCE_F04_SEGS := [
	Vector3(7.874, 0.0, 2.921),
	Vector3(8.408, 0.0, 3.309),
]


static func build(layout) -> void:
	var root: Node3D = layout.host._group(layout, "SEStreetEnv", Vector3.ZERO)
	layout.host.preview_model(root, "S02", "village/cobbles", Vector3(5.5048, .024, 5.9094), 0., false, -28., 2.05)
	_fence_segs(layout, root, "F01", FENCE_HOUSE_SEGS.slice(0, 2))
	_fence_segs(layout, root, "F02", FENCE_HOUSE_SEGS.slice(2, 4))
	_fence_segs(layout, root, "F03", FENCE_F03_SEGS)
	_fence_segs(layout, root, "F04", FENCE_F04_SEGS)
	# S01 / P02 stay on the river-side stone-wall band (not on the house-side main fence).
	layout.host.preview_model(root, "S01", "common/bank", Vector3(4.78, 0.0, 5.41), 0.40, true)
	layout.host.preview_model(root, "P01", "common/planter", Vector3(5.20, 0.0, 4.30), 0.45, true)
	layout.host.preview_model(root, "P02", "common/flowers", Vector3(4.92, 0.0, 5.82), 0.30, false)
	layout.host.preview_model(root, "P03", "common/sunflower", Vector3(8.40, 0.0, 3.78), 0.95, false)
	layout.host.preview_model(root, "P04", "common/planter", Vector3(8.85, 0.0, 2.40), 0.40, true)
	layout.host.preview_model(root, "P05", "common/bush", Vector3(7.55, 0.0, 2.72), 0.55, false)
	layout.host.preview_model(root, "P06", "common/foxglove", Vector3(6.65, 0.0, 5.70), 0.35, false)
	layout.host.preview_model(root, "C01", "common/barrel", Vector3(7.50, 0.0, 4.40), 0.70, true)
	layout.host.preview_model(root, "C02", "common/bench", Vector3(7.20, 0.0, 4.62), 0.65, true)
	layout.host.preview_model(root, "C03", "village/laundry", Vector3(7.85, 0.0, 4.15), 0.70, false)
	layout.host.preview_model(root, "C04", "common/barrel", Vector3(9.20, 0.0, 2.70), 0.90, true)
	layout.host.preview_model(root, "C05", "common/crates", Vector3(8.75, 0.0, 2.90), 0.60, true)
	# T01: full_restoration pine_medium (same set as place_greenery); not deciduous_canopy.
	layout.host.preview_model(root, "T01", "common/pine", Vector3(4.30, -0.04, 4.50), 2.20, true)
	layout.host.preview_model(root, "T02", "common/pine_b", Vector3(7.80, 0.0, 3.65), 1.50, true)
	layout.host.preview_model(root, "T03", "common/pine_c", Vector3(7.55, 0.0, 6.10), 1.50, true)


static func _fence_segs(layout, root: Node3D, id: String, worlds: Array) -> void:
	# Group origin is the first post of each run.
	var anchor: Vector3 = worlds[0]
	var group: Node3D = layout.host._group(root, id, anchor)
	group.rotation_degrees.y = FENCE_YAW
	for i in worlds.size():
		var w: Vector3 = worlds[i]
		var local: Vector3 = layout.host.chain_xform(group).affine_inverse() * w
		local.y = 0.0
		layout.host.preview_model(group, "Seg%d" % i, "common/fence", local, .33, true, 0., .70)
