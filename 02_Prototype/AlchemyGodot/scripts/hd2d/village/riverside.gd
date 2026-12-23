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
		var model := VOX.create("greyford/" + id)
		model.scale *= float(owner.get_meta(&"model_scale"))
		owner.add_child(model)
		if id != "lookout":
			world.register_mesh_group(owner, VOX.FADE)
		if id == "spring":
			spring.place(plan.district, model, world.mesh_groups[-1].group_fade)
		if model.mesh.has_meta("inscription"):
			var sign := Label3D.new()
			sign.name = "Inscription"
			sign.text = "练习院" if id == "yard_sign" else "听瀑台"
			sign.font_size = 36
			sign.pixel_size = 0.0043
			sign.modulate = Color("#ffe6a1")
			sign.outline_modulate = Color("#392429")
			sign.outline_size = 3
			sign.position = model.mesh.get_meta("inscription")
			sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			model.add_child(sign)
			world.mesh_groups[-1].group_fade.register_piece(sign,_sign_coverage.bind(sign))
		if model.mesh.has_meta("sconce"):
			var radius := 2.56 if id == "blue_standard" else 1.48
			_lamp(rig, model.to_global(model.mesh.get_meta("sconce")), radius)
	_river()
	_cliffs()
	_borders(grass)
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


static func _sign_coverage(amount: float, sign: Label3D) -> void:
	sign.modulate.a = amount
	sign.outline_modulate.a = amount


static func _lamp(rig: Node3D, source: Vector3, radius := 1.48) -> void:
	var lamp: OmniLight3D = rig.add_lamp_at_world(source, radius)
	lamp.name = "MarketLamp"
	lamp.light_color = Color("#ffb362")
	lamp.omni_attenuation = 1.18
	lamp.light_volumetric_fog_energy = 0.3
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 8.5
	lamp.distance_fade_length = 2.5


func _prop(id: String, at: Vector3, size := Vector3.ONE, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw)).scaled_local(size)
	props._batch(id if id.contains("/") else "greyford/"+id, Transform3D(basis, at))


func _river() -> void:
	for row in [[-13.55,0.85],[-12.41,0.05],[-11.61,1.06],[-10.27,0.34],
			[-8.20,1.84],[-6.45,1.48],[-5.57,2.98],[-4.20,2.46],
			[-3.51,3.55],[-1.58,3.37],[1.85,5.02],[3.21,6.72],[5.68,6.88],[7.22,7.96]]:
		_prop("waterlily", Vector3(row[0],-0.121,row[1]), Vector3.ONE*rng.randf_range(0.78,1.26),
			rng.randf_range(-33,33))
	for x in [-13.97,-13.13,-12.91,-11.90,-10.24,-9.98,-8.86,-6.43,-5.32,-4.68,-4.22,
			-1.82,1.96,2.35,3.77,4.08,5.49,6.72,7.23,8.48]:
		var bank := props.full.north_bank_z(x)
		_prop("rushes", Vector3(x,-0.128,bank+0.07), Vector3.ONE*rng.randf_range(0.60,1.1), x*31)
		if x < -9.98:
			_prop("common/rock", Vector3(x-0.17,-0.21,bank+0.09), Vector3.ONE*0.86, -x*21)


