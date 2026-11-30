extends Node3D

const SURFACE := preload("res://shaders/acid_liquid_surface.gdshader")
const SPLASH := preload("res://shaders/acid_splash.gdshader")
const GLINT := preload("res://scripts/v2_skill_light.gd")
const BURST_TIME := 0.55
const TICK_TIME := 0.28
const GOLDEN_ANGLE := 2.39996323

static var cap_mesh: SphereMesh
static var bead_mesh: SphereMesh
static var crown_mesh: ArrayMesh
static var wet_materials: Dictionary[Color, ShaderMaterial] = {}

var event_name: String
var radius: float
var phase: float
var surface: MeshInstance3D
var surface_material: ShaderMaterial
var crown: MeshInstance3D
var beads: MultiMesh
var spill_light: OmniLight3D
var last_tick_left := -1.0
var last_pulse_age := 0.0

func start(event: String, area_radius: float, tint: Color, center: Vector3) -> float:
	event_name = event
	radius = area_radius
	# Vary neighbouring pools without advancing the combat random stream.
	phase = fposmod(center.x * 2.31 + center.z * 3.79, TAU)
	if not bead_mesh:
		bead_mesh = SphereMesh.new()
		bead_mesh.radius = 1.0
		bead_mesh.height = 2.0
		bead_mesh.radial_segments = 10
		bead_mesh.rings = 5
	if not wet_materials.has(tint):
		var wet := ShaderMaterial.new()
		wet.shader = SPLASH
		wet.set_shader_parameter("tint", tint)
		wet_materials[tint] = wet
	var count := 3
	var lifetime := TICK_TIME
	if event == "zone_start":
		_make_surface(tint)
		spill_light = OmniLight3D.new()
		spill_light.name = "AcidSpillLight"
		spill_light.light_color = tint.lerp(Color.WHITE, 0.12)
		spill_light.shadow_enabled = false
		spill_light.light_bake_mode = Light3D.BAKE_DISABLED
		spill_light.position.y = 0.48 * radius
		spill_light.omni_range = 1.52 * radius
		spill_light.omni_attenuation = 1.1
		add_child(spill_light)
		count = 4
		lifetime = -1.0
	elif event == "impact":
		var flash := Color(tint.lerp(Color.WHITE, 0.46), 1.0)
		GLINT.add(self, Vector3.UP * (0.14 * radius), radius * 1.06, flash, 0.23, 0.82)
		if not crown_mesh:
			crown_mesh = _make_crown_mesh()
		crown = MeshInstance3D.new()
		crown.mesh = crown_mesh
		crown.material_override = wet_materials[tint]
		crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		crown.rotation.y = phase
		add_child(crown)
		count = 6
		lifetime = BURST_TIME
	beads = MultiMesh.new()
	beads.transform_format = MultiMesh.TRANSFORM_3D
	beads.mesh = bead_mesh
	beads.instance_count = count
	var bead_cloud := MultiMeshInstance3D.new()
	bead_cloud.multimesh = beads
	bead_cloud.material_override = wet_materials[tint]
	bead_cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bead_cloud)
	update_visual(0.0, 1.0)
	return lifetime

