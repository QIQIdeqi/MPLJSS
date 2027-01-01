extends RefCounted
## The same daylight cycle interpreted through six local palettes. Swapping
## art cannot consume an encounter's random stream or add a gameplay entity.
const SHADER := preload("res://shaders/hd2d/drift.gdshader")
# Surface order is shared with hd2d/regions/catalog.gd. 5 is the wilds.
# Sun, sky bounce, far haze, two leaf colours, leaf size.
const LIGHT := [
	["#ffe2b8","#bbccfa","#779fc0","#ffcb60","#fff1aa",.68],
	["#ffdaab","#c4c4f1","#bd9d83","#dc7436","#ffcb60",1.18],
	["#ffe3c7","#cdbef3","#ac97bc","#ff6a65","#ffb1aa",1.09],
	["#fff0dc","#a7cef9","#709bbf","#ac9be9","#e1e7ff",.91],
	["#ffdfac","#c9b9ee","#ad8dae","#e4805c","#ffc268",.85],
	["#ffe5be","#afdcfa","#69a7af","#9ec65e","#fff79e",.76],
]
const COUNT := 72
var sun := Color.WHITE
var bounce := Color.WHITE
var haze := Color.WHITE
var leaves: MultiMeshInstance3D
var _material := ShaderMaterial.new()


func install(rig: Node3D, region: int) -> void:
	var palette: Array = LIGHT[clampi(region,0,LIGHT.size()-1)]
	sun = Color(palette[0])
	bounce = Color(palette[1])
	haze = Color(palette[2])
	if rig.weather.fixed_sky or DisplayServer.get_name() == "headless":
		return
	_material.shader = SHADER
	_material.set_shader_parameter("base", Color(palette[3]))
	_material.set_shader_parameter("accent", Color(palette[4]))
	_material.set_shader_parameter("leaf_size", palette[5])
	var rng := RandomNumberGenerator.new()
	rng.seed = 2139 + region
	var leaf := BoxMesh.new()
	leaf.size = Vector3(1.0,.38,.65)
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = leaf
	instances.instance_count = COUNT
	instances.custom_aabb = AABB(Vector3(-8.5,-.3,-7.5),Vector3(17,3.7,15))
	for i in COUNT:
		instances.set_instance_transform(i, Transform3D.IDENTITY)
		instances.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	leaves = MultiMeshInstance3D.new()
	leaves.name = "OrchardWind"
	leaves.multimesh = instances
	leaves.material_override = _material
	leaves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaves.visible = false
	rig.add_child(leaves)


func update(rig: Node3D, quality: Dictionary) -> void:
	if not leaves:
		return
	var sky = rig.weather
	# Cull only after drift.gdshader has faded to zero, even when the
	# forecast changes while snow is still melting.
	leaves.visible = quality.decorative_density >= .5 and rig.outdoor_visibility >= .95 \
		and sky.cloud_cover < .32 and sky.snow_cover < .22
	if leaves.visible:
		leaves.global_position = sky.global_position - Vector3.UP * 4.8
		var count := roundi(COUNT * quality.decorative_density)
		if leaves.multimesh.visible_instance_count != count:
			leaves.multimesh.visible_instance_count = count
