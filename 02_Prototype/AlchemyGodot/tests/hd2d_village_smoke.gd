extends "res://tests/village_main_v2_smoke.gd"
## --script res://tests/hd2d_village_smoke.gd -- --migration-test
## Keep the production menu, load retry, walk, dialogue and weather checks.
## In this version snow exposure is baked on vertices, replacing card masks.

const VOX := preload("res://scripts/hd2d/voxel.gd")
const SCENERY := preload("res://scripts/hd2d/village/scenery.gd")


func check_riverside_materials(full: Node3D) -> void:
	var rig = village.village_view.world_view
	var art: SCENERY = rig.scenery.voxel_village
	if not check(art != null, "HD2D scenery mounted on the live V2 layout"):
		return
	check(art.landmarks.size() == 15, "all fifteen surveyed buildings have volumetric artwork")
	if full.layout.has("height_bands"):
		check_high_gate_materials(full,rig,art)
		return
	var southwest := art.landmarks["SWCornerHouse"].global_position
	check(southwest.is_equal_approx(Vector3(-7.74, 0, 6.02))
		and southwest.is_equal_approx(village.village_layout.anchors["SWCornerHouse"]),
		"southwest house and gameplay footprint follow the documented doorway clear of the trough")
	for id in art.landmarks:
		var root_node := art.landmarks[id]
		var visible_model := false
		for piece: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
			if piece.is_visible_in_tree() and piece.has_meta("voxel_id") and piece.mesh is ArrayMesh:
				visible_model = piece.get_aabb().get_volume() > 0.01
				if visible_model:
					break
		check(visible_model, "renderable volume at " + id)
	var leftovers: Array[String] = []
	for card: Sprite3D in full.find_children("*", "Sprite3D", true, false):
		if card.is_visible_in_tree() and card.name != &"ContactShadow" and card.texture:
			leftovers.append(str(card.get_path()))
	check(art.unmatched.is_empty() and leftovers.is_empty(), "no stranded flat scenery: %s" % [leftovers])
	check(art.pine_count == 23 and art.lamp_count == 7 and art.crop_count == 65,
		"all conifers with trunks, road lights, farm and garden crop markers converted")
	check_dressing(full)
	check_hearths(rig, art)
	var grass := (full.get_node("SouthBank") as MeshInstance3D).material_override as ShaderMaterial
	var road := (full.get_node("FarmPaths") as MeshInstance3D).material_override as ShaderMaterial
	if check(grass != null and road != null, "south bank and farm paths have material overrides"):
		check(grass.shader == SCENERY.TERRAIN and grass.get_shader_parameter("surface_id") == 0
			and road.shader == SCENERY.TERRAIN and road.get_shader_parameter("surface_id") == 1
			and grass.get_shader_parameter("snow_retention") > road.get_shader_parameter("snow_retention"),
			"grass and garden paths have distinct HD2D surfaces and snow retention")
	var hut := full.get_node("FishingHut/VoxelLandmark/fishing") as MeshInstance3D
	var exposure: PackedVector2Array = hut.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var sheltered := false
	var exposed := false
	for uv in exposure:
		sheltered = sheltered or uv.y < 0.1
		exposed = exposed or uv.y > 0.9
		if sheltered and exposed:
			break
	check(sheltered and exposed, "fishing hut has both exposed and sheltered faces")
	var pier := full.get_node("FishingHut/Landing/Wharf") as MeshInstance3D
	var bounds := pier.global_transform * pier.get_aabb()
	check(pier.is_visible_in_tree() and bounds.position.y < -0.13 and bounds.end.y > hut.global_position.y
		and is_equal_approx(pier.global_position.y, hut.global_position.y), "pier reaches water and aligns with hut")
	for row: Dictionary in art.full.layout.bridges:
		var deck := full.get_node("BridgeCarpentry/" + String(row.id).to_lower()) as MeshInstance3D
		var a := SCENERY.LAYOUT.vec(row.a)
		var b := SCENERY.LAYOUT.vec(row.b)
		var end := deck.to_global(Vector3.BACK * deck.get_aabb().end.z)
		check(deck.is_visible_in_tree() and deck.global_position.is_equal_approx(a) and end.distance_to(b) < 0.10,
			row.id + " model follows the surveyed banks including end pilings")
		check(deck_follows_rise(deck, a.distance_to(b), row.rise),
			row.id + " deck follows every section of the walking surface within half a voxel")
		var rails := deck.get_node(String(row.id).to_lower() + "_rails") as MeshInstance3D
		var mid := Vector3(0, row.rise, a.distance_to(b) * 0.5)
		var eye := deck.to_global(mid + Vector3(row.width, 0.315, 0))
		var feet := deck.to_global(mid)
		var probe_height := 0.375
		if row.id == "SouthBridge":
			# At street zoom on the north slope the rising rail obscures the
			# lower half of the sprite without touching the chest probes.
			feet = Vector3(0.15, 0.25, 4.05)
			eye = Vector3(-0.253, 4.116, 10.679)
			probe_height = 0.73 * 1.04
		art.projection.update(eye, feet, probe_height, 1.0)
		check(rails.material_override.shader == VOX.FADE and deck.material_override == VOX.material(),
			row.id + " obstructing handrails fade without removing the deck")
		art.projection.update(eye + Vector3.UP * 3, feet + Vector3.UP * 3, probe_height, 1.0)
		check(rails.material_override == VOX.material(), row.id + " handrails recover")
	check_portal_fade(art)
	print("HD2D_VILLAGE landmarks=", art.landmarks.size(), " trees=", art.pine_count,
		" lamps=", art.lamp_count, " crops=", art.crop_count, " unresolved=", art.unmatched)


