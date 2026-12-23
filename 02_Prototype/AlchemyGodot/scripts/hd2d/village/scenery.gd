extends RefCounted
## Volumetric presentation of V2. Mount once on the main thread, after gameplay
## has read the surveyed floor and colliders. The reference scene stays intact.

const VOX := preload("res://scripts/hd2d/voxel.gd")
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const LAYOUT := preload("res://scripts/village_v2_full_layout.gd")
const MILL := preload("res://scripts/village_v2_watermill.gd")
const HEARTH := preload("res://scripts/hd2d/village/hearth.gd")
const VEIL := preload("res://shaders/hd2d/village_veil.gdshader")
const TERRAIN := preload("res://shaders/hd2d/village_terrain.gdshader")
const FRINGE := preload("res://shaders/hd2d/village_fringe.gdshader")
const HOMES := {
	"RiversideHouse": ["riverside", -22.0],
	"NorthHut": ["north", 24.0],
	"EastHouse": ["east", -19.0],
	"SouthEast1": ["se1", -31.0],
	"SouthEast2": ["se2", -43.0],
	"SouthEast3": ["se3", -43.0],
	"BankHouse": ["bank", 16.0],
	"SWCornerHouse": ["corner", 0.0],
}
const STREET := {
	"S01": "common/bank", "P01": "common/planter", "P02": "common/flowers",
	"P03": "common/sunflower", "P04": "common/planter", "P05": "common/bush",
	"P06": "common/foxglove", "C01": "common/barrel", "C02": "common/bench",
	"C03": "village/laundry", "C04": "common/barrel", "C05": "common/crates",
	"T01": "common/pine", "T02": "common/pine_b", "T03": "common/pine_c",
	"F01": "common/fence", "F02": "common/fence", "F03": "common/fence", "F04": "common/fence",
}
const PINES := ["common/pine", "common/pine_b", "common/pine_c"]

var full: LAYOUT
var projection: PROJECTION
var structures: Dictionary[int, ShaderMaterial] = {}
var landmarks: Dictionary[String, Node3D] = {}
var crop_count := 0
var lamp_count := 0
var pine_count := 0
var unmatched: Array[String] = []
var batches: Dictionary[String, Dictionary] = {}


# The wheel turns in a nested frame and the portal has a separate material.
# Keep both tests in their real coordinate frames but update opacity only once.
class JointGroup extends "res://scripts/projected_scenery/mesh_occluder.gd":
	var attachment := preload("res://scripts/projected_scenery/mesh_occluder.gd").new()

	func include_part(parent: Node3D, shader: Shader) -> void:
		attachment.group_fade = group_fade
		attachment.setup(parent, shader)

	func blocks(eye: Vector3, samples: Array[Vector3]) -> bool:
		return super.blocks(eye, samples) or attachment.blocks(eye, samples)


