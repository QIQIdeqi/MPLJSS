extends Node2D

const ACID_SHADER := preload("res://shaders/acid_pixelfx_canvas.gdshader")
const ACID_ZONE := preload("res://art/vfx/v2/pixelfx/acid_zone.png")

var radius: float
var tint: Color
var acid_material: ShaderMaterial
var age := 0.0

static func show_at(parent: Node2D, point: Vector2, area_radius: float, color: Color, duration := 0.0) -> Node2D:
	var area := new()
	area.radius = area_radius
	area.tint = color
	area.position = point
	area.name = "GroundFootprint2D"
	parent.add_child(area, true)
	area.set_process(false)
	if duration > 0.0:
		var fade := area.create_tween()
		fade.tween_property(area, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fade.tween_callback(area.queue_free)
	return area

func use_acid_atlas(split_side: int, branch_tint: Color) -> void:
	acid_material = ShaderMaterial.new()
	acid_material.shader = ACID_SHADER
	acid_material.set_shader_parameter("atlas", ACID_ZONE)
	if split_side != 0:
		acid_material.set_shader_parameter("accent", branch_tint)
		acid_material.set_shader_parameter("branch_palette", true)
	var film := ColorRect.new()
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film.position = Vector2(-radius, -radius)
	film.size = Vector2.ONE * (2.0 * radius)
	film.material = acid_material
	add_child(film)
	set_process(true)

func _draw() -> void:
	if acid_material == null:
		draw_circle(Vector2.ZERO, radius, Color(tint.darkened(0.36), 0.22))
		var width := minf(2.0, radius)
		draw_arc(Vector2.ZERO, radius - width * 0.5, 0.0, TAU, 72, Color(tint, 0.9), width)

func _process(delta: float) -> void:
	age += delta
	acid_material.set_shader_parameter("atlas_frame", floori(age * 15.0) % 24)
	acid_material.set_shader_parameter("age", age)