func _cliffs() -> void:
	for j in range(18):
		var x := -15.6+1.9*j
		var h := 0.48+0.38*sin(x*0.43)*sin(x*0.43)+rng.randf_range(0.03,0.25)
		var z := -7.19+rng.randf_range(-0.25,0.22)
		_prop("crag" if j%3 else "ledge",Vector3(x,0,z),Vector3(1.21,h,1.17), j*90)
		_prop("common/fir_far",Vector3(x-0.6,h*0.89,z-0.22),Vector3.ONE*rng.randf_range(0.44,0.82), j*23)
		_prop("common/fir_far",Vector3(x+0.45,h*0.86,z),Vector3.ONE*rng.randf_range(0.49,0.70), j*29)
	for j in range(7):
		_prop("crag" if j%3 else "ledge", Vector3(15.21,0,-6.3+1.34*j),
			Vector3(1.08,0.54+0.22*(j%3),1.1), 180 + 90*(j%2))
		_prop("ledge" if j%2 else "crag", Vector3(-15.98,0,1.84+1.42*j),
			Vector3(1.20,0.37+0.22*(j%3),1.22), 90 + 90*(j%2))
	for j in range(4):
		_prop("crag",Vector3(-15.67,0,-6.74+j*1.48),Vector3(1.16,1.88,1.24),90)
	for j in range(5):
		_prop("ledge",Vector3(14.40-j,0,3.06+j*1.04),Vector3(0.76,0.44+0.13*(j%3),0.96),45)
	for j in range(14):
		_prop("ledge",Vector3(-14.35+1.72*j,0,10.17),Vector3(1.25,0.49+0.22*(j%2),1.05),180)
	# Secondary rock shelf and pink azaleas break up the skyline behind the spring.
	_prop("goldleaf", Vector3(-15.51,2.49,-2.29), Vector3.ONE*0.74,43)
	for at in [Vector3(-14.74,0.58,1.78),Vector3(14.58,0.56,-1.64),Vector3(14.63,0.76,0.45)]:
		_prop("common/bush", at, Vector3.ONE*0.93, 27)
		_prop("common/foxglove", at + Vector3(-0.13,0.06,0.11), Vector3.ONE*0.82, 36)
	_prop("apricot", Vector3(-16.16,0.80,2.87),Vector3.ONE*0.73,67)
	for p in [Vector3(-14.15,-0.10,0.53),Vector3(-13.86,-0.04,0.52),Vector3(-13.33,-0.18,-0.43)]:
		_prop("common/rock",p,Vector3.ONE*1.15, -29*p.x)
		_prop("rushes",p+Vector3.RIGHT*.11,Vector3.ONE*.88, -41*p.x)
	for j in range(6):
		_prop("common/foxglove",Vector3(-14.00,0,1.28+0.33*j),Vector3.ONE*0.77,j*30)


func _borders(grass: GRASS) -> void:
	for row in [[-12.55,-2.30],[-8.83,-2.31],[-4.94,-1.98],[-3.65,1.55],
			[1.70,-1.99],[3.71,-0.72],[4.11,1.39],[5.45,2.08],[7.71,1.88],
			[9.43,2.17],[-10.79,3.16],[-11.24,3.31],[-8.63,5.98],[-6.93,6.05],
			[-1.39,2.32],[-10.85,-1.72],[-3.65,-0.24]]:
		_prop("pots",Vector3(row[0],0,row[1]),Vector3.ONE*rng.randf_range(0.78,1.11),rng.randf_range(-30,30))
	# Low meadow groups break up repetitive grass without spilling into roads,
	# troughs, stairs, collision shapes, or the two open firing lanes.
	for island in [Vector2(-13.04,-1.3),Vector2(-9.1,-2.2),Vector2(-4.20,0.20),
			Vector2(-2.14,-2.53),Vector2(-1.36,0.64),Vector2(2.62,-1.23),
			Vector2(4.18,1.84),Vector2(7.21,-2.52),Vector2(8.7,3.5),Vector2(10.93,2.02),
			Vector2(-11.83,4.04),Vector2(-10.21,6.11),Vector2(-6.68,7.76),Vector2(-2.1,7.43),
			Vector2(0.88,7.45),Vector2(4.78,8.57),Vector2(-13.47,6.34),Vector2(-9.90,3.73)]:
		for i in 11:
			var point: Vector2 = island+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.19,1.28)
			if not is_finite(grass.height_at(point)):
				continue
			var id := "buttercup" if island.x>3.0 or island.y>4.9 else "meadow"
			_prop(id,Vector3(point.x,0,point.y),Vector3.ONE*rng.randf_range(0.55,1.07),rng.randf()*180)
