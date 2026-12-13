@tool
extends RefCounted
## Common brass accents for the combat instruments, skill rack and flask.
static var _glow: GradientTexture2D

static func diamond(view: CanvasItem, p: Vector2, r: float, tint: Color) -> void:
	if r <= 0.05 or tint.a <= 0.0:
		return
	var x := Vector2(r,0)
	var y := Vector2(0,r * 1.22)
	view.draw_colored_polygon(PackedVector2Array([p-y, p+x, p+y, p-x]), tint)

static func star(view: CanvasItem, p: Vector2, radius: float, tint: Color, angle := 0.0) -> void:
	if radius <= 0.05 or tint.a <= 0.0:
		return
	var points := PackedVector2Array()
	for j in 8:
		var offset := Vector2.from_angle(j * TAU / 8.0) * Vector2(0.78,1.0)
		points.append(p + offset.rotated(angle) * (radius if j % 2 == 0 else radius * 0.24))
	view.draw_colored_polygon(points, tint)

static func halo(view: CanvasItem, p: Vector2, radius: float, tint: Color) -> void:
	if radius <= 0.05 or tint.a <= 0.0:
		return
	if _glow == null:
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0)])
		_glow = GradientTexture2D.new()
		_glow.width = 128
		_glow.height = 128
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5,0.5)
		_glow.fill_to = Vector2(1.0,0.5)
		_glow.gradient = gradient
	var corner := Vector2.ONE * radius
	view.draw_texture_rect(_glow, Rect2(p - corner, corner * 2.0), false, tint)