func _make_surface(tint: Color) -> void:
	if not cap_mesh:
		cap_mesh = SphereMesh.new()
		cap_mesh.is_hemisphere = true
		cap_mesh.radius = 1.0
		cap_mesh.height = 1.0
		cap_mesh.radial_segments = 56
		cap_mesh.rings = 8
	surface_material = ShaderMaterial.new()
	surface_material.shader = SURFACE
	surface_material.render_priority = -2
	surface_material.set_shader_parameter("tint", tint)
	surface_material.set_shader_parameter("phase", phase)
	surface = MeshInstance3D.new()
	surface.mesh = cap_mesh
	surface.material_override = surface_material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func update_visual(age: float, fade: float, tick_left := -1.0) -> void:
	if surface:
		# The combat timer jumps up when the skill deals periodic damage.
		if last_tick_left >= 0.0 and tick_left > last_tick_left:
			last_pulse_age = age
		last_tick_left = tick_left
		var pulse := 1.0 - smoothstep(0.015, 0.23, age - last_pulse_age)
		var impact := 1.0 - smoothstep(0.035, 0.32, age)
		spill_light.light_energy = fade * (0.18 + 0.72 * pulse + 1.38 * impact)
		var spread := radius * lerpf(0.24, 1.0, smoothstep(0.0, 0.25, age))
		surface.scale = Vector3(spread, radius * 0.022, spread)
		surface_material.set_shader_parameter("age", age)
		surface_material.set_shader_parameter("strength", fade)
		surface_material.set_shader_parameter("pulse", pulse)
		for i in beads.instance_count:
			var along := 0.29 + 0.48 * fposmod(i * 0.618, 1.0)
			var angle := phase + GOLDEN_ANGLE * i
			var cycle := fposmod(age * (0.78 + 0.04 * i) + i * 0.369, 1.0)
			var size := radius * (0.018 + 0.025 * along) * fade * sin(PI * cycle)
			var at := Vector3(cos(angle) * along * spread, radius * 0.022, sin(angle) * along * spread)
			var axes := Vector3(size, size * (0.34 + 0.45 * cycle), size)
			beads.set_instance_transform(i, Transform3D(Basis.from_scale(axes), at))
		return
	var is_impact := event_name == "impact"
	if crown:
		var opening := clampf(age / 0.31, 0.0, 1.0)
		crown.visible = opening < 1.0
		var width := radius * lerpf(0.09, 0.56, smoothstep(0.0, 1.0, opening))
		var height := radius * (0.025 + 0.33 * sin(opening * PI))
		crown.scale = Vector3(width, height, width)
	for i in beads.instance_count:
		var variation := fposmod(i * 0.618 + phase * 0.1, 1.0)
		var duration := (BURST_TIME if is_impact else TICK_TIME) * lerpf(0.78, 1.0, variation)
		var t := clampf(age / duration, 0.0, 1.0)
		var angle := phase + i * GOLDEN_ANGLE
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var reach := radius * lerpf(0.48, 0.89, variation) * (1.0 if is_impact else 0.38)
		var peak := radius * lerpf(0.28, 0.68, 1.0 - variation) * (1.0 if is_impact else 0.40)
		var at := direction * (0.05 * radius + reach * t)
		at.y = radius * 0.035 + 4.0 * peak * t * (1.0 - t)
		var size := radius * lerpf(0.018, 0.045, variation) * (1.0 if is_impact else 0.60)
		size *= 1.0 - smoothstep(0.79, 1.0, t)
		var velocity := direction * reach + Vector3.UP * (4.0 * peak * (1.0 - 2.0 * t))
		var orientation := Basis(Quaternion(Vector3.UP, velocity.normalized()))
		var axes := Vector3(size, size * (1.85 + 0.95 * absf(1.0 - 2.0 * t)), size)
		beads.set_instance_transform(i, Transform3D(orientation * Basis.from_scale(axes), at))

# A thin rolled sheet with uneven crests rises beneath the first airborne beads.
static func _make_crown_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 40
	for i in SEGMENTS:
		var a := TAU * i / SEGMENTS
		var ray := Vector3(cos(a), 0.0, sin(a))
		var crest := pow(0.5 + 0.5 * sin(5.0 * a + 0.66 * sin(3.0 * a)), 2.5)
		tool.add_vertex(ray * 0.64)
		tool.add_vertex(ray * (0.88 + 0.10 * crest) + Vector3.UP * (0.17 + 0.50 * crest))
		tool.add_vertex(ray * (1.00 + 0.15 * crest) + Vector3.UP * (0.23 + 0.77 * crest))
	for i in SEGMENTS:
		# Leave gaps between the curling fingers of the splash.
		if sin(TAU * (i + 0.5) / SEGMENTS * 3.0) < -0.48:
			continue
		var j := (i + 1) % SEGMENTS
		for row in 2:
			var left := i * 3 + row
			var right := j * 3 + row
			for index: int in [left, right, left + 1, right, right + 1, left + 1]:
				tool.add_index(index)
	tool.generate_normals()
	return tool.commit()
