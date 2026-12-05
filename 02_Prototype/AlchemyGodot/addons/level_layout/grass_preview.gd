@tool
extends SubViewportContainer

const GrassField := preload("res://scripts/interactive_grass_field.gd")
const GrassSettings := preload("res://levels/grass_settings.gd")
const SAMPLE := Rect2(-1.0, -1.0, 2.0, 2.0)
var camera := Camera3D.new()
var floor_material := StandardMaterial3D.new()
var grass := GrassField.new()
var growing := false
var sampled_texture: Texture2D

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = "当前地面笔刷的 2×2 米实景样地。移动鼠标模拟脚下压草。"
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#292e30")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.6
	camera.environment = environment
	viewport.add_child(camera)
	camera.position = Vector3(0.1, 1.25, 1.75)
	camera.look_at(Vector3.ZERO)
	camera.fov = 56.0
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-54, -32, 0)
	viewport.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = SAMPLE.size
	floor_mesh.mesh = plane
	floor_material.uv1_scale = Vector3(1.7, 1.7, 1)
	floor_material.texture_repeat = true
	floor_mesh.material_override = floor_material
	viewport.add_child(floor_mesh)
	viewport.add_child(grass)

func show_brush(texture: Texture2D, is_grass: bool, settings: GrassSettings) -> void:
	if sampled_texture != texture:
		sampled_texture = texture
		floor_material.albedo_texture = null
		if texture:
			# Do not mark the shared painted 2D source as a 3D import just by inspecting its brush.
			var pixels := texture.get_image()
			if pixels:
				if pixels.is_compressed():
					pixels.decompress()
				if not pixels.has_mipmaps():
					pixels.generate_mipmaps()
				floor_material.albedo_texture = ImageTexture.create_from_image(pixels)
	growing = is_grass
	grass.configure(SAMPLE, _height_at, 77, settings.grass_density if growing else 0.0, settings.grass_height)

func _height_at(_point: Vector2) -> float:
	return 0.0

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not growing:
		return
	var foot := Vector3(2, 0, 2)
	var cursor := get_local_mouse_position()
	if Rect2(Vector2.ZERO, size).has_point(cursor):
		var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(cursor), camera.project_ray_normal(cursor))
		if hit is Vector3:
			foot = hit
	grass.update_actor(foot, delta)