func mount(layout: LAYOUT, rig: Node3D, world: PROJECTION, river_preview: Dictionary) -> void:
	full = layout
	projection = world
	# Retain the real waterwheel pivot, cellar openings, roof anchors,
	# collision groups and action targets; remove only their old drawing.
	var fire: AnimatedSprite3D
	for feature in full.landmark_facets:
		if feature is MILL:
			for painted in feature.find_children("*", "MeshInstance3D", true, false):
				painted.hide()
		else:
			if feature.get_parent().name == &"Smithy":
				fire = feature.get_node_or_null("ForgeFire")
			feature.hide()
	for row: Dictionary in full.layout.buildings:
		var id: String = row.id
		if id == "Alchemy":
			landmarks[id] = rig.get_node("Cottage/ReferenceExterior")
			continue
		var parent := full.get_node(NodePath(id)) as Node3D
		var card := parent.get_node_or_null("Card") as Sprite3D
		if card != null:
			card.hide()
		var root := _group(parent, "VoxelLandmark")
		landmarks[id] = root
		match id:
			"Granary":
				_add(root, "village/granary", Vector3.ZERO, 0, -34.0)
			"Smithy":
				var shop := _add(root, "village/smithy", Vector3.ZERO, 0, -40.0)
				if fire:
					fire.reparent(shop, false)
					fire.position = Vector3(0.53, 0.228, 0.402)
					fire.pixel_size = 0.48 / 32.0
			"Runegate":
				_mount_gate(root)
				continue
			"Well":
				_add(root, "village/well", Vector3.UP * 0.018, 0, -8.0)
			"Watermill":
				_mount_mill(root, parent.get_node("WatermillFacets"))
				HEARTH.dress(rig, root, projection.mesh_groups[-1].group_fade)
				continue
			"FishingHut":
				var landing := parent.get_node("Landing") as StaticBody3D
				var deck := _add(landing, "village/pier", Vector3.UP * (float(row.landing.size[1]) * 0.5))
				deck.name = "Wharf"
				_add(root, "village/fishing", card.position, 0, float(row.landing.yaw))
				river_preview[id] = root
			_:
				var house: Array = HOMES[id]
				_add(root, "village/" + house[0], Vector3.ZERO, 0, house[1])
				if id == "RiversideHouse":
					river_preview[id] = root
		projection.register_mesh_group(root, VOX.FADE)
		HEARTH.dress(rig, root, projection.mesh_groups[-1].group_fade)
		if id == "Smithy" and fire:
			var group := projection.mesh_groups[-1]
			group.group_fade.register_piece(fire, _set_fire_coverage.bind(fire))

	_mount_yards()
	for card: Sprite3D in full.find_children("*", "Sprite3D", true, false):
		if card.is_visible_in_tree() and card.texture != null and card.name != &"ContactShadow":
			_replace_card(card, rig)
	_mount_banks()
	_mount_bridges()
	_mount_porch()


func _mount_gate(root: Node3D) -> void:
	_add(root, "village/gate")
	var arch := JointGroup.new()
	arch.setup(root, VOX.FADE)
	var mist := _group(root, "Passage")
	var sheet := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(1.135, 1.74)
	sheet.mesh = plane
	sheet.name = "Mist"
	sheet.position = Vector3(0, 0.865, -0.035)
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = VEIL
	material.set_shader_parameter("card_opacity", 1.0)
	sheet.material_override = material
	mist.add_child(sheet)
	arch.include_part(mist, VEIL)
	projection.mesh_groups.append(arch)


func _mount_mill(root: Node3D, mill: MILL) -> void:
	var wheel := mill.wheel
	var frame := wheel.transform.basis
	var bearing := mill.wheel_bearing_center
	var plant := _add(root, "village/mill")
	plant.transform = Transform3D(frame, Vector3(bearing.x, 0, bearing.z) - frame.x * 0.25)
	var support := _add(root, "village/mill_mount")
	support.transform = Transform3D(frame.scaled_local(Vector3(1, 1, wheel.support_z / 0.40)), bearing)
	var unit := _group(wheel.rotor, "WheelCarpentry")
	unit.scale = Vector3.ONE / mill.pixel_size
	var rotor := _add(unit, "village/rotor")
	rotor.scale = Vector3(wheel.rim_radius / 0.4272, wheel.rim_radius / 0.4272,
		(wheel.outer_rim_z - wheel.inner_rim_z) / 0.267)
	var group := JointGroup.new()
	group.setup(root, VOX.FADE)
	group.include_part(unit, VOX.FADE)
	projection.mesh_groups.append(group)


static func _set_fire_coverage(amount: float, flame: AnimatedSprite3D) -> void:
	flame.modulate.a = amount


