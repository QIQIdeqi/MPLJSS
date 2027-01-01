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
	var theme: Dictionary = Landscape.CATALOG.THEMES[Landscape.CATALOG.DEFAULT]
	var source := Landscape.CATALOG.placement(theme, 61, Vector2(0, 90), Vector2(160, 165), "custom", "common/oak")
	var distant := Landscape.CATALOG.placement(theme, 61, Vector2(2200, 0), Vector2(160, 165), "custom", "common/oak")
	var origin := Vector2i.ZERO
	var east := Vector2i.RIGHT
	var first := {"props": [source], "seed": 61, "tiles": []}
	var second := {"props": [distant], "seed": 61, "tiles": []}
	landscape.sync_chunks({origin: first, east: second})
	var close_group = landscape.projected_scenery.mesh_groups[0]
	var remote_group = landscape.projected_scenery.mesh_groups[1]
	var close_mesh: MeshInstance3D = close_group.anchor.get_child(0)
	var remote_mesh: MeshInstance3D = remote_group.anchor.get_child(0)
	var shared := close_mesh.material_override as ShaderMaterial
	expect(close_mesh.mesh.has_meta("solid_cells") and close_mesh.mesh.get_aabb().size.z > .1,
			"the oak is solid voxel geometry")
	expect(close_mesh.mesh == remote_mesh.mesh, "shared cached geometry across streamed chunks")
	expect(shared.shader == Landscape.PROPS.VOX.OPAQUE, "real models share the weather-aware voxel shader")
	expect(not shared.shader.code.contains("instance uniform"), "no instance uniform budget growth")
	expect(remote_mesh.material_override == shared, "two mesh instances share one material")
	landscape.set_snow_cover(.61)
	landscape.sync_chunks({origin: first})
	expect(landscape.projected_scenery.mesh_groups.size() == 1, "unload retires the remote group")
	landscape.sync_chunks({origin: first, east: second})
	remote_group = landscape.projected_scenery.mesh_groups.back()
	remote_mesh = remote_group.anchor.get_child(0)
	expect(remote_mesh.material_override == shared and landscape.snow_materials.is_empty(),
			"returning models keep shared weather without per-instance snow updates")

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
	expect(is_equal_approx(close_group.group_fade.coverage, 0.25), "actual character occlusion still fades the battle model")
	expect(is_equal_approx(remote_group.group_fade.coverage, 1.0), "fade is private to the blocking model, even with a shared material")
	expect(close_mesh.material_override != shared and remote_mesh.material_override == shared, "only the blocking model allocates a short-lived material")
	var faded: Image
	if rendered:
		faded = await _capture(viewport)
	landscape.projected_scenery.update(rig.camera.global_position, Vector3(5.0, 0.0, -0.65), 0.64, 1.0)
	expect(is_equal_approx(close_group.group_fade.coverage, 1.0), "battle model returns to full opacity")
	expect(close_mesh.material_override == shared,
		"restoring opacity releases the temporary material")
	if rendered:
		var restored := await _capture(viewport)
		close_group.anchor.hide()
		var background := await _capture(viewport)
		var full_pixels := _different_pixels(opaque, background)
		var fade_pixels := _different_pixels(faded, background)
		expect(full_pixels > 1000, "real renderer draws the voxel oak")
		expect(fade_pixels > 0 and fade_pixels <= full_pixels and _different_pixels(opaque, faded) > full_pixels * .5, "fade visibly changes the blocking model")
		expect(_different_pixels(restored, opaque) == 0, "restored scene matches original opaque rendering")
		print("BATTLE PROP pixels full=%d faded=%d diff=%d" % [full_pixels, fade_pixels, _different_pixels(opaque, faded)])
	var puddles := preload("res://scripts/rain_puddles.gd").new()
	rig.add_child(puddles)
	puddles.setup(rig.camera, func(_p: Vector2) -> float: return 0.0, 3721)
	var small := Landscape.PROPS.VOX.create("common/crates", .125)
	landscape.generated.add_child(small)
	var shadow := MeshInstance3D.new()
	shadow.mesh = small.mesh
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	small.add_child(shadow)
	if not rendered:
		puddles._mark_reflector(small)
		puddles._mark_reflector(shadow)
	expect((small.global_transform * small.get_aabb()).size.y < .18, "low reflection fixture")
	expect((small.layers & puddles.REFLECTED) != 0 and (shadow.layers & puddles.REFLECTED) == 0,
			"small voxel model is reflected without its shadow proxy")
	if rendered:
		_check_drift_transition(rig)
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
