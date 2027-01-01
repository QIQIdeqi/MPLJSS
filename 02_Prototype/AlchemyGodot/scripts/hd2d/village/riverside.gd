extends RefCounted
## Load once on the main thread. Every tall silhouette has its own solid-grid
## sight test. Tiny flowers and far ridges share meshes per five-metre area.
const VOX := preload("res://scripts/hd2d/voxel.gd")
const WORLD := preload("res://scripts/projected_scenery/world_projection.gd")
const SCENERY := preload("res://scripts/hd2d/village/scenery.gd")
const PLAN := preload("res://scripts/hd2d/village/riverside_layout.gd")
const GRASS := preload("res://scripts/village_v2_grass_surface.gd")
var props := SCENERY.new()
var spring := preload("res://scripts/hd2d/village/spring.gd").new()
var rng := RandomNumberGenerator.new()
var _leaves: Array[MultiMesh] = []
var _density := -1.0


func mount(plan: PLAN, world: WORLD, rig: Node3D, grass: GRASS) -> void:
	props.full = plan.full
	rng.seed = 492605
	for owner in plan.pieces:
		var id: String = owner.get_meta(&"design")
		var model := VOX.create(id if id.contains("/") else "greyford/" + id)
		model.scale *= float(owner.get_meta(&"model_scale"))
		if owner.has_meta("model_span"):
			var box:AABB=model.mesh.get_aabb()
			var span:Vector3=owner.get_meta("model_span")
			model.scale=span/box.size
			model.position=-Vector3(box.get_center().x,box.position.y,box.get_center().z)*model.scale
		# Stagger overlapping corner beams without moving their footprints.
		model.position.y += float(owner.get_meta("model_y_offset", 0.0))
		owner.add_child(model)
		if owner.has_meta("crest"):
			preload("res://scripts/hd2d/village/door_crests.gd").hang(model, owner.get_meta("crest"))
		if id.begins_with("straw_"):_target_disc(model)
		if id == "common/lantern":
			# Register this post's material as the opaque surface before any fades.
			model.material_override = VOX.material().duplicate()
		if id == "village/scarecrow":
			rig.scenery.voxel_village.garden.watch.mount(model)
		if id != "lookout":
			world.register_mesh_group(owner, VOX.FADE)
		if id == "spring":
			spring.place(plan.district, model, world.mesh_groups[-1].group_fade)
		if id == "common/lantern":
			# Unlike the market sconces this asset has no socket. Use the centre
			# of its six-by-eight glass voxels in model space, then apply yaw/scale.
			var glass := model.to_global(Vector3(0.168, 0.462, 0.0))
			rig.road_lamps.register(model, _lamp(rig, glass), rig.mapping.to_pixel(owner.global_position))
		elif model.mesh.has_meta("sconce"):
			var radius := 2.56 if id == "blue_standard" else 1.48
			_lamp(rig, model.to_global(model.mesh.get_meta("sconce")), radius)
	_high_gate_planting(plan,grass)


	var planting := props._commit_batches("RiverPlanting")
	for group: MultiMeshInstance3D in planting.get_children():
		if group.get_meta(&"voxel_id") in ["greyford/buttercup", "greyford/meadow",
				"greyford/rushes", "greyford/waterlily", "common/foxglove", "common/fir_far"]:
			_leaves.append(group.multimesh)


## Preserve the same placement sequence as the density slider changes. Only
## thin non-solid accents. Crops, silhouettes and the river banks stay intact.
func apply_density(value: float) -> void:
	if is_equal_approx(_density, value):
		return
	_density = value
	for mesh in _leaves:
		mesh.visible_instance_count = roundi(mesh.instance_count * value)


static func _lamp(rig: Node3D, source: Vector3, radius := 1.48) -> OmniLight3D:
	var lamp: OmniLight3D = rig.add_lamp_at_world(source, radius)
	lamp.name = "MarketLamp"
	lamp.light_color = Color("#ffb362")
	lamp.omni_attenuation = 1.18
	lamp.light_volumetric_fog_energy = 0.3
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 8.5
	lamp.distance_fade_length = 2.5
	return lamp


func _prop(id: String, at: Vector3, size := Vector3.ONE, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw)).scaled_local(size)
	props._batch(id if id.contains("/") else "greyford/"+id, Transform3D(basis, at))


func _high_gate_planting(plan: PLAN, grass: GRASS) -> void:
	var site = plan.full
	# Water lilies and rushes follow the new north/south course, not the V2 illustration.
	var left:=site.points(site.layout.paths.north_bank)
	var right:=site.points(site.layout.paths.south_bank)
	for i in range(1,left.size()-1):
		var at: Vector3=left[i].lerp(right[i], rng.randf_range(.22,.77))
		at.y=-.12
		_prop("waterlily",at,Vector3.ONE*rng.randf_range(.65,.95),i*24)
		for j in 3:
			var verge:Vector3=right[i].lerp(right[i+1],j*.31)
			verge.x+=.03
			_prop("rushes",verge,Vector3.ONE*rng.randf_range(.53,.85),i*53+j*18)
	var garden:Vector3=site.vec(site.layout.markers["09"])
	for offset in [Vector2(-1.82,-.68),Vector2(2.12,-.46),Vector2(-1.64,.49),Vector2(2.45,.16)]:
		for j in 6:
			var pos:Vector3=garden+Vector3(offset.x + rng.randf_range(-.26,.26),.03,offset.y+rng.randf_range(-.18,.18))
			_prop("common/foxglove" if j%3==0 else "common/flowers",pos,Vector3.ONE*rng.randf_range(.65,.99),j*49)
	for bed:Dictionary in site.layout.planting_beds:
		var origin:Vector3=site.vec(bed.at)
		for j in 18:
			var offset:=Vector2.from_angle(j*2.399963)*sqrt((j+.5)/18.)*Vector2(bed.r[0],bed.r[1])
			var there:=origin+Vector3(offset.x,0,offset.y)
			there.y=site.height_at(there.z)+.024
			_prop("common/foxglove" if bed.species=="fox" and j%3==0 else "common/flowers" if j%4 else "buttercup",there,Vector3.ONE*rng.randf_range(.77,1.23),j*59)
	for i in 680:
		var pt:=Vector2(rng.randf_range(-17.3,17.3),rng.randf_range(-11.45,11.45))
		if not is_finite(grass.height_at(pt)):continue
		var id:="meadow" if i%3 else "buttercup"
		_prop(id,Vector3(pt.x,site.height_at(pt.y),pt.y),Vector3.ONE*rng.randf_range(.55,1.0),i*41)

func _target_disc(model:MeshInstance3D)->void:
	# The captain keeps his helmet; the same sewn straw target on all three
	# torsos makes the firing line recognizable from the player's camera.
	var mark:Vector3=model.mesh.get_meta("bullseye")
	for row in [[.145,Color("#dda84e")],[.105,Color("#693f25")],[.074,Color("#ffce6b")],[.035,Color("#9c4032")]]:
		var node:=MeshInstance3D.new();var disc:=CylinderMesh.new()
		disc.top_radius=row[0];disc.bottom_radius=row[0];disc.height=.012;disc.radial_segments=12;disc.rings=0
		var mat:=StandardMaterial3D.new();mat.albedo_color=row[1];mat.roughness=.98
		node.set_meta("high_gate_disc",true);node.mesh=disc;node.material_override=mat;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.rotation.x=PI/2.;node.position=mark+Vector3(0,0,.018+(.15-float(row[0]))*.20)
		model.add_child(node)
