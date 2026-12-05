extends Node2D

const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const GROUND := preload("res://shaders/v2_skill_ground_canvas.gdshader")
const ACID_SHADER := preload("res://shaders/acid_pixelfx_canvas.gdshader")
const PATTERN := preload("res://scripts/fx/skill_ground_footprint.gd").Pattern
const ACID_ZONE := preload("res://art/vfx/v2/pixelfx/acid_zone.png")
const GRAVITY := preload("res://art/vfx/v2/pixelfx/gravity_zone.png")
const MIST := preload("res://art/vfx/v2/pixelfx/mist_zone.png")

var radius: float
var acid_material: ShaderMaterial
var pigment: ShaderMaterial
var age := 0.0

static func show_at(parent: Node2D, point: Vector2, area_radius: float, color: Color, duration := 0.0,
		skill_id := "") -> Node2D:
	var area := new()
	area.radius = area_radius
	area.position = point
	area.name = "GroundFootprint2D"
	area.pigment = ShaderMaterial.new()
	area.pigment.shader = GROUND
	var pattern := PATTERN.RIPPLE
	match skill_id:
		"sk_gravity_stone":
			if duration <= 0.0:
				pattern = PATTERN.VORTEX
				area.pigment.set_shader_parameter("zone_atlas", PALETTE.texture_for(GRAVITY, skill_id))
				area.pigment.set_shader_parameter("atlas_crop", Vector4(64, 38, 56, 34))
		"sk_mist_flask":
			pattern = PATTERN.MIST
			area.pigment.set_shader_parameter("zone_atlas", PALETTE.texture_for(MIST, skill_id))
			area.pigment.set_shader_parameter("atlas_crop", Vector4(109, 70, 81, 54))
		"sk_alchemy_burst", "sk_blast_flask": pattern = PATTERN.BLAST
		"sk_crystal_growth": pattern = PATTERN.CRYSTAL
		"sk_alchemy_echo": pattern = PATTERN.ECHO
	area.pigment.set_shader_parameter("pattern", pattern)
	area.pigment.set_shader_parameter("tint", color.darkened(0.45))
	area.pigment.set_shader_parameter("accent", color)
	var film := ColorRect.new()
	film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film.position = Vector2(-area_radius, -area_radius)
	film.size = Vector2.ONE * (2.0 * area_radius)
	film.material = area.pigment
	area.add_child(film)
	parent.add_child(area, true)
	if duration > 0.0:
		var fade := area.create_tween()
		fade.tween_property(area, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fade.tween_callback(area.queue_free)
	return area

func use_acid_atlas(split_side: int, branch_tint: Color) -> void:
	pigment.shader = ACID_SHADER
	acid_material = pigment
	pigment.set_shader_parameter("atlas", PALETTE.texture_for(ACID_ZONE, "sk_corrosive_flask"))
	var sea_green := PALETTE.main_color("sk_corrosive_flask")
	pigment.set_shader_parameter("accent", sea_green)
	if split_side != 0:
		pigment.set_shader_parameter("accent", sea_green.lerp(branch_tint, 0.35))
		pigment.set_shader_parameter("branch_palette", true)

func _process(delta: float) -> void:
	age += delta
	pigment.set_shader_parameter("atlas_frame", floori(age * 15.0) % 24)
	pigment.set_shader_parameter("age", age)
	if acid_material == null:
		pigment.set_shader_parameter("wave_radius", lerpf(0.35, 1.0, smoothstep(0.0, 0.16, age)))