func deck_follows_rise(deck: MeshInstance3D, span: float, rise: float) -> bool:
	# Test the baked surface. A narrow vertical segment avoids the timber
	# underside and the half-cell offset avoids hitting shared plank edges.
	const UNIT := 0.025
	var sections := roundi(span / UNIT)
	var planks := deck.mesh.generate_triangle_mesh()
	var tolerance := Vector3.UP * (0.5 * UNIT + 0.00001)
	for i in sections:
		var midpoint := Vector3(0.007, rise * sin(PI * (i + 0.5) / sections), UNIT * (i + 0.5))
		if planks.intersect_segment(midpoint + tolerance, midpoint - tolerance).is_empty():
			return false
	return sections > 0


func check_dressing(full: Node3D) -> void:
	var registered := 0
	var room := village.village_view.world_view.cottage_art.voxel_room as MeshInstance3D
	var room_bounds := room.get_aabb()
	room_bounds.size.y += room_bounds.position.y
	room_bounds.position.y = 0.0
	var crown_in_room := false
	for patch in full.get_children():
		var marker := patch.get_node_or_null("Pine") as Sprite3D
		if marker == null:
			continue
		var base := patch.get_node_or_null("VoxelProp") as Node3D
		if base and base.get_child_count() and base.get_child(0) is MeshInstance3D:
			var tree := base.get_child(0) as MeshInstance3D
			if tree.is_visible_in_tree() and tree.global_position.is_equal_approx(marker.global_position):
				registered += 1
				var relative := room.global_transform.affine_inverse() * tree.global_transform
				if room_bounds.intersects(relative * tree.get_aabb()):
					for point: Vector3 in tree.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
						if room_bounds.has_point(relative * point):
							crown_in_room = true
							break
	check(registered == 23, "3D conifers meet the surveyed footprints used by trunk collisions")
	check(not crown_in_room, "branches clear the pharmacy shelves in the cutaway")
	var crop_instances := 0
	var treeline := 0
	var count := 0
	var dressing := full.get_node("VillageDressing")
	for group: MultiMeshInstance3D in dressing.get_children():
		if not group.is_visible_in_tree() or not group.multimesh.mesh is ArrayMesh:
			continue
		var amount := group.multimesh.instance_count
		count += amount
		var id: String = group.get_meta(&"voxel_id")
		match id:
			"village/cabbage", "village/carrot_top", "village/lettuce", "village/sprout", "village/herb", "village/staked_tomato":
				crop_instances += amount
			"common/fir_far":
				treeline += amount
	check(crop_instances == 65 + 6 and treeline == 38, "crop rows, six extra tomatoes and distant pines are rendered")
	check(count > dressing.get_child_count() * 2, "low props share draws by area (%d instances in %d groups)" % [
		count, dressing.get_child_count()])