func _mount_yards() -> void:
	for path in ["Granary/Crates3D", "Granary/Barrel3D", "Smithy/Barrel3D", "EastHouse/Bench3D"]:
		var yard := full.get_node(NodePath(path)) as Node3D
		for part in yard.find_children("*", "GeometryInstance3D", true, false):
			part.hide()
		var collider := yard.get_node("YardPropBody").get_child(0) as CollisionShape3D
		var dimensions := (collider.shape as BoxShape3D).size
		var asset := String(yard.name).trim_suffix("3D").to_lower()
		_add(yard, "common/" + asset, Vector3.ZERO, dimensions.y)
	var farm := full.get_node("FarmProps") as Node3D
	for label in ["StoneTrough", "SouthTrough"]:
		var source := farm.get_node(NodePath(label)) as Node3D
		var trough := _add(farm, "village/trough", source.position, 0, source.rotation_degrees.y)
		var collider := farm.get_node(NodePath(label + "Body")).get_child(0) as CollisionShape3D
		trough.scale = Vector3.ONE * (collider.shape as BoxShape3D).size.x
	var barrel := farm.get_node("WaterBarrel") as Node3D
	for piece in barrel.find_children("*", "MeshInstance3D", true, false):
		piece.hide()
	_add(barrel, "village/rain_barrel")
	var garden := full.get_node("AlchemyGarden") as Node3D
	garden.get_node("CellarArch").hide()
	garden.get_node("WallClimbers").hide()
	var left := LAYOUT.vec(full.layout.platform[3])
	var right := LAYOUT.vec(full.layout.platform[2])
	var along := left.direction_to(right)
	var door := left.lerp(right, 0.56) + along.cross(Vector3.UP) * 0.029
	door.y = 0.012
	_add(garden, "village/cellar", door, 0, -rad_to_deg(atan2(along.z, along.x)))


