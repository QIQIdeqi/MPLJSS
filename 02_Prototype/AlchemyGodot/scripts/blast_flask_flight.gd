extends Sprite3D

const BOTTLE := preload("res://scenes/fx/brew_result_vial.png")
const SKILL_LIGHT := preload("res://scripts/v2_skill_light.gd")
const WORLD_UNITS_PER_PIXEL := 0.01
const BOTTLE_PIXEL_SIZE := 0.0050

var projectile: Dictionary
var launch_point: Vector2
var travel_distance: float
var terrain_launch := 0.0
var terrain_impact := 0.0

func start(state: Dictionary, from: Vector2, target: Vector2, tint := Color.WHITE, sample_height := Callable()) -> void:
	projectile = state
	launch_point = from
	travel_distance = maxf(0.001, from.distance_to(target))
	if sample_height.is_valid():
		terrain_launch = float(sample_height.call(from)) * WORLD_UNITS_PER_PIXEL
		terrain_impact = float(sample_height.call(target)) * WORLD_UNITS_PER_PIXEL
	texture = BOTTLE
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	pixel_size = BOTTLE_PIXEL_SIZE
	modulate = tint
	shaded = false
	render_priority = 6
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	SKILL_LIGHT.add(self, Vector3(0.0, 0.0, 0.02), 0.28, Color(1.0, 0.48, 0.22, 0.40))
	_process(0.0)

func _process(_delta: float) -> void:
	if projectile.get("finished", false):
		queue_free()
		return
	var at: Vector2 = projectile.pos
	var progress := flight_progress(projectile,launch_point.distance_to(at) / travel_distance)
	var altitude := flight_height(progress)
	position = Vector3(at.x * WORLD_UNITS_PER_PIXEL, altitude + lerpf(terrain_launch, terrain_impact, progress), at.y * WORLD_UNITS_PER_PIXEL)
	basis = flight_basis(get_viewport().get_camera_3d() if is_inside_tree() else null,progress)

static func flight_progress(state: Dictionary, fallback: float) -> float:
	if state.has("duration") and state.has("left"):
		return clampf(1.0 - float(state.left) / maxf(0.001,float(state.duration)),0.0,1.0)
	return clampf(fallback,0.0,1.0)

static func flight_basis(camera: Camera3D, progress: float) -> Basis:
	var plane := camera.global_basis.orthonormalized() if is_instance_valid(camera) else Basis(Vector3.RIGHT,deg_to_rad(-27.0))
	return plane * Basis(Vector3.BACK, flight_roll(progress))

static func flight_height(progress: float) -> float:
	return lerpf(0.39, 0.14, progress) + sin(progress * PI) * 0.30

static func flight_roll(progress: float) -> float:
	return -0.38 - progress * TAU
