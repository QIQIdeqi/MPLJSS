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
	source.texture = Landscape.OAK
	source.position = Vector2(0.0, 90.0)
	var distant := Sprite2D.new()
	distant.texture = source.texture
	distant.position = Vector2(2200.0, 0.0)
	var origin := Vector2i.ZERO
	var east := Vector2i.RIGHT
	landscape.sync_chunks({origin: true, east: true}, {origin: [source], east: [distant]})
	var close_card := (landscape.chunk_nodes[origin] as Node3D).get_child(0) as Sprite3D
	var remote_card := (landscape.chunk_nodes[east] as Node3D).get_child(0) as Sprite3D
	var shared := close_card.material_override as ShaderMaterial
	expect(shared.shader == Landscape.PROP_SHADER, "battle cards use the dedicated shader")
	expect(not shared.shader.code.contains("instance uniform"), "battle scenery cannot exhaust instance uniform slots")
	expect(remote_card.material_override == shared, "identical textures share one material across chunks")
	expect(landscape.snow_materials.size() == 1, "only one snow update per texture")
	landscape.set_snow_cover(0.61)
	expect(is_equal_approx(shared.get_shader_parameter("snow_cover"), 0.61), "shared snow coverage updates")
	landscape.sync_chunks({origin: true}, {})
	expect(landscape.snow_materials.size() == 1, "unloading a chunk does not drop the shared weather binding")
	landscape.sync_chunks({origin: true, east: true}, {east: [distant]})
	remote_card = (landscape.chunk_nodes[east] as Node3D).get_child(0) as Sprite3D
	expect(remote_card.material_override == shared,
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
	rig.fade_foreground(landscape.foreground_cards, Vector3(0.0, 0.0, -0.65), 0.64, 1.0, landscape.set_prop_opacity)
	expect(is_equal_approx(close_card.modulate.a, 0.12), "actual character occlusion still fades the battle card")
	expect(is_equal_approx(remote_card.modulate.a, 1.0), "fade is private to the blocking card, even with a shared material")
	expect(landscape.fading_prop_materials.size() == 1, "only the blocking card allocates a short-lived material")
	var faded: Image
	if rendered:
		faded = await _capture(viewport)
	rig.fade_foreground(landscape.foreground_cards, Vector3(5.0, 0.0, -0.65), 0.64, 1.0, landscape.set_prop_opacity)
	expect(is_equal_approx(close_card.modulate.a, 1.0), "battle card returns to full opacity")
	expect(close_card.material_override == shared and landscape.fading_prop_materials.is_empty(),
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
	source.free()
	distant.free()
	viewport.queue_free()
	await process_frame
	print("BATTLE PROP %d/%d checks pass (renderer=%s)" % [checks - failures, checks, DisplayServer.get_name()])
	quit(int(failures > 0))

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