func _replace_card(card: Sprite3D, rig: Node3D) -> void:
	var owner := card.get_parent() as Node3D
	var group_name := String(owner.name)
	var role := String(card.get_meta(&"village_art_role", card.get_meta(&"village_source", card.name)))
	var at := card.position
	var scale_y := float(card.texture.get_height()) - float(card.texture.get_meta("foot_padding_px", 0.0))
	var height := scale_y * card.pixel_size * card.scale.y
	var yaw := 0.0
	var model := ""
	var turn := sin(at.x * 15.61 + at.z * 10.73 + owner.position.x * 4.78)
	match role:
		"ForestRidge", "MountainRidge":
			# The shared horizon is behind the full-depth conifers.
			card.hide()
			return
		"S02":
			model = "village/cobbles"
			at.y += 0.014
			height = 0.0
		"Pine":
			model = PINES[pine_count % PINES.size()]
			pine_count += 1
			yaw = 75.0 * turn
			# The trunk beside the east gable is fixed by the survey. Turn the
			# shorter boughs of the slim fir toward the cutaway's drying rack.
			var room := rig.cottage_art.voxel_room as MeshInstance3D
			var relative := room.to_local(card.global_position)
			relative.y = 0.0
			if room.get_aabb().grow(0.43).has_point(relative):
				model = "common/pine"
				yaw = 22.0
				height = minf(2.18, height)
		"RearPine":
			model = "common/fir_far"
			yaw = 64.0 * turn
		"Canopy":
			model = "common/oak_b" if card.flip_h else "common/oak"
			yaw = 31.0 * turn
		"RoadLamp":
			model = "common/lantern"
			if lamp_count % 2 == 0:
				rig.add_lamp_at_world(card.global_position + Vector3.UP * 0.63, 2.35)
			lamp_count += 1
		"HerbBorder", "BankHedge", "MillHedge", "WoodlandShrub", "FenceHerbs", "BorderPlant":
			model = "common/bush"
			yaw = 49.0 * turn
		"Wildflowers":
			var painted := card.material_override as ShaderMaterial
			var species := int(painted.get_shader_parameter("species")) if painted else 0
			model = "common/foxglove" if species == 2 else "common/flowers"
			yaw = 32.0 * turn
		"RipeTomatoes":
			model = "village/staked_tomato"
		"DryingHerbs":
			model = "village/herb_rack"
			height = 0.72
		"Card":
			if group_name.begins_with("Crop_"):
				model = "village/" + group_name.substr(8)
				height = 0.0
				yaw = 53.0 * turn
				crop_count += 1
			elif group_name.begins_with("YoungFir"):
				model = "common/pine_c"
			elif group_name.begins_with("FieldFlowers"):
				model = "common/flowers"
				height = 0.58
			elif group_name == "Scarecrow":
				model = "village/scarecrow"
				height = 0.0
				yaw = -23.0
		_:
			if STREET.has(role):
				model = STREET[role]
				if role.begins_with("F"):
					height = 0.33
			elif role.begins_with("BankStones") or role == "WheelBankStones":
				model = "common/rock"
				yaw = 97.0 * turn
	if model.is_empty():
		unmatched.append(str(card.get_path()))
		push_warning("Unmapped village card " + str(card.get_path()))
		return
	card.hide()
	var can_block := (height * owner.scale.y >= 0.56 or model == "village/scarecrow") and role != "RearPine"
	if not can_block and (model in ["common/flowers", "common/foxglove", "common/rock", "common/bush", "common/fir_far"]
			or group_name.begins_with("Crop_") or role == "RipeTomatoes"):
		var world_transform := full.global_transform.affine_inverse() * owner.global_transform
		_batch(model, world_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at), height)
		return
	var mount_point := _group(owner, "VoxelProp", at) if can_block else owner
	var part := _add(mount_point, model, Vector3.ZERO if can_block else at, height, yaw)
	if role.begins_with("F") and STREET.has(role):
		part.scale.x = 0.70 / maxf(0.001, part.get_aabb().size.x)
	if can_block:
		projection.register_mesh_group(mount_point, VOX.FADE)
	elif height > 0.0 and height < 0.26:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _mount_bridges() -> void:
	var mounts := _group(full, "BridgeCarpentry")
	for row: Dictionary in full.layout.bridges:
		var a := LAYOUT.vec(row.a)
		var b := LAYOUT.vec(row.b)
		var forward := a.direction_to(b)
		var model := "village/" + String(row.id).to_lower()
		var deck := _add(mounts, model, a)
		deck.basis = Basis(Vector3.UP.cross(forward), Vector3.UP, forward)
		# Rails can cover the actor on the high side of the arch. The walkable
		# deck stays solid as both rails share the same occlusion state.
		_add(deck, model + "_rails")
		projection.register_mesh_group(deck, VOX.FADE)


func _mount_banks() -> void:
	var count := 0
	for key in ["north_bank", "south_bank"]:
		var line := LAYOUT.points(full.layout.paths[key])
		for i in range(1, line.size()):
			var a := line[i-1]
			var b := line[i]
			var along := a.direction_to(b) * (1.0 if key == "north_bank" else -1.0)
			var outward := along.cross(Vector3.UP)
			var length := a.distance_to(b)
			var sections := maxi(1, roundi(length / 1.05))
			for j in sections:
				var center := a.lerp(b, (j + 0.5) / sections)
				if absf(center.x) > 15.0 or _is_opening(center):
					continue
				var id := "village/quay_%d" % (count % 3)
				var frame := Basis(along * ((length / sections + 0.012) / 1.2), Vector3.UP, outward)
				_batch(id, Transform3D(frame, center - outward * 0.032))
				count += 1


func _is_opening(point: Vector3) -> bool:
	for row: Dictionary in full.layout.bridges:
		var nearest := Geometry3D.get_closest_point_to_segment(point, LAYOUT.vec(row.a), LAYOUT.vec(row.b))
		if point.distance_to(nearest) < float(row.width) * 0.5 + 0.4:
			return true
	var wharf := full.get_node("FishingHut/Landing") as Node3D
	return wharf.global_position.distance_to(full.to_global(point)) < 1.2