func check_hearths(rig: Node3D, art: SCENERY) -> void:
	var bounces: Array[OmniLight3D] = []
	for lamp: OmniLight3D in rig.local_lights:
		if lamp.has_meta("window_bounce"):
			bounces.append(lamp)
	check(bounces.size() == 12, "twelve secondary lights at windows across the village")
	var chimneys := 0
	for id: String in art.landmarks:
		for part in art.landmarks[id].get_children():
			var shell := part as MeshInstance3D
			if shell == null or not shell.mesh:
				continue
			if shell.mesh.has_meta("chimney"):
				var smoke := shell.get_node_or_null("Woodsmoke") as MultiMeshInstance3D
				check(smoke != null and smoke.is_visible_in_tree() and smoke.multimesh.instance_count == 16
					and smoke.global_position.is_equal_approx(shell.to_global(shell.mesh.get_meta("chimney"))),
					"smoke follows the roof socket of " + id)
				chimneys += 1
			if not shell.mesh.has_meta("sconce") or id in ["Alchemy", "Runegate"]:
				continue
			var source := shell.to_global(shell.mesh.get_meta("sconce"))
			for lamp in bounces:
				if lamp.global_position.is_equal_approx(source) and lamp.distance_fade_enabled:
					bounces.erase(lamp)
					break
	check(chimneys == 7 and bounces.is_empty(), "each window light follows its rotated shell and seven flues are lit")


func check_portal_fade(art: SCENERY) -> void:
	var arch := art.landmarks["Runegate"]
	var stone := arch.get_node("gate") as MeshInstance3D
	var veil := arch.get_node("Passage/Mist") as MeshInstance3D
	var center := arch.global_position
	# The ray goes through the veil without hitting the arch's timber.
	art.projection.update(center + Vector3(0, 1.2, 2), center + Vector3(0, 0, -1), 0.7, 1.0)
	var shadow := stone.get_node_or_null("StableShadow") as MeshInstance3D
	check(stone.material_override.shader == VOX.FADE
		and stone.material_override.get_shader_parameter("card_opacity") == 0.25
		and veil.material_override.get_shader_parameter("card_opacity") == 0.25,
		"mist obstruction fades the whole gate")
	check(shadow != null and shadow.is_visible_in_tree() and shadow.mesh == stone.mesh
		and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
		"gate shadow stays solid during occlusion")
	art.projection.update(center + Vector3(4, 1, 2), center + Vector3(4, 0, 1), 0.7, 1.0)
	check(stone.material_override == VOX.material() and shadow != null and not shadow.visible
		and veil.material_override.get_shader_parameter("card_opacity") == 1.0, "gate recovers both materials")


func check_watermill(full: Node3D) -> void:
	var axis := full.get_node("Watermill/WatermillFacets/Waterwheel/AxlePlane/Rotor") as Node3D
	var wheel := axis.get_node("WheelCarpentry/rotor") as MeshInstance3D
	var support := full.get_node("Watermill/VoxelLandmark/mill_mount") as MeshInstance3D
	var fixed := support.global_transform
	var start := wheel.global_transform
	await frames(20)
	check(wheel.is_visible_in_tree() and support.is_visible_in_tree()
		and not wheel.global_basis.is_equal_approx(start.basis) and wheel.global_position.is_equal_approx(start.origin)
		and wheel.global_position.is_equal_approx(axis.global_position) and support.global_transform.is_equal_approx(fixed),
		"voxel paddles rotate on the original axle and bearing stays still")
	var art: SCENERY = village.village_view.world_view.scenery.voxel_village
	var house := full.get_node("Watermill/VoxelLandmark/mill") as MeshInstance3D
	var smoke := house.get_node("Woodsmoke") as MultiMeshInstance3D
	# Sight through the rotating outer rim, stopping before the wall.
	var rim := wheel.global_position + support.global_basis.x.normalized() * 0.35
	var outward := support.global_basis.z.normalized()
	var eye := rim + outward * 0.30
	var feet := rim - outward * 0.12 - Vector3.UP * (0.7 * 0.84)
	art.projection.update(eye, feet, 0.7, 1.0)
	check(wheel.material_override.shader == VOX.FADE and support.material_override.shader == VOX.FADE
		and house.material_override.shader == VOX.FADE, "wheel obstruction fades moving rotor, bearing and mill together")
	check(smoke.get_instance_shader_parameter(&"card_opacity") == 0.25, "smoke fades with the entire mill")
	art.projection.update(eye + Vector3.UP * 3, feet + Vector3.UP * 3, 0.7, 1.0)
	check(wheel.material_override == VOX.material() and support.material_override == VOX.material()
		and house.material_override == VOX.material(), "rotor and mill return to one opaque material")
	check(smoke.get_instance_shader_parameter(&"card_opacity") == 1.0, "smoke returns with the mill")


