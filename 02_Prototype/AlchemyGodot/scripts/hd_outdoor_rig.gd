extends Node3D

const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const OUTDOOR_LIGHT := preload("res://scripts/hd2d/outdoor_light.gd")
var lighting: OUTDOOR_LIGHT
const WORLD_CAMERA_ZOOM := preload("res://scripts/world_camera_zoom.gd")
const STREET_OFFSET := Vector3(0, 2.90, 6.24)
const OVERVIEW_OFFSET := Vector3(0, 6.65, 3.84)
const OUTDOOR_DOF := 0.04
const DAY_CYCLE_SECONDS := 60.0
const DUSK_AT_SECONDS := 22.0
const NIGHT_AT_SECONDS := 34.0
const DAWN_AT_SECONDS := 46.0
const WEATHER := preload("res://scripts/hd_village_weather.gd")
const PUDDLES := preload("res://scripts/rain_puddles.gd")

var world_zoom := WORLD_CAMERA_ZOOM.new()
var camera: Camera3D
var sun: DirectionalLight3D
var atmosphere: Environment
var lens: CameraAttributesPractical
var focus_strength := 1.0
var outdoor_visibility := 1.0
var local_lights: Array[OmniLight3D] = []
var cycle_time := 0.0
var dusk_amount := 0.0
var night_amount := 0.0
var weather: WEATHER
var puddles: PUDDLES
var street_view := true
var camera_offset := STREET_OFFSET
var sky_material: ProceduralSkyMaterial
var clock := 0.0
var _budget_time := 0.0
var _last_light_density := -1.0
var _last_dressing_density := -1.0

func environment_setup(weather_name: String = "OutdoorWeather", fixed_sky := false, region := 0) -> void:
	focus_strength = float(QUALITY.current().focus_strength)
	atmosphere = Environment.new()
	atmosphere.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#7a9caf")
	sky_material.sky_horizon_color = Color("#b0c5c8")
	sky_material.ground_horizon_color = Color("#b0c5c8")
	sky_material.ground_bottom_color = Color("#7e8975")
	sky.sky_material = sky_material
	atmosphere.sky = sky
	atmosphere.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	atmosphere.ambient_light_color = Color("#cad8d5")
	atmosphere.ambient_light_energy = 0.45
	atmosphere.fog_enabled = true
	atmosphere.fog_light_color = Color("#809c96")
	atmosphere.fog_density = 0.007
	atmosphere.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = atmosphere
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-51, -33, 0)
	sun.light_color = Color("#fff0d0")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 25
	add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 43.0
	camera.near = 0.1
	camera.far = 60
	camera.current = true
	lens = CameraAttributesPractical.new()
	lens.dof_blur_far_transition = 4.5
	lens.dof_blur_near_transition = 3.0
	update_lens(1.0)
	camera.attributes = lens
	add_child(camera)
	weather = WEATHER.new()
	weather.name = weather_name
	weather.fixed_sky = fixed_sky
	add_child(weather)
	lighting = OUTDOOR_LIGHT.new()
	lighting.install(self, region)

func focus_play_area(nearest_depth: float, farthest_depth: float,
		near_clearance: float = 1.65, far_clearance: float = 2.65) -> void:
	lens.dof_blur_near_distance = maxf(camera.near, nearest_depth - near_clearance)
	lens.dof_blur_far_distance = farthest_depth + far_clearance

func build_horizon() -> void:
	OUTDOOR_LIGHT.horizon(self)

func setup_puddles(surface_height: Callable, seed_value: int) -> void:
	puddles = PUDDLES.new()
	puddles.name = "RainPuddles"
	add_child(puddles)
	puddles.setup(camera, surface_height, seed_value)
	preload("res://scripts/settings/graphics.gd").attach(self)

func update_lens(exposure: float) -> void:
	outdoor_visibility = exposure
	var strength := exposure * focus_strength
	lens.dof_blur_amount = OUTDOOR_DOF * strength
	lens.dof_blur_far_enabled = strength > 0.0
	lens.dof_blur_near_enabled = strength > 0.0