func _mount_porch() -> void:
	# The exposed rail follows the outside of each turn. The survey retains
	# its own stair edge colliders, including the flared west landing.
	for row: Dictionary in full.layout.stairs:
		var stair := full.get_node(NodePath(row.id)) as MeshInstance3D
		var outline: PackedVector2Array = stair.get_meta(&"ground_outline_xz")
		var last := int(outline.size() * 0.5) - 1
		var east: bool = row.id == "AlchemyEastStair"
		var inner := outline[0] if east else outline[-1]
		_batch("village/masonry", Transform3D(Basis.IDENTITY, Vector3(inner.x, 0, inner.y)), 0.35)
		if not east:
			continue
		var previous := Vector3.ZERO
		for i in last + 1:
			if i % 3 != 0 and i != last:
				continue
			var edge := outline[-1 - i]
			var foot := Vector3(edge.x, lerpf(row.a[1], row.b[1], float(mini(i, last - 1)) / (last - 1)), edge.y)
			_batch("village/post", Transform3D(Basis.IDENTITY, foot - Vector3.UP * 0.01))
			if i > 0:
				for height in [0.13, 0.27]:
					full.mesh_beam("FenceRail", previous + Vector3.UP * height, foot + Vector3.UP * height,
						0.047, 0.048, VOX.material())
			previous = foot
	var left := LAYOUT.vec(full.layout.platform[3])
	var right := LAYOUT.vec(full.layout.platform[2])
	var rim := [0.015, 0.28, 0.73, 0.98]
	for i in rim.size():
		var p := left.lerp(right, rim[i])
		var stone := i == 0 or i == rim.size() - 1
		_batch("village/masonry" if stone else "village/post", Transform3D(Basis.IDENTITY, p),
			0.27 if stone else 0.19)
		if not stone:
			var far := left.lerp(right, rim[0 if i == 1 else -1])
			full.mesh_beam("FenceRail", p + Vector3.UP * 0.13, far + Vector3.UP * 0.13, 0.04, 0.055, VOX.material())


func finish_dressing(meadow: RefCounted) -> void:
	# Deliberately irregular pockets around the road and water. Test the grass
	# sampler for every foot, keeping the playable lanes and steps bare.
	var rng := RandomNumberGenerator.new()
	rng.seed = 613316
	for center: Vector2 in [
			Vector2(-13.2, -1.72), Vector2(-11.45, -1.00), Vector2(-8.96, -0.81),
			Vector2(-9.35, -2.12), Vector2(-7.26, -2.05), Vector2(-6.30, -0.71),
			Vector2(-2.83, -1.60), Vector2(1.09, -2.15), Vector2(2.76, 0.01),
			Vector2(4.30, -1.34), Vector2(4.82, 1.02), Vector2(6.74, -1.07),
			Vector2(3.84, 3.11), Vector2(1.33, 3.87), Vector2(0.39, 6.26),
			Vector2(-2.88, 6.82), Vector2(-4.75, 6.53), Vector2(-6.46, 6.89),
			Vector2(-7.92, 6.42), Vector2(-10.16, 5.25), Vector2(-11.02, 3.29)]:
		for j in 4:
			var point := center + Vector2.from_angle(rng.randf_range(0, TAU)) * (0.11 * j)
			if not is_finite(meadow.height_at(point)):
				continue
			var id := "common/flowers" if j >= 2 else "common/foxglove"
			var height := rng.randf_range(0.17, 0.32) if j >= 2 else rng.randf_range(0.32, 0.47)
			if j == 0:
				id = "common/bush" if rng.randf() > 0.47 else "common/rock"
				height *= 0.75
			_batch(id, Transform3D(Basis(Vector3.UP, rng.randf_range(-1.8, 1.8)), Vector3(point.x, 0, point.y)), height)
	_commit_batches()


