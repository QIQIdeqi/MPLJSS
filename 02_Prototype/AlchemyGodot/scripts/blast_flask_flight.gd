extends Sprite3D

const PALETTE := preload("res://scripts/fx/skill_family_palette.gd")
const MOTION := preload("res://scripts/v2_skill_motion.gd")
const BOTTLE := preload("res://scenes/fx/brew_result_vial.png")
const SKILL_LIGHT := preload("res://scripts/v2_skill_light.gd")
const WORLD_UNITS_PER_PIXEL := 0.01
const BOTTLE_PIXEL_SIZE := 0.0045

var projectile: Dictionary
var launch_point: Vector2
var travel_distance: float
var terrain_launch := 0.0
var terrain_impact := 0.0
var motion := MOTION.new()

func start(state: Dictionary, from: Vector2, target: Vector2, tint := Color.WHITE, sample_height := Callable()) -> void:
	projectile = state
	launch_point = from
	travel_distance = maxf(0.001, from.distance_to(target))
	if sample_height.is_valid():
		terrain_launch = float(sample_height.call(from)) * WORLD_UNITS_PER_PIXEL
		terrain_impact = float(sample_height.call(target)) * WORLD_UNITS_PER_PIXEL
	texture = PALETTE.texture_for(BOTTLE, "sk_blast_flask")
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	pixel_size = BOTTLE_PIXEL_SIZE
	modulate = tint
	shaded = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var host := String(state.runtime.skill_id) if state.get("runtime") != null else "sk_blast_flask"
	motion.setup({"skill_id":host, "event":"flight", "state":state, "from":from, "target":target})
	motion.world = Node3D.new()
	add_child(motion.world)
	SKILL_LIGHT.add(self, Vector3(0.0, 0.0, 0.02), 0.28, Color(1.0, 0.48, 0.22, 0.40))
	_process(0.0)

func _process(delta: float) -> void:
	if projectile.get("finished", false):
		queue_free()
		return
	var at: Vector2 = projectile.pos
	var progress := clampf(launch_point.distance_to(at) / travel_distance, 0.0, 1.0)
	var altitude := flight_height(progress)
	position = Vector3(at.x * WORLD_UNITS_PER_PIXEL, altitude + lerpf(terrain_launch, terrain_impact, progress), at.y * WORLD_UNITS_PER_PIXEL)
	rotation = Vector3(deg_to_rad(-27.0), 0.0, flight_roll(progress))
	# Inherit the vial's ground position, not its roll. Flames stay upright.
	var upright := basis.inverse()
	motion.world.transform = Transform3D(upright, upright * Vector3.DOWN * altitude)
	motion.render(delta)

static func flight_height(progress: float) -> float:
	return lerpf(0.39, 0.14, progress) + sin(progress * PI) * 0.30

static func flight_roll(progress: float) -> float:
	return -0.38 - progress * TAU
