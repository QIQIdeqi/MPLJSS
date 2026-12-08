extends RefCounted
## Southeast street clutter — standalone props from se_env_redraw (not concept slices).
## Painted cards / ground decal only — no CSG/whitebox meshes.
## Placement: placement_rev2_house_side.md — fence on house-side (−nrm), yaw −36°.

const DIR := "se_env_redraw/"
const FENCE_YAW := -36.0
const FENCE_H := 0.55
const FENCE_SPACING := 0.66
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
	# Layer: stone decal → fence/wall → flowers → clutter → trees
	# S02: cobble_decal + soft blend (ALPHA_CUT_DISABLED); keep feather/shrink/yaw
	_decal(layout, root, "S02", "cobble_decal.png", Vector3(5.5048, 0.010, 5.9094), 2.05)
	_fence_segs(layout, root, "F01", FENCE_HOUSE_SEGS.slice(0, 2))
	_fence_segs(layout, root, "F02", FENCE_HOUSE_SEGS.slice(2, 4))
	_fence_segs(layout, root, "F03", FENCE_F03_SEGS)
	_fence_segs(layout, root, "F04", FENCE_F04_SEGS)
	# S01 / P02 stay on the river-side stone-wall band (not on the house-side main fence).
	_card(layout, root, "S01", "stone_wall.png", Vector3(4.78, 0.0, 5.41), 0.40, 0.0, false)
	# S03 SKIP: east_house_clean already paints a stone entrance step (avoid double).
	_card(layout, root, "P01", "planter.png", Vector3(5.20, 0.0, 4.30), 0.45, 0.0, false)
	_card(layout, root, "P02", "flower_bed.png", Vector3(4.92, 0.0, 5.82), 0.30, 0.0, false)
	_card(layout, root, "P03", "sunflower_cluster.png", Vector3(8.40, 0.0, 3.78), 0.95, 0.0, false)
	_card(layout, root, "P04", "planter.png", Vector3(8.85, 0.0, 2.40), 0.40, 0.0, false)
	_card(layout, root, "P05", "bank_bush.png", Vector3(7.55, 0.0, 2.72), 0.55, 0.0, false)
	_card(layout, root, "P06", "flower_bed.png", Vector3(6.65, 0.0, 5.70), 0.35, 0.0, false)
	_card(layout, root, "C01", "barrel_cluster.png", Vector3(7.50, 0.0, 4.40), 0.70, 0.0, false)
	# C02: workbench.png is the bench card; keep asset
	_card(layout, root, "C02", "workbench.png", Vector3(7.20, 0.0, 4.62), 0.65, 0.0, false)
	_card(layout, root, "C03", "laundry_line.png", Vector3(7.85, 0.0, 4.15), 0.70, 0.0, false)
	_card(layout, root, "C04", "barrel_cluster.png", Vector3(9.20, 0.0, 2.70), 0.90, 0.0, false)
	_card(layout, root, "C05", "crates.png", Vector3(8.75, 0.0, 2.90), 0.60, 0.0, false)
	# T01: full_restoration pine_medium (same set as place_greenery); not deciduous_canopy.
	_card(layout, root, "T01", "full_restoration/pine_medium.png", Vector3(4.30, -0.04, 4.50), 2.20, 0.0, true)
	_card(layout, root, "T02", "pine_medium.png", Vector3(7.80, 0.0, 3.65), 1.50, 0.0, true)
	_card(layout, root, "T03", "pine_short.png", Vector3(7.55, 0.0, 6.10), 1.50, 0.0, true)


static func _fence_segs(layout, root: Node3D, id: String, worlds: Array) -> void:
	## Place fence_seg cards at absolute world feet; group at first foot, yaw unified.
	var anchor: Vector3 = worlds[0]
	var group: Node3D = layout.host._group(root, id, anchor)
	group.rotation_degrees.y = FENCE_YAW
	for i in worlds.size():
		var w: Vector3 = worlds[i]
		var local: Vector3 = layout.host.chain_xform(group).affine_inverse() * w
		local.y = 0.0
		var sprite: Sprite3D = layout.card(group, "Seg%d" % i, DIR + "fence_seg.png", local, FENCE_H)
		sprite.set_meta("village_art_role", id)


static func _fence_run(layout, root: Node3D, id: String, world: Vector3, height: float, yaw: float, n: int, spacing: float) -> void:
	## Centered run: n segments along local +X after yaw (kept for optional short rows).
	var group: Node3D = layout.host._group(root, id, world)
	group.rotation_degrees.y = yaw
	for i in range(n):
		var t: float = float(i) - float(n - 1) * 0.5
		var local := Vector3(t * spacing, 0.0, 0.0)
		var sprite: Sprite3D = layout.card(group, "Seg%d" % i, DIR + "fence_seg.png", local, height)
		sprite.set_meta("village_art_role", id)


static func _card(layout, root: Node3D, id: String, file: String, world: Vector3, height: float, yaw: float, tree_shadow: bool, force_unshaded: bool = false) -> void:
	var group: Node3D = layout.host._group(root, id, world)
	group.rotation_degrees.y = yaw
	var tex_path := file if file.contains("/") else (DIR + file)
	var sprite: Sprite3D = layout.card(group, "Card", tex_path, Vector3.ZERO, height)
	sprite.set_meta("village_art_role", id)
	if force_unshaded:
		sprite.shaded = false
	if tree_shadow and sprite.texture != null:
		var width := height * float(sprite.texture.get_width()) / float(sprite.texture.get_height())
		layout.host._add_contact_shadow(group, width * 0.55, width * 0.25)


static func _decal(layout, root: Node3D, id: String, file: String, world: Vector3, width_m: float) -> void:
	var tex: Texture2D = layout.texture(DIR + file)
	if tex == null:
		push_error("SEStreetEnv missing decal " + file)
		return
	var group: Node3D = layout.host._group(root, id, world)
	# Yaw ~-28° follows southeast_road slant so the soft edge tracks the dirt ribbon.
	group.rotation_degrees.y = -28.0
	var s := Sprite3D.new()
	s.name = "Decal"
	s.texture = tex
	s.pixel_size = width_m / maxf(1.0, float(tex.get_width()))
	s.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	s.position = Vector3.ZERO
	s.shaded = false
	# Soft dissolve into dirt — discard/scissor caused the rectangular hard edge.
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	s.transparent = true
	s.double_sided = true
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.render_priority = -8
	s.modulate = Color(1, 1, 1, 0.92)
	s.set_meta("village_art_role", id)
	group.add_child(s)
