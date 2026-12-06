extends SceneTree
## GPU check: a real pair of overlapping point lights cannot bleach flat art.
const SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")

func _initialize() -> void:
	run.call_deferred()

func frame(view: SubViewport) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("This acceptance check needs a rendered viewport.")
		quit(2)
		return
	var view := SubViewport.new()
	view.size = Vector2i(192, 144)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.018, 0.024, 0.031)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.24
	view.add_child(env)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 2.9)
	camera.current = true
	view.add_child(camera)
	var panel := MeshInstance3D.new()
	var face := QuadMesh.new()
	face.size = Vector2(1.8, 1.2)
	panel.mesh = face
	view.add_child(panel)
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0,0,16,32), Color("#6e4531"))
	image.fill_rect(Rect2i(16,0,16,32), Color("#aa7850"))
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("albedo_texture", ImageTexture.create_from_image(image))
	paint.set_shader_parameter("surface_kind", 8)
	paint.set_shader_parameter("facet_screen_dither", true)
	paint.set_shader_parameter("preserve_painted_lighting", true)
	panel.material_override = paint
	var near := OmniLight3D.new()
	near.position = Vector3(-0.22, 0.10, 0.8)
	near.omni_range = 3.0
	near.light_color = Color("#ffae68")
	near.light_energy = 0.0
	view.add_child(near)
	var far := near.duplicate() as OmniLight3D
	far.position = Vector3(0.39, 0.26, 0.7)
	far.light_color = Color("#fff2d7")
	view.add_child(far)
	var unlit := await frame(view)
	near.light_energy = 8.0
	far.light_energy = 8.0
	var limited := await frame(view)
	paint.set_shader_parameter("preserve_painted_lighting", false)
	var plain := await frame(view)
	var dark := unlit.get_pixel(77, 72)
	var warm := limited.get_pixel(77, 72)
	var grain := limited.get_pixel(113, 72)
	var unbounded := plain.get_pixel(77, 72)
	print("PAINTED LIGHT PIXELS dark=", dark, " lit=", warm, " highlight=", grain, " without-limit=", unbounded)
	var passed := warm.r > dark.r + 0.02 and warm.r > warm.g + 0.045 and warm.g > warm.b + 0.012 			and warm.r < 0.96 and grain.r > warm.r + 0.035 and unbounded.r > warm.r + 0.08
	print("PAINTED LIGHT stress=", passed)
	quit(0 if passed else 1)
