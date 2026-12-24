extends RefCounted
## Day, dusk, moonlight and surface weather for the shared outdoor rig.
## Keep simulation time in the rig. The art layer only reads it.
const VOX := preload("res://scripts/hd2d/voxel.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const PORTRAITS := 2
const FOOT := preload("res://shaders/hd2d/foot.gdshader")
const AIR := preload("res://scripts/hd2d/regional_air.gd")
const TWILIGHT := Color("#ff9a52")
const MOON := Color("#9ebdfc")
var portrait_fill: DirectionalLight3D
var _wet := 0.0
var _rainfall := 0.0
var _quality: Dictionary
var _forward := false
var _contact: PlaneMesh
var _air: FogVolume
var _lens: ColorRect
var regional_air := AIR.new()


func install(rig: Node3D, region := 0) -> void:
	regional_air.install(rig, region)
	var env: Environment = rig.atmosphere
	var main: DirectionalLight3D = rig.sun
	_forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	main.shadow_bias = 0.035
	main.shadow_normal_bias = 0.65
	main.shadow_blur = 1.32
	main.light_angular_distance = 0.35
	main.directional_shadow_blend_splits = true
	main.directional_shadow_split_1 = 0.16
	main.directional_shadow_split_2 = 0.37
	main.directional_shadow_split_3 = 0.65
	portrait_fill = DirectionalLight3D.new()
	portrait_fill.name = "PortraitFill"
	portrait_fill.light_cull_mask = PORTRAITS
	portrait_fill.light_specular = 0.0
	portrait_fill.light_volumetric_fog_energy = 0.0
	portrait_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	portrait_fill.rotation_degrees = Vector3(-21, 8, 0)
	rig.add_child(portrait_fill)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.6
	env.adjustment_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 6.2
	env.fog_depth_end = 37.5
	env.fog_depth_curve = 1.19
	env.fog_sky_affect = 0.32
	env.fog_sun_scatter = 0.18
	env.ssao_radius = 0.38
	env.ssao_power = 1.32
	env.ssao_detail = 0.66
	env.ssao_light_affect = 0.22
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_strength = 0.93
	env.glow_hdr_threshold = 1.06
	env.glow_hdr_scale = 1.38
	env.volumetric_fog_length = 24.0
	env.volumetric_fog_albedo = Color("#ffe8c7")
	env.volumetric_fog_anisotropy = 0.44
	env.volumetric_fog_ambient_inject = 0.17
	env.volumetric_fog_sky_affect = 0.25
	env.volumetric_fog_temporal_reprojection_enabled = false
	rig.lens.dof_blur_near_transition = 2.3
	rig.lens.dof_blur_far_transition = 5.3
	if _forward:
		_air = FogVolume.new()
		_air.name = "SunlitMist"
		_air.size = Vector3(20, 9, 16)
		var mist_shader := ShaderMaterial.new()
		mist_shader.shader = preload("res://shaders/hd2d/air.gdshader")
		_air.material = mist_shader
		rig.add_child(_air)
	if rig.get_viewport() is SubViewport and not rig.weather.fixed_sky:
		var grade := CanvasLayer.new()
		grade.name = "OutdoorLens"
		rig.add_child(grade)
		_lens = ColorRect.new()
		_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tint := ShaderMaterial.new()
		tint.shader = preload("res://shaders/hd2d/lens.gdshader")
		_lens.material = tint
		grade.add_child(_lens)
		_lens.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sync_budget(rig)
	update(rig, 0.0)


func _sync_budget(rig: Node3D) -> void:
	var quality := QUALITY.current()
	if is_same(quality, _quality):
		return
	_quality = quality
	var env: Environment = rig.atmosphere
	var full: bool = quality.render_scale > 0.95
	var mid: bool = quality.render_scale > 0.76
	env.ssao_enabled = _forward and mid and quality.shadow_distance > 0.0
	env.volumetric_fog_enabled = _forward and full and quality.fog_enabled
	if _air:
		_air.visible = env.volumetric_fog_enabled
	if _lens:
		_lens.visible = mid
	env.glow_enabled = mid and quality.decorative_density > 0.35
	# MSAA stabilises model silhouettes without blurring pixel sprites or the HUD.
	var viewport := rig.get_viewport()
	if viewport is SubViewport:
		viewport.msaa_3d = Viewport.MSAA_2X if full else Viewport.MSAA_DISABLED


func update(rig: Node3D, delta: float) -> void:
	_sync_budget(rig)
	regional_air.update(rig, _quality)
	var env: Environment = rig.atmosphere
	var sky: ProceduralSkyMaterial = rig.sky_material
	var key: DirectionalLight3D = rig.sun
	var dusk: float = rig.dusk_amount
	var night: float = rig.night_amount
	var cloud: float = rig.weather.cloud_cover
	var flash: float = rig.weather.flash
	var rain: bool = rig.weather.current in [rig.WEATHER.Kind.RAIN, rig.WEATHER.Kind.STORM]
	_wet = move_toward(_wet, 1.0 if rain else 0.0, delta * (0.43 if rain else 0.13))
	# Impact rings stop before the stone dries. The storm state increases
	# their frequency without changing the number of physical particles.
	var shower := 1.0 if rig.weather.current == rig.WEATHER.Kind.STORM else .54
	_rainfall = move_toward(_rainfall, shower if rain else 0.0, delta * 2.5)
	RenderingServer.global_shader_parameter_set("hd2d_air", Vector4(
			_rainfall, _quality.decorative_density, cloud, rig.outdoor_visibility))
	var lamp := clampf(0.76 * dusk + night, 0.0, 1.0)
	# Trade direct sun for skylight instead of underexposing shaded streets.
	# Keep the original room and lamplit grade as the outdoor rig fades out.
	var day: float = (1.0 - lamp) * rig.outdoor_visibility
	# Snow accumulates continuously, so roofs and ground brighten without a jump.
	env.tonemap_exposure = lerpf(1.04, 0.875 - 0.055 * rig.weather.snow_cover, day)
	env.adjustment_contrast = lerpf(1.035, 0.97, day)
	env.adjustment_saturation = lerpf(1.035, 0.92, day)
	env.ssao_intensity = lerpf(2.1, 1.52, day)
	key.light_specular = lerpf(0.72, 0.38, day)
	RenderingServer.global_shader_parameter_set("hd2d_weather", Vector4(
			float(rig.weather.snow_cover), lamp, _wet, dusk))
	# A diagonal sun reveals shingle depth and leaves walkable areas legible.
	key.rotation_degrees = Vector3(-43.0 + 17.0 * dusk + 4.0 * night,
			-60.0 - 20.0 * dusk + 10.0 * night, 0)
	var direction := key.global_basis.z
	var sunlight: float = (1.0 - night) * (1.0 - cloud) * rig.outdoor_visibility
	if _quality.shadow_distance <= 0.0:
		sunlight = 0.0
	RenderingServer.global_shader_parameter_set("hd2d_sun",
			Vector4(direction.x / direction.y, direction.z / direction.y, sunlight, rig.clock))
	if _air and _air.visible:
		_air.global_position = rig.camera.global_position - rig.camera.global_basis.z * rig.camera_offset.length() + Vector3.UP
	var sun_energy := 1.68 - 0.42 * dusk - 1.29 * night - 0.40 * day
	key.light_energy = sun_energy * (1.0 - cloud * 0.73) + flash * 0.62
	var sun_tint: Color = regional_air.sun.lerp(Color("#ffefd9"), 0.28 * day)
	key.light_color = sun_tint.lerp(TWILIGHT, dusk).lerp(MOON, maxf(night, flash))
	key.light_volumetric_fog_energy = 1.25 + 0.64 * dusk - 0.33 * day
	env.ambient_light_color = regional_air.bounce.lerp(Color("#a4a0dd"), dusk).lerp(Color("#809bea"), night)
	env.ambient_light_energy = (0.50 - 0.04 * dusk - 0.14 * night + 0.065 * day) * (1.0 - cloud * 0.13)
	portrait_fill.light_color = Color("#fff2df").lerp(Color("#ffe4d3"), dusk).lerp(Color("#c1d7ff"), night)
	portrait_fill.light_energy = 0.38 + 0.19 * dusk + 0.44 * night + cloud * 0.21
	sky.sky_top_color = Color("#5ca9d9").lerp(Color("#805b91"), dusk).lerp(Color("#12214b"), night).lerp(Color("#4e6073"), cloud * .6)
	sky.sky_horizon_color = Color("#ffe9c8").lerp(Color("#ffa16c"), dusk).lerp(Color("#415f9e"), night).lerp(Color("#7393a1"), cloud * .55)
	sky.ground_horizon_color = sky.sky_horizon_color
	env.fog_light_color = regional_air.haze.lerp(Color("#cd8381"), dusk).lerp(Color("#425798"), night).lerp(Color("#748fa6"), cloud * .5)
	env.fog_density = 0.69 + cloud * .24
	env.volumetric_fog_density = (0.0026 + 0.002 * dusk + 0.0036 * cloud) * (1.0 - .4 * night)
	env.volumetric_fog_albedo = Color("#ffecd1").lerp(Color("#ecaf88"), dusk).lerp(Color("#6078b9"), night)
	env.glow_intensity = 0.48 + 0.17 * dusk + 0.24 * night - 0.23 * day


func lamp_energy(rig: Node3D, index: int) -> float:
	var amount := clampf(0.76 * rig.dusk_amount + rig.night_amount, 0.0, 1.0)
	if rig.local_lights[index].has_meta("window_bounce"):
		return (0.02 + .34 * amount) * (0.98 + .02 * sin(rig.clock * 2.4 + index))
	return (0.13 + 1.46 * amount) * (0.97 + 0.03 * sin(rig.clock * (2.1 + index * .7)))


func dress_actor(card: Sprite3D, width: float) -> void:
	card.layers = PORTRAITS
	add_contact_shadow(card, width)


func add_contact_shadow(card: Sprite3D, width: float) -> MeshInstance3D:
	if width <= 0.0:
		return null
	if not _contact:
		_contact = PlaneMesh.new()
		_contact.size = Vector2.ONE
		var shader := ShaderMaterial.new()
		shader.shader = FOOT
		shader.render_priority = -3
		_contact.material = shader
	var shadow := MeshInstance3D.new()
	shadow.name = "InkContact"
	shadow.mesh = _contact
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fit_contact_shadow(card, shadow, width)
	card.add_child(shadow)
	return shadow


static func fit_contact_shadow(card: Sprite3D, shadow: MeshInstance3D, width: float) -> void:
	# A pooled card may change both species and scale on its next use.
	var inverse := card.basis.inverse()
	shadow.transform = Transform3D(inverse * Basis.from_scale(Vector3(width, 1, width * 0.72)),
			inverse * Vector3(0, .014, .015))


static func horizon(rig: Node3D, greyford_west_keepout := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2046
	var ridges := Node3D.new()
	ridges.name = "AlpineRange"
	rig.add_child(ridges)
	# Interlocking silhouettes replace the three flat mountain strips.
	for band in 2:
		var tint := VOX.material().duplicate() as ShaderMaterial
		tint.set_shader_parameter("pigment", [Color("#bad5fa"), Color("#98bfd8")][band])
		for column in range(-3, 4):
			var ridge := VOX.create("village/alpine")
			ridge.position = Vector3(column * 13.9 + band * 5.7, -1.65 - band * .86, -27.0 + band * 8.5)
			ridge.scale = Vector3(rng.randf_range(0.95, 1.18), rng.randf_range(0.92, 1.34), 1.0)
			ridge.rotation.y = PI if (column + band) % 2 == 0 else 0.0
			ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ridge.material_override = tint
			ridges.add_child(ridge)
	var forms: Array[Transform3D] = []
	for row in 4:
		for i in range(-24, 25):
			var x := i * 1.1 + rng.randf_range(-0.42, .42)
			var z := -14.9 + row * 1.7 + rng.randf_range(-.6, .6)
			var h := rng.randf_range(0.54, 0.94) + 0.08 * (3 - row) + 0.2 * sin(x * 0.55 + row * 0.42)
			var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3(1.16, h, 1.16))
			forms.append(Transform3D(basis, Vector3(x, -.32, z)))
	var relocated_firs := PackedVector3Array()
	for sign_x in [-1, 1]:
		for i in 46:
			var size := rng.randf_range(.72, 1.36)
			var x := float(sign_x) * rng.randf_range(14.8, 18.5)
			var z := -9.0 + .43 * i
			# Greyford's apothecary cutaway is near the west edge. The old
			# distant batch could put a full fir inside the room's foreground
			# where individual mesh fading cannot reach it. Move only that
			# shade belt onto the new, non-colliding scenic meadow.
			if greyford_west_keepout and sign_x<0 and z>=-8.2 and z<=3.0:
				x=-20.4-(absf(x)-14.8)*.42
				relocated_firs.append(Vector3(x,-.18,z))
			forms.append(Transform3D(Basis(Vector3.UP, i * 2.4).scaled(Vector3.ONE * size),Vector3(x,-.18,z)))
	var trees := MultiMesh.new()
	trees.transform_format = MultiMesh.TRANSFORM_3D
	trees.mesh = VOX.mesh("common/fir_far")
	trees.instance_count = forms.size()
	for i in forms.size():
		trees.set_instance_transform(i, forms[i])
	var firs := MultiMeshInstance3D.new()
	firs.name = "DistantFirs"
	if greyford_west_keepout:
		firs.set_meta("greyford_forecourt_firs",relocated_firs)
	firs.multimesh = trees
	firs.material_override = VOX.material()
	firs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridges.add_child(firs)