func complete_dialogue(id: StringName) -> void:
	if id == &"V01":
		var rig = village.village_view.world_view
		var house = rig.cottage_art
		var mask: PackedVector2Array = house.project_hull(rig.camera)
		check(house.voxel_room.is_visible_in_tree() and not house.exterior.visible
			and house.voxel_room.material_override == house.room_surface
			and house.room_surface.get_shader_parameter("exposure_to_weather") == 0.0,
			"entering the pharmacy reveals the sheltered room and removes the exterior shadow")
		check(mask.size() >= 4 and mask.size() <= 6 and Geometry2D.is_point_in_polygon(
			rig.camera.unproject_position(rig.walker_card.global_position), mask), "weather mask covers the actor")
		var volume := house.voxel_room as MeshInstance3D
		var book := rig.town_markers[&"V04"] as Sprite3D
		var eye := volume.to_local(rig.camera.global_position)
		var mesh := volume.mesh.generate_triangle_mesh()
		var nameplate := book.get_node("Nameplate") as Label3D
		var clear := true
		for p: Vector3 in [nameplate.global_position, rig._story_card_head_world(book),
				book.global_position + Vector3.UP * 0.09]:
			for shift in [-.066, 0., .066]:
				var sample := volume.to_local(p + rig.camera.global_basis.x * shift)
				if not mesh.intersect_segment(eye,sample).is_empty():
					clear = false
		check(clear and nameplate.is_visible_in_tree(), "voxel desk and ink bottles clear the living book and its name")
		house.apply(0.5)
		check(house.exterior.visible and house.voxel_room.material_override == house.room_transition
			and house.room_transition.get_shader_parameter("card_opacity") == 0.5, "cutaway blends between both models")
		house.apply(1.0)
	await super.complete_dialogue(id)

func check_high_gate_materials(full:Node3D,rig:Node3D,art:SCENERY)->void:
	for id in art.landmarks:
		var owner=art.landmarks[id];var solid_volume:=false
		for mesh:MeshInstance3D in owner.find_children("*","MeshInstance3D",true,false):
			if mesh.is_visible_in_tree() and (mesh.has_meta("voxel_id") or mesh.has_meta("high_gate_craft")) and mesh.mesh is ArrayMesh and mesh.get_aabb().get_volume()>.01:solid_volume=true;break
		check(solid_volume,"renderable voxel volume "+id)
	check(art.unmatched.is_empty(),"every painted prototype prop replaced")
	super.check_riverside_materials(full)
	for id in ["MarketStreet","WellCourt","WestMarketApproach"]:
		var mat:ShaderMaterial=full.get_node(id).material_override
		check(mat!=null and mat.get_shader_parameter("surface_id")==2,"stone pavers and weather binding "+id)
	var batch=full.get_node("VillageDressing");var count:=0
	for mm:MultiMeshInstance3D in batch.get_children():
		if str(mm.get_meta("voxel_id")) in ["village/cabbage","village/carrot_top","village/lettuce","village/sprout","village/herb","village/staked_tomato"]:count+=mm.multimesh.instance_count
	check(count==35 and art.crop_count==35,"all thirty-five crops actually submitted as visible voxel batches")
	check_hearths(rig,art)
	check_portal_fade(art)
	var deck:=full.get_node("BridgeCarpentry/westbridge") as MeshInstance3D
	var rails:=deck.get_node_or_null("westbridge_rails") as MeshInstance3D
	var r:Dictionary=full.layout.bridges[0]
	var a:=SCENERY.LAYOUT.vec(r.a);var b:=SCENERY.LAYOUT.vec(r.b)
	var m=village.village_layout
	var floor_mesh=deck.mesh.generate_triangle_mesh()
	var close:=true
	for i in range(1,10):
		var at:=a.lerp(b,i/10.);var foot:float=m.world_at(m.to_pixel(at)).y
		var hit:Dictionary=floor_mesh.intersect_segment(deck.to_local(Vector3(at.x,foot+.12,at.z)),deck.to_local(Vector3(at.x,foot-.12,at.z)))
		if hit.is_empty() or absf(deck.to_global(hit.position).y-foot)>.055:close=false
	check(close and rails!=null and deck.material_override==VOX.material(),"walkable arch and actual plank tops agree within 5.5 cm along the whole span")
	var pier:=full.get_node("FishingHut/Landing/Wharf") as MeshInstance3D
	check(pier.is_visible_in_tree() and pier.get_aabb().size.y>.3,"river landing has a real pier volume")