func _batch(id: String, pose: Transform3D, height := 0.0) -> void:
	# Only low, immobile pieces use MultiMesh. Tall objects keep independent
	# sight and shadow state, so a single tree never fades a neighbouring tree.
	if height > 0.0:
		pose.basis = pose.basis.scaled_local(Vector3.ONE * height / maxf(VOX.mesh(id).get_aabb().size.y, 0.0001))
	if not batches.has(id):
		batches[id] = {}
	var sector := Vector2i(floori(pose.origin.x / 5.0), floori(pose.origin.z / 5.0))
	if not batches[id].has(sector):
		batches[id][sector] = []
	batches[id][sector].append(pose)


func _commit_batches(layer := "VillageDressing") -> Node3D:
	var props := _group(full, layer)
	for id in batches:
		for sector: Vector2i in batches[id]:
			var poses: Array = batches[id][sector]
			var instances := MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.mesh = VOX.mesh(id)
			instances.instance_count = poses.size()
			for i in poses.size():
				instances.set_instance_transform(i, poses[i])
			var group := MultiMeshInstance3D.new()
			group.name = id.get_file()
			group.set_meta(&"voxel_id", id)
			group.multimesh = instances
			group.material_override = VOX.material()
			if id.begins_with("village/quay") or id in [
					"common/flowers", "common/foxglove", "common/fir_far",
					"greyford/buttercup", "greyford/meadow", "greyford/rushes",
					"greyford/waterlily", "greyford/crag", "greyford/ledge", "greyford/pots"]:
				group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			props.add_child(group, true)
	batches.clear()
	return props


# The surveyed treads, fences, soil bands and terrace stones are already
# solid meshes. Refinish them in place, retaining all gameplay metadata.
func bind_structure(mesh: MeshInstance3D) -> bool:
	if mesh.has_meta(&"voxel_id") or not mesh.is_visible_in_tree():
		return true
	var part := String(mesh.name)
	if mesh.mesh is BoxMesh and (part.begins_with("Post") or part.begins_with("FencePost")
			or part.begins_with("WestRailPost")) and not part.begins_with("PostCollar"):
		var height := mesh.get_aabb().size.y
		var frame := full.global_transform.affine_inverse() * mesh.global_transform
		frame.origin -= Vector3.UP * height * 0.5
		_batch("village/post", frame, height)
		mesh.hide()
		return true
	if part in ["WestBridge", "SouthBridge", "PlankFloor", "TimberPiles"] or part.begins_with("TreadJoint") \
			or part.begins_with("Handrail") or part.begins_with("BridgePost"):
		mesh.hide()
		return true
	var kind := 0
	if part == "FarmFurrowBed" or part.begins_with("BermEdge") or part.begins_with("PostCollar"):
		kind = 3
	elif mesh.has_meta(&"stair_centerline_xz") or part == "TerraceFoundation" or part.begins_with("MasonryCourse") \
			or part.begins_with("StoneCap") or part.begins_with("LowQuayStone") or part.begins_with("SteppingStone"):
		kind = 4
	elif part.begins_with("Fence") or part.begins_with("Rail") or part.begins_with("Post") \
			or part.begins_with("WestRailPost") or part.begins_with("WestStairRail") or part.begins_with("ChuteRim"):
		kind = 5
	if kind == 0:
		return false
	if not structures.has(kind):
		var mat := ShaderMaterial.new()
		mat.shader = TERRAIN
		mat.set_shader_parameter("surface_id", kind)
		mat.set_shader_parameter("snow_retention", 0.44 if kind == 3 else 0.66)
		structures[kind] = mat
	mesh.material_override = structures[kind]
	return true


static func _group(parent: Node3D, label: String, at := Vector3.ZERO) -> Node3D:
	var group := Node3D.new()
	group.name = label
	group.position = at
	parent.add_child(group, true)
	return group


static func _add(parent: Node3D, id: String, at := Vector3.ZERO, height := 0.0, yaw := 0.0) -> MeshInstance3D:
	var piece := VOX.create(id, height)
	piece.position = at
	piece.rotation_degrees.y = yaw
	parent.add_child(piece, true)
	return piece