func update_puddles(feet: Vector3, delta: float) -> void:
	var raining := weather.current in [WEATHER.Kind.RAIN, WEATHER.Kind.STORM]
	puddles.update_weather(feet, 1.0 if raining else 0.0, delta)

func play_ground_step(actor, feet: Vector3, surface: StringName, indoors := false) -> void:
	if not indoors:
		if puddles.step_at(feet):
			surface = &"water"
		elif weather.snow_cover >= 0.55:
			surface = &"snow"
	actor.play_footstep(surface)

func preview_next_time() -> void:
	if cycle_time < DUSK_AT_SECONDS - 0.1 or cycle_time > 55.0:
		cycle_time = DUSK_AT_SECONDS
	elif cycle_time < NIGHT_AT_SECONDS - 0.1:
		cycle_time = NIGHT_AT_SECONDS
	else:
		cycle_time = 0.0
	update_time_of_day(0.0)

func preview_next_weather() -> void:
	weather.elapsed = 0.0
	weather.next_weather()

func update_time_of_day(delta: float) -> void:
	clock += delta
	cycle_time = fposmod(cycle_time + delta, DAY_CYCLE_SECONDS)
	var twilight := smoothstep(7.0, DUSK_AT_SECONDS, cycle_time)
	var after_dusk := smoothstep(DUSK_AT_SECONDS, NIGHT_AT_SECONDS, cycle_time)
	var dawn := smoothstep(DAWN_AT_SECONDS, DAY_CYCLE_SECONDS, cycle_time)
	dusk_amount = twilight * (1.0 - after_dusk)
	night_amount = after_dusk * (1.0 - dawn)
	_update_dressing_budget(delta)
	for i in local_lights.size():
		if not is_instance_valid(local_lights[i]) or not local_lights[i].visible:
			continue
		if local_lights[i].has_meta("quality_ambient_lamp"):
			local_lights[i].light_energy = lighting.lamp_energy(self, i)
		else:
			local_lights[i].light_energy = (0.28 + 0.92 * dusk_amount + 1.18 * night_amount) * (0.93 + 0.07 * sin(clock * (3.0 + i)))
	lighting.update(self, delta)

func _update_dressing_budget(delta:float) -> void:
	var budget := QUALITY.current()
	var light_density:float = budget.light_density
	var dressing_density:float = budget.decorative_density
	if dressing_density != _last_dressing_density:
		_last_dressing_density = dressing_density
		for emitter in get_tree().get_nodes_in_group("quality_village_emitter"):
			if not is_ancestor_of(emitter):
				continue
			var amount := maxi(1, roundi(float(emitter.get_meta("quality_base_count",12)) * dressing_density))
			if emitter.amount != amount:
				emitter.amount = amount
	_budget_time -= delta
	if _budget_time > 0.0 and light_density == _last_light_density:
		return
	_budget_time = 0.30
	_last_light_density = light_density
	var ranked: Array[OmniLight3D] = []
	for lamp: OmniLight3D in local_lights:
		if is_instance_valid(lamp) and lamp.has_meta("quality_ambient_lamp"):
			ranked.append(lamp)
	if ranked.is_empty():
		return
	var focus := camera.global_position-camera.global_basis.z*camera.position.length()*.5
	ranked.sort_custom(func(a:OmniLight3D,b:OmniLight3D)->bool:
		return a.global_position.distance_squared_to(focus) < b.global_position.distance_squared_to(focus))
	var count := clampi(ceili(ranked.size()*light_density),1,ranked.size())
	for i in ranked.size():
		ranked[i].visible = i<count

func update_world_zoom(delta: float, accepts_wheel: bool) -> void:
	world_zoom.advance(delta, accepts_wheel)


func pose_with_world_zoom(offset: Vector3, strength := 1.0) -> Vector3:
	return world_zoom.pose(offset, strength)


func request_world_zoom(event: InputEvent) -> bool:
	return world_zoom.wheel(event)
