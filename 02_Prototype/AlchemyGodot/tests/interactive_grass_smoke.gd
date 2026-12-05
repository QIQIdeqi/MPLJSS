extends SceneTree

const FIELD := preload("res://scripts/interactive_grass_field.gd")
const AREA := Rect2(-3.0, -3.0, 24.0, 9.0)
var failures := 0
var accepted: Dictionary[Vector2i, PackedVector3Array] = {}

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	if not value:
		failures += 1
		push_error(label)

func ground(at: Vector2) -> float:
	return 0.18 if at.x > 0.0 and at.y > 0.0 else NAN

func sample_ground(at: Vector2) -> float:
	var height := ground(at)
	if is_finite(height):
		var cell := Vector2i((at / FIELD.CHUNK_SIZE).floor())
		if not accepted.has(cell):
			accepted[cell] = PackedVector3Array()
		accepted[cell].append(Vector3(at.x, height, at.y))
	return height

func run() -> void:
	var field := FIELD.new()
	root.add_child(field)
	field.configure(AREA, sample_ground, 42, 12.0, 0.13)
	var start := Vector3(1.5, 0.18, 1.5)
	for frame in 30:
		field.update_actor(start, 1.0 / 60.0)
	var home := field.get_node_or_null("Grass_0_0") as MultiMeshInstance3D
	if home == null:
		push_error("Expected sampled grass at the player")
		quit(1)
		return
	var first_roots := accepted[Vector2i.ZERO].duplicate()
	var count := home.multimesh.instance_count
	var read_gpu := DisplayServer.get_name() != "headless"
	var inspected := 0
	for patch: MultiMeshInstance3D in field.get_children():
		var cell := Vector2i(Vector2(patch.position.x, patch.position.z) / FIELD.CHUNK_SIZE)
		var expected := accepted[cell]
		expect(expected.size() == patch.multimesh.instance_count, "only sampled grass roots are instanced")
		for p: Vector3 in expected:
			var at := Vector2(p.x, p.z)
			if not AREA.has_point(at) or not is_equal_approx(ground(at), p.y):
				expect(false, "grass sampled outside painted ground at %s" % p)
				break
		if read_gpu:  # The headless dummy RenderingServer has no instance transform buffer.
			for i in patch.multimesh.instance_count:
				var foot := patch.to_global(patch.multimesh.get_instance_transform(i).origin)
				if not expected[i].is_equal_approx(foot):
					expect(false, "rendered grass root %s does not match sampled root %s" % [foot, expected[i]])
					break
				inspected += 1
	print("verified patches=", field.get_child_count(), " real GPU instance roots=", inspected)
	field.update_actor(start + Vector3.RIGHT * 0.15, 0.1, 0.6)
	var material := home.material_override as ShaderMaterial
	var tail: Vector3 = material.get_shader_parameter("trailing_feet")
	expect(tail.x > start.x and tail.x < start.x + 0.15, "walked grass should retain a short bending trail")
	expect(is_equal_approx(material.get_shader_parameter("snow_cover"), 0.6), "snow reaches grass")
	field.update_actor(Vector3(19, 0.18, 1), 1.0)
	expect(not field.has_node("Grass_0_0"), "distant patches must be released")
	accepted.erase(Vector2i.ZERO)
	for frame in 30:
		field.update_actor(start, 1.0 / 60.0)
	home = field.get_node("Grass_0_0")
	expect(first_roots == accepted[Vector2i.ZERO], "returning to a patch must restore its exact layout")
	field.configure(AREA, ground, 42, 6.0, 0.13)
	field.update_actor(start, 0.016)
	home = field.get_node("Grass_0_0")
	expect(count == 2 * home.multimesh.instance_count, "density controls the painted patch tuft count")
	field.configure(AREA, ground, 42, 0.0, 0.13)
	field.update_actor(start, 0.016)
	expect(field.get_child_count() == 0, "zero density must hide all grass")
	print("INTERACTIVE_GRASS failures=", failures)
	quit(1 if failures else 0)
