extends Node3D

const HD_ATLAS := preload("res://scripts/hd2d/combat/atlas.gd")
const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const MOTION := preload("res://scripts/v2_skill_motion.gd")
const BLAST := preload("res://art/vfx/v2/px_blast_flask/grenade_blast_24f.png")
const FOOTPRINT := preload("res://scripts/fx/skill_ground_footprint.gd")
const COLUMNS := 6
const ROWS := 4
const FRAME_COUNT := COLUMNS * ROWS
const LIFETIME := 0.85
const SHOCKWAVE_RADIUS_PIXELS := 70.0
const IMPACT_ANCHOR_OFFSET := Vector2(0.0, 70.0)

var age := 0.0
var blast: Sprite3D
var flash: OmniLight3D
var footprint: ShaderMaterial
var motion := MOTION.new()

func start(radius: float, accent := Color("#ffc373")) -> void:
	footprint = FOOTPRINT.add_to(self, radius, FOOTPRINT.Pattern.BLAST, Color("#923d24"), accent, 0.04)
	footprint.set_shader_parameter("wave_radius", 0.12)
	footprint.render_priority = -1
	blast = Sprite3D.new()
	blast.texture = PALETTE.texture_for(BLAST, "sk_blast_flask")
	blast.hframes = COLUMNS
	blast.vframes = ROWS
	blast.offset = IMPACT_ANCHOR_OFFSET
	blast.pixel_size = radius / SHOCKWAVE_RADIUS_PIXELS
	blast.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	blast.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	blast.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blast.position.y = 0.07
	add_child(blast)
	HD_ATLAS.dress(blast)
	motion.world = self
	motion.setup({"skill_id":"sk_blast_flask", "event":"impact", "radius":radius * 100.0})
	motion.render(0.0)

	flash = OmniLight3D.new()
	flash.light_color = PALETTE.main_color("sk_blast_flask")
	flash.light_energy = 0.86
	flash.omni_range = radius * 1.55
	flash.omni_attenuation = 1.7
	flash.position.y = 0.33
	add_child(flash)

func _process(delta: float) -> void:
	age += delta
	if age >= LIFETIME:
		queue_free()
		return

	motion.render(delta)
	# The hot front arrives promptly. The thrown fragments take longer to settle.
	var phase := 1.0 - pow(1.0 - age / LIFETIME, 1.46)
	blast.frame = mini(floori(phase * FRAME_COUNT), FRAME_COUNT - 1)
	footprint.set_shader_parameter("age", age)
	footprint.set_shader_parameter("wave_radius", lerpf(0.12, 0.97, smoothstep(0.0, 0.18, age)))
	footprint.set_shader_parameter("strength", 1.0 - smoothstep(0.08, 0.31, age))
	blast.modulate.a = 1.0 - smoothstep(0.56, LIFETIME, age)
	flash.light_energy = 0.86 * pow(maxf(1.0 - age / 0.17, 0.0), 2.0)
