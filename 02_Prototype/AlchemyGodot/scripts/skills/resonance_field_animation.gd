extends CanvasLayer
## Screen-space continuation of the world hit. Owned and timed by the same
## effect node: pausing, changing a loadout or leaving the map retires both.
const SHADERS := {
	"star": preload("res://shaders/resonance/star.gdshader"),
	"tide": preload("res://shaders/resonance/tide.gdshader"),
	"crystal": preload("res://shaders/resonance/crystal.gdshader"),
	"aether": preload("res://shaders/resonance/aether.gdshader"),
}
const FACETS := preload("res://shaders/resonance/shards.gdshader")
const SPOKES := 23
const RINGS := [0.0, 0.091, 0.244, 0.47, 0.785, 1.32]
static var fracture: ArrayMesh

var paint := ShaderMaterial.new()
var glass: ShaderMaterial

func attach(owner_fx: Node, family: String, strong := false, reduced := false) -> void:
	name = "FieldAnimation"
	# In HD this is the battle SubViewport, below the main window's HUD.
	layer = 1 if owner_fx is Node3D else 0
	owner_fx.add_child(self)
	var rect := ColorRect.new()
	rect.name = "Frame"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paint.shader = SHADERS[family]
	_configure(paint, strong, reduced)
	rect.material = paint
	add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if family == "crystal":
		if fracture == null:
			fracture = _fracture()
		var facets := MeshInstance2D.new()
		glass = ShaderMaterial.new()
		glass.shader = FACETS
		_configure(glass, strong, reduced)
		facets.mesh = fracture
		facets.material = glass
		facets.name = "Facets"
		add_child(facets)

func _configure(material: ShaderMaterial, strong: bool, reduced: bool) -> void:
	material.set_shader_parameter("potency", 1.0 if strong else 0.0)
	material.set_shader_parameter("emission", 0.38 if reduced else 1.0)

func sample(p, at: Vector2, beat: float) -> void:
	var view := get_viewport()
	var size := view.get_visible_rect().size.max(Vector2.ONE)
	var center := size * 0.5
	if p.world != null:
		var cam := view.get_camera_3d()
		if cam:
			center = cam.unproject_position(p.world.to_global(p._point(at, 17.0) * 0.01))
	else:
		center = p.canvas.get_parent().get_global_transform_with_canvas() * (at - Vector2(0, 24))
	var pivot := (center / size).clamp(Vector2.ZERO, Vector2.ONE)
	_pose(paint, size, pivot, beat)
	if glass:
		_pose(glass, size, pivot, beat)
		glass.set_shader_parameter("viewport_size", size)

func _pose(mat: ShaderMaterial, size: Vector2, pivot: Vector2, beat: float) -> void:
	mat.set_shader_parameter("beat", beat)
	mat.set_shader_parameter("pivot", pivot)
	mat.set_shader_parameter("aspect", size.x / size.y)

# Radial shatter pattern adapted from PixelFX transitions/shatter-wipe.
# Share the tips between neighbouring wedges until the shock separates them.
static func _fracture() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1729
	var rays := []
	for i in SPOKES:
		var ray := PackedVector2Array()
		var phi := TAU * (i + rng.randf_range(-0.32,0.32)) / SPOKES
		for radius: float in RINGS:
			var point := Vector2.from_angle(phi + rng.randf_range(-0.034,0.034))
			ray.append(point * radius * rng.randf_range(0.801,1.197))
		rays.append(ray)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SPOKES:
		var a: PackedVector2Array = rays[i]
		var b: PackedVector2Array = rays[(i+1) % SPOKES]
		for j in range(1, RINGS.size()):
			_facet(mesh, a[j-1], a[j], b[j], rng.randf())
			if j > 1:
				_facet(mesh, b[j], b[j-1], a[j-1], rng.randf())
	return mesh.commit()

static func _facet(mesh: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, key: float) -> void:
	var center := (a+b+c)/3.0
	mesh.set_color(Color(0.5+0.25*center.x,0.5+0.25*center.y,key,1))
	mesh.set_uv(Vector2.ZERO)
	mesh.add_vertex(Vector3(a.x,a.y,0))
	mesh.set_uv(Vector2.RIGHT)
	mesh.add_vertex(Vector3(b.x,b.y,0))
	mesh.set_uv(Vector2.DOWN)
	mesh.add_vertex(Vector3(c.x,c.y,0))
