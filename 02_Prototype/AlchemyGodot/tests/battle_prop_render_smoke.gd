extends SceneTree
## Run with --rendering-method gl_compatibility (without --headless) for pixel coverage checks.
## The fixture builds only scenery; it does not read or write player progress.

const Landscape := preload("res://scripts/hd_battle_landscape.gd")
const Rig := preload("res://scripts/hd_outdoor_rig.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 240)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var rig := Rig.new()
	viewport.add_child(rig)
	var landscape := Landscape.new()
	rig.add_child(landscape)
	var source := Sprite2D.new()
	# Custom brushes retain their projected profiles by name. The stock oak
	# path selects a voxel model, while an unnamed texture stays planar.
	source.texture = ImageTexture.create_from_image(Landscape.OAK.get_image())
	source.texture.resource_path = get_script().resource_path + "::custom_oak"
	source.position = Vector2(0.0, 90.0)
	var distant := Sprite2D.new()
	distant.texture = source.texture
	distant.position = Vector2(2200.0, 0.0)
	var origin := Vector2i.ZERO
	var east := Vector2i.RIGHT
	landscape.sync_chunks({origin: true, east: true}, {origin: [source], east: [distant]})
	var close_card = landscape.projected_scenery.objects[0]
	var remote_card = landscape.projected_scenery.objects[1]
	var shared := close_card.art.material_override as ShaderMaterial
	expect(not close_card.source.visible and close_card.art.mesh.get_aabb().size.z > 0.01,
		"battle props replace the flat card with a mesh in depth")
	expect(close_card.art.mesh == remote_card.art.mesh, "same prop shares the cached geometry across chunks")
	expect(shared.shader == Landscape.PROP_SHADER, "battle cards use the dedicated shader")
	expect(not shared.shader.code.contains("instance uniform"), "battle scenery cannot exhaust instance uniform slots")
	expect(remote_card.art.material_override == shared, "identical textures share one material across chunks")
	expect(landscape.snow_materials.size() == 1, "only one snow update per texture")
	landscape.set_snow_cover(0.61)
	expect(is_equal_approx(shared.get_shader_parameter("snow_cover"), 0.61), "shared snow coverage updates")
	landscape.sync_chunks({origin: true}, {})
	expect(landscape.snow_materials.size() == 1, "unloading a chunk does not drop the shared weather binding")
	landscape.sync_chunks({origin: true, east: true}, {east: [distant]})
	remote_card = landscape.projected_scenery.objects.back()
	expect(remote_card.art.material_override == shared,
		"streaming the same texture back reuses its material")

	rig.camera = Camera3D.new()
	rig.camera.position = Vector3(0.0, 1.0, 4.5)
	rig.add_child(rig.camera)
	rig.camera.look_at(Vector3(0.0, 0.7, 0.0))
	rig.camera.make_current()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.12, 0.05, 0.08)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	viewport.add_child(env)
	landscape.set_snow_cover(0.0)

	await process_frame
	var rendered := DisplayServer.get_name() != "headless"
	var opaque: Image
	if rendered:
		opaque = await _capture(viewport)
	landscape.projected_scenery.update(rig.camera.global_position, Vector3(0.0, 0.0, -0.65), 0.64, 1.0)
	expect(is_equal_approx(close_card.group_fade.coverage, 0.25), "actual character occlusion still fades the battle card")
	expect(is_equal_approx(remote_card.group_fade.coverage, 1.0), "fade is private to the blocking card, even with a shared material")
	expect(close_card.temporary_material != null and remote_card.temporary_material == null, "only the blocking card allocates a short-lived material")
	var faded: Image
	if rendered:
		faded = await _capture(viewport)
	landscape.projected_scenery.update(rig.camera.global_position, Vector3(5.0, 0.0, -0.65), 0.64, 1.0)
	expect(is_equal_approx(close_card.group_fade.coverage, 1.0), "battle card returns to full opacity")
	expect(close_card.art.material_override == shared and close_card.temporary_material == null,
		"restoring opacity releases the temporary material")
	if rendered:
		var restored := await _capture(viewport)
		close_card.hide()
		var background := await _capture(viewport)
		var full_pixels := _different_pixels(opaque, background)
		var fade_pixels := _different_pixels(faded, background)
		expect(full_pixels > 1000, "real renderer draws the textured oak")
		expect(fade_pixels > 0 and fade_pixels < full_pixels * 0.42, "alpha fade removes most pixels of only the blocking card")
		expect(_different_pixels(restored, opaque) == 0, "restored scene matches original opaque rendering")
		print("BATTLE PROP pixels full=%d faded=%d diff=%d" % [full_pixels, fade_pixels, _different_pixels(opaque, faded)])
	var puddles := preload("res://scripts/rain_puddles.gd").new()
	rig.add_child(puddles)
	puddles.setup(rig.camera, func(_p: Vector2) -> float: return 0.0, 3721)
	var small := Sprite3D.new()
	small.texture = source.texture
	small.pixel_size = 0.00015
	small.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	landscape.generated.add_child(small)
	var low_card = landscape.projected_scenery.project(small, "oak", shared, true)
	if not rendered:
		puddles._mark_reflector(low_card.art)
		puddles._mark_reflector(low_card.shadow)
	expect((low_card.art.global_transform * low_card.art.get_aabb()).size.y < 0.18,
			"reflection fixture is shorter than the old mesh filter")
	expect((low_card.art.layers & puddles.REFLECTED) != 0 and
			(low_card.shadow.layers & puddles.REFLECTED) == 0,
			"small projected art joins puddle reflection but its shadow proxy does not")
	if rendered:
		_check_drift_transition(rig)
	source.free()
	distant.free()
	viewport.queue_free()
	await process_frame
	print("BATTLE PROP %d/%d checks pass (renderer=%s)" % [checks - failures, checks, DisplayServer.get_name()])
	quit(int(failures > 0))

func _check_drift_transition(rig: Rig) -> void:
	var air := preload("res://scripts/hd2d/regional_air.gd").new()
	var sky := Rig.WEATHER.new()
	rig.weather = sky
	rig.add_child(sky)
	air.install(rig, 2)
	var quality := {"decorative_density": 1.0}
	sky.upcoming.assign([sky.Kind.RAIN, sky.Kind.CLEAR])
	sky.next_weather()
	sky.advance(.1, Vector3.ZERO)
	air.update(rig, quality)
	expect(air.leaves.visible, "rain onset keeps the batch alive for the fade")
	sky.advance(1.1, Vector3.ZERO)
	air.update(rig, quality)
	expect(not air.leaves.visible, "overcast sky culls faded particles")
	sky.next_weather()
	air.update(rig, quality)
	expect(not air.leaves.visible, "clear forecast alone cannot flash the batch back on")
	sky.advance(1.2, Vector3.ZERO)
	air.update(rig, quality)
	expect(air.leaves.visible, "particles return with clearing skies")
	sky.snow_cover = .24
	air.update(rig, quality)
	expect(not air.leaves.visible, "lingering snow blocks the fair weather batch")
	sky.snow_cover = .18
	air.update(rig, quality)
	expect(air.leaves.visible, "the batch is available during thaw before full opacity")

func _capture(viewport: SubViewport) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func _different_pixels(a: Image, b: Image) -> int:
	var difference := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.025:
				difference += 1
	return difference
